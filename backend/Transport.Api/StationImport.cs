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
        ("TRA","v3/Rail/TRA/Station")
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
            var mode = bus ? "BUS" : op == "TRA" ? "TRA" : "METRO";
            yield return new Stop(bus ? "TDX:BUS:" + id : $"{op}:{mode}:{id}", zh.GetString()!, lat, lng, mode, op, "");
        }
    }

    public static async Task Run(TdxFeed feed, NpgsqlDataSource db, CancellationToken ct)
    {
        await using var conn = await db.OpenConnectionAsync(ct);
        var stations = new Dictionary<string, Stop>();
        foreach (var (op, path) in Sources)
        {
            var data = await feed.Read($"api/basic/{path}?$format=JSON", ct);
            var rows = Parse(op, data).ToArray();
            if (rows.Length == 0) throw new InvalidDataException($"No valid records for {op}");
            Console.WriteLine($"{op}: {rows.Length} valid records");
            foreach (var row in rows) stations[row.StopUid] = row;
        }
        await using var tx = await conn.BeginTransactionAsync(ct);
        await using var cmd = new NpgsqlCommand("""
            INSERT INTO unified_stops(stop_uid,operator_code,mode,name_zh,location)
            SELECT uid,op,kind,label,ST_SetSRID(ST_MakePoint(lng,lat),4326)::geography
            FROM unnest($1::text[],$2::text[],$3::text[],$4::text[],$5::float8[],$6::float8[])
                AS s(uid,op,kind,label,lng,lat)
            ON CONFLICT(stop_uid) DO UPDATE SET name_zh=excluded.name_zh,
                location=excluded.location,updated_at=now()
            """, conn, tx);
        var values = stations.Values.ToArray();
        cmd.Parameters.AddWithValue(values.Select(x => x.StopUid).ToArray());
        cmd.Parameters.AddWithValue(values.Select(x => x.OperatorCode).ToArray());
        cmd.Parameters.AddWithValue(values.Select(x => x.Mode).ToArray());
        cmd.Parameters.AddWithValue(values.Select(x => x.Name).ToArray());
        cmd.Parameters.AddWithValue(values.Select(x => x.Lng).ToArray());
        cmd.Parameters.AddWithValue(values.Select(x => x.Lat).ToArray());
        var count = await cmd.ExecuteNonQueryAsync(ct);
        await tx.CommitAsync(ct);
        Console.WriteLine($"Committed {count} distinct station IDs.");
    }
}
