using System.Text.Json;

namespace GreenWay;

public sealed record TransferLegCheck(int LegIndex, string Status, string Source, string Detail, string? TrainNo = null);

internal sealed class TransferAvailability(OfficialTransit official, ILogger log, CancellationToken ct)
{
    static readonly TimeSpan Taipei = TimeSpan.FromHours(8);
    readonly Dictionary<DateOnly, Task<JsonElement?>> trainDays = new();
    readonly Dictionary<string, Task<OfficialAlert[]?>> alerts = new();
    readonly Dictionary<(string, string), Task<TransferBusPattern[]?>> patterns = new();
    readonly Dictionary<string, Task<HashSet<string>?>> busRoutes = new();

    async Task<T?> Fetch<T>(Func<Task<T>> action) where T : class
    {
        try { return await action(); }
        catch (Exception e) when (!ct.IsCancellationRequested && e is HttpRequestException or
            InvalidDataException or TaskCanceledException or JsonException)
        {
            log.LogWarning("Transfer service check unavailable ({Reason})", e.GetType().Name);
            return null;
        }
    }

    async Task<JsonElement?> TrainDay(DateOnly day)
    {
        try { return await official.TrainDay(day, ct); }
        catch (Exception e) when (!ct.IsCancellationRequested && e is HttpRequestException or
            InvalidDataException or TaskCanceledException or JsonException)
        {
            log.LogWarning("Transfer daily timetable unavailable ({Reason})", e.GetType().Name);
            return null;
        }
    }

    internal async Task<TransferRailMatch?> MatchTrain(TransferService service)
    {
        var departure = service.Departure.ToOffset(Taipei);
        var day = DateOnly.FromDateTime(departure.Date);
        var possible = departure.Hour < 4 ? new[] { day, day.AddDays(-1) } : [day];
        var matches = new List<TransferRailMatch>();
        foreach (var date in possible)
        {
            if (!trainDays.TryGetValue(date, out var task))
                trainDays[date] = task = TrainDay(date);
            if (await task is not { } json) return null;
            try { matches.AddRange(TransferRailTimetable.Find(json, date, service)); }
            catch (InvalidDataException) { return null; }
        }
        return matches.Count == 1 ? matches[0] : null;
    }

    internal async Task<TransferLegCheck> Check(Leg leg, int index)
    {
        var system = SystemFor(leg);
        if (system == null && leg.Mode == "BUS") system = await ResolveBusCity(leg);
        if (system == null)
            return new(index, "UNVERIFIED", "TDX", "缺少可核對的營運單位或路線");
        TransferRailMatch? train = null;
        if (leg.Mode == "TRA")
        {
            train = await MatchTrain(new(leg.Mode, leg.Name, leg.Headsign, leg.ServiceNumber,
                new(0, 0, leg.From), new(0, 0, leg.To), leg.Depart, leg.Arrive));
            if (train?.Suspended == true)
                return new(index, "SUSPENDED", "TDX_TRA", "官方日班表標示停駛或上下車站停靠取消", train.TrainNo);
        }
        if (!alerts.TryGetValue(system, out var notices))
            alerts[system] = notices = Fetch(() => official.Alerts(system, ct));
        if (await notices is not { } feed)
            return new(index, "UNVERIFIED", system, "官方通阻資料暫時無法核對", train?.TrainNo);

        var relevant = feed.Where(alert => AppliesAt(alert, leg)).ToArray();
        var route = RouteNumber(leg);
        var busScopes = leg.Mode == "BUS" ? relevant.Where(alert => BusPotential(alert, route, leg)).ToArray() : [];
        (int Direction, TransferBusStop Board, TransferBusStop Alight)[] bus = [];
        if (busScopes.Length != 0)
            bus = BusMatches(await RouteStops(system, route) ?? [], leg);
        var blocked = relevant.FirstOrDefault(alert => Blocks(alert, leg, train?.TrainNo, bus));
        if (blocked != null)
            return new(index, "SUSPENDED", system, blocked.Title, train?.TrainNo);
        if (leg.Mode == "TRA" && train?.Suspended != false)
            return new(index, "UNVERIFIED", system, "已查通阻，日班表未能確認同車次停駛狀態", train?.TrainNo);
        if (busScopes.Length != 0 && bus.Length != 1)
            return new(index, "UNVERIFIED", system, "有相關公告，無法對應搭乘方向與站牌");
        if (leg.Mode != "BUS" && relevant.Any(alert => IsBlockingTitle(alert.Title) &&
            Scope(alert.Scope, "LineSections").Length > 0 &&
            (Scope(alert.Scope, "Lines").Any(line => Named(line, "LineName", leg.Name)) ||
             alert.Affected.Any(name => Normalize(name) == Normalize(leg.From) || Normalize(name) == Normalize(leg.To)))))
            return new(index, "UNVERIFIED", system, "有路段停駛公告，尚無法比對完整路段", train?.TrainNo);
        return new(index, "CHECKED", system,
            train == null ? "官方通阻未查到吻合的停駛" : "已查同車次日班表及通阻，未查到停駛",
            train?.TrainNo);
    }

    Task<TransferBusPattern[]?> RouteStops(string city, string route)
    {
        var key = (city, route);
        if (!patterns.TryGetValue(key, out var task))
            patterns[key] = task = Fetch(() => official.TransferBusPatterns(city, route, ct));
        return task;
    }

    async Task<string?> ResolveBusCity(Leg leg)
    {
        var cities = new[] { "Taipei", "NewTaipei" };
        var route = RouteNumber(leg);
        var matching = new List<string>();
        foreach (var city in cities)
        {
            if (!busRoutes.TryGetValue(city, out var task))
                busRoutes[city] = task = Fetch(() => official.TransferBusRoutes(city, ct));
            if (await task is not { } names) return null;
            if (names.Contains(route)) matching.Add(city);
        }
        if (matching.Count != 2) return matching.SingleOrDefault();
        var served = new List<string>();
        foreach (var city in matching)
        {
            if (await RouteStops(city, route) is not { } stops) return null;
            if (BusMatches(stops, leg).Length > 0) served.Add(city);
        }
        return served.Count == 1 ? served[0] : null;
    }

    internal static bool AppliesAt(OfficialAlert alert, Leg leg) => alert.StartsAt is { } start &&
        start <= leg.Arrive && (alert.EndsAt == null || alert.EndsAt > leg.Depart);

    internal static bool Blocks(OfficialAlert alert, Leg leg, string? trainNo,
        (int Direction, TransferBusStop Board, TransferBusStop Alight)[] bus)
    {
        if (!AppliesAt(alert, leg) || !IsBlockingTitle(alert.Title)) return false;
        var scope = alert.Scope;
        var skip = alert.Title.Contains("停靠");
        if (leg.Mode == "BUS")
        {
            if (bus.Length != 1) return false;
            var (direction, board, alight) = bus[0];
            var routes = Scope(scope, "Routes");
            if (routes.Length > 0 && !routes.Any(r => Named(r, "RouteName", RouteNumber(leg)) &&
                (Number(r, "Direction") is not (0 or 1) || Number(r, "Direction") == direction))) return false;
            return skip
                ? Scope(scope, "Stops").Any(stop =>
                    (Text(stop, "StopID") == board.Id && ActiveAt(alert, leg.Depart) ||
                     Text(stop, "StopID") == alight.Id && ActiveAt(alert, leg.Arrive)))
                : routes.Length > 0 && Scope(scope, "Stops").Length == 0 && ActiveAt(alert, leg.Depart);
        }
        var trains = Scope(scope, "Trains");
        if (trains.Length != 0 && (trainNo == null || !trains.Any(r => Text(r, "TrainNo") == trainNo))) return false;
        var stations = Scope(scope, "Stations");
        if (stations.Length != 0)
            return stations.Any(s => Named(s, "StationName", leg.From) && ActiveAt(alert, leg.Depart) ||
                Named(s, "StationName", leg.To) && ActiveAt(alert, leg.Arrive));
        if (skip || Scope(scope, "LineSections").Length != 0) return false;
        return trains.Length != 0 || Scope(scope, "Lines").Any(l => Named(l, "LineName", leg.Name)) ||
            Scope(scope, "Routes").Any(l => Named(l, "RouteName", leg.Name));
    }

    static bool ActiveAt(OfficialAlert alert, DateTimeOffset at) =>
        alert.StartsAt <= at && (alert.EndsAt == null || alert.EndsAt > at);

    static bool BusPotential(OfficialAlert alert, string route, Leg leg) => IsBlockingTitle(alert.Title) &&
        (Scope(alert.Scope, "Routes").Any(r => Named(r, "RouteName", route)) ||
         Scope(alert.Scope, "Stops").Any(r => Named(r, "StopName", leg.From) || Named(r, "StopName", leg.To)));

    static bool IsBlockingTitle(string title)
    {
        if (new[] { "恢復", "演練", "部分", "取消停駛", "不停駛", "停駛取消", "預警", "末班後" }.Any(title.Contains))
            return false;
        return new[] { "停駛", "取消停靠", "不停靠", "暫停停靠", "暫停營運", "停止營運" }.Any(title.Contains);
    }

    static (int Direction, TransferBusStop Board, TransferBusStop Alight)[] BusMatches(TransferBusPattern[] patterns, Leg leg)
    {
        if (leg.Waypoints.FirstOrDefault() is not { Lat: double, Lng: double } origin ||
            leg.Waypoints.LastOrDefault() is not { Lat: double, Lng: double } destination) return [];
        return (from pattern in patterns from board in pattern.Stops
                where board.Id.Length > 0 && NearStop(board, origin)
                from alight in pattern.Stops
                where alight.Id.Length > 0 && alight.Sequence > board.Sequence && NearStop(alight, destination)
                select (pattern.Direction, board, alight)).DistinctBy(match =>
                    (match.Direction, match.board.Id, match.alight.Id)).ToArray();
    }

    static bool NearStop(TransferBusStop stop, TripStop waypoint) => Normalize(stop.Name) == Normalize(waypoint.Name) &&
        Geo.Meters(stop.Lat, stop.Lng, waypoint.Lat!.Value, waypoint.Lng!.Value) <= 120;
    static string RouteNumber(Leg leg) => string.IsNullOrWhiteSpace(leg.ServiceNumber) ? leg.Name : leg.ServiceNumber;

    static string? SystemFor(Leg leg) => leg.Mode switch
    {
        "TRA" => "TRA",
        "BUS" => leg.City?.ToUpperInvariant() switch
        {
            "TAIPEI" or "TPE" or "臺北市" or "台北市" => "Taipei",
            "NEWTAIPEI" or "NWT" or "NTPC" or "新北市" => "NewTaipei",
            _ => Route.Supported.FirstOrDefault(r => r.Number == RouteNumber(leg))?.City
        },
        "METRO" when leg.Operator is "TRTC" or "TYMC" => leg.Operator,
        "METRO" when new[] { "文湖線", "板南線", "淡水信義線", "松山新店線", "中和新蘆線", "小碧潭支線", "新北投支線" }
            .Contains(leg.Name) => "TRTC",
        "METRO" when leg.Name.Contains("機場捷運") => "TYMC",
        "LIGHT_RAIL" when leg.Name.Contains("淡海") => "NTDLRT",
        "LIGHT_RAIL" when leg.Name.Contains("安坑") => "NTALRT",
        _ => null
    };

    static JsonElement[] Scope(JsonElement scope, string key) => scope.ValueKind == JsonValueKind.Object &&
        scope.TryGetProperty(key, out var items) && items.ValueKind == JsonValueKind.Array ? items.EnumerateArray().ToArray() : [];
    static bool Named(JsonElement row, string field, string name) => Normalize(Text(row, field)) is { Length: > 0 } value &&
        value == Normalize(name);
    static string Normalize(string text) => text.Split('(', '（')[0].Trim().Replace('台', '臺').Replace(" ", "");
    static string Text(JsonElement row, string key) => row.ValueKind == JsonValueKind.Object && row.TryGetProperty(key, out var value)
        ? value.ValueKind == JsonValueKind.Object ? Text(value, "Zh_tw") : value.ToString() : "";
    static int? Number(JsonElement row, string key) => int.TryParse(Text(row, key), out var value) ? value : null;
}
