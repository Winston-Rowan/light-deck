# Startup wrapper: wait for MSI Center / LEDKeeper2 to finish loading after logon, then restore lights.
param([int]$DelaySeconds = 20)

Start-Sleep -Seconds $DelaySeconds
$root = Split-Path -Parent $PSScriptRoot
& (Join-Path $root 'msi-rgb-power.ps1') on
