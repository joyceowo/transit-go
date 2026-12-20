# Offline integration smoke test. Discover the port from this process only.
$ErrorActionPreference = 'Stop'
Push-Location (Split-Path $PSScriptRoot -Parent)
$log = Join-Path ([IO.Path]::GetTempPath()) ("transit-p0-" + [Guid]::NewGuid() + ".log")
$server = $null
$previous = @{}
foreach ($key in 'TRANSIT_LIVE','DOTNET_ENVIRONMENT','ASPNETCORE_ENVIRONMENT','Provider','Tdx__ClientId','Tdx__ClientSecret') {
    $previous[$key] = [Environment]::GetEnvironmentVariable($key, 'Process')
    [Environment]::SetEnvironmentVariable($key, $null, 'Process')
}
try {
    $env:DOTNET_ENVIRONMENT = 'Development'
    dotnet build GreenWay.sln --no-restore
    if ($LASTEXITCODE) { throw 'Build failed' }
    dotnet run --no-build --project backend/Transport.Checks
    if ($LASTEXITCODE) { throw 'Backend checks failed' }
    $server = Start-Process dotnet -ArgumentList 'backend/Transport.Api/bin/Debug/net8.0/Transport.Api.dll --urls http://127.0.0.1:0' -PassThru -WindowStyle Hidden -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    for ($i=0; $i -lt 60; $i++) {
        if ($server.HasExited) { throw "Server exited. See $log.err" }
        $output = Get-Content $log -Raw
        if ($output -match 'Now listening on: (http://127\.0\.0\.1:\d+)') { $base = $Matches[1]; break }
        Start-Sleep -Milliseconds 250
    }
    if (!$base -or (Invoke-RestMethod "$base/health").provider -ne 'Demo') { throw 'Expected isolated Demo server' }
    $body = '{"origin":{"lat":25.0458,"lng":121.5173},"destination":{"lat":25.0339,"lng":121.5645}}'
    for ($i=0; $i -lt 10; $i++) {
        $board = Invoke-RestMethod "$base/api/v1/bus/Taipei/307"
        $plans = Invoke-RestMethod "$base/api/v1/journey/realtime-board" -Method Post -Body $body -ContentType 'application/json'
        if (!$board.stops -or !$plans.candidates) { throw 'Missing offline results' }
    }
    $audit = (Invoke-RestMethod "$base/health").outbound
    $audit | ConvertTo-Json -Compress
    if ($audit.data -ne 0 -or $audit.tokens -ne 0 -or $audit.unexpected -ne 0) { throw 'Unexpected outbound traffic' }
    Write-Host 'PASS 20 Demo requests without TDX'
} finally {
    if ($server -and !$server.HasExited) { Stop-Process -InputObject $server }
    foreach ($key in $previous.Keys) { [Environment]::SetEnvironmentVariable($key, $previous[$key], 'Process') }
    Pop-Location
}
