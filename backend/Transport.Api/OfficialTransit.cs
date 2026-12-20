using System.Globalization;
using System.Text.Json;
using Microsoft.Extensions.Caching.Memory;

namespace GreenWay;

public sealed record OfficialStation(string Id, string Name, double? Lat, double? Lng);
public sealed record OfficialDeparture(string Service, string Destination, string Time, string? End = null,
    int? MinMinutes = null, int? MaxMinutes = null, string? Note = null, bool Suspended = false,
    int? Direction = null, string? Platform = null, string? TrainNo = null, int DayOffset = 0)
{
    [System.Text.Json.Serialization.JsonIgnore]
    public string BoardName { get; init; } = "";
    [System.Text.Json.Serialization.JsonIgnore(Condition = System.Text.Json.Serialization.JsonIgnoreCondition.WhenWritingNull)]
    public TransferLegCheck? TrainAlert { get; init; }
}
public sealed record OfficialFare(string Service, decimal Price, string? Note = null);
public sealed record OfficialArrival(string Service, string Destination, int? EtaSeconds, DateTimeOffset UpdatedAt);
public sealed record RailRestriction(string Kind, string[] Lines, string[] Stations);
public sealed record OfficialAlert(string Title, string Description, DateTimeOffset? StartsAt,
    DateTimeOffset? EndsAt, DateTimeOffset? UpdatedAt, string? Url, string[] Affected)
{
    [System.Text.Json.Serialization.JsonIgnore]
    internal JsonElement Scope { get; init; }
    public RailRestriction? Restriction { get; init; }
    [System.Text.Json.Serialization.JsonIgnore(Condition = System.Text.Json.Serialization.JsonIgnoreCondition.WhenWritingDefault)]
    public bool AvoidIfPossible { get; init; }
}
public sealed record TransferBusStop(string Id, string Name, double Lat, double Lng, int Sequence, string Uid = "");
public sealed record TransferBusPattern(int Direction, TransferBusStop[] Stops);
public sealed record TransitChoice(string Id, string Name, string? Detail = null);
public sealed record TransitDirectory(DateTimeOffset UpdatedAt, TransitChoice[] Rows);

public sealed class OfficialTransit(IFeed feed, TimeProvider clock, CircularLine? circular = null) : IDisposable
{
    internal int RetrySeconds => feed is TdxFeed tdx ? tdx.RetrySeconds : 0;
    int activeSearches;
    internal bool ConcurrentSearch => Volatile.Read(ref activeSearches) > 1;
    internal void BeginSearch() => Interlocked.Increment(ref activeSearches);
    internal void EndSearch() => Interlocked.Decrement(ref activeSearches);
    readonly MemoryCache cache = new(new MemoryCacheOptions { SizeLimit = 48 });
    readonly SemaphoreSlim[] gates = Enumerable.Range(0, 8).Select(_ => new SemaphoreSlim(1)).ToArray();
    public static bool IsRegionalRail(string system) => system is "NTDLRT" or "NTALRT" or "TYMC";
    public static bool IsRail(string system) => system is "TRTC" or "TRA" || IsRegionalRail(system);
    public static bool IsStation(string system, string id) =>
        IsRail(system) && id.Length is >= 2 and <= 6 && id.All(char.IsAsciiLetterOrDigit);
    public DateOnly Today => DateOnly.FromDateTime(clock.GetUtcNow().ToOffset(TimeSpan.FromHours(8)).DateTime);
    public DateOnly ServiceDay => DateOnly.FromDateTime(clock.GetUtcNow().ToOffset(TimeSpan.FromHours(8)).AddHours(-4).DateTime);

    sealed record CachedFeed<T>(T Data, DateTimeOffset UpdatedAt);

    async Task<JsonElement> Read(string path, TimeSpan ttl, CancellationToken ct) =>
        (await ReadFeed(path, ttl, false, ct)).Data;

    Task<CachedFeed<JsonElement>> ReadFeed(string path, TimeSpan ttl, bool refresh, CancellationToken ct) =>
        ReadFeed(path, ttl, refresh, ct, static data => data);

    async Task<CachedFeed<T>> ReadFeed<T>(string path, TimeSpan ttl, bool refresh, CancellationToken ct,
        Func<JsonElement, T> project)
    {
        var gate = gates[(int)(unchecked((uint)path.GetHashCode()) % gates.Length)];
        await gate.WaitAsync(ct);
        try
        {
            if (cache.TryGetValue<CachedFeed<T>>(path, out var cached) && cached != null &&
                (!refresh || clock.GetUtcNow() - cached.UpdatedAt < TimeSpan.FromMinutes(1)))
            {
                (feed as TdxFeed)?.Hit(TdxUsage.Endpoint("api/basic/" + path));
                return cached;
            }
            if (feed is not TdxFeed tdx) throw new InvalidDataException("Official feed not configured");
            try
            {
                var data = await tdx.Read("api/basic/" + path, ct);
                if ((path.StartsWith("v2/Bus/Route/City/") || path.StartsWith("v2/Rail/Metro/Station/") ||
                    path == "v3/Rail/TRA/Station") &&
                    Items(path == "v3/Rail/TRA/Station" ? Field(data, "Stations") : data).Length == 0)
                    throw new InvalidDataException("TDX directory is empty");
                var entry = new CachedFeed<T>(project(data), clock.GetUtcNow());
                cache.Set(path, entry, new MemoryCacheEntryOptions().SetAbsoluteExpiration(ttl).SetSize(1));
                return entry;
            }
            catch (Exception e) when (!ct.IsCancellationRequested &&
                e is HttpRequestException or TaskCanceledException or JsonException)
            {
                throw new InvalidDataException("Official transport feed unavailable", e);
            }
        }
        finally { gate.Release(); }
    }

    static JsonElement Field(JsonElement row, string key) =>
        row.ValueKind == JsonValueKind.Object && row.TryGetProperty(key, out var value) ? value : default;
    static JsonElement[] Array(JsonElement row, string key) => Items(Field(row, key), optional: true);
    static JsonElement[] Items(JsonElement rows, bool optional = false) => rows.ValueKind switch
    {
        JsonValueKind.Array => rows.EnumerateArray().ToArray(),
        JsonValueKind.Undefined or JsonValueKind.Null when optional => [],
        _ => throw new InvalidDataException("Unexpected official feed format")
    };
    static string Text(JsonElement field) =>
        field.ValueKind == JsonValueKind.Object ? Text(Field(field, "Zh_tw")) : field.ToString().Trim();
    static string Text(JsonElement row, string key) => Text(Field(row, key));
    static int? Int(JsonElement row, string key) => int.TryParse(Text(row, key), out var n) ? n : null;
    static double? Coordinate(JsonElement row, string key) =>
        Field(row, key).ValueKind == JsonValueKind.Number && Field(row, key).TryGetDouble(out var value) ? value : null;
    static DateTimeOffset? Instant(JsonElement row, string key) =>
        DateTimeOffset.TryParse(Text(row, key), out var value) ? value : null;
    static bool HasDay(JsonElement day, string name)
    {
        if (day.ValueKind != JsonValueKind.Object) return true;
        return !day.TryGetProperty(name, out var enabled) || Text(enabled) is "1" or "True" or "true";
    }
    static string Day(DateOnly date) => date.DayOfWeek.ToString();
    static bool IsTime(string time) => time.Length >= 5 &&
        int.TryParse(time.AsSpan(0, 2), out var hour) && hour is >= 0 and <= 29 &&
        time[2] == ':' && int.TryParse(time.AsSpan(3, 2), out var minute) && minute is >= 0 and <= 59;
    static OfficialDeparture[] Sorted(IEnumerable<OfficialDeparture> rows) =>
        rows.Where(x => IsTime(x.Time)).Distinct().OrderBy(x => x.Time, StringComparer.Ordinal).ToArray();

    public async Task<OfficialStation[]> Stations(string system, CancellationToken ct) =>
        ParseStations(system, (await StationFeed(system, false, ct)).Data);

    Task<CachedFeed<JsonElement>> StationFeed(string system, bool refresh, CancellationToken ct) =>
        ReadFeed(system != "TRA" ? $"v2/Rail/Metro/Station/{system}" : "v3/Rail/TRA/Station",
            TimeSpan.FromHours(24), refresh, ct);

    static OfficialStation[] ParseStations(string system, JsonElement json)
    {
        var metro = system != "TRA";
        return Items(metro ? json : Field(json, "Stations"))
            .Select(r => new OfficialStation(Text(r, "StationID"), Text(r, "StationName"),
                Coordinate(Field(r, "StationPosition"), "PositionLat"), Coordinate(Field(r, "StationPosition"), "PositionLon")))
            .Where(s => IsStation(system, s.Id) && s.Name.Length > 0).DistinctBy(s => s.Id)
            .OrderBy(s => s.Id, StringComparer.Ordinal).ToArray();
    }

    internal static IReadOnlyList<string> BusCities { get; } = ["Taipei", "NewTaipei"];

    internal async Task<Dictionary<string, Equipment>> Fleet(string city, CancellationToken ct) =>
        (await ReadFeed($"v2/Bus/Vehicle/City/{city}?$select=PlateNumb,IsLowFloor,HasLiftOrRamp,IsElectric&$format=JSON",
            TimeSpan.FromHours(6), false, ct, ParseFleet)).Data;

    internal static Dictionary<string, Equipment> ParseFleet(JsonElement json)
    {
        static bool? Flag(JsonElement row, string name) => Int(row, name) switch { 0 => false, 1 => true, _ => null };
        return Items(json).GroupBy(r => Text(r, "PlateNumb"), StringComparer.OrdinalIgnoreCase)
            .Where(group => group.Key.Length > 0 && group.Count() == 1)
            .ToDictionary(group => group.Key, group =>
            {
                var row = group.First();
                return new Equipment(Flag(row, "IsLowFloor"), Flag(row, "HasLiftOrRamp"), Flag(row, "IsElectric"));
            }, StringComparer.OrdinalIgnoreCase);
    }

    public async Task<TransitDirectory> Directory(string system, bool refresh, CancellationToken ct)
    {
        if (system != "BUS")
        {
            var feed = await StationFeed(system, refresh, ct);
            var choices = ParseStations(system, feed.Data).Select(s => new TransitChoice(s.Id, s.Name)).ToArray();
            if (choices.Length == 0) throw new InvalidDataException("TDX station directory unavailable");
            return new(feed.UpdatedAt, choices);
        }

        var cities = await Task.WhenAll(BusCities.Select(async city =>
        {
            var feed = await BusDirectory(city, refresh, ct);
            if (refresh && cache.TryGetValue<CachedFeed<(Route, Visit[])[]>>(BusStopsPath(city), out var stops) &&
                stops != null && stops.UpdatedAt < feed.UpdatedAt) cache.Remove(BusStopsPath(city));
            var rows = Items(feed.Data).Select(row =>
            {
                var number = Text(row, "RouteName");
                var endpoints = new[] { Text(row, "DepartureStopNameZh"), Text(row, "DestinationStopNameZh") };
                var detail = string.Join(" · ", city == "Taipei" ? "臺北市" : "新北市",
                    string.Join(" ↔ ", endpoints.Where(s => s.Length != 0))).TrimEnd(' ', '·');
                return new TransitChoice($"{city}/{number}", number, detail);
            }).Where(row => row.Name.Length != 0).DistinctBy(row => row.Id).ToArray();
            if (rows.Length == 0) throw new InvalidDataException("TDX bus directory unavailable");
            return (feed.UpdatedAt, Rows: rows);
        }));
        return new(cities.Min(c => c.UpdatedAt), cities.SelectMany(c => c.Rows)
            .OrderBy(r => r.Name, StringComparer.Ordinal).ToArray());
    }

    internal async Task<double[][]> BusShape(Route route, string pattern, int direction, CancellationToken ct)
    {
        var rows = await Read($"v2/Bus/Shape/City/{route.City}/{Uri.EscapeDataString(route.Number)}?$format=JSON",
            TimeSpan.FromHours(6), ct);
        return ParseShape(rows, route.Number, pattern, direction);
    }

    internal static double[][] ParseShape(JsonElement rows, string number, string pattern, int direction)
    {
        var candidates = Items(rows).Where(r => Text(r, "RouteName") == number &&
            Int(r, "Direction") == direction &&
            (Text(r, "SubRouteUID") is { Length: > 0 } sub ? sub : Text(r, "RouteUID")) == pattern)
            .Select(r => Text(r, "Geometry")).Distinct().ToArray();
        if (candidates.Length != 1) return [];
        var wkt = candidates[0];
        var open = wkt.IndexOf('(');
        if (open < 0 || !wkt[..open].Trim().Equals("LINESTRING", StringComparison.OrdinalIgnoreCase)
            || !wkt.EndsWith(')')) return [];
        var result = new List<double[]>();
        foreach (var pair in wkt[(open + 1)..^1].Split(','))
        {
            var parts = pair.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries);
            if (parts.Length != 2 ||
                !double.TryParse(parts[0], NumberStyles.Float, CultureInfo.InvariantCulture, out var lng) ||
                !double.TryParse(parts[1], NumberStyles.Float, CultureInfo.InvariantCulture, out var lat) ||
                !double.IsFinite(lat) || !double.IsFinite(lng) ||
                lat is < 21 or > 27 || lng is < 118 or > 123) return [];
            result.Add([lng, lat]);
        }
        return result.Count >= 2 ? result.ToArray() : [];
    }

    static string BusStopsPath(string city) =>
        $"v2/Bus/StopOfRoute/City/{city}?$select=RouteName,SubRouteUID,Direction,Stops&$format=JSON";

    static string BusDirectoryPath(string city) =>
        $"v2/Bus/Route/City/{city}?$select=RouteName,DepartureStopNameZh,DestinationStopNameZh";

    Task<CachedFeed<JsonElement>> BusDirectory(string city, bool refresh, CancellationToken ct) =>
        ReadFeed(BusDirectoryPath(city), TimeSpan.FromHours(6), refresh, ct);

    internal async Task<Route?> FindBus(string city, string number, CancellationToken ct)
    {
        if (!BusCities.Contains(city) || string.IsNullOrWhiteSpace(number) || number.Length > 80) return null;
        var rows = (await BusDirectory(city, false, ct)).Data;
        return Items(rows).Any(row => Text(row, "RouteName") == number) ? new Route(city, number) : null;
    }

    internal async Task<(Route Route, Visit[] Visits)[]> BusPatterns(string city, CancellationToken ct)
    {
        var patterns = await ReadFeed(BusStopsPath(city),
            TimeSpan.FromHours(6), false, ct, data =>
            {
                var routes = Items(data).GroupBy(row => Text(row, "RouteName"))
                    .Where(group => group.Key.Length != 0)
                    .Select(group => (Route: new Route(city, group.Key), Visits: TdxFeed.ParseVisits(city, group)))
                    .Where(route => route.Visits.Length != 0).ToArray();
                return routes.Length != 0 ? routes : throw new InvalidDataException("TDX city bus stops unavailable");
            });
        return patterns.Data;
    }

    internal Visit[]? CachedVisits(Route route)
    {
        if (!cache.TryGetValue<CachedFeed<(Route Route, Visit[] Visits)[]>>(BusStopsPath(route.City), out var city)
            || city == null) return null;
        return city.Data.FirstOrDefault(x => x.Route.Number == route.Number).Visits;
    }

    internal async Task<HashSet<string>?> ListedRoutes(string city, bool cachedOnly, CancellationToken ct)
    {
        cache.TryGetValue<CachedFeed<JsonElement>>(BusDirectoryPath(city), out var directory);
        if (directory == null && (cachedOnly || cache.TryGetValue(CityTimesPath(city), out _) ||
            feed is TdxFeed { RetrySeconds: > 0 })) return null;
        directory ??= await BusDirectory(city, false, ct);
        return Items(directory.Data).Select(row => Text(row, "RouteName")).ToHashSet(StringComparer.Ordinal);
    }

    internal async Task<(Route Route, Visit[] Visits)[]> PlanningBusStops(string city, CancellationToken ct)
    {
        var patterns = await BusPatterns(city, ct);
        var listed = await ListedRoutes(city, false, ct);
        if (listed != null) return patterns.Where(x => listed.Contains(x.Route.Number)).ToArray();
        var times = await PlanningBusArrivals(city, [], ct, true);
        return patterns.Where(x => times.Routes.ContainsKey(x.Route.Number)).ToArray();
    }

    internal record BusTimes(DateTimeOffset UpdatedAt, Dictionary<string, Arrival[]> Routes, bool Fallback = false);

    static string CityTimesPath(string city) =>
        $"v2/Bus/EstimatedTimeOfArrival/City/{city}?$select=RouteName,EstimateTime,StopStatus,UpdateTime,StopUID,Direction&$format=JSON";

    internal async Task<BusTimes> PlanningBusArrivals(string city, IEnumerable<string> routeNames,
        CancellationToken ct, bool citywide = false)
    {
        var names = routeNames.Distinct(StringComparer.Ordinal).Order(StringComparer.Ordinal).ToArray();
        var path = CityTimesPath(city);
        // Share a city snapshot across overlapping searches, regardless of the order of their routes.
        var gate = gates[(int)((uint)path.GetHashCode() % gates.Length)];
        await gate.WaitAsync(ct);
        try
        {
            var now = clock.GetUtcNow();
            var tdx = feed as TdxFeed ?? throw new InvalidDataException("Official feed not configured");
            cache.TryGetValue<BusTimes>(path, out var previous);
            if (!citywide && names.Length <= 20 && previous == null)
            {
                var filter = string.Join(" or ", names.Select(name => $"RouteName/Zh_tw eq '{name.Replace("'", "''")}'"));
                path += "&$filter=" + Uri.EscapeDataString(filter);
                cache.TryGetValue(path, out previous);
            }
            if (previous != null && now - previous.UpdatedAt < TimeSpan.FromSeconds(90))
            {
                if (now - previous.UpdatedAt < TimeSpan.FromSeconds(30)) return previous;
                if (tdx.RetrySeconds > 0) return previous with { Fallback = true };
            }
            try
            {
                var data = await tdx.Read("api/basic/" + path, ct);
                var routes = Items(data).GroupBy(row => Text(row, "RouteName"))
                    .ToDictionary(group => group.Key, group => TdxFeed.ParseArrivals(group), StringComparer.Ordinal);
                var result = new BusTimes(clock.GetUtcNow(), routes);
                cache.Set(path, result, new MemoryCacheEntryOptions().SetSize(1).SetAbsoluteExpiration(TimeSpan.FromSeconds(90)));
                return result;
            }
            catch (Exception ex) when (!ct.IsCancellationRequested && Planner.IsFeedFailure(ex) &&
                previous != null && clock.GetUtcNow() - previous.UpdatedAt < TimeSpan.FromSeconds(90))
            {
                return previous with { Fallback = true };
            }
        }
        finally { gate.Release(); }
    }

    public async Task<OfficialDeparture[]> RailSchedule(string system, string station, DateOnly date, bool holiday, CancellationToken ct)
    {
        if (system != "TRA")
        {
            var json = await Read(MetroStationPath("StationTimeTable", system, station), TimeSpan.FromHours(12), ct);
            if (IsRegionalRail(system))
                return ParseRegionalSchedule(json, system, station, date, holiday);
            return ParseMetroSchedule(json, date, holiday);
        }
        var trains = await TrainDay(date, ct);
        return ParseTrainSchedule(trains, station);
    }

    internal Task<JsonElement> TrainDay(DateOnly date, CancellationToken ct) =>
        Read($"v3/Rail/TRA/DailyTrainTimetable/TrainDate/{date:yyyy-MM-dd}", TimeSpan.FromMinutes(2), ct);

    internal async Task<HashSet<string>> TransferBusRoutes(string city, CancellationToken ct)
    {
        var rows = (await BusDirectory(city, false, ct)).Data;
        var names = Items(rows).Select(row => Text(row, "RouteName")).Where(name => name.Length != 0)
            .ToHashSet(StringComparer.Ordinal);
        if (names.Count == 0) throw new InvalidDataException("TDX bus route directory unavailable");
        return names;
    }

    internal async Task<TransferBusPattern[]> TransferBusPatterns(string city, string route, CancellationToken ct)
    {
        var data = await Read($"v2/Bus/StopOfRoute/City/{city}/{Uri.EscapeDataString(route)}",
            TimeSpan.FromHours(6), ct);
        return (from row in Items(data)
                let direction = Int(row, "Direction")
                where Text(row, "RouteName") == route && direction is 0 or 1
                select new TransferBusPattern(direction.Value, (from stop in Array(row, "Stops")
                    let position = Field(stop, "StopPosition")
                    let lat = Coordinate(position, "PositionLat")
                    let lng = Coordinate(position, "PositionLon")
                    let sequence = Int(stop, "StopSequence")
                    where lat.HasValue && lng.HasValue && sequence.HasValue
                    select new TransferBusStop(Text(stop, "StopID"), Text(stop, "StopName"),
                        lat.Value, lng.Value, sequence.Value, Text(stop, "StopUID"))).ToArray())).ToArray();
    }

    public static OfficialDeparture[] ParseMetroSchedule(JsonElement json, DateOnly date, bool holiday = false) =>
        Sorted(from route in Items(json)
               let service = Field(route, "ServiceDay")
               where HasDay(service, holiday ? "NationalHolidays" : Day(date))
               from train in Array(route, "Timetables")
               select new OfficialDeparture(Text(route, "RouteID"), Text(route, "DestinationStationName"),
                   Text(train, "DepartureTime"), Note: Text(service, "ServiceTag"),
                   Direction: Int(route,"Direction"), Platform: Text(train,"Platform") is {Length: > 0} p
                       ? p : Text(route,"Platform"))).OrderBy(r => OperatingTime(r.Time)).ToArray();

    static string MetroStationPath(string method, string system, string station) =>
        $"v2/Rail/Metro/{method}/{system}?$filter=" + Uri.EscapeDataString($"StationID eq '{station}'");

    static string RegionalService(string system, int? trainType) => system switch
    {
        "TYMC" => trainType switch
        {
            1 => "普通車",
            2 => "直達車",
            _ => "機場捷運"
        },
        "NTDLRT" => "淡海輕軌",
        "NTALRT" => "安坑輕軌",
        _ => system
    };

    static string Destination(JsonElement row)
    {
        var name = Text(row, "DestinationStationName");
        return name.Length > 0 ? name : Text(row, "TripHeadSign").TrimStart('往').Trim();
    }

    static OfficialDeparture[] ParseRegionalSchedule(JsonElement json, string system, string station, DateOnly date, bool holiday) =>
        Sorted(from route in Items(json)
               let service = Field(route, "ServiceDay")
               where Text(route, "StationID") == station && HasDay(service, holiday ? "NationalHolidays" : Day(date))
               from train in Array(route, "Timetables")
               select new OfficialDeparture(RegionalService(system, Int(train, "TrainType")),
                   Destination(route), Text(train, "DepartureTime"), Note: Text(service, "ServiceTag")));

    public async Task<OfficialDeparture[]> FirstLast(string system, string station, DateOnly date, bool holiday, CancellationToken ct)
    {
        if (system == "TYMC")
        {
            var json = await Read(MetroStationPath("FirstLastTimetable", system, station), TimeSpan.FromHours(12), ct);
            return ParseFirstLast(json, system, station, date, holiday);
        }
        return FirstLastFromSchedule(await RailSchedule(system, station, date, holiday, ct));
    }

    public static OfficialDeparture[] ParseFirstLast(JsonElement json, string system, string station, DateOnly date, bool holiday) =>
        Sorted(from row in Items(json)
               let day = Field(row, "ServiceDay")
               let last = Text(row, "LastTrainTime")
               where Text(row, "StationID") == station && HasDay(day, holiday ? "NationalHolidays" : Day(date)) && IsTime(last)
               select new OfficialDeparture(RegionalService(system, Int(row, "TrainType")),
                   Destination(row), Text(row, "FirstTrainTime"), last, Note: Text(day, "ServiceTag")));

    public static OfficialDeparture[] FirstLastFromSchedule(OfficialDeparture[] departures) =>
        Sorted(from row in departures
               where !row.Suspended && row.Destination.Length > 0 && IsTime(row.Time)
               group row by (row.Service, row.Destination) into direction
               let times = direction.OrderBy(r => OperatingTime(r.Time)).ToArray()
               select times[0] with { End = times[^1].Time, Note = "依官方車站表定班次整理" });

    static int OperatingTime(string time)
    {
        var hour = int.Parse(time.AsSpan(0, 2), CultureInfo.InvariantCulture);
        var minute = int.Parse(time.AsSpan(3, 2), CultureInfo.InvariantCulture);
        return ((hour < 4 ? hour + 24 : hour) * 60) + minute;
    }

    public async Task<OfficialArrival[]> LiveArrivals(string system, string station, CancellationToken ct)
    {
        var json = await Read($"v2/Rail/Metro/LiveBoard/{system}", TimeSpan.FromSeconds(30), ct);
        return ParseRegionalArrivals(json, system, station, clock.GetUtcNow());
    }

    public static OfficialArrival[] ParseRegionalArrivals(JsonElement json, string system, string station, DateTimeOffset now) =>
        (from row in Items(json)
         let updated = Instant(row, "SrcUpdateTime") ?? Instant(row, "UpdateTime")
         let estimate = RegionalEstimateSeconds(system, Int(row, "EstimateTime"))
         let destination = Destination(row)
         where Text(row, "StationID") == station && destination.Length > 0
            && updated >= now.AddSeconds(-90) && updated <= now.AddSeconds(10)
            && Int(row, "ServiceStatus") == 0 && estimate.HasValue
         let remaining = updated!.Value.AddSeconds(estimate!.Value) - now
         where remaining >= TimeSpan.FromSeconds(-15)
         orderby remaining
         select new OfficialArrival(RegionalService(system, Int(row, "TrainType")),
             destination, Math.Max(0, (int)Math.Ceiling(remaining.TotalSeconds)), updated.Value))
        .Distinct().ToArray();

    // TYMC LiveBoard values change by one per minute and follow the published minute headways.
    static int? RegionalEstimateSeconds(string system, int? value)
    {
        var secondsPerUnit = system == "TYMC" ? 60 : 1;
        return value >= 0 && value <= 86400 / secondsPerUnit ? value * secondsPerUnit : null;
    }

    public static OfficialDeparture[] ParseTrainSchedule(JsonElement json, string station)
    {
        // TrainDate belongs to the originating station. Follow the stop sequence
        // to distinguish a midnight crossing from a train starting after midnight.
        var rows = new List<OfficialDeparture>();
        var start = DateTimeOffset.UnixEpoch;
        foreach (var train in Items(Field(json, "TrainTimetables")))
        {
            var info = Field(train, "TrainInfo");
            DateTimeOffset? last = null;
            foreach (var stop in Array(train, "StopTimes"))
            {
                var arrival = TransferRailTimetable.StopTime(Text(stop,"ArrivalTime"),start,last);
                var time = Text(stop,"DepartureTime");
                var departure = TransferRailTimetable.StopTime(time,start,arrival ?? last);
                last = departure ?? arrival ?? last;
                if (Text(stop,"StationID") != station || departure == null ||
                    Text(info,"EndingStationID") == station) continue;
                var number = Text(info,"TrainNo");
                rows.Add(new($"{Text(info,"TrainTypeName")} {number}".Trim(),
                    Text(info,"EndingStationName"), time, Note: Text(info,"Note"),
                    Suspended: Int(info,"SuspendedFlag") == 1 || Int(stop,"SuspendedFlag") == 1,
                    Direction: Int(info,"Direction"), Platform: Text(stop,"Platform"), TrainNo: number,
                    DayOffset: (departure.Value - start).Days) { BoardName = Text(stop, "StationName") });
            }
        }
        return Sorted(rows).OrderBy(r => r.DayOffset).ThenBy(r =>
            int.Parse(r.Time[..2],CultureInfo.InvariantCulture) % 24 * 60 +
            int.Parse(r.Time.Substring(3,2),CultureInfo.InvariantCulture)).ToArray();
    }

    // Only opt-in station screens receive current notices. Downloaded
    // timetables retain the published schedule, never a temporary disruption.
    internal static OfficialDeparture[] CheckDepartures(OfficialDeparture[] rows,
        OfficialAlert[] notices, DateOnly day, string station)
    {
        var scoped = notices.Where(a => Array(a.Scope, "Trains").Length > 0).ToArray();
        if (scoped.Length == 0) return rows;
        var start = new DateTimeOffset(day.ToDateTime(TimeOnly.MinValue), TimeSpan.FromHours(8));
        return rows.Select((row, i) =>
        {
            if (row.Suspended || string.IsNullOrEmpty(row.TrainNo) ||
                TransferRailTimetable.StopTime(row.Time, start, null) is not { } at) return row;
            if (row.DayOffset == 1 && at.Date == start.Date) at = at.AddDays(1);
            var match = new TransferRailMatch(row.TrainNo, station, at, false, row.Direction ?? -1,
                station, OriginDay: day);
            var leg = new Leg("TRA", row.Service, row.BoardName, row.BoardName, row.Destination,
                at, at, 0, 0, [], row.TrainNo);
            return row with { TrainAlert = TransferAvailability.TrainAlert(scoped, leg, match, i) };
        }).ToArray();
    }

    public async Task<OfficialDeparture[]> BusSchedule(Route route, DateOnly date, CancellationToken ct)
    {
        var json = await Read($"v2/Bus/Schedule/City/{route.City}/{Uri.EscapeDataString(route.Number)}",
            TimeSpan.FromHours(6), ct);
        return ParseBusSchedule(json,route.Number,date);
    }

    internal static OfficialDeparture[] ParseBusSchedule(JsonElement json,string number,DateOnly date) =>
        Sorted(Items(json).Where(r => Text(r, "RouteName") == number).SelectMany(r =>
        {
            var service = Text(r, "SubRouteName");
            var direction = Int(r, "Direction") switch { 0 => "去程", 1 => "返程", _ => "方向未提供" };
            var times = from item in Array(r, "Timetables")
                        where HasDay(Field(item, "ServiceDay"), Day(date))
                        let first = Array(item, "StopTimes").OrderBy(s => Int(s, "StopSequence") ?? int.MaxValue).FirstOrDefault()
                        let scheduled = Text(item, "DepartureTime")
                        select new OfficialDeparture(service, direction,
                            scheduled.Length > 0 ? scheduled : Text(first, "DepartureTime"), Note: Text(first, "StopName"));
            var frequencies = from item in Array(r, "Frequencys")
                              where HasDay(Field(item, "ServiceDay"), Day(date))
                              select new OfficialDeparture(service, direction, Text(item, "StartTime"),
                                  Text(item, "EndTime"), Int(item, "MinHeadwayMins"), Int(item, "MaxHeadwayMins"));
            return times.Concat(frequencies);
        })).OrderBy(r => OperatingTime(r.Time)).ToArray();

    public async Task<OfficialFare[]> RailFares(string system, string from, string to, CancellationToken ct)
    {
        var metro = system != "TRA";
        var json = await Read(metro ? $"v2/Rail/Metro/ODFare/{system}?$filter=" +
            Uri.EscapeDataString($"OriginStationID eq '{from}' and DestinationStationID eq '{to}'")
            : $"v3/Rail/TRA/ODFare/{from}/to/{to}", TimeSpan.FromHours(12), ct);
        return (from row in Items(metro ? json : Field(json, "ODFares"))
                from fare in Array(row, "Fares")
                where Int(fare, "FareClass") == 1 && Int(fare, "TicketType") == 1
                let price = Price(fare)
                where price.HasValue
                let distance = Text(row, "TravelDistance")
                let cabin = CabinName(Int(fare, "CabinClass"))
                select new OfficialFare(metro ? "單程全票" : TrainFareName(Int(row, "TrainType")),
                    price!.Value, metro ? null : distance.Length == 0 ? cabin : $"{cabin} · {distance} 公里"))
                    .Distinct().OrderBy(f => f.Price).ToArray();
    }

    static decimal? Price(JsonElement fare) =>
        decimal.TryParse(Text(fare, "Price"), NumberStyles.Number, CultureInfo.InvariantCulture, out var value)
        && value >= 0 ? value : null;
    static string TrainFareName(int? code) => code switch
    {
        1 => "太魯閣號", 2 => "普悠瑪號", 3 => "自強號", 4 => "莒光號",
        5 => "復興號", 6 => "區間車", 7 => "普快車", 10 => "區間快車",
        _ => $"車種代碼 {code?.ToString() ?? "未提供"}"
    };
    static string CabinName(int? code) => code switch
    {
        1 => "標準座 · 單程全票",
        2 => "商務座 · 單程全票",
        3 => "自由座 · 單程全票",
        null => "單程全票",
        _ => $"車廂代碼 {code} · 單程全票"
    };

    public async Task<OfficialFare[]> BusFares(Route route, CancellationToken ct)
    {
        var json = await Read($"v2/Bus/RouteFare/City/{route.City}/{Uri.EscapeDataString(route.Number)}",
            TimeSpan.FromHours(12), ct);
        return Items(json).Where(r => Text(r, "RouteName") == route.Number).SelectMany(r =>
        {
            var service = Text(r, "SubRouteName");
            if (service.Length == 0) service = route.Number;
            if (Int(r, "IsFreeBus") == 1) return new[] { new OfficialFare(service, 0, "免費公車") };
            return (from section in Array(r, "SectionFares")
                    let buffers = Array(section, "BufferZones")
                        .Select(b => (From: Text(Field(b, "FareBufferZoneOrigin"), "StopName"),
                            To: Text(Field(b, "FareBufferZoneDestination"), "StopName")))
                        .Where(b => b.From.Length > 0 && b.To.Length > 0)
                        .Select(b => $"{b.From}－{b.To}")
                    from fare in Array(section, "Fares")
                    where Int(fare, "FareClass") == 1 && Int(fare, "TicketType") is 1 or 3
                    let price = Price(fare)
                    where price.HasValue
                    let type = Int(fare, "TicketType") == 1 ? "現金" : "電子票證"
                    select new OfficialFare(service, price!.Value,
                        string.Join(" · ", new[] { $"每段全票（{type}）" }.Concat(buffers.Distinct())))).ToArray();
        }).Distinct().ToArray();
    }

    public async Task<OfficialAlert[]> Alerts(string system, CancellationToken ct)
    {
        if (system == "NTMC") return await (circular ?? throw new InvalidDataException("NTMC unavailable")).Read(ct);
        var path = system switch
        {
            "TRTC" or "NTDLRT" or "NTALRT" or "TYMC" => $"v2/Rail/Metro/Alert/{system}",
            "TRA" => "v3/Rail/TRA/Alert",
            "Taipei" or "NewTaipei" => $"v2/Bus/Alert/City/{system}",
            _ => throw new ArgumentException("Unsupported alert source", nameof(system))
        };
        var json = await Read(path, TimeSpan.FromMinutes(2), ct);
        return ParseAlerts(json, IsRail(system), clock.GetUtcNow());
    }

    public static OfficialAlert[] ParseAlerts(JsonElement json, bool wrapped, DateTimeOffset now) =>
        (from row in Items(wrapped ? Field(json, "Alerts") : json)
         let title = Text(row, "Title")
         let starts = Instant(row, "StartTime")
         let ends = Instant(row, "EndTime")
         let updated = Instant(row, "UpdateTime") ?? Instant(row, "PublishTime")
         let link = Text(row, "AlertURL")
         where Text(row, "AlertID") != "0" && title.Length > 0 && (ends == null || ends > now)
         orderby updated descending
         select new OfficialAlert(title, Text(row, "Description"), starts, ends, updated,
             Uri.TryCreate(link, UriKind.Absolute, out var url) && url.Scheme == Uri.UriSchemeHttps ? link : null,
             Affected(Field(row, "Scope"))) { Scope = Field(row, "Scope"),
                 Restriction = wrapped && starts != null ? RestrictionFor(title, Field(row, "Scope")) : null })
        .Distinct().ToArray();

    static RailRestriction? RestrictionFor(string title, JsonElement scope)
    {
        if (!TransferAvailability.IsBlockingTitle(title) || Array(scope, "Trains").Length != 0 ||
            Array(scope, "Stops").Length != 0 || Array(scope, "Routes").Length != 0 ||
            new[] { "單向", "區間", "列次", "班次", "預計", "未停駛", "無停駛", "解除" }.Any(title.Contains)) return null;
        var lines = Array(scope, "Lines");
        var stations = Array(scope, "Stations");
        if (lines.Concat(stations).Any(x => Int(x, "Direction") is 0 or 1)) return null;
        var names = lines.Select(x => Text(x, "LineName")).ToArray();
        var stops = stations.Select(x => Text(x, "StationName")).ToArray();
        var skip = title.Contains("停靠");
        if (names.Concat(stops).Any(string.IsNullOrWhiteSpace) ||
            (stops.Length == 0 && (skip || names.Length == 0))) return null;
        return new(skip ? "skip" : "closed", names, stops);
    }

    static string[] Affected(JsonElement scope) =>
        (from category in new[] { ("Routes", "RouteName"), ("Lines", "LineName"), ("Trains", "TrainNo"),
            ("Stations", "StationName"), ("Stops", "StopName") }
         from item in Array(scope, category.Item1)
         let name = Text(item, category.Item2)
         where name.Length > 0
         select name).Distinct().ToArray();

    public void Dispose()
    {
        cache.Dispose();
        foreach (var gate in gates) gate.Dispose();
    }
}
