[Setup]
AppId=com.audarai.audar.preview
AppName=Audar Capture Preview
AppPublisher=AudarAI
AppVersion={#Version}
VersionInfoVersion={#Version}.0
DefaultDirName={localappdata}\Programs\Audar Capture Preview
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DisableProgramGroupPage=yes
UninstallDisplayIcon={app}\audar.exe
Compression=lzma2
SolidCompression=yes
OutputDir=..\out
OutputBaseFilename=Audar-Capture-{#Version}-windows-x64-unsigned-preview
[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
[Icons]
Name: "{userprograms}\Audar Capture Preview"; Filename: "{app}\audar.exe"
