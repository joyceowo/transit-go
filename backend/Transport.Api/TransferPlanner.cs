namespace GreenWay;

public record TransferService(string Mode, string Name, string? Headsign, string? ServiceNumber,
    Point Board, Point Alight, DateTimeOffset Departure, DateTimeOffset? Arrival = null, string? City = null);
public record TransferRequest(Point? Origin, Point? Destination, TransferService? Connection,
    int SecondsToAlight = 0, int WalkSeconds = 0, bool Missed = false,
    string WalkSpeedMode = "STANDARD", string[]? Modes = null, bool FindAlternatives = true,
    TransferService? Incoming = null);
public record TransferObservation(DateTimeOffset Departure, DateTimeOffset ObservedAt, string Source, bool Exact,
    string? ServiceNumber = null);
public record TransferAssessment(string Status, int BufferSeconds, DateTimeOffset EffectiveDeparture,
    string Basis, TransferObservation? Live);

public sealed class TransferPlanner(IFeed feed, Boards buses, RailBoards rails, OfficialTransit official,
    Maas maas, TimeProvider clock, ILogger<TransferPlanner> log)
{
    const int BoardingBuffer = 60;
    static readonly string[] Modes = ["BUS", "METRO", "TRA", "LIGHT_RAIL"];

    public async Task<IResult> Check(TransferRequest request, CancellationToken ct)
    {
        var now = clock.GetUtcNow();
        var speed = request.WalkSpeedMode switch { "SLOW" => 60, "STANDARD" => 75, "FAST" => 90, _ => 0 };
        if (!ValidPoint(request.Origin) || !ValidPoint(request.Destination) ||
            request.Connection is not { } connection || !ValidPoint(connection.Board) || !ValidPoint(connection.Alight) ||
            !Modes.Contains(connection.Mode) || speed == 0 || request.SecondsToAlight is < 0 or > 7200 ||
            request.WalkSeconds is < 0 or > 3600 || request.Modes is { Length: 0 } ||
            request.Modes?.Any(mode => !Modes.Contains(mode)) == true ||
            connection.Arrival < connection.Departure || connection.Arrival > connection.Departure.AddDays(1) ||
            connection.Departure < now.AddHours(-8) || connection.Departure > now.AddDays(2))
            return Results.BadRequest();
        if (feed is not TdxFeed) return Results.StatusCode(503);
        if (request.Incoming is { } incoming && (incoming.Mode != "TRA" || !ValidPoint(incoming.Board) ||
            !ValidPoint(incoming.Alight) || incoming.Arrival is not { } arrival || arrival < incoming.Departure ||
            incoming.Departure < now.AddHours(-12) || arrival > now.AddHours(3))) return Results.BadRequest();

        var verification = new TransferAvailability(official, log, ct);
        TransferObservation? observation = null;
        Board? observedBus = null;
        var ended = false;
        TransferRailMatch? train = null;
        TransferObservation? inbound = null;
        DateTimeOffset? scheduledArrival = null;
        if (!request.Missed && request.Incoming is { } current && request.SecondsToAlight > 0)
        {
            try
            {
                var trip = await verification.MatchTrain(current);
                if (trip is { AlightId: { Length: > 0 } id, AlightDeparture: { } departure,
                    AlightArrival: { } arrivalTime, Suspended: false })
                {
                    scheduledArrival = arrivalTime;
                    var (rows, _, fallback) = await rails.Snapshot("TRA", id, ct);
                    if (!fallback) inbound = ArrivalEstimate(trip with { BoardId = id, Departure = departure },
                        arrivalTime, rows, clock.GetUtcNow());
                }
            }
            catch (Exception e) when (!ct.IsCancellationRequested && e is HttpRequestException or
                InvalidDataException or TaskCanceledException or System.Text.Json.JsonException)
            { log.LogWarning("Incoming train unavailable ({Reason})", e.GetType().Name); }
        }
        if (!request.Missed && connection.Departure <= now.AddMinutes(18))
        {
            try
            {
                if (connection.Mode == "TRA")
                {
                    train = await verification.MatchTrain(connection);
                    if (train is { Suspended: false })
                    {
                        var (rows, _, fallback) = await rails.Snapshot("TRA", train.BoardId, ct);
                        if (!fallback) observation = TransferRailTimetable.Live(train, rows, clock.GetUtcNow());
                    }
                }
                else if (connection.Mode == "BUS")
                {
                    var number = string.IsNullOrWhiteSpace(connection.ServiceNumber) ? connection.Name : connection.ServiceNumber;
                    var city = connection.City?.ToUpperInvariant() switch
                    {
                        "TAIPEI" or "TPE" or "臺北市" or "台北市" => "Taipei",
                        "NEWTAIPEI" or "NWT" or "NTPC" or "新北市" => "NewTaipei",
                        _ => Route.Supported.FirstOrDefault(r => r.Number == number)?.City
                    };
                    var route = Route.Supported.FirstOrDefault(r => r.City == city && r.Number == number);
                    if (city != null) route ??= await official.FindBus(city,number,ct);
                    if (route != null)
                    {
                        observedBus = await buses.Get(route,ct);
                        observation = ObserveBus(connection,observedBus);
                    }
                }
                else observation = await Observe(connection, ct);
            }
            catch (Exception e) when (!ct.IsCancellationRequested &&
                e is HttpRequestException or InvalidDataException or TaskCanceledException or System.Text.Json.JsonException)
            {
                log.LogWarning("Transfer live observation unavailable ({Reason})",
                    (e as HttpRequestException)?.StatusCode?.ToString() ?? e.GetType().Name);
            }
        }
        var blockedConnection = false;
        string? precaution = null, suspensionDetail = null;
        if (!request.Missed && connection.Departure <= now.AddMinutes(18) &&
            (connection.Mode is "BUS" or "TRA" || connection.Mode == "METRO" && connection.Name.Contains("環狀線")))
        {
            static TripStop Endpoint(Point p) => new(p.Label ?? "", p.Lat, p.Lng, "stop");
            var leg = new Leg(connection.Mode, connection.Name, connection.Board.Label ?? "",
                connection.Alight.Label ?? "", connection.Headsign ?? "", connection.Departure,
                connection.Arrival ?? connection.Departure, 0, 0,
                [Endpoint(connection.Board), Endpoint(connection.Alight)], connection.ServiceNumber, City: connection.City);
            ended = observedBus != null && Planner.ServiceEnded(leg,[observedBus],clock.GetUtcNow());
            var check = await verification.Check(leg, 0, matched: train);
            blockedConnection = check.Status == "SUSPENDED";
            if (blockedConnection) suspensionDetail = check.Detail;
            if (check.Status == "AVOID") precaution = check.Detail;
        }
        now = clock.GetUtcNow();
        if (inbound != null && !Fresh(inbound.ObservedAt, now)) inbound = null;
        var remaining = Math.Max(request.SecondsToAlight,
            inbound == null ? 0 : (int)Math.Ceiling((inbound.Departure - now).TotalSeconds));
        var assessment = Assess(connection.Departure, now, remaining + request.WalkSeconds,
            request.Missed, observation);
        if (train?.Suspended == true || blockedConnection)
            assessment = assessment with { Status = "MISSED", Basis = "TDX_SUSPENDED", Live = null };
        else if (ended) assessment = assessment with { Status = "MISSED", Basis = "TDX_SERVICE_ENDED" };
        var status = "NOT_NEEDED";
        Plan[] candidates = [];
        var excludedSuspended = 0;
        var reroute = assessment.Status == "MISSED" || precaution != null;
        if (reroute && request.FindAlternatives)
        {
            var ready = now.AddSeconds(remaining);
            // Round up so repeated requests within the minute can share the upstream cache.
            var departure = DateTimeOffset.FromUnixTimeSeconds((ready.ToUnixTimeSeconds() / 60 + 1) * 60);
            var journey = new JourneyRequest(request.Origin, request.Destination, MaxWalkMeters: 500,
                WalkSpeedMode: request.WalkSpeedMode, Modes: request.Modes, Depart: departure);
            try
            {
                var options = (await maas.Get(journey, speed, ct))
                    .Where(plan => CanOffer(plan, connection, ready, clock.GetUtcNow(), speed))
                    .DistinctBy(plan => string.Join("|", plan.Legs.Where(IsRide)
                        .Select(leg => $"{leg.Mode}:{leg.Operator}:{leg.City}:{leg.Name}:{leg.ServiceNumber}:{leg.Depart:O}:{leg.Arrive:O}:{leg.From}:{leg.To}")))
                    .Take(5).ToArray();
                var usable = new List<Plan>();
                foreach (var option in options)
                {
                    if (observedBus != null && option.Legs.Any(l => l.Mode == "BUS" &&
                        Planner.ServiceEnded(l,[observedBus],clock.GetUtcNow()))) continue;
                    var checks = new List<TransferLegCheck>();
                    foreach (var (leg, index) in option.Legs.Select((leg, index) => (leg, index)).Where(pair => IsRide(pair.leg)))
                        checks.Add(await verification.Check(leg, index));
                    if (checks.Any(check => check.Status == "SUSPENDED")) excludedSuspended++;
                    else if (!checks.Any(check => check.Status == "AVOID") &&
                        CanOffer(option, connection, ready, clock.GetUtcNow(), speed))
                        usable.Add(option with { LegChecks = checks.ToArray() });
                }
                candidates = usable.ToArray();
                status = candidates.Length == 0 ? excludedSuspended > 0 ? "SUSPENDED_OPTIONS" : "NO_OPTIONS" : "OK";
            }
            catch (Exception e) when (!ct.IsCancellationRequested &&
                e is HttpRequestException or InvalidDataException or TaskCanceledException or System.Text.Json.JsonException or InvalidOperationException)
            {
                log.LogWarning("Transfer routing unavailable ({Reason})",
                    (e as HttpRequestException)?.StatusCode?.ToString() ?? e.GetType().Name);
                status = (e as HttpRequestException)?.StatusCode == System.Net.HttpStatusCode.TooManyRequests
                    ? "RATE_LIMITED" : "UNAVAILABLE";
            }
        }
        else if (reroute) status = "NOT_REQUESTED";

        return Results.Ok(new { source = "Tdx", assessment, precaution, suspensionDetail, alternativesStatus = status, candidates,
            incomingArrival = inbound?.Departure, incomingObservedAt = inbound?.ObservedAt,
            connectingDelayMinutes = assessment.Basis == "TDX_TRA" ?
                (int?)Math.Round((assessment.EffectiveDeparture - train!.Departure).TotalMinutes) : null,
            incomingDelayMinutes = inbound == null ? (int?)null :
                (int)(inbound.Departure - scheduledArrival!.Value).TotalMinutes,
            trainNo = train?.TrainNo, excludedSuspended, checkedAt = clock.GetUtcNow() });
    }

    internal static TransferObservation? ArrivalEstimate(TransferRailMatch atAlight,
        DateTimeOffset scheduledArrival, IEnumerable<RailRow> rows, DateTimeOffset now)
    {
        var live = TransferRailTimetable.Live(atAlight, rows, now);
        if (live == null || Math.Abs((live.Departure - now).TotalHours) > 3) return null;
        return live with { Departure = scheduledArrival + (live.Departure - atAlight.Departure) };
    }

    static bool ValidPoint(Point? point) => point != null && Geo.Valid(point.Lat, point.Lng) &&
        point.Lat != 0 && point.Lng != 0;
    static string Normalize(string? text) => (text ?? "").Trim().Replace('台', '臺').Replace(" ", "");
    static bool Near(Point a, Point b, int meters) => Geo.Meters(a.Lat, a.Lng, b.Lat, b.Lng) <= meters;
    static bool Fresh(DateTimeOffset observed, DateTimeOffset now) => observed >= now.AddSeconds(-90) && observed <= now.AddSeconds(15);
    static bool IsRide(Leg leg) => Modes.Contains(leg.Mode);

    public static TransferAssessment Assess(DateTimeOffset scheduled, DateTimeOffset now, int readySeconds,
        bool missed, TransferObservation? live)
    {
        if (live != null && !Fresh(live.ObservedAt, now)) live = null;
        // A later same-direction service is not evidence that the original departure is delayed.
        var useLive = live != null && (live.Exact ||
            scheduled > now && Math.Abs((live.Departure - scheduled).TotalSeconds) <= 90);
        var effective = useLive ? live!.Departure : scheduled;
        var buffer = (int)Math.Floor((effective - now).TotalSeconds) - readySeconds;
        return new(missed || buffer < BoardingBuffer ? "MISSED" : buffer < 120 ? "TIGHT" : "CATCHABLE",
            buffer, effective, missed ? "CONFIRMED" : useLive ? live!.Source : "SCHEDULE", live);
    }

    public static bool CanOffer(Plan plan, TransferService missed, DateTimeOffset ready,
        DateTimeOffset now, int speed)
    {
        var first = plan.Legs.FirstOrDefault(IsRide);
        if (first == null || plan.Departure < ready || plan.Departure < now) return false;
        var walk = plan.Legs.TakeWhile(leg => !IsRide(leg)).Where(leg => leg.Mode == "WALK").Sum(leg => leg.Meters);
        var possible = (now > ready ? now : ready).AddSeconds(Math.Ceiling(walk * 60d / speed) + BoardingBuffer);
        if (first.Depart < possible) return false;
        var board = first.Waypoints.FirstOrDefault();
        var sameStop = Normalize(first.From) == Normalize(missed.Board.Label) ||
            (board?.Lat is double lat && board.Lng is double lng && Near(new(lat, lng), missed.Board, 120));
        if (first.Mode == "TRA" && missed.Mode == "TRA" &&
            int.TryParse(first.ServiceNumber, out var nextNo) && nextNo > 0 &&
            int.TryParse(missed.ServiceNumber, out var oldNo) && oldNo > 0 &&
            nextNo != oldNo) return true;
        return first.Mode != missed.Mode || Normalize(first.Name) != Normalize(missed.Name) || !sameStop ||
            Math.Abs((first.Depart - missed.Departure).TotalSeconds) > 60;
    }

    async Task<TransferObservation?> Observe(TransferService service, CancellationToken ct)
    {
        if (service.Mode != "METRO" || string.IsNullOrWhiteSpace(service.Headsign)) return null;
        var stationIds = (await official.Stations("TRTC", ct))
            .Where(s => Normalize(s.Name) == Normalize(service.Board.Label) &&
                s.Lat is double lat && s.Lng is double lng && Near(new(lat, lng), service.Board, 350))
            .Select(s => s.Id).ToHashSet(StringComparer.Ordinal);
        if (stationIds.Count == 0) return null;
        var (rows, _, fallback) = await rails.Snapshot("TRTC", "ALL", ct);
        if (fallback) return null;
        var now = clock.GetUtcNow();
        var fresh = rows.Where(row => stationIds.Contains(row.StationId) && Fresh(row.UpdatedAt, now));
        var next = fresh.Where(row => Normalize(row.Destination) == Normalize(service.Headsign) &&
                Normalize(row.Service) == Normalize(service.Name) && row.Due > now)
            .MinBy(row => Math.Abs((row.Due!.Value - service.Departure).TotalSeconds));
        return next?.Due is { } due ? new(due, next.UpdatedAt, "TDX_METRO", false) : null;
    }

    TransferObservation? ObserveBus(TransferService service, Board board)
    {
        if (board.Fallback) return null;
        var starts = board.Stops.Where(row => Normalize(row.Name) == Normalize(service.Board.Label) &&
            Near(new(row.Lat, row.Lng), service.Board, 120)).Where(start => board.Stops.Any(end =>
                end.Pattern == start.Pattern && end.Direction == start.Direction && end.Seq > start.Seq &&
                Normalize(end.Name) == Normalize(service.Alight.Label) && Near(new(end.Lat, end.Lng), service.Alight, 120))).ToArray();
        if (starts.Select(r => r.Direction).Distinct().Count() != 1) return null;
        var now = clock.GetUtcNow();
        var next = starts.Where(row => row.Status == "OK" && row.UpdatedAt is { } at && Fresh(at, now))
            .MinBy(row => row.EtaSeconds);
        return next?.EtaSeconds is int eta && next.UpdatedAt is { } updated
            ? new(now.AddSeconds(eta), updated, "TDX_BUS", false) : null;
    }
}
