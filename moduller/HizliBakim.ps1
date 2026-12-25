# Hızlı Bakım görevleri

function Get-HizliBakimGorevleri {
    return [ordered]@{
        '1' = @{ Ad = 'Geçici dosyalar ve çöp kutusu'; Aciklama = 'Geçici dosyaları siler, Geri Dönüşüm Kutusu''nu boşaltır'; Oneri = $true;    Is = { [void](Invoke-GeciciDosyaTemizligi); [void](Invoke-GeriDonusumTemizligi) } }
        '2' = @{ Ad = 'Update önbelleği ve eski loglar'; Aciklama = 'Eski güncelleme dosyalarını ve logları siler'; Oneri = $true;   Is = { [void](Invoke-GuncellemeOnbellekTemizligi); [void](Invoke-LogTemizligi) } }
        '3' = @{ Ad = 'Otomatik Disk Temizleme'; Aciklama = 'Windows''un kendi temizlik aracını çalıştırır'; Oneri = $true;                   Is = { [void](Invoke-OtomatikDiskTemizleme) } }
        '4' = @{ Ad = 'DNS önbelleğini temizle'; Aciklama = 'Sitelerin açılmasıyla ilgili küçük sorunları giderir'; Oneri = $true;                   Is = { Invoke-Harici -Dosya 'ipconfig.exe' -Arguman '/flushdns'; Write-Sonuc 'DNS önbelleği temizliği' } }
        '5' = @{ Ad = 'Sistem onarımı (DISM + SFC)'; Aciklama = 'Bozuk Windows dosyalarını onarır (20-40 dk)';   Is = { Invoke-SistemOnarimi } }
        '6' = @{ Ad = 'Disk optimizasyonu'; Aciklama = 'Diski hızlandırır (SSD: TRIM, HDD: birleştirme)';     Is = { Invoke-DiskOptimizasyonu } }
        '7' = @{ Ad = 'Windows güncellemeleri'; Aciklama = 'Bekleyen tüm güncellemeleri indirip yükler';            Is = { Invoke-WindowsGuncelleme -Otomatik } }
        '8' = @{ Ad = 'Uygulamaları güncelle'; Aciklama = 'Tüm programları winget ile günceller';            Is = { Update-WingetUygulamalari } }
        '9' = @{ Ad = 'Virüs taraması'; Aciklama = 'Defender ile hızlı tarama yapar';                     Is = { Start-DefenderTaramasi -Tur QuickScan } }
    }
}




$script:OsAdi = 'Windows'
$script:AcilisZamani = $null
try {
    $osBilgi = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
    $script:OsAdi = ($osBilgi.Caption -replace '^Microsoft\s+', '').Trim()
    $script:AcilisZamani = $osBilgi.LastBootUpTime
} catch { }
$script:WinDestek = Get-WindowsSurumBilgisi
