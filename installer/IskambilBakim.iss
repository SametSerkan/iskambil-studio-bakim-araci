; IskambilBakim-Setup.exe (Inno Setup 6.3+). GitHub Actions derler: .github\workflows\kurulum.yml
; Dosyalar geçici klasöre açılır; kurma ve kaldırma işini aracın kendi kodu yapar.
#ifndef Surum
  #define Surum "1.3"
#endif

[Setup]
AppId=IskambilStudioBakimKurulum
AppName=İskambil Studio Bakım Aracı
AppVersion={#Surum}
AppPublisher=İskambil Studio
CreateAppDir=no
Uninstallable=no
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\dist
OutputBaseFilename=IskambilBakim-Setup
SetupIconFile=logo.ico
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "tr"; MessagesFile: "compiler:Languages\Turkish.isl"

[Files]
Source: "..\IskambilStudio_Bakim_Araci.ps1"; DestDir: "{tmp}\kaynak"
Source: "..\moduller\*"; DestDir: "{tmp}\kaynak\moduller"; Flags: recursesubdirs
Source: "..\WinDeck\*"; DestDir: "{tmp}\kaynak\WinDeck"; Flags: recursesubdirs
Source: "SetupKur.ps1"; DestDir: "{tmp}\kaynak\installer"
; GitHub'da önceden derlenen başlatıcı: bilgisayarda derleme yapılmaz
Source: "..\dist\baslatici.exe"; DestDir: "{tmp}\kaynak\hazir"

[Code]
var
  KurulumHatasi: Boolean;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Kod: Integer;
begin
  if CurStep <> ssPostInstall then exit;
  if not Exec(ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe'),
    '-NoProfile -ExecutionPolicy Bypass -File "' + ExpandConstant('{tmp}\kaynak\installer\SetupKur.ps1') + '"',
    '', SW_HIDE, ewWaitUntilTerminated, Kod) or (Kod <> 0) then
  begin
    KurulumHatasi := True;
    MsgBox('Kurulum yapılamadı. Ayrıntı: %TEMP%\IskambilBakim-kurulum-hata.txt', mbCriticalError, MB_OK);
  end;
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if (CurPageID = wpFinished) and KurulumHatasi then
    WizardForm.FinishedLabel.Caption := 'Kurulum yapılamadı.';
end;

function GetCustomSetupExitCode: Integer;
begin
  if KurulumHatasi then Result := 1 else Result := 0;
end;
