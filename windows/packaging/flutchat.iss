; Instalator flutchat dla Windows (Inno Setup), uruchamiany przez tool\package_windows.ps1.
; Instaluje dla jednego uzytkownika, bez praw administratora. Danych aplikacji (konta,
; historia rozmow) odinstalowanie nie usuwa.
#define AppId "io.github.gudaja.flutchat"

[Setup]
AppId={#AppId}
AppName=flutchat
AppVersion={#AppVersion}
AppPublisher=flutchat contributors
AppPublisherURL=https://github.com/gudaja/flutchat
VersionInfoVersion={#FileVersion}
DefaultDirName={autopf}\flutchat
DisableProgramGroupPage=yes
DisableDirPage=auto
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
OutputBaseFilename=flutchat-{#AppVersion}-windows-x64-setup
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\flutchat.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
; Nazwa blokady z windows\runner\main.cpp: instalator poprosi o zamkniecie aplikacji.
AppMutex={#AppId}

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "pl"; MessagesFile: "compiler:Languages\Polish.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[InstallDelete]
; Pliki poprzedniej wersji, ktorych nowa juz nie ma.
Type: filesandordirs; Name: "{app}\data"

[Files]
Source: "{#Source}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\flutchat"; Filename: "{app}\flutchat.exe"; AppUserModelID: "{#AppId}"
Name: "{autodesktop}\flutchat"; Filename: "{app}\flutchat.exe"; AppUserModelID: "{#AppId}"; Tasks: desktopicon

[Registry]
; Linki rocketchat://
Root: HKA; Subkey: "Software\Classes\rocketchat"; ValueType: string; ValueData: "URL:Rocket.Chat"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\rocketchat"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKA; Subkey: "Software\Classes\rocketchat\DefaultIcon"; ValueType: string; ValueData: "{app}\flutchat.exe,0"
Root: HKA; Subkey: "Software\Classes\rocketchat\shell\open\command"; ValueType: string; ValueData: """{app}\flutchat.exe"" ""%1"""
; Wpisy, ktore zaklada sama aplikacja (autostart, powiadomienia): usuwa je odinstalowanie.
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: none; ValueName: "{#AppId}"; Flags: dontcreatekey uninsdeletevalue
Root: HKCU; Subkey: "Software\Classes\AppUserModelId\{#AppId}"; ValueType: none; Flags: dontcreatekey uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\CLSID\{{6f3d6c2e-1b4a-4f1e-9d38-7c5a2b9e4a51}"; ValueType: none; Flags: dontcreatekey uninsdeletekey

[Run]
Filename: "{app}\flutchat.exe"; Description: "{cm:LaunchProgram,flutchat}"; Flags: nowait postinstall skipifsilent
