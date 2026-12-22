; Windows installer for Sight. Built by .github/workflows/release.yml:
;   iscc /DAppVersion=0.1.0 /DSourceExe=path\to\Sight.exe /DOutputDir=out windows\installer\Sight.iss
; Installs for the current user only, so it needs no admin rights.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourceExe
  #define SourceExe "..\publish\win-x64\Sight.exe"
#endif
#ifndef OutputDir
  #define OutputDir "..\publish"
#endif

[Setup]
AppId={{6F1C2E4A-9B7D-4E21-8C3F-5A0D2B9E7C11}
AppName=Sight
AppVersion={#AppVersion}
AppVerName=Sight {#AppVersion}
AppPublisher=sivi29y
DefaultDirName={localappdata}\Programs\Sight
DefaultGroupName=Sight
DisableProgramGroupPage=yes
DisableDirPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#OutputDir}
OutputBaseFilename=Sight-{#AppVersion}-windows-x64-setup
SetupIconFile=..\Sight\app.ico
UninstallDisplayIcon={app}\Sight.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=force
RestartApplications=no
LicenseFile=..\..\LICENSE

[Files]
Source: "{#SourceExe}"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{userprograms}\Sight"; Filename: "{app}\Sight.exe"

[Registry]
; Sight adds this itself on first run (Settings → Start at login). Remove it on uninstall.
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueName: "Sight"; ValueType: none; Flags: uninsdeletevalue dontcreatekey

[Run]
Filename: "{app}\Sight.exe"; Description: "Start Sight now"; Flags: nowait postinstall

[UninstallRun]
Filename: "{sys}\taskkill.exe"; Parameters: "/IM Sight.exe /F"; Flags: runhidden; RunOnceId: "StopSight"

[UninstallDelete]
Type: filesandordirs; Name: "{userappdata}\Sight"
