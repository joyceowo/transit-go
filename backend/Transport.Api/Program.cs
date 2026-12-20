using GreenWay;
using Npgsql;
using StackExchange.Redis;
using System.Net;

// Only an explicit CLI switch (or deployment opt-in) can enable the real upstream.
var requested = args.Contains("--Provider=Tdx") ||
    (Environment.GetEnvironmentVariable("TRANSIT_LIVE") == "1" &&
     Environment.GetEnvironmentVariable("Provider") == "Tdx");
if (args.Contains("--Provider=Demo") ||
    Environment.GetEnvironmentVariable("DOTNET_ENVIRONMENT") is "Test" or "Testing" ||
    Environment.GetEnvironmentVariable("ASPNETCORE_ENVIRONMENT") is "Test" or "Testing")
    requested = false;
if (!requested)
{
    Environment.SetEnvironmentVariable("Tdx__ClientId", null);
    Environment.SetEnvironmentVariable("Tdx__ClientSecret", null);
}
var builder = WebApplication.CreateBuilder(args);
var config = builder.Configuration;
var services = builder.Services;
builder.Logging.AddFilter("System.Net.Http.HttpClient.tdx", LogLevel.Warning);
var live = requested && config["Provider"] == "Tdx" &&
    !builder.Environment.IsEnvironment("Test") && !builder.Environment.IsEnvironment("Testing");
if (live && builder.Environment.IsDevelopment())
{
    var id = typeof(Program).Assembly.GetCustomAttributes(typeof(System.Reflection.AssemblyMetadataAttribute), false)
        .Cast<System.Reflection.AssemblyMetadataAttribute>().Single(a => a.Key == "LiveSecretsId").Value!;
    config.AddUserSecrets(id).AddEnvironmentVariables().AddCommandLine(args);
}
var traffic = new TdxTraffic(live);
services.ConfigureHttpClientDefaults(client => client.AddHttpMessageHandler(() => traffic.Handler(client.Name)));
services.AddSingleton(TimeProvider.System);
if (live)
{
    if (string.IsNullOrWhiteSpace(config["Tdx:ClientId"]) || string.IsNullOrWhiteSpace(config["Tdx:ClientSecret"]))
        throw new InvalidOperationException("Set Tdx:ClientId and Tdx:ClientSecret with user-secrets.");
    services.AddHttpClient("tdx", client =>
    {
        client.BaseAddress = new Uri("https://tdx.transportdata.tw/");
        client.Timeout = TimeSpan.FromSeconds(12);
    }).ConfigurePrimaryHttpMessageHandler(() => new HttpClientHandler
    {
        AutomaticDecompression = DecompressionMethods.All,
        AllowAutoRedirect = false
    });
    services.AddSingleton<IFeed>(sp => new TdxFeed(sp.GetRequiredService<IHttpClientFactory>().CreateClient("tdx"),
        config, TimeProvider.System, sp.GetRequiredService<ILogger<TdxFeed>>(), TdxQuota.Create(config, sp)));
}
else services.AddSingleton<IFeed, DemoFeed>();

var postgres = config.GetConnectionString("Postgres");
var redis = config.GetConnectionString("Redis");
if (live && !string.IsNullOrEmpty(postgres))
{
    services.AddSingleton(_ => NpgsqlDataSource.Create(postgres));
    services.AddSingleton<IStops, PostgisStops>();
}
else services.AddSingleton<IStops>(new MemoryStops(!live));
if (!string.IsNullOrEmpty(redis))
    services.AddSingleton<IConnectionMultiplexer>(_ => ConnectionMultiplexer.Connect(redis));
services.AddSingleton<Boards>();
services.AddSingleton<Maas>();
services.AddSingleton<RailBoards>();
services.AddHttpClient("crowding", c =>
{
    c.Timeout = TimeSpan.FromSeconds(7);
    c.MaxResponseContentBufferSize = 2 * 1024 * 1024;
}).ConfigurePrimaryHttpMessageHandler(() => new HttpClientHandler { AllowAutoRedirect = false, UseCookies = false });
builder.Logging.AddFilter("System.Net.Http.HttpClient.crowding", LogLevel.Warning);
services.AddSingleton<LiveDetails>();
services.AddHttpClient("ntmetro", c =>
{
    c.Timeout = TimeSpan.FromSeconds(6);
    c.MaxResponseContentBufferSize = 2 * 1024 * 1024;
}).ConfigurePrimaryHttpMessageHandler(() => new HttpClientHandler { AllowAutoRedirect = false, UseCookies = false });
services.AddSingleton<CircularLine>();
services.AddSingleton<OfficialTransit>();
services.AddSingleton<TransferPlanner>();
if (config.GetValue<bool>("RefreshEnabled")) services.AddHostedService<RefreshWorker>();

var app = builder.Build();
if (config.GetValue<bool>("ImportStops"))
{
    if (!live || string.IsNullOrWhiteSpace(postgres))
        throw new InvalidOperationException("Station import requires Tdx and Postgres.");
    using var timeout = new CancellationTokenSource(TimeSpan.FromMinutes(3));
    await StationImport.Run((TdxFeed)app.Services.GetRequiredService<IFeed>(),
        app.Services.GetRequiredService<NpgsqlDataSource>(), timeout.Token);
    return;
}
app.Use(async (ctx, next) =>
{
    try { await next(); }
    catch (Exception e) when (e.GetBaseException() is HttpRequestException { StatusCode: HttpStatusCode.TooManyRequests })
    {
        if (ctx.RequestServices.GetRequiredService<IFeed>() is TdxFeed tdx)
            ctx.Response.Headers.RetryAfter = tdx.RetrySeconds.ToString(System.Globalization.CultureInfo.InvariantCulture);
        await Results.Problem(title: "TDX 查詢次數已達上限，請稍後再試", statusCode: 429).ExecuteAsync(ctx);
    }
    catch (Exception e) when (e is InvalidDataException or NpgsqlException or RedisException or TimeoutException or HttpRequestException)
    {
        app.Logger.LogWarning("Transport dependency unavailable ({Type})", e.GetType().Name);
        await Results.Problem(title: "交通資料暫時無法取得", statusCode: 503).ExecuteAsync(ctx);
    }
});
var liveFeed = app.Services.GetRequiredService<IFeed>() as TdxFeed;
if (liveFeed != null) await liveFeed.PrepareAsync(app.Lifetime.ApplicationStopping);
TdxUsage.Map(app, liveFeed, config["Operations:DashboardPassword"]);
if (app.Environment.IsDevelopment() && live)
    app.MapGet("/health/tdx-daily", (IFeed feed, CancellationToken ct) => ((TdxFeed)feed).Daily(ct));
app.MapGet("/health", (Boards boards, IStops stops, IFeed feed) => new
{
    provider = boards.Source,
    outbound = traffic.Snapshot,
    usage = app.Environment.IsDevelopment() && feed is TdxFeed tdx ? tdx.Usage : null,
    storage = stops is PostgisStops ? "PostGIS" : "Memory",
    cache = redis == null ? "Memory" : "Redis",
    refresh = config.GetValue<bool>("RefreshEnabled")
});
Task<GreenWay.Route?> FindBus(OfficialTransit data, string city, string number, CancellationToken ct)
{
    number = number.Replace("%2F", "/", StringComparison.OrdinalIgnoreCase);
    var builtIn = GreenWay.Route.Supported.FirstOrDefault(r => r.City == city && r.Number == number);
    return builtIn != null || !live ? Task.FromResult(builtIn) : data.FindBus(city, number, ct);
}

app.MapGet("/api/v1/bus/{city}/{number}", async (string city, string number, Boards boards, OfficialTransit data, bool? once, CancellationToken ct) =>
{
    var route = await FindBus(data, city, number, ct);
    if (route == null) return Results.NotFound();
    return Results.Ok(await boards.Get(route, ct, user: once != true));
});
app.MapGet("/api/v1/bus/{city}/{number}/shape", async (string city, string number, int direction, string pattern,
    OfficialTransit data, CancellationToken ct) =>
{
    if (direction is < 0 or > 2 || string.IsNullOrWhiteSpace(pattern) || pattern.Length > 100)
        return Results.BadRequest();
    var route = await FindBus(data, city, number, ct);
    if (route == null || !live) return Results.NotFound();
    var coordinates = await data.BusShape(route, pattern, direction, ct);
    return Results.Ok(new { source = "Tdx", coordinates });
});
app.MapGet("/api/v1/bus/{city}/{number}/vehicles", async (string city, string number, LiveDetails details, OfficialTransit data, CancellationToken ct) =>
{
    var route = await FindBus(data, city, number, ct);
    if (route == null) return Results.NotFound();
    return Results.Ok(await details.Vehicles(route, ct));
});
app.MapGet("/api/v1/rail/TRTC/{station}/crowding", async (string station, LiveDetails details, OfficialTransit official, CancellationToken ct) =>
{
    if (!RailBoards.Valid("TRTC", station) &&
        (!live || !OfficialTransit.IsStation("TRTC", station) ||
         !(await official.Stations("TRTC", ct)).Any(s => s.Id == station)))
        return Results.NotFound();
    return Results.Ok(await details.Crowding(station, ct));
});
app.MapGet("/api/v1/stops/nearby", async (double lat, double lng, int? radius, IStops stops, CancellationToken ct) =>
{
    if (!Geo.Valid(lat, lng) || radius is < 1 or > 1500) return Results.BadRequest();
    return Results.Ok(new { source = live ? "Tdx" : "Demo", stops = await stops.Search(lat, lng, radius ?? 500, ct) });
});
app.MapGet("/api/v1/rail/{system}/{station}", async (string system, string station, RailBoards boards, OfficialTransit data, CancellationToken ct) =>
{
    if (!RailBoards.Valid(system, station) && (!live || system is not ("TRTC" or "TRA") ||
        !OfficialTransit.IsStation(system, station) || !(await data.Stations(system, ct)).Any(s => s.Id == station)))
        return Results.NotFound();
    return await boards.Get(system, station, ct);
});
app.MapGet("/api/v1/stops/search", StopSearch.Get);
app.MapPost("/api/v1/stops/board", NearbyBoard.Get);
app.MapPost("/api/v1/journey/realtime-board", Planner.Compare);
app.MapPost("/api/v1/journey/transfer",
    (TransferRequest request, TransferPlanner planner, CancellationToken ct) => planner.Check(request, ct));
app.MapGet("/api/v1/official/directory/{system}", async (string system, bool? refresh, OfficialTransit data, CancellationToken ct) =>
    system != "BUS" && !OfficialTransit.IsRail(system) ? Results.BadRequest() :
    Results.Ok(await data.Directory(system, refresh == true, ct)));
app.MapGet("/api/v1/official/rail/{system}/stations", async (string system, OfficialTransit data, CancellationToken ct) =>
    !OfficialTransit.IsRail(system) ? Results.BadRequest() :
    Results.Ok(new { source = "Tdx", rows = await data.Stations(system, ct) }));
app.MapGet("/api/v1/official/rail/{system}/{station}/schedule",
    async (string system, string station, DateOnly? date, bool? holiday, bool? checkAlerts, OfficialTransit data, CancellationToken ct) =>
{
    var day = date ?? data.Today;
    if (!OfficialTransit.IsStation(system, station) || day < (system == "TRA" ? data.Today.AddDays(-1) : data.ServiceDay) || day > data.Today.AddDays(59))
        return Results.BadRequest();
    var rows = await data.RailSchedule(system, station, day, holiday == true, ct);
    if (system == "TRA" && checkAlerts == true)
    {
        try
        {
            var notices = await data.Alerts("TRA", ct);
            var checkedRows = OfficialTransit.CheckDepartures(rows, notices, day, station);
            return Results.Ok(new { source = "Tdx", date = day, rows = checkedRows, alertsChecked = true });
        }
        catch (Exception e) when (!ct.IsCancellationRequested && e is HttpRequestException or
            InvalidDataException or TaskCanceledException or System.Text.Json.JsonException)
        {
            return Results.Ok(new { source = "Tdx", date = day, rows, alertsChecked = false });
        }
    }
    return Results.Ok(new { source = "Tdx", date = day, rows });
});
app.MapGet("/api/v1/official/rail/{system}/fares",
    async (string system, string from, string to, OfficialTransit data, CancellationToken ct) =>
    from == to || !OfficialTransit.IsStation(system, from) || !OfficialTransit.IsStation(system, to)
        ? Results.BadRequest()
        : Results.Ok(new { source = "Tdx", rows = await data.RailFares(system, from, to, ct) }));
app.MapGet("/api/v1/official/rail/{system}/{station}/first-last",
    async (string system, string station, DateOnly? date, bool? holiday, OfficialTransit data, CancellationToken ct) =>
{
    var day = date ?? data.Today;
    if (system == "TRA" || !OfficialTransit.IsStation(system, station) ||
        day < data.ServiceDay || day > data.Today.AddDays(59))
        return Results.BadRequest();
    return Results.Ok(new { source = "Tdx", date = day, rows = await data.FirstLast(system, station, day, holiday == true, ct) });
});
app.MapGet("/api/v1/official/rail/{system}/{station}/live",
    async (string system, string station, OfficialTransit data, CancellationToken ct) =>
    !OfficialTransit.IsRegionalRail(system) || !OfficialTransit.IsStation(system, station)
        ? Results.BadRequest()
        : Results.Ok(new { source = "Tdx", rows = await data.LiveArrivals(system, station, ct) }));
app.MapGet("/api/v1/official/bus/{city}/{number}/schedule",
    async (string city, string number, DateOnly? date, OfficialTransit data, CancellationToken ct) =>
{
    var day = date ?? data.Today;
    if (day < data.ServiceDay || day > data.Today.AddDays(59)) return Results.BadRequest();
    var route = await FindBus(data, city, number, ct);
    return route == null ? Results.NotFound() :
        Results.Ok(new { source = "Tdx", date = day, rows = await data.BusSchedule(route, day, ct) });
});
app.MapGet("/api/v1/official/bus/{city}/{number}/fares",
    async (string city, string number, OfficialTransit data, CancellationToken ct) =>
{
    var route = await FindBus(data, city, number, ct);
    return route == null ? Results.NotFound() :
        Results.Ok(new { source = "Tdx", rows = await data.BusFares(route, ct) });
});
app.MapGet("/api/v1/official/alerts/{system}", async (string system, OfficialTransit data, TimeProvider clock, CancellationToken ct) =>
    !OfficialTransit.IsRail(system) && system is not ("Taipei" or "NewTaipei" or "NTMC") ? Results.NotFound() :
    Results.Ok(new { source = system == "NTMC" ? "NTMC" : "Tdx", rows = await data.Alerts(system, ct),
        checkedAt = clock.GetUtcNow() }));
app.Run();


