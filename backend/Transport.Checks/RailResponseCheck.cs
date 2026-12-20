using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using GreenWay;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;

internal sealed class RailResponseCheck(Clock clock) : HttpMessageHandler
{
    int reads;
    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
    {
        if (request.Method == HttpMethod.Post)
            return Task.FromResult(new HttpResponseMessage { Content = JsonContent.Create(new { access_token = "fixture", expires_in = 3600 }) });
        if (++reads == 3) return Task.FromResult(new HttpResponseMessage(HttpStatusCode.ServiceUnavailable));
        var row = new { StationID = "1000", UpdateTime = clock.GetUtcNow().AddSeconds(-89),
            ScheduleDepartureTime = "23:59:00", DelayTime = reads };
        return Task.FromResult(new HttpResponseMessage
        {
            Content = JsonContent.Create(new { StationLiveBoards = new[] { row } }, options: new JsonSerializerOptions())
        });
    }

    internal static async Task Run()
    {
        var clock = new Clock();
        using var http = new HttpClient(new RailResponseCheck(clock)) { BaseAddress = new Uri("https://fixture.invalid/") };
        var feed = new TdxFeed(http, new ConfigurationBuilder().Build(), clock);
        var boards = new RailBoards(feed, clock, NullLogger<RailBoards>.Instance);
        using var services = new ServiceCollection().AddLogging().BuildServiceProvider();

        async Task Verify(int? delay, bool fallback = false)
        {
            var ctx = new DefaultHttpContext { RequestServices = services };
            using var buffer = new MemoryStream();
            ctx.Response.Body = buffer;
            var result = await boards.Get("TRA", "1000", default);
            await result.ExecuteAsync(ctx);
            using var doc = JsonDocument.Parse(buffer.ToArray());
            var board = doc.RootElement;
            var stop = board.GetProperty("stops")[0];
            var expected = delay.HasValue ? $"次日 00:0{delay - 1}" : null;
            if (ctx.Response.ContentType != "application/json; charset=utf-8" ||
                board.GetProperty("fallback").GetBoolean() != fallback ||
                stop.GetProperty("status").GetString() != (delay.HasValue ? "OK" : "STALE") ||
                stop.GetProperty("delayMinutes").Deserialize<int?>() != delay ||
                stop.GetProperty("estimatedDeparture").GetString() != expected)
                throw new Exception("Rail response outlived its validity or changed format");
        }

        await Verify(1);
        clock.Add(1);
        await Verify(1);
        clock.Add(1);
        await Verify(null);
        clock.Add(28);
        await Verify(2);
        clock.Add(30);
        await Verify(null, true);
        Console.WriteLine("PASS TRA response reuse, 90s boundary, replacement, midnight and failed refresh");
    }
}
