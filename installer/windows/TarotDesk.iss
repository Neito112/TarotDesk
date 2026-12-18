; TarotDesk Windows installer (Inno Setup)
; Build: ISCC.exe /DAppVersion=1.0.0 installer\windows\TarotDesk.iss

#ifndef AppVersion
#define AppVersion "1.0.0"
#endif

#ifndef SourceDir
#define SourceDir "..\..\tarot_desk_flutter\build\windows\x64\runner\Release"
#endif

[Setup]
AppId={{8F3A2C41-6D7E-4B19-A5C2-9E1F0D4B7A63}}
AppName=TarotDesk
AppVersion={#AppVersion}
AppPublisher=Neito
DefaultDirName={localappdata}\Programs\TarotDesk
DefaultGroupName=TarotDesk
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\..\dist
OutputBaseFilename=TarotDesk-Windows-Setup
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
RestartApplications=no
UninstallDisplayName=TarotDesk
UninstallDisplayIcon={app}\tarot_desk_flutter.exe
#if FileExists("..\..\tarot_desk_flutter\windows\runner\resources\app_icon.ico")
SetupIconFile=..\..\tarot_desk_flutter\windows\runner\resources\app_icon.ico
#endif

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: checkedonce

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[InstallDelete]
; Remove stale shortcuts so Windows cannot keep showing the cached
; pre-build-58 squeezed icon after an in-place update.
Type: files; Name: "{autodesktop}\TarotDesk.lnk"
Type: files; Name: "{autoprograms}\TarotDesk.lnk"

[Icons]
Name: "{autoprograms}\TarotDesk"; Filename: "{app}\tarot_desk_flutter.exe"; IconFilename: "{app}\tarot_desk_flutter.exe"; IconIndex: 0
Name: "{autodesktop}\TarotDesk"; Filename: "{app}\tarot_desk_flutter.exe"; IconFilename: "{app}\tarot_desk_flutter.exe"; IconIndex: 0; Tasks: desktopicon

[Run]
; Khong dung skipifsilent: cap nhat tu dong trong app chay installer
; /VERYSILENT va can mo lai TarotDesk sau khi thay file xong.
Filename: "{app}\tarot_desk_flutter.exe"; Description: "{cm:LaunchProgram,TarotDesk}"; Flags: nowait postinstall

[Code]
procedure CurStepChanged(CurStep: TSetupStep);
var
  ResultCode: Integer;
begin
  if CurStep = ssPostInstall then
  begin
    { Refresh the Windows icon cache so an updated exe icon replaces
      the cached old icon on existing shortcuts immediately. }
    Exec(ExpandConstant('{sys}\ie4uinit.exe'), '-show', '', SW_HIDE,
      ewNoWait, ResultCode);
  end;
end;
