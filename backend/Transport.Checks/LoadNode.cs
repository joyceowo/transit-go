using System.Net;
using System.Net.Http.Json;
using GreenWay;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using StackExchange.Redis;

// Isolated harness: never resolves production TDX credentials or opens an upstream socket.
internal sealed class LoadNode : HttpMessageHandler
{
    public static async Task Run()
    {
        var app = WebApplication.CreateBuilder().Build();
        using var mux = await ConnectionMultiplexer.ConnectAsync(Environment.GetEnvironmentVariable("LOAD_REDIS") ??
            "redis:6379,abortConnect=false,asyncTimeout=1200");
        var identity = new { fixture = "greenway-load-v1", instance = Guid.NewGuid(), host = Environment.MachineName };
        app.MapGet("/load-identity", () => identity);
        var audit = new TdxTraffic(false);
        app.MapGet("/load-audit", () => audit.Snapshot);
        var guard = audit.Handler("fixture");
        guard.InnerHandler = new LoadNode();
        using var client = new HttpClient(guard) { BaseAddress = new Uri("https://fixture.invalid/") };
        var feed = new TdxFeed(client, new ConfigurationBuilder().Build(), TimeProvider.System,
            quota: new TdxQuota("load-test", redis: mux.GetDatabase()));
        var startup = System.Diagnostics.Stopwatch.StartNew();
        await feed.PrepareAsync(app.Lifetime.ApplicationStopping);
        Console.WriteLine($"Redis initialization={startup.Elapsed.TotalMilliseconds:F1}ms");
        TdxUsage.Map(app, feed, Environment.GetEnvironmentVariable("LOAD_DASHBOARD"));
        app.MapGet("/load-counts", () =>
        {
            var rows = feed.Metrics.Snapshot();
            return new { grants = rows.Sum(m => m.Tokens), reads = rows.Sum(m => m.Requests) };
        });
        var local = new TdxFeed(client, new ConfigurationBuilder().Build(), TimeProvider.System);
        app.MapGet("/local/usage", () => local.Usage);
        app.MapGet("/local/probe/{id:int}", (int id, CancellationToken ct) =>
            local.Read($"api/basic/v2/Bus/EstimatedTimeOfArrival/City/Taipei/{id}", ct));
        app.MapGet("/private", (CancellationToken ct) =>
            feed.Read("api/maas/routing?origin=25.123456,121.123456&destination=25.234567,121.234567", ct));
        var firstBoard = 0L;
        var rail = new RailBoards(feed, TimeProvider.System, NullLogger<RailBoards>.Instance);
        app.MapGet("/usage", () => feed.Usage);
        app.MapGet("/board/{system}/{id}", async (string system, string id, CancellationToken ct) =>
        {
            var start = System.Diagnostics.Stopwatch.GetTimestamp();
            var first = Interlocked.CompareExchange(ref firstBoard, start, 0) == 0;
            try
            {
                var result = await rail.Get(system, id, ct);
                if (first)
                {
                    var elapsed = System.Diagnostics.Stopwatch.GetElapsedTime(start);
                    var metrics = feed.Metrics.Snapshot();
                    Console.WriteLine($"First board ready={elapsed.TotalMilliseconds:F1}ms simulatedHttp={metrics.Sum(m => m.TotalMs):F1}ms");
                }
                return result;
            }
            catch (HttpRequestException e) when (e.StatusCode == HttpStatusCode.TooManyRequests)
            { return Results.StatusCode(429); }
            catch (Exception e) when (e is HttpRequestException or InvalidDataException or RedisException)
            { return Results.StatusCode(503); }
        });
        // Bypass local snapshots to exercise the distributed cache and unavailable Redis.
        app.MapGet("/probe/{id:int}", async (int id, CancellationToken ct) =>
        {
            try { return Results.Ok(await feed.Read($"api/basic/v2/Bus/EstimatedTimeOfArrival/City/Taipei/{id}", ct)); }
            catch (HttpRequestException e) { return Results.StatusCode((int?)e.StatusCode ?? 503); }
        });
        await app.RunAsync();
    }

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
    {
        await Task.Delay(80, ct);
        object data;
        if (request.Method == HttpMethod.Post) data = new { access_token = "fixture", expires_in = 3600 };
        else if (request.RequestUri!.AbsolutePath.EndsWith("StationLiveBoard"))
            data = new { StationLiveBoards = Enumerable.Range(0, 160).Select(i => new {
                StationID = i % 2 == 0 ? "1000" : "1020", TrainNo = i.ToString(), UpdateTime = DateTimeOffset.UtcNow,
                ScheduleDepartureTime = "10:05", DelayTime = 2, Platform = "1"
            }) };
        else if (request.RequestUri.AbsolutePath == "/api/maas/routing") data = new { path = "/private" };
        else data = new { path = "/probe/" + request.RequestUri.Segments.Last() };
        return new HttpResponseMessage(HttpStatusCode.OK)
        {
            Content = JsonContent.Create(data, options: new System.Text.Json.JsonSerializerOptions())
        };
    }
}
