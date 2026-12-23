' Launch the MSI RGB web controller elevated and hidden (no console window).
Option Explicit
Dim fso, root, cmd
Set fso = CreateObject("Scripting.FileSystemObject")
root = fso.GetParentFolderName(fso.GetParentFolderName(WScript.ScriptFullName))
cmd = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & root & "\msi-rgb-server.ps1"""
CreateObject("Shell.Application").ShellExecute "powershell.exe", cmd, root, "runas", 0
