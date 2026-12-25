# Küçük araçlar: sorunlu aygıtlar, yazıcı kuyruğu, simge onarımı, çevrimdışı tarama, güncelleme kaldırma

function Get-AygitHataAciklamasi {
    param([int]$Kod)
    $surucu = 'Üreticinin sitesinden sürücüyü indirip kurun veya Güncellemeler > Windows güncellemeleri''ni çalıştırın.'
    $yeniden = 'Bilgisayarı yeniden başlatın; sürmezse aygıtı Aygıt Yöneticisi''nden kaldırıp yeniden tarayın.'
    $tablo = @{
        1  = @('Aygıt doğru yapılandırılmamış', $surucu)
        3  = @('Sürücü bozuk olabilir veya bellek yetersiz', $surucu)
        10 = @('Aygıt başlatılamıyor', $surucu)
        12 = @('Aygıt için boş kaynak kalmamış', 'Kullanmadığınız donanımı çıkarın veya BIOS ayarlarını kontrol edin.')
        14 = @('Aygıtın çalışması için yeniden başlatma gerekiyor', 'Bilgisayarı yeniden başlatın.')
        18 = @('Sürücü yeniden kurulmalı', $surucu)
        19 = @('Kayıt defterindeki aygıt bilgisi bozuk', $yeniden)
        21 = @('Windows aygıtı kaldırıyor', 'Bilgisayarı yeniden başlatın.')
        22 = @('Aygıt devre dışı bırakılmış', 'Kullanacaksanız Aygıt Yöneticisi''nden etkinleştirin.')
        24 = @('Aygıt takılı değil veya düzgün çalışmıyor', 'Kabloyu ve bağlantıyı kontrol edin.')
        28 = @('Sürücü kurulu değil', $surucu)
        31 = @('Windows sürücüyü yükleyemiyor', $surucu)
        32 = @('Sürücü hizmeti devre dışı', $surucu)
        37 = @('Sürücü başlatılamadı', $surucu)
        39 = @('Sürücü dosyası eksik veya bozuk', $surucu)
        43 = @('Aygıt sorun bildirdiği için durduruldu', 'Aygıtı çıkarıp başka bir porta takın; kabloyu değiştirin. Sürerse aygıtın kendisi arızalı olabilir.')
        45 = @('Aygıt şu anda bağlı değil', 'Kullanacaksanız yeniden takın.')
        48 = @('Sürücü Windows tarafından engellenmiş', $surucu)
        52 = @('Sürücünün dijital imzası doğrulanamıyor', $surucu)
    }
    $k = $tablo[$Kod]
    if (-not $k) { $k = @('Aygıt bir hata bildiriyor', $yeniden) }
    return [pscustomobject]@{ Anlam = $k[0]; Oneri = $k[1] }
}

function Show-SorunluAygitlar {
    Write-Adim 'Sorunlu aygıtlar'
    $liste = @(Get-CimInstance -ClassName Win32_PnPEntity -Filter 'ConfigManagerErrorCode <> 0' -ErrorAction SilentlyContinue)
    if (-not $liste.Count) { Write-Basari 'Hata veren aygıt yok.'; return }
    foreach ($a in $liste) {
        $ad = $a.Name; if (-not $ad) { $ad = $a.DeviceID }
        $h = Get-AygitHataAciklamasi $a.ConfigManagerErrorCode
        Write-Uyari "$ad — kod $($a.ConfigManagerErrorCode): $($h.Anlam)"
        Write-Bilgi "Öneri: $($h.Oneri)"
    }
    if (Read-Onay 'Aygıtlar yeniden taransın mı?') {
        Invoke-Harici -Dosya (Join-Path $script:Sys32 'pnputil.exe') -Arguman '/scan-devices' -Aciklama 'Aygıtlar yeniden taranıyor'
        Write-Sonuc 'Aygıt taraması'
    }
}

function Get-YaziciKuyrukKlasoru {
    $k = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Print\Printers' -ErrorAction SilentlyContinue).DefaultSpoolDirectory
    if ($k) { return $k }
    return Join-Path $env:SystemRoot 'System32\spool\PRINTERS'
}

function Clear-YaziciKuyrugu {
    param([string]$Klasor = (Get-YaziciKuyrukKlasoru))
    Write-Adim 'Yazıcı kuyruğu temizleniyor'
    # Yalnızca kuyruk dosyaları: klasör başka bir yere ayarlanmışsa diğer dosyalara dokunulmaz
    $bul = { @(Get-ChildItem -LiteralPath $Klasor -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.Extension -eq '.spl' -or $_.Extension -eq '.shd' }) }
    if (-not (& $bul).Count) { Write-Basari 'Yazıcı kuyruğunda bekleyen iş yok.'; return }
    try {
        $hizmet = Get-Service -Name spooler -ErrorAction Stop
        $bagimli = @($hizmet.DependentServices | Where-Object { "$($_.Status)" -eq 'Running' } | ForEach-Object { $_.Name })
        Stop-Service -Name spooler -Force -ErrorAction Stop
    } catch { Write-Hata "Yazdırma hizmeti durdurulamadı, hiçbir şey silinmedi: $($_.Exception.Message)"; return }
    try {
        $dosyalar = & $bul
        foreach ($d in $dosyalar) { Remove-Item -LiteralPath $d.FullName -Force -ErrorAction SilentlyContinue }
        $kalan = (& $bul).Count
        Write-Basari "$($dosyalar.Count - $kalan) kuyruk dosyası silindi."
        if ($kalan) { Write-Uyari "$kalan dosya silinemedi; bilgisayarı yeniden başlatıp tekrar deneyin." }
    } finally {
        foreach ($ad in @('spooler') + $bagimli) {
            try { Start-Service -Name $ad -ErrorAction Stop } catch { Write-Hata "$ad hizmeti başlatılamadı: $($_.Exception.Message)" }
        }
    }
}

# Simge ve küçük resim önbelleğini siler; Windows yeniden oluşturur
function Repair-Simgeler {
    param([string]$Yerel = $env:LOCALAPPDATA)
    Write-Adim 'Simge önbelleği yenileniyor (görev çubuğu bir an kaybolur)'
    $bul = {
        @(Get-ChildItem -LiteralPath (Join-Path $Yerel 'Microsoft\Windows\Explorer') -File -Force -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -like 'iconcache_*.db' -or $_.Name -like 'thumbcache_*.db' })
        @(Get-Item -LiteralPath (Join-Path $Yerel 'IconCache.db') -Force -ErrorAction SilentlyContinue)
    }
    Get-Process -Name explorer -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    # Explorer hemen geri gelip dosyaları kilitleyebilir; birkaç kez denenir
    for ($i = 0; $i -lt 5; $i++) {
        foreach ($d in @(& $bul)) { Remove-Item -LiteralPath $d.FullName -Force -ErrorAction SilentlyContinue }
        if (-not @(& $bul).Count) { break }
        Start-Sleep -Milliseconds 300
    }
    for ($i = 0; $i -lt 10 -and -not (Get-Process -Name explorer -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Milliseconds 500 }
    if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) { Start-Process -FilePath 'explorer.exe' }
    $kalan = @(& $bul).Count
    if ($kalan) { Write-Uyari "Simge önbelleğinin $kalan dosyası kullanımda olduğu için silinemedi; yeniden başlatıp tekrar deneyin." }
    else { Write-Basari 'Simge önbelleği yenilendi.' }
}

function Start-CevrimdisiTarama {
    if (-not (Test-Defender)) { return }
    Write-Adim 'Defender çevrimdışı taraması: bilgisayar yeniden başlayacak'
    try { Start-MpWDOScan -ErrorAction Stop; Write-Basari 'Çevrimdışı tarama başlatıldı.' }
    catch { Write-Hata "Başlatılamadı: $($_.Exception.Message)" }
}

# Kurulu toplu, .NET ve KB güncelleştirmeleri, yeniden eskiye. Hizmet yığını güncelleştirmesi kaldırılamaz.
function Get-KaldirilabilirGuncellemeler {
    $liste = foreach ($p in @(Get-WindowsPackage -Online -ErrorAction Stop)) {
        if ("$($p.PackageState)" -ne 'Installed') { continue }
        $surum = ($p.PackageName -split '~')[-1]
        if ($p.PackageName -like 'Package_for_RollupFix~*') { $ad = 'Windows toplu güncelleştirmesi ({0})' -f ($surum -replace '^(\d+\.\d+).*$', '$1') }
        elseif ($p.PackageName -like 'Package_for_DotNetRollup*') { $ad = ".NET Framework güncelleştirmesi ($surum)" }
        elseif ($p.PackageName -match '^Package_for_(KB\d+)~') { $ad = $Matches[1] }
        else { continue }
        [pscustomobject]@{ Ad = $ad; Paket = $p.PackageName; Tarih = $p.InstallTime }
    }
    return @($liste | Sort-Object Tarih -Descending)
}

function Remove-Guncelleme {
    Write-Adim 'Kurulu güncellemeler okunuyor'
    try { $liste = @(Get-KaldirilabilirGuncellemeler) }
    catch { Write-Hata "Güncellemeler okunamadı: $($_.Exception.Message)"; return }
    if (-not $liste.Count) { Write-Bilgi 'Kaldırılabilecek güncelleme bulunamadı.'; return }
    for ($i = 0; $i -lt $liste.Count; $i++) {
        Write-Host ('   {0,2}. {1:dd.MM.yyyy}  {2}' -f ($i + 1), $liste[$i].Tarih, $liste[$i].Ad)
    }
    $n = 0
    $c = Read-Secim 'Kaldırılacak güncellemenin numarası (vazgeçmek için boş bırakın)'
    if (-not [int]::TryParse($c, [ref]$n) -or $n -lt 1 -or $n -gt $liste.Count) { Write-Bilgi 'Hiçbir güncelleme kaldırılmadı.'; return }
    $g = $liste[$n - 1]
    if (-not (Read-Onay "$($g.Ad) kaldırılsın mı? Güvenlik güncellemesini kaldırmak bilgisayarı korumasız bırakabilir.")) { return }
    Invoke-OnlemNoktasi 'Güncelleme kaldırma öncesi'
    Invoke-Harici -Dosya (Join-Path $script:Sys32 'dism.exe') -Arguman "/Online /Remove-Package /PackageName:$($g.Paket) /NoRestart" -Aciklama "$($g.Ad) kaldırılıyor"
    if ($script:SonKod -eq 0) { Write-Basari "$($g.Ad) kaldırıldı." }
    elseif ($script:SonKod -eq 3010) { Write-Basari "$($g.Ad) kaldırıldı; tamamlanması için bilgisayarı yeniden başlatın." }
    else { Write-Hata "$($g.Ad) kaldırılamadı (kod $($script:SonKod)). Windows bazı güncellemelerin kaldırılmasına izin vermez." }
}
