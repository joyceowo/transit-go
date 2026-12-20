[CmdletBinding()]
param(
    [switch]$CheckOnly,
    [switch]$Tdx,
    [switch]$Demo,
    [switch]$ImportStops,
    [switch]$ConfigOnly
)
$ErrorActionPreference = 'Stop'
if ($ImportStops -and !$Tdx) { throw 'Station import requires -Tdx.' }
if ($Demo -and ($Tdx -or $ImportStops)) { throw 'Demo cannot be combined with Tdx or ImportStops.' }
Push-Location (Split-Path $PSScriptRoot -Parent)
$previous = @{}
foreach ($name in 'Path','ConnectionStrings__Postgres','ConnectionStrings__Redis','Provider','RefreshEnabled') {
    $previous[$name] = [Environment]::GetEnvironmentVariable($name,'Process')
}
function Confirm-Exit([string]$step) {
    if ($LASTEXITCODE -ne 0) { throw "$step failed (exit $LASTEXITCODE)" }
}
try {
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
        $env:Path = "$env:LOCALAPPDATA\Programs\DockerDesktop\resources\bin;$env:Path"
    }
    if (-not (Test-Path -LiteralPath .env)) {
        $bytes = [byte[]]::new(24)
        $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
        try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
        $secret = [BitConverter]::ToString($bytes).Replace('-','')
        Set-Content -LiteralPath .env -Value "POSTGRES_PASSWORD=$secret" -Encoding ascii -NoNewline
    }
    $line = @(Get-Content -LiteralPath .env | Where-Object { $_ -match '^POSTGRES_PASSWORD=' })
    if ($line.Count -ne 1 -or $line[0] -notmatch '^POSTGRES_PASSWORD=([A-Za-z0-9_-]+)$') {
        throw 'Use one POSTGRES_PASSWORD line in .env with letters, digits, hyphen or underscore.'
    }
    $secret = $Matches[1]
    docker compose config --quiet
    Confirm-Exit 'Compose configuration'
    if ($ConfigOnly) { Write-Host 'Compose configuration OK'; return }
    $context = docker context show
    Confirm-Exit 'Docker context'
    if ($context -notin @('desktop-linux','default') -or $env:DOCKER_HOST -or
        (docker context inspect $context --format '{{.Endpoints.docker.Host}}') -notlike 'npipe://*') {
        throw 'Choose a local Docker Desktop Windows named-pipe context before starting.'
    }
    docker desktop start --timeout 120
    Confirm-Exit 'Docker Desktop (restart Windows first if VirtualMachinePlatform is pending)'
    docker compose up -d --wait --wait-timeout 120
    Confirm-Exit 'PostGIS and Redis'
    Get-Content -Raw database/003_station_sync.sql | docker compose exec -T db psql -v ON_ERROR_STOP=1 -U greenway -d greenway
    Confirm-Exit 'Station sync migration'
    $env:ConnectionStrings__Postgres = "Host=127.0.0.1;Port=55432;Database=greenway;Username=greenway;Password=$secret"
    $env:ConnectionStrings__Redis = '127.0.0.1:56379,abortConnect=false'
    $env:RefreshEnabled = 'false'
    dotnet run --project backend/Transport.Checks -- --infrastructure
    Confirm-Exit 'Integration checks'
    if ($ImportStops) {
        $env:Provider = 'Tdx'
        dotnet run --project backend/Transport.Api --launch-profile http -- --Provider=Tdx --ImportStops=true
        Confirm-Exit 'TDX station import'
    }
    if (-not $CheckOnly) {
        $provider = if ($Tdx) { 'Tdx' } else { 'Demo' }
        dotnet run --project backend/Transport.Api --launch-profile http -- --Provider=$provider
        Confirm-Exit 'Transport API'
    }
} finally {
    foreach ($name in $previous.Keys) { [Environment]::SetEnvironmentVariable($name, $previous[$name], 'Process') }
    Pop-Location
}
