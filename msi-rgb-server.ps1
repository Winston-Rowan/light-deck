# MSI Mystic Light local web controller (self-elevating HTTP server, ASCII-only)
param(
    [int]$Port = 52700,
    [switch]$NoBrowser
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$webIndex = Join-Path $root 'web\index.html'
$backupPath = Join-Path $root 'out\state-backup.json'
$logPath = Join-Path $root 'out\server.log'
$dllPath = Join-Path $root 'bin\MysticLight_SDK_x64.dll'
$mchoseBridge = Join-Path $root 'mchose\mchose_bridge.py'
$pyPath = $null
foreach ($cand in @($env:MCHOSE_PYTHON, (Join-Path $root 'runtime\python\python.exe'), 'D:\Python_venv\mchose\Scripts\python.exe')) {
    if ($cand -and (Test-Path -LiteralPath $cand)) { $pyPath = $cand; break }
}
if (-not $pyPath) { $pyPath = Join-Path $root 'runtime\python\python.exe' }
$script:mchoseReady = (Test-Path -LiteralPath $pyPath) -and (Test-Path -LiteralPath $mchoseBridge)
$autoOffTaskName = 'MSI RGB Off 2200'
$startupDir = [Environment]::GetFolderPath('Startup')
$startupLnk = Join-Path $startupDir ('MSI RGB ' + [char]0x5F00 + [char]0x673A + [char]0x6062 + [char]0x590D + '.lnk')

function Write-Log([string]$msg) {
    try {
        $dir = Split-Path -Parent $logPath
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        Add-Content -LiteralPath $logPath -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' ' + $msg) -Encoding UTF8
    } catch { }
}

function Invoke-Mchose([string[]]$BridgeArgs) {
    if (-not $script:mchoseReady) { throw 'MCHOSE runtime not available.' }
    $out = & $pyPath $mchoseBridge @BridgeArgs 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $out) { throw ('MCHOSE bridge failed: ' + (($out -join ' ') -replace '\s+', ' ')) }
    $obj = (($out -join "`n").Trim()) | ConvertFrom-Json
    if ($obj.ok -eq $false) { throw ([string]$obj.error) }
    return $obj
}

function Get-MchoseState {
    if (-not $script:mchoseReady) {
        return [ordered]@{
            kb = [ordered]@{ available = $false; error = 'missing python/hidapi runtime' }
            k20 = [ordered]@{ available = $false; error = 'missing python/hidapi runtime' }
        }
    }
    try {
        $m = Invoke-Mchose @('state')
        return [ordered]@{ kb = $m.kb; k20 = $m.k20 }
    } catch {
        $err = $_.Exception.Message
        return [ordered]@{
            kb = [ordered]@{ available = $false; error = $err }
            k20 = [ordered]@{ available = $false; error = $err }
        }
    }
}

function Get-AutomationState {
    $autoOff = [ordered]@{ enabled = $false; time = '22:00' }
    try {
        $task = Get-ScheduledTask -TaskName $autoOffTaskName -ErrorAction Stop
        $autoOff.enabled = ($task.State -ne 'Disabled')
        $trig = @($task.Triggers) | Select-Object -First 1
        if ($trig -and $trig.StartBoundary) {
            try {
                $dt = [datetime]::Parse($trig.StartBoundary)
                $autoOff.time = $dt.ToString('HH:mm')
            } catch { }
        }
    } catch { }
    return [ordered]@{
        ok = $true
        autoOff = $autoOff
        startupRestore = [ordered]@{ enabled = (Test-Path -LiteralPath $startupLnk) }
    }
}

function Set-AutomationState($data) {
    if ($null -ne $data.autoOff) {
        $enabled = [bool]$data.autoOff.enabled
        $time = if ($data.autoOff.time) { [string]$data.autoOff.time } else { '22:00' }
        if ($time -notmatch '^([01]?\d|2[0-3]):[0-5]\d$') { throw ("Invalid time '" + $time + "' (HH:mm expected).") }
        $parts = $time.Split(':')
        $timeStr = ('{0:D2}:{1:D2}' -f [int]$parts[0], [int]$parts[1])
        if ($enabled) {
            $at = [datetime]::ParseExact($timeStr, 'HH:mm', [System.Globalization.CultureInfo]::InvariantCulture)
            $trigger = New-ScheduledTaskTrigger -Daily -At $at
            $vbs = Join-Path $root 'scripts\power-off.vbs'
            $wscript = Join-Path $env:SystemRoot 'System32\wscript.exe'
            $action = New-ScheduledTaskAction -Execute $wscript -Argument ('//nologo "' + $vbs + '"') -WorkingDirectory $root
            $user = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
            $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
            $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
            Register-ScheduledTask -TaskName $autoOffTaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
            Write-Log ("automation: auto-off enabled at " + $timeStr)
        } else {
            try { Unregister-ScheduledTask -TaskName $autoOffTaskName -Confirm:$false -ErrorAction Stop } catch { }
            Write-Log 'automation: auto-off disabled'
        }
    }
    if ($null -ne $data.startupRestore) {
        $enabled = [bool]$data.startupRestore.enabled
        if ($enabled) {
            $wscript = Join-Path $env:SystemRoot 'System32\wscript.exe'
            $vbs = Join-Path $root 'scripts\startup-on.vbs'
            $ws = New-Object -ComObject WScript.Shell
            $sc = $ws.CreateShortcut($startupLnk)
            $sc.TargetPath = $wscript
            $sc.Arguments = '//nologo "' + $vbs + '"'
            $sc.WorkingDirectory = $root
            $sc.IconLocation = (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') + ',0'
            $sc.Description = 'MSI RGB startup restore'
            $sc.WindowStyle = 7
            $sc.Save()
            Write-Log 'automation: startup restore enabled'
        } else {
            if (Test-Path -LiteralPath $startupLnk) { Remove-Item -LiteralPath $startupLnk -Force }
            Write-Log 'automation: startup restore disabled'
        }
    }
    return Get-AutomationState
}

function Open-Browser([string]$target) {
    $candidates = @(
        (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'),
        (Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe')
    )
    $edge = $null
    foreach ($c in $candidates) { if ($c -and (Test-Path -LiteralPath $c)) { $edge = $c; break } }
    try {
        if ($edge) {
            # Default window size: 1879x1171 (fits the full control deck), clamped to the desktop, centered.
            $w = 1879; $h = 1171; $x = $null; $y = $null
            try {
                Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
                $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
                if ($wa.Width -gt 0 -and $wa.Height -gt 0) {
                    $maxW = [Math]::Max(800, $wa.Width - 80)
                    $maxH = [Math]::Max(600, $wa.Height - 80)
                    if ($w -gt $maxW) { $h = [int][Math]::Round($h * $maxW / $w); $w = $maxW }
                    if ($h -gt $maxH) { $w = [int][Math]::Round($w * $maxH / $h); $h = $maxH }
                    $x = $wa.Left + [int](($wa.Width - $w) / 2)
                    $y = $wa.Top + [int](($wa.Height - $h) / 2)
                }
            } catch { }
            # Dedicated Edge profile so --window-size/--window-position are honored on every launch
            # (the user's default Edge profile restores its remembered window bounds instead).
            $profileDir = Join-Path $root 'out\edge-profile'
            $edgeArgs = @("--app=$target", "--window-size=$w,$h", "--user-data-dir=$profileDir", '--no-first-run', '--no-default-browser-check')
            if ($null -ne $x -and $null -ne $y) { $edgeArgs += "--window-position=$x,$y" }
            Start-Process -FilePath $edge -ArgumentList $edgeArgs | Out-Null
            # Edge may reuse an existing app window and ignore --window-size; enforce the default size asynchronously.
            $fit = Join-Path $root 'scripts\fit-lighting-window.ps1'
            if (Test-Path -LiteralPath $fit) {
                Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @(
                    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
                    '-File', ('"' + $fit + '"')
                ) | Out-Null
            }
        } else {
            Start-Process $target | Out-Null
        }
    } catch { Write-Log ("Open-Browser failed: " + $_.Exception.Message) }
}

# --- Elevation ---
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    try {
        $vbs = Join-Path $root 'scripts\elevate-server.vbs'
        $vbsArgs = @('//nologo', ('"' + $vbs + '"'), [string]$Port)
        if ($NoBrowser) { $vbsArgs += '1' }
        Start-Process -FilePath 'wscript.exe' -WindowStyle Hidden -ArgumentList $vbsArgs | Out-Null
    } catch { Write-Log ("Elevation failed: " + $_.Exception.Message) }
    exit
}

if (-not (Test-Path -LiteralPath $dllPath)) { Write-Log "SDK DLL missing: $dllPath"; exit 1 }
if (-not (Test-Path -LiteralPath $webIndex)) { Write-Log "web/index.html missing"; exit 1 }

# --- SDK wrapper ---
if (-not ('MlSrv' -as [type])) {
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class MlSrv {
  private const string Lib = @"$dllPath";
  [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
  public static extern int MLAPI_Initialize();
  [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
  public static extern int MLAPI_GetErrorMessage(int code, [MarshalAs(UnmanagedType.BStr)] out string desc);
  [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
  public static extern int MLAPI_GetDeviceInfo(ref IntPtr pDevType, ref IntPtr pLedCount);
  [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
  public static extern int MLAPI_GetLedInfo([MarshalAs(UnmanagedType.BStr)] string type, uint index,
      [MarshalAs(UnmanagedType.BStr)] out string name, ref IntPtr pLedStyles);
  [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
  public static extern int MLAPI_GetLedColor([MarshalAs(UnmanagedType.BStr)] string type, uint index,
      out uint r, out uint g, out uint b);
  [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
  public static extern int MLAPI_GetLedStyle([MarshalAs(UnmanagedType.BStr)] string type, uint index,
      [MarshalAs(UnmanagedType.BStr)] out string style);
  [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
  public static extern int MLAPI_GetLedMaxBright([MarshalAs(UnmanagedType.BStr)] string type, uint index, out uint level);
  [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
  public static extern int MLAPI_GetLedBright([MarshalAs(UnmanagedType.BStr)] string type, uint index, out uint level);
  [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
  public static extern int MLAPI_GetLedMaxSpeed([MarshalAs(UnmanagedType.BStr)] string type, uint index, out uint level);
  [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
  public static extern int MLAPI_GetLedSpeed([MarshalAs(UnmanagedType.BStr)] string type, uint index, out uint level);
  [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
  public static extern int MLAPI_SetLedStyle([MarshalAs(UnmanagedType.BStr)] string type, uint index,
      [MarshalAs(UnmanagedType.BStr)] string style);
  [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
  public static extern int MLAPI_SetLedColor([MarshalAs(UnmanagedType.BStr)] string type, uint index,
      uint r, uint g, uint b);
  [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
  public static extern int MLAPI_SetLedBright([MarshalAs(UnmanagedType.BStr)] string type, uint index, uint level);
  [DllImport(Lib, CallingConvention = CallingConvention.Cdecl)]
  public static extern int MLAPI_SetLedSpeed([MarshalAs(UnmanagedType.BStr)] string type, uint index, uint level);

  [DllImport("oleaut32.dll")] static extern int SafeArrayGetLBound(IntPtr psa, uint dim, out int lb);
  [DllImport("oleaut32.dll")] static extern int SafeArrayGetUBound(IntPtr psa, uint dim, out int ub);
  [DllImport("oleaut32.dll")] static extern int SafeArrayGetElement(IntPtr psa, ref int idx, out IntPtr val);
  [DllImport("oleaut32.dll")] static extern void SysFreeString(IntPtr bstr);

  public static string Err(int code) {
    string d = null;
    try { MLAPI_GetErrorMessage(code, out d); } catch { }
    return code + (d != null ? " (" + d + ")" : "");
  }
  public static string[] BstrArray(IntPtr psa) {
    if (psa == IntPtr.Zero) return new string[0];
    int lb, ub;
    SafeArrayGetLBound(psa, 1, out lb);
    SafeArrayGetUBound(psa, 1, out ub);
    var res = new string[ub - lb + 1];
    for (int i = lb; i <= ub; i++) {
      int idx = i; IntPtr v;
      if (SafeArrayGetElement(psa, ref idx, out v) == 0 && v != IntPtr.Zero) {
        res[i - lb] = Marshal.PtrToStringBSTR(v);
        SysFreeString(v);
      }
    }
    return res;
  }
}
"@
}

function Init-Sdk {
    $st = [MlSrv]::MLAPI_Initialize()
    if ($st -ne 0) { throw ("MLAPI_Initialize failed: " + [MlSrv]::Err($st)) }
}

function Get-Devices {
    $dev = [IntPtr]::Zero
    $cnt = [IntPtr]::Zero
    $st = [MlSrv]::MLAPI_GetDeviceInfo([ref]$dev, [ref]$cnt)
    if ($st -ne 0) { throw ("MLAPI_GetDeviceInfo failed: " + [MlSrv]::Err($st)) }
    $types = [MlSrv]::BstrArray($dev)
    $counts = [MlSrv]::BstrArray($cnt)
    $list = @()
    for ($i = 0; $i -lt $types.Length; $i++) {
        $n = 0
        [void][int]::TryParse($counts[$i], [ref]$n)
        $list += [pscustomobject]@{ Type = $types[$i]; LedCount = $n }
    }
    return $list
}

function Get-LedState([string]$type, [uint32]$idx) {
    $name = $null
    $stylesPtr = [IntPtr]::Zero
    $sInfo = [MlSrv]::MLAPI_GetLedInfo($type, $idx, [ref]$name, [ref]$stylesPtr)
    $styles = @()
    if ($sInfo -eq 0) { $styles = @([MlSrv]::BstrArray($stylesPtr)) }
    $style = $null
    [void][MlSrv]::MLAPI_GetLedStyle($type, $idx, [ref]$style)
    $r = 0; $g = 0; $b = 0
    [void][MlSrv]::MLAPI_GetLedColor($type, $idx, [ref]$r, [ref]$g, [ref]$b)
    $bright = 0; $maxBright = 0; $speed = 0; $maxSpeed = 0
    [void][MlSrv]::MLAPI_GetLedBright($type, $idx, [ref]$bright)
    [void][MlSrv]::MLAPI_GetLedMaxBright($type, $idx, [ref]$maxBright)
    [void][MlSrv]::MLAPI_GetLedSpeed($type, $idx, [ref]$speed)
    [void][MlSrv]::MLAPI_GetLedMaxSpeed($type, $idx, [ref]$maxSpeed)
    if ($maxBright -lt 1) { $maxBright = 5 }
    if ($maxSpeed -lt 1) { $maxSpeed = 3 }
    return [pscustomobject]@{
        Device = $type; Index = [int]$idx; Led = $name; Style = $style
        R = [int]$r; G = [int]$g; B = [int]$b
        Brightness = [int]$bright; MaxBrightness = [int]$maxBright
        Speed = [int]$speed; MaxSpeed = [int]$maxSpeed
        Styles = $styles
    }
}

$script:ledCache = @()

function Get-LedList {
    if ($script:ledCache.Count -gt 0) { return $script:ledCache }
    $all = @()
    foreach ($d in Get-Devices) {
        for ($j = 0; $j -lt $d.LedCount; $j++) {
            $s = Get-LedState $d.Type ([uint32]$j)
            $all += [pscustomobject]@{
                Device = $s.Device; Index = $s.Index; Name = $s.Led; Styles = $s.Styles
                MaxBrightness = $s.MaxBrightness; MaxSpeed = $s.MaxSpeed
            }
        }
    }
    $script:ledCache = $all
    return $all
}

function Get-AllStates {
    $out = @()
    foreach ($led in (Get-LedList)) {
        $style = $null
        [void][MlSrv]::MLAPI_GetLedStyle($led.Device, [uint32]$led.Index, [ref]$style)
        $r = 0; $g = 0; $b = 0
        [void][MlSrv]::MLAPI_GetLedColor($led.Device, [uint32]$led.Index, [ref]$r, [ref]$g, [ref]$b)
        $bright = 0; $speed = 0
        [void][MlSrv]::MLAPI_GetLedBright($led.Device, [uint32]$led.Index, [ref]$bright)
        [void][MlSrv]::MLAPI_GetLedSpeed($led.Device, [uint32]$led.Index, [ref]$speed)
        $out += [pscustomobject]@{
            Device = $led.Device; Index = $led.Index; Led = $led.Name; Style = $style
            R = [int]$r; G = [int]$g; B = [int]$b
            Brightness = [int]$bright; MaxBrightness = $led.MaxBrightness
            Speed = [int]$speed; MaxSpeed = $led.MaxSpeed
            Styles = $led.Styles
        }
    }
    return $out
}

function Save-Backup {
    $states = @(Get-AllStates | Select-Object Device, Index, Led, Style, R, G, B, Brightness, Speed)
    $dir = Split-Path -Parent $backupPath
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $states | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $backupPath -Encoding UTF8
}

function Set-StyleChecked([string]$type, [uint32]$idx, [string]$style, [string[]]$supported) {
    $match = @($supported | Where-Object { $_ -ieq $style })
    if ($match.Count -eq 0) { throw ("Unsupported style '$style'") }
    $st = [MlSrv]::MLAPI_SetLedStyle($type, $idx, $match[0])
    if ($st -ne 0) { throw ("SetLedStyle failed: " + [MlSrv]::Err($st)) }
}

function Apply-One($led, [string]$style, [uint32]$r, [uint32]$g, [uint32]$b, [uint32]$bright, [uint32]$speed) {
    Set-StyleChecked $led.Device ([uint32]$led.Index) $style $led.Styles
    if ($style -ieq 'Off') { return }
    # -103 means the selected style does not accept this setting (e.g. ColorRing rejects color); skip it.
    $st = [MlSrv]::MLAPI_SetLedColor($led.Device, [uint32]$led.Index, $r, $g, $b)
    if ($st -ne 0 -and $st -ne -103) { throw ("SetLedColor failed: " + [MlSrv]::Err($st)) }
    $st = [MlSrv]::MLAPI_SetLedBright($led.Device, [uint32]$led.Index, $bright)
    if ($st -ne 0 -and $st -ne -103) { throw ("SetLedBright failed: " + [MlSrv]::Err($st)) }
    $st = [MlSrv]::MLAPI_SetLedSpeed($led.Device, [uint32]$led.Index, $speed)
    if ($st -ne 0 -and $st -ne -103) { throw ("SetLedSpeed failed: " + [MlSrv]::Err($st)) }
}

function Get-StatePayload {
    param([switch]$IncludeMchose)
    $leds = @(Get-LedList)
    $device = if ($leds.Count -gt 0) { $leds[0].Device } else { 'MSI_MB' }
    $zones = @()
    foreach ($s in (Get-AllStates)) {
        $zones += [ordered]@{
            name = $s.Led; index = $s.Index; style = $s.Style; styles = @($s.Styles)
            r = $s.R; g = $s.G; b = $s.B
            brightness = $s.Brightness; maxBrightness = $s.MaxBrightness
            speed = $s.Speed; maxSpeed = $s.MaxSpeed
        }
    }
    $payload = [ordered]@{ ok = $true; device = $device; zones = $zones }
    if ($IncludeMchose) {
        $m = Get-MchoseState
        $payload['kb'] = $m.kb
        $payload['k20'] = $m.k20
    }
    return $payload
}

function Resolve-TargetLeds($zonesInput) {
    $leds = @(Get-LedList)
    $names = @($zonesInput)
    if ($names -contains 'all') { return $leds }
    $targets = @($leds | Where-Object { $names -contains $_.Name })
    if ($targets.Count -eq 0) { throw 'No matching zones.' }
    return $targets
}

function Read-Body($req) {
    $reader = New-Object System.IO.StreamReader($req.InputStream, [System.Text.Encoding]::UTF8)
    try { return $reader.ReadToEnd() } finally { $reader.Close() }
}

function Send-Json($res, $obj, [int]$status = 200) {
    $json = $obj | ConvertTo-Json -Depth 8 -Compress
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    $res.StatusCode = $status
    $res.ContentType = 'application/json; charset=utf-8'
    $res.Headers['Cache-Control'] = 'no-store'
    $res.ContentLength64 = $bytes.Length
    $res.OutputStream.Write($bytes, 0, $bytes.Length)
    $res.Close()
}

# --- Start HTTP listener ---
$url = "http://127.0.0.1:$Port/"
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add($url)
try {
    $listener.Start()
} catch {
    $already = $false
    try {
        $r = Invoke-WebRequest -Uri ($url + 'api/ping') -UseBasicParsing -TimeoutSec 2
        if ($r.StatusCode -eq 200) { $already = $true }
    } catch { }
    if ($already) {
        Write-Log 'Server already running; opening browser.'
        if (-not $NoBrowser) { Open-Browser $url }
        exit 0
    }
    Write-Log ("Failed to start listener: " + $_.Exception.Message)
    exit 1
}

try {
    Init-Sdk
    [void](Get-LedList)
    $zoneNames = (@($script:ledCache | ForEach-Object { $_.Name }) -join ',')
    Write-Log ("SDK ready, zones: " + $zoneNames)
} catch {
    Write-Log ("SDK init failed: " + $_.Exception.Message)
}
Write-Log ("Server started at " + $url)
if (-not $NoBrowser) { Open-Browser $url }

$stop = $false
$script:backupTaken = $false
try {
    while ($listener.IsListening -and -not $stop) {
        $ctx = $null
        try { $ctx = $listener.GetContext() } catch { break }
        $req = $ctx.Request
        $res = $ctx.Response
        $path = $req.Url.AbsolutePath
        $method = $req.HttpMethod
        try {
            if ($method -eq 'GET' -and ($path -eq '/' -or $path -eq '/index.html')) {
                $bytes = [System.IO.File]::ReadAllBytes($webIndex)
                $res.StatusCode = 200
                $res.ContentType = 'text/html; charset=utf-8'
                $res.Headers['Cache-Control'] = 'no-store'
                $res.ContentLength64 = $bytes.Length
                $res.OutputStream.Write($bytes, 0, $bytes.Length)
                $res.Close()
            }
            elseif ($method -eq 'GET' -and ($path -eq '/favicon.ico' -or $path -eq '/logo.svg' -or $path -eq '/logo.png')) {
                $fileMap = @{
                    '/favicon.ico' = @((Join-Path $root 'assets\logo.ico'), 'image/x-icon')
                    '/logo.svg' = @((Join-Path $root 'assets\logo.svg'), 'image/svg+xml')
                    '/logo.png' = @((Join-Path $root 'assets\logo.png'), 'image/png')
                }
                $entry = $fileMap[$path]
                if ($entry -and (Test-Path -LiteralPath $entry[0])) {
                    $bytes = [System.IO.File]::ReadAllBytes($entry[0])
                    $res.StatusCode = 200
                    $res.ContentType = $entry[1]
                    $res.Headers['Cache-Control'] = 'no-cache'
                    $res.ContentLength64 = $bytes.Length
                    $res.OutputStream.Write($bytes, 0, $bytes.Length)
                    $res.Close()
                } else {
                    Send-Json $res ([ordered]@{ ok = $false; error = 'Not found' }) 404
                }
            }
            elseif ($method -eq 'GET' -and $path -eq '/api/ping') {
                Send-Json $res ([ordered]@{ ok = $true; app = 'msi-rgb' })
            }
            elseif ($method -eq 'GET' -and $path -eq '/api/state') {
                Send-Json $res (Get-StatePayload -IncludeMchose)
            }
            elseif ($method -eq 'POST' -and $path -eq '/api/apply') {
                $data = (Read-Body $req) | ConvertFrom-Json
                $targets = @(Resolve-TargetLeds @($data.zones))
                if (-not $script:backupTaken) { Save-Backup; $script:backupTaken = $true }
                $style = if ($data.style) { [string]$data.style } else { 'NoAnimation' }
                $r = if ($null -ne $data.r) { [uint32]$data.r } else { 0 }
                $g = if ($null -ne $data.g) { [uint32]$data.g } else { 0 }
                $b = if ($null -ne $data.b) { [uint32]$data.b } else { 0 }
                $bright = if ($null -ne $data.brightness) { [uint32]$data.brightness } else { 5 }
                $speed = if ($null -ne $data.speed) { [uint32]$data.speed } else { 1 }
                foreach ($led in $targets) { Apply-One $led $style $r $g $b $bright $speed }
                $payload = Get-StatePayload
                $payload['message'] = 'Applied'
                Send-Json $res $payload
            }
            elseif ($method -eq 'POST' -and $path -eq '/api/off') {
                $data = (Read-Body $req) | ConvertFrom-Json
                $targets = @(Resolve-TargetLeds @($data.zones))
                if (-not $script:backupTaken) { Save-Backup; $script:backupTaken = $true }
                foreach ($led in $targets) { Set-StyleChecked $led.Device ([uint32]$led.Index) 'Off' $led.Styles }
                try { if ($script:mchoseReady) { [void](Invoke-Mchose @('off')) } } catch { Write-Log ("MCHOSE off failed: " + $_.Exception.Message) }
                $payload = Get-StatePayload -IncludeMchose
                $payload['message'] = 'Off'
                Send-Json $res $payload
            }
            elseif ($method -eq 'POST' -and $path -eq '/api/restore') {
                if (-not (Test-Path -LiteralPath $backupPath)) { throw 'No backup file found.' }
                $states = Get-Content -LiteralPath $backupPath -Encoding UTF8 -Raw | ConvertFrom-Json
                if ($states -isnot [array]) { $states = @($states) }
                $leds = @(Get-LedList)
                foreach ($s in $states) {
                    $match = $leds | Where-Object { $_.Device -eq $s.Device -and $_.Index -eq [int]$s.Index } | Select-Object -First 1
                    if ($match) {
                        Apply-One $match ([string]$s.Style) ([uint32]$s.R) ([uint32]$s.G) ([uint32]$s.B) ([uint32]$s.Brightness) ([uint32]$s.Speed)
                    }
                }
                try { if ($script:mchoseReady) { [void](Invoke-Mchose @('on')) } } catch { Write-Log ("MCHOSE on failed: " + $_.Exception.Message) }
                $script:backupTaken = $false
                $payload = Get-StatePayload -IncludeMchose
                $payload['message'] = 'Restored'
                Send-Json $res $payload
            }
            elseif ($method -eq 'POST' -and $path -eq '/api/mchose/kb') {
                $data = (Read-Body $req) | ConvertFrom-Json
                $effect = if ($null -ne $data.effect) { [int]$data.effect } else { 3 }
                $r = if ($null -ne $data.r) { [int]$data.r } else { 0 }
                $g = if ($null -ne $data.g) { [int]$data.g } else { 0 }
                $b = if ($null -ne $data.b) { [int]$data.b } else { 0 }
                $bright = if ($null -ne $data.brightness) { [int]$data.brightness } else { 100 }
                $speed = if ($null -ne $data.speed) { [int]$data.speed } else { 2 }
                $resKb = Invoke-Mchose @('kb-set', [string]$effect, [string]$r, [string]$g, [string]$b, [string]$bright, [string]$speed)
                Send-Json $res ([ordered]@{ ok = $true; message = 'Applied'; kb = $resKb.kb })
            }
            elseif ($method -eq 'POST' -and $path -eq '/api/mchose/k20') {
                $data = (Read-Body $req) | ConvertFrom-Json
                $mode = if ($null -ne $data.mode) { [int]$data.mode } else { 4 }
                $r = if ($null -ne $data.r) { [int]$data.r } else { 0 }
                $g = if ($null -ne $data.g) { [int]$data.g } else { 0 }
                $b = if ($null -ne $data.b) { [int]$data.b } else { 0 }
                $bright = if ($null -ne $data.brightness) { [int]$data.brightness } else { 100 }
                $cycle = if ($null -ne $data.cycle) { [int]$data.cycle } else { 2 }
                $resK20 = Invoke-Mchose @('k20-apply', [string]$mode, [string]$r, [string]$g, [string]$b, [string]$bright, [string]$cycle)
                Send-Json $res ([ordered]@{ ok = $true; message = 'Applied'; k20 = $resK20.k20 })
            }
            elseif ($method -eq 'GET' -and $path -eq '/api/automation') {
                Send-Json $res (Get-AutomationState)
            }
            elseif ($method -eq 'POST' -and $path -eq '/api/automation') {
                $data = (Read-Body $req) | ConvertFrom-Json
                Send-Json $res (Set-AutomationState $data)
            }
            elseif ($method -eq 'POST' -and $path -eq '/api/shutdown') {
                Send-Json $res ([ordered]@{ ok = $true })
                $stop = $true
            }
            else {
                Send-Json $res ([ordered]@{ ok = $false; error = 'Not found' }) 404
            }
        } catch {
            Write-Log ("ERR $method $path : " + $_.Exception.Message)
            try { Send-Json $res ([ordered]@{ ok = $false; error = $_.Exception.Message }) 500 } catch { }
        }
    }
} finally {
    try { $listener.Close() } catch { }
    Write-Log 'Server stopped.'
}
