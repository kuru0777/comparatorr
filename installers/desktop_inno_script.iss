; comparatorr Windows kurulumu (Inno Setup 6).
; Önce "flutter build windows --release" ve "python tool/ocr_tools.py" çalışmalı. Derleme:
;   iscc /DMyAppVersion=1.1.0 installers\desktop_inno_script.iss
; GitHub'da .github/workflows/windows.yml aynı adımları yapar.

#define MyAppName "comparatorr"
#ifndef MyAppVersion
  #define MyAppVersion "1.1.0"
#endif
#define MyAppPublisher "Mehmet Kuru"
#define MyAppURL "https://www.mehmetkuru.org.tr/"
#define MyAppExeName "comparatorr.exe"
#define BuildDir "..\build\windows\x64\runner\Release"

[Setup]
; AppId aynı kaldıkça yeni sürüm eskisinin üstüne kurulur; değiştirme.
AppId={{C2235261-2BE2-4D22-9238-E4800DEAFA7A}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}
VersionInfoVersion={#MyAppVersion}
DefaultDirName={autopf}\{#MyAppName}
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DisableProgramGroupPage=yes
; Yönetici parolası olmayan kullanıcı yalnızca kendisi için kurabilir.
PrivilegesRequiredOverridesAllowed=dialog commandline
OutputDir=.
OutputBaseFilename=comparator
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes

[Languages]
Name: "turkish"; MessagesFile: "compiler:Languages\Turkish.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[InstallDelete]
; 2024 sürümünün artık kullanılmayan dosyaları.
Type: files; Name: "{app}\pdfium.dll"
Type: files; Name: "{app}\printing_plugin.dll"
Type: filesandordirs; Name: "{app}\data\flutter_assets"
; Tesseract ve Poppler sürüm değiştirince eski DLL'ler kalmasın.
Type: filesandordirs; Name: "{app}\ocr"

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs; Excludes: "*.lib,*.exp,*.pdb"
Source: "..\build\ocr\*"; DestDir: "{app}\ocr"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent
