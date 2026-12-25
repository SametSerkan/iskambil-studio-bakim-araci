# Sistem onarımı ve disk iyileştirme

function Invoke-SistemOnarimi {
    Invoke-OnlemNoktasi 'Sistem onarımı öncesi'
    Invoke-Harici -Dosya (Join-Path $script:Sys32 'dism.exe') -Arguman '/Online /Cleanup-Image /RestoreHealth' `
        -Aciklama 'DISM: Windows görüntüsü onarılıyor (internet gerekebilir, 10-30 dk sürebilir)'
    Write-Sonuc 'DISM onarımı'
    Invoke-Harici -Dosya (Join-Path $script:Sys32 'sfc.exe') -Arguman '/scannow' `
        -Aciklama 'SFC: Sistem dosyaları taranıyor ve onarılıyor'
    Write-Sonuc 'SFC taraması'
    Write-Bilgi "Ayrıntılı kayıtlar: $env:SystemRoot\Logs\CBS\CBS.log ve $env:SystemRoot\Logs\DISM\dism.log"
}

function Invoke-DiskOptimizasyonu {
    param([string]$Surucu = $env:SystemDrive)
    Invoke-Harici -Dosya (Join-Path $script:Sys32 'defrag.exe') -Arguman "$Surucu /O /U /V" `
        -Aciklama "Disk optimize ediliyor: $Surucu (SSD'de TRIM, HDD'de birleştirme)"
    Write-Sonuc 'Disk optimizasyonu'
}
