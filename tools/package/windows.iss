; Pawlette's Windows installer: per user, no administrator needed.
; Built by CI with /DVersion=x.y /DSource=<export folder> /DOutput=<folder>.
[Setup]
AppId={{6E0B6C7E-3F2A-4C0E-9C1D-9A7B2B4E5D11}
AppName=Pawlette
AppVersion={#Version}
AppPublisher=Doctor Utsugi
AppPublisherURL=https://pawlette.art
DefaultDirName={autopf}\Pawlette
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
LicenseFile=..\..\LICENSE
OutputDir={#Output}
OutputBaseFilename=pawlette-{#Version}-windows-x86_64-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayIcon={app}\pawlette.exe

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[Files]
Source: "{#Source}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs

[Icons]
Name: "{autoprograms}\Pawlette"; Filename: "{app}\pawlette.exe"
Name: "{autodesktop}\Pawlette"; Filename: "{app}\pawlette.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\pawlette.exe"; Description: "{cm:LaunchProgram,Pawlette}"; Flags: nowait postinstall skipifsilent
