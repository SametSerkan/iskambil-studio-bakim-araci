# Windows, uygulama ve sürücü güncellemeleri

function Invoke-WindowsGuncelleme {
    param([switch]$Otomatik)
    Write-Adim 'Windows güncellemeleri aranıyor (birkaç dakika sürebilir)'
    try {
        $servis = Get-Service -Name wuauserv -ErrorAction Stop
        if ($servis.StartType -eq 'Disabled') {
            Write-Hata 'Windows Update hizmeti devre dışı bırakılmış, güncelleme yapılamıyor.'
            return
        }
        $oturum = New-Object -ComObject Microsoft.Update.Session
        $oturum.ClientApplicationID = $script:AracAdi
        $arayici = $oturum.CreateUpdateSearcher()
        $arama = $arayici.Search('IsInstalled=0 and IsHidden=0')
    } catch {
        Write-Hata "Güncelleme araması başarısız: $($_.Exception.Message)"
        return
    }

    $liste = @()
    foreach ($g in $arama.Updates) { $liste += $g }
    if ($liste.Count -eq 0) { Write-Basari 'Sistem güncel, yüklenecek güncelleme yok.'; return }

    Write-Bilgi "$($liste.Count) güncelleme bulundu:"
    for ($i = 0; $i -lt $liste.Count; $i++) {
        Write-Host ('   {0,2}. {1}  [{2}]' -f ($i + 1), $liste[$i].Title, (Format-Boyut $liste[$i].MaxDownloadSize))
        Write-Log "Bulunan güncelleme: $($liste[$i].Title)"
    }

    if ($Otomatik) {
        $secilen = $liste
    } else {
        Write-Host ''
        Write-Host '  Tümünü yüklemek için T, seçerek yüklemek için numaraları (örn: 1,3), vazgeçmek için Enter.'
        $c = Read-Secim
        if (-not $c) { Write-Bilgi 'Güncellemeler yüklenmedi.'; return }
        if ($c -match '^(t|tümü|tumu|hepsi|e|evet)$') {
            $secilen = $liste
        } else {
            $secilen = @()
            foreach ($p in ($c -split '[,; ]+')) {
                $n = 0
                if ([int]::TryParse($p, [ref]$n) -and $n -ge 1 -and $n -le $liste.Count) { $secilen += $liste[$n - 1] }
            }
            if ($secilen.Count -eq 0) { Write-Uyari 'Geçerli bir seçim yapılmadı.'; return }
        }
    }

    Invoke-OnlemNoktasi 'Windows güncellemeleri öncesi'
    $koleksiyon = New-Object -ComObject Microsoft.Update.UpdateColl
    foreach ($u in $secilen) {
        if (-not $u.EulaAccepted) { try { $u.AcceptEula() } catch { } }
        [void]$koleksiyon.Add($u)
    }

    try {
        Write-Adim "$($koleksiyon.Count) güncelleme indiriliyor"
        $indirici = $oturum.CreateUpdateDownloader()
        $indirici.Updates = $koleksiyon
        [void]$indirici.Download()

        Write-Adim 'Güncellemeler yükleniyor (bilgisayarı kapatmayın)'
        $yukleyici = $oturum.CreateUpdateInstaller()
        $yukleyici.Updates = $koleksiyon
        $sonuc = $yukleyici.Install()
    } catch {
        Write-Hata "Güncelleme yüklenemedi: $($_.Exception.Message)"
        return
    }

    $durumlar = @{ 0 = 'Başlamadı'; 1 = 'Devam ediyor'; 2 = 'Başarılı'; 3 = 'Hatalarla tamamlandı'; 4 = 'Başarısız'; 5 = 'İptal edildi' }
    Write-Host ''
    for ($i = 0; $i -lt $koleksiyon.Count; $i++) {
        $kod    = [int]$sonuc.GetUpdateResult($i).ResultCode
        $baslik = $koleksiyon.Item($i).Title
        if ($kod -eq 2)     { Write-Basari $baslik }
        elseif ($kod -eq 3) { Write-Uyari "$baslik ($($durumlar[$kod]))" }
        else                { Write-Hata "$baslik ($($durumlar[$kod]))" }
    }

    if ($sonuc.RebootRequired) {
        Write-Uyari 'Güncellemelerin tamamlanması için bilgisayarın yeniden başlatılması gerekiyor.'
        if (-not $Otomatik -and (Read-Onay 'Şimdi yeniden başlatılsın mı?')) {
            Write-Log 'Kullanıcı yeniden başlatmayı onayladı.'
            Restart-Computer -Force
        }
    }
}

function Test-Winget {
    if (Get-Command winget.exe -ErrorAction SilentlyContinue) { return $true }
    Write-Hata "winget bulunamadı. Microsoft Store'dan `"Uygulama Yükleyicisi`" (App Installer) uygulamasını yükleyin veya güncelleyin."
    return $false
}

function Update-WingetUygulamalari {
    if (-not (Test-Winget)) { return }
    Invoke-Harici -Dosya 'winget.exe' -Arguman 'upgrade --all --accept-source-agreements --accept-package-agreements' `
        -Aciklama 'Tüm uygulamalar winget ile güncelleniyor'
    Write-Sonuc 'Uygulama güncellemesi'
}

function Install-WingetUygulamasi {
    param([string]$Arama)
    if (-not (Test-Winget)) { return }
    if (-not $Arama) { $Arama = (Read-Host '  Aranacak uygulama adı (örn: chrome, vlc, 7zip)').Trim() }
    $Arama = $Arama -replace '"', ''
    if (-not $Arama) { Write-Uyari 'Arama terimi girilmedi.'; return }
    Invoke-Harici -Dosya 'winget.exe' -Arguman "search `"$Arama`" --accept-source-agreements" -Aciklama "winget'te aranıyor: $Arama"
    Write-Host ''
    $kimlik = (Read-Host "  Yüklemek istediğiniz uygulamanın Kimlik (Id) değerini girin (vazgeçmek için Enter)").Trim() -replace '"', ''
    if (-not $kimlik) { Write-Bilgi 'Yükleme yapılmadı.'; return }
    Invoke-Harici -Dosya 'winget.exe' -Arguman "install --id `"$kimlik`" -e --accept-source-agreements --accept-package-agreements" `
        -Aciklama "Yükleniyor: $kimlik"
    Write-Sonuc "$kimlik yüklemesi"
}

function Find-YukluUygulama {
    $ad = (Read-Host '  Uygulama adı (tamamı veya bir kısmı)').Trim()
    if (-not $ad) { Write-Uyari 'Uygulama adı girilmedi.'; return }
    $yollar = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    $bulunan = @(Get-ItemProperty -Path $yollar -ErrorAction SilentlyContinue |
                 Where-Object { $_.DisplayName -and $_.DisplayName -like "*$ad*" } |
                 Select-Object @{ n = 'Uygulama'; e = { $_.DisplayName } },
                               @{ n = 'Sürüm'; e = { $_.DisplayVersion } },
                               @{ n = 'Yayıncı'; e = { $_.Publisher } } |
                 Sort-Object Uygulama -Unique)
    if ($bulunan.Count -gt 0) {
        Write-Basari "`"$ad`" ile eşleşen $($bulunan.Count) yüklü uygulama bulundu:"
        $bulunan | Format-Table -AutoSize | Out-Host
    } else {
        Write-Uyari "`"$ad`" yüklü görünmüyor."
        if (Read-Onay 'winget ile aranıp yüklensin mi?') { Install-WingetUygulamasi -Arama $ad }
    }
}

function Show-Suruculer {
    Write-Adim 'Microsoft dışı sürücüler (en eskiden yeniye, ilk 25)'
    Write-Bilgi 'Not: Eski tarih her zaman sorun demek değildir; birçok sürücü yıllarca güncel kalır.'
    try {
        $suruculer = @(Get-CimInstance -ClassName Win32_PnPSignedDriver -ErrorAction Stop |
                       Where-Object { $_.DeviceName -and $_.DriverDate -and $_.DriverProviderName -notmatch '^Microsoft' } |
                       Sort-Object DriverDate | Select-Object -First 25)
    } catch {
        Write-Hata "Sürücü listesi alınamadı: $($_.Exception.Message)"
        return
    }
    if ($suruculer.Count -eq 0) { Write-Bilgi 'Listelenecek sürücü bulunamadı.'; return }
    $suruculer | Select-Object @{ n = 'Aygıt'; e = { $_.DeviceName } },
                               @{ n = 'Sağlayıcı'; e = { $_.DriverProviderName } },
                               @{ n = 'Sürüm'; e = { $_.DriverVersion } },
                               @{ n = 'Tarih'; e = { $_.DriverDate.ToString('yyyy-MM-dd') } } |
        Format-Table -AutoSize | Out-Host
    if (Read-Onay "Windows Update'teki isteğe bağlı (sürücü) güncellemeler açılsın mı?") {
        Open-Hedef -Dosya 'ms-settings:windowsupdate-optionalupdates'
    }
}

function Restart-GuncellemeServisleri {
    Write-Adim 'Windows Update hizmetleri yeniden başlatılıyor'
    foreach ($s in @('wuauserv', 'bits', 'cryptsvc')) {
        try {
            Restart-Service -Name $s -Force -ErrorAction Stop
            Write-Basari "$s yeniden başlatıldı."
        } catch {
            Write-Uyari "$s yeniden başlatılamadı: $($_.Exception.Message)"
        }
    }
}
