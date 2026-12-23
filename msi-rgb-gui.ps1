# MSI Mystic Light GUI control (self-elevating, ASCII-only for PS 5.1)
param([switch]$SelfTest)

$ErrorActionPreference = 'Stop'

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
$isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    try {
        $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-WindowStyle', 'Hidden', '-File', ('"' + $PSCommandPath + '"'))
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argList | Out-Null
    } catch { }
    exit
}

$dllPath = Join-Path $PSScriptRoot 'bin\MysticLight_SDK_x64.dll'
$backupPath = Join-Path $PSScriptRoot 'out\state-backup.json'
if (-not (Test-Path -LiteralPath $dllPath)) {
    Add-Type -AssemblyName System.Windows.Forms
    [void][System.Windows.Forms.MessageBox]::Show("SDK DLL not found: $dllPath", 'MSI RGB', 'OK', 'Error')
    exit 1
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

if (-not ('MlGui' -as [type])) {
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class MlGui {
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
    $st = [MlGui]::MLAPI_Initialize()
    if ($st -ne 0) { throw ("MLAPI_Initialize failed: " + [MlGui]::Err($st)) }
}

function Get-Devices {
    $dev = [IntPtr]::Zero
    $cnt = [IntPtr]::Zero
    $st = [MlGui]::MLAPI_GetDeviceInfo([ref]$dev, [ref]$cnt)
    if ($st -ne 0) { throw ("MLAPI_GetDeviceInfo failed: " + [MlGui]::Err($st)) }
    $types = [MlGui]::BstrArray($dev)
    $counts = [MlGui]::BstrArray($cnt)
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
    $sInfo = [MlGui]::MLAPI_GetLedInfo($type, $idx, [ref]$name, [ref]$stylesPtr)
    $styles = @()
    if ($sInfo -eq 0) { $styles = @([MlGui]::BstrArray($stylesPtr)) }
    $style = $null
    [void][MlGui]::MLAPI_GetLedStyle($type, $idx, [ref]$style)
    $r = 0; $g = 0; $b = 0
    [void][MlGui]::MLAPI_GetLedColor($type, $idx, [ref]$r, [ref]$g, [ref]$b)
    $bright = 0; $maxBright = 0; $speed = 0; $maxSpeed = 0
    [void][MlGui]::MLAPI_GetLedBright($type, $idx, [ref]$bright)
    [void][MlGui]::MLAPI_GetLedMaxBright($type, $idx, [ref]$maxBright)
    [void][MlGui]::MLAPI_GetLedSpeed($type, $idx, [ref]$speed)
    [void][MlGui]::MLAPI_GetLedMaxSpeed($type, $idx, [ref]$maxSpeed)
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

function Get-LedList {
    $all = @()
    foreach ($d in Get-Devices) {
        for ($j = 0; $j -lt $d.LedCount; $j++) {
            $s = Get-LedState $d.Type ([uint32]$j)
            $all += [pscustomobject]@{ Device = $d.Type; Index = $j; Name = $s.Led; Styles = $s.Styles }
        }
    }
    return $all
}

function Get-AllStates {
    $out = @()
    foreach ($led in (Get-LedList)) {
        $out += Get-LedState $led.Device ([uint32]$led.Index)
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
    $st = [MlGui]::MLAPI_SetLedStyle($type, $idx, $match[0])
    if ($st -ne 0) { throw ("SetLedStyle failed: " + [MlGui]::Err($st)) }
}

function Apply-One($led, [string]$style, [uint32]$r, [uint32]$g, [uint32]$b, [uint32]$bright, [uint32]$speed) {
    Set-StyleChecked $led.Device ([uint32]$led.Index) $style $led.Styles
    if ($style -ieq 'Off') { return }
    $st = [MlGui]::MLAPI_SetLedColor($led.Device, [uint32]$led.Index, $r, $g, $b)
    if ($st -ne 0) { throw ("SetLedColor failed: " + [MlGui]::Err($st)) }
    $st = [MlGui]::MLAPI_SetLedBright($led.Device, [uint32]$led.Index, $bright)
    if ($st -ne 0) { throw ("SetLedBright failed: " + [MlGui]::Err($st)) }
    $st = [MlGui]::MLAPI_SetLedSpeed($led.Device, [uint32]$led.Index, $speed)
    if ($st -ne 0) { throw ("SetLedSpeed failed: " + [MlGui]::Err($st)) }
}

try {
    Init-Sdk
    $script:leds = @(Get-LedList)
    if ($script:leds.Count -eq 0) { throw "No controllable LEDs found." }
} catch {
    [void][System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'MSI RGB', 'OK', 'Error')
    exit 1
}

if ($SelfTest) {
    foreach ($s in (Get-AllStates)) {
        Write-Output ("{0} | {1} | RGB({2},{3},{4}) | B{5}/{6} | S{7}/{8}" -f $s.Led, $s.Style, $s.R, $s.G, $s.B, $s.Brightness, $s.MaxBrightness, $s.Speed, $s.MaxSpeed)
    }
    exit 0
}

$script:loading = $false

$form = New-Object System.Windows.Forms.Form
$form.Text = 'MSI Mystic Light Control'
$form.Size = New-Object System.Drawing.Size(560, 540)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.Font = New-Object System.Drawing.Font('Segoe UI', 9)

$lblZone = New-Object System.Windows.Forms.Label
$lblZone.Text = 'Zone:'
$lblZone.Location = New-Object System.Drawing.Point(16, 20)
$lblZone.Size = New-Object System.Drawing.Size(50, 22)
$form.Controls.Add($lblZone)

$cbZone = New-Object System.Windows.Forms.ComboBox
$cbZone.Location = New-Object System.Drawing.Point(70, 17)
$cbZone.Size = New-Object System.Drawing.Size(230, 24)
$cbZone.DropDownStyle = 'DropDownList'
$form.Controls.Add($cbZone)

$btnRefresh = New-Object System.Windows.Forms.Button
$btnRefresh.Text = 'Refresh'
$btnRefresh.Location = New-Object System.Drawing.Point(440, 15)
$btnRefresh.Size = New-Object System.Drawing.Size(90, 28)
$form.Controls.Add($btnRefresh)

$lblStyle = New-Object System.Windows.Forms.Label
$lblStyle.Text = 'Style:'
$lblStyle.Location = New-Object System.Drawing.Point(16, 56)
$lblStyle.Size = New-Object System.Drawing.Size(50, 22)
$form.Controls.Add($lblStyle)

$cbStyle = New-Object System.Windows.Forms.ComboBox
$cbStyle.Location = New-Object System.Drawing.Point(70, 53)
$cbStyle.Size = New-Object System.Drawing.Size(460, 24)
$cbStyle.DropDownStyle = 'DropDownList'
$form.Controls.Add($cbStyle)

# Color group
$grpColor = New-Object System.Windows.Forms.GroupBox
$grpColor.Text = 'Color'
$grpColor.Location = New-Object System.Drawing.Point(16, 90)
$grpColor.Size = New-Object System.Drawing.Size(514, 140)
$form.Controls.Add($grpColor)

$pnlPreview = New-Object System.Windows.Forms.Panel
$pnlPreview.Location = New-Object System.Drawing.Point(16, 26)
$pnlPreview.Size = New-Object System.Drawing.Size(80, 80)
$pnlPreview.BorderStyle = 'FixedSingle'
$grpColor.Controls.Add($pnlPreview)

$btnPick = New-Object System.Windows.Forms.Button
$btnPick.Text = 'Pick...'
$btnPick.Location = New-Object System.Drawing.Point(16, 108)
$btnPick.Size = New-Object System.Drawing.Size(80, 24)
$grpColor.Controls.Add($btnPick)

$tbR = New-Object System.Windows.Forms.TrackBar
$tbR.Location = New-Object System.Drawing.Point(140, 20)
$tbR.Size = New-Object System.Drawing.Size(290, 32)
$tbR.Minimum = 0; $tbR.Maximum = 255; $tbR.TickStyle = 'None'; $tbR.LargeChange = 4
$grpColor.Controls.Add($tbR)
$lblR = New-Object System.Windows.Forms.Label
$lblR.Text = 'R: 0'
$lblR.Location = New-Object System.Drawing.Point(440, 28)
$lblR.Size = New-Object System.Drawing.Size(60, 22)
$grpColor.Controls.Add($lblR)

$tbG = New-Object System.Windows.Forms.TrackBar
$tbG.Location = New-Object System.Drawing.Point(140, 52)
$tbG.Size = New-Object System.Drawing.Size(290, 32)
$tbG.Minimum = 0; $tbG.Maximum = 255; $tbG.TickStyle = 'None'; $tbG.LargeChange = 4
$grpColor.Controls.Add($tbG)
$lblG = New-Object System.Windows.Forms.Label
$lblG.Text = 'G: 0'
$lblG.Location = New-Object System.Drawing.Point(440, 60)
$lblG.Size = New-Object System.Drawing.Size(60, 22)
$grpColor.Controls.Add($lblG)

$tbB = New-Object System.Windows.Forms.TrackBar
$tbB.Location = New-Object System.Drawing.Point(140, 84)
$tbB.Size = New-Object System.Drawing.Size(290, 32)
$tbB.Minimum = 0; $tbB.Maximum = 255; $tbB.TickStyle = 'None'; $tbB.LargeChange = 4
$grpColor.Controls.Add($tbB)
$lblB = New-Object System.Windows.Forms.Label
$lblB.Text = 'B: 0'
$lblB.Location = New-Object System.Drawing.Point(440, 92)
$lblB.Size = New-Object System.Drawing.Size(60, 22)
$grpColor.Controls.Add($lblB)

# Effect group
$grpFx = New-Object System.Windows.Forms.GroupBox
$grpFx.Text = 'Effect'
$grpFx.Location = New-Object System.Drawing.Point(16, 236)
$grpFx.Size = New-Object System.Drawing.Size(514, 100)
$form.Controls.Add($grpFx)

$lblBright = New-Object System.Windows.Forms.Label
$lblBright.Text = 'Brightness'
$lblBright.Location = New-Object System.Drawing.Point(16, 28)
$lblBright.Size = New-Object System.Drawing.Size(75, 22)
$grpFx.Controls.Add($lblBright)

$tbBright = New-Object System.Windows.Forms.TrackBar
$tbBright.Location = New-Object System.Drawing.Point(100, 20)
$tbBright.Size = New-Object System.Drawing.Size(300, 32)
$tbBright.Minimum = 1; $tbBright.Maximum = 5; $tbBright.TickStyle = 'None'
$grpFx.Controls.Add($tbBright)
$lblBrightVal = New-Object System.Windows.Forms.Label
$lblBrightVal.Text = '5'
$lblBrightVal.Location = New-Object System.Drawing.Point(420, 28)
$lblBrightVal.Size = New-Object System.Drawing.Size(70, 22)
$grpFx.Controls.Add($lblBrightVal)

$lblSpeed = New-Object System.Windows.Forms.Label
$lblSpeed.Text = 'Speed'
$lblSpeed.Location = New-Object System.Drawing.Point(16, 62)
$lblSpeed.Size = New-Object System.Drawing.Size(75, 22)
$grpFx.Controls.Add($lblSpeed)

$tbSpeed = New-Object System.Windows.Forms.TrackBar
$tbSpeed.Location = New-Object System.Drawing.Point(100, 54)
$tbSpeed.Size = New-Object System.Drawing.Size(300, 32)
$tbSpeed.Minimum = 1; $tbSpeed.Maximum = 3; $tbSpeed.TickStyle = 'None'
$grpFx.Controls.Add($tbSpeed)
$lblSpeedVal = New-Object System.Windows.Forms.Label
$lblSpeedVal.Text = '1'
$lblSpeedVal.Location = New-Object System.Drawing.Point(420, 62)
$lblSpeedVal.Size = New-Object System.Drawing.Size(70, 22)
$grpFx.Controls.Add($lblSpeedVal)

$btnApply = New-Object System.Windows.Forms.Button
$btnApply.Text = 'Apply'
$btnApply.Location = New-Object System.Drawing.Point(16, 346)
$btnApply.Size = New-Object System.Drawing.Size(110, 32)
$form.Controls.Add($btnApply)

$btnOff = New-Object System.Windows.Forms.Button
$btnOff.Text = 'Off'
$btnOff.Location = New-Object System.Drawing.Point(136, 346)
$btnOff.Size = New-Object System.Drawing.Size(90, 32)
$form.Controls.Add($btnOff)

$btnRestore = New-Object System.Windows.Forms.Button
$btnRestore.Text = 'Restore'
$btnRestore.Location = New-Object System.Drawing.Point(236, 346)
$btnRestore.Size = New-Object System.Drawing.Size(110, 32)
$form.Controls.Add($btnRestore)

$btnClose = New-Object System.Windows.Forms.Button
$btnClose.Text = 'Close'
$btnClose.Location = New-Object System.Drawing.Point(440, 346)
$btnClose.Size = New-Object System.Drawing.Size(90, 32)
$form.Controls.Add($btnClose)

$txtStatus = New-Object System.Windows.Forms.TextBox
$txtStatus.Location = New-Object System.Drawing.Point(16, 390)
$txtStatus.Size = New-Object System.Drawing.Size(514, 100)
$txtStatus.Multiline = $true
$txtStatus.ReadOnly = $true
$txtStatus.ScrollBars = 'Vertical'
$txtStatus.Font = New-Object System.Drawing.Font('Consolas', 9)
$form.Controls.Add($txtStatus)

function Update-ColorUi {
    $r = [int]$tbR.Value; $g = [int]$tbG.Value; $b = [int]$tbB.Value
    $lblR.Text = "R: $r"
    $lblG.Text = "G: $g"
    $lblB.Text = "B: $b"
    $pnlPreview.BackColor = [System.Drawing.Color]::FromArgb($r, $g, $b)
}

function Update-EffectLabels {
    $lblBrightVal.Text = [string]$tbBright.Value
    $lblSpeedVal.Text = [string]$tbSpeed.Value
}

function Update-StatusText([string]$prefix) {
    $sb = New-Object System.Text.StringBuilder
    if ($prefix) { [void]$sb.AppendLine($prefix) }
    foreach ($s in (Get-AllStates)) {
        [void]$sb.AppendLine(("{0} | {1} | RGB({2},{3},{4}) | B{5}/{6} | S{7}/{8}" -f $s.Led, $s.Style, $s.R, $s.G, $s.B, $s.Brightness, $s.MaxBrightness, $s.Speed, $s.MaxSpeed))
    }
    $txtStatus.Text = $sb.ToString()
}

function Get-TargetLeds {
    if ($cbZone.SelectedIndex -eq 0) { return @($script:leds) }
    return @($script:leds[$cbZone.SelectedIndex - 1])
}

function Load-ControlsFromSelection {
    if ($script:loading) { return }
    $target = $null
    if ($cbZone.SelectedIndex -le 0) { $target = $script:leds[0] }
    else { $target = $script:leds[$cbZone.SelectedIndex - 1] }
    $script:loading = $true
    try {
        $st = Get-LedState $target.Device ([uint32]$target.Index)
        $cbStyle.Items.Clear()
        foreach ($stl in $st.Styles) { [void]$cbStyle.Items.Add($stl) }
        $idx = 0
        for ($i = 0; $i -lt $cbStyle.Items.Count; $i++) {
            if ([string]$cbStyle.Items[$i] -ieq [string]$st.Style) { $idx = $i; break }
        }
        if ($cbStyle.Items.Count -gt 0) { $cbStyle.SelectedIndex = $idx }
        $tbBright.Maximum = [Math]::Max(1, $st.MaxBrightness)
        $tbBright.Value = [Math]::Min([Math]::Max(1, $st.Brightness), $tbBright.Maximum)
        $tbSpeed.Maximum = [Math]::Max(1, $st.MaxSpeed)
        $tbSpeed.Value = [Math]::Min([Math]::Max(1, $st.Speed), $tbSpeed.Maximum)
        $tbR.Value = $st.R; $tbG.Value = $st.G; $tbB.Value = $st.B
        Update-ColorUi
        Update-EffectLabels
    } finally {
        $script:loading = $false
    }
}

function Reload-All {
    Init-Sdk
    $script:leds = @(Get-LedList)
    $script:loading = $true
    try {
        $cbZone.Items.Clear()
        [void]$cbZone.Items.Add('All zones')
        foreach ($led in $script:leds) { [void]$cbZone.Items.Add($led.Name) }
        $cbZone.SelectedIndex = 0
    } finally {
        $script:loading = $false
    }
    Load-ControlsFromSelection
    Update-StatusText ''
}

$tbR.Add_Scroll({ Update-ColorUi })
$tbG.Add_Scroll({ Update-ColorUi })
$tbB.Add_Scroll({ Update-ColorUi })
$tbBright.Add_Scroll({ Update-EffectLabels })
$tbSpeed.Add_Scroll({ Update-EffectLabels })
$cbZone.Add_SelectedIndexChanged({ Load-ControlsFromSelection })

$btnPick.Add_Click({
    $dlg = New-Object System.Windows.Forms.ColorDialog
    $dlg.FullOpen = $true
    $dlg.Color = $pnlPreview.BackColor
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $tbR.Value = $dlg.Color.R
        $tbG.Value = $dlg.Color.G
        $tbB.Value = $dlg.Color.B
        Update-ColorUi
    }
})

$btnRefresh.Add_Click({
    try {
        Reload-All
        Update-StatusText 'Refreshed.'
    } catch {
        [void][System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'MSI RGB', 'OK', 'Error')
    }
})

$btnApply.Add_Click({
    try {
        Save-Backup
        $style = [string]$cbStyle.SelectedItem
        if (-not $style) { throw 'Select a style first.' }
        $r = [uint32]$tbR.Value; $g = [uint32]$tbG.Value; $b = [uint32]$tbB.Value
        $bright = [uint32]$tbBright.Value; $speed = [uint32]$tbSpeed.Value
        foreach ($led in (Get-TargetLeds)) {
            Apply-One $led $style $r $g $b $bright $speed
        }
        Update-StatusText ("Applied: $style RGB($r,$g,$b) B$bright S$speed")
    } catch {
        [void][System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'MSI RGB', 'OK', 'Error')
        try { Update-StatusText '' } catch { }
    }
})

$btnOff.Add_Click({
    try {
        Save-Backup
        foreach ($led in (Get-TargetLeds)) {
            Set-StyleChecked $led.Device ([uint32]$led.Index) 'Off' $led.Styles
        }
        Update-StatusText 'Switched to Off.'
    } catch {
        [void][System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'MSI RGB', 'OK', 'Error')
    }
})

$btnRestore.Add_Click({
    try {
        if (-not (Test-Path -LiteralPath $backupPath)) { throw "No backup file: $backupPath" }
        $states = Get-Content -LiteralPath $backupPath -Encoding UTF8 -Raw | ConvertFrom-Json
        if ($states -isnot [array]) { $states = @($states) }
        foreach ($s in $states) {
            $led = $null
            foreach ($l in $script:leds) {
                if ($l.Device -eq $s.Device -and $l.Index -eq [int]$s.Index) { $led = $l; break }
            }
            if (-not $led) { continue }
            Apply-One $led ([string]$s.Style) ([uint32]$s.R) ([uint32]$s.G) ([uint32]$s.B) ([uint32]$s.Brightness) ([uint32]$s.Speed)
        }
        Load-ControlsFromSelection
        Update-StatusText 'Restored previous state.'
    } catch {
        [void][System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'MSI RGB', 'OK', 'Error')
    }
})

$btnClose.Add_Click({ $form.Close() })

$form.Add_Shown({
    $script:loading = $true
    try {
        $cbZone.Items.Clear()
        [void]$cbZone.Items.Add('All zones')
        foreach ($led in $script:leds) { [void]$cbZone.Items.Add($led.Name) }
        $cbZone.SelectedIndex = 0
    } finally {
        $script:loading = $false
    }
    Load-ControlsFromSelection
    Update-StatusText ''
})

[void]$form.ShowDialog()
