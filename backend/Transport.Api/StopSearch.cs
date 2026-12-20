namespace GreenWay;

internal static class StopSearch
{
    internal record Match(string Id, string Name, string StopName, string Uid, int Direction,
        string Pattern, int Seq, string DirectionHint);

    static string Key(string value) => value.Trim().Replace('臺','台').Replace('（','(').Replace('）',')');

    internal static Match[] Find((Route Route, Visit[] Visits)[] routes, string query)
    {
        var key = Key(query);
        return routes.SelectMany(route => route.Visits
                .Where(v => Key(v.Stop.Name).Contains(key, StringComparison.OrdinalIgnoreCase))
                .Select(v => new Match($"{route.Route.City}/{route.Route.Number}", route.Route.Number,
                    v.Stop.Name, v.Stop.StopUid, v.Direction, v.Pattern, v.Seq, v.Stop.DirectionHint)))
            .Distinct().OrderBy(m => Key(m.StopName).Equals(key, StringComparison.OrdinalIgnoreCase) ? 0 : 1)
            .ThenBy(m => m.StopName, StringComparer.Ordinal).ThenBy(m => m.Name.Length)
            .ThenBy(m => m.Id, StringComparer.Ordinal).ThenBy(m => m.Direction)
            .ThenBy(m => m.Pattern, StringComparer.Ordinal).ThenBy(m => m.Seq).ToArray();
    }

    public static async Task<IResult> Get(string q, OfficialTransit official, Boards boards, CancellationToken ct)
    {
        if (q.Trim().Length is < 2 or > 40) return Results.BadRequest();
        var demo = boards.Source == "Demo";
        async Task<(Route Route, Visit[] Visits)[]> City(string city)
        {
            if (demo) return Route.Supported.Where(r => r.City == city).Select(r => (r, DemoFeed.Visits(r))).ToArray();
            try { return await official.PlanningBusStops(city, ct); }
            catch (Exception e) when (!ct.IsCancellationRequested && Planner.IsFeedFailure(e)) { return []; }
        }
        var cities = await Task.WhenAll(OfficialTransit.BusCities.Select(City));
        if (cities.All(rows => rows.Length == 0))
        {
            if (official.RetrySeconds > 0)
                throw new HttpRequestException("TDX cooldown", null, System.Net.HttpStatusCode.TooManyRequests);
            return Results.StatusCode(503);
        }
        var matches = Find(cities.SelectMany(rows => rows).ToArray(), q);
        return Results.Ok(new { source = boards.Source, partial = cities.Any(rows => rows.Length == 0),
            total = matches.Length, rows = matches.Take(200) });
    }
}
