; Bộ cài Nghe Dịch 01 cho Windows: cài cho riêng tài khoản đang dùng, không cần quyền quản trị.
[Setup]
AppId={{6C1B7C0E-7B0D-4C57-9B1C-0A1D0E5D1C01}
AppName=Nghe Dịch 01
AppVersion={#Ban}
AppPublisher=Nghe Dịch 01
DefaultDirName={localappdata}\Programs\NgheDich01
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
OutputDir=ra
OutputBaseFilename=NgheDich01-{#Ban}-may-tinh{#Duoi}-cai
SetupIconFile=app\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\NgheDich01.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=force
ShowLanguageDialog=no

[Files]
Source: "ra\NgheDich01\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion
[InstallDelete]
Type: filesandordirs; Name: "{app}\loi"
Type: filesandordirs; Name: "{app}\data"
[Icons]
Name: "{autoprograms}\Nghe Dịch 01"; Filename: "{app}\NgheDich01.exe"
Name: "{autodesktop}\Nghe Dịch 01"; Filename: "{app}\NgheDich01.exe"
[Run]
Filename: "{app}\NgheDich01.exe"; Description: "Mở Nghe Dịch 01"; Flags: nowait postinstall skipifsilent
[Messages]
WelcomeLabel1=Cài Nghe Dịch 01
FinishedHeadingLabel=Đã cài xong
FinishedLabel=Biểu tượng Nghe Dịch 01 đã nằm ngoài màn hình.
ButtonInstall=&Cài
ButtonNext=&Tiếp
ButtonFinish=&Xong
ButtonCancel=&Huỷ
ClickFinish=
