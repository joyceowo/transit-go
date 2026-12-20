using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using StackExchange.Redis;

namespace GreenWay;

// A reservation survives a crashed worker. Hold the lease through the response
// so a second worker also observes the latest upstream quota and Retry-After.
public sealed class TdxQuota
{
    internal sealed class Day
    {
        public required DateOnly Date { get; init; }
        public required DateTimeOffset FirstAttempt { get; init; }
        public DateTimeOffset LastAttempt { get; set; }
        public int Requests { get; set; }
        public int Tokens { get; set; }
        public int Throttled { get; set; }
        public int Suppressed { get; set; }
    }

    internal sealed class Window
    {
        [System.Text.Json.Serialization.JsonIgnore]
        public TimeSpan ClockOffset { get; set; }
        public List<Day> Days { get; set; } = [];

        public Day Record(DateTimeOffset timestamp)
        {
            var local = timestamp.ToOffset(TimeSpan.FromHours(8));
            var date = DateOnly.FromDateTime(local.DateTime);
            Days.RemoveAll(d => d.Date < date.AddDays(-6));
            var day = Days.Find(d => d.Date == date);
            if (day == null)
            {
                day = new Day { Date = date, FirstAttempt = local };
                Days.Add(day);
            }
            day.LastAttempt = local;
            return day;
        }

        public List<long> Sent { get; set; } = [];
        // Persist only deadlines and codes. Bearer tokens remain process-local.
        public long AuthUntil { get; set; }
        public int AuthFailures { get; set; }
        public int AuthStatus { get; set; }
        public long UnavailableUntil { get; set; }
        public int Failures { get; set; }
        public long BlockedUntil { get; set; }
        public long NextSend { get; set; }
        public long Reset { get; set; }
        public int? Remaining { get; set; }

        // Three consecutive busy UTC minutes trigger a shared five-minute pause.
        public long Minute { get; set; } = -1;
        public int Demand { get; set; }
        public int BusyMinutes { get; set; }
        public long PauseUntil { get; set; }

        public void Observe(DateTimeOffset now, int threshold)
        {
            var current = now.ToUnixTimeSeconds() / 60;
            if (Minute != current)
            {
                if (current != Minute + 1 || Demand < threshold) BusyMinutes = 0;
                Demand = 0;
                Minute = current;
            }
            Demand++;
            if (Demand != threshold) return;
            BusyMinutes++;
            if (BusyMinutes >= 3) PauseUntil = now.AddMinutes(5).UtcTicks;
        }

        public long Deadline(long now, int limit)
        {
            if (Reset > 0 && Reset <= now)
            {
                Sent.Clear();
                Reset = 0;
                Remaining = null;
            }
            Sent.RemoveAll(t => t <= now - TimeSpan.TicksPerMinute);
            var until = BlockedUntil;
            if (Sent.Count >= limit)
                until = Math.Max(until, Reset > now ? Reset : Sent[^limit] + TimeSpan.TicksPerMinute);
            if (Remaining == 0) until = Math.Max(until, Reset);
            return until;
        }
    }

    readonly string? path;
    readonly IDatabase? db;
    readonly string key;
    readonly Window local = new();
    internal string Mode => db != null ? "Redis" : path != null ? "File" : "Memory";

    // Only public feeds are shared. Routing responses can contain a passenger's
    // exact coordinates and must stay in the existing in-process Maas cache.
    internal static bool Shareable(string url)
    {
        var parts = url.Split('?', 2);
        if (parts.Length == 2 && parts[1].Split('&').Any(field => field != "$format=JSON" &&
            !System.Text.RegularExpressions.Regex.IsMatch(field, @"^\$select=[A-Za-z,]+$"))) return false;
        // Accept only known public datasets and identifiers, never a general basic URL.
        return System.Text.RegularExpressions.Regex.IsMatch(Uri.UnescapeDataString(parts[0]),
            @"\Aapi/basic/(?:v2/Bus/(?:Route|StopOfRoute|EstimatedTimeOfArrival|Vehicle|RealTimeByFrequency|" +
            @"Schedule|Shape|RouteFare|Alert)/City/(?:Taipei|NewTaipei)(?:/[\p{L}0-9_-]+)?|" +
            @"v2/Rail/Metro/(?:Station|LiveBoard|Alert)/[A-Z]+|" +
            @"v3/Rail/TRA/(?:Station|StationLiveBoard|Alert|DailyTrainTimetable/TrainDate/[0-9-]+))\z");
    }

    internal async Task<JsonElement> ReadPublic(string url, Func<Task<JsonElement>> fetch, Action hitCache, CancellationToken ct)
    {
        if (db == null || !Shareable(url)) return await fetch();
        if (!db.Multiplexer.IsConnected)
            throw new HttpRequestException("Shared cache offline", null, System.Net.HttpStatusCode.ServiceUnavailable);
        var ttl = url.Contains("/StopOfRoute/") || url.Contains("/Route/City/") || url.Contains("/Vehicle/City/")
            ? TimeSpan.FromHours(1) : url.Contains("/RealTimeByFrequency/") ? TimeSpan.FromSeconds(10)
            : TimeSpan.FromSeconds(25);
        var dataKey = key + ":data:" + Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(url)));
        var mutex = dataKey + ":lock";
        var owner = Guid.NewGuid().ToString("N");
        using var wait = CancellationTokenSource.CreateLinkedTokenSource(ct);
        wait.CancelAfter(TimeSpan.FromSeconds(22));
        try
        {
            while (true)
            {
                wait.Token.ThrowIfCancellationRequested();
                var hit = await db.StringGetAsync(dataKey);
                if (hit.HasValue) { hitCache(); return JsonSerializer.Deserialize<JsonElement>((byte[])hit!); }
                if (await db.LockTakeAsync(mutex, owner, TimeSpan.FromSeconds(90))) break;
                await Task.Delay(Random.Shared.Next(50, 100), wait.Token);
            }
            try
            {
                var hit = await db.StringGetAsync(dataKey);
                if (hit.HasValue) { hitCache(); return JsonSerializer.Deserialize<JsonElement>((byte[])hit!); }
                var result = await fetch();
                if (result.ValueKind is JsonValueKind.Object or JsonValueKind.Array)
                {
                    var tx = db.CreateTransaction();
                    tx.AddCondition(Condition.StringEqual(mutex, owner));
                    var write = tx.StringSetAsync(dataKey, JsonSerializer.SerializeToUtf8Bytes(result), ttl);
                    if (await tx.ExecuteAsync()) await write;
                }
                return result;
            }
            finally { await db.LockReleaseAsync(mutex, owner); }
        }
        catch (Exception e) when (!ct.IsCancellationRequested && e is RedisException or OperationCanceledException)
        {
            throw new HttpRequestException("TDX shared cache unavailable", e, System.Net.HttpStatusCode.ServiceUnavailable);
        }
    }

    internal TdxQuota(string clientId, string? directory = null, IDatabase? redis = null)
    {
        var hash = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(clientId)));
        key = $"greenway:tdx:quota:v1:{{{hash}}}";
        db = redis;
        if (directory != null)
        {
            Directory.CreateDirectory(directory);
            path = Path.Combine(directory, hash + ".json");
        }
    }

    internal static TdxQuota Create(IConfiguration config, IServiceProvider services)
    {
        var id = config["Tdx:ClientId"]!;
        return config["Tdx:QuotaStore"] switch
        {
            null or "File" => new(id, config["Tdx:QuotaDirectory"] ?? Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "GreenWay", "tdx-quota")),
            "Redis" => new(id, redis: services.GetRequiredService<IConnectionMultiplexer>().GetDatabase()),
            _ => throw new InvalidOperationException("Tdx:QuotaStore must be File or Redis.")
        };
    }

    internal async Task<T> Run<T>(Func<Window, Func<Task>, Task<T>> action, CancellationToken ct, bool useServerTime)
    {
        if (path == null && db == null) return await action(local, () => Task.CompletedTask);
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(ct);
        timeout.CancelAfter(TimeSpan.FromSeconds(16));
        try
        {
            if (db != null) return await RedisRun(action, timeout.Token, useServerTime);
            await using var lease = await LockFile(timeout.Token);
            var state = File.Exists(path) ? Decode(await File.ReadAllTextAsync(path!, ct)) : new Window();
            async Task Save()
            {
                var temp = path + ".tmp";
                await File.WriteAllTextAsync(temp, JsonSerializer.Serialize(state));
                File.Move(temp, path!, true);
            }
            return await action(state, Save);
        }
        catch (Exception ex) when (!ct.IsCancellationRequested &&
            ex is IOException or UnauthorizedAccessException or JsonException or RedisException or OperationCanceledException)
        {
            throw new HttpRequestException("TDX shared quota unavailable", ex, System.Net.HttpStatusCode.ServiceUnavailable);
        }
    }

    static Window Decode(string json) => JsonSerializer.Deserialize<Window>(json) is { Sent: not null } state
        ? state : throw new JsonException("Invalid quota state");

    async Task<FileStream> LockFile(CancellationToken ct)
    {
        while (true)
        {
            ct.ThrowIfCancellationRequested();
            try { return new FileStream(path + ".lock", FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None); }
            catch (IOException) { await Task.Delay(60, ct); }
        }
    }

    // Exercise Redis leases, transactions and the quota codec before serving.
    // Use a unique, short-lived key, never the account ledger or public feeds.
    internal async Task PrepareAsync(CancellationToken ct)
    {
        if (db == null) return;
        var probe = $"greenway:tdx:quota:v1:{{probe-{Guid.NewGuid():N}}}";
        await RedisRun(async (state, save) =>
        {
            state.Record(DateTimeOffset.UtcNow + state.ClockOffset);
            await save();
            var value = await db.StringGetAsync(probe);
            if (!value.HasValue || Decode(value.ToString()).Days.Count != 1)
                throw new IOException("Redis quota probe failed");
            return true;
        }, ct, true, probe);
    }

    async Task<T> RedisRun<T>(Func<Window, Func<Task>, Task<T>> action, CancellationToken ct, bool useServerTime,
        string? probe = null)
    {
        var ledger = probe ?? key;
        var owner = Guid.NewGuid().ToString("N");
        var mutex = ledger + ":lock";
        while (!await db!.LockTakeAsync(mutex, owner, TimeSpan.FromSeconds(35)))
            await Task.Delay(80, ct);
        try
        {
            var value = await db.StringGetAsync(ledger);
            var state = value.HasValue ? Decode(value.ToString()) : new Window();
            if (useServerTime)
            {
                var time = (RedisResult[])(await db.ExecuteAsync("TIME"))!;
                var utc = DateTimeOffset.FromUnixTimeSeconds((long)time[0]).AddTicks((long)time[1] * 10);
                state.ClockOffset = utc - DateTimeOffset.UtcNow;
            }
            async Task Save()
            {
                var transaction = db.CreateTransaction();
                transaction.AddCondition(Condition.StringEqual(mutex, owner));
                var write = transaction.StringSetAsync(ledger, JsonSerializer.Serialize(state),
                    probe == null ? TimeSpan.FromDays(7) : TimeSpan.FromSeconds(30));
                if (!await transaction.ExecuteAsync() || !await write)
                    throw new IOException("Lost quota lease");
            }
            return await action(state, Save);
        }
        finally { await db.LockReleaseAsync(mutex, owner); }
    }
}
