# MSI RGB power switch: turn all lights off / on (remembers state) / toggle / status.
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File msi-rgb-power.ps1 off|on|toggle|status
param(
    [Parameter(Position = 0)]
    [ValidateSet('on', 'off', 'toggle', 'status')]
    [string]$Action = 'status'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$base = 'http://127.0.0.1:52700'
$serverScript = Join-Path $root 'msi-rgb-server.ps1'
$powerBackup = Join-Path $root 'out\power-backup.json'
$logPath = Join-Path $root 'out\power.log'
$mchoseBridge = Join-Path $root 'mchose\mchose_bridge.py'
$pyPath = $null
foreach ($cand in @($env:MCHOSE_PYTHON, (Join-Path $root 'runtime\python\python.exe'), 'D:\Python_venv\mchose\Scripts\python.exe')) {
    if ($cand -and (Test-Path -LiteralPath $cand)) { $pyPath = $cand; break }
}
if (-not $pyPath) { $pyPath = Join-Path $root 'runtime\python\python.exe' }

function Invoke-MchoseBridge([string]$act) {
    try {
        if ((Test-Path -LiteralPath $pyPath) -and (Test-Path -LiteralPath $mchoseBridge)) {
            & $pyPath $mchoseBridge $act 2>$null | Out-Null
        }
    } catch { }
}

function Write-Log([string]$m) {
    try {
        $dir = Split-Path -Parent $logPath
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        Add-Content -LiteralPath $logPath -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' ' + $m) -Encoding UTF8
    } catch { }
}

function Test-Server {
    try {
        $r = Invoke-RestMethod -Uri ($base + '/api/ping') -TimeoutSec 2
        return ($r.ok -eq $true)
    } catch { return $false }
}

function Ensure-Server {
    if (Test-Server) { return $true }
    try {
        Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
            '-File', ('"' + $serverScript + '"'), '-NoBrowser'
        ) | Out-Null
    } catch { }
    for ($i = 0; $i -lt 60; $i++) {
        Start-Sleep -Milliseconds 500
        if (Test-Server) { return $true }
    }
    return $false
}

function Get-State {
    $r = Invoke-RestMethod -Uri ($base + '/api/state') -TimeoutSec 30
    if (-not $r.ok) { throw 'state request failed' }
    return $r
}

function Invoke-Api([string]$path, $body) {
    $json = $body | ConvertTo-Json -Depth 5 -Compress
    return Invoke-RestMethod -Method Post -Uri ($base + $path) -ContentType 'application/json' -Body $json -TimeoutSec 60
}

function Turn-Off {
    $state = Get-State
    $zones = @($state.zones)
    $lit = @($zones | Where-Object { $_.style -ne 'Off' })
    $mOff = $true
    if ($state.kb -and $state.kb.available) {
        $kbOff = ([int]$state.kb.effect -eq 17) -and ((([int]$state.kb.r) + ([int]$state.kb.g) + ([int]$state.kb.b)) -eq 0)
        if (-not $kbOff) { $mOff = $false }
    }
    if ($state.k20 -and $state.k20.available) {
        if ([int]$state.k20.mode -ne 0) { $mOff = $false }
    }
    if ($lit.Count -eq 0 -and $mOff) {
        Write-Output 'Lights are already off.'
        Write-Log 'off: already off'
        return
    }
    if ($lit.Count -gt 0) {
        $save = @($zones | Select-Object name, style, r, g, b, brightness, speed)
        $dir = Split-Path -Parent $powerBackup
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $save | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $powerBackup -Encoding UTF8
    }
    Invoke-Api '/api/off' ([ordered]@{ zones = @('all') }) | Out-Null
    Write-Output 'All lights off.'
    Write-Log 'off: lights turned off, previous state saved'
}

function Turn-On {
    $null = Get-State
    $saved = $null
    if (Test-Path -LiteralPath $powerBackup) {
        try {
            $saved = Get-Content -LiteralPath $powerBackup -Encoding UTF8 -Raw | ConvertFrom-Json
            if ($saved -isnot [array]) { $saved = @($saved) }
        } catch { $saved = $null }
    }
    if ($saved -and @($saved).Count -gt 0) {
        foreach ($s in @($saved)) {
            $name = [string]$s.name
            if (-not $name) { continue }
            $body = [ordered]@{
                zones = @($name)
                style = [string]$s.style
                r = [int]$s.r; g = [int]$s.g; b = [int]$s.b
                brightness = [int]$s.brightness; speed = [int]$s.speed
            }
            Invoke-Api '/api/apply' $body | Out-Null
        }
        Write-Output 'All lights on (restored saved state).'
        Write-Log 'on: restored saved state'
    } else {
        $body = [ordered]@{ zones = @('all'); style = 'NoAnimation'; r = 232; g = 213; b = 174; brightness = 5; speed = 1 }
        Invoke-Api '/api/apply' $body | Out-Null
        Write-Output 'All lights on (default warm white).'
        Write-Log 'on: no saved state, default warm white'
    }
    Invoke-MchoseBridge 'on'
}

function Show-Status {
    $state = Get-State
    Write-Output ("Server: {0} | Device: {1}" -f $base, $state.device)
    foreach ($z in @($state.zones)) {
        $hex = ('{0:X2}{1:X2}{2:X2}' -f [int]$z.r, [int]$z.g, [int]$z.b)
        Write-Output ("  {0}: style={1} color=#{2} bright={3}/{4} speed={5}/{6}" -f $z.name, $z.style, $hex, $z.brightness, $z.maxBrightness, $z.speed, $z.maxSpeed)
    }
    if ($state.kb -and $state.kb.available) {
        $hex = ('{0:X2}{1:X2}{2:X2}' -f [int]$state.kb.r, [int]$state.kb.g, [int]$state.kb.b)
        Write-Output ("  MIX 87-III: effect={0} color=#{1} bright={2} speed={3}" -f $state.kb.effect, $hex, $state.kb.brightness, $state.kb.speed)
    }
    if ($state.k20 -and $state.k20.available) {
        $hex = ('{0:X2}{1:X2}{2:X2}' -f [int]$state.k20.r, [int]$state.k20.g, [int]$state.k20.b)
        Write-Output ("  MCHOSE K20: mode={0} color=#{1}" -f $state.k20.mode, $hex)
    }
}

try {
    if (-not (Ensure-Server)) {
        Write-Output 'ERROR: local light service is not available.'
        Write-Log 'ERROR: server unavailable'
        exit 1
    }
    switch ($Action) {
        'off' { Turn-Off }
        'on' { Turn-On }
        'toggle' {
            $state = Get-State
            $lit = @($state.zones | Where-Object { $_.style -ne 'Off' })
            if ($lit.Count -eq 0) { Turn-On } else { Turn-Off }
        }
        default { Show-Status }
    }
    exit 0
} catch {
    Write-Output ('ERROR: ' + $_.Exception.Message)
    Write-Log ('ERROR: ' + $_.Exception.Message)
    exit 1
}
