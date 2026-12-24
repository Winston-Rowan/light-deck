; Inno Setup script for Light Deck
#define MyAppName "Light Deck"
#define MyAppVersion "1.0.0"
#define MyAppPublisher "Winston-Rowan"
#define MyAppURL "https://github.com/Winston-Rowan/light-deck"
#define MyAppExeName "Light Deck"

[Setup]
AppId={{8E8F472B-6C5E-4E7F-9B2B-3D2F5C7A1D10}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}
DefaultDirName={localappdata}\Programs\Light Deck
DefaultGroupName=Light Deck
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\dist
OutputBaseFilename=LightDeck-Setup-{#MyAppVersion}
SetupIconFile=..\assets\logo.ico
UninstallDisplayIcon={app}\assets\logo.ico
UninstallDisplayName={#MyAppName}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "chinesesimp"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式"; GroupDescription: "附加任务："; Flags: checkedonce

[Files]
Source: "..\msi-rgb-server.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\msi-rgb-power.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\msi-rgb.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\msi-rgb-gui.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\web\index.html"; DestDir: "{app}\web"; Flags: ignoreversion
Source: "..\bin\MysticLight_SDK_x64.dll"; DestDir: "{app}\bin"; Flags: ignoreversion
Source: "..\mchose\*.py"; DestDir: "{app}\mchose"; Flags: ignoreversion
Source: "..\assets\logo.ico"; DestDir: "{app}\assets"; Flags: ignoreversion
Source: "..\assets\logo.svg"; DestDir: "{app}\assets"; Flags: ignoreversion
Source: "..\assets\logo.png"; DestDir: "{app}\assets"; Flags: ignoreversion
Source: "..\scripts\open-controller.vbs"; DestDir: "{app}\scripts"; Flags: ignoreversion
Source: "..\scripts\startup-on.vbs"; DestDir: "{app}\scripts"; Flags: ignoreversion
Source: "..\scripts\startup-on.ps1"; DestDir: "{app}\scripts"; Flags: ignoreversion
Source: "..\scripts\elevate-server.vbs"; DestDir: "{app}\scripts"; Flags: ignoreversion
Source: "..\scripts\power-off.vbs"; DestDir: "{app}\scripts"; Flags: ignoreversion
Source: "..\scripts\fit-lighting-window.ps1"; DestDir: "{app}\scripts"; Flags: ignoreversion
Source: "..\scripts\create-desktop-shortcut.ps1"; DestDir: "{app}\scripts"; Flags: ignoreversion
Source: "..\scripts\create-startup-shortcut.ps1"; DestDir: "{app}\scripts"; Flags: ignoreversion
Source: "..\runtime\python\*"; DestDir: "{app}\runtime\python"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Light Deck\Light Deck"; Filename: "{sys}\wscript.exe"; Parameters: "//nologo ""{app}\scripts\open-controller.vbs"""; WorkingDir: "{app}"; IconFilename: "{app}\assets\logo.ico"
Name: "{autoprograms}\Light Deck\卸载 Light Deck"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Light Deck"; Filename: "{sys}\wscript.exe"; Parameters: "//nologo ""{app}\scripts\open-controller.vbs"""; WorkingDir: "{app}"; IconFilename: "{app}\assets\logo.ico"; Tasks: desktopicon

[Run]
Filename: "{sys}\wscript.exe"; Parameters: "//nologo ""{app}\scripts\open-controller.vbs"""; WorkingDir: "{app}"; Description: "启动 {#MyAppName}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -Command ""try {{ Invoke-RestMethod -Method Post -Uri 'http://127.0.0.1:52700/api/shutdown' -TimeoutSec 3 }} catch {{ }}; try {{ Unregister-ScheduledTask -TaskName 'MSI RGB Off 2200' -Confirm:$false -ErrorAction SilentlyContinue }} catch {{ }}; $lnk = Join-Path ([Environment]::GetFolderPath('Startup')) ('MSI RGB ' + [char]0x5F00 + [char]0x673A + [char]0x6062 + [char]0x590D + '.lnk'); if (Test-Path -LiteralPath $lnk) {{ Remove-Item -LiteralPath $lnk -Force }}"""; Flags: runhidden; RunOnceId: "LightDeckCleanup"

[Code]
function InitializeSetup(): Boolean;
begin
  Result := True;
end;
