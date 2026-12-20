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
        using var client = new HttpClient(new LoadNode()) { BaseAddress = new Uri("https://fixture.invalid/") };
        var feed = new TdxFeed(client, new ConfigurationBuilder().Build(), TimeProvider.System,
            quota: new TdxQuota("load-test", redis: mux.GetDatabase()));
        var rail = new RailBoards(feed, TimeProvider.System, NullLogger<RailBoards>.Instance);
        app.MapGet("/usage", () => feed.Usage);
        app.MapGet("/board/{system}/{id}", async (string system, string id, CancellationToken ct) =>
        {
            try { return Results.Ok(await rail.Get(system, id, ct)); }
            catch (HttpRequestException e) when (e.StatusCode == HttpStatusCode.TooManyRequests)
            { return Results.StatusCode(429); }
            catch (Exception e) when (e is HttpRequestException or InvalidDataException or RedisException)
            { return Results.StatusCode(503); }
        });
        // Bypass local snapshots to exercise the distributed cache and unavailable Redis.
        app.MapGet("/probe/{id:int}", async (int id, CancellationToken ct) =>
        {
            try { return Results.Ok(await feed.Read($"api/basic/probe/{id}", ct)); }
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
        else data = new { path = request.RequestUri.AbsolutePath };
        return new HttpResponseMessage(HttpStatusCode.OK)
        {
            Content = JsonContent.Create(data, options: new System.Text.Json.JsonSerializerOptions())
        };
    }
}
