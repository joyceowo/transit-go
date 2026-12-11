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
