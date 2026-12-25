# Setup.exe dosyaları geçici klasöre açıp bunu çalıştırır. Kurulumu Kur.bat ile aynı kod yapar.
try {
    . (Join-Path (Split-Path $PSScriptRoot -Parent) 'IskambilStudio_Bakim_Araci.ps1')
    Install-BakimAraci
    exit 0
} catch {
    Set-Content -LiteralPath (Join-Path $env:TEMP 'IskambilBakim-kurulum-hata.txt') -Value $_.Exception.Message -Encoding UTF8
    exit 1
}
