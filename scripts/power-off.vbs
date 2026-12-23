' Run the MSI RGB 22:00 auto-off script completely hidden (no console window).
Option Explicit
Dim fso, root, sh, cmd
Set fso = CreateObject("Scripting.FileSystemObject")
root = fso.GetParentFolderName(fso.GetParentFolderName(WScript.ScriptFullName))
Set sh = CreateObject("WScript.Shell")
sh.CurrentDirectory = root
cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & root & "\msi-rgb-power.ps1"" off"
sh.Run cmd, 0, False
