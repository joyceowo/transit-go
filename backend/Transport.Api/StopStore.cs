using System.Collections.Concurrent;
using Npgsql;

namespace GreenWay;

public interface IStops
{
    Task Replace(Route route, Visit[] visits, CancellationToken ct);
    Task<Nearby[]> Search(double lat, double lng, int radius, CancellationToken ct);
}

public sealed class MemoryStops(bool demo) : IStops
{
    readonly ConcurrentDictionary<string, Visit[]> routes = new();
    public Task Replace(Route route, Visit[] visits, CancellationToken ct)
    {
        routes[route.Key] = visits;
        return Task.CompletedTask;
    }
    public Task<Nearby[]> Search(double lat, double lng, int radius, CancellationToken ct)
    {
        var stops = demo ? Demo.Hubs.Concat(Demo.Stops.Select(v => v.Stop)) : routes.Values.SelectMany(a => a).Select(v => v.Stop);
        return Task.FromResult(stops.DistinctBy(s => s.StopUid)
            .Select(s => (s, d: Geo.Meters(lat, lng, s.Lat, s.Lng))).Where(p => p.d <= radius)
            .OrderBy(p => p.d).Take(100).Select(p => new Nearby(p.s, (int)Math.Ceiling(p.d))).ToArray());
    }
}

public sealed class PostgisStops(NpgsqlDataSource db) : IStops
{
    public async Task Replace(Route route, Visit[] visits, CancellationToken ct)
    {
        await using var conn = await db.OpenConnectionAsync(ct);
        await using var tx = await conn.BeginTransactionAsync(ct);
        await using var batch = new NpgsqlBatch(conn, tx);
        var delete = new NpgsqlBatchCommand("DELETE FROM route_stops WHERE route_key=$1");
        delete.Parameters.AddWithValue(route.Key);
        batch.BatchCommands.Add(delete);
        foreach (var v in visits)
        {
            var s = v.Stop;
            var upsert = new NpgsqlBatchCommand("""
                INSERT INTO unified_stops(stop_uid,operator_code,mode,name_zh,direction_hint,location)
                VALUES ($1,$2,$3,$4,$5,ST_SetSRID(ST_MakePoint($6,$7),4326)::geography)
                ON CONFLICT(stop_uid) DO UPDATE SET name_zh=excluded.name_zh,location=excluded.location,
                    direction_hint=excluded.direction_hint,updated_at=now()
                """);
            foreach (var value in new object[] { s.StopUid, s.OperatorCode, s.Mode, s.Name, s.DirectionHint, s.Lng, s.Lat })
                upsert.Parameters.AddWithValue(value);
            batch.BatchCommands.Add(upsert);
            var link = new NpgsqlBatchCommand("""
                INSERT INTO route_stops(route_key,pattern_uid,direction,seq,stop_uid) VALUES ($1,$2,$3,$4,$5)
                ON CONFLICT(route_key,pattern_uid,direction,seq) DO UPDATE SET stop_uid=excluded.stop_uid
                """);
            foreach (var value in new object[] { route.Key, v.Pattern, v.Direction, v.Seq, s.StopUid })
                link.Parameters.AddWithValue(value);
            batch.BatchCommands.Add(link);
        }
        await batch.ExecuteNonQueryAsync(ct);
        await tx.CommitAsync(ct);
    }

    public async Task<Nearby[]> Search(double lat, double lng, int radius, CancellationToken ct)
    {
        await using var cmd = db.CreateCommand("""
            WITH center AS (SELECT ST_SetSRID(ST_MakePoint($1,$2),4326)::geography AS point),
            nearby AS (
                SELECT stop_uid,name_zh,ST_Y(location::geometry) AS lat,ST_X(location::geometry) AS lng,
                    mode,operator_code,coalesce(direction_hint,'') AS hint,bearing,has_elevator,
                    ST_Distance(location,point) AS distance
                FROM unified_stops,center WHERE missing_imports IS DISTINCT FROM 2 AND ST_DWithin(location,point,$3)
            )
            SELECT min(stop_uid),name_zh,lat,lng,mode,operator_code,hint,has_elevator,
                min(distance),array_agg(stop_uid ORDER BY stop_uid)
            FROM nearby
            GROUP BY name_zh,lat,lng,mode,operator_code,hint,bearing,has_elevator
            ORDER BY min(distance),min(stop_uid) LIMIT 100
            """);
        cmd.Parameters.AddWithValue(lng);
        cmd.Parameters.AddWithValue(lat);
        cmd.Parameters.AddWithValue((double)radius);
        await using var reader = await cmd.ExecuteReaderAsync(ct);
        var results = new List<Nearby>();
        while (await reader.ReadAsync(ct))
            results.Add(new Nearby(new Stop(reader.GetString(0), reader.GetString(1), reader.GetDouble(2),
                reader.GetDouble(3), reader.GetString(4), reader.GetString(5), reader.GetString(6),
                reader.IsDBNull(7) ? null : reader.GetBoolean(7)), (int)Math.Ceiling(reader.GetDouble(8)),
                reader.GetFieldValue<string[]>(9)));
        return results.ToArray();
    }
}
