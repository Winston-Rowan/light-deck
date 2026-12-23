' Re-launch the MSI RGB server elevated with a hidden window (no console window).
' Args: <port> [nobrowser]
Option Explicit
Dim fso, root, port, noBrowser, cmd
Set fso = CreateObject("Scripting.FileSystemObject")
root = fso.GetParentFolderName(fso.GetParentFolderName(WScript.ScriptFullName))
port = "52700"
noBrowser = False
If WScript.Arguments.Count >= 1 Then port = WScript.Arguments(0)
If WScript.Arguments.Count >= 2 Then
  If WScript.Arguments(1) = "1" Then noBrowser = True
End If
cmd = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & root & "\msi-rgb-server.ps1"" -Port " & port
If noBrowser Then cmd = cmd & " -NoBrowser"
CreateObject("Shell.Application").ShellExecute "powershell.exe", cmd, root, "runas", 0
