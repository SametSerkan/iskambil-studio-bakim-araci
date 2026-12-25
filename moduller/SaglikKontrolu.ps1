# Sağlık kontrolü

# Sağlık kontrolünün verileri. Okunamayan alan $null kalır; hiçbir ayarı değiştirmez.
function Get-SaglikVerisi {
    $v = @{ Diskler = @(); KapaliDuvar = $null; SorunluAygitlar = $null }
    try {
        $disk = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'" -ErrorAction Stop
        $v.BosOran = [int](100 * $disk.FreeSpace / $disk.Size); $v.BosBayt = [double]$disk.FreeSpace
    } catch { }
    try {
        $v.Diskler = @(Get-DiskSagligi | ForEach-Object {
                $d = Get-DiskDegerlendirmesi $_
                @{ Ad = $_.Ad; Seviye = $d.Seviye; Metin = $d.Metin }
            })
    } catch { }
    try {
        $mp = Get-MpComputerStatus -ErrorAction Stop
        $v.Antivirus = 'Windows Defender'; $v.AntivirusAcik = [bool]$mp.RealTimeProtectionEnabled
        $v.TanimYasi = [int]$mp.AntivirusSignatureAge
    } catch { }
    if (-not $v.AntivirusAcik) {
        # Başka bir antivirüs kuruluysa Defender'ın kapalı olması normaldir
        $diger = @(Get-CimInstance -Namespace 'root/SecurityCenter2' -ClassName AntiVirusProduct -ErrorAction SilentlyContinue |
                Where-Object { $_.displayName -notmatch 'Defender' -and ($_.productState -band 0x1000) })
        if ($diger.Count) { $v.Antivirus = $diger[0].displayName; $v.AntivirusAcik = $true; $v.TanimYasi = $null }
    }
    try { $v.KapaliDuvar = @(Get-NetFirewallProfile -ErrorAction Stop | Where-Object { "$($_.Enabled)" -eq 'False' } | ForEach-Object { $_.Name }) } catch { }
    $v.YenidenBaslatma = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or
        (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')
    try {
        # Kod 22: kullanıcının kendisi devre dışı bırakmış, sorun sayılmaz
        $v.SorunluAygitlar = @(Get-CimInstance -ClassName Win32_PnPEntity -Filter 'ConfigManagerErrorCode <> 0 AND ConfigManagerErrorCode <> 22' -ErrorAction Stop |
                ForEach-Object { if ($_.Name) { $_.Name } else { $_.DeviceID } })
    } catch { }
    try {
        $kayit = @(Get-CokmeKayitlari -Gun 30)
        $v.MaviEkran = @($kayit | Where-Object { $_.Tur -eq 'Mavi ekran' }).Count
        $v.Kapanma = @($kayit | Where-Object { $_.Tur -eq 'Beklenmedik kapanma' }).Count
    } catch { }
    try {
        $son = Get-HotFix -ErrorAction Stop | Where-Object { $_.InstalledOn } | Sort-Object InstalledOn -Descending | Select-Object -First 1
        if ($son) { $v.SonGuncellemeGun = [int]((Get-Date) - $son.InstalledOn).TotalDays }
    } catch { }
    try { $v.AcikKalmaGun = [int][math]::Floor(((Get-Date) - (Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime).TotalDays) } catch { }
    try {
        $w = Get-WindowsSurumBilgisi
        $v.DestekRengi = "$($w.Renk)"; $v.DestekMetni = $w.Kisa
    } catch { }
    return $v
}

function Get-SaglikSonuclari {
    param([hashtable]$Veri)
    function Sonuc($ad, $durum, $detay, $oneri = '') { [pscustomobject]@{ Ad = $ad; Durum = $durum; Detay = $detay; Oneri = $(if ($durum -eq 'İyi') { '' } else { $oneri }) } }

    if ($null -ne $Veri.BosOran) {
        $d = 'İyi'; if ($Veri.BosOran -lt 10) { $d = 'Sorun' } elseif ($Veri.BosOran -lt 20) { $d = 'Dikkat' }
        Sonuc 'Boş alan' $d ("%{0} boş ({1})" -f $Veri.BosOran, (Format-Boyut $Veri.BosBayt)) 'Temizlik bölümünde "Önce tara" ve "Büyük dosyaları bul"'
    }
    foreach ($k in @($Veri.Diskler)) {
        if (-not $k) { continue }
        $d = @('İyi', 'Dikkat', 'Sorun')[[int]$k.Seviye]
        Sonuc "Disk: $($k.Ad)" $d $k.Metin 'Önemli dosyalarınızı yedekleyin; Tanılama > Disk sağlığı'
    }
    if ($null -ne $Veri.AntivirusAcik) {
        if (-not $Veri.AntivirusAcik) { Sonuc 'Antivirüs' 'Sorun' 'Gerçek zamanlı koruma kapalı' 'Güvenlik > Windows Güvenliği''ni aç' }
        elseif ($Veri.TanimYasi -gt 7) { Sonuc 'Antivirüs' 'Dikkat' "Virüs tanımları $($Veri.TanimYasi) günlük" 'Güvenlik > Virüs tanımlarını güncelle' }
        else { Sonuc 'Antivirüs' 'İyi' "$($Veri.Antivirus) açık" }
    }
    if ($null -ne $Veri.KapaliDuvar) {
        if (@($Veri.KapaliDuvar).Count) { Sonuc 'Güvenlik duvarı' 'Dikkat' "Kapalı profil: $(@($Veri.KapaliDuvar) -join ', ')" 'Hızlı erişim > Güvenlik Duvarı' }
        else { Sonuc 'Güvenlik duvarı' 'İyi' 'Açık' }
    }
    if ($null -ne $Veri.YenidenBaslatma) {
        if ($Veri.YenidenBaslatma) { Sonuc 'Yeniden başlatma' 'Dikkat' 'Güncellemeler yeniden başlatma bekliyor' 'Bilgisayarı yeniden başlatın' }
        else { Sonuc 'Yeniden başlatma' 'İyi' 'Bekleyen yok' }
    }
    if ($null -ne $Veri.SorunluAygitlar) {
        $a = @($Veri.SorunluAygitlar)
        if ($a.Count) { Sonuc 'Aygıtlar' 'Dikkat' ("{0} aygıtta sorun: {1}" -f $a.Count, (($a | Select-Object -First 3) -join ', ')) 'Hızlı erişim > Aygıt Yöneticisi' }
        else { Sonuc 'Aygıtlar' 'İyi' 'Sorunlu aygıt yok' }
    }
    if ($null -ne $Veri.MaviEkran) {
        $d = 'İyi'; if ($Veri.MaviEkran -ge 3) { $d = 'Sorun' } elseif ($Veri.MaviEkran -ge 1 -or $Veri.Kapanma -ge 3) { $d = 'Dikkat' }
        Sonuc 'Çökmeler (30 gün)' $d ("{0} mavi ekran, {1} beklenmedik kapanma" -f $Veri.MaviEkran, [int]$Veri.Kapanma) 'Tanılama > Çökme geçmişi'
    }
    if ($null -ne $Veri.SonGuncellemeGun) {
        $d = 'İyi'; if ($Veri.SonGuncellemeGun -gt 45) { $d = 'Dikkat' }
        Sonuc 'Son güncelleme' $d "$($Veri.SonGuncellemeGun) gün önce" 'Güncellemeler > Windows güncellemeleri'
    }
    if ($Veri.DestekRengi) {
        $d = @{ Green = 'İyi'; Yellow = 'Dikkat'; Red = 'Sorun' }["$($Veri.DestekRengi)"]
        if ($d) { Sonuc 'Windows desteği' $d $Veri.DestekMetni 'Güncellemeler > Windows güncellemeleri' }
    }
    if ($null -ne $Veri.AcikKalmaGun -and $Veri.AcikKalmaGun -gt 14) {
        Sonuc 'Açık kalma süresi' 'Dikkat' "$($Veri.AcikKalmaGun) gündür kapatılmadı" 'Bilgisayarı yeniden başlatın'
    }
}

function Show-SaglikKontrolu {
    Write-Adim 'Sağlık kontrolü yapılıyor (hiçbir ayar değiştirilmez)'
    $sonuclar = @(Get-SaglikSonuclari (Get-SaglikVerisi))
    foreach ($s in $sonuclar) {
        $metin = "$($s.Ad): $($s.Detay)"
        if ($s.Oneri) { $metin += "  →  $($s.Oneri)" }
        if ($s.Durum -eq 'İyi') { Write-Basari $metin } elseif ($s.Durum -eq 'Dikkat') { Write-Uyari $metin } else { Write-Hata $metin }
    }
    $sorun = @($sonuclar | Where-Object { $_.Durum -eq 'Sorun' }).Count
    $dikkat = @($sonuclar | Where-Object { $_.Durum -eq 'Dikkat' }).Count
    if ($sorun + $dikkat -eq 0) { Write-Basari 'Genel durum iyi.' }
    else { Write-Bilgi "Genel durum: $sorun sorun, $dikkat dikkat edilmesi gereken konu." }
}
