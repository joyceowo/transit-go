namespace GreenWay;

public record Stop(string StopUid, string Name, double Lat, double Lng, string Mode, string OperatorCode,
    string DirectionHint, bool? HasElevator = null);
public record Visit(string Pattern, int Direction, int Seq, Stop Stop, string? StopId = null);
public record Arrival(string StopUid, int Direction, DateTimeOffset? Due, DateTimeOffset Updated, int StopStatus = 0);
public record Snapshot(DateTimeOffset Fetched, Arrival[] Arrivals);
public record Nearby(Stop Stop, int WalkMeters, string[]? MemberStopUids = null);
public record Route(string City, string Number)
{
    public string Key => City + ":" + Number;
    public static readonly Route[] Supported = [new("Taipei", "307"), new("Taipei", "235"), new("NewTaipei", "939")];
}

public static class Demo
{
    public static readonly Visit[] Stops = [
        new("307", 0, 1, new("DEMO:BUS:1", "臺北車站（忠孝）",25.0464,121.517, "BUS","TPE","往撫遠街")),
        new("307", 0, 2, new("DEMO:BUS:2", "善導寺",25.0449,121.523, "BUS","TPE","往撫遠街")),
        new("307", 1, 1, new("DEMO:BUS:3", "臺北車站（忠孝）",25.046,121.517, "BUS","TPE","往板橋"))
    ];
    public static readonly Stop[] Hubs = [
        new("DEMO:METRO:R10", "臺北車站",25.0477,121.517, "METRO","TRTC","M8 出口",true),
        new("DEMO:TRA:1000", "臺北車站",25.0478,121.5172,"TRA","TRA","第 4 月台"),
        new("DEMO:METRO:R03", "台北101／世貿",25.033,121.5637,"METRO","TRTC","4 號出口",true),
        new("DEMO:BUS:4", "世貿中心",25.0332,121.5632,"BUS","TPE","往昆陽站")
    ];
}

public interface IFeed
{
    Task<Visit[]> Stops(Route route, CancellationToken ct);
    Task<Snapshot> Times(Route route, CancellationToken ct);
}

public sealed class DemoFeed(TimeProvider clock) : IFeed
{
    public static Visit[] Visits(Route route)
    {
        if (route.Number == "307") return Demo.Stops;
        var (a, b) = route.Number == "235"
            ? (new Stop("DEMO:235:A", "西盛", 25.01924, 121.43325, "BUS", "TPE", "往西門"),
               new Stop("DEMO:235:B", "西門市場", 25.04202, 121.50744, "BUS", "TPE", "往西盛"))
            : (new Stop("DEMO:939:A", "臺北大學正門", 24.94491, 121.37388, "BUS", "NTPC", "往市政府"),
               new Stop("DEMO:939:B", "市政府", 25.03833, 121.56375, "BUS", "NTPC", "往三峽"));
        return [new(route.Number,0,1,a),new(route.Number,0,2,b with {DirectionHint=a.DirectionHint}),
            new(route.Number,1,1,b),new(route.Number,1,2,a with {DirectionHint=b.DirectionHint})];
    }
    public Task<Visit[]> Stops(Route route, CancellationToken ct) => Task.FromResult(Visits(route));
    public Task<Snapshot> Times(Route route, CancellationToken ct)
    {
        var now = clock.GetUtcNow();
        return Task.FromResult(new Snapshot(now, Visits(route).SelectMany(v => new[] { 3, 11, 23 }
            .Select(m => new Arrival(v.Stop.StopUid, v.Direction, now.AddMinutes(m + v.Seq), now))).ToArray()));
    }
}

public static class Geo
{
    public static bool Valid(double lat, double lng) => lat is >= -90 and <= 90 && lng is >= -180 and <= 180;
    public static double Meters(double a, double b, double x, double y)
    {
        const double k = Math.PI / 180;
        var h = Math.Pow(Math.Sin((a - x) * k / 2), 2) + Math.Cos(a * k) * Math.Cos(x * k) * Math.Pow(Math.Sin((b - y) * k / 2), 2);
        return 12742000 * Math.Asin(Math.Sqrt(Math.Min(1, h)));
    }
}
