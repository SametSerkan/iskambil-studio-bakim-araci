# HTML sistem raporu

function ConvertTo-HtmlMetin { param($Deger) return [System.Net.WebUtility]::HtmlEncode("$Deger") }

function ConvertTo-HtmlTablo {
    param([object[]]$Satirlar)
    if (-not $Satirlar -or $Satirlar.Count -eq 0) { return '<p class="bos">Kayıt yok.</p>' }
    $alanlar = $Satirlar[0].PSObject.Properties.Name
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('<table><thead><tr>')
    foreach ($a in $alanlar) { [void]$sb.Append("<th>$(ConvertTo-HtmlMetin $a)</th>") }
    [void]$sb.Append('</tr></thead><tbody>')
    foreach ($s in $Satirlar) {
        [void]$sb.Append('<tr>')
        foreach ($a in $alanlar) { [void]$sb.Append("<td>$(ConvertTo-HtmlMetin $s.$a)</td>") }
        [void]$sb.Append('</tr>')
    }
    [void]$sb.Append('</tbody></table>')
    return $sb.ToString()
}

function ConvertTo-HtmlRozet {
    param([string]$Metin, [string]$Seviye = 'iyi')
    return "<span class=""rozet $Seviye"">$(ConvertTo-HtmlMetin $Metin)</span>"
}

function New-SistemRaporu {
    Write-Adim 'Sistem raporu hazırlanıyor (bir dakika sürebilir)'
    $bolumler = New-Object System.Collections.Generic.List[string]
    $tarih = Get-Date

    # Genel
    Write-Bilgi 'Genel bilgiler toplanıyor...'
    $os  = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction SilentlyContinue
    $cs  = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction SilentlyContinue
    $w   = $script:WinDestek
    $lis = Get-LisansBilgisi
    $destekSeviye = @{ Green = 'iyi'; Yellow = 'dikkat'; Red = 'kotu'; DarkGray = 'notr' }[$w.Renk]
    $acikSure = ''
    if ($os) { $f = (Get-Date) - $os.LastBootUpTime; $acikSure = '{0} gün {1} saat' -f $f.Days, $f.Hours }
    $lisansHtml = '-'
    if ($lis) { $lisansHtml = ConvertTo-HtmlRozet $lis.Durum $(if ($lis.Etkin) { 'iyi' } else { 'kotu' }) }
    $bolumler.Add(@"
<h2>Genel</h2>
<table class="anahtar">
<tr><th>Bilgisayar adı</th><td>$(ConvertTo-HtmlMetin $env:COMPUTERNAME)</td></tr>
<tr><th>Kullanıcı</th><td>$(ConvertTo-HtmlMetin $env:USERNAME)</td></tr>
<tr><th>Üretici / Model</th><td>$(ConvertTo-HtmlMetin ("{0} / {1}" -f $cs.Manufacturer, $cs.Model))</td></tr>
<tr><th>Windows</th><td>$(ConvertTo-HtmlMetin ("{0} {1} (derleme {2})" -f $w.Urun, $w.Surum, $w.Derleme))</td></tr>
<tr><th>Destek durumu</th><td>$(ConvertTo-HtmlRozet $w.Kisa $destekSeviye)</td></tr>
<tr><th>Lisans</th><td>$lisansHtml</td></tr>
<tr><th>Açık kalma süresi</th><td>$(ConvertTo-HtmlMetin $acikSure)</td></tr>
</table>
"@)

    # Donanım
    Write-Bilgi 'Donanım bilgileri toplanıyor...'
    $cpu  = Get-CimInstance -ClassName Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
    $ram  = @(Get-CimInstance -ClassName Win32_PhysicalMemory -ErrorAction SilentlyContinue)
    $gpu  = @(Get-CimInstance -ClassName Win32_VideoController -ErrorAction SilentlyContinue)
    $kart = Get-CimInstance -ClassName Win32_BaseBoard -ErrorAction SilentlyContinue | Select-Object -First 1
    $bios = Get-CimInstance -ClassName Win32_BIOS -ErrorAction SilentlyContinue | Select-Object -First 1
    $ramToplam = ($ram | Measure-Object -Property Capacity -Sum).Sum
    $bolumler.Add(@"
<h2>Donanım</h2>
<table class="anahtar">
<tr><th>İşlemci</th><td>$(ConvertTo-HtmlMetin ("{0} ({1} çekirdek / {2} iş parçacığı)" -f "$($cpu.Name)".Trim(), $cpu.NumberOfCores, $cpu.NumberOfLogicalProcessors))</td></tr>
<tr><th>Bellek (RAM)</th><td>$(ConvertTo-HtmlMetin ("{0}, {1} modül" -f (Format-Boyut $ramToplam), $ram.Count))</td></tr>
<tr><th>Anakart</th><td>$(ConvertTo-HtmlMetin ("{0} {1}" -f $kart.Manufacturer, $kart.Product))</td></tr>
<tr><th>BIOS</th><td>$(ConvertTo-HtmlMetin ("{0} ({1:dd.MM.yyyy})" -f $bios.SMBIOSBIOSVersion, $bios.ReleaseDate))</td></tr>
</table>
<h3>Bellek modülleri</h3>
$(ConvertTo-HtmlTablo @($ram | ForEach-Object { [pscustomobject]@{ 'Yuva' = $_.DeviceLocator; 'Boyut' = (Format-Boyut $_.Capacity); 'Hız (MHz)' = $_.Speed; 'Üretici' = "$($_.Manufacturer)".Trim(); 'Parça no' = "$($_.PartNumber)".Trim() } }))
<h3>Ekran kartları</h3>
$(ConvertTo-HtmlTablo @($gpu | ForEach-Object { [pscustomobject]@{ 'Ekran kartı' = $_.Name; 'Sürücü sürümü' = $_.DriverVersion; 'Sürücü tarihi' = ('{0:dd.MM.yyyy}' -f $_.DriverDate) } }))
"@)

    # Diskler
    Write-Bilgi 'Disk bilgileri toplanıyor...'
    $diskSatirlari = foreach ($d in Get-DiskSagligi) {
        $deg = Get-DiskDegerlendirmesi $d
        [pscustomobject]@{
            'Disk' = $d.Ad; 'Tür' = "$($d.Tur) / $($d.Baglanti)"; 'Boyut' = (Format-Boyut $d.Boyut)
            'Sağlık' = $d.Saglik; 'Sıcaklık' = $(if ($d.Sicaklik) { "$($d.Sicaklik) °C" } else { '-' })
            'Kullanılan ömür' = $(if ($null -ne $d.Asinma) { "%$($d.Asinma)" } else { '-' })
            'Değerlendirme' = $deg.Metin
        }
    }
    $birimler = foreach ($v in @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction SilentlyContinue)) {
        [pscustomobject]@{
            'Sürücü' = $v.DeviceID; 'Etiket' = $v.VolumeName; 'Toplam' = (Format-Boyut $v.Size); 'Boş' = (Format-Boyut $v.FreeSpace)
            'Doluluk' = $(if ($v.Size) { '%{0:N0}' -f ((1 - $v.FreeSpace / $v.Size) * 100) } else { '-' })
        }
    }
    $bolumler.Add("<h2>Diskler</h2><h3>Fiziksel diskler</h3>$(ConvertTo-HtmlTablo @($diskSatirlari))<h3>Sürücüler</h3>$(ConvertTo-HtmlTablo @($birimler))")

    # Pil
    $pil = Get-PilSagligi
    if ($pil -and $pil.Saglik) {
        $seviye = 'iyi'; if ($pil.Saglik -lt 50) { $seviye = 'kotu' } elseif ($pil.Saglik -lt 75) { $seviye = 'dikkat' }
        $bolumler.Add("<h2>Pil</h2><table class=""anahtar""><tr><th>Pil sağlığı</th><td>$(ConvertTo-HtmlRozet ("%{0}" -f $pil.Saglik) $seviye)</td></tr><tr><th>Kapasite</th><td>$(ConvertTo-HtmlMetin ("{0:N0} / {1:N0} mWh" -f $pil.Tam, $pil.Tasarim))</td></tr></table>")
    }

    # Ağ
    Write-Bilgi 'Ağ bilgileri toplanıyor...'
    $ag = foreach ($k in @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object Status -eq 'Up')) {
        [pscustomobject]@{
            'Bağlantı' = $k.Name; 'Ağ kartı' = $k.InterfaceDescription; 'MAC' = $k.MacAddress; 'Hız' = $k.LinkSpeed
            'IPv4' = ((Get-NetIPAddress -InterfaceIndex $k.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).IPAddress -join ', ')
            'DNS' = ((Get-DnsClientServerAddress -InterfaceIndex $k.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses -join ', ')
        }
    }
    $bolumler.Add("<h2>Ağ</h2>$(ConvertTo-HtmlTablo @($ag))")

    # Güvenlik
    Write-Bilgi 'Güvenlik bilgileri toplanıyor...'
    $guv = @()
    if (Get-Command Get-MpComputerStatus -ErrorAction SilentlyContinue) {
        $mp = Get-MpComputerStatus -ErrorAction SilentlyContinue
        if ($mp) {
            $guv += "<tr><th>Antivirüs (Defender)</th><td>$(ConvertTo-HtmlRozet $(if ($mp.AntivirusEnabled) { 'Açık' } else { 'KAPALI' }) $(if ($mp.AntivirusEnabled) { 'iyi' } else { 'kotu' }))</td></tr>"
            $guv += "<tr><th>Gerçek zamanlı koruma</th><td>$(ConvertTo-HtmlRozet $(if ($mp.RealTimeProtectionEnabled) { 'Açık' } else { 'KAPALI' }) $(if ($mp.RealTimeProtectionEnabled) { 'iyi' } else { 'kotu' }))</td></tr>"
            $guv += "<tr><th>Virüs tanımları</th><td>$(ConvertTo-HtmlMetin ('{0:dd.MM.yyyy HH:mm}' -f $mp.AntivirusSignatureLastUpdated))</td></tr>"
        }
    }
    foreach ($p in @(Get-NetFirewallProfile -ErrorAction SilentlyContinue)) {
        $acik = "$($p.Enabled)" -eq 'True'
        $guv += "<tr><th>Güvenlik duvarı ($(ConvertTo-HtmlMetin $p.Name))</th><td>$(ConvertTo-HtmlRozet $(if ($acik) { 'Açık' } else { 'KAPALI' }) $(if ($acik) { 'iyi' } else { 'kotu' }))</td></tr>"
    }
    $bolumler.Add("<h2>Güvenlik</h2><table class=""anahtar"">$($guv -join '')</table>")

    # Güncellemeler
    $hotfix = @(Get-HotFix -ErrorAction SilentlyContinue | Where-Object InstalledOn | Sort-Object InstalledOn -Descending | Select-Object -First 10 |
                ForEach-Object { [pscustomobject]@{ 'Güncelleme' = $_.HotFixID; 'Tür' = $_.Description; 'Yüklenme tarihi' = ('{0:dd.MM.yyyy}' -f $_.InstalledOn) } })
    $bolumler.Add("<h2>Son yüklenen güncellemeler</h2>$(ConvertTo-HtmlTablo $hotfix)")

    # Başlangıç
    $bas = @(Get-BaslangicOgeleri | ForEach-Object { [pscustomobject]@{ 'Program' = $_.Ad; 'Durum' = $(if ($_.Acik) { 'Açık' } else { 'Kapalı' }); 'Kapsam' = $_.Kapsam; 'Komut' = $_.Komut } })
    $bolumler.Add("<h2>Başlangıç programları</h2>$(ConvertTo-HtmlTablo $bas)")

    # Çökmeler
    Write-Bilgi 'Çökme kayıtları toplanıyor...'
    $cokme = Get-CokmeKayitlari -Gun 30
    $ozet = $cokme | Group-Object Tur | ForEach-Object { [pscustomobject]@{ 'Olay türü' = $_.Name; 'Son 30 günde' = $_.Count } }
    $sonSistem = @($cokme | Where-Object { $_.Tur -in @('Mavi ekran', 'Beklenmedik kapanma') } | Select-Object -First 15 |
                   ForEach-Object { [pscustomobject]@{ 'Tarih' = ('{0:dd.MM.yyyy HH:mm}' -f $_.Zaman); 'Olay' = $_.Tur; 'Ayrıntı' = $_.Detay } })
    $bolumler.Add("<h2>Çökmeler (son 30 gün)</h2>$(ConvertTo-HtmlTablo @($ozet))<h3>Son sistem çökmeleri</h3>$(ConvertTo-HtmlTablo $sonSistem)")

    $html = @"
<!DOCTYPE html>
<html lang="tr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Sistem Raporu - $(ConvertTo-HtmlMetin $env:COMPUTERNAME)</title>
<style>
:root { --zemin:#f6f7f9; --kart:#fff; --yazi:#1d2330; --soluk:#667085; --cizgi:#e4e7ec; --vurgu:#0e7490; }
@media (prefers-color-scheme: dark) { :root { --zemin:#0f1218; --kart:#171b23; --yazi:#e6e9ef; --soluk:#98a2b3; --cizgi:#2a303c; --vurgu:#22b8cf; } }
* { box-sizing:border-box; }
body { margin:0; background:var(--zemin); color:var(--yazi); font:15px/1.5 "Segoe UI", system-ui, sans-serif; }
main { max-width:1000px; margin:0 auto; padding:32px 16px 64px; }
header { border-bottom:2px solid var(--vurgu); padding-bottom:16px; margin-bottom:8px; }
header h1 { margin:0; font-size:26px; }
header .takim { font-size:22px; letter-spacing:4px; }
header .takim .k { color:#d92d20; }
header p { margin:4px 0 0; color:var(--soluk); }
h2 { margin:36px 0 12px; font-size:19px; color:var(--vurgu); }
h3 { margin:20px 0 8px; font-size:15px; color:var(--soluk); font-weight:600; }
table { width:100%; border-collapse:collapse; background:var(--kart); border:1px solid var(--cizgi); border-radius:8px; overflow:hidden; display:block; overflow-x:auto; }
table.anahtar { display:table; }
th, td { text-align:left; padding:8px 12px; border-bottom:1px solid var(--cizgi); vertical-align:top; word-break:break-word; }
thead th { background:var(--zemin); font-size:13px; color:var(--soluk); }
table.anahtar th { width:220px; color:var(--soluk); font-weight:500; }
tr:last-child td, tr:last-child th { border-bottom:none; }
.rozet { display:inline-block; padding:1px 10px; border-radius:999px; font-size:13px; font-weight:600; }
.iyi { background:#d1fadf; color:#05603a; } .dikkat { background:#fef0c7; color:#93370d; } .kotu { background:#fee4e2; color:#912018; } .notr { background:var(--cizgi); color:var(--soluk); }
.bos { color:var(--soluk); }
footer { margin-top:48px; color:var(--soluk); font-size:13px; }
</style></head>
<body><main>
<header>
<div class="takim">♠ <span class="k">♥ ♦</span> ♣</div>
<h1>Sistem Raporu — $(ConvertTo-HtmlMetin $env:COMPUTERNAME)</h1>
<p>$(ConvertTo-HtmlMetin ("{0:dd.MM.yyyy HH:mm} · {1} v{2} · Hazırlayan: {3}" -f $tarih, $script:AracAdi, $script:Surum, $script:Hazirlayan))</p>
</header>
$($bolumler -join "`n")
<footer>Bu rapor $(ConvertTo-HtmlMetin $script:AracAdi) ile oluşturuldu. Ürün anahtarı veya parola gibi gizli bilgiler içermez.</footer>
</main></body></html>
"@

    $yol = Join-Path $script:Masaustu ("Sistem_Raporu_{0}_{1:yyyyMMdd_HHmm}.html" -f $env:COMPUTERNAME, $tarih)
    try {
        [System.IO.File]::WriteAllText($yol, $html, (New-Object System.Text.UTF8Encoding($true)))
        Write-Basari "Rapor masaüstüne kaydedildi: $(Split-Path $yol -Leaf)"
        if (Read-Onay 'Rapor şimdi açılsın mı?') { Open-Hedef -Dosya $yol }
    } catch {
        Write-Hata "Rapor kaydedilemedi: $($_.Exception.Message)"
    }
}
