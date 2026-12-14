using System.Collections.Concurrent;
using System.Net;
using System.Text;
using System.Text.Json;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;

namespace GreenWay;

internal static class BusPlanningCheck
{
    public static async Task Run()
    {
        var clock = TimeProvider.System;
        var upstream = new BusData(clock.GetUtcNow());
        using var http = new HttpClient(upstream) { BaseAddress = new Uri("https://tdx.example/") };
        var feed = new TdxFeed(http, new ConfigurationBuilder().Build(), clock);
        using var official = new OfficialTransit(feed, clock);
        var boards = new Boards(feed, new MemoryStops(false), clock, NullLogger<Boards>.Instance);
        var request = new JourneyRequest(new(25.0, 121.5), new(25.01, 121.5), 150, Modes: ["BUS"]);
        var result = await Planner.Compare(request, clock, boards, new Maas(feed, clock), official,
            NullLogger<Maas>.Instance, CancellationToken.None);
        var body = JsonSerializer.SerializeToElement(((IValueHttpResult)result).Value);
        var matches = body.GetProperty("candidates").EnumerateArray().ToArray();
        var requests = upstream.ArrivalQueries.ToArray();
        if (body.GetProperty("fallback").GetBoolean() || matches.Length != 1 ||
            !matches[0].GetProperty("candidateId").GetString()!.StartsWith("Taipei:647:", StringComparison.Ordinal) ||
            matches[0].GetProperty("catchability").GetProperty("etaSeconds").ValueKind != JsonValueKind.Number ||
            requests.Length != 1 || !requests[0].Contains("eq '647'", StringComparison.Ordinal) ||
            requests[0].Contains("648", StringComparison.Ordinal) || requests[0].Contains("649", StringComparison.Ordinal))
            throw new InvalidOperationException("Plan 647 with batched ETA and exclude routes without a downstream match");
        Console.WriteLine("PASS discover 647, reject unlisted, disconnected and reverse routes, and batch ETA only for matches");
        var rail = new RailBoards(feed, clock, NullLogger<RailBoards>.Instance);
        var nearby = await NearbyBoard.Get(new(25, 121.5, 300), official, boards, rail, clock, default);
        var payload = JsonSerializer.SerializeToElement(((IValueHttpResult)nearby).Value,
            new JsonSerializerOptions(JsonSerializerDefaults.Web));
        var groups = payload.GetProperty("groups").EnumerateArray().ToArray();
        if (!payload.GetProperty("fallback").GetBoolean() ||
            groups.Length != 1 || !groups.Any(g => g.GetProperty("id").GetString() == "Taipei/647" &&
                g.GetProperty("rows")[0].GetProperty("etaSeconds").GetInt32() > 0) ||
            groups.Any(g => g.GetProperty("meters").GetInt32() != 0))
            throw new InvalidOperationException("Nearby board must retain nearby buses when rail is unavailable");
        Console.WriteLine("PASS nearby board distance, dynamic bus route and partial rail outage");
    }

    sealed class BusData(DateTimeOffset now) : HttpMessageHandler
    {
        public ConcurrentQueue<string> ArrivalQueries { get; } = new();

        static object Stop(string id, int seq, double lat) => new
        {
            StopUID = id, StopSequence = seq, StopName = new { Zh_tw = id },
            StopPosition = new { PositionLat = lat, PositionLon = 121.5 }
        };

        static object Pattern(string route, string uid, params object[] stops) => new
        {
            RouteName = new { Zh_tw = route }, SubRouteUID = uid, Direction = 0, Stops = stops
        };

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            var uri = request.RequestUri!;
            var taipei = uri.AbsolutePath.EndsWith("/Taipei", StringComparison.Ordinal);
            var a = Stop("A", 1, 25.0);
            var b = Stop("B", 2, 25.01);
            object reply;
            if (request.Method == HttpMethod.Post) reply = new { access_token = "test", expires_in = 120 };
            else if (uri.AbsolutePath == "/api/maas/routing") reply = new { data = new { routes = Array.Empty<object>() } };
            else if (uri.AbsolutePath.Contains("/Route/City/")) reply = new[] { new { RouteName = new { Zh_tw = "647" } },
                new { RouteName = new { Zh_tw = "648" } } };
            else if (uri.AbsolutePath.Contains("/StopOfRoute/City/")) reply = taipei
                ? new[] { Pattern("647", "647A", a, b), Pattern("648", "648A", a), Pattern("648", "648B", b), Pattern("649", "649A", a, b) }
                : new[] { Pattern("647", "647B", Stop("C", 1, 25.01), Stop("D", 2, 25.0)) };
            else if (uri.AbsolutePath.Contains("/EstimatedTimeOfArrival/City/"))
            {
                ArrivalQueries.Enqueue(Uri.UnescapeDataString(uri.PathAndQuery));
                reply = new[] { new { RouteName = new { Zh_tw = "647" }, StopUID = "A", Direction = 0,
                    EstimateTime = 240, StopStatus = 0, UpdateTime = now } };
            }
            else return Task.FromResult(new HttpResponseMessage(HttpStatusCode.NotFound));
            return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent(JsonSerializer.Serialize(reply), Encoding.UTF8, "application/json")
            });
        }
    }
}
