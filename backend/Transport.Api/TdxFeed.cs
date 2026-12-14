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

    static string Id(JsonElement row) => "TDX:BUS:" + row.GetProperty("StopUID").GetString();
    public async Task<Visit[]> Stops(Route route, CancellationToken ct)
    {
        var results = new List<Visit>();
        foreach (var row in await Fetch(route, "StopOfRoute", ct))
        {
            int direction = row.GetProperty("Direction").GetInt32();
            var stops = row.GetProperty("Stops").EnumerateArray().ToArray();
            if (stops.Length == 0) continue;
            var head = "往" + stops[^1].GetProperty("StopName").GetProperty("Zh_tw").GetString();
            foreach (var item in stops)
            {
                var p = item.GetProperty("StopPosition");
                double lat = p.GetProperty("PositionLat").GetDouble(), lng = p.GetProperty("PositionLon").GetDouble();
                if (!Geo.Valid(lat, lng) || lat == 0 || lng == 0) continue;
                var stop = new Stop(Id(item), item.GetProperty("StopName").GetProperty("Zh_tw").GetString()!,
                    lat, lng, "BUS", route.City == "Taipei" ? "TPE" : "NTPC", head);
                results.Add(new Visit(row.GetProperty("SubRouteUID").GetString()!, direction,
                    item.GetProperty("StopSequence").GetInt32(), stop));
            }
        }
        if (results.Count == 0) throw new InvalidDataException("TDX route not available");
        return results.ToArray();
    }

    public async Task<Snapshot> Times(Route route, CancellationToken ct)
    {
        var rows = await Fetch(route, "EstimatedTimeOfArrival", ct);
        var results = new List<Arrival>();
        foreach (var row in rows)
        {
            if (!row.TryGetProperty("EstimateTime", out var eta) || eta.ValueKind != JsonValueKind.Number ||
                !eta.TryGetInt32(out int seconds) || seconds < 0 ||
                (row.TryGetProperty("StopStatus", out var status) && status.GetInt32() != 0) ||
                !row.TryGetProperty("UpdateTime", out var time) || !time.TryGetDateTimeOffset(out var updated)) continue;
            results.Add(new Arrival(Id(row), row.GetProperty("Direction").GetInt32(), updated.AddSeconds(seconds), updated));
        }
        return new Snapshot(clock.GetUtcNow(), results.ToArray());
    }
}
