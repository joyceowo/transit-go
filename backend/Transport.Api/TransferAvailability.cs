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

    internal Task<OfficialAlert[]?> Notices(string system)
    {
        if (!alerts.TryGetValue(system, out var notices))
            alerts[system] = notices = Fetch(() => official.Alerts(system, ct));
        return notices;
    }

    internal async Task<TransferLegCheck> Check(Leg leg, int index, bool currentJourney = true, TransferRailMatch? matched = null)
    {
        var system = SystemFor(leg);
        if (system == null && leg.Mode == "BUS") system = await ResolveBusCity(leg);
        if (system == null)
            return new(index, "UNVERIFIED", "TDX", "缺少可核對的營運單位或路線");
        TransferRailMatch? train = null;
        if (leg.Mode == "TRA")
        {
            train = matched ?? await MatchTrain(new(leg.Mode, leg.Name, leg.Headsign, leg.ServiceNumber,
                new(0, 0, leg.From), new(0, 0, leg.To), leg.Depart, leg.Arrive));
            if (train?.Suspended == true)
                return new(index, "SUSPENDED", "TDX_TRA", "官方日班表標示停駛或上下車站停靠取消", train.TrainNo);
        }
        if (await Notices(system) is not { } feed)
            return new(index, "UNVERIFIED", system, "官方通阻資料暫時無法核對", train?.TrainNo);
        if (system == "NTMC")
        {
            if (!currentJourney)
                return new(index, "UNVERIFIED", system, "環狀線即時狀態無法確認預約時段");
            if (feed.FirstOrDefault() is not { } current)
                return new(index, "CHECKED", system, "環狀線目前正常運作，請留意後續公告");
            if (current.AvoidIfPossible)
                return new(index, "AVOID", system, "環狀線停駛範圍待確認 · " + current.Description);
            return CircularLine.Blocks(current.Restriction, leg) switch
            {
                true => new(index, "SUSPENDED", system, current.Title),
                false => new(index, "CHECKED", system, "搭乘區間未經停駛路段"),
                null => new(index, "UNVERIFIED", system, current.Title)
            };
        }

        var relevant = feed.Where(alert => AppliesAt(alert, leg)).ToArray();
        var route = RouteNumber(leg);
        var busScopes = leg.Mode == "BUS" ? relevant.Where(alert => BusPotential(alert, route, leg)).ToArray() : [];
        (int Direction, TransferBusStop Board, TransferBusStop Alight)[] bus = [];
        if (busScopes.Length != 0)
            bus = BusMatches(await RouteStops(system, route) ?? [], leg);
        var trainCheck = leg.Mode == "TRA" ? TrainAlert(relevant, leg, train, index) : null;
        if (trainCheck?.Status == "SUSPENDED") return trainCheck;
        var blocked = relevant.FirstOrDefault(alert => Blocks(alert, leg, train?.TrainNo, bus));
        if (blocked != null)
            return new(index, "SUSPENDED", system, blocked.Title, train?.TrainNo);
        if (trainCheck != null) return trainCheck;
        if (busScopes.FirstOrDefault(x => BusImpact(x, leg, bus) == "AVOID") is { } uncertain)
            return new(index, "AVOID", system, "公告範圍待確認 · " + uncertain.Title);
        if (leg.Mode == "TRA" && train?.Suspended != false)
            return new(index, "UNVERIFIED", system, "已查通阻，日班表未能確認同車次停駛狀態", train?.TrainNo);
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

    internal static TransferLegCheck? TrainAlert(IEnumerable<OfficialAlert> alerts, Leg leg,
        TransferRailMatch? match, int index)
    {
        if (leg.Mode != "TRA") return null;
        var number = match?.TrainNo ?? leg.ServiceNumber?.Trim();
        if (string.IsNullOrEmpty(number) || !number.All(char.IsAsciiDigit)) return null;
        TransferLegCheck? caution = null;
        foreach (var alert in alerts.Where(a => AppliesAt(a, leg)))
        {
            var title = alert.Title;
            if (!IsBlockingTitle(title.Replace("部分", "")) ||
                new[] { "無停駛", "並未", "照常行駛", "不影響", "取消停靠解除" }.Any(title.Contains)) continue;
            var trains = Scope(alert.Scope, "Trains");
            if (trains.Length == 0) continue;
            foreach (var train in trains.Where(t => Text(t, "TrainNo").Trim() == number))
            {
                var uncertain = match == null || !IsBlockingTitle(title) ||
                    title.Contains("預計") || title.Contains("可能") ||
                    Scope(alert.Scope, "LineSections").Length != 0;
                var date = Text(train, "TrainDate");
                if (date.Length > 0)
                {
                    if (match?.OriginDay is not { } day ||
                        !DateOnly.TryParseExact(date, "yyyy-MM-dd", out var origin)) uncertain = true;
                    else if (day != origin) continue;
                }
                if (Number(train, "Direction") is 0 or 1)
                {
                    if (match?.Direction is not (0 or 1)) uncertain = true;
                    else if (Number(train, "Direction") != match.Direction) continue;
                }
                var stations = Scope(alert.Scope, "Stations");
                if (stations.Length != 0)
                {
                    bool Endpoint(JsonElement stop, string? id, string name, DateTimeOffset at)
                    {
                        if (!ActiveAt(alert, at)) return false;
                        if (Number(stop,"Direction") is 0 or 1 && match?.Direction is 0 or 1 &&
                            Number(stop,"Direction") != match.Direction) return false;
                        var key = Text(stop, "StationID");
                        return key.Length > 0 && !string.IsNullOrEmpty(id) ? key == id :
                            TransferRailTimetable.Station(Text(stop, "StationName"), name);
                    }
                    if (!stations.Any(s => Endpoint(s, match?.BoardId, leg.From, leg.Depart) ||
                        Endpoint(s, match?.AlightId, leg.To, leg.Arrive)))
                    {
                        if (stations.All(s => Text(s,"StationName").Length > 0 ||
                            (match != null && Text(s,"StationID").Length > 0))) continue;
                        uncertain = true;
                    }
                }
                else if (title.Contains("停靠") || title.Contains("區間")) uncertain = true;
                var detail = $"臺鐵 {number} 次 · {title}";
                if (!uncertain) return new(index, "SUSPENDED", "TRA", detail, number);
                caution = new(index, "AVOID", "TRA", "公告範圍待確認 · " + detail, number);
            }
        }
        return caution;
    }

    internal static bool Blocks(OfficialAlert alert, Leg leg, string? trainNo,
        (int Direction, TransferBusStop Board, TransferBusStop Alight)[] bus)
    {
        if (leg.Mode == "BUS") return BusImpact(alert, leg, bus) == "SUSPENDED";
        if (!AppliesAt(alert, leg) || !IsBlockingTitle(alert.Title)) return false;
        var scope = alert.Scope;
        var skip = alert.Title.Contains("停靠");
        var trains = Scope(scope, "Trains");
        // Train-scoped notices require date, direction and stop matching in TrainAlert.
        if (trains.Length != 0) return false;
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

    // Text-only notices can justify a precautionary detour, never a confirmed
    // suspension. Keep suffixes (260區 vs 260) and the full stop name intact.
    static bool TextScope(OfficialAlert alert, string route, Leg leg)
    {
        if (Scope(alert.Scope,"Routes").Length != 0 || Scope(alert.Scope,"Stops").Length != 0) return false;
        var text = alert.Title.Replace("臺","台").Replace(" ","");
        if (text.Length > 256 || route.Length is 0 or > 48) return false;
        var name = route.Replace("臺","台").Replace(" ","");
        var prefix = @"(?:^|公車|路線|市區公車|[、，,「【])";
        var suffix = @"(?=路線|路公車|公車|線|部分|全線|雙向|單向|停駛|暫停|取消停靠|不停靠|[、，,」】（(])";
        if (System.Text.RegularExpressions.Regex.IsMatch(text,
            prefix + System.Text.RegularExpressions.Regex.Escape(name) + suffix)) return true;
        foreach (var endpoint in new[] { leg.From, leg.To })
        {
            var stop = endpoint.Replace("臺","台").Replace(" ","");
            if (stop.Length < 2) continue;
            if (text.Contains($"「{stop}」") || text.Contains($"【{stop}】") ||
                text.StartsWith(stop + "取消停靠", StringComparison.Ordinal) ||
                text.StartsWith(stop + "暫停停靠", StringComparison.Ordinal)) return true;
        }
        return false;
    }

    static bool BusPotential(OfficialAlert alert, string route, Leg leg)
    {
        if (!IsBlockingTitle(alert.Title.Replace("部分", ""))) return false;
        var routes = Scope(alert.Scope, "Routes");
        if (routes.Length > 0) return routes.Any(r => Text(r,"RouteName").Trim() == route);
        return TextScope(alert,route,leg) || Scope(alert.Scope, "Stops").Any(r => Text(r,"StopName") == "" ||
            Named(r, "StopName", leg.From) || Named(r, "StopName", leg.To));
    }

    internal static string? BusImpact(OfficialAlert alert, Leg leg,
        (int Direction, TransferBusStop Board, TransferBusStop Alight)[] bus)
    {
        var route = RouteNumber(leg);
        if (!AppliesAt(alert, leg) || !BusPotential(alert, route, leg)) return null;
        var routes = Scope(alert.Scope, "Routes");
        var stops = Scope(alert.Scope, "Stops");
        if (routes.Length == 0 && stops.Length == 0) return "AVOID";
        var partial = alert.Title.Contains("部分");
        if (bus.Length == 0)
            return routes.Length > 0 || stops.Any(s => Named(s,"StopName",leg.From) ||
                Named(s,"StopName",leg.To)) ? "AVOID" : null;
        var possible = false;
        foreach (var (direction, board, alight) in bus)
        {
            bool Matches(JsonElement row) => Number(row,"Direction") is not (0 or 1) ||
                Number(row,"Direction") == direction;
            var matching = routes.Where(r => Text(r,"RouteName").Trim() == route && Matches(r)).ToArray();
            if (routes.Length > 0 && matching.Length == 0) continue;
            var directed = matching.Any(r => Number(r,"Direction") == direction) ||
                alert.Title.Contains("雙向") || alert.Title.Contains("全線");
            if (stops.Length == 0 && ActiveAt(alert, leg.Depart))
            {
                if (directed && !partial && !alert.Title.Contains("停靠") && bus.Length == 1)
                    return "SUSPENDED";
                possible = true;
            }
            foreach (var stop in stops.Where(Matches))
            foreach (var (endpoint, at) in new[] { (board, leg.Depart), (alight, leg.Arrive) })
            {
                if (!ActiveAt(alert, at)) continue;
                var id = Text(stop,"StopID");
                var uid = Text(stop,"StopUID");
                var byId = id.Length > 0 && endpoint.Id.Length > 0;
                var actualUid = endpoint.Uid.StartsWith("TDX:BUS:", StringComparison.Ordinal)
                    ? endpoint.Uid[8..] : endpoint.Uid;
                var byUid = uid.Length > 0 && actualUid.Length > 0;
                if (byId && id != endpoint.Id || byUid && uid != actualUid) continue;
                if (byId || byUid)
                {
                    if (!partial && bus.Length == 1) return "SUSPENDED";
                    possible = true;
                }
                else if (Named(stop,"StopName",endpoint.Name) ||
                    routes.Length > 0 && Text(stop,"StopName") == "") possible = true;
            }
        }
        return possible ? "AVOID" : null;
    }

    internal static bool IsBlockingTitle(string title)
    {
        if (new[] { "恢復", "演練", "部分", "取消停駛", "不停駛", "未停駛", "停駛取消", "預警", "末班後", "解除", "照常營運" }.Any(title.Contains))
            return false;
        return new[] { "停駛", "取消停靠", "不停靠", "暫停停靠", "暫停營運", "停止營運", "今日未營運" }.Any(title.Contains);
    }

    static (int Direction, TransferBusStop Board, TransferBusStop Alight)[] BusMatches(TransferBusPattern[] patterns, Leg leg)
    {
        if (leg.Waypoints.FirstOrDefault() is not { Lat: double, Lng: double } origin ||
            leg.Waypoints.LastOrDefault() is not { Lat: double, Lng: double } destination) return [];
        return (from pattern in patterns from board in pattern.Stops
                where NearStop(board, origin)
                from alight in pattern.Stops
                where alight.Sequence > board.Sequence && NearStop(alight, destination)
                select (pattern.Direction, board, alight)).DistinctBy(match =>
                    (match.Direction, match.board.Id, match.board.Uid, match.alight.Id, match.alight.Uid)).ToArray();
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
        "METRO" when leg.Name.Contains("環狀線") || leg.Operator == "NTMC" => "NTMC",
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
