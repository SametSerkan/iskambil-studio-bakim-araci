@echo off
rem WinDeck - cift tiklayarak acin
start "" "%SystemRoot%\System32\conhost.exe" powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0WingetYukleyici.ps1" -GizliKonsol
