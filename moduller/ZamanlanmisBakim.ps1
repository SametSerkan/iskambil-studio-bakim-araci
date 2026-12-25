# Zamanlanmış bakım: Görev Zamanlayıcı ile seçilen güvenli işleri belirlenen zamanda çalıştırır

$script:ZamanlamaGorevAdi = 'IskambilStudio_ZamanlanmisBakim'
$script:YedekGorevAdi = 'IskambilStudio_ZamanlanmisYedek'
# Görev yönetici yetkisiyle parola sormadan çalışır. Bu yüzden Masaüstü'ndeki dosyaları değil,
# yalnızca yöneticinin değiştirebildiği bu klasördeki kopyayı çalıştırır.
$script:ZamanlamaKlasoru = Join-Path $env:ProgramFiles 'IskambilStudio\Bakim'
$script:HaftaGunleri = 'Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'

# Bilerek kısa: onarım, kurulum, güncelleme ve ağ ayarı işleri gözetimsiz çalıştırılmaz
function Get-ZamanlamaGorevleri {
    return [ordered]@{
        gecici   = @{ Ad = 'Geçici dosyaları temizle';                                    Is = { [void](Invoke-GeciciDosyaTemizligi) } }
        cop      = @{ Ad = 'Geri Dönüşüm Kutusu''nu boşalt (dosyalar kalıcı silinir)';    Is = { [void](Invoke-GeriDonusumTemizligi) } }
        tarayici = @{ Ad = 'Tarayıcı önbelleğini temizle';                                Is = { [void](Invoke-TarayiciOnbellekTemizligi) } }
        virus    = @{ Ad = 'Hızlı virüs taraması';                                        Is = { Start-DefenderTaramasi -Tur QuickScan } }
        saglik   = @{ Ad = 'Sağlık kontrolü (hiçbir şeyi değiştirmez)';                   Is = { Show-SaglikKontrolu } }
        # Ayrı ve yetkisiz bir görevle çalışır (YedekCalistir.ps1)
        yedek    = @{ Ad = 'Yedek al (Yedekleme ayarlarındaki klasörler)';                Is = $null; Ayri = $true }
    }
}

function Assert-ZamanlamaAyari {
    param($Ayar)
    if ($Ayar.Siklik -notin 'gunluk', 'haftalik', 'aylik') { throw 'Sıklık geçersiz.' }
    if ("$($Ayar.Saat)" -notmatch '^([01]\d|2[0-3]):[0-5]\d$') { throw 'Saat geçersiz.' }
    if ($Ayar.Siklik -eq 'haftalik' -and ($Ayar.Gun -lt 1 -or $Ayar.Gun -gt 7)) { throw 'Haftanın günü geçersiz.' }
    # 29-31 her ayda yok
    if ($Ayar.Siklik -eq 'aylik' -and ($Ayar.Gun -lt 1 -or $Ayar.Gun -gt 28)) { throw 'Ayın günü 1 ile 28 arasında olmalı.' }
    if (-not @($Ayar.Gorevler).Count) { throw 'Yapılacak işlerden en az biri seçilmeli.' }
    $bilinen = @((Get-ZamanlamaGorevleri).Keys)
    foreach ($g in $Ayar.Gorevler) { if ($bilinen -notcontains $g) { throw "Bilinmeyen iş: $g" } }
}

function Get-ZamanlamaXml {
    param($Ayar, [string]$Betik, [string]$Kullanici, [datetime]$Simdi = (Get-Date), [switch]$Yedek)
    Assert-ZamanlamaAyari $Ayar
    $saat, $dakika = "$($Ayar.Saat)".Split(':')
    $baslangic = $Simdi.Date.AddHours([int]$saat).AddMinutes([int]$dakika)
    # Geçmiş bir başlangıç, "kaçırıldı" sayılıp görevin kurulur kurulmaz çalışmasına yol açar
    if ($baslangic -le $Simdi) { $baslangic = $baslangic.AddDays(1) }

    switch ($Ayar.Siklik) {
        'gunluk' { $tekrar = '<ScheduleByDay><DaysInterval>1</DaysInterval></ScheduleByDay>' }
        'haftalik' {
            $gun = ([DayOfWeek]([int]$Ayar.Gun % 7)).ToString()
            $tekrar = "<ScheduleByWeek><DaysOfWeek><$gun /></DaysOfWeek><WeeksInterval>1</WeeksInterval></ScheduleByWeek>"
        }
        'aylik' {
            $aylar = -join ([Globalization.CultureInfo]::InvariantCulture.DateTimeFormat.MonthNames | Where-Object { $_ } | ForEach-Object { "<$_ />" })
            $tekrar = "<ScheduleByMonth><DaysOfMonth><Day>$([int]$Ayar.Gun)</Day></DaysOfMonth><Months>$aylar</Months></ScheduleByMonth>"
        }
    }
    $komut = "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -Command `". '$($Betik -replace "'", "''")'; Invoke-ZamanlanmisBakim`""
    $yetki = 'HighestAvailable'
    if ($Yedek) {
        # Yedek yönetici yetkisi istemez; yetkisiz çalışırsa yedek klasörü üzerinden sistem dosyalarına yazılamaz
        $komut = "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$Betik`""
        $yetki = 'LeastPrivilege'
    }
    $calistir = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    return @"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo><Description>İskambil Studio Bakım Aracı - zamanlanmış bakım</Description></RegistrationInfo>
  <Triggers>
    <CalendarTrigger>
      <StartBoundary>$($baslangic.ToString('s'))</StartBoundary>
      <Enabled>true</Enabled>
      $tekrar
    </CalendarTrigger>
  </Triggers>
  <Principals>
    <Principal id="Author">
      <UserId>$([Security.SecurityElement]::Escape($Kullanici))</UserId>
      <LogonType>InteractiveToken</LogonType>
      <RunLevel>$yetki</RunLevel>
    </Principal>
  </Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <StartWhenAvailable>true</StartWhenAvailable>
    <Enabled>true</Enabled>
    <ExecutionTimeLimit>PT2H</ExecutionTimeLimit>
  </Settings>
  <Actions Context="Author">
    <Exec>
      <Command>$([Security.SecurityElement]::Escape($calistir))</Command>
      <Arguments>$([Security.SecurityElement]::Escape($komut))</Arguments>
    </Exec>
  </Actions>
</Task>
"@
}

function Get-ZamanlamaOzeti {
    param($Ayar)
    switch ($Ayar.Siklik) {
        'gunluk'   { return "Her gün, saat $($Ayar.Saat)" }
        'haftalik' { return "Her hafta $($script:HaftaGunleri[[int]$Ayar.Gun - 1]) günü, saat $($Ayar.Saat)" }
        'aylik'    { return "Her ayın $($Ayar.Gun). günü, saat $($Ayar.Saat)" }
    }
}

function Test-ZamanlanmisGorev {
    param([string]$Ad)
    try { return [bool](Get-ScheduledTask -TaskName $Ad -ErrorAction Stop) } catch { return $false }
}

function Remove-ZamanlanmisGorev {
    param([string]$Ad)
    if (Test-ZamanlanmisGorev $Ad) { Unregister-ScheduledTask -TaskName $Ad -Confirm:$false -ErrorAction Stop }
}

# Kayıtlı seçimler; hiç kaydedilmediyse varsayılanlar. Açık/kapalı bilgisi Görev Zamanlayıcı'dan okunur.
function Get-ZamanlamaDurumu {
    param([string]$Klasor = $script:ZamanlamaKlasoru)
    $d = @{ Acik = $false; Siklik = 'haftalik'; Gun = 1; Saat = '12:00'; Gorevler = @('gecici', 'saglik') }
    $dosya = Join-Path $Klasor 'ayar.json'
    if (Test-Path -LiteralPath $dosya) {
        try {
            $k = Get-Content -LiteralPath $dosya -Raw -Encoding UTF8 | ConvertFrom-Json
            $d.Siklik = "$($k.Siklik)"; $d.Gun = [int]$k.Gun; $d.Saat = "$($k.Saat)"; $d.Gorevler = @($k.Gorevler)
        } catch { Write-Log "Zamanlama ayarı okunamadı: $($_.Exception.Message)" 'UYARI' }
    }
    foreach ($ad in $script:ZamanlamaGorevAdi, $script:YedekGorevAdi) {
        if (Test-ZamanlanmisGorev $ad) { $d.Acik = $true }
    }
    return $d
}

function Save-ZamanlamaAyari {
    param($Ayar, [string]$Klasor = $script:ZamanlamaKlasoru)
    [void][IO.Directory]::CreateDirectory($Klasor)
    $veri = [ordered]@{ Siklik = $Ayar.Siklik; Gun = [int]$Ayar.Gun; Saat = $Ayar.Saat; Gorevler = @($Ayar.Gorevler) }
    [IO.File]::WriteAllText((Join-Path $Klasor 'ayar.json'), ($veri | ConvertTo-Json), (New-Object Text.UTF8Encoding $true))
}

function Copy-ZamanlamaDosyalari {
    param([string]$Hedef = $script:ZamanlamaKlasoru)
    if ($Hedef.TrimEnd('\') -eq $script:KokKlasor.TrimEnd('\')) { return }
    [void][IO.Directory]::CreateDirectory($Hedef)
    $eski = Join-Path $Hedef 'moduller'
    if (Test-Path -LiteralPath $eski) { Remove-Item -LiteralPath $eski -Recurse -Force -ErrorAction Stop }
    Copy-Item -LiteralPath (Join-Path $script:KokKlasor 'moduller') -Destination $Hedef -Recurse -Force -ErrorAction Stop
    Copy-Item -LiteralPath $script:AnaBetik -Destination $Hedef -Force -ErrorAction Stop
}

# Araç güncellendiğinde zamanlanmış kopya eski sürümde kalmasın
function Update-ZamanlamaKopyasi {
    param([string]$Klasor = $script:ZamanlamaKlasoru)
    if (Test-Path -LiteralPath (Join-Path $Klasor (Split-Path $script:AnaBetik -Leaf))) { Copy-ZamanlamaDosyalari -Hedef $Klasor }
}

function Enable-Zamanlama {
    param($Ayar, [string]$Klasor = $script:ZamanlamaKlasoru)
    Assert-ZamanlamaAyari $Ayar
    $yedek = @($Ayar.Gorevler) -contains 'yedek'
    if ($yedek -and -not (Get-YedekAyari).Kayitli) { throw 'Önce Sistem araçları > Yedekleme ayarları ekranından klasörleri ve hedefi kaydedin.' }
    Copy-ZamanlamaDosyalari -Hedef $Klasor
    Save-ZamanlamaAyari $Ayar -Klasor $Klasor
    $kullanici = [Security.Principal.WindowsIdentity]::GetCurrent().Name

    if (@($Ayar.Gorevler | Where-Object { $_ -ne 'yedek' }).Count) {
        $xml = Get-ZamanlamaXml -Ayar $Ayar -Betik (Join-Path $Klasor (Split-Path $script:AnaBetik -Leaf)) -Kullanici $kullanici
        [void](Register-ScheduledTask -TaskName $script:ZamanlamaGorevAdi -Xml $xml -Force -ErrorAction Stop)
    } else { Remove-ZamanlanmisGorev $script:ZamanlamaGorevAdi }

    if ($yedek) {
        $xml = Get-ZamanlamaXml -Ayar $Ayar -Betik (Join-Path $Klasor 'moduller\YedekCalistir.ps1') -Kullanici $kullanici -Yedek
        [void](Register-ScheduledTask -TaskName $script:YedekGorevAdi -Xml $xml -Force -ErrorAction Stop)
    } else { Remove-ZamanlanmisGorev $script:YedekGorevAdi }
    Write-Basari "Zamanlanmış bakım açıldı: $(Get-ZamanlamaOzeti $Ayar)"
}

function Disable-Zamanlama {
    param([string]$Klasor = $script:ZamanlamaKlasoru)
    if ((Get-ZamanlamaDurumu -Klasor $Klasor).Acik) {
        Remove-ZamanlanmisGorev $script:ZamanlamaGorevAdi
        Remove-ZamanlanmisGorev $script:YedekGorevAdi
        Write-Basari 'Zamanlanmış bakım kapatıldı.'
    }
}
# Görev Zamanlayıcı bunu korumalı kopyadan çağırır; sonuç kayit.txt dosyasına yazılır
function Invoke-ZamanlanmisBakim {
    param([string]$Klasor = $script:KokKlasor)
    $dosya = Join-Path $Klasor 'kayit.txt'
    $utf8 = New-Object Text.UTF8Encoding $true
    $satirlar = @()
    if (Test-Path -LiteralPath $dosya) { $satirlar = @(Get-Content -LiteralPath $dosya -Encoding UTF8) }
    # Başlangıç satırı hemen yazılır: iş yarıda kesilirse bu da görünür
    $satirlar = @($satirlar) + "=== Başladı: $(Get-Date -Format 'dd.MM.yyyy HH:mm') ==="
    [IO.File]::WriteAllLines($dosya, [string[]]$satirlar, $utf8)

    $ilk = $script:Gecmis.Count
    $ayar = Get-ZamanlamaDurumu -Klasor $Klasor
    $gorevler = Get-ZamanlamaGorevleri
    foreach ($ad in $ayar.Gorevler) {
        if (-not $gorevler.Contains($ad) -or $gorevler[$ad].Ayri) { continue }
        try { & $gorevler[$ad].Is } catch { Write-Hata "$($gorevler[$ad].Ad) başarısız: $($_.Exception.Message)" }
    }
    $yeni = @(for ($i = $ilk; $i -lt $script:Gecmis.Count; $i++) { $script:Gecmis[$i] })
    $hata = @($yeni | Where-Object { $_.Seviye -eq 'HATA' }).Count
    $uyari = @($yeni | Where-Object { $_.Seviye -eq 'UYARI' }).Count

    $satirlar = @($satirlar) + @($yeni | ForEach-Object { "[$($_.Seviye)] $($_.Mesaj)" }) +
        "=== Bitti: $(Get-Date -Format 'dd.MM.yyyy HH:mm') — $hata sorun, $uyari uyarı ==="
    [IO.File]::WriteAllLines($dosya, [string[]]@($satirlar | Select-Object -Last 1000), $utf8)
}

# Son çalışmanın tek satırlık özeti; hiç çalışmadıysa $null
function Get-SonZamanlanmisBakim {
    param([string]$Klasor = $script:ZamanlamaKlasoru)
    $dosya = Join-Path $Klasor 'kayit.txt'
    if (-not (Test-Path -LiteralPath $dosya)) { return $null }
    $sinirlar = @(Get-Content -LiteralPath $dosya -Encoding UTF8 | Where-Object { $_ -like '=== *' })
    if (-not $sinirlar.Count) { return $null }
    $son = $sinirlar[-1].Trim('= ')
    if ($son -like 'Başladı:*') { return "Son zamanlanmış bakım yarım kaldı veya hâlâ sürüyor ($($son -replace '^Başladı:\s*', ''))" }
    return "Son zamanlanmış bakım: $($son -replace '^Bitti:\s*', '')"
}

# Pencere açılırken: kopyayı yeniler ve son sonuçları günlüğe yazar
function Initialize-Zamanlama {
    try { $y = Get-SonYedek; if ($y) { Write-Log $y $(if ($y -match ' 0 hata') { 'BILGI' } else { 'UYARI' }) } } catch { }
    try { Update-ZamanlamaKopyasi } catch { Write-Log "Zamanlanmış bakım kopyası yenilenemedi: $($_.Exception.Message)" 'UYARI' }
    try {
        $son = Get-SonZamanlanmisBakim
        if ($son) {
            $seviye = if ($son -match ' 0 sorun, 0 ') { 'BILGI' } else { 'UYARI' }
            Write-Log $son $seviye
        }
    } catch { }
}
