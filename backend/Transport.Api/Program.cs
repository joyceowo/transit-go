using GreenWay;
using Npgsql;
using StackExchange.Redis;
using System.Net;

var builder = WebApplication.CreateBuilder(args);
var config = builder.Configuration;
var services = builder.Services;
builder.Logging.AddFilter("System.Net.Http.HttpClient.tdx", LogLevel.Warning);
var live = config["Provider"] switch { "Tdx" => true, null or "Demo" => false, _ => throw new InvalidOperationException("Unknown Provider") };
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
        config, TimeProvider.System, sp.GetRequiredService<ILogger<TdxFeed>>()));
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
services.AddSingleton<LiveDetails>();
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
    catch (Exception e) when (e is InvalidDataException or NpgsqlException or RedisException or TimeoutException)
    {
        app.Logger.LogWarning("Transport dependency unavailable ({Type})", e.GetType().Name);
        await Results.Problem(title: "交通資料暫時無法取得", statusCode: 503).ExecuteAsync(ctx);
    }
});
app.MapGet("/health", (Boards boards, IStops stops) => new
{
    provider = boards.Source,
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

app.MapGet("/api/v1/bus/{city}/{number}", async (string city, string number, Boards boards, OfficialTransit data, CancellationToken ct) =>
{
    var route = await FindBus(data, city, number, ct);
    if (route == null) return Results.NotFound();
    return Results.Ok(await boards.Get(route, ct));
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
    return Results.Ok(await boards.Get(system, station, ct));
});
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
    async (string system, string station, DateOnly? date, bool? holiday, OfficialTransit data, CancellationToken ct) =>
{
    var day = date ?? data.Today;
    if (!OfficialTransit.IsStation(system, station) || day < data.Today || day > data.Today.AddDays(59))
        return Results.BadRequest();
    return Results.Ok(new { source = "Tdx", date = day, rows = await data.RailSchedule(system, station, day, holiday == true, ct) });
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
    if (!OfficialTransit.IsRegionalRail(system) || !OfficialTransit.IsStation(system, station) ||
        day < data.Today || day > data.Today.AddDays(59))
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
    if (day < data.Today || day > data.Today.AddDays(59)) return Results.BadRequest();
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
app.MapGet("/api/v1/official/alerts/{system}", async (string system, OfficialTransit data, CancellationToken ct) =>
    system is not ("TRTC" or "TRA" or "Taipei" or "NewTaipei") ? Results.NotFound() :
    Results.Ok(new { source = "Tdx", rows = await data.Alerts(system, ct) }));
app.Run();


