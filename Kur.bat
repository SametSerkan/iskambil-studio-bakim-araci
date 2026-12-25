@echo off
rem Iskambil Studio Bakim Araci kurulumu. Guncellemek icin de bu dosyayi calistirin.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0moduller\Kur.ps1"
if errorlevel 1 pause
