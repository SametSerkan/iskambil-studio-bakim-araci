# Disk sağlığı

function Get-DiskSagligi {
    $sonuc = @()
    foreach ($d in @(Get-PhysicalDisk -ErrorAction SilentlyContinue | Sort-Object DeviceId)) {
        $s = $null
        try { $s = $d | Get-StorageReliabilityCounter -ErrorAction Stop } catch { }
        $sicaklik = $null
        if ($s -and $s.Temperature -gt 0) { $sicaklik = [int]$s.Temperature }
        $maxSicaklik = $null
        if ($s -and $s.TemperatureMax -gt 0) { $maxSicaklik = [int]$s.TemperatureMax }
        $sonuc += [pscustomobject]@{
            Ad          = "$($d.FriendlyName)".Trim()
            DiskNo      = "$($d.DeviceId)"
            Tur         = "$($d.MediaType)"
            Baglanti    = "$($d.BusType)"
            Boyut       = [double]$d.Size
            Saglik      = "$($d.HealthStatus)"
            Sicaklik    = $sicaklik
            MaxSicaklik = $maxSicaklik
            Asinma      = $(if ($s) { $s.Wear } else { $null })
            OkumaHatasi = $(if ($s) { $s.ReadErrorsUncorrected } else { $null })
            YazmaHatasi = $(if ($s) { $s.WriteErrorsUncorrected } else { $null })
            CalismaSaati = $(if ($s) { $s.PowerOnHours } else { $null })
        }
    }
    return $sonuc
}

function Get-DiskDegerlendirmesi {
    param($Disk)
    $sorunlar = @()
    $seviye = 0   # 0 iyi, 1 dikkat, 2 kötü
    if ($Disk.Saglik -eq 'Unhealthy') { $sorunlar += 'Windows diski SAĞLIKSIZ olarak bildiriyor'; $seviye = 2 }
    elseif ($Disk.Saglik -eq 'Warning') { $sorunlar += 'Windows disk için uyarı veriyor'; $seviye = [math]::Max($seviye, 1) }
    if ($Disk.OkumaHatasi -gt 0 -or $Disk.YazmaHatasi -gt 0) { $sorunlar += 'Düzeltilemeyen okuma/yazma hataları var'; $seviye = 2 }
    if ($Disk.Asinma -ge 95) { $sorunlar += 'SSD ömrünün sonuna gelmiş'; $seviye = 2 }
    elseif ($Disk.Asinma -ge 80) { $sorunlar += 'SSD ömrünün büyük kısmı kullanılmış'; $seviye = [math]::Max($seviye, 1) }
    if ($Disk.Sicaklik -ge 70) { $sorunlar += 'Disk çok sıcak'; $seviye = [math]::Max($seviye, 1) }
    elseif ($Disk.Sicaklik -ge 60) { $sorunlar += 'Disk sıcaklığı yüksek'; $seviye = [math]::Max($seviye, 1) }
    $metin = 'Disk sağlıklı görünüyor.'
    if ($sorunlar.Count) { $metin = $sorunlar -join '; ' }
    return [pscustomobject]@{ Seviye = $seviye; Metin = $metin }
}

function Show-DiskSagligi {
    Write-Adim 'Disk sağlığı (SMART)'
    $diskler = Get-DiskSagligi
    if ($diskler.Count -eq 0) { Write-Uyari 'Fiziksel disk bilgisi alınamadı.'; return }
    $saglikTr = @{ Healthy = 'Sağlıklı'; Warning = 'Uyarı'; Unhealthy = 'SAĞLIKSIZ' }
    foreach ($d in $diskler) {
        $deg = Get-DiskDegerlendirmesi $d
        $renk = @('Green', 'Yellow', 'Red')[$deg.Seviye]
        Write-Host ''
        Write-Host ("  {0}" -f $d.Ad) -NoNewline -ForegroundColor White
        Write-Host ("   {0} · {1} · {2}" -f $d.Tur, $d.Baglanti, (Format-Boyut $d.Boyut)) -ForegroundColor DarkGray
        $sTr = $saglikTr[$d.Saglik]; if (-not $sTr) { $sTr = $d.Saglik }
        Write-Host ('    {0,-24}' -f 'Windows sağlık durumu') -NoNewline -ForegroundColor DarkGray
        Write-Host $sTr -ForegroundColor $renk
        if ($d.Sicaklik) {
            $t = "$($d.Sicaklik) °C"
            if ($d.MaxSicaklik) { $t += "  (şimdiye kadarki en yüksek: $($d.MaxSicaklik) °C)" }
            Write-Satir 'Sıcaklık' $t
        } else { Write-Satir 'Sıcaklık' 'Disk bu bilgiyi vermiyor' }
        if ($null -ne $d.Asinma) { Write-Satir 'Kullanılan ömür' "%$($d.Asinma)" }
        if ($null -ne $d.OkumaHatasi) { Write-Satir 'Düzeltilemeyen hata' ("okuma {0} / yazma {1}" -f $d.OkumaHatasi, [int]$d.YazmaHatasi) }
        if ($d.CalismaSaati) { Write-Satir 'Toplam çalışma süresi' ("{0:N0} saat (~{1:N0} gün)" -f $d.CalismaSaati, ($d.CalismaSaati / 24)) }
        Write-Host ('    {0,-24}' -f 'Değerlendirme') -NoNewline -ForegroundColor DarkGray
        Write-Host $deg.Metin -ForegroundColor $renk
        Write-Log ("Disk sağlığı: {0} | {1} | {2}" -f $d.Ad, $d.Saglik, $deg.Metin)
    }
    Write-Host ''
    Write-Bilgi 'Kırmızı uyarı varsa önemli dosyalarınızı hemen yedekleyin.'
}
