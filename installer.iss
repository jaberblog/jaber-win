[Setup]
AppName=NanoChat
AppVersion=1.0.0
DefaultDirName={autopf}\NanoChat
DefaultGroupName=NanoChat
OutputDir=installer_out
OutputBaseFilename=NanoChat-Setup
Compression=lzma2
SolidCompression=yes
ArchitecturesInstallIn64BitMode=x64compatible

[Files]
Source: "build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{group}\NanoChat"; Filename: "{app}\nano_chat.exe"
Name: "{autodesktop}\NanoChat"; Filename: "{app}\nano_chat.exe"

[Run]
Filename: "{app}\nano_chat.exe"; Flags: nowait postinstall skipifsilent
