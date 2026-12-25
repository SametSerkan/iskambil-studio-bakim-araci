@echo off
rem Iskambil Studio Bakim Araci baslatici
rem Bu dosyayi IskambilStudio_Bakim_Araci.ps1 ve moduller klasoru ile AYNI klasorde tutun ve cift tiklayin.
cd /d "%~dp0"
set "CP_KLASOR=%~dp0"
if not exist "%~dp0IskambilStudio_Bakim_Araci.ps1" (
    echo IskambilStudio_Bakim_Araci.ps1 bu klasorde bulunamadi.
    pause
    exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Get-ChildItem -LiteralPath $env:CP_KLASOR -Filter *.ps1 -Recurse | Unblock-File -ErrorAction SilentlyContinue"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0IskambilStudio_Bakim_Araci.ps1"
if errorlevel 1 pause
