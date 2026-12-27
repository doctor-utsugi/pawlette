; Pawlette's Windows installer: per user, no administrator needed.
; Built by CI with /DVersion=x.y /DArch=x86_64|arm64 /DSource=<export folder> /DOutput=<folder>.
#ifndef Arch
  #define Arch "x86_64"
#endif
#if Arch == "arm64"
  #define Machines "arm64"
#else
  #define Machines "x64compatible"
#endif
[Setup]
AppId={{6E0B6C7E-3F2A-4C0E-9C1D-9A7B2B4E5D11}
AppName=Pawlette
AppVersion={#Version}
AppPublisher=Doctor Utsugi
AppPublisherURL=https://pawlette.art
DefaultDirName={autopf}\Pawlette
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed={#Machines}
ArchitecturesInstallIn64BitMode={#Machines}
LicenseFile=..\..\LICENSE
OutputDir={#Output}
OutputBaseFilename=pawlette-{#Version}-windows-{#Arch}-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayIcon={app}\pawlette.exe
ChangesAssociations=yes

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[Files]
Source: "{#Source}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs
Source: "pawlette-file.ico"; DestDir: "{app}"; Flags: ignoreversion
Source: "pawlette-moodboard-file.ico"; DestDir: "{app}"; Flags: ignoreversion

[Registry]
Root: HKA; Subkey: "Software\Classes\.paw"; ValueType: string; ValueName: ""; ValueData: "Pawlette.Drawing"; Flags: uninsdeletevalue
Root: HKA; Subkey: "Software\Classes\.can"; ValueType: string; ValueName: ""; ValueData: "Pawlette.Drawing"; Flags: uninsdeletevalue
Root: HKA; Subkey: "Software\Classes\Pawlette.Drawing"; ValueType: string; ValueName: ""; ValueData: "Pawlette drawing"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\Pawlette.Drawing\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\pawlette-file.ico"
Root: HKA; Subkey: "Software\Classes\Pawlette.Drawing\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\pawlette.exe"" ""%1"""
Root: HKA; Subkey: "Software\Classes\.moo"; ValueType: string; ValueName: ""; ValueData: "Pawlette.Moodboard"; Flags: uninsdeletevalue
Root: HKA; Subkey: "Software\Classes\Pawlette.Moodboard"; ValueType: string; ValueName: ""; ValueData: "Pawlette moodboard"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\Pawlette.Moodboard\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\pawlette-moodboard-file.ico"
Root: HKA; Subkey: "Software\Classes\Pawlette.Moodboard\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\pawlette.exe"" ""%1"""

[Icons]
Name: "{autoprograms}\Pawlette"; Filename: "{app}\pawlette.exe"
Name: "{autodesktop}\Pawlette"; Filename: "{app}\pawlette.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\pawlette.exe"; Description: "{cm:LaunchProgram,Pawlette}"; Flags: nowait postinstall skipifsilent
