# Sample cumulative counters from the isolated Replay package only.
param(
    [Parameter(Mandatory)][string[]]$Device,
    [ValidateRange(1,1440)][int]$Minutes=1440,
    [Parameter(Mandatory)][string]$Report,
    [string]$Adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
)
$ErrorActionPreference = 'Stop'
if (($Device | Where-Object { $_ -notmatch '^emulator-\d+$' }) -or
    ($Device | Sort-Object -Unique).Count -ne $Device.Count -or (Test-Path -LiteralPath $Report)) {
    throw 'Use a dedicated emulator and a new report path.'
}
$package = 'tw.greenway.greenway.dev'
$start = [DateTimeOffset]::UtcNow
$last = $start
$processes = @{}
foreach ($serial in $Device) {
    $processes[$serial] = (& $Adb -s $serial shell pidof $package).Trim()
    if ($processes[$serial] -notmatch '^\d+$') { throw 'Expected a running developer build' }
}
function Write-Observation($state, $counters) {
    [ordered]@{ time=[DateTimeOffset]::UtcNow.ToString('o'); device=$serial; process=$processId
        state=$state; audit=$counters } | ConvertTo-Json -Depth 5 -Compress |
        Add-Content -LiteralPath $Report -Encoding utf8
}
$previousStamp = @{}
try {
    while ($true) {
        $samples = @{}
        foreach ($serial in $Device) {
            $processId = $processes[$serial]
            if ((& $Adb -s $serial shell pidof $package).Trim() -ne $processId) { throw 'Replay process changed' }
            # Retry a delayed local log read within the existing four-minute gap limit.
            for ($attempt=0; $attempt -lt 4; $attempt++) {
                $line = & $Adb -s $serial logcat -d --pid=$processId -v epoch flutter:I '*:S' |
                    Where-Object { $_ -match 'StandbyAudit replay ' } | Select-Object -Last 1
                if ($line -match '^\s*([0-9.]+).*?StandbyAudit replay (\{.*\})$' -and $Matches[1] -ne $previousStamp[$serial]) {
                    $stamp=$Matches[1]
                    $payload=$Matches[2]
                    break
                }
                Start-Sleep -Seconds 20
            }
            if ($attempt -ge 4) { throw 'Missing Replay heartbeat' }
            $audit=$payload | ConvertFrom-Json
            if ($audit.data -ne 0 -or $audit.tokens -ne 0 -or $audit.unexpected -ne 0) {
                Write-Observation 'unexpected-connection' $audit
                throw 'Outbound attempt detected'
            }
            $now = [DateTimeOffset]::UtcNow
            if (($now-$last).TotalMinutes -gt 4 -or $stamp -eq $previousStamp[$serial]) { throw 'Monitoring gap or missing heartbeat' }
            $previousStamp[$serial]=$stamp
            $samples[$serial]=$audit
        }
        $last=$now
        $done = ($now-$start).TotalMinutes -ge $Minutes
        foreach ($serial in $Device) {
            $processId = $processes[$serial]
            if ($done) { Write-Observation 'pass' $samples[$serial] }
            else { Write-Observation 'monitoring' $samples[$serial] }
        }
        if ($done) { break }
        Start-Sleep -Seconds 120
    }
} catch {
    Write-Observation 'incomplete' $null
    throw
}
