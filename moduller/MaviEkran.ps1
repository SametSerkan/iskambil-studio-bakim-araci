# Mavi ekran analizi: olay kaydı ve döküm dosyalarını okur. Hiçbir ayarı değiştirmez.

# Semboller ve sonuçlar yalnızca yöneticinin yazabildiği yerde tutulur
$script:MaviEkranKlasoru = Join-Path $env:ProgramFiles 'IskambilStudio\MaviEkran'

function Get-HataKoduBilgisi {
    param([string]$Kod, [string]$P1)
    $surucu = 'Aygıt sürücülerini (ekran kartı, ses, ağ) güncelleyin; son kurduğunuz programı kaldırmayı deneyin.'
    $bellek = 'Sürücüleri güncelleyin ve Tanılama > Bellek (RAM) testi ile RAM''i sınayın.'
    $donanim = 'Aşırı hız ayarlarını kapatın, sıcaklıkları ve güç kaynağını kontrol edin.'
    $disk = 'Tanılama > Disk sağlığı ile diski kontrol edin, önemli dosyaları yedekleyin.'
    $tablo = @{
        '0xA'   = @('IRQL_NOT_LESS_OR_EQUAL', 'Bir sürücü erişmemesi gereken belleğe erişti', $surucu)
        '0x19'  = @('BAD_POOL_HEADER', 'Çekirdek bellek havuzu bozulmuş', $bellek)
        '0x1A'  = @('MEMORY_MANAGEMENT', 'Bellek yönetimi hatası', $bellek)
        '0x1E'  = @('KMODE_EXCEPTION_NOT_HANDLED', 'Bir çekirdek bileşeni hata verdi', $surucu)
        '0x3B'  = @('SYSTEM_SERVICE_EXCEPTION', 'Bir sistem hizmeti çağrısında hata oluştu', $surucu)
        '0x4E'  = @('PFN_LIST_CORRUPT', 'Bellek sayfa listesi bozulmuş', $bellek)
        '0x50'  = @('PAGE_FAULT_IN_NONPAGED_AREA', 'Olmayan bir bellek adresine erişildi', $bellek)
        '0x7A'  = @('KERNEL_DATA_INPAGE_ERROR', 'Diskten veri okunamadı', $disk)
        '0x7E'  = @('SYSTEM_THREAD_EXCEPTION_NOT_HANDLED', 'Bir sistem işi hata verdi', $surucu)
        '0x7F'  = @('UNEXPECTED_KERNEL_MODE_TRAP', 'İşlemci beklenmeyen bir hata bildirdi', $donanim)
        '0x9F'  = @('DRIVER_POWER_STATE_FAILURE', 'Bir aygıt uyku veya güç durumu değiştirirken takıldı', 'Sürücüsünü güncelleyin; USB aygıtlarını (kulaklık, adaptör) çıkarıp deneyin, hızlı başlatmayı kapatın.')
        '0xC2'  = @('BAD_POOL_CALLER', 'Bir sürücü belleği yanlış kullandı', $surucu)
        '0xD1'  = @('DRIVER_IRQL_NOT_LESS_OR_EQUAL', 'Bir sürücü erişmemesi gereken belleğe erişti', $surucu)
        '0xEF'  = @('CRITICAL_PROCESS_DIED', 'Windows''un temel bir parçası kapandı', 'Sistem onarımı (DISM + SFC) çalıştırın ve diski kontrol edin.')
        '0x101' = @('CLOCK_WATCHDOG_TIMEOUT', 'Bir işlemci çekirdeği yanıt vermedi', $donanim)
        '0x116' = @('VIDEO_TDR_FAILURE', 'Ekran kartı yanıt vermedi', 'Ekran kartı sürücüsünü temiz kurulumla yenileyin; sıcaklığı kontrol edin.')
        '0x119' = @('VIDEO_SCHEDULER_INTERNAL_ERROR', 'Ekran kartı zamanlayıcısı hata verdi', 'Ekran kartı sürücüsünü güncelleyin.')
        '0x124' = @('WHEA_UNCORRECTABLE_ERROR', 'Donanım düzeltilemeyen bir hata bildirdi', $donanim)
        '0x133' = @('DPC_WATCHDOG_VIOLATION', 'Bir sürücü çok uzun süre yanıt vermedi', 'Depolama ve ağ sürücülerini güncelleyin.')
        '0x139' = @('KERNEL_SECURITY_CHECK_FAILURE', 'Çekirdek veri bozulması algıladı', $bellek)
        '0x13A' = @('KERNEL_MODE_HEAP_CORRUPTION', 'Bir sürücü belleği bozdu', $surucu)
        '0x154' = @('UNEXPECTED_STORE_EXCEPTION', 'Depolama alanından okuma hatası', $disk)
    }
    $k = $tablo[$Kod]
    if (-not $k) { $k = @('BİLİNMEYEN', 'Bu kod için hazır açıklama yok', "Kodu ($Kod) Microsoft'un sitesinde aratın; sürücüleri güncel tutun.") }
    $oneri = $k[2]
    if ($Kod -eq '0x1A' -and $P1 -eq '0x1230') { $oneri = 'Bu alt kod çoğunlukla hatalı bir sürücüdür: ses, sanal aygıt ve USB sürücülerini güncelleyin.' }
    return [pscustomobject]@{ Ad = $k[0]; Aciklama = $k[1]; Oneri = $oneri }
}

function Format-HataKodu {
    param([string]$Onaltilik)
    $t = $Onaltilik -replace '^0[xX]', '' -replace '^0+', ''
    if (-not $t) { $t = '0' }
    return '0x' + $t.ToUpperInvariant()
}

# "0x0000001a (0x0000000000001230, ...)" → Kod, P1
function ConvertFrom-HataDizesi {
    param([string]$Metin)
    if ($Metin -notmatch '(0[xX][0-9a-fA-F]+)\s*\(\s*(0[xX][0-9a-fA-F]+)') { return $null }
    return @{ Kod = (Format-HataKodu $Matches[1]); P1 = (Format-HataKodu $Matches[2]) }
}

# Olay kaydındaki mavi ekranlar ve döküm klasöründe olup kaydı kalmayanlar, yeniden eskiye
function Get-MaviEkranKayitlari {
    param([string]$DokumKlasoru = (Join-Path $env:SystemRoot 'Minidump'))
    $liste = @()
    $gorulen = @{}
    foreach ($o in @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 1001; ProviderName = 'Microsoft-Windows-WER-SystemErrorReporting' } -MaxEvents 100 -ErrorAction SilentlyContinue)) {
        $h = ConvertFrom-HataDizesi "$($o.Properties[0].Value)"
        if (-not $h) { continue }
        $dokum = "$($o.Properties[1].Value)"
        if ($dokum -and (Test-Path -LiteralPath $dokum)) { $gorulen[(Split-Path $dokum -Leaf)] = $true } else { $dokum = '' }
        $liste += [pscustomobject]@{ Zaman = $o.TimeCreated; Kod = $h.Kod; P1 = $h.P1; Dokum = $dokum }
    }
    foreach ($d in @(Get-ChildItem -LiteralPath $DokumKlasoru -Filter '*.dmp' -ErrorAction SilentlyContinue)) {
        if ($gorulen[$d.Name]) { continue }
        $liste += [pscustomobject]@{ Zaman = $d.LastWriteTime; Kod = ''; P1 = ''; Dokum = $d.FullName }
    }
    return @($liste | Sort-Object Zaman -Descending)
}

function Get-CdbYolu {
    try {
        $paket = Get-AppxPackage -Name 'Microsoft.WinDbg' -ErrorAction Stop | Select-Object -First 1
        if ($paket) {
            $yol = Join-Path $paket.InstallLocation 'amd64\cdb.exe'
            if (Test-Path -LiteralPath $yol) { return $yol }
        }
    } catch { }
    $yol = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\Debuggers\x64\cdb.exe'
    if (Test-Path -LiteralPath $yol) { return $yol }
    return $null
}

function Invoke-DokumAnalizi {
    param([string]$Dokum, [string]$Cdb, [string]$Klasor = $script:MaviEkranKlasoru)
    $sembol = Join-Path $Klasor 'semboller'
    [void][IO.Directory]::CreateDirectory($sembol)
    # Yerel dosyalar varsa indirme azalır
    $imaj = "$env:SystemRoot\System32;$env:SystemRoot\System32\drivers"
    Push-Location -LiteralPath (Split-Path $Cdb -Parent)
    try {
        return @(& $Cdb -z $Dokum -y "srv*$sembol*https://msdl.microsoft.com/download/symbols" -i $imaj -c '!analyze -v; lm t n; q' 2>&1 | ForEach-Object { "$_" })
    } finally { Pop-Location }
}

# cdb çıktısından gereken alanlar
function ConvertFrom-DokumAnalizi {
    param([string[]]$Satirlar)
    $a = @{ Kod = ''; P1 = ''; Modul = ''; Imaj = ''; Islem = ''; Yigin = @(); Suruculer = @() }
    $yigin = $false
    $kultur = [Globalization.CultureInfo]::InvariantCulture
    foreach ($s in $Satirlar) {
        if ($s -cmatch '^BUGCHECK_CODE:\s+([0-9a-fA-F]+)') { $a.Kod = Format-HataKodu $Matches[1] }
        elseif ($s -cmatch '^BUGCHECK_P1:\s+([0-9a-fA-F]+)') { $a.P1 = Format-HataKodu $Matches[1] }
        elseif ($s -cmatch '^MODULE_NAME:\s+(\S+)') { $a.Modul = $Matches[1] }
        elseif ($s -cmatch '^IMAGE_NAME:\s+(\S+)') { $a.Imaj = $Matches[1] }
        elseif ($s -cmatch '^PROCESS_NAME:\s+(\S+)') { $a.Islem = $Matches[1] }
        if ($s -cmatch '^STACK_TEXT:') { $yigin = $true; continue }
        if ($yigin) {
            if (-not $s.Trim()) { $yigin = $false }
            elseif ($s -match ':\s+([A-Za-z0-9_]+)(!|\+0x)[^:]*$') { $a.Yigin += $Matches[1] }
            continue
        }
        if ($s -match '^[0-9a-f]{8}`[0-9a-f]{8}\s+[0-9a-f]{8}`[0-9a-f]{8}\s+(\S+)\s+(\S+\.(sys|dll|exe))\s*(.*)$') {
            $modul = $Matches[1]; $dosya = $Matches[2]; $kalan = $Matches[4]
            $tarih = ''
            if ($kalan -match '^\w{3}\s+(\w{3})\s+(\d{1,2})\s+[\d:]+\s+(\d{4})') {
                $t = [datetime]::MinValue
                if ([datetime]::TryParseExact("$($Matches[1]) $($Matches[2]) $($Matches[3])", 'MMM d yyyy', $kultur, 'None', [ref]$t)) { $tarih = $t.ToString('yyyy-MM-dd') }
            }
            $a.Suruculer += @{ Modul = $modul; Dosya = $dosya; Tarih = $tarih }
        }
    }
    return $a
}

# Kurulu sürücünün üreticisi; sürücü bulunamazsa $null
function Get-SurucuBilgisi {
    param([string]$Dosya)
    if (-not $script:SurucuYollari) {
        $script:SurucuYollari = @{}
        foreach ($d in @(Get-CimInstance Win32_SystemDriver -ErrorAction SilentlyContinue)) {
            $p = "$($d.PathName)" -replace '^\\\?\?\\', '' -replace '^\\SystemRoot', $env:SystemRoot
            if ($p) { $script:SurucuYollari[(Split-Path $p -Leaf).ToLowerInvariant()] = $p }
        }
    }
    $yol = $script:SurucuYollari[$Dosya.ToLowerInvariant()]
    if (-not $yol) { $yol = Join-Path $env:SystemRoot "System32\drivers\$Dosya" }
    if (-not (Test-Path -LiteralPath $yol)) { $yol = Join-Path $env:SystemRoot "System32\$Dosya" }
    if (-not (Test-Path -LiteralPath $yol)) { return $null }
    $v = (Get-Item -LiteralPath $yol -Force).VersionInfo
    return @{ Sirket = "$($v.CompanyName)".Trim(); Urun = "$($v.ProductName)".Trim(); Aciklama = "$($v.FileDescription)".Trim() }
}

# Windows dışı bir sürücü mü? Bilgisi okunamayan yüklü sürücüler aday sayılmaz.
function Get-UcuncuParti {
    param($Surucu)
    $b = Get-SurucuBilgisi $Surucu.Dosya
    if (-not $b -or -not $b.Sirket -or $b.Sirket -match 'Microsoft') { return $null }
    # Geliştirme kitinden kalan adlar ("Windows (R) Win 7 DDK driver") ürünü tanıtmaz
    if ($Surucu.Dosya -like 'vbaudio*') { return [pscustomobject]@{ Dosya = $Surucu.Dosya; Urun = 'VB-Audio (VoiceMeeter / VB-Cable) sanal ses sürücüsü'; Sirket = $b.Sirket; Tarih = $Surucu.Tarih } }
    $urun = @($b.Urun, $b.Sirket, $b.Aciklama) | Where-Object { $_ -and $_ -notmatch 'Operating System|\bDDK\b' } | Select-Object -First 1
    if (-not $urun) { $urun = $Surucu.Dosya }
    return [pscustomobject]@{ Dosya = $Surucu.Dosya; Urun = $urun; Sirket = $b.Sirket; Tarih = $Surucu.Tarih }
}

function Get-Supheli {
    param($Analiz)
    $windows = '^(ntkrnlmp\.exe|ntoskrnl\.exe|ntkrnlpa\.exe|hal\.dll|memory_corruption|hardware|Unknown_Image|unknown)$'
    $sonuc = [pscustomobject]@{ Durum = 'Belirsiz'; Dosya = ''; Urun = ''; Adaylar = @() }

    # Aygıt güç hatası USB yığınındaysa sorun takılı USB aygıtlarından biridir
    if ($Analiz.Kod -eq '0x9F' -and (@($Analiz.Imaj) + @($Analiz.Yigin) -match '^usb').Count) { $sonuc.Durum = 'Usb'; return $sonuc }
    if ($Analiz.Imaj -and $Analiz.Imaj -notmatch $windows) {
        $b = Get-SurucuBilgisi $Analiz.Imaj
        if (-not $b) {
            $sonuc.Durum = 'Bulundu'; $sonuc.Dosya = $Analiz.Imaj; $sonuc.Urun = 'şu an kurulu değil, kaldırılmış olabilir'
            return $sonuc
        }
        if ($b.Sirket -notmatch 'Microsoft') {
            $u = Get-UcuncuParti @{ Dosya = $Analiz.Imaj; Tarih = '' }
            if ($u) { $sonuc.Durum = 'Bulundu'; $sonuc.Dosya = $u.Dosya; $sonuc.Urun = $u.Urun; return $sonuc }
        }
    }
    foreach ($m in $Analiz.Yigin) {
        $s = $Analiz.Suruculer | Where-Object { $_.Modul -eq $m } | Select-Object -First 1
        if (-not $s) { continue }
        $u = Get-UcuncuParti $s
        if ($u) { $sonuc.Durum = 'Bulundu'; $sonuc.Dosya = $u.Dosya; $sonuc.Urun = $u.Urun; return $sonuc }
    }
    # Suçlu belli değil: güncellemeye en eski sürücüden başlamak için liste
    $sonuc.Adaylar = @($Analiz.Suruculer | ForEach-Object { Get-UcuncuParti $_ } | Where-Object { $_ } | Sort-Object Tarih, Dosya)
    return $sonuc
}

function Get-DokumAnahtari {
    param([string]$Dokum)
    $f = Get-Item -LiteralPath $Dokum -Force
    return "$($f.Name)|$($f.Length)|$($f.LastWriteTimeUtc.Ticks)"
}

function Show-MaviEkranAnalizi {
    param([string]$DokumKlasoru = (Join-Path $env:SystemRoot 'Minidump'), [string]$Klasor = $script:MaviEkranKlasoru)
    Write-Adim 'Mavi ekran analizi (hiçbir ayar değiştirilmez)'
    $kayitlar = @(Get-MaviEkranKayitlari -DokumKlasoru $DokumKlasoru)
    if (-not $kayitlar.Count) { Write-Basari 'Kayıtlı mavi ekran bulunamadı.'; return }

    $cdb = Get-CdbYolu
    if (-not $cdb) { Write-Uyari 'WinDbg kurulu olmadığı için suçlu sürücü aranamıyor. Microsoft Store''dan "WinDbg" kurabilirsiniz.' }

    # Sonuçlar saklanır: bir döküm yalnızca bir kez incelenir
    $onbellekDosyasi = Join-Path $Klasor 'analizler.json'
    $onbellek = @{}
    if (Test-Path -LiteralPath $onbellekDosyasi) {
        try {
            $j = Get-Content -LiteralPath $onbellekDosyasi -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($p in $j.PSObject.Properties) { $onbellek[$p.Name] = $p.Value }
        } catch { }
    }
    $yeni = @()
    if ($cdb) { $yeni = @($kayitlar | Where-Object { $_.Dokum -and -not $onbellek[(Get-DokumAnahtari $_.Dokum)] }) }
    if ($yeni.Count) {
        Write-Bilgi "$($yeni.Count) döküm ilk kez incelenecek. Microsoft'tan sembol dosyaları indirileceği için her biri birkaç dakika sürebilir; Durdur ile kesebilirsiniz."
    }
    $n = 0
    foreach ($k in $yeni) {
        $ad = Split-Path $k.Dokum -Leaf
        Write-Host ('[{0,3}%] inceleniyor: {1}' -f [int](100 * $n / $yeni.Count), $ad)
        Write-Bilgi "İnceleniyor ($($n + 1)/$($yeni.Count)): $ad"
        try {
            $a = ConvertFrom-DokumAnalizi (Invoke-DokumAnalizi -Dokum $k.Dokum -Cdb $cdb -Klasor $Klasor)
            if (-not $a.Kod) { throw 'WinDbg bir sonuç üretmedi.' }
            # Her dökümden sonra yazılır: yarıda durdurulursa bitenler kaybolmaz
            $onbellek[(Get-DokumAnahtari $k.Dokum)] = $a
            [void][IO.Directory]::CreateDirectory($Klasor)
            [IO.File]::WriteAllText($onbellekDosyasi, (ConvertTo-Json $onbellek -Depth 5), (New-Object Text.UTF8Encoding $true))
        } catch { Write-Uyari "$ad incelenemedi: $($_.Exception.Message)" }
        $n++
    }

    $sonuclar = @()
    # Dökümü silinmiş çökmeler için tek tek söylenecek bir şey yok; sonda sayılır
    foreach ($k in @($kayitlar | Where-Object Dokum)) {
        $a = $onbellek[(Get-DokumAnahtari $k.Dokum)]
        $kod = $k.Kod; $p1 = $k.P1
        if ($a -and -not $kod) { $kod = $a.Kod; $p1 = $a.P1 }
        $bilgi = Get-HataKoduBilgisi $kod $p1
        $kodMetni = $kod; if (-not $kodMetni) { $kodMetni = 'kod bilinmiyor' }
        Write-Adim ('{0:dd.MM.yyyy HH:mm}  {1} {2} — {3}' -f $k.Zaman, $kodMetni, $bilgi.Ad, $bilgi.Aciklama)
        $supheli = $null
        if ($a) {
            $supheli = Get-Supheli $a
            $islem = ''; if ($a.Islem) { $islem = " (o sırada çalışan: $($a.Islem))" }
            if ($supheli.Durum -eq 'Bulundu') { Write-Uyari "Şüpheli: $($supheli.Dosya) — $($supheli.Urun)$islem" }
            elseif ($supheli.Durum -eq 'Usb') { Write-Uyari 'Şüpheli: takılı USB aygıtlarından biri (kulaklık, ses kartı, Wi-Fi veya Bluetooth adaptörü). Sırayla çıkarıp deneyin.' }
            else {
                Write-Bilgi "Suçlu belirlenemedi: döküm yalnızca Windows'un kendi parçalarını gösteriyor$islem."
                $adaylar = @($supheli.Adaylar | Group-Object Urun | ForEach-Object { $_.Group[0] } | Sort-Object Tarih, Dosya | Select-Object -First 5)
                if ($adaylar.Count) {
                    Write-Bilgi ('Yüklü üçüncü parti sürücüler (en eskiden): ' + (($adaylar | ForEach-Object { "$($_.Urun) [$($_.Dosya) $($_.Tarih)]" }) -join '; '))
                }
            }
        }
        Write-Bilgi "Öneri: $($bilgi.Oneri)"
        $sonuclar += [pscustomobject]@{ Kod = "$kod / $p1"; Supheli = $(if ($supheli -and $supheli.Durum -eq 'Bulundu') { $supheli.Urun } else { '' }) }
    }

    $eski = @($kayitlar | Where-Object { -not $_.Dokum })
    if ($eski.Count) {
        Write-Adim "Döküm dosyası silinmiş $($eski.Count) eski mavi ekran"
        foreach ($g in ($eski | Group-Object Kod, P1 | Sort-Object Count -Descending)) {
            $ilk = $g.Group[0]
            $bilgi = Get-HataKoduBilgisi $ilk.Kod $ilk.P1
            Write-Bilgi ("{0} / {1} × {2}  (son: {3:dd.MM.yyyy}) — {4}. {5}" -f $ilk.Kod, $ilk.P1, $g.Count, $ilk.Zaman, $bilgi.Aciklama, $bilgi.Oneri)
        }
        $sonuclar += @($eski | ForEach-Object { [pscustomobject]@{ Kod = "$($_.Kod) / $($_.P1)"; Supheli = '' } })
    }

    $enSik = $sonuclar | Where-Object { $_.Kod -ne ' / ' } | Group-Object Kod | Sort-Object Count -Descending | Select-Object -First 1
    $ozet = "Özet: $($kayitlar.Count) mavi ekran"
    if ($enSik -and $enSik.Count -gt 1) { $ozet += ", $($enSik.Count) tanesi aynı hata ($($enSik.Name))" }
    $suclu = $sonuclar | Where-Object Supheli | Group-Object Supheli | Sort-Object Count -Descending | Select-Object -First 1
    if ($suclu) { $ozet += ". En sık şüpheli: $($suclu.Name), $($suclu.Count) kez" }
    Write-Basari "$ozet."
    if ($suclu) { Write-Bilgi 'Şüpheli sürücü kesin kanıt değildir; güncelledikten sonra mavi ekran sürerse RAM testi yapın.' }
}
