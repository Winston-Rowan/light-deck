# MSI Mystic Light SDK CLI wrapper (self-elevating)
# Requires MSI Center + Mystic Light module running. Elevation is mandatory:
# LEDKeeper2.exe runs elevated and the SDK talks to its window via messages.

$ErrorActionPreference = 'Stop'
$script:LogPath = $null
$allArgs = @($args)
$cliArgs = @()
for ($i = 0; $i -lt $allArgs.Count; $i++) {
    $a = [string]$allArgs[$i]
    if ($a -eq '--elevated') { continue }
    if ($a -eq '--log') { $script:LogPath = [string]$allArgs[$i + 1]; $i++; continue }
    $cliArgs += $a
}

function Say([string]$msg) {
    if ($script:LogPath) {
        Add-Content -LiteralPath $script:LogPath -Value $msg -Encoding UTF8
    } else {
        Write-Output $msg
    }
}

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
$isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
    $tmpLog = Join-Path $env:TEMP ("msi-rgb-" + [guid]::NewGuid().ToString('N') + ".log")
    $childArgs = @('--elevated', '--log', $tmpLog) + $cliArgs
    $quoted = ($childArgs | ForEach-Object { "'" + ($_ -replace "'", "''") + "'" }) -join ' '
    $cmd = "& '$PSCommandPath' $quoted"
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($cmd))
    try {
        $p = Start-Process -FilePath 'powershell.exe' -Verb RunAs -PassThru -WindowStyle Hidden `
            -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $enc
    } catch {
        Write-Output ("Elevation failed or cancelled: " + $_.Exception.Message)
        exit 1
    }
    $p.WaitForExit()
    if (Test-Path -LiteralPath $tmpLog) {
        Get-Content -LiteralPath $tmpLog -Encoding UTF8 | ForEach-Object { Write-Output $_ }
        Remove-Item -LiteralPath $tmpLog -Force -ErrorAction SilentlyContinue
    }
    exit $p.ExitCode
}

$dllPath = Join-Path $PSScriptRoot 'bin\MysticLight_SDK_x64.dll'
$backupPath = Join-Path $PSScriptRoot 'out\state-backup.json'
if (-not (Test-Path -LiteralPath $dllPath)) {
    Say "SDK DLL not found: $dllPath"
    exit 1
}

if (-not ('MLCli' -as [type])) {
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class MLCli {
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
    $st = [MLCli]::MLAPI_Initialize()
    if ($st -ne 0) { throw ("MLAPI_Initialize failed: " + [MLCli]::Err($st)) }
}

function Get-Devices {
    $dev = [IntPtr]::Zero
    $cnt = [IntPtr]::Zero
    $st = [MLCli]::MLAPI_GetDeviceInfo([ref]$dev, [ref]$cnt)
    if ($st -ne 0) { throw ("MLAPI_GetDeviceInfo failed: " + [MLCli]::Err($st)) }
    $types = [MLCli]::BstrArray($dev)
    $counts = [MLCli]::BstrArray($cnt)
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
    $sInfo = [MLCli]::MLAPI_GetLedInfo($type, $idx, [ref]$name, [ref]$stylesPtr)
    $styles = @()
    if ($sInfo -eq 0) { $styles = @([MLCli]::BstrArray($stylesPtr)) }
    $style = $null
    $sStyle = [MLCli]::MLAPI_GetLedStyle($type, $idx, [ref]$style)
    $r = 0; $g = 0; $b = 0
    $sColor = [MLCli]::MLAPI_GetLedColor($type, $idx, [ref]$r, [ref]$g, [ref]$b)
    $bright = 0; $maxBright = 0; $speed = 0; $maxSpeed = 0
    $sBright = [MLCli]::MLAPI_GetLedBright($type, $idx, [ref]$bright)
    $sMaxB = [MLCli]::MLAPI_GetLedMaxBright($type, $idx, [ref]$maxBright)
    $sSpeed = [MLCli]::MLAPI_GetLedSpeed($type, $idx, [ref]$speed)
    $sMaxS = [MLCli]::MLAPI_GetLedMaxSpeed($type, $idx, [ref]$maxSpeed)
    return [pscustomobject]@{
        Device = $type; Index = [int]$idx; Led = $name; Style = $style
        R = [int]$r; G = [int]$g; B = [int]$b
        Brightness = [int]$bright; MaxBrightness = [int]$maxBright
        Speed = [int]$speed; MaxSpeed = [int]$maxSpeed
        Styles = $styles
        Status = @{ Info = $sInfo; Style = $sStyle; Color = $sColor; Bright = $sBright; MaxBright = $sMaxB; Speed = $sSpeed; MaxSpeed = $sMaxS }
    }
}

function Get-AllStates {
    $out = @()
    foreach ($d in Get-Devices) {
        for ($j = 0; $j -lt $d.LedCount; $j++) {
            $out += Get-LedState $d.Type ([uint32]$j)
        }
    }
    return $out
}

function Resolve-Led([string]$selector) {
    $all = @()
    foreach ($d in Get-Devices) {
        for ($j = 0; $j -lt $d.LedCount; $j++) {
            $all += [pscustomobject]@{ Device = $d.Type; Index = $j; Name = (Get-LedState $d.Type ([uint32]$j)).Led }
        }
    }
    $byName = @($all | Where-Object { $_.Name -ieq $selector })
    if ($byName.Count -eq 1) { return $byName[0] }
    if ($byName.Count -gt 1) { throw "LED name '$selector' is ambiguous." }
    $asInt = 0
    if ([int]::TryParse($selector, [ref]$asInt)) {
        $byIdx = @($all | Where-Object { $_.Index -eq $asInt })
        if ($byIdx.Count -eq 1) { return $byIdx[0] }
        throw "LED index $asInt is ambiguous across devices; use the LED name."
    }
    throw ("LED not found: '$selector'. Known LEDs: " + (($all | ForEach-Object { $_.Name }) -join ', '))
}

function Parse-ColorByte([string]$v) {
    $n = 0
    if ($v -match '^0x[0-9a-fA-F]{1,2}$') { $n = [Convert]::ToInt32($v.Substring(2), 16) }
    elseif ($v -match '^#?[0-9a-fA-F]{2}$' -and $v -notmatch '^\d{1,3}$') { $n = [Convert]::ToInt32(($v -replace '^#', ''), 16) }
    elseif ([int]::TryParse($v, [ref]$n)) { }
    else { throw "Invalid color value: $v (use 0-255)" }
    if ($n -lt 0 -or $n -gt 255) { throw "Color value out of range 0-255: $v" }
    return [uint32]$n
}

function Save-Backup([string]$path) {
    $states = @(Get-AllStates | Select-Object Device, Index, Led, Style, R, G, B, Brightness, Speed)
    $dir = Split-Path -Parent $path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $states | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $path -Encoding UTF8
}

function Show-List {
    foreach ($d in Get-Devices) {
        Say ("Device: " + $d.Type + " (LEDs: " + $d.LedCount + ")")
        for ($j = 0; $j -lt $d.LedCount; $j++) {
            $s = Get-LedState $d.Type ([uint32]$j)
            Say ("  [" + $j + "] " + $s.Led + " | style=" + $s.Style + " | color=(" + $s.R + "," + $s.G + "," + $s.B + ") | bright=" + $s.Brightness + "/" + $s.MaxBrightness + " | speed=" + $s.Speed + "/" + $s.MaxSpeed)
            Say ("       styles: " + ($s.Styles -join ', '))
        }
    }
}

function Set-StyleChecked([string]$type, [uint32]$idx, [string]$style, [string[]]$supported) {
    $match = @($supported | Where-Object { $_ -ieq $style })
    if ($match.Count -eq 0) { throw ("Unsupported style '$style'. Supported: " + ($supported -join ', ')) }
    $st = [MLCli]::MLAPI_SetLedStyle($type, $idx, $match[0])
    if ($st -ne 0) { throw ("MLAPI_SetLedStyle failed: " + [MLCli]::Err($st)) }
}

function Apply-State($s, [string]$style, [uint32]$r, [uint32]$g, [uint32]$b, $bright, $speed) {
    $cur = Get-LedState $s.Device ([uint32]$s.Index)
    $effectiveStyle = if ($style) { $style } else { $cur.Style }
    if ($style) {
        Set-StyleChecked $s.Device ([uint32]$s.Index) $style $cur.Styles
    }
    if ($effectiveStyle -ieq 'Off') { return }
    if ($r -ge 0) {
        $st = [MLCli]::MLAPI_SetLedColor($s.Device, [uint32]$s.Index, $r, $g, $b)
        if ($st -ne 0) { throw ("MLAPI_SetLedColor failed: " + [MLCli]::Err($st)) }
    }
    if ($null -ne $bright) {
        $st = [MLCli]::MLAPI_SetLedBright($s.Device, [uint32]$s.Index, [uint32]$bright)
        if ($st -ne 0) { throw ("MLAPI_SetLedBright failed: " + [MLCli]::Err($st)) }
    }
    if ($null -ne $speed) {
        $st = [MLCli]::MLAPI_SetLedSpeed($s.Device, [uint32]$s.Index, [uint32]$speed)
        if ($st -ne 0) { throw ("MLAPI_SetLedSpeed failed: " + [MLCli]::Err($st)) }
    }
}

function Show-Usage {
    Say "Usage:"
    Say "  msi-rgb.ps1 list"
    Say "  msi-rgb.ps1 set <led> <style> <R> <G> <B> [brightness] [speed]"
    Say "  msi-rgb.ps1 color <led> <R> <G> <B>"
    Say "  msi-rgb.ps1 off <led>"
    Say "  msi-rgb.ps1 restore [backup.json]"
    Say ""
    Say "  <led> is the LED name (e.g. JARGB_V2_1) or 0-based index."
    Say "  Before any change, current state is saved to out\state-backup.json."
    Say "  Example: msi-rgb.ps1 set JARGB_V2_1 NoAnimation 0 255 0"
}

try {
    Init-Sdk
    $action = if ($cliArgs.Count -gt 0) { $cliArgs[0].ToLowerInvariant() } else { 'list' }
    switch ($action) {
        'list' {
            Show-List
        }
        'set' {
            if ($cliArgs.Count -lt 6) { Show-Usage; exit 2 }
            $led = Resolve-Led $cliArgs[1]
            $style = $cliArgs[2]
            $r = Parse-ColorByte $cliArgs[3]
            $g = Parse-ColorByte $cliArgs[4]
            $b = Parse-ColorByte $cliArgs[5]
            $bright = $null; $speed = $null
            if ($cliArgs.Count -ge 7) { $bright = [uint32]$cliArgs[6] }
            if ($cliArgs.Count -ge 8) { $speed = [uint32]$cliArgs[7] }
            Save-Backup $backupPath
            $before = Get-LedState $led.Device ([uint32]$led.Index)
            Apply-State $before $style $r $g $b $bright $speed
            $after = Get-LedState $led.Device ([uint32]$led.Index)
            Say ("Before: style=" + $before.Style + " color=(" + $before.R + "," + $before.G + "," + $before.B + ") bright=" + $before.Brightness + " speed=" + $before.Speed)
            Say ("After : style=" + $after.Style + " color=(" + $after.R + "," + $after.G + "," + $after.B + ") bright=" + $after.Brightness + " speed=" + $after.Speed)
            Say ("Backup saved: " + $backupPath)
        }
        'color' {
            if ($cliArgs.Count -lt 5) { Show-Usage; exit 2 }
            $led = Resolve-Led $cliArgs[1]
            $r = Parse-ColorByte $cliArgs[2]
            $g = Parse-ColorByte $cliArgs[3]
            $b = Parse-ColorByte $cliArgs[4]
            Save-Backup $backupPath
            $before = Get-LedState $led.Device ([uint32]$led.Index)
            Apply-State $before $null $r $g $b $null $null
            $after = Get-LedState $led.Device ([uint32]$led.Index)
            Say ("Before: style=" + $before.Style + " color=(" + $before.R + "," + $before.G + "," + $before.B + ")")
            Say ("After : style=" + $after.Style + " color=(" + $after.R + "," + $after.G + "," + $after.B + ")")
            Say ("Backup saved: " + $backupPath)
        }
        'off' {
            if ($cliArgs.Count -lt 2) { Show-Usage; exit 2 }
            $led = Resolve-Led $cliArgs[1]
            Save-Backup $backupPath
            $before = Get-LedState $led.Device ([uint32]$led.Index)
            Apply-State $before 'Off' 0 0 0 $null $null
            $after = Get-LedState $led.Device ([uint32]$led.Index)
            Say ("After : style=" + $after.Style)
        }
        'restore' {
            $path = if ($cliArgs.Count -ge 2) { $cliArgs[1] } else { $backupPath }
            if (-not (Test-Path -LiteralPath $path)) { throw "Backup file not found: $path" }
            $states = Get-Content -LiteralPath $path -Encoding UTF8 -Raw | ConvertFrom-Json
            if ($states -isnot [array]) { $states = @($states) }
            foreach ($s in $states) {
                $cur = Get-LedState $s.Device ([uint32]$s.Index)
                Apply-State $s $s.Style ([uint32]$s.R) ([uint32]$s.G) ([uint32]$s.B) $s.Brightness $s.Speed
                $now = Get-LedState $s.Device ([uint32]$s.Index)
                Say ("Restored " + $now.Led + ": style=" + $now.Style + " color=(" + $now.R + "," + $now.G + "," + $now.B + ") bright=" + $now.Brightness + " speed=" + $now.Speed)
            }
        }
        default {
            Show-Usage
            exit 2
        }
    }
    exit 0
} catch {
    Say ("ERROR: " + $_.Exception.Message)
    exit 1
}
