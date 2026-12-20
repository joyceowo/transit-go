using System.Collections.Concurrent;
using System.Text.Json;

namespace GreenWay;

public record Vehicle(string Plate, int Direction, double Lat, double Lng, DateTimeOffset UpdatedAt, string? Pattern,
    bool? LowFloor = null, bool? LiftOrRamp = null, bool? Electric = null);
internal record Equipment(bool? LowFloor, bool? LiftOrRamp, bool? Electric);
public record Crowd(string StationId, string Destination, string? Platform, int? PlatformLevel, int?[] Cars, DateTimeOffset UpdatedAt);
public record DetailResult<T>(string Source, T[] Rows);
public record CrowdingResult(string Source, Crowd[] Rows, DetailResult<Crowd> Carriage, DetailResult<Crowd> Platform);

public sealed class LiveDetails(IFeed feed, TimeProvider clock, IConfiguration config, IHttpClientFactory? clients = null,
    OfficialTransit? official = null)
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
                var positions = ParseVehicles(json, route.Number, clock.GetUtcNow());
                if (positions.Length > 0 && official != null)
                {
                    try
                    {
                        var fleet = await official.Fleet(route.City, ct);
                        positions = positions.Select(v => fleet.TryGetValue(v.Plate, out var spec)
                            ? v with { LowFloor = spec.LowFloor, LiftOrRamp = spec.LiftOrRamp, Electric = spec.Electric }
                            : v).ToArray();
                    }
                    catch (Exception e) when (!ct.IsCancellationRequested && Planner.IsFeedFailure(e))
                    {
                        // An unavailable registry must not hide valid GPS positions.
                    }
                }
                entry.Rows = positions;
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
        var carsTask = Authorized("Carriage", station, carriages, ct);
        var platformsTask = Authorized("Platform", station, platforms, ct);
        carriages = await carsTask;
        platforms = await platformsTask;
        var carriage = carriages with { Rows = CarriageRows(carriages.Rows) };
        var platform = platforms with { Rows = PlatformRows(platforms.Rows) };
        var source = carriage.Source == "Authorized" || platform.Source == "Authorized" ? "Authorized" :
            carriage.Source == "Snapshot" || platform.Source == "Snapshot" ? "Snapshot" :
            carriage.Source == "Error" || platform.Source == "Error" ? "Error" : "Unavailable";
        var rows = ReferenceEquals(carriages, legacy) && ReferenceEquals(platforms, legacy)
            ? legacy.Rows : [.. carriage.Rows, .. platform.Rows];
        return new(source, rows, carriage, platform);
    }

    // Each authorized distributor supplies a network-wide array in the snapshot schema.
    sealed class CrowdCache
    {
        public readonly SemaphoreSlim Gate = new(1, 1);
        public DateTimeOffset Next;
        public Crowd[]? Data;
    }
    readonly ConcurrentDictionary<string, CrowdCache> feeds = new();

    async Task<DetailResult<Crowd>> Authorized(string type, string station, DetailResult<Crowd> local, CancellationToken ct)
    {
        var section = config.GetSection($"Crowding:{type}");
        if (string.IsNullOrWhiteSpace(section["Url"])) return local;
        if (clients == null || !Uri.TryCreate(section["Url"], UriKind.Absolute, out var url) ||
            url.Scheme != Uri.UriSchemeHttps || url.UserInfo.Length != 0) return new("Error", []);
        var entry = feeds.GetOrAdd(type, _ => new());
        await entry.Gate.WaitAsync(ct);
        try
        {
            if (entry.Next <= clock.GetUtcNow())
            {
                using var client = clients.CreateClient("crowding");
                using var request = new HttpRequestMessage(HttpMethod.Get, url);
                if (section["BearerToken"] is { Length: > 0 } token)
                    request.Headers.Authorization = new("Bearer", token);
                using var response = await client.SendAsync(request, ct);
                response.EnsureSuccessStatusCode();
                var data = await response.Content.ReadFromJsonAsync<Crowd?[]>(ct) ?? throw new JsonException();
                entry.Data = FilterCrowds(data, "ALL", clock.GetUtcNow());
                entry.Next = clock.GetUtcNow().AddSeconds(30);
            }
            return entry.Data == null ? new("Error", []) :
                new("Authorized", FilterCrowds(entry.Data, station, clock.GetUtcNow()));
        }
        catch (Exception e) when (!ct.IsCancellationRequested && e is HttpRequestException or
            OperationCanceledException or JsonException or FormatException or NotSupportedException)
        {
            entry.Next = clock.GetUtcNow().AddSeconds(15);
            entry.Data = null;
            return new("Error", []);
        }
        finally { entry.Gate.Release(); }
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
