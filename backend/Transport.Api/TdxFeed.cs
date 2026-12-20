using System.Net.Http.Headers;
using System.Text.Json;
using System.Net;

namespace GreenWay;

internal sealed class TdxAuthenticationException(HttpStatusCode status)
    : HttpRequestException("TDX token request rejected", null, status);

public sealed class TdxFeed(HttpClient http, IConfiguration config, TimeProvider clock, ILogger<TdxFeed>? logger = null,
    TdxQuota? quota = null) : IFeed
{
    internal async Task PrepareAsync(CancellationToken ct)
    {
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(ct);
        timeout.CancelAfter(TimeSpan.FromSeconds(3));
        try { await budget.PrepareAsync(timeout.Token).WaitAsync(timeout.Token); }
        catch (Exception e) when (!ct.IsCancellationRequested &&
            e is StackExchange.Redis.RedisException or TimeoutException or IOException or OperationCanceledException)
        {
            // Preserve normal fail-closed behaviour while Redis is unavailable.
            logger?.LogWarning("Redis quota initialization unavailable ({Type})", e.GetType().Name);
        }
    }

    internal readonly TdxUsage Metrics = new();
    readonly int threshold = Math.Max(1, config.GetValue<int?>("Tdx:BusyPerMinute") ??
        (int)Math.Ceiling(Math.Max(1, config.GetValue("Tdx:RequestsPerMinute", 5)) * .8));

    internal async Task<DateTimeOffset?> PauseUntil(CancellationToken ct)
    {
        await pacing.WaitAsync(ct);
        try
        {
            return await budget.Run((window, _) =>
            {
                var now = clock.GetUtcNow() + window.ClockOffset;
                return Task.FromResult<DateTimeOffset?>(window.PauseUntil > now.UtcTicks
                    ? new DateTimeOffset(window.PauseUntil, TimeSpan.Zero) : null);
            }, ct, clock == TimeProvider.System);
        }
        finally { pacing.Release(); }
    }

    internal void Hit(string endpoint) => Metrics.Add(endpoint, r => r with { Hits = r.Hits + 1 });
    readonly SemaphoreSlim gate = new(1);
    readonly SemaphoreSlim pacing = new(1);
    readonly TdxQuota budget = quota ?? new TdxQuota("local");
    readonly int limit = Math.Max(1, config.GetValue("Tdx:RequestsPerMinute", 5));
    readonly int spacingMs = Math.Clamp(config.GetValue("Tdx:MinIntervalMilliseconds", 100), 0, 1000);
    long blockedUntilTicks;
    internal int RetrySeconds => (int)Math.Max(0, Math.Ceiling(TimeSpan.FromTicks(
        Interlocked.Read(ref blockedUntilTicks) - clock.GetUtcNow().UtcTicks).TotalSeconds));
    long dataRequests, upstream429, suppressed, coalesced;
    internal object Usage => new
    {
        quotaStore = budget.Mode,
        retrySeconds = RetrySeconds,
        requests = Interlocked.Read(ref dataRequests),
        throttled = Interlocked.Read(ref upstream429),
        coalesced = Interlocked.Read(ref coalesced),
        suppressed = Interlocked.Read(ref suppressed)
    };

    internal async Task<TdxQuota.Day[]> Daily(CancellationToken ct)
    {
        await pacing.WaitAsync(ct);
        try
        {
            return await budget.Run((state, _) => Task.FromResult(state.Days.OrderBy(d => d.Date).ToArray()),
                ct, false);
        }
        finally { pacing.Release(); }
    }

    static int? Header(HttpResponseMessage response, string name) =>
        response.Headers.TryGetValues(name, out var values) && int.TryParse(values.FirstOrDefault(), out var n)
            ? n : null;

    async Task<HttpResponseMessage> Send(HttpRequestMessage request, string endpoint, CancellationToken ct)
    {
        await pacing.WaitAsync(ct);
        try
        {
            return await budget.Run((window, save) => SendReserved(request, endpoint, window, save, ct), ct, clock == TimeProvider.System);
        }
        finally { pacing.Release(); }
    }

    async Task<HttpResponseMessage> SendReserved(HttpRequestMessage request, string endpoint, TdxQuota.Window window,
        Func<Task> save, CancellationToken ct)
    {
        var now = clock.GetUtcNow() + window.ClockOffset;
        var grant = request.Method == HttpMethod.Post;
        var operation = grant ? "auth" : endpoint;
        if (!grant) window.Observe(now, threshold);
        if (window.PauseUntil > now.UtcTicks && TdxUsage.Optional(endpoint))
        {
            Metrics.Add(endpoint, r => r with { Blocked = r.Blocked + 1 });
            Interlocked.Increment(ref suppressed);
            window.Record(now).Suppressed++;
            await save();
            throw new HttpRequestException("Optional refresh paused", null, HttpStatusCode.ServiceUnavailable);
        }
        // The shared file/Redis lease covers the probe and its result.
        if (window.AuthUntil > now.UtcTicks || window.UnavailableUntil > now.UtcTicks)
        {
            Metrics.Add(operation, r => r with { Blocked = r.Blocked + 1 });
            Interlocked.Increment(ref suppressed);
            window.Record(now).Suppressed++;
            await save();
            if (window.AuthUntil > now.UtcTicks)
                throw new TdxAuthenticationException((HttpStatusCode)window.AuthStatus);
            throw new HttpRequestException("Upstream cooling down", null, HttpStatusCode.ServiceUnavailable);
        }
        void Backoff(DateTimeOffset earliest)
        {
            window.Failures = Math.Min(6, window.Failures + 1);
            window.UnavailableUntil = Math.Max(earliest.UtcTicks,
                now.AddSeconds(5 << (window.Failures - 1)).UtcTicks);
        }
        var until = window.Deadline(now.UtcTicks, limit);
        Interlocked.Exchange(ref blockedUntilTicks, until - window.ClockOffset.Ticks);
        if (until > now.UtcTicks)
        {
            Metrics.Add(operation, r => r with { Blocked = r.Blocked + 1 });
            Interlocked.Increment(ref suppressed);
            window.Record(now).Suppressed++;
            await save();
            throw new HttpRequestException("TDX cooldown", null, HttpStatusCode.TooManyRequests);
        }
        var wait = grant ? 0 : window.NextSend - now.UtcTicks;
        if (wait > 0) await Task.Delay(TimeSpan.FromTicks(Math.Min(wait, TimeSpan.TicksPerSecond)), ct);
        now = clock.GetUtcNow() + window.ClockOffset;
        // Reserve before sending so an interrupted worker cannot lose an attempt.
        var day = window.Record(now);
        if (grant) day.Tokens++;
        else
        {
            day.Requests++;
            window.NextSend = now.AddMilliseconds(spacingMs).UtcTicks;
            window.Sent.Add(now.UtcTicks);
            if (window.Remaining > 0) window.Remaining--;
        }
        await save();
        if (!grant) Interlocked.Increment(ref dataRequests);
        HttpResponseMessage response;
        var start = System.Diagnostics.Stopwatch.GetTimestamp();
        void Measure(long bytes, bool error) => Metrics.Add(operation, r => r with
        {
            Requests = r.Requests + (grant ? 0 : 1), Tokens = r.Tokens + (grant ? 1 : 0),
            Bytes = r.Bytes + bytes, Errors = r.Errors + (error ? 1 : 0),
            TotalMs = r.TotalMs + System.Diagnostics.Stopwatch.GetElapsedTime(start).TotalMilliseconds
        });
        try
        {
            response = await http.SendAsync(request, ct);
            Measure(response.Content.Headers.ContentLength ?? 0, !response.IsSuccessStatusCode);
        }
        catch (Exception e) when (e is HttpRequestException or OperationCanceledException)
        {
            Measure(0, true);
            if (ct.IsCancellationRequested) throw;
            now = clock.GetUtcNow() + window.ClockOffset;
            Backoff(now);
            await save();
            throw;
        }
        try
        {
            now = clock.GetUtcNow() + window.ClockOffset;
            var hint = response.Headers.RetryAfter;
            var earliest = hint?.Date ?? now.Add(hint?.Delta ?? TimeSpan.Zero);
            if (grant && response.StatusCode is HttpStatusCode.BadRequest or HttpStatusCode.Unauthorized or HttpStatusCode.Forbidden)
            {
                window.AuthFailures = Math.Min(6, window.AuthFailures + 1);
                window.AuthStatus = (int)response.StatusCode;
                window.AuthUntil = Math.Max(earliest.UtcTicks, now.AddMinutes(1 << (window.AuthFailures - 1)).UtcTicks);
            }
            else if ((int)response.StatusCode >= 500 || response.StatusCode == HttpStatusCode.Forbidden)
                Backoff(earliest);
            else if (response.IsSuccessStatusCode)
            {
                if (grant) window.AuthFailures = 0;
                window.Failures = 0;
            }
            var throttled = response.StatusCode == HttpStatusCode.TooManyRequests;
            if (throttled)
            {
                day.Throttled++;
                Interlocked.Increment(ref upstream429);
            }
            var remaining = Header(response, "RateLimit-Remaining") ?? Header(response, "X-RateLimit-Remaining-Minute");
            var reset = Header(response, "RateLimit-Reset");
            if (!grant && reset is >= 0 and <= 86400)
            {
                window.Reset = now.AddSeconds(reset.Value + 1).UtcTicks;
                if (remaining >= 0) window.Remaining = remaining;
            }
            if (throttled || (!grant && remaining == 0))
            {
                var retry = response.Headers.RetryAfter;
                var deadline = retry?.Date ?? now.Add(retry?.Delta ?? TimeSpan.Zero);
                if (reset is >= 0 and <= 86400 && now.AddSeconds(reset.Value + 1) > deadline)
                    deadline = now.AddSeconds(reset.Value + 1);
                window.BlockedUntil = (deadline > now ? deadline : now.AddMinutes(1)).UtcTicks;
            }
            Interlocked.Exchange(ref blockedUntilTicks, window.Deadline(now.UtcTicks, limit) - window.ClockOffset.Ticks);
            await save();
            if (!response.IsSuccessStatusCode)
                logger?.LogWarning("TDX {Operation} returned HTTP {StatusCode}",
                    grant ? "token" : "data", (int)response.StatusCode);
            return response;
        }
        catch { response.Dispose(); throw; }
    }

    string? token;
    DateTimeOffset renew;

    async Task<string> Token(string endpoint, CancellationToken ct)
    {
        await gate.WaitAsync(ct);
        try
        {
            if (token != null && clock.GetUtcNow() < renew) return token;
            using var body = new FormUrlEncodedContent(new Dictionary<string, string>
            {
                ["grant_type"] = "client_credentials",
                ["client_id"] = config["Tdx:ClientId"]!,
                ["client_secret"] = config["Tdx:ClientSecret"]!
            });
            using var request = new HttpRequestMessage(HttpMethod.Post, "auth/realms/TDXConnect/protocol/openid-connect/token") { Content = body };
            using var response = await Send(request, endpoint, ct);
            if (response.StatusCode is HttpStatusCode.BadRequest or HttpStatusCode.Unauthorized or HttpStatusCode.Forbidden)
            {
                logger?.LogWarning("TDX authentication failed. Check Tdx:ClientId and Tdx:ClientSecret.");
                throw new TdxAuthenticationException(response.StatusCode);
            }
            response.EnsureSuccessStatusCode();
            var json = await response.Content.ReadFromJsonAsync<JsonElement>(ct);
            renew = clock.GetUtcNow().AddSeconds(Math.Max(0, json.GetProperty("expires_in").GetInt32() - 60));
            return token = json.GetProperty("access_token").GetString() ?? throw new InvalidDataException();
        }
        finally { gate.Release(); }
    }

    async Task<JsonElement[]> Fetch(Route route, string dataset, CancellationToken ct)
    {
        var json = await Read($"api/basic/v2/Bus/{dataset}/City/{route.City}/{Uri.EscapeDataString(route.Number)}?$format=JSON", ct);
        return json.EnumerateArray().Where(r => r.GetProperty("RouteName").GetProperty("Zh_tw").GetString() == route.Number).ToArray();
    }

    // Only overlap identical public reads. Never retain a completed response or
    // share a passenger's MaaS request. Each caller can leave independently.
    readonly Dictionary<string, Flight> pending = new(StringComparer.Ordinal);
    sealed class Flight
    {
        public readonly CancellationTokenSource Stop = new();
        public readonly Task<JsonElement> Result;
        public Flight(TdxFeed feed, string url)
        {
            var token = Stop.Token;
            Result = feed.budget.ReadPublic(url, () => feed.FetchJson(url, token),
                () => feed.Hit(TdxUsage.Endpoint(url)), token);
        }
        public int Readers;
    }

    internal async Task<JsonElement> Read(string url, CancellationToken ct)
    {
        ct.ThrowIfCancellationRequested();
        if (!TdxQuota.Shareable(url)) return await FetchJson(url, ct);
        Flight flight;
        lock (pending)
        {
            if (!pending.TryGetValue(url, out var current) || current.Result.IsCompleted)
            {
                flight = new Flight(this, url);
                pending[url] = flight;
            }
            else
            {
                flight = current;
                Metrics.Add(TdxUsage.Endpoint(url), r => r with { Merged = r.Merged + 1 });
                Interlocked.Increment(ref coalesced);
            }
            flight.Readers++;
        }
        try { return await flight.Result.WaitAsync(ct); }
        finally
        {
            bool last;
            lock (pending)
            {
                last = --flight.Readers == 0;
                if (last && pending.GetValueOrDefault(url) == flight) pending.Remove(url);
            }
            if (last)
            {
                if (!flight.Result.IsCompleted) flight.Stop.Cancel();
                flight.Stop.Dispose();
            }
        }
    }

    async Task<JsonElement> FetchJson(string url, CancellationToken ct)
    {
        var endpoint = TdxUsage.Endpoint(url);
        for (var attempt = 0; ; attempt++)
        {
            using var req = new HttpRequestMessage(HttpMethod.Get, url);
            var value = await Token(endpoint, ct);
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", value);
            using var response = await Send(req, endpoint, ct);
            if (response.StatusCode == HttpStatusCode.Unauthorized && attempt == 0)
            {
                Interlocked.CompareExchange(ref token, null, value);
                continue;
            }
            response.EnsureSuccessStatusCode();
            return await response.Content.ReadFromJsonAsync<JsonElement>(ct);
        }
    }

    static string? String(JsonElement row, string key) =>
        row.ValueKind == JsonValueKind.Object && row.TryGetProperty(key, out var value) &&
        value.ValueKind == JsonValueKind.String ? value.GetString() : null;

    static string? StopName(JsonElement row) =>
        row.ValueKind == JsonValueKind.Object && row.TryGetProperty("StopName", out var name) &&
        name.ValueKind == JsonValueKind.Object ? String(name, "Zh_tw") : null;

    static int? Number(JsonElement row, string key) =>
        row.ValueKind == JsonValueKind.Object && row.TryGetProperty(key, out var value) &&
        value.ValueKind == JsonValueKind.Number && value.TryGetInt32(out int number)
            ? number : null;
    public async Task<Visit[]> Stops(Route route, CancellationToken ct)
    {
        var visits = ParseVisits(route.City, await Fetch(route, "StopOfRoute", ct));
        return visits.Length != 0 ? visits : throw new InvalidDataException("TDX route not available");
    }

    internal static Visit[] ParseVisits(string city, IEnumerable<JsonElement> patterns)
    {
        var results = new List<Visit>();
        foreach (var row in patterns)
        {
            if (Number(row, "Direction") is not int direction || String(row, "SubRouteUID") is not { Length: > 0 } pattern ||
                !row.TryGetProperty("Stops", out var rawStops) || rawStops.ValueKind != JsonValueKind.Array ||
                rawStops.GetArrayLength() == 0) continue;
            var head = "往" + (StopName(rawStops[rawStops.GetArrayLength() - 1]) ?? "終點");
            foreach (var item in rawStops.EnumerateArray())
            {
                if (String(item, "StopUID") is not { Length: > 0 } id || StopName(item) is not { Length: > 0 } name ||
                    Number(item, "StopSequence") is not int sequence ||
                    !item.TryGetProperty("StopPosition", out var p) || p.ValueKind != JsonValueKind.Object ||
                    !p.TryGetProperty("PositionLat", out var y) || y.ValueKind != JsonValueKind.Number ||
                    !p.TryGetProperty("PositionLon", out var x) || x.ValueKind != JsonValueKind.Number ||
                    !y.TryGetDouble(out double lat) || !x.TryGetDouble(out double lng) ||
                    !Geo.Valid(lat, lng) || lat == 0 || lng == 0) continue;
                var stop = new Stop("TDX:BUS:" + id, name, lat, lng, "BUS", city == "Taipei" ? "TPE" : "NTPC", head);
                results.Add(new Visit(pattern, direction, sequence, stop, String(item, "StopID")));
            }
        }
        return results.ToArray();
    }

    public async Task<Snapshot> Times(Route route, CancellationToken ct)
    {
        var rows = await Fetch(route, "EstimatedTimeOfArrival", ct);
        return new Snapshot(clock.GetUtcNow(), ParseArrivals(rows));
    }

    internal static Arrival[] ParseArrivals(IEnumerable<JsonElement> rows)
    {
        var results = new List<Arrival>();
        foreach (var row in rows)
        {
            if (String(row, "StopUID") is not { Length: > 0 } id || Number(row, "Direction") is not int direction ||
                !row.TryGetProperty("UpdateTime", out var time) || time.ValueKind != JsonValueKind.String ||
                !time.TryGetDateTimeOffset(out var updated)) continue;
            var status = row.TryGetProperty("StopStatus", out _) ? Number(row, "StopStatus") : 0;
            if (status is null or < 0 or > 5) continue;
            DateTimeOffset? due = status == 0 && Number(row, "EstimateTime") is int seconds && seconds >= 0
                ? updated.AddSeconds(seconds) : null;
            results.Add(new Arrival("TDX:BUS:" + id, direction, due, updated, status.Value));
        }
        return results.ToArray();
    }
}
