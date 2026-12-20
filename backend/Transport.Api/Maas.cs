using System.Globalization;
using System.Text.Json;
using Microsoft.Extensions.Caching.Memory;

namespace GreenWay;

public record TripStop(string Name, double? Lat, double? Lng, string Kind, DateTimeOffset? Scheduled = null);
public record Leg(string Mode, string Name, string From, string To, string Headsign,
    DateTimeOffset Depart, DateTimeOffset Arrive, int Meters, int Stops, TripStop[] Waypoints,
    string? ServiceNumber = null, string? Operator = null, string? City = null);
public record Plan(string CandidateId, string RouteTitle, DateTimeOffset Departure, DateTimeOffset Arrival,
    int TotalDurationMinutes, int TransferCount, int WalkMeters, decimal? Price, Leg[] Legs)
{
    public string BadgeType => "MAAS";
    [System.Text.Json.Serialization.JsonIgnore(Condition = System.Text.Json.Serialization.JsonIgnoreCondition.WhenWritingNull)]
    public TransferLegCheck[]? LegChecks { get; init; }
}

public sealed class Maas(IFeed feed, TimeProvider clock)
{
    static readonly Dictionary<string, int> Codes = new() { ["TRA"] = 4, ["BUS"] = 5, ["METRO"] = 6, ["LIGHT_RAIL"] = 7 };
    static readonly TimeSpan Taipei = TimeSpan.FromHours(8);
    readonly MemoryCache cache = new(new MemoryCacheOptions { SizeLimit = 128 });
    readonly SemaphoreSlim[] gates = Enumerable.Range(0, 16).Select(_ => new SemaphoreSlim(1)).ToArray();

    public static string Query(JourneyRequest req, int speed, DateTimeOffset now)
    {
        var ids = string.Join(",", (req.Modes ?? Codes.Keys.ToArray()).Distinct().Select(m => Codes[m]).Order());
        var walk = (int)Math.Ceiling((double)req.MaxWalkMeters / speed);
        var time = req.Arrival ?? req.Depart ?? now.AddMinutes(3);
        var basis = req.Arrival == null ? "depart" : "arrival";
        var gc = req.SortBy == "CHEAPEST" ? "0" : "1";
        return FormattableString.Invariant($"api/maas/routing?origin={req.Origin!.Lat:F6},{req.Origin.Lng:F6}&destination={req.Destination!.Lat:F6},{req.Destination.Lng:F6}&gc={gc}&top=5&transit={ids}&first_mile_mode=0&last_mile_mode=0&first_mile_time={walk}&last_mile_time={walk}&transfer_time=3,60&{basis}={time.ToOffset(Taipei):yyyy-MM-ddTHH:mm:ss}");
    }

    public async Task<Plan[]> Get(JourneyRequest req, int speed, CancellationToken ct)
    {
        if (feed is not TdxFeed tdx) return [];
        var now = clock.GetUtcNow();
        var queryTime = DateTimeOffset.FromUnixTimeSeconds(now.ToUnixTimeSeconds() / 60 * 60);
        var query = Query(req, speed, queryTime);
        // Arrival refreshes reuse a still-catchable schedule. Live boards and alerts remain independent.
        // Keep every other routing parameter, including the exact origin and destination.
        var immediate = req.Depart == null && req.Arrival == null;
        var cacheKey = immediate
            ? query[..query.LastIndexOf("&depart=", StringComparison.Ordinal)] : query;
        var json = await Read(tdx, query, ct, cacheKey, immediate ? req : null, speed);
        var plans = Parse(json, req, speed, clock.GetUtcNow());
        if (plans.Length != 0 || req.Depart is not { } departure ||
            json.GetProperty("data").GetProperty("routes").GetArrayLength() == 0)
            return plans;

        // TDX can return routes whose first walk starts before its requested departure.
        // Give the next search one first-mile window, then enforce the original departure.
        var walkMinutes = (int)Math.Ceiling((double)req.MaxWalkMeters / speed);
        var later = await Read(tdx, Query(req with { Depart = departure.AddMinutes(walkMinutes) }, speed, queryTime), ct);
        return Parse(later, req, speed, clock.GetUtcNow());
    }

    sealed record Schedule(JsonElement Payload, DateTimeOffset Fetched, bool HadPlans);

    async Task<JsonElement> Read(TdxFeed tdx, string query, CancellationToken ct, string? cacheKey = null,
        JourneyRequest? request = null, int speed = 0)
    {
        var key = cacheKey ?? query;
        var gate = gates[(int)((uint)key.GetHashCode() % gates.Length)];
        await gate.WaitAsync(ct);
        try
        {
            var now = clock.GetUtcNow();
            if (cache.TryGetValue<Schedule>(key, out var entry) && entry != null)
            {
                var age = now - entry.Fetched;
                // Negative results and explicit departures retain the original short TTL.
                if (age < TimeSpan.FromMinutes(1) && (!entry.HadPlans || request == null) ||
                    age < TimeSpan.FromMinutes(5) && request != null && entry.HadPlans &&
                    Parse(entry.Payload, request, speed, now).Length > 0)
                {
                    tdx.Hit("routing");
                    return entry.Payload;
                }
            }
            if (tdx.RetrySeconds > 0)
                throw new HttpRequestException("MaaS deferred", null, System.Net.HttpStatusCode.TooManyRequests);
            var json = await tdx.Read(query, ct);
            if (!json.TryGetProperty("data", out var d) || d.ValueKind != JsonValueKind.Object ||
                !d.TryGetProperty("routes", out var r) || r.ValueKind != JsonValueKind.Array) throw new InvalidDataException();
            var viable = request != null && Parse(json, request, speed, now).Length > 0;
            cache.Set(key, new Schedule(json, now, viable),
                new MemoryCacheEntryOptions().SetSize(1).SetAbsoluteExpiration(TimeSpan.FromMinutes(5)));
            return json;
        }
        finally { gate.Release(); }
    }

    static string Text(JsonElement item, string name) => item.ValueKind == JsonValueKind.Object &&
        item.TryGetProperty(name, out var prop) && prop.ValueKind == JsonValueKind.String ? prop.GetString()! : "";

    static DateTimeOffset Time(string value)
    {
        if (DateTime.TryParseExact(value, "yyyy-MM-dd'T'HH:mm:ss", CultureInfo.InvariantCulture, DateTimeStyles.None, out var wall))
            return new DateTimeOffset(wall, Taipei);
        return DateTimeOffset.ParseExact(value, "yyyy-MM-dd'T'HH:mm:ssK", CultureInfo.InvariantCulture).ToOffset(Taipei);
    }

    static TripStop ReadStop(JsonElement place)
    {
        double? lat = null, lng = null;
        if (place.ValueKind == JsonValueKind.Object && place.TryGetProperty("location", out var loc) &&
            loc.ValueKind == JsonValueKind.Object && loc.TryGetProperty("lat", out var y) && loc.TryGetProperty("lng", out var x) &&
            y.ValueKind == JsonValueKind.Number && x.ValueKind == JsonValueKind.Number &&
            y.TryGetDouble(out var a) && x.TryGetDouble(out var b) && Geo.Valid(a, b) && a != 0 && b != 0)
            (lat, lng) = (a, b);
        return new(Text(place, "name"), lat, lng, Text(place, "type"));
    }

    static Leg ReadLeg(JsonElement s)
    {
        var d = s.GetProperty("departure"); var a = s.GetProperty("arrival"); var t = s.GetProperty("transport");
        var mode = Text(t, "mode").ToUpperInvariant() switch
        {
            "PEDESTRIAN" => "WALK",
            "WAITING" => "WAIT",
            "BUS" => "BUS",
            "MRT" or "METRO" => "METRO",
            "TRA" or "RAIL" or "TRAIN" => "TRA",
            "LRT" or "LIGHTRAIL" or "LIGHT_RAIL" => "LIGHT_RAIL",
            _ => "UNKNOWN"
        };
        var meters = s.GetProperty("travelSummary").GetProperty("length").GetDouble();
        var points = new List<TripStop> { ReadStop(d.GetProperty("place")) };
        var stops = 0;
        if (s.TryGetProperty("intermediateStops", out var list) && list.ValueKind == JsonValueKind.Array)
        {
            stops = list.GetArrayLength() + 1;
            foreach (var item in list.EnumerateArray())
                if (item.ValueKind == JsonValueKind.Object &&
                    (item.TryGetProperty("departure", out var mid) || item.TryGetProperty("arrival", out mid)) &&
                    mid.ValueKind == JsonValueKind.Object && mid.TryGetProperty("place", out var place))
                {
                    var stop = ReadStop(place);
                    try { stop = stop with { Scheduled = Time(Text(mid, "time")) }; }
                    catch (FormatException) { /* Keep the stop when the optional time is missing. */ }
                    points.Add(stop);
                }
        }
        points.Add(ReadStop(a.GetProperty("place")));
        return new(mode, mode == "WALK" ? "步行" : mode == "WAIT" ? "候車" : Text(t, "name"), Text(d.GetProperty("place"), "name"),
            Text(a.GetProperty("place"), "name"), Text(t, "headsign"), Time(Text(d, "time")), Time(Text(a, "time")),
            (int)Math.Ceiling(meters), stops, points.ToArray(), Text(t, "number"), Text(t, "category"), Text(t, "city"));
    }

    public static Plan[] Parse(JsonElement json, JourneyRequest req, int speed, DateTimeOffset now)
    {
        List<Plan> plans = [];
        foreach (var r in json.GetProperty("data").GetProperty("routes").EnumerateArray())
        {
            try
            {
                var legs = r.GetProperty("sections").EnumerateArray().Select(ReadLeg).ToArray();
                var rides = legs.Where(s => s.Mode is not ("WALK" or "WAIT")).ToArray();
                if (rides.Length == 0 || rides.Any(s => !Codes.ContainsKey(s.Mode) || req.Modes?.Contains(s.Mode) == false) ||
                    legs.Any(s => s.Depart > s.Arrive || s.Meters < 0) || legs.Zip(legs.Skip(1)).Any(x => x.First.Arrive > x.Second.Depart)) continue;
                int first = legs.TakeWhile(l => l.Mode is "WALK" or "WAIT").Sum(l => l.Meters);
                int last = legs.Reverse().TakeWhile(l => l.Mode is "WALK" or "WAIT").Sum(l => l.Meters);
                var start = legs[0].Depart; var end = legs[^1].Arrive;
                if (Math.Max(first, last) > req.MaxWalkMeters || start < now || start < req.Depart || end > req.Arrival ||
                    rides[0].Depart < now.AddMinutes(Math.Ceiling((double)first / speed) + 1)) continue;
                decimal? price = r.TryGetProperty("total_price", out var p) && p.ValueKind == JsonValueKind.Number &&
                    p.TryGetDecimal(out var val) && val > 0 ? val : null;
                plans.Add(new($"MAAS_{plans.Count}", string.Join(" → ", rides.Select(l => l.Name)), start, end,
                    (int)Math.Ceiling((end - start).TotalMinutes), rides.Length - 1,
                    legs.Where(s => s.Mode == "WALK").Sum(l => l.Meters), price, legs));
            }
            catch (Exception e) when (e is FormatException or KeyNotFoundException or InvalidOperationException or OverflowException)
            { /* One incomplete option must not invalidate the remaining journeys. */ }
        }
        return (req.SortBy switch
        {
            "CHEAPEST" => plans.OrderBy(p => p.Price ?? decimal.MaxValue).ThenBy(p => p.Arrival),
            "LEAST_WALK" => plans.OrderBy(p => p.WalkMeters).ThenBy(p => p.Arrival),
            "EASIEST" => plans.OrderBy(p => p.TransferCount).ThenBy(p => p.WalkMeters).ThenBy(p => p.Arrival),
            _ => plans.OrderBy(p => p.Arrival)
        }).ToArray();
    }
}
