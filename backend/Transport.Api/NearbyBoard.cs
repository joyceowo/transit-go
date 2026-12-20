namespace GreenWay;

public record BoardArea(double Lat, double Lng, int Radius);

public static class NearbyBoard
{
    record Group(string System, string Id, string Label, int Meters, object[] Rows);

    public static async Task<IResult> Get(BoardArea area, OfficialTransit official, Boards buses,
        RailBoards rail, TimeProvider clock, CancellationToken ct)
    {
        if (!Geo.Valid(area.Lat, area.Lng) || area.Radius is < 1 or > 2000) return Results.BadRequest();
        int Distance(double lat, double lng) => (int)Math.Ceiling(Geo.Meters(area.Lat, area.Lng, lat, lng));
        var demo = buses.Source == "Demo";
        var partial = false;
        async Task<Group[]> Read(Func<Task<Group[]>> fetch)
        {
            try { return await fetch(); }
            catch (Exception e) when (!ct.IsCancellationRequested && Planner.IsFeedFailure(e))
            {
                partial = true;
                return [];
            }
        }

        async Task<Group[]> Bus(string city)
        {
            var routes = demo
                ? Route.Supported.Where(r => r.City == city).Select(r => (Route: r, Visits: DemoFeed.Visits(r))).ToArray()
                : await official.PlanningBusStops(city, ct);
            // The demo feed only contains fragments of routes. Live patterns include the terminus.
            Visit[] BoardingStops(Visit[] visits)
            {
                var close = visits.Where(v => Distance(v.Stop.Lat, v.Stop.Lng) <= area.Radius).ToArray();
                if (demo || close.Length == 0) return close;
                var last = visits.GroupBy(v => (v.Pattern, v.Direction))
                    .ToDictionary(g => g.Key, g => g.Max(v => v.Seq));
                return close.Where(v => v.Seq < last[(v.Pattern, v.Direction)]).ToArray();
            }
            var nearby = routes.Select(r => (r.Route, Visits: BoardingStops(r.Visits)))
                .Where(r => r.Visits.Length > 0)
                .OrderBy(r => r.Visits.Min(v => Distance(v.Stop.Lat, v.Stop.Lng))).ToArray();
            if (nearby.Length > 40) partial = true;
            var groups = new List<Group>();
            var selected = nearby.Take(40).ToArray();
            OfficialTransit.BusTimes? times = null;
            if (!demo && selected.Length > 0)
            {
                try
                {
                    times = await official.PlanningBusArrivals(city, selected.Select(r => r.Route.Number), ct);
                    if (times.Fallback) partial = true;
                }
                catch (Exception e) when (!ct.IsCancellationRequested && Planner.IsFeedFailure(e)) { partial = true; }
            }
            foreach (var (route, visits) in selected)
            {
                var now = clock.GetUtcNow();
                var board = demo ? await buses.Get(route, ct) :
                    Boards.Project(route, visits, new Snapshot(times?.UpdatedAt ?? now, times?.Routes.GetValueOrDefault(route.Number) ?? []),
                        now, times == null || times.Fallback, buses.Source);
                foreach (var row in board.Stops.DistinctBy(s => (s.StopUid, s.Direction)))
                {
                    var meters = Distance(row.Lat, row.Lng);
                    if (meters <= area.Radius)
                        groups.Add(new("BUS", $"{city}/{route.Number}", route.Number, meters, [row]));
                }
            }
            return groups.ToArray();
        }

        async Task<Group[]> Rail(string system)
        {
            OfficialStation[] stations = !demo ? await official.Stations(system, ct) : system == "TRA"
                ? [new("1000", "臺北", 25.0478, 121.5172)]
                : [new("BL12", "臺北車站", 25.0463, 121.5175), new("R03", "台北101／世貿", 25.033, 121.5637)];
            var nearby = stations.Where(s => s.Lat.HasValue && s.Lng.HasValue)
                .Select(s => (Station: s, Meters: Distance(s.Lat!.Value, s.Lng!.Value)))
                .Where(s => s.Meters <= area.Radius).OrderBy(s => s.Meters);
            var groups = await Task.WhenAll(nearby.Select(s => Read(async () =>
            {
                var snapshot = await rail.Snapshot(system, s.Station.Id, ct);
                if (snapshot.Failed) partial = true;
                var rows = snapshot.Rows.Select(r => RailBoards.Project(r with { Name = s.Station.Name }, clock.GetUtcNow())).ToArray();
                return [new Group(system, s.Station.Id, system == "TRA" ? "臺鐵" : "捷運", s.Meters, rows)];
            })));
            return groups.SelectMany(g => g).ToArray();
        }

        var results = await Task.WhenAll(OfficialTransit.BusCities.Select(city => Read(() => Bus(city)))
            .Concat(new[] { "TRTC", "TRA" }.Select(system => Read(() => Rail(system)))));
        return Results.Ok(new { source = buses.Source, fallback = partial,
            groups = results.SelectMany(g => g).OrderBy(g => g.Meters) });
    }
}
