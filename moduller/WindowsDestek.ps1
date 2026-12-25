# Windows sürümü ve destek tarihleri

# Home/Pro ve Enterprise/Education için destek bitiş tarihleri (Aralık 2026 itibarıyla)
$script:Win11DestekTablosu = @{
    '21H2' = @('2023-10-10', '2024-10-08')
    '22H2' = @('2024-10-08', '2025-10-14')
    '23H2' = @('2025-11-11', '2026-11-10')
    '24H2' = @('2026-10-13', '2027-10-12')
    '25H2' = @('2027-10-12', '2028-10-10')
    '26H1' = @('2028-03-14', '2029-03-13')
    '26H2' = @('2028-10-10', '2029-10-09')
}
$script:Win10DestekBitis = [datetime]'2025-10-14'
$script:Win10EsuBitis    = [datetime]'2027-10-12'

function Get-WindowsSurumBilgisi {
    $cv = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue
    $derleme = 0
    [void][int]::TryParse("$($cv.CurrentBuildNumber)", [ref]$derleme)
    $surum = "$($cv.DisplayVersion)"
    if (-not $surum) { $surum = "$($cv.ReleaseId)" }
    $surum  = $surum.ToUpper()
    $surumK = "$($cv.EditionID)"
    $win11  = $derleme -ge 22000

    $bilgi = [pscustomobject]@{
        Urun       = $script:OsAdi
        Surum      = $surum
        Derleme    = "$derleme.$($cv.UBR)"
        Baski      = $surumK
        BitisTarihi = $null
        KalanGun   = $null
        Durum      = 'Bilinmiyor'
        Renk       = 'DarkGray'
        Kisa       = 'Destek tarihi bilinmiyor'
        Not        = 'Bu Windows sürümünün destek tarihi araçta kayıtlı değil.'
    }

    if ($surumK -match 'EnterpriseS|IoTEnterpriseS' -or "$($cv.ProductName)" -match 'LTSC') {
        $bilgi.Durum = 'LTSC'; $bilgi.Renk = 'Green'; $bilgi.Kisa = 'Uzun süreli destek (LTSC)'
        $bilgi.Not = 'LTSC sürümleri yıllarca güvenlik güncellemesi alır.'
        return $bilgi
    }

    $kurumsal = $surumK -match 'Enterprise|Education'
    $bugun = (Get-Date).Date

    if ($win11) {
        if (-not $script:Win11DestekTablosu.ContainsKey($surum)) { return $bilgi }
        $bitis = [datetime]$script:Win11DestekTablosu[$surum][[int]$kurumsal]
        $bilgi.BitisTarihi = $bitis
        $kalan = [int]($bitis - $bugun).TotalDays
        $bilgi.KalanGun = $kalan
        if ($kalan -lt 0) {
            $bilgi.Durum = 'Bitti'; $bilgi.Renk = 'Red'
            $bilgi.Kisa  = "DESTEK BİTTİ ({0:dd.MM.yyyy})" -f $bitis
            $bilgi.Not   = "Bu sürüm artık güvenlik güncellemesi almıyor. Windows Update'ten en yeni Windows 11 sürümüne geçin."
        } elseif ($kalan -le 90) {
            $bilgi.Durum = 'Yakında bitiyor'; $bilgi.Renk = 'Yellow'
            $bilgi.Kisa  = "Destek bitiyor: {0:dd.MM.yyyy} ({1} gün kaldı)" -f $bitis, $kalan
            $bilgi.Not   = "Desteğin bitmesine az kaldı. Windows Update'ten en yeni Windows 11 sürümüne geçin."
        } else {
            $bilgi.Durum = 'Destekleniyor'; $bilgi.Renk = 'Green'
            $bilgi.Kisa  = "Destekleniyor (bitiş: {0:dd.MM.yyyy})" -f $bitis
            $bilgi.Not   = 'Bu sürüm güvenlik güncellemesi almaya devam ediyor.'
        }
    } elseif ($derleme -ge 10240) {
        $bilgi.BitisTarihi = $script:Win10DestekBitis
        $bilgi.KalanGun    = [int]($script:Win10EsuBitis - $bugun).TotalDays
        $bilgi.Durum = 'Bitti'; $bilgi.Renk = 'Yellow'
        $bilgi.Kisa  = 'Normal destek bitti (ESU ile bitiş: 12.10.2027)'
        $bilgi.Not   = ("Windows 10'un normal desteği 14.10.2025'te bitti. Ücretsiz Genişletilmiş Güvenlik " +
                        "Güncellemeleri (ESU) programına kayıtlıysanız güvenlik güncellemeleri 12.10.2027'ye kadar sürer. " +
                        "Kayıt için Windows Update sayfasındaki ESU bağlantısını kullanın.")
        if ($bilgi.KalanGun -lt 0) {
            $bilgi.Renk = 'Red'; $bilgi.Kisa = 'DESTEK BİTTİ (ESU dahil)'
            $bilgi.Not  = "Windows 10 artık hiçbir güvenlik güncellemesi almıyor. Windows 11'e geçmeniz önerilir."
        }
    }
    return $bilgi
}

function Show-WindowsDestekDurumu {
    Write-Adim 'Windows destek durumu'
    $b = $script:WinDestek
    Write-Satir 'Windows' $b.Urun
    Write-Satir 'Sürüm / derleme' ("{0}  ({1})" -f $b.Surum, $b.Derleme)
    Write-Satir 'Baskı' $b.Baski
    if ($b.BitisTarihi) { Write-Satir 'Destek bitiş tarihi' ('{0:dd.MM.yyyy}' -f $b.BitisTarihi) }
    Write-Host ('    {0,-24}' -f 'Durum') -NoNewline -ForegroundColor DarkGray
    Write-Host $b.Kisa -ForegroundColor $b.Renk
    Write-Host ''
    Write-Bilgi $b.Not
    Write-Host '    (Tarihler Aralık 2026 itibarıyla Microsoft takvimine göredir.)' -ForegroundColor DarkGray
    if ($b.Durum -in @('Bitti', 'Yakında bitiyor')) {
        if (Read-Onay 'Windows Update sayfası açılsın mı?') { Open-Hedef -Dosya 'ms-settings:windowsupdate' }
    }
}
