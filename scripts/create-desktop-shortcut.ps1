# Creates a Desktop shortcut for the MSI RGB web controller (ASCII-only script).
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$desktop = [Environment]::GetFolderPath('Desktop')
$name = 'MSI RGB ' + [char]0x706F + [char]0x6548 + '.lnk'   # "MSI RGB 灯效.lnk"
$lnkPath = Join-Path $desktop $name

$ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$wscript = Join-Path $env:SystemRoot 'System32\wscript.exe'
$vbs = Join-Path $root 'scripts\open-controller.vbs'
$argLine = '//nologo "' + $vbs + '"'
$icon = Join-Path $root 'assets\logo.ico'
if (-not (Test-Path -LiteralPath $icon)) { $icon = "$ps" }

$ws = New-Object -ComObject WScript.Shell
$sc = $ws.CreateShortcut($lnkPath)
$sc.TargetPath = $wscript
$sc.Arguments = $argLine
$sc.WorkingDirectory = $root
if (Test-Path -LiteralPath $icon) { $sc.IconLocation = $icon } else { $sc.IconLocation = "$ps,0" }
$sc.Description = 'MSI Mystic Light RGB web controller'
$sc.WindowStyle = 1
$sc.Save()

Write-Output ("Created: " + $lnkPath)
$check = $ws.CreateShortcut($lnkPath)
Write-Output ("Target : " + $check.TargetPath)
Write-Output ("Args   : " + $check.Arguments)
