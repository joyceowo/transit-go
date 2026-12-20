namespace GreenWay;

public record Point(double Lat, double Lng, string? Label = null);
public record JourneyRequest(Point? Origin, Point? Destination, int MaxWalkMeters = 500,
    string WalkSpeedMode = "STANDARD", string[]? Modes = null, string SortBy = "FASTEST", bool NeedElevator = false,
    DateTimeOffset? Depart = null, DateTimeOffset? Arrival = null);

public static class Planner
{
    readonly record struct Option(int WalkMeters, object Row, string? Id = null, bool Catchable = true);

    static IEnumerable<object> Combine(string sort, IEnumerable<Option> planned, IEnumerable<Option> direct)
    {
        var rows = planned.Concat(direct);
        if (sort == "LEAST_WALK") rows = rows.OrderBy(x => x.WalkMeters);
        return rows.Select(x => x.Row);
    }

    public static (int? Eta, string Status) Pick(int walk, int[] times)
    {
        var eta = times.Order().FirstOrDefault(t => t >= walk + 1, -1);
        return eta < 0 ? (null, "MISSED") : (eta, eta - walk == 1 ? "TIGHT" : "CATCHABLE");
    }

    public static async Task<IResult> Compare(JourneyRequest request, TimeProvider clock, Boards boards, Maas maas,
        OfficialTransit official, ILogger<Maas> log, CancellationToken ct)
    {
        var speed = request.WalkSpeedMode switch { "SLOW" => 60, "STANDARD" => 75, "FAST" => 90, _ => 0 };
        if (request.Origin is not { } a || request.Destination is not { } b || !Geo.Valid(a.Lat, a.Lng) ||
           !Geo.Valid(b.Lat, b.Lng) || speed == 0 || request.MaxWalkMeters is < 1 or > 1500 ||
           request.SortBy is not ("FASTEST" or "EASIEST" or "CHEAPEST" or "LEAST_WALK") ||
           request.Modes is { Length: 0 } || request.Depart != null && request.Arrival != null ||
           (request.Depart ?? request.Arrival) <= clock.GetUtcNow() ||
           request.Modes?.Any(m => m is not ("BUS" or "METRO" or "TRA" or "LIGHT_RAIL")) == true)
            return Results.BadRequest();
        var now = clock.GetUtcNow();
        async Task<Board?> DirectBoard(Route route)
        {
            try
            {
                if (!await boards.Serves(route, a, b, request.MaxWalkMeters, ct)) return null;
                return await boards.Get(route, ct);
            }
            catch (Exception ex) when (!ct.IsCancellationRequested && ex is HttpRequestException or
                InvalidDataException or TaskCanceledException or System.Text.Json.JsonException or KeyNotFoundException or InvalidOperationException)
            { log.LogWarning("Bus {Route} failed: {Reason}", route.Key, (ex as HttpRequestException)?.StatusCode?.ToString() ?? ex.GetType().Name); return null; }
        }
        var immediate = request.Depart == null && request.Arrival == null;
        var applicable = immediate && !request.NeedElevator && (request.Modes == null || request.Modes.Contains("BUS"));
        if (boards.Source == "Tdx")
        {
            async Task<(string City, (Route Route, Visit[] Visits)[]? Matches)> Discover(string city)
            {
                try
                {
                    var patterns = await official.BusPatterns(city, ct);
                    return (city, patterns.Where(x => Connects(x.Visits, a, b, request.MaxWalkMeters)).ToArray());
                }
                catch (Exception ex) when (!ct.IsCancellationRequested && IsFeedFailure(ex))
                {
                    log.LogWarning("TDX {City} stop order unavailable ({Reason})", city, ex.GetType().Name);
                    return (city, null);
                }
            }

            async Task<(string[] Routes, Board[] Rows, bool Failed)> CityBuses(string city,
                (Route Route, Visit[] Visits)[]? matches, bool bothCities)
            {
                if (matches == null)
                {
                    if (official.RetrySeconds > 0) return ([], [], true);
                    var fallbackRoutes = Route.Supported.Where(route => route.City == city).ToArray();
                    var fallback = await Task.WhenAll(fallbackRoutes.Select(DirectBoard));
                    return (fallbackRoutes.Select(route => route.Key).ToArray(), fallback.OfType<Board>().ToArray(), true);
                }
                if (matches.Length == 0) return ([], [], false);
                HashSet<string>? listed = null;
                OfficialTransit.BusTimes? times = null;
                try
                {
                    listed = await official.ListedRoutes(city, bothCities, ct);
                    if (listed != null) matches = matches.Where(x => listed.Contains(x.Route.Number)).ToArray();
                    if (matches.Length == 0) return ([], [], false);
                    times = await official.PlanningBusArrivals(city, matches.Select(x => x.Route.Number), ct, bothCities);
                }
                catch (Exception ex) when (!ct.IsCancellationRequested && IsFeedFailure(ex))
                {
                    log.LogWarning("TDX {City} bus data unavailable ({Reason})", city, ex.GetType().Name);
                }

                // Without a cached directory, require independent confirmation from the city ETA feed.
                // Keep rows with a non-operating StopStatus but never invent their arrival times.
                if (listed == null)
                    matches = matches.Where(x => times?.Routes.ContainsKey(x.Route.Number) == true).ToArray();
                var failed = times == null || times.Fallback || times.Routes.Count == 0;
                var readAt = clock.GetUtcNow();
                var rows = matches.Select(route =>
                {
                    var snapshot = new Snapshot(times?.UpdatedAt ?? readAt, times?.Routes.GetValueOrDefault(route.Route.Number) ?? []);
                    return Boards.Project(route.Route, route.Visits, snapshot, readAt, failed, boards.Source);
                }).ToArray();
                return (matches.Select(x => x.Route.Key).ToArray(), rows, failed);
            }

            async Task<(string[] Routes, Board[] Rows, bool Failed)[]> SearchBuses()
            {
                if (!applicable) return [];
                official.BeginSearch();
                try
                {
                    var cities = await Task.WhenAll(OfficialTransit.BusCities.Select(Discover));
                    var share = official.ConcurrentSearch || cities.Count(x => x.Matches is { Length: > 0 }) > 1;
                    return await Task.WhenAll(cities.Select(x => CityBuses(x.City, x.Matches, share)));
                }
                finally { official.EndSearch(); }
            }
            // Complete shared reads before spending the remaining quota on per-journey plans.
            var results = await SearchBuses();
            var state = request.NeedElevator ? "ACCESSIBILITY_UNVERIFIED" : "OK";
            Plan[] plans = [];
            if (!request.NeedElevator)
            {
                try { plans = await maas.Get(request, speed, ct); }
                catch (Exception ex) when (!ct.IsCancellationRequested && ex is HttpRequestException or
                    TaskCanceledException or InvalidDataException or System.Text.Json.JsonException or InvalidOperationException)
                {
                    log.LogWarning("MaaS failed: {Reason}", (ex as HttpRequestException)?.StatusCode?.ToString() ?? ex.GetType().Name);
                    state = ex switch
                    {
                        TdxAuthenticationException => "AUTH_FAILED",
                        HttpRequestException { StatusCode: System.Net.HttpStatusCode.TooManyRequests } => "RATE_LIMITED",
                        _ => "UNAVAILABLE"
                    };
                }
            }
            var verification = new TransferAvailability(official, log, ct);
            var excluded = new Dictionary<string,string>();
            var precaution = new Dictionary<string,string>();
            var unknown = new HashSet<string>();
            var direct = new List<Option>();
            var liveBoards = results.SelectMany(x => x.Rows).ToArray();
            foreach (var board in liveBoards)
            {
                var city = board.Route.Split(':')[0];
                var notices = await verification.Notices(city);
                if (notices == null) unknown.Add(city);
                direct.AddRange(DirectOptions(board, a, b, request.MaxWalkMeters, speed, notices, excluded, precaution));
            }
            var available = new List<Option>();
            foreach (var plan in plans)
            {
                foreach (var (leg, index) in plan.Legs.Select((l,i) => (l,i)))
                {
                    if (leg.Mode != "BUS" && !(leg.Mode == "METRO" &&
                        (leg.Operator == "NTMC" || leg.Name.Contains("環狀線")))) continue;
                    if (leg.Mode == "BUS" && ServiceEnded(leg, liveBoards, clock.GetUtcNow()))
                    {
                        precaution.Remove(plan.CandidateId);
                        excluded[plan.CandidateId] = $"{leg.Name} · {leg.From}末班車已過";
                        break;
                    }
                    var check = await verification.Check(leg, index, immediate);
                    if (check.Status == "UNVERIFIED") unknown.Add(check.Source);
                    if (check.Status == "AVOID") precaution[plan.CandidateId] = $"{leg.Name} · {check.Detail}";
                    if (check.Status != "SUSPENDED") continue;
                    precaution.Remove(plan.CandidateId);
                    excluded[plan.CandidateId] = $"{leg.Name} · {check.Detail}";
                    break;
                }
                if (!excluded.ContainsKey(plan.CandidateId)) available.Add(new(plan.WalkMeters, plan, plan.CandidateId));
            }
            var optionsNow = available.Concat(direct).ToArray();
            bool Risk(Option o) => precaution.ContainsKey(o.Id!);
            if (optionsNow.Any(Risk))
            {
                if (unknown.Count == 0 && optionsNow.Any(o => o.Catchable && !Risk(o)))
                {
                    foreach (var o in optionsNow.Where(Risk)) excluded[o.Id!] = precaution[o.Id!];
                    direct.RemoveAll(Risk);
                    available.RemoveAll(Risk);
                }
                else unknown.Add("公告範圍待確認");
            }
            var partial = results.Any(x => x.Failed) || state != "OK";
            var retry = official.RetrySeconds;
            return Results.Ok(new
            {
                source = "Tdx",
                maasStatus = state,
                coverage = results.SelectMany(x => x.Routes),
                generatedAt = clock.GetUtcNow(),
                fallback = partial,
                retryAfterSeconds = (partial || unknown.Count > 0) && retry > 0 ? retry : (int?)null,
                excluded, precaution, uncheckedSystems = unknown,
                candidates = Combine(request.SortBy, available, direct)
            });
        }
        if (!immediate) return Results.BadRequest("Demo supports current departures only");
        var demoBuses = applicable ? await Task.WhenAll(Route.Supported.Select(DirectBoard)) : [];
        var options = new[]{
            new {Mode="METRO",Name="淡水信義線",Start=Demo.Hubs[0],End=Demo.Hubs[2],Times=new[]{2,6,12},Ride=16,Fare=25},
            new {Mode="BUS",Name="信義幹線",Start=Demo.Stops[0].Stop,End=Demo.Hubs[3],Times=new[]{1,7,19},Ride=24,Fare=15}
        };
        int Walk(int meters) => (int)Math.Ceiling((double)meters / speed);
        var candidates = from o in options
                         where (request.Modes == null || request.Modes.Contains(o.Mode)) &&
                             (!request.NeedElevator || (o.Start.HasElevator == true && o.End.HasElevator == true))
                         let start = (int)Math.Ceiling(Geo.Meters(a.Lat, a.Lng, o.Start.Lat, o.Start.Lng))
                         let end = (int)Math.Ceiling(Geo.Meters(b.Lat, b.Lng, o.End.Lat, o.End.Lng))
                         where Math.Max(start, end) <= request.MaxWalkMeters
                         let walk = Walk(start)
                         let pick = Pick(walk, o.Times)
                         where pick.Eta.HasValue
                         let duration = pick.Eta.GetValueOrDefault() + o.Ride + Walk(end)
                         orderby request.SortBy switch { "CHEAPEST" => o.Fare, "EASIEST" or "LEAST_WALK" => start + end, _ => duration }, duration
                         select new
                         {
                             walkMeters = start + end,
                             candidateId = "DEMO_" + o.Mode,
                             badgeType = o.Mode + "_DIRECT",
                             routeTitle = o.Name,
                             boardingStop = new { o.Start.StopUid, o.Start.Name, walkMeters = start, walkMinutes = walk },
                             alightingStop = new { o.End.StopUid, o.End.Name, walkMeters = end, walkMinutes = Walk(end) },
                             catchability = new
                             {
                                 status = pick.Status,
                                 recommendedEtaMinutes = pick.Eta,
                                 bufferMinutes = pick.Eta - walk,
                                 upcomingEtasMinutes = o.Times,
                                 note = (pick.Eta > o.Times[0] ? "首班恐趕不上 · " : "") + $"步行 {walk} 分 · 建議搭 {pick.Eta} 分後班次"
                             },
                             totalDurationMinutes = duration,
                             estimatedArrivalTime = now.ToOffset(TimeSpan.FromHours(8)).AddMinutes(duration).ToString("HH:mm"),
                             transferCount = 0,
                             fare = new { amount = o.Fare, currency = "TWD", tpassIncluded = true },
                             amenities = new { lowFloorBus = o.Mode == "BUS" ? (bool?)true : null, crowdingLevel = o.Mode == "METRO" ? "MODERATE" : null }
                         };
        return Results.Ok(new
        {
            source = "Demo",
            generatedAt = now,
            dataFreshnessSeconds = 0,
            candidates = Combine(request.SortBy, candidates.Select(p => new Option(p.walkMeters, p)),
                demoBuses.OfType<Board>().SelectMany(x => DirectOptions(x, a, b, request.MaxWalkMeters, speed)))
        });
    }

    internal static bool IsFeedFailure(Exception ex) => ex is HttpRequestException or InvalidDataException or TaskCanceledException or
        System.Text.Json.JsonException or KeyNotFoundException or InvalidOperationException or FormatException;

    static bool Connects(Visit[] visits, Point origin, Point destination, int radius)
    {
        var ends = visits.Where(visit => Geo.Meters(destination.Lat, destination.Lng, visit.Stop.Lat, visit.Stop.Lng) <= radius)
            .ToLookup(visit => (visit.Pattern, visit.Direction));
        return ends.Count != 0 && visits.Any(start =>
            ends[(start.Pattern, start.Direction)].Any(end => end.Seq > start.Seq && end.Stop.StopUid != start.Stop.StopUid) &&
            Geo.Meters(origin.Lat, origin.Lng, start.Stop.Lat, start.Stop.Lng) <= radius);
    }

    public static object[] Direct(Board board, Point origin, Point destination, int radius, int speed) =>
        DirectOptions(board, origin, destination, radius, speed).Select(x => x.Row).ToArray();

    internal static bool ServiceEnded(Leg leg, Board[] boards, DateTimeOffset now)
    {
        if (leg.Depart > now.AddMinutes(18) ||
            leg.Depart.ToOffset(TimeSpan.FromHours(8)).AddHours(-4).Date != now.ToOffset(TimeSpan.FromHours(8)).AddHours(-4).Date ||
            leg.Waypoints.Length < 2) return false;
        var number = string.IsNullOrWhiteSpace(leg.ServiceNumber) ? leg.Name : leg.ServiceNumber;
        var city = leg.City?.ToUpperInvariant() switch
        {
            "TAIPEI" or "TPE" or "臺北市" or "台北市" => "Taipei",
            "NEWTAIPEI" or "NWT" or "NTPC" or "新北市" => "NewTaipei",
            _ => null
        };
        static bool Match(BoardRow r, TripStop p) => p.Lat is double lat && p.Lng is double lng &&
            r.Name.Replace('臺','台') == p.Name.Replace('臺','台') && Geo.Meters(lat,lng,r.Lat,r.Lng) <= 120;
        var starts = (from b in boards where !b.Fallback && b.Route.Split(':')[1] == number &&
                      (city == null || b.Route.StartsWith(city + ":", StringComparison.Ordinal))
                      from start in b.Stops where Match(start,leg.Waypoints[0]) &&
                      b.Stops.Any(end => end.Pattern == start.Pattern && end.Direction == start.Direction &&
                          end.Seq > start.Seq && Match(end,leg.Waypoints[^1]))
                      select start).ToArray();
        return starts.Length > 0 && starts.All(r => r.Status == "SERVICE_ENDED" &&
            r.UpdatedAt >= now.AddSeconds(-90) && r.UpdatedAt <= now.AddSeconds(15));
    }

    internal static string? BusRestriction(string route, BoardRow first, BoardRow last,
        DateTimeOffset now, OfficialAlert[] alerts, Action<string>? caution = null)
    {
        if (first.Status == "SERVICE_ENDED") return first.Name + "末班車已過";
        foreach (var stop in new[] { first, last })
            if (stop.Status is "SKIPPED" or "NO_SERVICE")
                return stop.Name + (stop.Status == "SKIPPED" ? "取消停靠" : "今日未營運");
        if (alerts.Length == 0) return null;
        // A direct board has no reliable alighting time. Use only restrictions
        // active at boarding, never an invented duration or a downstream ETA.
        var at = now.AddSeconds(first.EtaSeconds ?? 0);
        var leg = new Leg("BUS", route, first.Name, last.Name, "", at, at, 0, last.Seq - first.Seq, []);
        static TransferBusStop Stop(BoardRow r) => new(r.StopId ?? "", r.Name, r.Lat, r.Lng, r.Seq, r.StopUid);
        var pair = new[] { (first.Direction, Stop(first), Stop(last)) };
        foreach (var alert in alerts)
        {
            var impact = TransferAvailability.BusImpact(alert, leg, pair);
            if (impact == "SUSPENDED") return alert.Title;
            if (impact == "AVOID") caution?.Invoke($"{route} · 公告範圍待確認 · {alert.Title}");
        }
        return null;
    }

    static Option[] DirectOptions(Board board, Point origin, Point destination, int radius, int speed,
        OfficialAlert[]? notices = null, Dictionary<string,string>? excluded = null,
        Dictionary<string,string>? precaution = null)
    {
        int Distance(Point point, BoardRow row) => (int)Math.Ceiling(Geo.Meters(point.Lat, point.Lng, row.Lat, row.Lng));
        bool Usable(BoardRow first, BoardRow last, string id)
        {
            if (excluded == null) return true;
            var route = board.Route.Split(':')[1];
            string? warning = null;
            var reason = BusRestriction(route, first, last, board.CalculatedAt ?? board.Fetched, notices ?? [],
                detail => warning = detail);
            if (reason == null)
            {
                if (warning != null && precaution != null) precaution[id] = warning;
                return true;
            }
            excluded[id] = $"{route} · {reason}";
            return false;
        }
        var starts = board.Stops.Select(row => (row, meters: Distance(origin, row))).Where(x => x.meters <= radius);
        var ends = board.Stops.Select(row => (row, meters: Distance(destination, row))).Where(x => x.meters <= radius);
        var pairs = from start in starts
                    from end in ends
                    where start.row.Pattern == end.row.Pattern && start.row.Direction == end.row.Direction &&
                          start.row.Seq < end.row.Seq && start.row.StopUid != end.row.StopUid
                    let id = $"{board.Route}:{start.row.Pattern}:{start.row.Direction}:{start.row.Seq}:{end.row.Seq}"
                    where Usable(start.row, end.row, id)
                    let walk = (int)Math.Ceiling((double)start.meters / speed)
                    let seconds = start.row.EtaSeconds
                    let margin = seconds - walk * 60
                    let status = margin switch { null => start.row.Status, < 60 => "MISSED", < 120 => "TIGHT", _ => "CATCHABLE" }
                    orderby margin >= 60 descending, precaution != null && precaution.ContainsKey(id),
                        start.meters + end.meters, start.row.Seq
                    select new
                    {
                        candidateId = id,
                        badgeType = "BUS_DIRECT",
                        busRoute = board.Route.Replace(':', '/'),
                        start.row.Pattern, start.row.Direction,
                        liveBoard = true,
                        walkMeters = start.meters + end.meters,
                        routeTitle = $"公車 {board.Route.Split(':')[1]} · {start.row.DirectionHint}",
                        boardingStop = new { start.row.StopUid, start.row.Name, walkMeters = start.meters, walkMinutes = walk },
                        alightingStop = new { end.row.StopUid, end.row.Name, walkMeters = end.meters },
                        stopCount = end.row.Seq - start.row.Seq,
                        waypoints = board.Stops.Where(s => s.Pattern == start.row.Pattern &&
                            s.Direction == start.row.Direction && s.Seq >= start.row.Seq && s.Seq <= end.row.Seq)
                            .OrderBy(s => s.Seq).Select(s => new TripStop(s.Name, s.Lat, s.Lng, "stop")),
                        transferCount = 0,
                        catchability = new
                        {
                            status,
                            etaSeconds = seconds,
                            board.CalculatedAt,
                            start.row.UpdatedAt,
                            note = status switch
                            {
                                "MISSED" => "本班恐趕不上，請等候後續班次資訊",
                                "STALE" => "資料延遲，請更新",
                                "NOT_DEPARTED" => "尚未發車",
                                "SKIPPED" => "交管不停靠",
                                "SERVICE_ENDED" => "末班車已過",
                                "NO_SERVICE" => "今日未營運",
                                _ when seconds == null => "尚無預估到站時間",
                                _ => $"步行 {walk} 分 · 約 {Math.Ceiling(seconds.GetValueOrDefault() / 60d)} 分後進站 · " + (status == "TIGHT" ? "時間緊迫" : "可趕上")
                            }
                        }
                    };
        return pairs.DistinctBy(p => (p.routeTitle, p.boardingStop.StopUid))
            .Take(8).Select(p => new Option(p.walkMeters, p, p.candidateId,
                p.catchability.status is "TIGHT" or "CATCHABLE")).ToArray();
    }
}

