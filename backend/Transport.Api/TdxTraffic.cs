namespace GreenWay;

// Count actual network attempts, including grants, independently of quota reservations.
internal sealed class TdxTraffic(bool live)
{
    long data, tokens, blocked;
    public object Snapshot => new
    {
        data = Interlocked.Read(ref data), tokens = Interlocked.Read(ref tokens),
        unexpected = Interlocked.Read(ref blocked)
    };

    public DelegatingHandler Handler(string? source) => new Gate(this, source);

    sealed class Gate(TdxTraffic audit, string? source) : DelegatingHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            var uri = request.RequestUri!;
            if (source == "tdx" || uri.IdnHost.EndsWith("transportdata.tw", StringComparison.OrdinalIgnoreCase))
                audit.Check(source, uri);
            return base.SendAsync(request, ct);
        }
    }

    void Check(string? source, Uri uri)
    {
        if (!live || source != "tdx" || uri.Scheme != "https" || uri.IdnHost != "tdx.transportdata.tw")
        {
            Interlocked.Increment(ref blocked);
            throw new InvalidOperationException($"Unexpected TDX connection from {source}");
        }
        if (uri.AbsolutePath.StartsWith("/auth/", StringComparison.Ordinal)) Interlocked.Increment(ref tokens);
        else Interlocked.Increment(ref data);
    }
}
