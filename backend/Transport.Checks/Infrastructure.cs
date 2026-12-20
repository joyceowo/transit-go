using GreenWay;
using Npgsql;
using StackExchange.Redis;

public static class Infrastructure
{
    public static async Task Check()
    {
        var pg = Environment.GetEnvironmentVariable("ConnectionStrings__Postgres") ?? throw new Exception("Postgres is required");
        var cache = Environment.GetEnvironmentVariable("ConnectionStrings__Redis") ?? throw new Exception("Redis is required");
        await using var db = NpgsqlDataSource.Create(pg);
        await using var conn = await db.OpenConnectionAsync();
        await using var tx = await conn.BeginTransactionAsync();
        await using var cmd = new NpgsqlCommand("""
            INSERT INTO unified_stops(stop_uid,operator_code,mode,name_zh,location)
            VALUES ('CHECK:100','TPE','BUS','測試站',ST_SetSRID(ST_MakePoint(121.517,25.047),4326)::geography)
            """, conn, tx);
        await cmd.ExecuteNonQueryAsync();
        cmd.CommandText = """
            SELECT ST_DWithin(location,ST_SetSRID(ST_MakePoint(121.517,25.0471),4326)::geography,500)
            AND NOT ST_DWithin(location,ST_SetSRID(ST_MakePoint(121.517,25.1),4326)::geography,500)
            AND (SELECT count(*) FROM transfer_survey)>=30
            FROM unified_stops WHERE stop_uid='CHECK:100'
            """;
        if (await cmd.ExecuteScalarAsync() is not true) throw new Exception("PostGIS check failed");
        cmd.CommandText = "CREATE TEMP TABLE unified_stops (LIKE public.unified_stops INCLUDING ALL) ON COMMIT DROP";
        await cmd.ExecuteNonQueryAsync();
        var sample = Enumerable.Range(1,10).Select(n =>
            new Stop($"TEST:{n}", $"Stop {n}", 25, 121.5, "BUS", "TPE", "")).ToArray();
        async Task<(int,int,int)> Import(Stop[] stops)
        {
            var result = await StationImport.Sync(conn, tx, stops, default);
            cmd.CommandText = "DROP TABLE pg_temp.station_snapshot";
            await cmd.ExecuteNonQueryAsync();
            return result;
        }
        if (await Import(sample) != (10,0,0) || await Import(sample) != (0,0,0) ||
            await Import(sample[..9]) != (0,1,0) || await Import(sample[..9]) != (0,0,1) ||
            await Import(sample) != (1,0,0)) throw new Exception("Station lifecycle failed");
        try
        {
            await Import(sample[..5]);
            throw new Exception("Truncated import accepted");
        }
        catch (InvalidDataException) { }
        Console.WriteLine("PASS station sync, repeated omission, reactivation and partial feed rejection");
        await tx.RollbackAsync();
        Console.WriteLine("PASS PostGIS distance and survey queue");
        using var mux = await ConnectionMultiplexer.ConnectAsync(cache);
        var redis = mux.GetDatabase();
        var key = "greenway:check:" + Guid.NewGuid();
        await redis.StringSetAsync(key, "ping", TimeSpan.FromSeconds(30));
        if (await redis.StringGetAsync(key) != "ping" || await redis.KeyTimeToLiveAsync(key) == null)
            throw new Exception("Redis check failed");
        await redis.KeyDeleteAsync(key);
        Console.WriteLine("PASS Redis read and TTL");
    }
}
