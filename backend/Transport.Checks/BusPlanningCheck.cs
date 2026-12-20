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
        var feed = new TdxFeed(http, new ConfigurationBuilder().AddInMemoryCollection(
            new Dictionary<string, string?> { ["Tdx:RequestsPerMinute"] = "20" }).Build(), clock);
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
            matches[0].GetProperty("busRoute").GetString() != "Taipei/647" ||
            string.IsNullOrEmpty(matches[0].GetProperty("Pattern").GetString()) ||
            matches[0].GetProperty("Direction").GetInt32() is < 0 or > 2 ||
            matches[0].GetProperty("catchability").GetProperty("etaSeconds").ValueKind != JsonValueKind.Number ||
            requests.Length != 1 || !requests[0].Contains("eq '647'", StringComparison.Ordinal) ||
            requests[0].Contains("648", StringComparison.Ordinal) || requests[0].Contains("649", StringComparison.Ordinal))
            throw new InvalidOperationException("Plan 647 with batched ETA and exclude routes without a downstream match");
        Console.WriteLine("PASS discover 647, reject unlisted, disconnected and reverse routes, and batch ETA only for matches");
        if (upstream.DataRequests.Count != 6 || upstream.DataRequests.Count(p => p.EndsWith("/Alert/City/Taipei")) != 1 ||
            upstream.DataRequests.Any(p => p.EndsWith("/Route/City/NewTaipei")))
            throw new InvalidOperationException("Cold single-city direct search must fit five TDX requests");
        await official.PlanningBusStops("Taipei", default);
        if (upstream.DataRequests.Count != 6)
            throw new InvalidOperationException("The first directory lookup must not invalidate the stop cache");
        Console.WriteLine("PASS cold search uses five planning calls and one city alert with a 20/min budget");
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
        var shared = new Boards(feed, new MemoryStops(false), clock, NullLogger<Boards>.Instance, official: official);
        var before = upstream.DataRequests.Count;
        if (!await shared.Serves(new Route("Taipei", "647"), new(25.0,121.5), new(25.01,121.5), 150, default)
            || upstream.DataRequests.Count != before)
            throw new InvalidOperationException("Board refetched cached city stops");
        Console.WriteLine("PASS board reuses the exact city and route sequence without an upstream call");
        await CheckSharedCities(request);
        await CheckMixed(request);
        await CheckDetour(request);
        await CheckDetour(request, true);
        var ended = await ReplayDetour(lastBus:true);
        var rerouted = JsonSerializer.SerializeToElement(((IValueHttpResult)ended).Value);
        if (rerouted.GetProperty("candidates").GetArrayLength()!=45 ||
            !rerouted.GetProperty("excluded").EnumerateObject().Single().Value.GetString()!.Contains("末班車已過"))
            throw new InvalidOperationException("Last bus must not remain in direct options");
        Console.WriteLine("PASS last bus automatically removed while 45 other candidates remain");
        CheckServiceStatus();
    }

    internal static async Task<IResult> ReplayDetour(bool lastBus=false)
    {
        var clock = TimeProvider.System;
        using var http = new HttpClient(new BusData(clock.GetUtcNow(), true)
            { Outage = !lastBus, Vague = true, Replay = true, LastBus=lastBus }) { BaseAddress = new Uri("https://fixture.invalid/") };
        var feed = new TdxFeed(http, new ConfigurationBuilder().AddInMemoryCollection(
            new Dictionary<string,string?> { ["Tdx:RequestsPerMinute"]="20" }).Build(), clock);
        using var official = new OfficialTransit(feed,clock);
        var boards = new Boards(feed,new MemoryStops(false),clock,NullLogger<Boards>.Instance);
        return await Planner.Compare(new(new(25,121.5),new(25.01,121.5),150,Modes:["BUS"]),clock,
            boards,new Maas(feed,clock),official,NullLogger<Maas>.Instance,default);
    }

    static async Task CheckDetour(JourneyRequest request, bool vague = false)
    {
        var clock = TimeProvider.System;
        var upstream = new BusData(clock.GetUtcNow(), true) { Outage = true, Vague = vague };
        using var http = new HttpClient(upstream) { BaseAddress = new Uri("https://tdx.example/") };
        var feed = new TdxFeed(http, new ConfigurationBuilder().AddInMemoryCollection(
            new Dictionary<string,string?> { ["Tdx:RequestsPerMinute"]="20" }).Build(), clock);
        using var official = new OfficialTransit(feed,clock);
        var boards = new Boards(feed,new MemoryStops(false),clock,NullLogger<Boards>.Instance);
        var response = await Planner.Compare(request,clock,boards,new Maas(feed,clock),official,NullLogger<Maas>.Instance,default);
        var data = JsonSerializer.SerializeToElement(((IValueHttpResult)response).Value);
        if (data.GetProperty("excluded").EnumerateObject().Single().Name.StartsWith("Taipei:2:") &&
            data.GetProperty("precaution").EnumerateObject().Any() == vague &&
            data.GetProperty("candidates").GetArrayLength()==45 &&
            data.GetProperty("candidates").EnumerateArray().Any(r=>r.GetProperty("candidateId").GetString()!.StartsWith("NewTaipei:2:")) &&
            upstream.DataRequests.Count(p=>p.Contains("/Alert/City/"))==2)
            Console.WriteLine($"PASS reroute 46 direct choices with two shared alerts, vague scope={vague}");
        else throw new InvalidOperationException("Incorrect cross-city bus exclusion");
    }

    static void CheckServiceStatus()
    {
        var now = DateTimeOffset.Parse("2026-12-16T20:44:01+08:00");
        var rows = TdxFeed.ParseArrivals(JsonSerializer.SerializeToElement(new object[] {
            new { StopUID = "TPE39041", Direction = 0, StopStatus = 0, EstimateTime = 180, UpdateTime = now.AddSeconds(-20) },
            new { StopUID = "TPE39041", Direction = 0, StopStatus = 3, UpdateTime = now },
            new { StopUID = "TPE188522", Direction = 0, StopStatus = 0, EstimateTime = 99, UpdateTime = now },
            new { StopUID = "TPE39041", Direction = 1, StopStatus = 0, EstimateTime = 60, UpdateTime = now }
        }).EnumerateArray());
        var visits = Demo.Stops.Take(2).ToArray();
        visits[0] = visits[0] with { Stop = visits[0].Stop with { StopUid = "TDX:BUS:TPE39041" } };
        Board Project(int seconds) => Boards.Project(new("Taipei", "260"), visits, new(now, rows),
            now.AddSeconds(seconds), false, "Tdx");
        var direct = Planner.Direct(Project(0), new(25.0464, 121.517), new(25.0449, 121.523), 100, 75).Single();
        var info = JsonSerializer.SerializeToElement(direct).GetProperty("catchability");
        if (info.GetProperty("note").GetString() != "末班車已過" ||
            info.GetProperty("etaSeconds").ValueKind != JsonValueKind.Null || Project(90).Stops[0].Status != "STALE")
            throw new InvalidOperationException("Wrong status or mixed stop/direction");
        Console.WriteLine("PASS 260 final service supersedes old ETA and expires independently of 260區");
        var running = TdxFeed.ParseArrivals(JsonSerializer.SerializeToElement(new[] {
            new { StopUID = "TPE39041", Direction = 0, StopStatus = 0, EstimateTime = 180, UpdateTime = now }
        }).EnumerateArray());
        var initial = Boards.Project(new("Taipei", "260"), visits, new(now, running), now, false, "Tdx");
        var later = Boards.Project(new("Taipei", "260"), visits, new(now, running), now.AddSeconds(35), false, "Tdx");
        if (initial.Stops[0].EtaSeconds != 180 || later.Stops[0].EtaSeconds != 145 ||
            later.CalculatedAt!.Value.AddSeconds(145) != initial.CalculatedAt!.Value.AddSeconds(180))
            throw new InvalidOperationException("260 arrival time drift");
        Console.WriteLine("PASS simulated 260 countdown decreases by elapsed time and preserves predicted arrival");
    }

    static async Task CheckMixed(JourneyRequest request)
    {
        var clock = new Clock();
        var upstream = new BusData(clock.GetUtcNow(), true);
        using var http = new HttpClient(upstream) { BaseAddress = new Uri("https://tdx.example/") };
        var feed = new TdxFeed(http, new ConfigurationBuilder().Build(), clock);
        using var official = new OfficialTransit(feed, clock);
        var boards = new Boards(feed, new MemoryStops(false), clock, NullLogger<Boards>.Instance);
        var rail = new RailBoards(feed, clock, NullLogger<RailBoards>.Instance);
        var maas = new Maas(feed, clock);
        async Task<JsonElement> Search(JourneyRequest req)
        {
            var result = await Planner.Compare(req, clock, boards, maas, official, NullLogger<Maas>.Instance, default);
            return JsonSerializer.SerializeToElement(((IValueHttpResult)result).Value);
        }
        async Task<JsonElement[]> Both()
        {
            var station = rail.Snapshot("TRA", "1000", default);
            var responses = await Task.WhenAll(Search(request), Search(request with
                { Origin = new(25.0001, 121.5), Destination = new(25.0101, 121.5) }));
            if ((await station).Rows.Length != 1) throw new InvalidOperationException("Missing rail");
            return responses;
        }
        var cold = await Both();
        if (upstream.DataRequests.Count != 5 || cold.Any(x => x.GetProperty("retryAfterSeconds").GetInt32() < 1 ||
            x.GetProperty("maasStatus").GetString() != "RATE_LIMITED" || x.GetProperty("candidates").GetArrayLength() != 46))
            throw new InvalidOperationException("Cold mixed search did not preserve live data");
        Console.WriteLine("PASS two different journeys plus cold TRA retain live boards and defer only MaaS");
        clock.Add(61);
        var warm = await Both();
        if (upstream.DataRequests.Count != 10 || upstream.DataRequests.Count(p => p == "/api/maas/routing") != 2 ||
            warm.Any(x => x.GetProperty("fallback").GetBoolean()))
            throw new InvalidOperationException("Mixed search quota did not recover or merged distinct journeys");
        await Both();
        if (upstream.DataRequests.Count != 10) throw new InvalidOperationException("Duplicate mixed requests");
        Console.WriteLine("PASS mixed search recovers both distinct plans in five requests, immediate repeat uses zero");
    }

    static async Task CheckSharedCities(JourneyRequest request)
    {
        var clock = new Clock();
        var upstream = new BusData(clock.GetUtcNow(), true);
        using var http = new HttpClient(upstream) { BaseAddress = new Uri("https://tdx.example/") };
        var feed = new TdxFeed(http, new ConfigurationBuilder().Build(), clock);
        using var official = new OfficialTransit(feed, clock);
        var boards = new Boards(feed, new MemoryStops(false), clock, NullLogger<Boards>.Instance);
        var maas = new Maas(feed, clock);
        async Task<JsonElement> Search()
        {
            var result = await Planner.Compare(request, clock, boards, maas, official,
                NullLogger<Maas>.Instance, default);
            return JsonSerializer.SerializeToElement(((IValueHttpResult)result).Value);
        }
        var responses = await Task.WhenAll(Enumerable.Range(0, 8).Select(_ => Search()));
        foreach (var response in responses)
        {
            var rows = response.GetProperty("candidates").EnumerateArray().ToArray();
            if (response.GetProperty("fallback").GetBoolean() || rows.Length != 46 ||
                rows.Any(r => r.GetProperty("catchability").GetProperty("etaSeconds").GetInt32() <= 0))
                throw new InvalidOperationException("Missing ETA or unconfirmed route in two-city search");
        }
        if (upstream.DataRequests.Count != 5 || upstream.ArrivalQueries.Count != 2 ||
            upstream.ArrivalQueries.Any(q => q.Contains("$filter")) || feed.RetrySeconds <= 0)
            throw new InvalidOperationException("Expected two shared city boards within five data requests");
        Console.WriteLine("PASS eight concurrent searches for 46 routes use five requests without quota headers");
        clock.Add(35);
        var cached = await official.PlanningBusArrivals("Taipei", ["0"], default);
        if (!cached.Fallback || cached.Routes["0"].Length != 1 || upstream.DataRequests.Count != 5)
            throw new InvalidOperationException("Overlapping route query did not reuse the city board during cooldown");
        clock.Add(26);
        var refreshed = await official.PlanningBusArrivals("Taipei", ["1"], default);
        if (refreshed.Fallback || upstream.DataRequests.Count != 6)
            throw new InvalidOperationException("City board did not recover after cooldown");
        clock.Add(91);
        upstream.FailArrivals = true;
        try
        {
            await official.PlanningBusArrivals("Taipei", ["1"], default);
            throw new InvalidOperationException("Expired city board reused after upstream failure");
        }
        catch (HttpRequestException) { }
        Console.WriteLine("PASS overlapping ETA cache, quota recovery and expired city snapshot rejection");
    }

    sealed class BusData(DateTimeOffset now, bool multi = false) : HttpMessageHandler
    {
        public bool FailArrivals;
        public bool Outage;
        public bool Replay;
        public bool LastBus;
        public bool Vague;
        public ConcurrentQueue<string> ArrivalQueries { get; } = new();
        public ConcurrentQueue<string> DataRequests { get; } = new();

        static object Stop(string id, int seq, double lat) => new
        {
            StopUID = id, StopID = "stop-" + id, StopSequence = seq, StopName = new { Zh_tw = id },
            StopPosition = new { PositionLat = lat, PositionLon = 121.5 }
        };

        static object Pattern(string route, string uid, params object[] stops) => new
        {
            RouteName = new { Zh_tw = route }, SubRouteUID = uid, Direction = 0, Stops = stops
        };

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            var uri = request.RequestUri!;
            if (request.Method == HttpMethod.Get) DataRequests.Enqueue(uri.AbsolutePath);
            var taipei = uri.AbsolutePath.EndsWith("/Taipei", StringComparison.Ordinal);
            var a = Stop("A", 1, 25.0);
            var b = Stop("B", 2, 25.01);
            object reply;
            if (request.Method == HttpMethod.Post) reply = new { access_token = "test", expires_in = 120 };
            else if (uri.AbsolutePath.Contains("/Alert/City/")) reply = Outage && taipei
                ? new[] { new { Title=Replay ? "【模擬測試】B取消停靠" : "B取消停靠",StartTime=now.AddMinutes(-1),EndTime=now.AddHours(1),
                    Scope=new { Routes=new[]{new { RouteName="2",Direction=Vague ? (int?)null : 0 }},
                        Stops=new[]{new { StopID=Vague ? null : "stop-B", StopName="B" }} } } }
                : Array.Empty<object>();
            else if (uri.AbsolutePath == "/api/maas/routing") reply = new { data = new { routes = Array.Empty<object>() } };
            else if (uri.AbsolutePath.EndsWith("/TRA/StationLiveBoard"))
                reply = new { StationLiveBoards = new[] { new { StationID = "1000", UpdateTime = now } } };
            else if (multi && uri.AbsolutePath.Contains("/StopOfRoute/City/"))
                reply = Enumerable.Range(0, 24).Select(i => Pattern(i.ToString(), $"P{i}", a, b)).ToArray();
            else if (uri.AbsolutePath.Contains("/Route/City/")) reply = new[] { new { RouteName = new { Zh_tw = "647" } },
                new { RouteName = new { Zh_tw = "648" } } };
            else if (uri.AbsolutePath.Contains("/StopOfRoute/City/")) reply = taipei
                ? new[] { Pattern("647", "647A", a, b), Pattern("648", "648A", a), Pattern("648", "648B", b), Pattern("649", "649A", a, b) }
                : new[] { Pattern("647", "647B", Stop("C", 1, 25.01), Stop("D", 2, 25.0)) };
            else if (uri.AbsolutePath.Contains("/EstimatedTimeOfArrival/City/"))
            {
                ArrivalQueries.Enqueue(Uri.UnescapeDataString(uri.PathAndQuery));
                if (FailArrivals) return Task.FromResult(new HttpResponseMessage(HttpStatusCode.ServiceUnavailable));
                if (multi) reply = Enumerable.Range(0, 23).Select(i => new { RouteName = new { Zh_tw = i.ToString() },
                    StopUID = "A", Direction = 0, EstimateTime = 240,
                    StopStatus = LastBus && taipei && i==2 ? 3 : 0, UpdateTime = now }).ToArray();
                else reply = new[] { new { RouteName = new { Zh_tw = "647" }, StopUID = "A", Direction = 0,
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
