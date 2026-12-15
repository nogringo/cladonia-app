; Built by the Release workflow:
; iscc /DAppVersion=<version> /DBuildDir=<folder of cladonia.exe> /F<file name> windows\installer.iss

#ifndef AppVersion
  #error Give the version with /DAppVersion=<version>
#endif
#ifndef BuildDir
  #error Give the built app's folder with /DBuildDir=<folder>
#endif

[Setup]
; Windows ties updates and the uninstaller to this id: never change it.
AppId={{02B16885-4459-48EE-888D-53F774DC2679}
AppName=Cladonia
AppVersion={#AppVersion}
AppPublisher=nogringo
AppPublisherURL=https://cladonia.net
AppSupportURL=https://github.com/nogringo/cladonia-app/issues
AppCopyright=Copyright (C) 2026 nogringo
DefaultDirName={autopf}\Cladonia
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
SetupIconFile=runner\resources\app_icon.ico
UninstallDisplayIcon={app}\cladonia.exe
UninstallDisplayName=Cladonia
ShowLanguageDialog=auto
WizardStyle=modern
Compression=lzma2
SolidCompression=yes

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Cladonia"; Filename: "{app}\cladonia.exe"
Name: "{autodesktop}\Cladonia"; Filename: "{app}\cladonia.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\cladonia.exe"; Description: "{cm:LaunchProgram,Cladonia}"; Flags: nowait postinstall skipifsilent

[Code]
const
  MutexName = 'net.cladonia.app';
  { DesktopShell::kQuitMessage (WM_APP + 2), what the tray menu's Quit sends. }
  QuitMessage = $8002;
  RunKey = 'Software\Microsoft\Windows\CurrentVersion\Run';
  SchemeKey = 'Software\Classes\cladonia';

{ Closing the window only hides the app in the tray, so ask it to quit before
  its files are replaced or removed. }
procedure QuitApp;
var
  Window: HWND;
  Waited: Integer;
begin
  if not CheckForMutexes(MutexName) then
    Exit;
  Window := FindWindowByWindowName('Cladonia');
  if Window <> 0 then
    PostMessage(Window, QuitMessage, 0, 0);
  Waited := 0;
  while CheckForMutexes(MutexName) and (Waited < 5000) do begin
    Sleep(100);
    Waited := Waited + 100;
  end;
end;

{ The app registers its launch at login and its cladonia:// links at each
  start. Remove them when they point here, not when another copy wrote them. }
procedure Unregister;
var
  Folder, Value: String;
begin
  Folder := Lowercase(ExpandConstant('{app}\'));
  if RegQueryStringValue(HKCU, RunKey, 'Cladonia', Value) and (Pos(Folder, Lowercase(Value)) > 0) then
    RegDeleteValue(HKCU, RunKey, 'Cladonia');
  if RegQueryStringValue(HKCU, SchemeKey + '\shell\open\command', '', Value) and (Pos(Folder, Lowercase(Value)) > 0) then
    RegDeleteKeyIncludingSubkeys(HKCU, SchemeKey);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  QuitApp;
  Result := '';
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
    QuitApp
  else if CurUninstallStep = usPostUninstall then
    Unregister;
end;
