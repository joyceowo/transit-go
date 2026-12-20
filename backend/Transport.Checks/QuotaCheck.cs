using GreenWay;
using Microsoft.Extensions.Configuration;
using StackExchange.Redis;
using System.Net;
using System.Text;

internal static class QuotaCheck
{
    public static async Task Run(bool redis)
    {
        await SharedReads();
        await AuthenticationCooldown();
        var directory = Directory.CreateTempSubdirectory("greenway-quota-");
        try
        {
            await Daily(directory.FullName);
            await UsageProtection(directory.FullName);
            await SharedFailures(directory.FullName);
            await DataPermission(directory.FullName);
            await Exercise(id => new TdxQuota(id, directory.FullName));
        }
        finally
        {
            foreach (var file in directory.GetFiles()) file.Delete();
            directory.Delete();
        }
        if (!redis) return;
        var setting = Environment.GetEnvironmentVariable("ConnectionStrings__Redis")
            ?? throw new InvalidOperationException("Set ConnectionStrings__Redis to test Redis quotas");
        using var mux = await ConnectionMultiplexer.ConnectAsync(setting);
        await Exercise(id => new TdxQuota(id, redis: mux.GetDatabase()));
    }

    sealed class DayClock : TimeProvider
    {
        public DateTimeOffset Now = new(2026, 12, 16, 0, 0, 0, TimeSpan.FromHours(8));
        public override DateTimeOffset GetUtcNow() => Now.ToUniversalTime();
    }

    static async Task UsageProtection(string path)
    {
        const string eta = "api/basic/v2/Bus/EstimatedTimeOfArrival/City/Taipei/307";
        const string shape = "api/basic/v2/Bus/Shape/City/Taipei/307";
        if (!TdxQuota.Shareable(eta.Replace("307", Uri.EscapeDataString("藍12"))) ||
            !TdxQuota.Shareable(eta) || !TdxQuota.Shareable("api/basic/v3/Rail/TRA/StationLiveBoard?$format=JSON") ||
            new[] { eta + "?lat=25.123456", eta + "?$format=JSON&lng=121.1", eta + "/25.123456",
                eta + "?$filter=nearby", "api/maas/routing?origin=25.1,121.1", "api/basic/private" }.Any(TdxQuota.Shareable))
            throw new Exception("Shared feed allowlist invalid");

        var config = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
            { ["Tdx:BusyPerMinute"] = "2", ["Tdx:MinIntervalMilliseconds"] = "0" }).Build();
        var clock = new DayClock();
        var server = new Handler();
        using var http = new HttpClient(server) { BaseAddress = new Uri("https://example.invalid/") };
        TdxFeed Worker() => new(http, config, clock, quota: new TdxQuota("traffic", path));
        var main = Worker();
        var peer = Worker();
        async Task Busy()
        {
            await main.Read(eta, default);
            await main.Read(eta, default);
            clock.Now = clock.Now.AddMinutes(1);
        }
        await Busy();
        clock.Now = clock.Now.AddMinutes(1);
        await Busy();
        await Busy();
        if (await peer.PauseUntil(default) != null) throw new Exception("Isolated burst triggered a pause");
        await Busy();
        var deadline = await peer.PauseUntil(default) ?? throw new Exception("Missing shared pause");
        async Task Block(string url)
        {
            try { await peer.Read(url, default); throw new Exception("Optional request escaped pause"); }
            catch (HttpRequestException e) when (e.StatusCode == HttpStatusCode.ServiceUnavailable) { }
        }
        await Block(shape);
        TdxUsage.Feature.Value = "background";
        try { await Block(eta); }
        finally { TdxUsage.Feature.Value = null; }
        if (server.Grants != 1 || server.Count != 8) throw new Exception("Pause must precede token acquisition");
        await peer.Read(eta, default);
        clock.Now = deadline;
        await peer.Read(shape, default);
        if (server.Count != 10 || await main.PauseUntil(default) != null) throw new Exception("Critical read or recovery failed");
        server.Throttle = true;
        try { await peer.Read(eta, default); throw new Exception("Missing simulated 429"); }
        catch (HttpRequestException e) when (e.StatusCode == HttpStatusCode.TooManyRequests) { }
        var rows = peer.Metrics.Snapshot();
        if (rows.Sum(r => r.Blocked) != 2 || rows.Sum(r => r.Requests) != 3 || rows.Sum(r => r.Tokens) != 1 ||
            rows.Sum(r => r.Errors) != 1 || rows.Sum(r => r.Bytes) == 0 || rows.All(r => r.Feature != "background"))
            throw new Exception("Unexpected dashboard counters");
        Console.WriteLine("PASS cache privacy, sustained load, shared optional pause, essential reads, recovery and metrics");
    }

    static async Task Daily(string path)
    {
        var clock = new DayClock();
        var server = new Handler();
        using var http = new HttpClient(server) { BaseAddress = new Uri("https://example.invalid/") };
        var config = new ConfigurationBuilder().Build();
        TdxFeed Start() => new(http, config, clock, quota: new TdxQuota("day", path));
        var feed = Start();
        for (var i = 0; i < 48; i++)
        {
            if (i == 24) feed = Start();
            await feed.Read("api/basic/test", default);
            clock.Now = clock.Now.AddMinutes(30);
        }
        server.Throttle = true;
        for (var i = 0; i < 2; i++)
        {
            try { await feed.Read("api/basic/test", default); }
            catch (HttpRequestException e) when (e.StatusCode == HttpStatusCode.TooManyRequests) { }
        }
        var days = await Start().Daily(default);
        if (days.Length != 2 || days[0].Date != new DateOnly(2026, 12, 16) ||
            days[0].Requests != 48 || days[0].Tokens != 24 || days[0].Throttled != 0 ||
            days[1].Date != days[0].Date.AddDays(1) || days[1].Requests != 1 ||
            days[1].Throttled != 1 || days[1].Suppressed != 1 || server.Count != 49)
            throw new Exception("Daily accounting lost counts across restart, cooldown or Taipei midnight");
        Console.WriteLine("PASS 24h simulated half-hour reads, restart, Taiwan midnight, 429 and suppression");
    }

    static async Task AuthenticationCooldown()
    {
        var clock = new DayClock();
        var server = new Handler { RejectToken = true };
        using var http = new HttpClient(server) { BaseAddress = new Uri("https://example.invalid/") };
        var feed = new TdxFeed(http, new ConfigurationBuilder().Build(), clock);
        for (var i = 0; i < 2; i++)
        {
            try { await feed.Read($"api/basic/auth/{i}", default); throw new Exception("Expected token failure"); }
            catch (TdxAuthenticationException) { }
        }
        if (server.Grants != 1) throw new Exception("Repeated rejected token request");
        server.RejectToken = false;
        clock.Now = clock.Now.AddMinutes(1);
        await feed.Read("api/basic/auth/2", default);
        Console.WriteLine("PASS TDX authentication cooldown and recovery");
    }

    static async Task SharedFailures(string directory)
    {
        foreach (var failure in new[] { 400, 401, 403, 500, 503, 0 })
        {
            var clock = new DayClock();
            var server = new Handler { Failure = failure };
            using var http = new HttpClient(server) { BaseAddress = new Uri("https://example.invalid/") };
            TdxFeed Worker() => new(http, new ConfigurationBuilder().Build(), clock,
                quota: new TdxQuota("offline-" + failure, directory));
            async Task Reject()
            {
                try { await Worker().Read("api/basic/verify", default); }
                catch (HttpRequestException) { return; }
                throw new Exception("Expected circuit failure");
            }
            await Task.WhenAll(Enumerable.Range(0, 4).Select(_ => Reject()));
            if (server.Grants != 1) throw new Exception("Shared circuit allowed duplicate probes");
            clock.Now = clock.Now.AddSeconds(failure < 500 && failure > 0 ? 60 : 10);
            await Task.WhenAll(Reject(), Reject());
            if (server.Grants != 2) throw new Exception("Probe was not exclusive");
            server.Failure = null;
            clock.Now = clock.Now.AddMinutes(2);
            await Worker().Read("api/basic/verify", default);
            if (server.Grants != 3 || server.Count != 1) throw new Exception("Circuit failed to recover");
        }
        Console.WriteLine("PASS isolated workers share authentication, 5xx, network backoff and exclusive probes");
    }

    static async Task DataPermission(string directory)
    {
        var clock = new DayClock();
        var server = new Handler { DenyData = true };
        using var http = new HttpClient(server) { BaseAddress = new Uri("https://example.invalid/") };
        TdxFeed Worker() => new(http, new ConfigurationBuilder().Build(), clock,
            quota: new TdxQuota("permission", directory));
        var feed = Worker();
        try { await feed.Read("restricted", default); throw new Exception("Expected data denial"); }
        catch (HttpRequestException e) when (e.StatusCode == HttpStatusCode.Forbidden) { }
        server.DenyData = false;
        clock.Now = clock.Now.AddSeconds(74);
        try { await Worker().Read("restricted", default); throw new Exception("Ignored Retry-After"); }
        catch (HttpRequestException e) when (e.StatusCode == HttpStatusCode.ServiceUnavailable) { }
        if (server.Grants != 1 || server.Count != 1) throw new Exception("Repeated denied query or grant");
        clock.Now = clock.Now.AddSeconds(1);
        await feed.Read("restricted", default);
        if (server.Grants != 1 || server.Count != 2) throw new Exception("Valid token was discarded");
        clock.Now = clock.Now.AddHours(1);
        await feed.Read("restricted", default);
        if (server.Grants != 2 || server.Count != 3) throw new Exception("Expired token was reused");
        Console.WriteLine("PASS data 403 preserves valid token, shared Retry-After boundary and token expiry");
    }

    static async Task SharedReads()
    {
        var server = new Handler();
        using var http = new HttpClient(server) { BaseAddress = new Uri("https://example.invalid/") };
        var config = new ConfigurationBuilder().Build();
        var feed = new TdxFeed(http, config, new Clock());
        const string url = "api/basic/v2/Bus/EstimatedTimeOfArrival/City/Taipei/307";
        using var cancel = new CancellationTokenSource();
        var first = feed.Read(url, cancel.Token);
        var rest = Enumerable.Range(0, 15).Select(_ => feed.Read(url, default)).ToArray();
        cancel.Cancel();
        try { await first; throw new Exception("Cancelled reader stayed attached"); }
        catch (OperationCanceledException) { }
        await Task.WhenAll(rest);
        if (server.Count != 1) throw new Exception("Duplicate public reads");
        await feed.Read(url, default);
        await Task.WhenAll(feed.Read("private", default), feed.Read("private", default));
        if (server.Count != 4) throw new Exception("Completed or private reads reused");
        Console.WriteLine("PASS 16 overlapping public reads use one request, cancellation isolated, private reads separate");
    }

    static async Task Exercise(Func<string, TdxQuota> store)
    {
        var clock = new Clock();
        var account = Guid.NewGuid().ToString("N");
        var config = new ConfigurationBuilder().AddInMemoryCollection(
            new Dictionary<string, string?> { ["Tdx:RequestsPerMinute"] = "1" }).Build();
        var server = new Handler();
        using var http = new HttpClient(server) { BaseAddress = new Uri("https://example.invalid/") };
        var mode = store(account).Mode;
        TdxFeed Worker(string id) => new(http, config, clock, quota: store(id));
        async Task<bool> Read(TdxFeed feed)
        {
            try { await feed.Read("test", default); return true; }
            catch (HttpRequestException ex) when (ex.StatusCode == HttpStatusCode.TooManyRequests) { return false; }
        }
        var pair = await Task.WhenAll(Read(Worker(account)), Read(Worker(account)));
        var restarted = Worker(account);
        if (pair.Count(ok => ok) != 1 || await Read(restarted) || restarted.RetrySeconds != 60 || server.Count != 1)
            throw new Exception("Concurrent or restarted worker escaped shared quota");
        if (!await Read(Worker(account + "-other")) || server.Count != 2)
            throw new Exception("Different client ID incorrectly blocked");
        Console.WriteLine($"PASS {mode} concurrent reservations, restart and account isolation");
        clock.Add(61);
        server.Throttle = true;
        if (await Read(restarted) || server.Count != 3) throw new Exception("Reset failed");
        clock.Add(65);
        var other = Worker(account);
        if (await Read(other) || other.RetrySeconds != 10 || server.Count != 3)
            throw new Exception("Peer did not respect upstream Retry-After");
        clock.Add(11);
        if (!await Read(other) || server.Count != 4) throw new Exception("Retry-After did not clear");
        Console.WriteLine($"PASS {mode} upstream cooldown propagates and expires across workers");
    }

    sealed class Handler : HttpMessageHandler
    {
        public int Count;
        public bool Throttle;
        public bool DenyData;
        public int? Failure;
        public bool RejectToken;
        public int Grants;
        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            await Task.Delay(15, ct);
            var grant = request.Method == HttpMethod.Post;
            if (grant) Grants++;
            if (Failure == 0) throw new HttpRequestException("Offline simulation");
            if (Failure is int status) return new HttpResponseMessage((HttpStatusCode)status);
            if (grant && RejectToken) return new HttpResponseMessage(HttpStatusCode.BadRequest);
            if (!grant && Interlocked.Increment(ref Count) > 0 && (Throttle || DenyData))
            {
                Throttle = false;
                var response = new HttpResponseMessage(DenyData ? HttpStatusCode.Forbidden : HttpStatusCode.TooManyRequests);
                response.Headers.RetryAfter = new(TimeSpan.FromSeconds(75));
                return response;
            }
            return new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent(grant ? """{"access_token":"fixture","expires_in":3600}""" : "[]",
                    Encoding.UTF8, "application/json")
            };
        }
    }
}
