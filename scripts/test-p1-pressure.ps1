# Start dedicated loopback-only fixture processes, with no production upstream.
$ErrorActionPreference = 'Stop'
Push-Location (Split-Path $PSScriptRoot -Parent)
$nodes = @()
$old = @{}
$container = $null
$tag = 'p1-' + [guid]::NewGuid().ToString('N')
foreach ($key in 'LOAD_REDIS','LOAD_NODE_A','LOAD_NODE_B','ASPNETCORE_URLS','Tdx__ClientId','Tdx__ClientSecret','TRANSIT_LIVE') {
    $old[$key] = [Environment]::GetEnvironmentVariable($key,'Process')
    [Environment]::SetEnvironmentVariable($key,$null,'Process')
}
try {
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
    dotnet $dll --pressure
    if ($LASTEXITCODE) { throw 'Fixture pressure check failed' }
} finally {
    foreach ($node in $nodes) { if (!$node.HasExited) {Stop-Process -InputObject $node} }
    if ($container -match '^[a-f0-9]{64}$') { docker stop $container | Out-Null }
    foreach ($key in $old.Keys) { [Environment]::SetEnvironmentVariable($key,$old[$key],'Process') }
    Pop-Location
}
