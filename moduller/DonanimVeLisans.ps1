# Pil, bellek, lisans, disk denetimi, Store onarımı

function Get-PilSagligi {
    $pil = @(Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue)
    if ($pil.Count -eq 0) { return $null }
    $tasarim = $null; $tam = $null
    try {
        $tasarim = (Get-CimInstance -Namespace 'root/wmi' -ClassName BatteryStaticData -ErrorAction Stop | Select-Object -First 1).DesignedCapacity
        $tam = (Get-CimInstance -Namespace 'root/wmi' -ClassName BatteryFullChargedCapacity -ErrorAction Stop | Select-Object -First 1).FullChargedCapacity
    } catch { }
    $saglik = $null
    if ($tasarim -and $tam) { $saglik = [math]::Min(100, [math]::Round($tam / $tasarim * 100)) }
    return [pscustomobject]@{ Sarj = $pil[0].EstimatedChargeRemaining; Tasarim = $tasarim; Tam = $tam; Saglik = $saglik }
}

function Show-PilRaporu {
    Write-Adim 'Pil durumu'
    $p = Get-PilSagligi
    if (-not $p) { Write-Uyari 'Bu bilgisayarda pil bulunamadı (masaüstü bilgisayar olabilir).'; return }
    Write-Satir 'Şarj seviyesi' "%$($p.Sarj)"
    if ($p.Saglik) {
        Write-Satir 'Fabrika kapasitesi' ("{0:N0} mWh" -f $p.Tasarim)
        Write-Satir 'Şu anki tam kapasite' ("{0:N0} mWh" -f $p.Tam)
        $renk = 'Green'
        if ($p.Saglik -lt 50) { $renk = 'Red' } elseif ($p.Saglik -lt 75) { $renk = 'Yellow' }
        Write-Host ('    {0,-24}' -f 'Pil sağlığı') -NoNewline -ForegroundColor DarkGray
        Write-Host ("%{0}" -f $p.Saglik) -ForegroundColor $renk
        if ($p.Saglik -lt 50) { Write-Uyari 'Pil kapasitesinin yarısından fazlasını kaybetmiş, değiştirmeyi düşünebilirsiniz.' }
    }
    $yol = Join-Path $script:Masaustu ("Pil_Raporu_{0:yyyyMMdd}.html" -f (Get-Date))
    Invoke-Harici -Dosya 'powercfg.exe' -Arguman "/batteryreport /output `"$yol`"" -Aciklama 'Ayrıntılı pil raporu oluşturuluyor'
    if (Test-Path -LiteralPath $yol) {
        Write-Basari "Rapor masaüstüne kaydedildi: $(Split-Path $yol -Leaf)"
        if (Read-Onay 'Rapor şimdi açılsın mı?') { Open-Hedef -Dosya $yol }
    }
}

function Show-BellekTesti {
    Write-Adim 'Bellek (RAM) testi'
    $son = Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-MemoryDiagnostics-Results' } -MaxEvents 1 -ErrorAction SilentlyContinue
    if ($son) {
        if ($son.Id -in @(1101, 1201)) {
            Write-Basari ("Son test ({0:dd.MM.yyyy}): bellekte hata bulunmadı." -f $son.TimeCreated)
        } else {
            Write-Hata ("Son test ({0:dd.MM.yyyy}): BELLEKTE HATA BULUNDU. RAM modüllerinden biri arızalı olabilir." -f $son.TimeCreated)
        }
    } else {
        Write-Bilgi 'Bu bilgisayarda daha önce bellek testi yapılmamış.'
    }
    Write-Host ''
    Write-Bilgi 'Test için bilgisayar yeniden başlar ve test 10-20 dakika sürer. Sonuç Windows açıldığında gösterilir.'
    Write-Bilgi 'Açık dosyalarınızı kaydetmeden testi başlatmayın.'
    if (Read-Onay 'Windows Bellek Tanılama aracı açılsın mı?') { Open-Hedef -Dosya (Join-Path $script:Sys32 'mdsched.exe') }
}

function Get-LisansBilgisi {
    try {
        $u = Get-CimInstance -ClassName SoftwareLicensingProduct -Filter "PartialProductKey IS NOT NULL AND ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f'" -ErrorAction Stop |
             Select-Object -First 1
    } catch { return $null }
    if (-not $u) { return $null }
    $durumlar = @{ 0 = 'Lisanssız'; 1 = 'Etkinleştirilmiş'; 2 = 'Deneme süresinde'; 3 = 'Ek deneme süresinde'; 4 = 'Orijinal olmayan deneme süresinde'; 5 = 'Bildirim modunda (etkin değil)'; 6 = 'Uzatılmış deneme süresinde' }
    $durum = $durumlar[[int]$u.LicenseStatus]
    if (-not $durum) { $durum = "Bilinmiyor ($($u.LicenseStatus))" }
    $kanal = "$($u.ProductKeyChannel)"
    if (-not $kanal) { $kanal = ("$($u.Description)" -split ',')[-1].Trim() }
    return [pscustomobject]@{
        Ad = "$($u.Name)"; Durum = $durum; Etkin = ([int]$u.LicenseStatus -eq 1)
        Kanal = $kanal; AnahtarSonu = "$($u.PartialProductKey)"; KalanDakika = [int]$u.GracePeriodRemaining
    }
}

function Show-LisansDurumu {
    Write-Adim 'Windows lisans durumu'
    $l = Get-LisansBilgisi
    if (-not $l) { Write-Uyari 'Lisans bilgisi alınamadı.'; return }
    Write-Satir 'Ürün' $l.Ad
    Write-Host ('    {0,-24}' -f 'Durum') -NoNewline -ForegroundColor DarkGray
    Write-Host $l.Durum -ForegroundColor $(if ($l.Etkin) { 'Green' } else { 'Red' })
    if ($l.Kanal) { Write-Satir 'Lisans türü' $l.Kanal }
    Write-Satir 'Ürün anahtarının sonu' "*****-$($l.AnahtarSonu)"
    if (-not $l.Etkin -and $l.KalanDakika -gt 0) {
        Write-Satir 'Kalan süre' ("{0:N0} gün" -f ($l.KalanDakika / 1440))
    }
    if (-not $l.Etkin) {
        if (Read-Onay 'Etkinleştirme ayarları açılsın mı?') { Open-Hedef -Dosya 'ms-settings:activation' }
    }
}

# chkdsk.exe bazı bilgisayarlarda "Erişim engellendi" ile hiç başlamıyor; aynı işi yapan Repair-Volume kullanılır
function Invoke-DiskHataDenetimi {
    $s = Read-Surucu
    if (-not $s) { return }
    $harf = $s.TrimEnd(':')
    Write-Adim "Disk hata denetimi: $s (çevrimiçi tarama, disk kullanılmaya devam edebilir)"
    Write-Bilgi 'Büyük disklerde birkaç dakika sürebilir, ilerleme yüzdesi gösterilmez.'
    try { $sonuc = "$(Repair-Volume -DriveLetter $harf -Scan -ErrorAction Stop)" }
    catch { Write-Hata "Tarama yapılamadı: $($_.Exception.Message)"; return }
    if ($sonuc -eq 'NoErrorsFound') { Write-Basari 'Dosya sisteminde sorun bulunmadı.'; return }
    Write-Uyari "Denetim sorun bildirdi: $sonuc"
    Write-Bilgi 'Onarım sırasında disk kısa süre kullanılamaz; o diskteki programları kapatın.'
    if (-not (Read-Onay 'Bulunan sorunların onarımı başlatılsın mı?')) { return }
    try { Write-Bilgi "Onarım sonucu: $(Repair-Volume -DriveLetter $harf -SpotFix -ErrorAction Stop)" }
    catch { Write-Hata "Onarım yapılamadı: $($_.Exception.Message)" }
}
function Invoke-StoreOnarimi {
    Write-Adim 'Microsoft Store önbelleği sıfırlanıyor'
    Write-Bilgi 'Kısa süre boş bir pencere açılır, ardından Microsoft Store kendiliğinden başlar.'
    Invoke-Harici -Dosya (Join-Path $script:Sys32 'WSReset.exe')
    Write-Sonuc 'Microsoft Store sıfırlama'
}
