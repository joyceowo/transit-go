using GreenWay;
using System.Net;
using System.Text.Json;

internal static class OfflineCheck
{
    // The innermost handler never has a socket, even if the policy regresses.
    sealed class Sink : HttpMessageHandler
    {
        public int Hits;
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            Hits++;
            return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK));
        }
    }

    public static async Task Run()
    {
        foreach (var live in new[] { false, true })
        {
            var traffic = new TdxTraffic(live);
            var gate = traffic.Handler("tdx");
            var sink = new Sink();
            gate.InnerHandler = sink;
            using var client = new HttpClient(gate) { BaseAddress = new Uri("https://tdx.transportdata.tw/") };
            foreach (var path in new[] { "auth/test", "api/basic/test" })
            {
                try
                {
                    using var response = await client.GetAsync(path);
                    if (!live) throw new Exception("Offline request leaked");
                }
                catch (InvalidOperationException e) when (!live && e.Message.StartsWith("Unexpected TDX")) { }
            }
            var counts = JsonSerializer.SerializeToElement(traffic.Snapshot);
            if (sink.Hits != (live ? 2 : 0) ||
                counts.GetProperty("data").GetInt32() != (live ? 1 : 0) ||
                counts.GetProperty("tokens").GetInt32() != (live ? 1 : 0) ||
                counts.GetProperty("unexpected").GetInt32() != (live ? 0 : 2))
                throw new Exception("TDX outbound accounting failed");
        }
        Console.WriteLine("PASS offline data and token guards with in-memory sink");
    }
}
