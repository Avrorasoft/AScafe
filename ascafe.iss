; Script de Inno Setup Profesional para AScafe - Avrora Soft - Vibola LLC

[Setup]
AppName=AScafe POS
AppVersion=1.0.0
AppPublisher=Avrora Soft - Vibola LLC
AppPublisherURL=https://github.com/Avrorasoft
AppSupportURL=https://github.com/Avrorasoft
AppUpdatesURL=https://github.com/Avrorasoft
AppCopyright=Copyright (C) 2026 Avrora Soft - Vibola LLC
VersionInfoCompany=Avrora Soft - Vibola LLC
DefaultDirName={autopf}\AvroraSoft\AScafe
DefaultGroupName=Avrora Soft - Vibola LLC\AScafe
AllowNoIcons=yes
OutputDir=C:\AScafe-vibola\installer_output
OutputBaseFilename=AScafe_Setup_v1.0.0
Compression=lzma
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=admin
LicenseFile=C:\AScafe-vibola\licencia.txt
SetupIconFile=C:\AScafe-vibola\app_icon.ico

[Languages]
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"

[Dirs]
; Garantiza permisos de lectura y escritura para la base de datos SQLite y archivos de licencia .av locales
Name: "{app}"; Permissions: users-modify

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
; Archivo ejecutable principal y todas las dependencias de la compilacion Release de Flutter
Source: "C:\AScafe-vibola\build\windows\x64\runner\Release\ascafe.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "C:\AScafe-vibola\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\AScafe"; Filename: "{app}\ascafe.exe"; IconFilename: "{app}\ascafe.exe"
Name: "{group}\Sitio Web Avrora Soft - Vibola LLC"; Filename: "https://github.com/Avrorasoft"
Name: "{group}\Desinstalar AScafe"; Filename: "{uninstallexe}"
Name: "{autodesktop}\AScafe"; Filename: "{app}\ascafe.exe"; Tasks: desktopicon; IconFilename: "{app}\ascafe.exe"

[Run]
Filename: "{app}\ascafe.exe"; Description: "Iniciar AScafe ahora"; Flags: nowait postinstall skipifsilent

[Code]
procedure InitializeWizard();
begin
  WizardForm.Caption := 'Instalador de AScafe — Avrora Soft - Vibola LLC';
  WizardForm.WelcomeLabel1.Caption := 'Bienvenido al asistente de instalación de AScafe';
  WizardForm.WelcomeLabel2.Caption := 'Este programa instalará AScafe en su equipo.%n%nDesarrollado oficialmente por Avrora Soft - Vibola LLC.';
end;