using System.Collections.Concurrent;
using System.Text.Json;

namespace GreenWay;

public record Vehicle(string Plate, int Direction, double Lat, double Lng, DateTimeOffset UpdatedAt, string? Pattern);
public record Crowd(string StationId, string Destination, string? Platform, int? PlatformLevel, int?[] Cars, DateTimeOffset UpdatedAt);
public record DetailResult<T>(string Source, T[] Rows);
public record CrowdingResult(string Source, Crowd[] Rows, DetailResult<Crowd> Carriage, DetailResult<Crowd> Platform);

public sealed class LiveDetails(IFeed feed, TimeProvider clock, IConfiguration config)
{
    sealed class Entry
    {
        public readonly SemaphoreSlim Gate = new(1);
        public DateTimeOffset Fetched;
        public Vehicle[] Rows = [];
    }
    readonly ConcurrentDictionary<Route, Entry> cache = new();

    static bool Fresh(DateTimeOffset at, DateTimeOffset now) => at >= now.AddSeconds(-90) && at <= now.AddSeconds(10);

    public async Task<DetailResult<Vehicle>> Vehicles(Route route, CancellationToken ct)
    {
        if (feed is DemoFeed)
            return new("Demo", DemoFeed.Visits(route).GroupBy(v => v.Direction).Select(g =>
                new Vehicle($"DEMO-{g.Key+1}", g.Key, g.First().Stop.Lat, g.First().Stop.Lng, clock.GetUtcNow(), route.Number)).ToArray());

        var entry = cache.GetOrAdd(route, _ => new());
        await entry.Gate.WaitAsync(ct);
        try
        {
            if (clock.GetUtcNow() - entry.Fetched >= TimeSpan.FromSeconds(15))
            {
                var path = $"api/basic/v2/Bus/RealTimeByFrequency/City/{route.City}/{Uri.EscapeDataString(route.Number)}?$format=JSON";
                var json = await ((TdxFeed)feed).Read(path, ct);
                entry.Rows = ParseVehicles(json, route.Number, clock.GetUtcNow());
                entry.Fetched = clock.GetUtcNow();
            }
            var now = clock.GetUtcNow();
            return new("Tdx", entry.Rows.Where(v => Fresh(v.UpdatedAt, now)).ToArray());
        }
        catch (Exception e) when (!ct.IsCancellationRequested && e is HttpRequestException or TaskCanceledException or JsonException or InvalidOperationException or KeyNotFoundException)
        {
            throw new InvalidDataException("Vehicle feed unavailable", e);
        }
        finally { entry.Gate.Release(); }
    }

    public static Vehicle[] ParseVehicles(JsonElement json, string number, DateTimeOffset now)
    {
        List<Vehicle> rows = [];
        foreach (var r in json.EnumerateArray())
        {
            if (r.ValueKind != JsonValueKind.Object ||
                !r.TryGetProperty("RouteName", out var name) || name.ValueKind != JsonValueKind.Object ||
                !name.TryGetProperty("Zh_tw", out var zh) || zh.ToString() != number ||
                !r.TryGetProperty("PlateNumb", out var plate) || plate.ValueKind != JsonValueKind.String ||
                string.IsNullOrWhiteSpace(plate.GetString()) ||
                !r.TryGetProperty("Direction", out var d) || d.ValueKind != JsonValueKind.Number || !d.TryGetInt32(out var direction) || direction is not (0 or 1) ||
                (r.TryGetProperty("DutyStatus", out var duty) && duty.ToString() is not ("0" or "1")) ||
                (r.TryGetProperty("BusStatus", out var status) && status.ToString() is "5" or "99") ||
                !r.TryGetProperty("GPSTime", out var time) || time.ValueKind != JsonValueKind.String ||
                !time.TryGetDateTimeOffset(out var at) || !Fresh(at, now) ||
                !r.TryGetProperty("BusPosition", out var p) || p.ValueKind != JsonValueKind.Object ||
                !p.TryGetProperty("PositionLat", out var y) || y.ValueKind != JsonValueKind.Number || !y.TryGetDouble(out var lat) ||
                !p.TryGetProperty("PositionLon", out var x) || x.ValueKind != JsonValueKind.Number || !x.TryGetDouble(out var lng) ||
                lat is < 24.6 or > 25.4 || lng is < 121.2 or > 122.1) continue;
            rows.Add(new(plate.GetString()!.Trim(), direction, lat, lng, at,
                r.TryGetProperty("SubRouteUID", out var pattern) ? pattern.ToString() : null));
        }
        return rows.OrderByDescending(v => v.UpdatedAt).DistinctBy(v => v.Plate).ToArray();
    }

    public async Task<CrowdingResult> Crowding(string station, CancellationToken ct)
    {
        var legacyPath = config["Crowding:SnapshotPath"];
        var carriagePath = config["Crowding:CarriageSnapshotPath"];
        var platformPath = config["Crowding:PlatformSnapshotPath"];
        if (new[] { legacyPath, carriagePath, platformPath }.All(string.IsNullOrWhiteSpace) && feed is DemoFeed)
        {
            Crowd[] demo = [new(station == "ALL" ? "BL12" : station, "示範方向", "1", 2, [1, 2, 3, 4, null, 2], clock.GetUtcNow())];
            return new("Demo", demo, new("Demo", CarriageRows(demo)), new("Demo", PlatformRows(demo)));
        }

        var legacy = await ReadCrowding(legacyPath, station, ct);
        var carriages = string.IsNullOrWhiteSpace(carriagePath) ? legacy : await ReadCrowding(carriagePath, station, ct);
        var platforms = string.IsNullOrWhiteSpace(platformPath) ? legacy : await ReadCrowding(platformPath, station, ct);
        var carriage = carriages with { Rows = CarriageRows(carriages.Rows) };
        var platform = platforms with { Rows = PlatformRows(platforms.Rows) };
        var source = carriage.Source == "Snapshot" || platform.Source == "Snapshot" ? "Snapshot" :
            carriage.Source == "Error" || platform.Source == "Error" ? "Error" : "Unavailable";
        var rows = string.IsNullOrWhiteSpace(carriagePath) && string.IsNullOrWhiteSpace(platformPath)
            ? legacy.Rows : [.. carriage.Rows, .. platform.Rows];
        return new(source, rows, carriage, platform);
    }

    static Crowd[] CarriageRows(Crowd[] rows) =>
        rows.Where(row => row.Cars.Any(level => level.HasValue))
            .Select(row => row with { PlatformLevel = null }).ToArray();

    static Crowd[] PlatformRows(Crowd[] rows) =>
        rows.Where(row => row.PlatformLevel.HasValue)
            .Select(row => row with { Cars = [] }).ToArray();

    async Task<DetailResult<Crowd>> ReadCrowding(string? path, string station, CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(path)) return new("Unavailable", []);
        try
        {
            await using var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read | FileShare.Delete);
            var rows = await JsonSerializer.DeserializeAsync<Crowd?[]>(stream, new JsonSerializerOptions(JsonSerializerDefaults.Web), ct);
            return new("Snapshot", FilterCrowds(rows ?? [], station, clock.GetUtcNow()));
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException or ArgumentException)
        {
            return new("Error", []);
        }
    }

    public static Crowd[] FilterCrowds(Crowd?[] rows, string station, DateTimeOffset now) =>
        rows.OfType<Crowd>().Where(r => Fresh(r.UpdatedAt, now) && r.StationId != "ALL" &&
            r.StationId is not null && OfficialTransit.IsStation("TRTC", r.StationId) &&
            (station == "ALL" || station == r.StationId) &&
            !string.IsNullOrWhiteSpace(r.Destination) && r.Cars is { Length: <= 6 })
        .Select(r => r with {
            PlatformLevel = Level(r.PlatformLevel),
            Cars = r.Cars.Select(Level).ToArray()
        }).OrderByDescending(r => r.UpdatedAt).DistinctBy(r => (r.StationId, r.Destination, r.Platform)).ToArray();

    static int? Level(int? n) => n is >= 1 and <= 4 ? n : null;
}
