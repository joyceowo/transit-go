using System.Net.Http.Headers;
using System.Text.Json;
using System.Net;

namespace GreenWay;

public sealed class TdxFeed(HttpClient http, IConfiguration config, TimeProvider clock, ILogger<TdxFeed>? logger = null) : IFeed
{
    readonly SemaphoreSlim gate = new(1);
    readonly SemaphoreSlim pacing = new(1);
    DateTimeOffset nextRequest;
    long blockedUntilTicks;

    async Task Pace(CancellationToken ct)
    {
        await pacing.WaitAsync(ct);
        try
        {
            var delay = nextRequest - clock.GetUtcNow();
            if (delay > TimeSpan.Zero) await Task.Delay(delay, ct);
            if (clock.GetUtcNow().UtcTicks < Interlocked.Read(ref blockedUntilTicks))
                throw new HttpRequestException("TDX cooldown", null, HttpStatusCode.TooManyRequests);
            nextRequest = clock.GetUtcNow().AddMilliseconds(550);
        }
        finally { pacing.Release(); }
    }

    async Task<HttpResponseMessage> Send(HttpRequestMessage request, CancellationToken ct)
    {
        await Pace(ct);
        var response = await http.SendAsync(request, ct);
        if (response.StatusCode == HttpStatusCode.TooManyRequests)
        {
            var retry = response.Headers.RetryAfter;
            var now = clock.GetUtcNow();
            var until = retry?.Date ?? now.Add(retry?.Delta ?? TimeSpan.FromSeconds(30));
            long previous;
            do
            {
                previous = Interlocked.Read(ref blockedUntilTicks);
            } while (until.UtcTicks > previous &&
                     Interlocked.CompareExchange(ref blockedUntilTicks, until.UtcTicks, previous) != previous);
        }
        if (!response.IsSuccessStatusCode)
            logger?.LogWarning("TDX {Operation} returned HTTP {StatusCode}",
                request.Method == HttpMethod.Post ? "token" : "data", (int)response.StatusCode);
        return response;
    }

    string? token;
    DateTimeOffset renew;

    async Task<string> Token(CancellationToken ct)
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
            using var response = await Send(request, ct);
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

    internal async Task<JsonElement> Read(string url, CancellationToken ct)
    {
        for (var attempt = 0; ; attempt++)
        {
            using var req = new HttpRequestMessage(HttpMethod.Get, url);
            var value = await Token(ct);
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", value);
            using var response = await Send(req, ct);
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
                results.Add(new Visit(pattern, direction, sequence, stop));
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
            if (Number(row, "EstimateTime") is not int seconds || seconds < 0 ||
                (row.TryGetProperty("StopStatus", out _) && Number(row, "StopStatus") != 0) ||
                String(row, "StopUID") is not { Length: > 0 } id || Number(row, "Direction") is not int direction ||
                !row.TryGetProperty("UpdateTime", out var time) || time.ValueKind != JsonValueKind.String ||
                !time.TryGetDateTimeOffset(out var updated)) continue;
            results.Add(new Arrival("TDX:BUS:" + id, direction, updated.AddSeconds(seconds), updated));
        }
        return results.ToArray();
    }
}
