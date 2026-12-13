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
app.MapGet("/api/v1/bus/{city}/{number}", async (string city, string number, Boards boards, CancellationToken ct) =>
{
    var route = GreenWay.Route.Supported.FirstOrDefault(r => r.City == city && r.Number == number);
    if (route == null) return Results.NotFound();
    return Results.Ok(await boards.Get(route, ct));
});
app.MapGet("/api/v1/bus/{city}/{number}/vehicles", async (string city, string number, LiveDetails details, CancellationToken ct) =>
{
    var route = GreenWay.Route.Supported.FirstOrDefault(r => r.City == city && r.Number == number);
    if (route == null) return Results.NotFound();
    return Results.Ok(await details.Vehicles(route, ct));
});
app.MapGet("/api/v1/rail/TRTC/{station}/crowding", async (string station, LiveDetails details, CancellationToken ct) =>
{
    if (!RailBoards.Valid("TRTC", station)) return Results.NotFound();
    return Results.Ok(await details.Crowding(station, ct));
});
app.MapGet("/api/v1/stops/nearby", async (double lat, double lng, int? radius, IStops stops, CancellationToken ct) =>
{
    if (!Geo.Valid(lat, lng) || radius is < 1 or > 1500) return Results.BadRequest();
    return Results.Ok(new { source = live ? "Tdx" : "Demo", stops = await stops.Search(lat, lng, radius ?? 500, ct) });
});
app.MapGet("/api/v1/rail/{system}/{station}", async (string system, string station, RailBoards boards, CancellationToken ct) =>
{
    if (!RailBoards.Valid(system, station)) return Results.NotFound();
    return Results.Ok(await boards.Get(system, station, ct));
});
app.MapPost("/api/v1/journey/realtime-board", Planner.Compare);
app.Run();


