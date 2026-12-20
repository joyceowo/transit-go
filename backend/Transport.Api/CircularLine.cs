using System.Net;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace GreenWay;

// New Taipei Metro publishes a current status per line, not a dated timetable.
public sealed class CircularLine(IHttpClientFactory clients, TimeProvider clock)
{
    const string Source = "https://www.ntmetro.com.tw/";
    readonly SemaphoreSlim gate = new(1);
    DateTimeOffset expires;
    OfficialAlert[] snapshot = [];

    public async Task<OfficialAlert[]> Read(CancellationToken ct)
    {
        await gate.WaitAsync(ct);
        try
        {
            if (expires > clock.GetUtcNow()) return snapshot;
            using var http = clients.CreateClient("ntmetro");
            var html = await http.GetStringAsync(Source, ct);
            var now = clock.GetUtcNow();
            snapshot = Parse(html, now);
            expires = now.AddSeconds(60);
            return snapshot;
        }
        finally { gate.Release(); }
    }

    // Y07 through Y20, in track order. The two turnback stations stay open.
    static readonly string[] Stations = ["大坪林","十四張","秀朗橋","景平","景安","中和","橋和",
        "中原","板新","板橋","新埔民生","頭前庄","幸福","新北產業園區"];

    static int Station(string value)
    {
        var name = value.Trim().TrimEnd('站');
        for (var i = 0; i < Stations.Length; i++)
        {
            var code = $"Y{i+7:00}";
            if (name == Stations[i] || name == code || name == code + Stations[i] ||
                name == $"{Stations[i]}({code})") return i;
        }
        return -1;
    }

    static RailRestriction? Section(string status)
    {
        var pair = Regex.Match(status.Replace('（','(').Replace('）',')'),
            @"^(?:環狀線)?(?<a>.+?)(?<sep>至|到|往|→|↔|[-－–—~～])(?<b>.+?)(?:區間|間|路段)?(?:\(?往(?<end>大坪林|新北產業園區)站?(?:方向)?\)?)?(?<dir>雙向|單向)?(?:停駛|暫停營運|停止營運|暫停服務)$",
            RegexOptions.None, TimeSpan.FromMilliseconds(150));
        if (!pair.Success) return null;
        var a = Station(pair.Groups["a"].Value);
        var b = Station(pair.Groups["b"].Value);
        if (a < 0 || b < 0 || a == b) return null;
        var directed = pair.Groups["sep"].Value is "往" or "→";
        if (pair.Groups["end"].Success)
        {
            var ascending = pair.Groups["end"].Value == Stations[^1];
            if (ascending != (a < b))
            {
                if (directed) return null;
                (a,b) = (b,a);
            }
            directed = true;
        }
        if (pair.Groups["dir"].Value == "單向" && !directed) return null;
        var path = Stations[Math.Min(a,b)..(Math.Max(a,b)+1)];
        if (!directed || pair.Groups["dir"].Value == "雙向") return new("section", ["環狀線"], path);
        if (a > b) Array.Reverse(path);
        return new("oneWay", ["環狀線"], path);
    }

    internal static bool? Blocks(RailRestriction? rule, Leg leg)
    {
        if (rule?.Kind == "closed") return true;
        if (rule?.Kind is not ("section" or "oneWay") || rule.Stations.Length < 2) return null;
        var a = Station(leg.From);
        var b = Station(leg.To);
        if (a < 0 || b < 0 || a == b) return null;
        var start = Station(rule.Stations[0]);
        var end = Station(rule.Stations[^1]);
        if (start < 0 || end < 0 || start == end) return null;
        if (rule.Kind == "oneWay" && (a < b) != (start < end)) return false;
        return Math.Min(a,b) < Math.Max(start,end) && Math.Max(a,b) > Math.Min(start,end);
    }

    internal static OfficialAlert[] Parse(string html, DateTimeOffset now)
    {
        var timeout = TimeSpan.FromSeconds(1);
        var match = Regex.Match(html, """<a\b[^>]*title=["']環狀線["'][^>]*>(?:(?!</a>).)*?Circular\s+Line(?<status>.*?)</a>""",
            RegexOptions.IgnoreCase | RegexOptions.Singleline, timeout);
        var status = Regex.Replace(WebUtility.HtmlDecode(match.Groups["status"].Value), @"<[^>]*>|\s+", "", RegexOptions.None, timeout);
        if (status.Length is 0 or > 100) throw new InvalidDataException("Unknown circular line status");
        if (status == "全線正常運作") return [];
        var closed = status is "全線停駛" or "全線暫停營運" or "全線停止營運" or "全線暫停服務";
        var section = closed ? new RailRestriction("closed", ["環狀線"], []) : Section(status);
        return [new OfficialAlert("環狀線" + status, status, now, now.AddMinutes(2), now, Source, ["環狀線"])
        {
            Scope = JsonSerializer.SerializeToElement(new { Lines = new[] { new { LineName = "環狀線" } } },
                new JsonSerializerOptions()),
            Restriction = section,
            AvoidIfPossible = section == null &&
                Regex.IsMatch(status, "區間|路段|部分|單向") &&
                Regex.IsMatch(status, "停駛|暫停營運|停止營運|暫停服務") &&
                !Regex.IsMatch(status, "恢復|演練|預計|預告|未停駛|不停駛|取消停駛|解除|停駛取消|末班後")
        }];
    }
}
