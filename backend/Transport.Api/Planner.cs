namespace GreenWay;

public record Point(double Lat, double Lng, string? Label = null);
public record JourneyRequest(Point? Origin, Point? Destination, int MaxWalkMeters = 500,
    string WalkSpeedMode = "STANDARD", string[]? Modes = null, string SortBy = "FASTEST", bool NeedElevator = false,
    DateTimeOffset? Depart = null, DateTimeOffset? Arrival = null);

public static class Planner
{
    readonly record struct Option(int WalkMeters, object Row);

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
        async Task<(Option[] Rows, bool Failed)> DirectRoute(Route route)
        {
            try
            {
                if (!await boards.Serves(route, a, b, request.MaxWalkMeters, ct)) return ([], false);
                var board = await boards.Get(route, ct);
                return (DirectOptions(board, a, b, request.MaxWalkMeters, speed), board.Fallback);
            }
            catch (Exception ex) when (!ct.IsCancellationRequested && ex is HttpRequestException or
                InvalidDataException or TaskCanceledException or System.Text.Json.JsonException or KeyNotFoundException or InvalidOperationException)
            { log.LogWarning("Bus {Route} failed: {Reason}", route.Key, (ex as HttpRequestException)?.StatusCode?.ToString() ?? ex.GetType().Name); return ([], true); }
        }
        var immediate = request.Depart == null && request.Arrival == null;
        var applicable = immediate && !request.NeedElevator && (request.Modes == null || request.Modes.Contains("BUS"));
        if (boards.Source == "Tdx")
        {
            async Task<(string[] Routes, Option[] Rows, bool Failed)> CityBuses(string city)
            {
                try
                {
                    var stops = await official.PlanningBusStops(city, ct);
                    var matches = stops.Where(route => Connects(route.Visits, a, b, request.MaxWalkMeters)).ToArray();
                    var batches = await Task.WhenAll(matches.Chunk(20).Select(async batch =>
                    {
                        (DateTimeOffset UpdatedAt, Dictionary<string, Arrival[]> Routes) arrivals = (clock.GetUtcNow(), new());
                        var failed = false;
                        try { arrivals = await official.PlanningBusArrivals(city, batch.Select(x => x.Route.Number), ct); }
                        catch (Exception ex) when (!ct.IsCancellationRequested && IsFeedFailure(ex))
                        {
                            log.LogWarning("TDX {City} bus arrival batch unavailable ({Reason})", city, ex.GetType().Name);
                            failed = true;
                        }

                        var readAt = clock.GetUtcNow();
                        var rows = batch.SelectMany(route =>
                        {
                            var snapshot = new Snapshot(arrivals.UpdatedAt, arrivals.Routes.GetValueOrDefault(route.Route.Number) ?? []);
                            var board = Boards.Project(route.Route, route.Visits, snapshot, readAt, failed, boards.Source);
                            return DirectOptions(board, a, b, request.MaxWalkMeters, speed);
                        }).ToArray();
                        return (Rows: rows, Failed: failed);
                    }));
                    return (matches.Select(x => x.Route.Key).ToArray(), batches.SelectMany(x => x.Rows).ToArray(),
                        batches.Any(x => x.Failed));
                }
                catch (Exception ex) when (!ct.IsCancellationRequested && IsFeedFailure(ex))
                {
                    log.LogWarning("TDX {City} bus route directory or stop order unavailable ({Reason})", city, ex.GetType().Name);
                    var fallbackRoutes = Route.Supported.Where(route => route.City == city).ToArray();
                    var fallback = await Task.WhenAll(fallbackRoutes.Select(DirectRoute));
                    return (fallbackRoutes.Select(route => route.Key).ToArray(), fallback.SelectMany(x => x.Rows).ToArray(), true);
                }
            }

            var buses = applicable
                ? Task.WhenAll(OfficialTransit.BusCities.Select(CityBuses))
                : Task.FromResult(Array.Empty<(string[] Routes, Option[] Rows, bool Failed)>());
            var state = request.NeedElevator ? "ACCESSIBILITY_UNVERIFIED" : "OK";
            Plan[] plans = [];
            if (!request.NeedElevator)
            {
                try { plans = await maas.Get(request, speed, ct); }
                catch (Exception ex) when (!ct.IsCancellationRequested && ex is HttpRequestException or
                    TaskCanceledException or InvalidDataException or System.Text.Json.JsonException or InvalidOperationException)
                {
                    log.LogWarning("MaaS failed: {Reason}", (ex as HttpRequestException)?.StatusCode?.ToString() ?? ex.GetType().Name);
                    state = (ex as HttpRequestException)?.StatusCode == System.Net.HttpStatusCode.TooManyRequests ? "RATE_LIMITED" : "UNAVAILABLE";
                }
            }
            var results = await buses;
            return Results.Ok(new
            {
                source = "Tdx",
                maasStatus = state,
                coverage = results.SelectMany(x => x.Routes),
                generatedAt = clock.GetUtcNow(),
                fallback = results.Any(x => x.Failed) || state != "OK",
                candidates = Combine(request.SortBy, plans.Select(p => new Option(p.WalkMeters, p)),
                    results.SelectMany(x => x.Rows))
            });
        }
        if (!immediate) return Results.BadRequest("Demo supports current departures only");
        var demoBuses = applicable ? await Task.WhenAll(Route.Supported.Select(DirectRoute)) : [];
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
                demoBuses.SelectMany(x => x.Rows))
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

    static Option[] DirectOptions(Board board, Point origin, Point destination, int radius, int speed)
    {
        int Distance(Point point, BoardRow row) => (int)Math.Ceiling(Geo.Meters(point.Lat, point.Lng, row.Lat, row.Lng));
        var starts = board.Stops.Select(row => (row, meters: Distance(origin, row))).Where(x => x.meters <= radius);
        var ends = board.Stops.Select(row => (row, meters: Distance(destination, row))).Where(x => x.meters <= radius);
        var pairs = from start in starts
                    from end in ends
                    where start.row.Pattern == end.row.Pattern && start.row.Direction == end.row.Direction &&
                          start.row.Seq < end.row.Seq && start.row.StopUid != end.row.StopUid
                    let walk = (int)Math.Ceiling((double)start.meters / speed)
                    let seconds = start.row.EtaSeconds
                    let margin = seconds - walk * 60
                    let status = margin switch { null => start.row.Status, < 60 => "MISSED", < 120 => "TIGHT", _ => "CATCHABLE" }
                    orderby margin >= 60 descending, start.meters + end.meters, start.row.Seq
                    select new
                    {
                        candidateId = $"{board.Route}:{start.row.Pattern}:{start.row.Direction}:{start.row.Seq}:{end.row.Seq}",
                        badgeType = "BUS_DIRECT",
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
                            start.row.UpdatedAt,
                            note = status switch
                            {
                                "MISSED" => "本班恐趕不上，請等候後續班次資訊",
                                "STALE" => "資料延遲，請更新",
                                "UNAVAILABLE" => "尚無預估到站時間",
                                _ => $"步行 {walk} 分 · 約 {Math.Ceiling(seconds.GetValueOrDefault() / 60d)} 分後進站 · " + (status == "TIGHT" ? "時間緊迫" : "可趕上")
                            }
                        }
                    };
        return pairs.DistinctBy(p => (p.routeTitle, p.boardingStop.StopUid))
            .Take(8).Select(p => new Option(p.walkMeters, p)).ToArray();
    }
}

