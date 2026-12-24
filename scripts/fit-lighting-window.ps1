# Wait for the lighting console Edge app window and fit it to the default size centered on the primary monitor.
param([int]$WaitSeconds = 20, [int]$Width = 1879, [int]$Height = 1171)

Add-Type -AssemblyName System.Windows.Forms
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class LWin {
    [StructLayout(LayoutKind.Sequential)] public struct R { public int L, T, Rt, B; }
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr a, int x, int y, int cx, int cy, uint f);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R r);
    [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr h);
}
"@

function Get-LightWindows {
    @(Get-Process msedge -ErrorAction SilentlyContinue | Where-Object {
        $_.MainWindowHandle -ne 0 -and $_.MainWindowTitle -match '灯效|MYSTIC\s*LIGHT|MCHOSE'
    })
}

$deadline = (Get-Date).AddSeconds($WaitSeconds)
$targets = @()
while ((Get-Date) -lt $deadline) {
    $targets = Get-LightWindows
    if ($targets.Count -gt 0) { break }
    Start-Sleep -Milliseconds 300
}
if ($targets.Count -eq 0) { exit 0 }

$wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$w = $Width; $h = $Height
$maxW = [Math]::Max(800, $wa.Width - 80)
$maxH = [Math]::Max(600, $wa.Height - 80)
if ($w -gt $maxW) { $h = [int][Math]::Round($h * $maxW / $w); $w = $maxW }
if ($h -gt $maxH) { $w = [int][Math]::Round($w * $maxH / $h); $h = $maxH }
$x = $wa.Left + [int](($wa.Width - $w) / 2)
$y = $wa.Top + [int](($wa.Height - $h) / 2)

foreach ($p in $targets) {
    $p.Refresh()
    $hwnd = $p.MainWindowHandle
    if ($hwnd -eq 0) { continue }
    # Ensure we are not fighting the page's initial layout: wait until the title has loaded / a bit settled.
    Start-Sleep -Milliseconds 500
    if ([LWin]::IsZoomed($hwnd)) { [LWin]::ShowWindow($hwnd, 9) | Out-Null; Start-Sleep -Milliseconds 200 }
    [LWin]::SetWindowPos($hwnd, [IntPtr]::Zero, $x, $y, $w, $h, 0x0040) | Out-Null
}
