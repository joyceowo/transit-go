using System.Text.Json;
using Npgsql;

namespace GreenWay;

public static class StationImport
{
    static readonly (string Operator, string Path)[] Sources =
    [
        ("TPE","v2/Bus/Stop/City/Taipei"),
        ("NTPC","v2/Bus/Stop/City/NewTaipei"),
        ("TRTC","v2/Rail/Metro/Station/TRTC"),
        ("TRA","v3/Rail/TRA/Station"),
        ("NTDLRT","v2/Rail/Metro/Station/NTDLRT"),
        ("NTALRT","v2/Rail/Metro/Station/NTALRT"),
        ("TYMC","v2/Rail/Metro/Station/TYMC")
    ];

    public static IEnumerable<Stop> Parse(string op, JsonElement data)
    {
        var bus = op is "TPE" or "NTPC";
        var prefix = bus ? "Stop" : "Station";
        if (op == "TRA" && data.ValueKind == JsonValueKind.Object) data = data.GetProperty("Stations");
        foreach (var item in data.EnumerateArray())
        {
            if (!item.TryGetProperty(prefix + (bus ? "UID" : "ID"), out var key) ||
                key.ValueKind != JsonValueKind.String || string.IsNullOrWhiteSpace(key.GetString()) ||
                !item.TryGetProperty(prefix + "Name", out var name) || name.ValueKind != JsonValueKind.Object ||
                !name.TryGetProperty("Zh_tw", out var zh) || zh.ValueKind != JsonValueKind.String ||
                string.IsNullOrWhiteSpace(zh.GetString()) ||
                !item.TryGetProperty(prefix + "Position", out var p) || p.ValueKind != JsonValueKind.Object ||
                !p.TryGetProperty("PositionLat", out var y) || !p.TryGetProperty("PositionLon", out var x) ||
                y.ValueKind != JsonValueKind.Number || x.ValueKind != JsonValueKind.Number ||
                !y.TryGetDouble(out var lat) || !x.TryGetDouble(out var lng) ||
                lat is < 24.6 or > 25.4 || lng is < 121.2 or > 122.1) continue;
            var id = key.GetString()!;
            if (op == "TRA" && !RailBoards.Valid(op, id)) continue;
            var mode = bus ? "BUS" : op switch
            {
                "TRA" => "TRA",
                "NTDLRT" or "NTALRT" => "LIGHT_RAIL",
                _ => "METRO"
            };
            yield return new Stop(bus ? "TDX:BUS:" + id : $"{op}:{mode}:{id}", zh.GetString()!, lat, lng, mode, op, "");
        }
    }

    public static async Task Run(TdxFeed feed, NpgsqlDataSource db, CancellationToken ct)
    {
        var stations = new Dictionary<string, Stop>();
        foreach (var (op, path) in Sources)
        {
            JsonElement data;
            for (var attempt = 0; ; attempt++)
            {
                try
                {
                    data = await feed.Read($"api/basic/{path}?$format=JSON", ct);
                    break;
                }
                catch (HttpRequestException e) when (attempt < 3 &&
                    e.StatusCode == System.Net.HttpStatusCode.TooManyRequests && feed.RetrySeconds is > 0 and <= 90)
                {
                    var delay = feed.RetrySeconds + 1;
                    Console.WriteLine($"{op}: waiting {delay}s for the TDX budget");
                    await Task.Delay(TimeSpan.FromSeconds(delay), ct);
                }
            }
            var rows = Parse(op, data).ToArray();
            if (rows.Length == 0) throw new InvalidDataException($"No valid records for {op}");
            Console.WriteLine($"{op}: {rows.Length} valid records");
            foreach (var row in rows)
            {
                if (stations.TryGetValue(row.StopUid, out var old) && old != row)
                    throw new InvalidDataException($"Conflicting station ID for {op}");
                stations[row.StopUid] = row;
            }
        }
        await using var conn = await db.OpenConnectionAsync(ct);
        await using var tx = await conn.BeginTransactionAsync(ct);
        var result = await Sync(conn, tx, stations.Values.ToArray(), ct);
        await tx.CommitAsync(ct);
        Console.WriteLine($"Committed {stations.Count} stations: {result.Changed} new/changed/restored, " +
            $"{result.Missing} newly missing, {result.Retired} retired.");
    }

    internal static async Task<(int Changed, int Missing, int Retired)> Sync(
        NpgsqlConnection conn, NpgsqlTransaction tx, Stop[] values, CancellationToken ct)
    {
        if (values.Length == 0) throw new InvalidDataException("Empty station snapshot");
        await using var cmd = new NpgsqlCommand("LOCK TABLE unified_stops IN SHARE ROW EXCLUSIVE MODE", conn, tx);
        await cmd.ExecuteNonQueryAsync(ct);
        cmd.CommandText = """
            CREATE TEMP TABLE station_snapshot ON COMMIT DROP AS
            SELECT uid,op,kind,label,ST_SetSRID(ST_MakePoint(lng,lat),4326)::geography AS point
            FROM unnest($1::text[],$2::text[],$3::text[],$4::text[],$5::float8[],$6::float8[])
                AS s(uid,op,kind,label,lng,lat)
            """;
        cmd.Parameters.AddWithValue(values.Select(x => x.StopUid).ToArray());
        cmd.Parameters.AddWithValue(values.Select(x => x.OperatorCode).ToArray());
        cmd.Parameters.AddWithValue(values.Select(x => x.Mode).ToArray());
        cmd.Parameters.AddWithValue(values.Select(x => x.Name).ToArray());
        cmd.Parameters.AddWithValue(values.Select(x => x.Lng).ToArray());
        cmd.Parameters.AddWithValue(values.Select(x => x.Lat).ToArray());
        await cmd.ExecuteNonQueryAsync(ct);
        cmd.Parameters.Clear();
        cmd.CommandText = "CREATE UNIQUE INDEX ON station_snapshot(uid)";
        await cmd.ExecuteNonQueryAsync(ct);
        // Count overlapping IDs, not just row counts. Never retire on a truncated feed.
        cmd.CommandText = """
            SELECT u.operator_code FROM unified_stops u
            LEFT JOIN station_snapshot s ON s.uid=u.stop_uid AND s.op=u.operator_code
            WHERE u.missing_imports < 2 AND u.operator_code IN (SELECT op FROM station_snapshot)
            GROUP BY u.operator_code HAVING count(s.uid)*10 < count(*)*9 LIMIT 1
            """;
        if (await cmd.ExecuteScalarAsync(ct) is string op)
            throw new InvalidDataException($"Station snapshot missing more than 10% for {op}");
        cmd.CommandText = """
            INSERT INTO unified_stops AS u(stop_uid,operator_code,mode,name_zh,location,missing_imports)
            SELECT uid,op,kind,label,point,0 FROM station_snapshot
            ON CONFLICT(stop_uid) DO UPDATE SET name_zh=excluded.name_zh,location=excluded.location,
                operator_code=excluded.operator_code,mode=excluded.mode,missing_imports=0,updated_at=now()
            WHERE u.missing_imports IS DISTINCT FROM 0 OR u.name_zh<>excluded.name_zh
                OR u.operator_code<>excluded.operator_code OR u.mode<>excluded.mode
                OR NOT ST_Equals(u.location::geometry,excluded.location::geometry)
            """;
        var changed = await cmd.ExecuteNonQueryAsync(ct);
        cmd.CommandText = """
            WITH absent AS (
                UPDATE unified_stops u SET missing_imports=missing_imports+1, updated_at=now()
                WHERE missing_imports < 2 AND operator_code IN (SELECT op FROM station_snapshot)
                  AND NOT EXISTS (SELECT FROM station_snapshot WHERE uid=u.stop_uid)
                RETURNING missing_imports
            )
            SELECT count(*) FILTER (WHERE missing_imports=1)::int,
                   count(*) FILTER (WHERE missing_imports=2)::int FROM absent
            """;
        await using var reader = await cmd.ExecuteReaderAsync(ct);
        await reader.ReadAsync(ct);
        return (changed, reader.GetInt32(0), reader.GetInt32(1));
    }
}
