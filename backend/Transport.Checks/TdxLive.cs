using System.Net.Http.Json;
using System.Text.Json;

namespace GreenWay;

internal static class TdxLive
{
    public static async Task<int> Check(string baseUrl)
    {
        using var http = new HttpClient
        {
            BaseAddress = new Uri(baseUrl.TrimEnd('/') + "/"),
            Timeout = TimeSpan.FromSeconds(45)
        };
        try
        {
            var health = await http.GetFromJsonAsync<JsonElement>("health");
            if (health.GetProperty("provider").GetString() != "Tdx")
            {
                Console.Error.WriteLine("驗收中止：後端未啟用 Tdx 模式。");
                return 1;
            }
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException or JsonException or KeyNotFoundException or InvalidOperationException)
        {
            Console.Error.WriteLine($"驗收中止：無法確認後端模式（{e.GetType().Name}）。");
            return 1;
        }

        var taipei = DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(8));
        var depart = new DateTimeOffset(taipei.Date.AddDays(1).AddHours(8).AddMinutes(15), taipei.Offset);
        var journey = new JourneyRequest(new(25.01924, 121.43325), new(25.0339, 121.5645),
            MaxWalkMeters: 1000, Modes: ["BUS", "METRO"], Depart: depart);
        int failed = 0, empty = 0;

        async Task Probe(string name, Func<Task<HttpResponseMessage>> send, string rowsKey, bool liveBoard = false,
            string? statusKey = null)
        {
            try
            {
                using var response = await send();
                if (!response.IsSuccessStatusCode)
                {
                    ++failed;
                    Console.WriteLine($"失敗 {name}（HTTP {(int)response.StatusCode}）");
                    return;
                }
                var result = await response.Content.ReadFromJsonAsync<JsonElement>();
                if (result.GetProperty("source").GetString() != "Tdx" ||
                    (result.TryGetProperty("fallback", out var fallback) && fallback.GetBoolean()) ||
                    (statusKey != null && result.GetProperty(statusKey).GetString() != "OK"))
                {
                    ++failed;
                    Console.WriteLine($"失敗 {name}（來源、備援或規劃狀態異常）");
                    return;
                }
                var rows = result.GetProperty(rowsKey);
                int count = liveBoard
                    ? rows.EnumerateArray().Count(row => row.GetProperty("status").GetString() == "OK")
                    : rows.GetArrayLength();
                if (count == 0) ++empty;
                Console.WriteLine(count == 0 ? $"待複驗 {name}（回應成功，目前無可用資料）" : $"通過 {name}（{count} 筆可用資料）");
            }
            catch (Exception e) when (e is HttpRequestException or TaskCanceledException or JsonException or KeyNotFoundException or InvalidOperationException)
            {
                ++failed;
                Console.WriteLine($"失敗 {name}（{e.GetType().Name}）");
            }
        }

        await Probe("307 公車到站", () => http.GetAsync("api/v1/bus/Taipei/307"), "stops", liveBoard: true);
        await Task.Delay(TimeSpan.FromSeconds(12));
        await Probe("307 公車定位", () => http.GetAsync("api/v1/bus/Taipei/307/vehicles"), "rows");
        await Task.Delay(TimeSpan.FromSeconds(12));
        await Probe("北捷即時看板", () => http.GetAsync("api/v1/rail/TRTC/ALL"), "stops", liveBoard: true);
        await Task.Delay(TimeSpan.FromSeconds(12));
        await Probe("臺鐵臺北站發車看板", () => http.GetAsync("api/v1/rail/TRA/1000"), "stops", liveBoard: true);
        await Task.Delay(TimeSpan.FromSeconds(12));
        await Probe("MaaS 表定行程", () => http.PostAsJsonAsync("api/v1/journey/realtime-board", journey),
            "candidates", statusKey: "maasStatus");
        return failed > 0 ? 1 : empty > 0 ? 2 : 0;
    }
}
