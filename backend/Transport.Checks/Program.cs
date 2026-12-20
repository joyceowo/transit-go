using GreenWay;
using System.Text.Json;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Configuration;
using System.Net;
using System.Text;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Http;

static void Check(bool result, string title)
{
    if (!result) throw new Exception(title);
    Console.WriteLine("PASS " + title);
}

if (args is ["--detour-replay"] or ["--last-bus-replay"])
{
    // Local emulator check only. No production credentials, requests or persistence.
    await using var replay = WebApplication.CreateBuilder().Build();
    replay.MapGet("/replay-ready", () => "detour-replay");
    replay.MapGet("/api/v1/official/alerts/{system}", (string system) =>
    {
        if (system != "NTMC") return Results.Ok(new { source = "Tdx", rows = Array.Empty<object>() });
        var alert = CircularLine.Parse("""<a title="環狀線">Circular Line板橋往中和單向停駛</a>""",
            DateTimeOffset.UtcNow).Single();
        return Results.Ok(new { source = "NTMC", checkedAt = DateTimeOffset.UtcNow,
            rows = new[] { alert with { Title = "【模擬測試】" + alert.Title } } });
    });
    replay.MapPost("/api/v1/journey/realtime-board", () => BusPlanningCheck.ReplayDetour(args[0]=="--last-bus-replay"));
    await replay.RunAsync("http://127.0.0.1:5146");
    return;
}
if (args is ["--pressure", ..])
{
    await Pressure.Run(args.ElementAtOrDefault(1));
    return;
}
if (args is ["--load-node"])
{
    await LoadNode.Run();
    return;
}
if (args is ["--tdx-live", var baseUrl])
{
    Environment.ExitCode = await TdxLive.Check(baseUrl);
    return;
}
if (args.Contains("--infrastructure")) await Infrastructure.Check();
await OfflineCheck.Run();
await QuotaCheck.Run(args.Contains("--redis-quota"));
await BusPlanningCheck.Run();
var request = new JourneyRequest(new(25.01924, 121.43325), new(25.0339, 121.5645),
    Modes: ["BUS", "METRO"], Depart: DateTimeOffset.Parse("2026-12-11T08:10:00+08:00"));
var before = request.Depart!.Value.AddHours(-1);
var query = Maas.Query(request, 75, before);
Check(query.Contains("transit=5,6") && query.Contains("depart=2026-12-11T08:10:00") &&
    !query.Contains("arrival="), "Taipei departure and mode encoding");
var arriveQuery = Maas.Query(request with { Depart = null, Arrival = request.Depart }, 75, before);
Check(arriveQuery.Contains("arrival=") && !arriveQuery.Contains("depart="), "exclusive arrival query");
object Section(string mode, int start, int end, int meters = 0) => new
{
    transport = new { mode, name = mode },
    travelSummary = new { length = meters },
    departure = new { time = request.Depart.Value.AddMinutes(start).ToString("yyyy-MM-ddTHH:mm:ss"), place = new { name = "A" } },
    arrival = new { time = request.Depart.Value.AddMinutes(end).ToString("yyyy-MM-ddTHH:mm:ss"), place = new { name = "B" } }
};
var payload = JsonSerializer.SerializeToElement(new
{
    data = new
    {
        routes = new object[]{
    new {sections=new[]{Section("pedestrian",0,3,120),Section("Bus",3,10),Section("waiting",10,13),Section("MRT",13,19)}},
    new {total_price=25,sections=new[]{Section("Bus",5,25)}},
    new {total_price=5,sections=new[]{Section("Bus",-1,8)}},
    new {sections=new[]{Section("pedestrian",0,15,501),Section("MRT",15,30)}},
    new {sections=new[]{Section("cycle",0,2),Section("MRT",2,17)}}
}
    }
});
var options = Maas.Parse(payload, request, 75, before);
Check(options.Length == 2 && options[0].TransferCount == 1 && options[0].Legs[2].Mode == "WAIT", "parse transfer and reject invalid departure, walk, mode");
Check(options[0].Price == null && Maas.Parse(payload, request with { SortBy = "CHEAPEST" }, 75, before)[0].Price == 25, "unknown fare never sorts as free");
Check(Maas.Parse(payload, request with { Modes = ["BUS"] }, 75, before).Length == 1, "exclude non-bus connections");
Check(Maas.Parse(payload, request with { SortBy = "EASIEST" }, 75, before).First().TransferCount == 0, "fewest transfers");
var walks = JsonSerializer.SerializeToElement(new { data = new { routes = new[] {
    new { sections = new[] { Section("pedestrian",0,3,100), Section("Bus",3,12), Section("pedestrian",12,14,90) } },
    new { sections = new[] { Section("Bus",3,10), Section("pedestrian",10,12,120), Section("MRT",12,25) } }
} } });
var byWalk = Maas.Parse(walks, request with { SortBy = "LEAST_WALK" }, 75, before);
Check(byWalk.Select(p => p.WalkMeters).SequenceEqual([120, 190]) && byWalk.First().TransferCount == 1,
    "least walking counts transfer and last mile independently of transfers");
if (Array.IndexOf(args, "--replay") is int index && index >= 0)
{
    using var sample = JsonDocument.Parse(File.ReadAllText(args[index + 1]));
    var replay = Maas.Parse(sample.RootElement, request, 75, before);
    Check(replay.Any(r => r.TransferCount == 2), "live MaaS multi-modal response replay");
    Check(replay.SelectMany(r => r.Legs).SelectMany(l=>l.Waypoints).Any(p=>p.Scheduled!=null),
        "intermediate timetable for ride reminders");
    Check(replay.SelectMany(r => r.Legs).Any(l => l.Waypoints.Length > 2 && l.Waypoints[1].Lat != null &&
        l.Waypoints[1].Name.Length > 0), "MaaS intermediate stop name and position");
    foreach (var row in replay) Console.WriteLine($"{row.RouteTitle} {row.Departure:HH:mm} -> {row.Arrival:HH:mm}");
}
foreach (var r in Route.Supported.Skip(1))
{
    var visits = DemoFeed.Visits(r);
    var start = visits.First().Stop; var end = visits[1].Stop;
    var mock = new Boards(new DemoFeed(TimeProvider.System), new MemoryStops(true), TimeProvider.System, NullLogger<Boards>.Instance);
    Check(await mock.Serves(r, new(start.Lat, start.Lng), new(end.Lat, end.Lng), 500, default) &&
        await mock.Serves(r, new(end.Lat, end.Lng), new(start.Lat, start.Lng), 500, default) && !mock.Active.Any(),
        r.Number + " both directions without ETA polling");
}
using var stationSample = JsonDocument.Parse("""
    [{"StopUID":"TPE42","StopName":{"Zh_tw":"甲"},"StopPosition":{"PositionLat":25.1,"PositionLon":121.5}},
     {"StopUID":"TPE43","StopName":{"Zh_tw":"甲"},"StopPosition":{"PositionLat":25.1,"PositionLon":121.51}},
     {"StopUID":"TPE44","StopName":{"Zh_tw":"乙"},"StopPosition":{"PositionLat":0,"PositionLon":0}}]
    """);
var parsed = StationImport.Parse("TPE", stationSample.RootElement).ToArray();
Check(parsed.Length == 2 && parsed[0].StopUid == "TDX:BUS:TPE42" && parsed[1].StopUid != parsed[0].StopUid,
    "station import retains unique IDs and excludes invalid coordinates");
using var shapes = JsonDocument.Parse("""
    [{"RouteName":{"Zh_tw":"307"},"RouteUID":"A","Direction":0,"Geometry":"LINESTRING (121.5 25,121.501 25.002,121.51 25.01)"},
     {"RouteName":{"Zh_tw":"307"},"RouteUID":"B","SubRouteUID":"A","Direction":0,"Geometry":"LINESTRING (121.5 25,121.501 25.002,121.51 25.01)"},
     {"RouteName":{"Zh_tw":"307"},"SubRouteUID":"A","Direction":1,"Geometry":"LINESTRING(121.5 25,NaN 25)"}]
    """);
Check(OfficialTransit.ParseShape(shapes.RootElement, "307", "A", 0) is { Length: 3 } geometry &&
    geometry[1][0] == 121.501 && OfficialTransit.ParseShape(shapes.RootElement,"307","A",1).Length == 0 &&
    OfficialTransit.ParseShape(shapes.RootElement,"307","B",0).Length == 0, "bus shape preserves bends and rejects invalid or unrelated geometry");
var repeated = Demo.Stops[0] with { Seq = 9 };
var matches = StopSearch.Find([(Route.Supported[0], [..Demo.Stops, repeated, repeated]),
    (Route.Supported[2], [Demo.Stops[0]])], "台北車站(忠孝)");
Check(matches.Length == 4 && matches.Select(x => x.Id).Distinct().Count() == 2 &&
    matches.Select(x => x.Direction).Distinct().Count() == 2 && matches.Any(x => x.Seq == 9),
    "cross-route stop search handles repeated stops, cities, directions and punctuation");
using var railSample = JsonDocument.Parse("""
    [{"StationID":"V01","StationName":{"Zh_tw":"紅樹林"},"StationPosition":{"PositionLat":25.15,"PositionLon":121.45}}]
    """);
Check(StationImport.Parse("NTDLRT",railSample.RootElement).Single().Mode == "LIGHT_RAIL" &&
    StationImport.Parse("NTALRT",railSample.RootElement).Single().Mode == "LIGHT_RAIL" &&
    StationImport.Parse("TYMC",railSample.RootElement).Single().Mode == "METRO", "regional station modes");
var route = Route.Supported[0];
var clock = new Clock();
var feed = new Fake(clock);
var store = new MemoryStops(false);
var boards = new Boards(feed, store, clock, NullLogger<Boards>.Instance);
await Task.WhenAll(Enumerable.Range(0, 20).Select(_ => boards.Get(route, default)));
Check(feed.Calls == 1, "20 concurrent reads use one upstream request");
var nearby = await store.Search(25.0464, 121.517, 100, default);
Check(nearby.Length == 2 && nearby[0].WalkMeters == 0, "opposite stops retained, distant stops excluded");
var first = await boards.Get(route, default);
var a = new Point(25.0464, 121.517);
var b = new Point(25.0449, 121.523);
Check(Planner.Direct(first, a, b, 100, 75).Length == 1, "direct trip finds downstream stop only");
var sequence = JsonSerializer.SerializeToElement(Planner.Direct(first, a, b, 100, 75)[0]).GetProperty("waypoints");
Check(sequence.GetArrayLength() == 2 && sequence[0].GetProperty("Lat").GetDouble() == a.Lat &&
    sequence[1].GetProperty("Lng").GetDouble() == b.Lng, "direct sequence retains matching direction and coordinates");
Check(Planner.Direct(first, b, a, 100, 75).Length == 0, "reject reverse sequence and opposite direction");
Check(Planner.Direct(first, a, new Point(25.04, 121.52), 100, 75).Length == 0, "destination outside radius");
var tight = first with { Stops = first.Stops.Select(r => r with { EtaSeconds = 59 }).ToArray() };
Check(JsonSerializer.SerializeToElement(Planner.Direct(tight, a, b, 100, 75)[0]).GetProperty("catchability").GetProperty("status").GetString() == "MISSED",
    "do not round up an insufficient boarding margin");
Check(first.Stops.First().EtaSeconds == 240 && first.Stops.Last().EtaSeconds == null, "directions isolated");
clock.Add(31);
var fallback = await boards.Get(route, default);
Check(fallback.Fallback && fallback.Stops.First().Status == "CACHED", "temporary failure uses valid cache");
clock.Add(60);
var expired = await boards.Get(route, default, false);
Check(expired.Stops.All(s => s.Status == "STALE" && s.EtaSeconds == null), "expired data hides ETA");
clock.Add(121);
Check(!boards.Active.Any(), "refresh stops after three idle minutes");
await boards.Get(route, default, user: false);
Check(!boards.Active.Any(), "one-shot widget query leaves polling idle");
Check(Planner.Pick(4, [2, 5, 10]) == (5, "TIGHT"), "skip first train and include buffer");
Check(Planner.Pick(5, [1, 3, 5]).Eta == null, "no catchable departure");
Check(Planner.Pick(2, [8, 4]) == (4, "CATCHABLE"), "sort before selecting");
var handler = new Stub();
using var client = new HttpClient(handler) { BaseAddress = new Uri("https://example.invalid/") };
var config = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
{
    ["Tdx:ClientId"] = "mock",
    ["Tdx:ClientSecret"] = "mock"
}).Build();
var tdx = new TdxFeed(client, config, clock);
await tdx.Times(route, default);
await tdx.Times(route, default);
Check(handler.Grants == 1, "reuse access token");
clock.Add(61);
await tdx.Times(route, default);
Check(handler.Grants == 2, "renew before expiry");
handler.Reject = true;
await tdx.Times(route, default);
Check(handler.Grants == 3, "refresh once on 401");
clock.Add(61);
handler.ThrottleGrant = true;
for (int attempt = 0; attempt < 2; attempt++)
{
    try
    {
        await tdx.Times(route, default);
        throw new Exception("Expected TDX token cooldown");
    }
    catch (HttpRequestException ex) when (ex.StatusCode == HttpStatusCode.TooManyRequests) { }
}
Check(handler.Grants == 4, "token endpoint 429 suppresses subsequent upstream calls");
clock.Add(31);
await tdx.Times(route, default);
Check(handler.Grants == 5, "TDX resumes after token Retry-After");
await RailResponseCheck.Run();
var sharedRail = new RailBoards(tdx, clock, NullLogger<RailBoards>.Instance);
var stationReads = await Task.WhenAll(new[] { "1000", "1020", "ALL", "1000" }
    .Select(id => sharedRail.Snapshot("TRA", id, default)));
Check(handler.NetworkBoards == 1 && stationReads[0].Rows.Single().StationId == "1000" &&
    stationReads[1].Rows.Single().StationId == "1020" && stationReads[2].Rows.Length == 2,
    "concurrent TRA station and transfer reads share a single network snapshot");
try
{
    await sharedRail.Snapshot("TRTC", "BL12", default);
    throw new Exception("Empty quota should suppress the next request");
}
catch (HttpRequestException e) when (e.StatusCode == HttpStatusCode.TooManyRequests) { }
Check(tdx.RetrySeconds == 26, "cold station propagates the quota reset deadline");
clock.Add(26);
Check(!(await sharedRail.Snapshot("TRTC", "BL12", default)).Failed,
    "station recovers at the shared reset without an extra cooldown");
clock.Add(5);
await sharedRail.Snapshot("TRA", "1000", default);
Check(handler.NetworkBoards == 2, "TRA refresh resumes after RateLimit-Reset");
clock.Add(31);
handler.MaasReplies.Enqueue(JsonSerializer.Serialize(new
{
    data = new { routes = new[] { new { sections = new[] { Section("Bus", -1, 8) } } } }
}));
handler.MaasReplies.Enqueue(JsonSerializer.Serialize(new
{
    data = new { routes = new[] { new { sections = new[] { Section("Bus", 5, 25) } } } }
}));
var maas = new Maas(tdx, new ClockAt(before));
var recovered = (await maas.Get(request, 75, default)).Single();
Check(recovered.Departure == request.Depart!.Value.AddMinutes(5) && handler.MaasReplies.Count == 0,
    "retry early MaaS results and enforce the original departure");

// Validate schedule lifetime independently from live arrival refreshes.
var scheduleClock = new ClockAt(request.Depart.Value);
var immediateRequest = request with { Depart = null };
var scheduleService = new Maas(tdx, scheduleClock);
foreach (var minute in new[] { 3, 10 })
    handler.MaasReplies.Enqueue(JsonSerializer.Serialize(new
    {
        data = new { routes = new[] { new { sections = new[] { Section("Bus", minute, minute + 10) } } } }
    }));
await scheduleService.Get(immediateRequest, 75, default);
scheduleClock.Add(70);
var reusable = await scheduleService.Get(immediateRequest, 75, default);
Check(reusable.Length == 1 && handler.MaasReplies.Count == 1, "reuse catchable plan beyond an ETA refresh");
scheduleClock.Add(120);
var replacement = await scheduleService.Get(immediateRequest, 75, default);
Check(replacement.Length == 1 && handler.MaasReplies.Count == 0, "replan after the cached departure");

using var timetable = JsonDocument.Parse("""
    [{"RouteID":"BL-1","DestinationStationName":{"Zh_tw":"頂埔"},
      "ServiceDay":{"ServiceTag":"平日","Monday":true,"NationalHolidays":false},
      "Timetables":[{"DepartureTime":"06:00"}]},
     {"RouteID":"BL-1","DestinationStationName":{"Zh_tw":"頂埔"},
      "ServiceDay":{"ServiceTag":"假日","Monday":false,"NationalHolidays":true},
      "Timetables":[{"DepartureTime":"06:08"},{"DepartureTime":"24:20"}]}]
    """);
var monday = new DateOnly(2026, 12, 14);
Check(OfficialTransit.ParseMetroSchedule(timetable.RootElement, monday).Single().Time == "06:00" &&
    OfficialTransit.ParseMetroSchedule(timetable.RootElement, monday, holiday: true).Select(r => r.Time)
        .SequenceEqual(new[] { "06:08", "24:20" }), "official metro weekday, holiday and after-midnight times");

var platformTable = JsonDocument.Parse("""
    [{"RouteID":"BL-1","DestinationStationName":{"Zh_tw":"頂埔"},"Direction":1,
      "Timetables":[{"DepartureTime":"00:09","Platform":2},{"DepartureTime":"06:03"},{"DepartureTime":"23:59"}]}]
    """);
var platformRows = OfficialTransit.ParseMetroSchedule(platformTable.RootElement,monday);
Check(platformRows.Select(r=>r.Time).SequenceEqual(new[]{"06:03","23:59","00:09"}) &&
    platformRows.Last() is { Platform:"2", Direction:1 } &&
    OfficialTransit.FirstLastFromSchedule(platformRows).Single().End=="00:09",
    "metro platform, direction and midnight service order");
var traNight = JsonDocument.Parse("""
    {"TrainTimetables":[{"TrainInfo":{"TrainNo":"63","Direction":1,"EndingStationName":"新竹"},
      "StopTimes":[{"StationID":"0990","DepartureTime":"23:54:00"},{"StationID":"1000","ArrivalTime":"23:59","DepartureTime":"00:01:00"}]},
      {"TrainInfo":{"TrainNo":"62","Direction":0,"EndingStationName":"基隆"},
      "StopTimes":[{"StationID":"1000","DepartureTime":"00:07:00"}]}]}
    """);
Check(OfficialTransit.ParseTrainSchedule(traNight.RootElement,"1000") is
    [{TrainNo:"62",Direction:0,DayOffset:0},{TrainNo:"63",Direction:1,DayOffset:1}],
    "TRA distinguishes midnight crossing from early origin by station sequence");
var nightBus = JsonDocument.Parse("""
    [{"RouteName":"212夜","SubRouteName":"212夜","Direction":0,
      "Timetables":[{"DepartureTime":"00:20"},{"DepartureTime":"23:00"},{"DepartureTime":"23:20","ServiceDay":{"Monday":false}}]},
     {"RouteName":"212","Direction":0,"Timetables":[{"DepartureTime":"23:40"}]}]
    """);
Check(OfficialTransit.ParseBusSchedule(nightBus.RootElement,"212夜",monday) is
    [{Time:"23:00"},{Time:"00:20"}],"night route isolates daytime variants, service days and rollover");
var regionalDepartures = new[]
{
    new OfficialDeparture("淡海輕軌", "崁頂", "00:31"),
    new OfficialDeparture("淡海輕軌", "崁頂", "06:14"),
    new OfficialDeparture("淡海輕軌", "淡水漁人碼頭", "23:55"),
    new OfficialDeparture("淡海輕軌", "淡水漁人碼頭", "06:24")
};
var regionalLimits = OfficialTransit.FirstLastFromSchedule(regionalDepartures);
Check(regionalLimits is [{ Time: "06:14", End: "00:31" }, { Time: "06:24", End: "23:55" }],
    "regional first and last trains preserve each destination and service day across midnight");
var airportLimits = JsonDocument.Parse("""
    [{"StationID":"A1","TrainType":2,"DestinationStationName":{"Zh_tw":"機場第二航廈站"},
      "FirstTrainTime":"06:08","LastTrainTime":"23:38","ServiceDay":{"Monday":true}},
     {"StationID":"A12","TrainType":1,"TripHeadSign":"往台北車站",
      "FirstTrainTime":"06:12","LastTrainTime":"23:55","ServiceDay":{"Monday":true}}]
    """).RootElement;
Check(OfficialTransit.ParseFirstLast(airportLimits, "TYMC", "A1", new DateOnly(2026, 12, 14), false).Single()
    is { Service: "直達車", Time: "06:08", End: "23:38" }, "airport first and last trains use the selected station and train type");

var regionalLive = JsonDocument.Parse("""
    [{"StationID":"K09","TripHeadSign":"往雙城","ServiceStatus":0,"EstimateTime":120,
      "SrcUpdateTime":"2026-12-14T10:00:00+08:00","UpdateTime":"2026-12-14T10:00:20+08:00"},
     {"StationID":"K09","TripHeadSign":"往十四張","ServiceStatus":0,"EstimateTime":200,
      "SrcUpdateTime":"2026-10-07T11:09:13+08:00","UpdateTime":"2026-12-14T10:00:20+08:00"},
     {"StationID":"K01","TripHeadSign":"往十四張","ServiceStatus":0,"EstimateTime":120,
      "SrcUpdateTime":"2026-12-14T10:00:00+08:00","UpdateTime":"2026-12-14T10:00:20+08:00"}]
    """).RootElement;
Check(OfficialTransit.ParseRegionalArrivals(regionalLive, "NTALRT", "K09", DateTimeOffset.Parse("2026-12-14T10:00:20+08:00"))
    .Single() is { Destination: "雙城", EtaSeconds: 100 },
    "regional live trains discard wrong stations and old source timestamps despite a fresh TDX timestamp");
using var airportLive = JsonDocument.Parse("""
    [{"StationID":"A1","TripHeadSign":"往機場第二航廈站","ServiceStatus":0,"EstimateTime":6,
      "SrcUpdateTime":"2026-12-14T11:59:02+08:00","UpdateTime":"2026-12-14T11:59:10+08:00"},
     {"StationID":"A1","TripHeadSign":"往機場第二航廈站","ServiceStatus":0,"EstimateTime":21,
      "SrcUpdateTime":"2026-12-14T11:59:02+08:00","UpdateTime":"2026-12-14T11:59:10+08:00"},
     {"StationID":"A1","TripHeadSign":"往老街溪站","ServiceStatus":0,"EstimateTime":2147483647,
      "SrcUpdateTime":"2026-12-14T11:59:02+08:00","UpdateTime":"2026-12-14T11:59:10+08:00"}]
    """);
Check(OfficialTransit.ParseRegionalArrivals(airportLive.RootElement, "TYMC", "A1",
    DateTimeOffset.Parse("2026-12-14T11:59:25+08:00")).Select(row => row.EtaSeconds)
    .SequenceEqual(new int?[] { 337, 1237 }),
    "airport LiveBoard converts minutes to seconds before subtracting source age");
using var notices = JsonDocument.Parse("""
    {"Alerts":[{"AlertID":"0","Title":"正常營運"},
     {"AlertID":"1","Title":"已結束","EndTime":"2026-12-13T08:00:00+08:00"},
     {"AlertID":"2","Title":"預定通阻","StartTime":"2026-12-15T08:00:00+08:00",
      "Scope":{"Stations":[{"StationName":"大武"},{"StationName":{"Zh_tw":"瀧溪"}}]}}]}
    """);
Check(OfficialTransit.ParseAlerts(notices.RootElement, true, new DateTimeOffset(2026, 12, 14, 0, 0, 0, TimeSpan.Zero))
    .Single().Affected.SequenceEqual(new[] { "大武", "瀧溪" }), "official alerts omit expired and normal placeholders and retain affected stations");

using var outages = JsonDocument.Parse("""
    {"Alerts":[
      {"Title":"板南線停駛","StartTime":"2026-12-13T08:00:00+08:00","Scope":{"Lines":[{"LineName":{"Zh_tw":"板南線"}}]}},
      {"Title":"松山不停靠","StartTime":"2026-12-13T08:00:00+08:00","Scope":{"Stations":[{"StationName":"松山"}]}},
      {"Title":"部分停駛","StartTime":"2026-12-13T08:00:00+08:00","Scope":{"Stations":[{"StationName":"松山"}]}},
      {"Title":"停駛","StartTime":"2026-12-13T08:00:00+08:00","Scope":{"Trains":[{"TrainNo":"123"}],"Stations":[{"StationName":"松山"}]}}
    ]}
    """);
var rules = OfficialTransit.ParseAlerts(outages.RootElement, true, DateTimeOffset.Parse("2026-12-14T00:00:00Z"));
Check(rules[0].Restriction is { Kind: "closed", Lines: ["板南線"] } &&
      rules[1].Restriction is { Kind: "skip", Stations: ["松山"] } &&
      rules.Skip(2).All(r => r.Restriction == null), "only explicit rail closures and skipped stations restrict network routing");
var transferTime = new DateTimeOffset(2026, 12, 13, 18, 0, 0, TimeSpan.FromHours(8));
var scheduled = transferTime.AddMinutes(2);
var liveTrain = new TransferObservation(scheduled.AddMinutes(4), transferTime, "TDX_TRA", true);
Check(TransferPlanner.Assess(scheduled, transferTime, 150, false, liveTrain).Status == "CATCHABLE" &&
    TransferPlanner.Assess(scheduled, transferTime, 150, false,
        liveTrain with { ObservedAt = transferTime.AddSeconds(-91) }).Status == "MISSED",
    "transfer includes matching train delay only while fresh");
Check(TransferPlanner.Assess(scheduled, transferTime, 150, false,
    liveTrain with { Exact = false, Source = "TDX_BUS" }).Status == "MISSED",
    "a later bus ETA cannot be treated as a delay to the booked bus");
var missedBoard = new Point(25.04, 121.51, "A");
var missedTrip = new TransferService("BUS", "307", "", "", missedBoard, new(25.05, 121.52), scheduled);
Plan Alternative(string service, int minutes)
{
    var depart = transferTime.AddMinutes(minutes);
    return new("next", service, depart, depart.AddMinutes(10), 10, 0, 0, null,
        [new("BUS", service, "A", "B", "", depart, depart.AddMinutes(10), 0, 1,
            [new("A", 25.04, 121.51, "station"), new("B", 25.05, 121.52, "station")])]);
}
Check(!TransferPlanner.CanOffer(Alternative("307", 2), missedTrip, transferTime, transferTime, 75) &&
    !TransferPlanner.CanOffer(Alternative("235", 2), missedTrip, transferTime.AddSeconds(100), transferTime, 75) &&
    TransferPlanner.CanOffer(Alternative("307", 6), missedTrip, transferTime.AddSeconds(100), transferTime, 75),
    "transfer alternatives exclude the missed service and honor boarding readiness");

var parallelTrain = Alternative("TRA", 2);
var missedTrain = missedTrip with { Mode = "TRA", Name = "TRA", ServiceNumber = "129" };
Check(TransferPlanner.CanOffer(parallelTrain with { Legs = [parallelTrain.Legs[0] with { Mode = "TRA", ServiceNumber = "131" }] },
    missedTrain, transferTime, transferTime, 75), "different TRA trains can depart the same minute");
using var transferDay = JsonDocument.Parse("""
    {"TrainTimetables":[{"TrainInfo":{"TrainNo":"129","Direction":1,"SuspendedFlag":0},
      "StopTimes":[{"StationID":"1010","StationName":{"Zh_tw":"松山"},"DepartureTime":"23:53","SuspendedFlag":0},
      {"StationID":"1000","StationName":{"Zh_tw":"臺北"},"DepartureTime":"00:03","SuspendedFlag":0},
      {"StationID":"1020","StationName":{"Zh_tw":"板橋"},"ArrivalTime":"00:11","SuspendedFlag":0}]},
      {"TrainInfo":{"TrainNo":"130","Direction":1,"SuspendedFlag":0},
      "StopTimes":[{"StationID":"1000","StationName":{"Zh_tw":"臺北"},"DepartureTime":"24:03","SuspendedFlag":0},
      {"StationID":"1020","StationName":{"Zh_tw":"板橋"},"ArrivalTime":"24:19","SuspendedFlag":1}]}]}
    """);
var afterMidnight = new TransferService("TRA", "基隆-嘉義", "嘉義", null, new(25.04, 121.51, "台北車站"),
    new(25.01, 121.46, "板橋"), transferTime.AddHours(6).AddMinutes(3), transferTime.AddHours(6).AddMinutes(11));
var operatingDay = new DateOnly(2026, 12, 13);
var matchedTrip = TransferRailTimetable.Find(transferDay.RootElement, operatingDay, afterMidnight).Single();
Check(TransferRailTimetable.Find(transferDay.RootElement, operatingDay, afterMidnight with
    { Arrival = afterMidnight.Arrival!.Value.AddSeconds(30) }).Single().AlightArrival == afterMidnight.Arrival,
    "use official arrival seconds when itinerary matches the same minute");
Check(matchedTrip is { TrainNo: "129", BoardId: "1000", Suspended: false } &&
    TransferRailTimetable.Find(transferDay.RootElement, operatingDay, afterMidnight with { Arrival = null }).Length == 0 &&
    TransferRailTimetable.Find(transferDay.RootElement, operatingDay, afterMidnight with { ServiceNumber = "130", Arrival = null })
        .Single().Suspended == true, "match missing train numbers with both stop times across midnight and detect a cancelled stop");
var tripLeg = new Leg("TRA","區間","台北車站","板橋","嘉義",afterMidnight.Departure,
    afterMidnight.Arrival!.Value,0,0,[],"129");
OfficialAlert TripNotice(string title, string trainNo="129", int direction=1,
    string date="2026-12-13", string station="1020") =>
    OfficialTransit.ParseAlerts(JsonSerializer.SerializeToElement(new { Alerts = new[] { new {
        AlertID="a", Title=title, StartTime=tripLeg.Depart.AddMinutes(-1), EndTime=tripLeg.Arrive.AddMinutes(1),
        Scope=new { Trains=new[]{new {TrainNo=trainNo,Direction=direction,TrainDate=date}},
            Stations=new[]{new {StationID=station}} }
    }}}), true, tripLeg.Depart).Single();
var cancellation = TripNotice("取消停靠");
TransferLegCheck? Impact(OfficialAlert notice) => TransferAvailability.TrainAlert([notice],tripLeg,matchedTrip,1);
Check(Impact(cancellation) is {Status:"SUSPENDED", TrainNo:"129"} &&
    Impact(TripNotice("停駛","1290")) == null && Impact(TripNotice("停駛",direction:0)) == null &&
    Impact(TripNotice("停駛",date:"2026-12-14")) == null &&
    Impact(TripNotice("取消停靠",station:"1010")) == null &&
    Impact(cancellation with { EndsAt=tripLeg.Arrive }) == null &&
    Impact(cancellation with { StartsAt=tripLeg.Arrive.AddSeconds(1) }) == null,
    "TRA disruption matches exact train, origin date across midnight, direction, endpoint and event time");
Check(Impact(TripNotice("部分停駛"))?.Status=="AVOID" &&
    Impact(TripNotice("恢復行駛，取消停駛"))==null &&
    TransferAvailability.TrainAlert([cancellation],tripLeg,null,1)?.Status=="AVOID" &&
    TransferAvailability.TrainAlert([TripNotice("部分停駛"),cancellation],tripLeg,matchedTrip,1)?.Status=="SUSPENDED" &&
    !TransferAvailability.Blocks(TripNotice("停駛","130"),tripLeg,"129",[]),
    "TRA caution cannot close a line or override confirmed cancellation");
var departureRows = OfficialTransit.ParseTrainSchedule(transferDay.RootElement, "1000");
var checkedRows = OfficialTransit.CheckDepartures(departureRows, [TripNotice("取消停靠",station:"1000")],
    operatingDay,"1000");
Check(checkedRows.Single(x=>x.TrainNo=="129").TrainAlert?.Status=="SUSPENDED" &&
    checkedRows.Single(x=>x.TrainNo=="130").TrainAlert==null &&
    departureRows.All(x=>x.TrainAlert==null) &&
    OfficialTransit.CheckDepartures(departureRows,[cancellation],operatingDay,"1000").All(x=>x.TrainAlert==null),
    "TRA station notice affects only the matched boarding departure, leaving offline rows unchanged");
var nearDeparture = afterMidnight.Departure.AddMinutes(-1);
var boardRows = new[] {
    new RailRow("1000", "臺北", "自強", "嘉義", nearDeparture, null, "00:03:00", 2, null, "129", 1),
    new RailRow("1000", "臺北", "自強", "嘉義", nearDeparture, null, "00:03:00", 5, null, "130", 1),
    new RailRow("1000", "臺北", "自強", "嘉義", nearDeparture, null, "00:03:00", 7, null, "129", 0)
};
Check(TransferRailTimetable.Live(matchedTrip, boardRows, nearDeparture)
    is { Exact: true, ServiceNumber: "129" } exactMatch && exactMatch.Departure == afterMidnight.Departure.AddMinutes(2),
    "live train delay requires identical number, direction, station and departure");
var scheduledArrival = matchedTrip.Departure.AddMinutes(-1);
Check(TransferPlanner.ArrivalEstimate(matchedTrip, scheduledArrival, boardRows, nearDeparture)?.Departure ==
    scheduledArrival.AddMinutes(2) &&
    TransferPlanner.ArrivalEstimate(matchedTrip, scheduledArrival, boardRows, nearDeparture.AddSeconds(91)) == null,
    "incoming train uses matching live delay at transfer station, rejects stale observations");

using var stopsAlert = JsonDocument.Parse("""
    [{"AlertID":"1","Title":"A 雙向取消停靠","StartTime":"2026-12-13T18:01:00+08:00","EndTime":"2026-12-13T18:20:00+08:00",
      "Scope":{"Stops":[{"StopID":"official-A","StopName":{"Zh_tw":"A"}}]}},
     {"AlertID":"2","Title":"307停駛","StartTime":"2026-12-13T18:01:00+08:00","EndTime":"2026-12-13T18:20:00+08:00",
      "Scope":{"Routes":[{"RouteName":{"Zh_tw":"307"},"Direction":0}]}}]
    """);
var noticesDuringTransfer = OfficialTransit.ParseAlerts(stopsAlert.RootElement, false, transferTime);
var yellowHtml = """<a href="/x" title="環狀線">環狀線<br/>Circular Line<hr><i></i>全線停駛</a>""";
Check(CircularLine.Parse(yellowHtml, transferTime).Single().Restriction is { Kind:"closed", Lines:["環狀線"] } &&
      CircularLine.Parse(yellowHtml.Replace("全線停駛","全線正常運作"), transferTime).Length == 0 &&
      CircularLine.Parse(yellowHtml.Replace("全線停駛","部分區間停駛"), transferTime).Single().Restriction == null,
      "circular line closes only on explicit whole-line outage");
var boardAt = transferTime.AddMinutes(2);
var firstStop = new BoardRow("TPEA","A",0,"",1,"pattern",60,boardAt,"OK",25,121,"official-A");
var lastStop = firstStop with { StopUid = "TPEB", Name = "B", Seq = 2, StopId = "official-B" };
var finalStop = firstStop with {Status="SERVICE_ENDED", EtaSeconds=null};
var nightLeg = new Leg("BUS","260","A","B","",boardAt,boardAt.AddMinutes(8),0,1,
    [new("A",25,121,"stop"),new("B",25,121,"stop")], City:"TPE");
var endedBoard = new Board("Tdx","Taipei:260",boardAt,false,[finalStop,lastStop]);
Check(Planner.BusRestriction("260",finalStop,lastStop,boardAt,[])=="A末班車已過" &&
    Planner.BusRestriction("260",firstStop,lastStop with { Status="SERVICE_ENDED" },boardAt,[])==null &&
    Planner.ServiceEnded(nightLeg,[endedBoard],boardAt) &&
    !Planner.ServiceEnded(nightLeg with { Name="260區" },[endedBoard],boardAt) &&
    !Planner.ServiceEnded(nightLeg with { City="NWT" },[endedBoard],boardAt) &&
    !Planner.ServiceEnded(nightLeg,[endedBoard],boardAt.AddMinutes(2)) &&
    !Planner.ServiceEnded(nightLeg with { Depart=boardAt.AddDays(1) },[endedBoard],boardAt),
    "last bus rerouting matches boarding stop and service, ignores stale data and next day");
Check(Planner.BusRestriction("885",firstStop,lastStop,boardAt,noticesDuringTransfer) != null &&
    Planner.BusRestriction("885",firstStop with { StopId="other" },lastStop,boardAt,noticesDuringTransfer) == null &&
    Planner.BusRestriction("885",firstStop,lastStop,boardAt.AddMinutes(20),noticesDuringTransfer) == null &&
    Planner.BusRestriction("885",firstStop,lastStop with { Status="SKIPPED" },boardAt,[]) != null &&
    Planner.BusRestriction("885",firstStop,lastStop with { Status="STALE" },boardAt,[]) == null,
    "direct bus boarding, alighting, distinct same-name stops, expiration and stale data");
var verifiedBus = new[] { (0, new TransferBusStop("official-A", "A", 25.04, 121.51, 1),
    new TransferBusStop("official-B", "B", 25.05, 121.52, 2)) };
var busLeg = Alternative("307", 6).Legs.Single();
RailRestriction? Yellow(string status) =>
    CircularLine.Parse(yellowHtml.Replace("全線停駛",status),transferTime).Single().Restriction;
var section = Yellow("板橋站至中和站區間雙向停駛");
Check(CircularLine.Parse(yellowHtml.Replace("全線停駛","部分區間停駛"),transferTime).Single().AvoidIfPossible &&
    !CircularLine.Parse(yellowHtml.Replace("全線停駛","部分區間停駛已恢復"),transferTime).Single().AvoidIfPossible,
    "unspecified partial outage requests a precautionary bypass only while disrupted");
Check(section is { Kind:"section", Stations:["中和","橋和","中原","板新","板橋"] } &&
    Yellow("Y12～Y16暫停營運")!.Stations.SequenceEqual(section.Stations) &&
    CircularLine.Blocks(section,busLeg with { From="Y20",To="大坪林" }) == true &&
    CircularLine.Blocks(section,busLeg with { From="中原",To="板新" }) == true &&
    CircularLine.Blocks(section,busLeg with { From="景安",To="中和" }) == false &&
    CircularLine.Blocks(section,busLeg with { From="板橋",To="幸福" }) == false &&
    Yellow("中和至板橋取消停駛") == null && Yellow("未知至板橋停駛") == null,
    "circular partial suspension checks track overlap and preserves turnbacks");
var vague = noticesDuringTransfer[0] with { Title="A取消停靠",
    Scope=JsonSerializer.SerializeToElement(new { Routes=new[]{new { RouteName="307" }},Stops=new[]{new { StopName="A" }} }) };
Check(TransferAvailability.BusImpact(vague,busLeg,verifiedBus) == "AVOID" &&
    TransferAvailability.BusImpact(vague,busLeg with { ServiceNumber="307區",Name="307區" },verifiedBus) == null &&
    TransferAvailability.BusImpact(vague with { Title="A恢復停靠" },busLeg,verifiedBus) == null &&
    TransferAvailability.BusImpact(vague with { EndsAt=busLeg.Depart },busLeg,verifiedBus) == null &&
    TransferAvailability.BusImpact(vague with { Scope=JsonSerializer.SerializeToElement(
        new { Stops=new[]{new { StopUID="TPEA",StopName="A" }} }) },busLeg,
        [(0,verifiedBus[0].Item2 with { Uid="TPEA" },verifiedBus[0].Item3)]) == "SUSPENDED",
    "uncertain alert avoids only matching route, respects time, recovery and stop UID");
var oneDirection = CircularLine.Parse(yellowHtml.Replace("全線停駛","Y12至Y16區間往大坪林方向停駛"),transferTime).Single().Restriction;
Check(oneDirection is { Kind:"oneWay" } &&
      CircularLine.Blocks(oneDirection,busLeg with { From="板橋",To="中和" }) == true &&
      CircularLine.Blocks(oneDirection,busLeg with { From="中和",To="板橋" }) == false &&
      CircularLine.Blocks(oneDirection,busLeg with { From="幸福",To="板橋" }) == false &&
      CircularLine.Parse(yellowHtml.Replace("全線停駛","板橋至中和單向停駛"),transferTime).Single().Restriction == null,
      "Y line directional closure is limited to intersecting segments in the stated direction");
var plain = new OfficialAlert("公車307部分停駛", "", transferTime, null, null, null, []);
Check(TransferAvailability.BusImpact(plain,busLeg,verifiedBus)=="AVOID" &&
      TransferAvailability.BusImpact(plain with {Title="307區部分停駛"},busLeg,verifiedBus)==null &&
      TransferAvailability.BusImpact(plain with {Title="307部分停駛已恢復"},busLeg,verifiedBus)==null &&
      TransferAvailability.BusImpact(plain with {Title="部分路線停駛"},busLeg,verifiedBus)==null,
      "text-only route warnings are advisory and distinguish route variants and recovery");
Check(TransferAvailability.Blocks(noticesDuringTransfer[0], busLeg, null, verifiedBus) &&
    !TransferAvailability.Blocks(noticesDuringTransfer[0], busLeg, null,
        [(0, verifiedBus[0].Item2 with { Id = "another-direction-A" }, verifiedBus[0].Item3)]) &&
    TransferAvailability.Blocks(noticesDuringTransfer[1], busLeg, null, verifiedBus) &&
    !TransferAvailability.Blocks(noticesDuringTransfer[1], busLeg, null,
        [(1, verifiedBus[0].Item2, verifiedBus[0].Item3)]) &&
    !TransferAvailability.Blocks(noticesDuringTransfer[1], Alternative("307", 20).Legs.Single(), null, verifiedBus),
    "restrict cancellation to exact stop, route, direction and active window");

var metro = RailBoards.Parse(JsonDocument.Parse("""
    [{"StationID":"BL12","LineName":{"Zh_tw":"板南線"},"DestinationStationName":{"Zh_tw":"頂埔"},
    "ServiceStatus":0,"EstimateTime":123,"UpdateTime":"2026-12-10T08:00:00+08:00"}]
    """).RootElement, true).Single();
var train = RailBoards.Parse(JsonDocument.Parse("""
    {"StationLiveBoards":[{"StationID":"1000","TrainTypeName":{"Zh_tw":"區間"},"TrainNo":"1142",
    "ScheduleDepartureTime":"08:15:00","DelayTime":3,"UpdateTime":"2026-12-10T08:00:00+08:00"}]}
    """).RootElement, false).Single();
Check(metro.Due == metro.UpdatedAt.AddSeconds(123) && metro.Destination == "頂埔", "TRTC live board parsing");
Check(train.Service == "區間 1142" && train.DelayMinutes == 3 && train.Scheduled == "08:15:00", "TRA envelope and delay");
var overnight = JsonSerializer.SerializeToElement(RailBoards.Project(train with { Scheduled = "23:59:00" }, train.UpdatedAt));
Check(overnight.GetProperty("estimatedDeparture").GetString() == "次日 00:02" &&
    JsonSerializer.SerializeToElement(RailBoards.Project(train, train.UpdatedAt.AddSeconds(91)))
        .GetProperty("estimatedDeparture").ValueKind == JsonValueKind.Null, "fresh TRA estimated departure rolls over midnight");
var fleet = OfficialTransit.ParseFleet(JsonDocument.Parse("""
    [{"PlateNumb":"A","IsLowFloor":1,"HasLiftOrRamp":1,"IsElectric":0},
     {"PlateNumb":"B","VehicleType":1},{"PlateNumb":"C","IsLowFloor":1},{"PlateNumb":"C","IsLowFloor":0}]
    """).RootElement);
Check(fleet["A"] == new Equipment(true, true, false) && fleet["B"].LowFloor == null && !fleet.ContainsKey("C"),
    "use explicit low floor flag only and exclude ambiguous plates");
Check(JsonSerializer.SerializeToElement(RailBoards.Project(train, train.UpdatedAt.AddSeconds(91))).GetProperty("delayMinutes").ValueKind == JsonValueKind.Null,
    "stale train delay suppressed");
Check(!RailBoards.Valid("TRA", "BL12") && !RailBoards.Valid("TRTC", "1000"), "rail station whitelist");

var instant = DateTimeOffset.Parse("2026-12-11T08:00:00+08:00");
object Gps(string plate, string number, int age, int duty = 0, double lat = 25.04) => new {
    PlateNumb = plate, RouteName = new { Zh_tw = number }, GPSTime = instant.AddSeconds(-age),
    BusPosition = new { PositionLat = lat, PositionLon = 121.52 }, Direction = 1, DutyStatus = duty, SubRouteUID = "TPE1"
};
var gps = JsonSerializer.SerializeToElement(new[] {
    Gps("ok","307",60), Gps("ok","307",5), Gps("expired","307",91), Gps("other","307區",0),
    Gps("ended","307",0,2), Gps("zero","307",0,0,0), Gps("future","307",-20)
});
var vehicle = LiveDetails.ParseVehicles(gps, "307", instant).Single();
Check(vehicle.Plate == "ok" && vehicle.Direction == 1 && vehicle.UpdatedAt == instant.AddSeconds(-5)
    && vehicle.Pattern == "TPE1", "GPS filters route, status, coordinates, age and duplicates");
var crowd = new Crowd("BL12", "頂埔", "2", null, [1, 2, 3, 4, 0, 5], instant);
var filtered = LiveDetails.FilterCrowds([crowd, crowd with { StationId = "BL11" },
    crowd with { UpdatedAt = instant.AddSeconds(-91), Destination = "old" }, null], "BL12", instant).Single();
Check(filtered.Cars.SequenceEqual(new int?[] {1,2,3,4,null,null}) && filtered.PlatformLevel == null,
    "crowding isolates station, expires and preserves unknown levels");
var details = new LiveDetails(tdx, clock, config);
Check((await details.Crowding("ALL", default)).Source == "Unavailable", "live mode never invents crowds");
var carriagePath = Path.GetTempFileName();
var remoteConfig = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
{
    ["Crowding:Carriage:Url"] = "https://example.invalid/cars",
    ["Crowding:Carriage:BearerToken"] = "fixture",
    ["Crowding:Platform:Url"] = "http://example.invalid/platform"
}).Build();
var remoteClient = new CrowdFixture(crowd);
var remoteDetails = new LiveDetails(tdx, new ClockAt(instant), remoteConfig, remoteClient);
var remoteResult = await remoteDetails.Crowding("BL12", default);
Check(remoteResult.Carriage.Source == "Authorized" && remoteResult.Carriage.Rows.Length == 1 &&
    remoteResult.Platform.Source == "Error" && (await remoteDetails.Crowding("BL11", default)).Rows.Length == 0 &&
    remoteClient.Count == 1, "authorized crowd feed caches across stations and rejects plaintext independently");
var platformPath = Path.GetTempFileName();
try
{
    var crowdConfig = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
    {
        ["Crowding:CarriageSnapshotPath"] = carriagePath,
        ["Crowding:PlatformSnapshotPath"] = platformPath
    }).Build();
    var separate = new LiveDetails(tdx, new ClockAt(instant), crowdConfig);
    var brownLine = crowd with { StationId = "BR10", Cars = [1, null, 3, 4], PlatformLevel = 4 };
    await File.WriteAllTextAsync(carriagePath, JsonSerializer.Serialize(new[] { brownLine }));
    await File.WriteAllTextAsync(platformPath, JsonSerializer.Serialize(new[]
    {
        brownLine with { UpdatedAt = instant.AddSeconds(-91) }
    }));
    var result = await separate.Crowding("BR10", default);
    Check(result.Carriage.Rows.Single() is { PlatformLevel: null, Cars.Length: 4 } &&
        result.Platform.Rows.Length == 0, "fresh carriage cannot revive stale or supply missing platform");
    await File.WriteAllTextAsync(carriagePath, "{");
    await File.WriteAllTextAsync(platformPath, JsonSerializer.Serialize(new[] { brownLine }));
    result = await separate.Crowding("BR10", default);
    Check(result.Carriage.Source == "Error" && result.Platform.Rows.Single() is { PlatformLevel: 4, Cars.Length: 0 },
        "a failed carriage file does not suppress fresh platforms");
}
finally
{
    File.Delete(carriagePath);
    File.Delete(platformPath);
}

sealed class Clock : TimeProvider
{
    DateTimeOffset now = DateTimeOffset.UtcNow;
    public override DateTimeOffset GetUtcNow() => now;
    public void Add(int seconds) => now = now.AddSeconds(seconds);
}

sealed class ClockAt(DateTimeOffset now) : TimeProvider
{
    public void Add(int seconds) => now = now.AddSeconds(seconds);
    public override DateTimeOffset GetUtcNow() => now;
}

sealed class Fake(Clock clock) : IFeed
{
    public int Calls;
    public Task<Visit[]> Stops(Route route, CancellationToken ct) => Task.FromResult(Demo.Stops);
    public async Task<Snapshot> Times(Route route, CancellationToken ct)
    {
        await Task.Delay(10, ct);
        if (++Calls > 1) throw new HttpRequestException();
        var now = clock.GetUtcNow();
        return new Snapshot(now, [new Arrival("DEMO:BUS:1",0,now.AddMinutes(4),now),
            new Arrival("DEMO:BUS:3",0,now.AddMinutes(3),now)]);
    }
}

sealed class CrowdFixture(Crowd row) : HttpMessageHandler, IHttpClientFactory
{
    public int Count;
    public HttpClient CreateClient(string name) => new(this, false);
    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
    {
        Count++;
        if (request.Headers.Authorization?.ToString() != "Bearer fixture") throw new InvalidOperationException();
        return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK)
            { Content = System.Net.Http.Json.JsonContent.Create(new[] { row }) });
    }
}

sealed class Stub : HttpMessageHandler
{
    public int NetworkBoards;
    public int Grants;
    public bool Reject;
    public bool ThrottleGrant;
    public Queue<string> MaasReplies { get; } = new();
    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
    {
        var auth = request.Method == HttpMethod.Post;
        if (auth)
        {
            Grants++;
            if (ThrottleGrant)
            {
                ThrottleGrant = false;
                var throttled = new HttpResponseMessage(HttpStatusCode.TooManyRequests);
                throttled.Headers.RetryAfter = new System.Net.Http.Headers.RetryConditionHeaderValue(TimeSpan.FromSeconds(30));
                return Task.FromResult(throttled);
            }
        }
        else if (Reject)
        {
            Reject = false;
            return Task.FromResult(new HttpResponseMessage(HttpStatusCode.Unauthorized));
        }
        if (request.RequestUri!.AbsolutePath == "/api/basic/v3/Rail/TRA/StationLiveBoard")
        {
            NetworkBoards++;
            var board = new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent("""
                    {"StationLiveBoards":[{"StationID":"1000","UpdateTime":"2026-12-15T18:00:00+08:00"},
                     {"StationID":"1020","UpdateTime":"2026-12-15T18:00:00+08:00"}]}
                    """, Encoding.UTF8, "application/json")
            };
            board.Headers.Add("RateLimit-Remaining", "0");
            board.Headers.Add("RateLimit-Reset", "25");
            return Task.FromResult(board);
        }
        var json = auth ? """{"access_token":"fake","expires_in":120}"""
            : request.RequestUri!.AbsolutePath == "/api/maas/routing" ? MaasReplies.Dequeue() : "[]";
        return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK)
        {
            Content = new StringContent(json, Encoding.UTF8, "application/json")
        });
    }
}

