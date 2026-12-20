using System.Diagnostics;
using System.Net.Http.Json;
using System.Text.Json;

internal static class Pressure
{
    public static async Task Run(string? mode)
    {
        using var client = new HttpClient(new SocketsHttpHandler { UseProxy = false }) { Timeout = TimeSpan.FromSeconds(25) };
        var aUrl = Environment.GetEnvironmentVariable("LOAD_NODE_A");
        var bUrl = Environment.GetEnvironmentVariable("LOAD_NODE_B");
        if ((aUrl == null) != (bUrl == null)) throw new ArgumentException("Set both LOAD_NODE_A and LOAD_NODE_B");
        string Host(int n) => (n % 2 == 0 ? aUrl ?? "http://node-a:8080" : bUrl ?? "http://node-b:8080").TrimEnd('/');
        var nodes = await Task.WhenAll(Enumerable.Range(0,2).Select(i =>
            client.GetFromJsonAsync<JsonElement>(Host(i) + "/load-identity")));
        if (nodes.Any(n => n.GetProperty("fixture").GetString() != "greenway-load-v1") ||
            nodes.Select(n => n.GetProperty("instance").GetString()).Distinct().Count() != 2)
            throw new InvalidOperationException("Expected two different load-test processes");
        Console.WriteLine("Load nodes: " + string.Join(", ", nodes.Select(n => n.GetProperty("host").GetString())));
        async Task<int> Count(string prefix = "")
        {
            var a = await client.GetFromJsonAsync<JsonElement>(Host(0) + prefix + "/usage");
            var b = await client.GetFromJsonAsync<JsonElement>(Host(1) + prefix + "/usage");
            return a.GetProperty("requests").GetInt32() + b.GetProperty("requests").GetInt32();
        }
        async Task VerifyCold(int expected)
        {
            var counts = await Task.WhenAll(Enumerable.Range(0, 2).Select(i =>
                client.GetFromJsonAsync<JsonElement>(Host(i) + "/load-counts")));
            var grants = counts.Sum(c => c.GetProperty("grants").GetInt64());
            var reads = counts.Sum(c => c.GetProperty("reads").GetInt64());
            Console.WriteLine($"Fixture totals: grants={grants} reads={reads}");
            if (grants != expected || reads != expected) throw new Exception("Unexpected fixture calls");
        }
        var overBudget = false;
        async Task Wave(string label, int size, int parallel, Func<int,string> path, int expected, int upstream)
        {
            var prefix = label == "local-only" ? "/local" : "";
            var before = await Count(prefix);
            var latencies = new double[size];
            var received = new double[size];
            var codes = new int[size];
            var clock = Stopwatch.StartNew();
            await Parallel.ForEachAsync(Enumerable.Range(0,size), new ParallelOptions { MaxDegreeOfParallelism = parallel },
                async (i, ct) =>
                {
                    var start = Stopwatch.GetTimestamp();
                    var route = path(i);
                    using var response = await client.GetAsync(Host(i) + prefix + route, ct);
                    received[i] = Stopwatch.GetElapsedTime(start).TotalMilliseconds;
                    codes[i] = (int)response.StatusCode;
                    if (response.IsSuccessStatusCode)
                    {
                        var body = await response.Content.ReadFromJsonAsync<JsonElement>(ct);
                        if (route.StartsWith("/board/"))
                        {
                            var rows = body.GetProperty("stops");
                            if (rows.GetArrayLength() != 80 || rows.EnumerateArray().Any(r =>
                                r.GetProperty("stationId").GetString() != route.Split('/').Last()))
                                throw new Exception("Station mismatch");
                        }
                        else if (!body.GetProperty("path").GetString()!.EndsWith(route)) throw new Exception("Wrong cache key");
                    }
                    latencies[i] = Stopwatch.GetElapsedTime(start).TotalMilliseconds;
                });
            clock.Stop();
            var sent = await Count(prefix) - before;
            Array.Sort(received);
            Array.Sort(latencies);
            double P(double p) => latencies[(int)Math.Ceiling(p*size)-1];
            Console.WriteLine($"{label} n={size} concurrency={parallel} p50={P(.50):F1} p95={P(.95):F1} p99={P(.99):F1} ms httpP95={received[(int)Math.Ceiling(.95*size)-1]:F1}ms rps={size/clock.Elapsed.TotalSeconds:F0} upstream={sent} " +
                string.Join(" ", codes.GroupBy(c => c).Select(g => $"HTTP{g.Key}={g.Count()}")));
            if (mode == "latency" && label is ("cold" or "warm") && P(.95) > 800)
                overBudget = true;
            if ((upstream == -1 ? sent < 2 : sent != upstream) || codes.Any(c => c != expected)) throw new Exception("Unexpected quota or status");
        }
        if (mode == "p2")
        {
            await Wave("local-only", 100, 100, _ => "/probe/92", 200, -1);
            await Wave("shared-cold", 100, 100, _ => "/probe/92", 200, 1);
            await Wave("shared-warm", 100, 100, _ => "/probe/92", 200, 0);
            await Wave("private", 2, 2, _ => "/private", 200, 2);
            await Task.Delay(TimeSpan.FromSeconds(26));
            await Wave("shared-expired", 100, 100, _ => "/probe/92", 200, 1);
            return;
        }
        if (mode == "expiry")
        {
            // /probe bypasses node-local snapshots. Exercise two real Redis
            // expirations and check both sides of each refresh boundary.
            for (var cycle = 0; cycle < 3; cycle++)
            {
                if (cycle != 0) await Task.Delay(TimeSpan.FromSeconds(26));
                await Wave($"refresh-{cycle}", 64, 32, _ => "/probe/92", 200, 1);
                await Wave($"reuse-{cycle}", 64, 32, _ => "/probe/92", 200, 0);
            }
            return;
        }
        if (mode == "down") { await Wave("disconnected", 8, 8, _ => "/probe/91", 503, 0); return; }
        if (mode == "recover")
        {
            var usage = await client.GetFromJsonAsync<JsonElement>(Host(0) + "/usage");
            var remaining = usage.GetProperty("retrySeconds").GetInt32();
            if (remaining > 0) await Task.Delay(TimeSpan.FromSeconds(remaining + 2));
            await Wave("reconnected", 64, 64, _ => "/probe/91", 200, 1);
            return;
        }
        string Route(int i) => "/board/TRA/" + (i % 4 < 2 ? "1000" : "1020");
        int scale = mode == "high" ? 2 : 1;
        await VerifyCold(0);
        await Wave("cold", 128*scale, 128*scale, Route, 200, 1);
        await VerifyCold(1);
        await Wave("warm", 4000*scale, 128*scale, Route, 200, 0);
        await Wave("shared", 256*scale, 128*scale, i => "/probe/" + (i / 2 % 4), 200, 4);
        await Wave("exhausted", 16, 16, i => "/probe/" + (100+i), 429, 0);
        await Wave("cache-after-limit", 128, 64, i => "/probe/" + (i / 2 % 4), 200, 0);
        if (overBudget)
        {
            Console.WriteLine("FAIL cold or warm P95 exceeded 800 ms");
            Environment.ExitCode = 1;
        }
    }
}
