# Start dedicated loopback-only fixture processes, with no production upstream.
param([switch]$P2, [switch]$CheckLatency)
if ($P2 -and $CheckLatency) { throw 'Latency check requires the standard cold and warm waves' }
$ErrorActionPreference = 'Stop'
Push-Location (Split-Path $PSScriptRoot -Parent)
$nodes = @()
$old = @{}
$container = $null
$tag = 'p1-' + [guid]::NewGuid().ToString('N')
foreach ($key in 'DOTNET_ENVIRONMENT','ASPNETCORE_ENVIRONMENT','LOAD_DASHBOARD','LOAD_REDIS','LOAD_NODE_A','LOAD_NODE_B','ASPNETCORE_URLS','Tdx__ClientId','Tdx__ClientSecret','TRANSIT_LIVE') {
    $old[$key] = [Environment]::GetEnvironmentVariable($key,'Process')
    [Environment]::SetEnvironmentVariable($key,$null,'Process')
}
try {
    $env:DOTNET_ENVIRONMENT = 'Testing'
    $env:ASPNETCORE_ENVIRONMENT = 'Testing'
    if ($P2) { $env:LOAD_DASHBOARD = [guid]::NewGuid().ToString('N') }
    $container = docker run --pull never -d --rm --name $tag -p 127.0.0.1::6379 redis:7-alpine
    if ($LASTEXITCODE -or $container -notmatch '^[a-f0-9]{64}$') { throw 'Local Redis image required' }
    $env:LOAD_REDIS = docker port $container 6379/tcp
    $env:ASPNETCORE_URLS = 'http://127.0.0.1:0'
    $dll = 'backend/Transport.Checks/bin/Debug/net8.0/Transport.Checks.dll'
    foreach ($letter in 'A','B') {
        $log = Join-Path $env:TEMP "$tag-$letter.log"
        $process = Start-Process dotnet -ArgumentList "$dll --load-node" -PassThru -WindowStyle Hidden -RedirectStandardOutput $log -RedirectStandardError "$log.err"
        $nodes += $process
        $endpoint = $null
        for ($i=0; $i -lt 120; $i++) {
            if ($process.HasExited) { throw "Node failed, see $log.err" }
            if ((Get-Content $log -Raw) -match 'Now listening on: (http://127\.0\.0\.1:\d+)') { $endpoint=$Matches[1]; break }
            Start-Sleep -Milliseconds 250
        }
        if (!$endpoint) { throw 'No isolated node' }
        [Environment]::SetEnvironmentVariable("LOAD_NODE_$letter",$endpoint,'Process')
    }
    if ($P2) {
        dotnet $dll --pressure p2
        if ($LASTEXITCODE) { throw 'Distributed checks failed' }
        $auth = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("ops:$env:LOAD_DASHBOARD"))
        $rows = foreach ($url in $env:LOAD_NODE_A,$env:LOAD_NODE_B) {
            foreach ($headers in @{},@{Authorization='Basic invalid'}) {
                $response = Invoke-WebRequest "$url/ops/tdx" -Headers $headers -SkipHttpErrorCheck
                if ($response.StatusCode -ne 401) { throw 'Dashboard must reject missing or invalid credentials' }
            }
            $h = @{Authorization="Basic $auth"}
            $page = Invoke-WebRequest "$url/ops/tdx" -Headers $h
            if ($page.Content -notmatch 'TDX' -or $page.Headers.'Cache-Control' -notcontains 'no-store') {throw 'Invalid dashboard'}
            $h["Accept"] = "application/json"
            $report = Invoke-RestMethod "$url/ops/tdx" -Headers $h
            if ($report.environment -ne 'Testing') { throw 'Wrong test environment' }
            if (($report | ConvertTo-Json -Depth 5) -match '25\.123456|origin=|access_token') {throw 'Unsafe metrics'}
            $report.rows
        }
        $eta = $rows | Where-Object endpoint -eq 'Bus/EstimatedTimeOfArrival'
        $hits = ($eta | Measure-Object hits -Sum).Sum
        $merged = ($eta | Measure-Object merged -Sum).Sum
        if (($eta | Measure-Object requests -Sum).Sum -ne 2 -or $hits -lt 1 -or $merged -lt 1 -or
            $hits+$merged -ne 298 -or ($eta | Measure-Object bytes -Sum).Sum -lt 1 -or
            ($eta | Measure-Object totalMs -Sum).Sum -le 0 -or ($rows | Measure-Object tokens -Sum).Sum -ne 2 -or
            ($eta | Where-Object feature -ne '/probe/{id:int}')) {throw 'Dashboard totals do not match the fixture'}
        Write-Host "PASS protected dashboard, ETA hits=$hits merged=$merged, data=2 tokens=2 (fixtures)"
    } elseif ($CheckLatency) {
        dotnet $dll --pressure latency
    } else { dotnet $dll --pressure }
    $pressureExit = $LASTEXITCODE
    if (!$P2) {
        foreach ($letter in 'A','B') {
            Select-String -Path (Join-Path $env:TEMP "$tag-$letter.log") -Pattern '^(First board|Redis initialization)' |
                ForEach-Object { Write-Host "$letter $($_.Line)" }
        }
    }
    foreach ($url in $env:LOAD_NODE_A,$env:LOAD_NODE_B) {
        $audit = Invoke-RestMethod "$url/load-audit"
        if ($audit.data -ne 0 -or $audit.tokens -ne 0 -or $audit.unexpected -ne 0) { throw 'Unexpected TDX activity' }
        Write-Host "PASS isolated node $(ConvertTo-Json $audit -Compress)"
    }
    if ($pressureExit) { throw 'Fixture pressure check failed' }
} finally {
    foreach ($node in $nodes) { if (!$node.HasExited) {Stop-Process -InputObject $node} }
    if ($container -match '^[a-f0-9]{64}$') { docker stop $container | Out-Null }
    foreach ($key in $old.Keys) { [Environment]::SetEnvironmentVariable($key,$old[$key],'Process') }
    Pop-Location
}
