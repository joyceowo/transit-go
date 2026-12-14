using GreenWay;
using System.Text.Json;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Configuration;
using System.Net;
using System.Text;

static void Check(bool result, string title)
{
    if (!result) throw new Exception(title);
    Console.WriteLine("PASS " + title);
}

if (args is ["--tdx-live", var baseUrl])
{
    Environment.ExitCode = await TdxLive.Check(baseUrl);
    return;
}
if (args.Contains("--infrastructure")) await Infrastructure.Check();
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
Check(matchedTrip is { TrainNo: "129", BoardId: "1000", Suspended: false } &&
    TransferRailTimetable.Find(transferDay.RootElement, operatingDay, afterMidnight with { Arrival = null }).Length == 0 &&
    TransferRailTimetable.Find(transferDay.RootElement, operatingDay, afterMidnight with { ServiceNumber = "130", Arrival = null })
        .Single().Suspended == true, "match missing train numbers with both stop times across midnight and detect a cancelled stop");
var nearDeparture = afterMidnight.Departure.AddMinutes(-1);
var boardRows = new[] {
    new RailRow("1000", "臺北", "自強", "嘉義", nearDeparture, null, "00:03:00", 2, null, "129", 1),
    new RailRow("1000", "臺北", "自強", "嘉義", nearDeparture, null, "00:03:00", 5, null, "130", 1),
    new RailRow("1000", "臺北", "自強", "嘉義", nearDeparture, null, "00:03:00", 7, null, "129", 0)
};
Check(TransferRailTimetable.Live(matchedTrip, boardRows, nearDeparture)
    is { Exact: true, ServiceNumber: "129" } exactMatch && exactMatch.Departure == afterMidnight.Departure.AddMinutes(2),
    "live train delay requires identical number, direction, station and departure");

using var stopsAlert = JsonDocument.Parse("""
    [{"AlertID":"1","Title":"A 雙向取消停靠","StartTime":"2026-12-13T18:01:00+08:00","EndTime":"2026-12-13T18:20:00+08:00",
      "Scope":{"Stops":[{"StopID":"official-A","StopName":{"Zh_tw":"A"}}]}},
     {"AlertID":"2","Title":"307停駛","StartTime":"2026-12-13T18:01:00+08:00","EndTime":"2026-12-13T18:20:00+08:00",
      "Scope":{"Routes":[{"RouteName":{"Zh_tw":"307"},"Direction":0}]}}]
    """);
var noticesDuringTransfer = OfficialTransit.ParseAlerts(stopsAlert.RootElement, false, transferTime);
var verifiedBus = new[] { (0, new TransferBusStop("official-A", "A", 25.04, 121.51, 1),
    new TransferBusStop("official-B", "B", 25.05, 121.52, 2)) };
var busLeg = Alternative("307", 6).Legs.Single();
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

sealed class Stub : HttpMessageHandler
{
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
        var json = auth ? """{"access_token":"fake","expires_in":120}"""
            : request.RequestUri!.AbsolutePath == "/api/maas/routing" ? MaasReplies.Dequeue() : "[]";
        return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK)
        {
            Content = new StringContent(json, Encoding.UTF8, "application/json")
        });
    }
}

