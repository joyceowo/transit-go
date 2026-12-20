using System.Collections.Concurrent;
using System.Text.Json;
using StackExchange.Redis;

namespace GreenWay;

public record BoardRow(string StopUid, string Name, int Direction, string DirectionHint, int Seq,
    string Pattern, int? EtaSeconds, DateTimeOffset? UpdatedAt, string Status, double Lat, double Lng,
    string? StopId = null);
public record Board(string Source, string Route, DateTimeOffset Fetched, bool Fallback, BoardRow[] Stops,
    DateTimeOffset? CalculatedAt = null);

public sealed class Boards(IFeed feed, IStops store, TimeProvider clock, ILogger<Boards> log,
    IConnectionMultiplexer? redis = null, OfficialTransit? official = null)
{
    sealed class Entry
    {
        public readonly SemaphoreSlim Lock = new(1);
        public Visit[]? Visits;
        public DateTimeOffset Loaded, LastAttempt;
        public Snapshot? Times;
        public bool Failed;
        public long LastRead;
    }
    readonly ConcurrentDictionary<Route, Entry> entries = new();
    public string Source => feed is DemoFeed ? "Demo" : "Tdx";
    public IEnumerable<Route> Active => entries.Where(x => clock.GetUtcNow().ToUnixTimeSeconds() -
        Interlocked.Read(ref x.Value.LastRead) < 180).Select(x => x.Key);

    async Task<Visit[]> LoadStops(Route route, Entry item, CancellationToken ct)
    {
        if (item.Visits == null || clock.GetUtcNow() - item.Loaded >= TimeSpan.FromDays(1))
        {
            var visits = official?.CachedVisits(route) ?? await feed.Stops(route, ct);
            await store.Replace(route, visits, ct);
            item.Visits = visits;
            item.Loaded = clock.GetUtcNow();
        }
        else (feed as TdxFeed)?.Hit("Bus/StopOfRoute");
        return item.Visits;
    }

    // Check the static sequence first. Irrelevant routes must not wake ETA polling.
    public async Task<bool> Serves(Route route, Point a, Point b, int radius, CancellationToken ct)
    {
        var item = entries.GetOrAdd(route, _ => new());
        await item.Lock.WaitAsync(ct);
        try
        {
            var visits = await LoadStops(route, item, ct);
            bool Near(Stop s, Point p) => Geo.Meters(s.Lat, s.Lng, p.Lat, p.Lng) <= radius;
            return visits.Where(x => Near(x.Stop, a)).Any(x => visits.Any(y =>
                x.Pattern == y.Pattern && x.Direction == y.Direction && x.Seq < y.Seq &&
                x.Stop.StopUid != y.Stop.StopUid && Near(y.Stop, b)));
        }
        finally { item.Lock.Release(); }
    }

    public async Task<Board> Get(Route route, CancellationToken ct, bool user = true)
    {
        var item = entries.GetOrAdd(route, _ => new());
        if (user) Interlocked.Exchange(ref item.LastRead, clock.GetUtcNow().ToUnixTimeSeconds());
        await item.Lock.WaitAsync(ct);
        try
        {
            var now = clock.GetUtcNow();
            if (now - item.LastAttempt >= TimeSpan.FromSeconds(30))
            {
                item.LastAttempt = now;
                try
                {
                    await LoadStops(route, item, ct);
                    var key = $"greenway:v1:{Source}:{route.Key}";
                    var cached = await Read(key);
                    if (cached != null && (item.Times == null || cached.Fetched > item.Times.Fetched)) item.Times = cached;
                    if (item.Times == null || now - item.Times.Fetched >= TimeSpan.FromSeconds(30))
                    {
                        item.Times = await feed.Times(route, ct);
                        if (redis != null)
                        {
                            try { await redis.GetDatabase().StringSetAsync(key, JsonSerializer.Serialize(item.Times), TimeSpan.FromSeconds(90)); }
                            catch (RedisException) { log.LogWarning("Redis unavailable, using local snapshot"); }
                        }
                    }
                    else (feed as TdxFeed)?.Hit("Bus/EstimatedTimeOfArrival");
                    item.Failed = false;
                }
                catch (Exception e) when (!ct.IsCancellationRequested && e is HttpRequestException or
                    TaskCanceledException or InvalidDataException or JsonException or KeyNotFoundException or InvalidOperationException or FormatException)
                {
                    item.Failed = true;
                    log.LogWarning("Feed unavailable for {Route} ({Type})", route.Key, e.GetType().Name);
                }
            }
            else if (item.Times != null) (feed as TdxFeed)?.Hit("Bus/EstimatedTimeOfArrival");
            if (item.Visits == null || item.Times == null) throw new InvalidDataException("No snapshot available");
            return Project(route, item.Visits, item.Times, clock.GetUtcNow(), item.Failed, Source);
        }
        finally { item.Lock.Release(); }
    }

    async Task<Snapshot?> Read(string key)
    {
        if (redis == null) return null;
        try
        {
            var raw = await redis.GetDatabase().StringGetAsync(key);
            return raw.HasValue ? JsonSerializer.Deserialize<Snapshot>(raw.ToString()) : null;
        }
        catch (Exception e) when (e is RedisException or JsonException)
        {
            log.LogWarning("Redis snapshot unavailable");
            return null;
        }
    }

    public static Board Project(Route route, Visit[] visits, Snapshot snapshot, DateTimeOffset now, bool failed, string source)
    {
        var byStop = snapshot.Arrivals.ToLookup(a => (a.StopUid, a.Direction));
        var rows = visits.OrderBy(v => v.Direction).ThenBy(v => v.Pattern).ThenBy(v => v.Seq).Select(v =>
        {
            var matches = byStop[(v.Stop.StopUid, v.Direction)];
            var latest = matches.Max(a => (DateTimeOffset?)a.Updated);
            var stale = now - snapshot.Fetched >= TimeSpan.FromSeconds(90) || now - latest >= TimeSpan.FromSeconds(90)
                || latest > now.AddSeconds(15);
            var current = matches.Where(a => a.Updated == latest).ToArray();
            var next = current.Where(a => a.StopStatus == 0 && a.Due >= now).MinBy(a => a.Due);
            int? eta = !stale && next?.Due is { } due ? (int)Math.Ceiling((due - now).TotalSeconds) : null;
            var status = stale ? "STALE" : eta != null ? (failed ? "CACHED" : "OK") :
                current.Select(a => a.StopStatus).DefaultIfEmpty().Min() switch
                {
                    1 => "NOT_DEPARTED", 2 => "SKIPPED", 3 => "SERVICE_ENDED", 4 => "NO_SERVICE",
                    _ => "UNAVAILABLE"
                };
            return new BoardRow(v.Stop.StopUid, v.Stop.Name, v.Direction, v.Stop.DirectionHint, v.Seq, v.Pattern, eta, latest,
                status, v.Stop.Lat, v.Stop.Lng, v.StopId);
        }).ToArray();
        return new Board(source, route.Key, snapshot.Fetched, failed, rows, now);
    }
}

public sealed class RefreshWorker(Boards boards, ILogger<RefreshWorker> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken ct)
    {
        TdxUsage.Feature.Value = "background";
        using var timer = new PeriodicTimer(TimeSpan.FromSeconds(10));
        while (await timer.WaitForNextTickAsync(ct))
            foreach (var route in boards.Active)
                try { await boards.Get(route, ct, false); }
                catch (Exception e) when (!ct.IsCancellationRequested)
                { logger.LogWarning("Refresh failed for {Route} ({Type})", route.Key, e.GetType().Name); }
    }
}
