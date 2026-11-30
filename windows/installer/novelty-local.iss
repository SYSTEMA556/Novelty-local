; Novelty-local の Windows 用インストーラー（フォークで追加）。
; CI（.github/workflows/ci.yml の「Build installer」）が Inno Setup 6 で作る。
; 管理者の権限が要らないよう、利用者のフォルダ（%LOCALAPPDATA%\Programs）へ入れる。
; 中身は flutter build windows の出力に、VOICEVOX の部品を足したもの。

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif

[Setup]
AppId={{6F0E2B8C-3A47-4C1D-9E55-6B1D2C7A9F31}
AppName=Novelty-local
AppVersion={#AppVersion}
AppPublisher=SYSTEMA556
AppPublisherURL=https://github.com/SYSTEMA556/Novelty-local
DefaultDirName={localappdata}\Programs\Novelty-local
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\..\build\installer
OutputBaseFilename=novelty-local-setup
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
UninstallDisplayIcon={app}\novelty.exe
UninstallDisplayName=Novelty-local
; 動いているアプリを閉じてから上書きする
CloseApplications=yes

[Languages]
Name: "japanese"; MessagesFile: "compiler:Languages\Japanese.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Novelty-local"; Filename: "{app}\novelty.exe"
Name: "{autodesktop}\Novelty-local"; Filename: "{app}\novelty.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\novelty.exe"; Description: "{cm:LaunchProgram,Novelty-local}"; Flags: nowait postinstall skipifsilent
