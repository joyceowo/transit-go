namespace GreenWay;

public record TransferService(string Mode, string Name, string? Headsign, string? ServiceNumber,
    Point Board, Point Alight, DateTimeOffset Departure);
public record TransferRequest(Point? Origin, Point? Destination, TransferService? Connection,
    int SecondsToAlight = 0, int WalkSeconds = 0, bool Missed = false,
    string WalkSpeedMode = "STANDARD", string[]? Modes = null, bool FindAlternatives = true);
public record TransferObservation(DateTimeOffset Departure, DateTimeOffset ObservedAt, string Source, bool Exact);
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
            connection.Departure < now.AddHours(-8) || connection.Departure > now.AddDays(2))
            return Results.BadRequest();
        if (feed is not TdxFeed) return Results.StatusCode(503);

        TransferObservation? observation = null;
        if (!request.Missed && connection.Departure <= now.AddMinutes(18))
        {
            try { observation = await Observe(connection, ct); }
            catch (Exception e) when (!ct.IsCancellationRequested &&
                e is HttpRequestException or InvalidDataException or TaskCanceledException or System.Text.Json.JsonException)
            {
                log.LogWarning("Transfer live observation unavailable ({Reason})",
                    (e as HttpRequestException)?.StatusCode?.ToString() ?? e.GetType().Name);
            }
        }
        now = clock.GetUtcNow();
        var assessment = Assess(connection.Departure, now, request.SecondsToAlight + request.WalkSeconds,
            request.Missed, observation);
        var status = "NOT_NEEDED";
        Plan[] candidates = [];
        if (assessment.Status == "MISSED" && request.FindAlternatives)
        {
            var ready = now.AddSeconds(request.SecondsToAlight);
            // Round up so repeated requests within the minute can share the upstream cache.
            var departure = DateTimeOffset.FromUnixTimeSeconds((ready.ToUnixTimeSeconds() / 60 + 1) * 60);
            var journey = new JourneyRequest(request.Origin, request.Destination, MaxWalkMeters: 500,
                WalkSpeedMode: request.WalkSpeedMode, Modes: request.Modes, Depart: departure);
            try
            {
                candidates = (await maas.Get(journey, speed, ct))
                    .Where(plan => CanOffer(plan, connection, ready, clock.GetUtcNow(), speed))
                    .DistinctBy(plan => string.Join("|", plan.Legs.Where(IsRide)
                        .Select(leg => $"{leg.Mode}:{leg.Name}:{leg.Depart:O}:{leg.From}:{leg.To}")))
                    .Take(5).ToArray();
                status = candidates.Length == 0 ? "NO_OPTIONS" : "OK";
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
        else if (assessment.Status == "MISSED") status = "NOT_REQUESTED";

        return Results.Ok(new { source = "Tdx", assessment, alternativesStatus = status, candidates });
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
        return first.Mode != missed.Mode || Normalize(first.Name) != Normalize(missed.Name) || !sameStop ||
            Math.Abs((first.Depart - missed.Departure).TotalSeconds) > 60;
    }

    async Task<TransferObservation?> Observe(TransferService service, CancellationToken ct)
    {
        if (service.Mode == "BUS") return await ObserveBus(service, ct);
        if (service.Mode is not ("METRO" or "TRA")) return null;
        var metro = service.Mode == "METRO";
        var system = metro ? "TRTC" : "TRA";
        if (metro && string.IsNullOrWhiteSpace(service.Headsign)) return null;
        var stationIds = (await official.Stations(system, ct))
            .Where(s => Normalize(s.Name) == Normalize(service.Board.Label) &&
                s.Lat is double lat && s.Lng is double lng && Near(new(lat, lng), service.Board, 350))
            .Select(s => s.Id).ToHashSet(StringComparer.Ordinal);
        if (stationIds.Count == 0 || !metro && stationIds.Count != 1) return null;
        var (rows, _, fallback) = await rails.Snapshot(system, metro ? "ALL" : stationIds.Single(), ct);
        if (fallback) return null;
        var now = clock.GetUtcNow();
        var fresh = rows.Where(row => stationIds.Contains(row.StationId) && Fresh(row.UpdatedAt, now));
        if (metro)
        {
            var next = fresh.Where(row => Normalize(row.Destination) == Normalize(service.Headsign) &&
                    Normalize(row.Service) == Normalize(service.Name) && row.Due > now)
                .MinBy(row => row.Due);
            return next?.Due is { } due ? new(due, next.UpdatedAt, "TDX_METRO", false) : null;
        }
        var trainNo = (service.ServiceNumber ?? "").Trim();
        if (trainNo.Length == 0 || !trainNo.All(char.IsAsciiDigit)) return null;
        var taipei = service.Departure.ToOffset(TimeSpan.FromHours(8));
        var exact = fresh.Where(row => row.TrainNo == trainNo && row.DelayMinutes is >= 0 and <= 480 &&
            row.Scheduled?.StartsWith(taipei.ToString("HH:mm", System.Globalization.CultureInfo.InvariantCulture),
                StringComparison.Ordinal) == true).MaxBy(row => row.UpdatedAt);
        if (exact?.DelayMinutes is not int delay || Math.Abs((taipei.Date - now.ToOffset(taipei.Offset).Date).TotalDays) > 1)
            return null;
        return new(service.Departure.AddMinutes(delay), exact.UpdatedAt, "TDX_TRA", true);
    }

    async Task<TransferObservation?> ObserveBus(TransferService service, CancellationToken ct)
    {
        var route = Route.Supported.FirstOrDefault(r => r.Number == service.Name || r.Number == service.ServiceNumber);
        if (route == null) return null;
        var board = await buses.Get(route, ct);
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
