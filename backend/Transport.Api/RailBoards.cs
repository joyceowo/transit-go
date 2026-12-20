using System.Collections.Concurrent;
using System.Text.Json;

namespace GreenWay;

public record RailRow(string StationId, string Name, string Service, string Destination,
    DateTimeOffset UpdatedAt, DateTimeOffset? Due, string? Scheduled, int? DelayMinutes, string? Platform,
    string? TrainNo = null, int? Direction = null);

public sealed class RailBoards(IFeed feed, TimeProvider clock, ILogger<RailBoards> logger)
{
    public static bool Valid(string system, string id) => system switch
    {
        "TRTC" => id is "ALL" or "BL12" or "R10" or "BL07" or "BL11" or "R03" or "G09" or "BL22",
        "TRA" => id is "ALL" or "1000" or "1020" or "1010" or "0990" or "0980" or "1040" or "0960" or "0970" or "1030",
        _ => false
    };

    sealed class Entry
    {
        public readonly SemaphoreSlim Gate = new(1);
        public Published? Data;
        public DateTimeOffset Attempt, Fetched;
        public bool Failed;
    }
    readonly ConcurrentDictionary<string, Entry> cache = new();

    // Each successful refresh owns its responses. Never share across snapshots,
    // or cache a changing Metro countdown or a failed refresh.
    sealed class Published(RailRow[] rows)
    {
        public RailRow[] Select(string id) => rows.Where(r => id == "ALL" || r.StationId == id).ToArray();
        public readonly Dictionary<string, (byte[] Body, DateTimeOffset Through)> Responses = new();
    }

    static readonly JsonSerializerOptions Web = new(JsonSerializerDefaults.Web);

    public async Task<IResult> Get(string system, string id, CancellationToken ct)
    {
        var (data, fetched, failed) = await Load(system, id, ct);
        object Board(RailRow[] rows, DateTimeOffset now) => new
        {
            source = feed is TdxFeed ? "Tdx" : "Demo",
            system,
            station = id,
            fetched,
            fallback = failed,
            retryAfterSeconds = failed && feed is TdxFeed { RetrySeconds: > 0 } live
                ? live.RetrySeconds : (int?)null,
            stops = rows.Select(r => Project(r, now)).ToArray()
        };
        if (system != "TRA" || failed || !Valid(system, id))
            return Results.Ok(Board(data.Select(id), clock.GetUtcNow()));

        lock (data.Responses)
        {
            var now = clock.GetUtcNow();
            if (!data.Responses.TryGetValue(id, out var response) || now > response.Through)
            {
                var rows = data.Select(id);
                // A future timestamp can become valid, so always evaluate it again.
                if (rows.Any(row => row.UpdatedAt > now.AddSeconds(15)))
                    return Results.Ok(Board(rows, now));
                var through = rows.Select(row => row.UpdatedAt.AddSeconds(90))
                    .Where(expiry => expiry >= now).DefaultIfEmpty(DateTimeOffset.MaxValue).Min();
                response = (JsonSerializer.SerializeToUtf8Bytes(Board(rows, now), Web), through);
                data.Responses[id] = response;
            }
            return Results.Bytes(response.Body, "application/json; charset=utf-8");
        }
    }

    internal async Task<(RailRow[] Rows, DateTimeOffset Fetched, bool Failed)> Snapshot(
        string system, string id, CancellationToken ct)
    {
        var (data, fetched, failed) = await Load(system, id, ct);
        return (data.Select(id), fetched, failed);
    }

    async Task<(Published Data, DateTimeOffset Fetched, bool Failed)> Load(
        string system, string id, CancellationToken ct)
    {
        if (!Valid(system, id) && (feed is not TdxFeed || system is not ("TRTC" or "TRA") ||
            !OfficialTransit.IsStation(system, id))) throw new ArgumentException("Unsupported station");
        var metro = system == "TRTC";
        var live = feed as TdxFeed;
        // Board selectors and transfer checks share the same time-stamped network snapshot.
        var key = live != null ? system : system + id;
        var e = cache.GetOrAdd(key, _ => new());
        await e.Gate.WaitAsync(ct);
        try
        {
            var now = clock.GetUtcNow();
            if (live is { RetrySeconds: > 0 } && e.Data != null && now - e.Fetched >= TimeSpan.FromSeconds(30))
                e.Failed = true;
            else if (now - e.Attempt >= TimeSpan.FromSeconds(30))
            {
                try
                {
                    var path = metro ? "api/basic/v2/Rail/Metro/LiveBoard/TRTC?$format=JSON" :
                        "api/basic/v3/Rail/TRA/StationLiveBoard?$format=JSON";
                    e.Data = new Published(live == null ? DemoRows(id, metro, now) : Parse(await live.Read(path, ct), metro));
                    e.Attempt = e.Fetched = clock.GetUtcNow();
                    e.Failed = false;
                }
                catch (Exception ex) when (!ct.IsCancellationRequested && ex is HttpRequestException or
                    TaskCanceledException or JsonException or KeyNotFoundException or InvalidOperationException or FormatException)
                {
                    // The shared TDX gate already knows the reset deadline. A second
                    // fixed retry timer here would keep stations offline after reset.
                    var throttled = ex is HttpRequestException { StatusCode: System.Net.HttpStatusCode.TooManyRequests };
                    if (!throttled) e.Attempt = clock.GetUtcNow();
                    if (throttled && e.Data == null) throw;
                    logger.LogWarning("Rail query failed: {System} {Type}", system, ex.GetType().Name);
                    e.Failed = true;
                }
            }
            else if (e.Data != null) live?.Hit(metro ? "Metro/LiveBoard" : "TRA/StationLiveBoard");
            if (e.Data == null) throw new InvalidDataException();
            return (e.Data, e.Fetched, e.Failed);
        }
        finally { e.Gate.Release(); }
    }

    public static object Project(RailRow row, DateTimeOffset now)
    {
        var stale = now - row.UpdatedAt > TimeSpan.FromSeconds(90) || row.UpdatedAt > now.AddSeconds(15);
        int? eta = !stale && row.Due >= now.AddSeconds(-15)
            ? Math.Max(0, (int)Math.Ceiling((row.Due.Value - now).TotalSeconds)) : null;
        string? estimated = null;
        if (!stale && row.DelayMinutes is >= 0 and < 1440 &&
            TransferRailTimetable.StopTime(row.Scheduled ?? "", DateTimeOffset.UnixEpoch, null) is { } scheduled)
        {
            var time = scheduled.AddMinutes(row.DelayMinutes.Value);
            estimated = (time.Day > 1 ? "次日 " : "") + time.ToString("HH:mm", System.Globalization.CultureInfo.InvariantCulture);
        }
        return new
        {
            estimatedDeparture = estimated,
            row.StationId,
            row.Name,
            row.Service,
            row.TrainNo,
            row.Direction,
            row.Destination,
            row.UpdatedAt,
            row.Scheduled,
            row.Platform,
            etaSeconds = eta,
            delayMinutes = stale ? null : row.DelayMinutes,
            status = stale ? "STALE" : eta == null && row.Scheduled == null ? "UNAVAILABLE" : "OK"
        };
    }

    static string? Text(JsonElement row, string key) =>
        row.TryGetProperty(key, out var value) && value.ValueKind == JsonValueKind.String ? value.GetString() : null;
    static string Zh(JsonElement row, string key) =>
        row.TryGetProperty(key, out var value) && value.ValueKind == JsonValueKind.Object ? Text(value, "Zh_tw") ?? "" : "";
    static int? Number(JsonElement row, string key) =>
        row.TryGetProperty(key, out var value) && value.ValueKind == JsonValueKind.Number && value.TryGetInt32(out var n) ? n : null;

    public static RailRow[] Parse(JsonElement json, bool metro)
    {
        List<RailRow> rows = [];
        foreach (var r in (metro ? json : json.GetProperty("StationLiveBoards")).EnumerateArray())
        {
            if (Text(r, "StationID") is not { } id || !DateTimeOffset.TryParse(Text(r, "UpdateTime"), out var updated)) continue;
            if (metro)
            {
                var seconds = Number(r, "EstimateTime");
                var due = Number(r, "ServiceStatus") == 0 && seconds is >= 0 and <= 86400 ?
                    updated.AddSeconds(seconds.Value) : (DateTimeOffset?)null;
                rows.Add(new(id, Zh(r, "StationName"), Zh(r, "LineName"), Zh(r, "DestinationStationName"),
                    updated, due, null, null, Text(r,"Platform") ?? Number(r,"Platform")?.ToString(),
                    Direction: Number(r,"Direction")));
            }
            else
            {
                rows.Add(new(id, Zh(r, "StationName"), Zh(r, "TrainTypeName") + " " + Text(r, "TrainNo"),
                    Zh(r, "EndingStationName"), updated, null, Text(r, "ScheduleDepartureTime"),
                    Number(r, "DelayTime"), Text(r, "Platform"), Text(r, "TrainNo"), Number(r, "Direction")));
            }
        }
        return rows.ToArray();
    }

    static RailRow[] DemoRows(string id, bool metro, DateTimeOffset now)
    {
        var time = now.ToOffset(TimeSpan.FromHours(8));
        if (id == "ALL" && !metro) return [];
        if (id == "ALL") return [
            new("BL12","臺北車站","板南線","頂埔",now,now.AddMinutes(3),null,null,"1"),
            new("R03","台北101／世貿","淡水信義線","淡水",now,now.AddMinutes(6),null,null,"2")
        ];
        return metro ? [
            new(id,id,"捷運示範","方向一",now,now.AddMinutes(3),null,null,"1"),
            new(id,id,"捷運示範","方向二",now,now.AddMinutes(6),null,null,"2")
        ] : [
            new(id,id,"區間 1142","基隆",now,null,time.AddMinutes(5).ToString("HH:mm:ss"),3,"2"),
            new(id,id,"自強 123","臺中",now,null,time.AddMinutes(11).ToString("HH:mm:ss"),0,"3")
        ];
    }
}
