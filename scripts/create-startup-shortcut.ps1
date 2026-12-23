# Creates a user Startup shortcut that restores MSI RGB lighting at Windows logon.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$startup = [Environment]::GetFolderPath('Startup')
$name = 'MSI RGB ' + [char]0x5F00 + [char]0x673A + [char]0x6062 + [char]0x590D + '.lnk'   # "MSI RGB 开机恢复.lnk"
$lnk = Join-Path $startup $name
$ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$wscript = Join-Path $env:SystemRoot 'System32\wscript.exe'
$vbs = Join-Path $root 'scripts\startup-on.vbs'
$args = '//nologo "' + $vbs + '"'
$ws = New-Object -ComObject WScript.Shell
$s = $ws.CreateShortcut($lnk)
$s.TargetPath = $wscript
$s.Arguments = $args
$s.WorkingDirectory = $root
$s.IconLocation = "$ps,0"
$s.Description = 'MSI RGB startup restore'
$s.WindowStyle = 7
$s.Save()
Write-Output ("Created: " + $lnk)
$c = $ws.CreateShortcut($lnk)
Write-Output ("Args  : " + $c.Arguments)
Get-ChildItem -LiteralPath $startup | ForEach-Object { Write-Output ("  startup: " + $_.Name) }
