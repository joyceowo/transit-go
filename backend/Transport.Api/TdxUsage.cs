using System.Net;
using System.Security.Cryptography;
using System.Text;

namespace GreenWay;

// Only fixed operation names and server-side route templates are retained.
internal sealed class TdxUsage
{
    internal record Row(string Feature, string Endpoint, long Requests = 0, long Tokens = 0,
        long Hits = 0, long Merged = 0, long Blocked = 0, long Errors = 0, long Bytes = 0, double TotalMs = 0)
    {
        public double AverageMs => Math.Round(TotalMs / Math.Max(1, Requests + Tokens), 1);
    }

    internal static readonly AsyncLocal<string?> Feature = new();
    readonly Dictionary<(string, string), Row> rows = new();
    internal Row[] Snapshot()
    {
        lock (rows) return rows.Values.OrderBy(r => r.Feature).ThenBy(r => r.Endpoint).ToArray();
    }

    internal void Add(string endpoint, Func<Row, Row> update)
    {
        var feature = Feature.Value ?? "service";
        lock (rows)
        {
            var key = (feature, endpoint);
            rows[key] = update(rows.GetValueOrDefault(key) ?? new Row(feature, endpoint));
        }
    }

    internal static string Endpoint(string path)
    {
        var fields = path.Split('?')[0].Split('/');
        if (path.StartsWith("auth/", StringComparison.Ordinal)) return "auth";
        if (path.StartsWith("api/maas/routing?", StringComparison.Ordinal)) return "routing";
        if (fields.Length < 5 || fields[0] != "api" || fields[1] != "basic") return "other";
        if (fields[2] == "v2" && fields[3] == "Bus" && fields[4] is "StopOfRoute" or "Route" or
            "EstimatedTimeOfArrival" or "Schedule" or "Shape" or "RealTimeByFrequency" or "Vehicle" or "RouteFare" or "Alert")
            return "Bus/" + fields[4];
        if (fields.Length >= 6 && fields[3] == "Rail" &&
            (fields[2] == "v2" && fields[4] == "Metro" || fields[2] == "v3" && fields[4] == "TRA") &&
            fields[5] is "Station" or "LiveBoard" or "StationLiveBoard" or "DailyTrainTimetable" or
                "StationTimeTable" or "FirstLastTimetable" or "ODFare" or "Alert")
            return fields[4] + "/" + fields[5];
        return "other";
    }

    internal static bool Optional(string endpoint) => Feature.Value == "background" ||
        endpoint is "Bus/Shape" or "Bus/Vehicle" or "Bus/RealTimeByFrequency";

    internal static void Map(WebApplication app, TdxFeed? feed, string? password)
    {
        app.Use(async (ctx, next) =>
        {
            var prior = Feature.Value;
            Feature.Value = (ctx.GetEndpoint() as RouteEndpoint)?.RoutePattern.RawText ?? "service";
            try { await next(); }
            finally { Feature.Value = prior; }
        });
        if (string.IsNullOrWhiteSpace(password) || password.Length < 24) return;
        var expected = Encoding.ASCII.GetBytes("Basic " + Convert.ToBase64String(Encoding.UTF8.GetBytes("ops:" + password)));
        var started = DateTimeOffset.UtcNow;
        app.MapGet("/ops/tdx", async (HttpContext ctx) =>
        {
            ctx.Response.Headers.CacheControl = "no-store";
            ctx.Response.Headers.ContentSecurityPolicy = "default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'";
            if (!ctx.Request.IsHttps && !(ctx.Connection.RemoteIpAddress is { } ip && IPAddress.IsLoopback(ip)))
                return Results.StatusCode(403);
            if (!CryptographicOperations.FixedTimeEquals(expected, Encoding.ASCII.GetBytes(ctx.Request.Headers.Authorization.ToString())))
            {
                ctx.Response.Headers.WWWAuthenticate = "Basic realm=\"Transit ops\", charset=\"UTF-8\"";
                return Results.Unauthorized();
            }
            var environment = string.IsNullOrWhiteSpace(app.Environment.EnvironmentName)
                ? "Unspecified" : app.Environment.EnvironmentName;
            var rows = feed?.Metrics.Snapshot() ?? [];
            var until = feed == null ? null : await feed.PauseUntil(ctx.RequestAborted);
            if (ctx.Request.Headers.Accept.ToString().Contains("application/json"))
                return Results.Json(new { environment, started, pauseUntil = until, rows });
            var state = until == null ? "正常" : $"非必要查詢已暫停至 {until:u}";
            var table = string.Concat(rows.Select(r => $"<tr><td>{WebUtility.HtmlEncode(r.Feature)}</td>" +
                $"<td>{WebUtility.HtmlEncode(r.Endpoint)}</td><td>{r.Requests}</td><td>{r.Tokens}</td><td>{r.Hits}</td>" +
                $"<td>{r.Merged}</td><td>{r.Blocked}</td><td>{r.Errors}</td><td>{r.AverageMs}</td><td>{r.Bytes}</td></tr>"));
            return Results.Content($$"""
                <!doctype html><html lang="zh-Hant"><meta charset="utf-8"><meta name="viewport" content="width=device-width">
                <title>搭搭虎 · TDX 用量</title><style>body{font:16px system-ui;color:#13383a;margin:4vw}
                table{border-collapse:collapse;white-space:nowrap}td,th{padding:12px;border-bottom:1px solid #cdd}
                th{background:#00696b;color:white}td{text-align:right}td:first-child{text-align:left}div{overflow:auto}</style>
                <h1>TDX 用量 · {{WebUtility.HtmlEncode(environment)}}</h1><p>本節點自 {{started:u}} 起累計 · {{state}}</p>
                <div><table><tr><th>功能</th><th>端點</th><th>資料</th><th>授權</th><th>快取</th><th>合併</th>
                <th>攔截</th><th>錯誤</th><th>平均 ms</th><th>回應 bytes</th></tr>{{table}}</table></div>
                <p>回應大小按解壓後內容計算。重新整理查看最新資料。</p></html>
                """, "text/html; charset=utf-8");
        });
    }
}
