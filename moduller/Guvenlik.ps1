# Defender taramaları ve güvenlik durumu

function Test-Defender {
    if (Get-Command Start-MpScan -ErrorAction SilentlyContinue) { return $true }
    Write-Hata 'Windows Defender komutları bulunamadı (başka bir antivirüs kullanılıyor olabilir).'
    return $false
}

function Start-DefenderTaramasi {
    param([ValidateSet('QuickScan', 'FullScan')][string]$Tur = 'QuickScan')
    if (-not (Test-Defender)) { return }
    $ad = 'Hızlı tarama'
    if ($Tur -eq 'FullScan') { $ad = 'Tam tarama' }
    Write-Adim "Windows Defender: $ad başlatıldı (bitene kadar bekleyin)"
    $baslangic = Get-Date
    try {
        Start-MpScan -ScanType $Tur -ErrorAction Stop
        Write-Basari "$ad tamamlandı."
        $tehditler = @(Get-MpThreatDetection -ErrorAction SilentlyContinue | Where-Object { $_.InitialDetectionTime -ge $baslangic })
        if ($tehditler.Count -gt 0) {
            Write-Uyari "$($tehditler.Count) tehdit algılandı! Ayrıntılar için Windows Güvenliği açılıyor."
            Open-Hedef -Dosya 'windowsdefender://threat'
        } else {
            Write-Basari 'Tehdit bulunmadı.'
        }
    } catch {
        Write-Hata "Tarama başarısız: $($_.Exception.Message)"
    }
}

function Show-GuvenlikDurumu {
    Write-Adim 'Güvenlik durumu'
    if (Get-Command Get-MpComputerStatus -ErrorAction SilentlyContinue) {
        try {
            $d = Get-MpComputerStatus -ErrorAction Stop
            $eh = { param($v) if ($v) { 'Açık' } else { 'KAPALI' } }
            Write-Host '  Windows Defender' -ForegroundColor White
            Write-Satir 'Antivirüs' (& $eh $d.AntivirusEnabled)
            Write-Satir 'Gerçek zamanlı koruma' (& $eh $d.RealTimeProtectionEnabled)
            Write-Satir 'İmza güncelleme tarihi' $d.AntivirusSignatureLastUpdated
            Write-Satir 'Son hızlı tarama' $d.QuickScanEndTime
            Write-Satir 'Son tam tarama' $(if ($d.FullScanEndTime) { $d.FullScanEndTime } else { 'Hiç yapılmamış' })
        } catch {
            Write-Uyari "Defender durumu alınamadı: $($_.Exception.Message)"
        }
    } else {
        Write-Uyari 'Windows Defender bilgisi alınamadı.'
    }
    Write-Host ''
    Write-Host '  Güvenlik Duvarı' -ForegroundColor White
    foreach ($p in @(Get-NetFirewallProfile -ErrorAction SilentlyContinue)) {
        Write-Satir $p.Name $(if ("$($p.Enabled)" -eq 'True') { 'Açık' } else { 'KAPALI' })
    }
}

function Show-AcikPortlar {
    Write-Adim 'Dinlenen (açık) TCP portları'
    $islemler = Get-IslemAdlari
    $portlar = @(Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue)
    if ($portlar.Count -eq 0) { Write-Bilgi 'Dinlenen port bulunamadı.'; return }
    $portlar | Sort-Object LocalPort, LocalAddress |
        Select-Object @{ n = 'Port'; e = { $_.LocalPort } },
                      @{ n = 'Adres'; e = { $_.LocalAddress } },
                      @{ n = 'Program'; e = { $islemler[[int]$_.OwningProcess] } },
                      @{ n = 'PID'; e = { $_.OwningProcess } } |
        Format-Table -AutoSize | Out-Host
    Write-Bilgi '0.0.0.0 veya :: adresinde dinlenen portlar ağdan erişilebilir olabilir.'
    Write-Log "Dinlenen port sayısı: $($portlar.Count)"
}
