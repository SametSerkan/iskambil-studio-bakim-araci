# Ortak yazdırma, soru sorma ve yardımcı fonksiyonlar

# İşlem geçmişi sadece bellekte tutulur; dosyaya yazılmaz, uygulama kapanınca silinir
$script:Gecmis = New-Object System.Collections.Generic.List[object]

function Write-Log {
    param([string]$Mesaj, [string]$Seviye = 'BILGI')
    $script:Gecmis.Add([pscustomobject]@{ Zaman = Get-Date; Seviye = $Seviye; Mesaj = $Mesaj })
    if ($script:Gecmis.Count -gt 2000) { $script:Gecmis.RemoveRange(0, 500) }
    # Pencerenin başlattığı alt süreçte kayıtlar ana pencereye standart çıktıyla iletilir
    if ($script:PencereIsiModu) { [Console]::Out.WriteLine("##IS|$Seviye|" + ($Mesaj -replace '[\r\n]+', ' ')) }
}


function Write-Bilgi  { param([string]$m) Write-Host "  • $m" -ForegroundColor Cyan;   Write-Log $m 'BILGI' }
function Write-Basari { param([string]$m) Write-Host "  √ $m" -ForegroundColor Green;  Write-Log $m 'BASARI' }
function Write-Uyari  { param([string]$m) Write-Host "  ! $m" -ForegroundColor Yellow; Write-Log $m 'UYARI' }
function Write-Hata   { param([string]$m) Write-Host "  × $m" -ForegroundColor Red;    Write-Log $m 'HATA' }

function Write-Adim {
    param([string]$m)
    Write-Host ''
    Write-Host '  ► ' -NoNewline -ForegroundColor Magenta
    Write-Host $m -ForegroundColor White
    Write-Log $m 'ADIM'
}

function Write-Satir {
    param([string]$Etiket, $Deger)
    Write-Host ('    {0,-24}' -f $Etiket) -NoNewline -ForegroundColor DarkGray
    Write-Host "$Deger" -ForegroundColor White
}

# Çerçeve içine renkli parçalardan oluşan bir satır yazar
function Write-KutuSatiri {
    param([object[]]$Parcalar, [int]$Genislik = 64)
    Write-Host '  ║' -NoNewline -ForegroundColor DarkCyan
    $uzunluk = 0
    foreach ($p in $Parcalar) {
        Write-Host $p[0] -NoNewline -ForegroundColor $p[1]
        $uzunluk += $p[0].Length
    }
    Write-Host (' ' * [math]::Max(0, $Genislik - $uzunluk)) -NoNewline
    Write-Host '║' -ForegroundColor DarkCyan
}

function Write-Baslik {
    param([string]$Baslik)
    Clear-Host
    $g = 64
    Write-Host ''
    Write-Host ('  ╔' + ('═' * $g) + '╗') -ForegroundColor DarkCyan
    Write-KutuSatiri -Genislik $g -Parcalar @(
        @('  ', 'White'), @('♠', 'White'), @(' ', 'White'), @('♥', 'Red'), @(' ', 'White'),
        @('♦', 'Red'), @(' ', 'White'), @('♣', 'White'), @('   ', 'White'),
        @($script:AracAdi, 'White'), @("  v$script:Surum", 'DarkGray')
    )
    Write-KutuSatiri -Genislik $g -Parcalar @(
        @('            ', 'White'), @("Hazırlayan: $script:Hazirlayan", 'DarkGray')
    )
    Write-Host ('  ╚' + ('═' * $g) + '╝') -ForegroundColor DarkCyan
    if ($Baslik) {
        Write-Host "  $Baslik" -ForegroundColor Cyan
    }
    Write-Host ''
}

function Write-MenuOgesi {
    param([string]$No, [string]$Ad, [string]$Aciklama, [switch]$Oneri,
          [int]$NoGen = 3, [int]$AdGen = 20, [bool]$TekSatir = $true, [switch]$Soluk)
    $noMetin = ('[' + $No + ']').PadLeft($NoGen)
    $noRenk = 'Yellow'; $adRenk = 'White'
    if ($Soluk) { $noRenk = 'DarkGray'; $adRenk = 'DarkGray' }
    Write-Host "  $noMetin  " -NoNewline -ForegroundColor $noRenk
    if ($TekSatir -and $Aciklama) {
        Write-Host $Ad.PadRight($AdGen) -NoNewline -ForegroundColor $adRenk
        Write-Host "   $Aciklama" -NoNewline -ForegroundColor DarkGray
    } else {
        Write-Host $Ad -NoNewline -ForegroundColor $adRenk
    }
    if ($Oneri) { Write-Host '  (önerilen)' -NoNewline -ForegroundColor Green }
    Write-Host ''
    if (-not $TekSatir -and $Aciklama) {
        Write-Host ((' ' * ($NoGen + 4)) + $Aciklama) -ForegroundColor DarkGray
    }
}

# Menü: her öğe @{ N; Ad; Aciklama; Oneri } veya grup başlığı @{ Grup }
# Pencere yeterince genişse açıklama aynı satırda, değilse altında gösterilir.
function Write-Menu {
    param([object[]]$Ogeler, [string]$CikisMetni = 'Vazgeç', [switch]$CikisYok)
    $genislik = 120
    try { $genislik = [Console]::WindowWidth } catch { }
    $secenekler = @($Ogeler | Where-Object { $_.N })
    $adGen = [int](($secenekler | ForEach-Object { "$($_.Ad)".Length } | Measure-Object -Maximum).Maximum)
    $noGen = [int](($secenekler | ForEach-Object { "$($_.N)".Length } | Measure-Object -Maximum).Maximum) + 2
    $tekSatir = $true
    foreach ($o in $secenekler) {
        $uzunluk = 2 + $noGen + 2 + $adGen + 3 + "$($o.Aciklama)".Length
        if ($o.Oneri) { $uzunluk += 12 }
        if ($uzunluk -ge ($genislik - 1)) { $tekSatir = $false }
    }
    $ilk = $true
    foreach ($o in $Ogeler) {
        if ($o.Grup) {
            if (-not $ilk) { Write-Host '' }
            $ilk = $false
            $cizgi = '─' * [math]::Max(4, 60 - "$($o.Grup)".Length)
            Write-Host ("  ── {0} {1}" -f $o.Grup, $cizgi) -ForegroundColor DarkCyan
            continue
        }
        $ilk = $false
        Write-MenuOgesi -No $o.N -Ad $o.Ad -Aciklama $o.Aciklama -Oneri:([bool]$o.Oneri) `
            -NoGen $noGen -AdGen $adGen -TekSatir $tekSatir
    }
    if (-not $CikisYok) {
        Write-Host ''
        Write-Host ('  ' + ('─' * 66)) -ForegroundColor DarkGray
        Write-MenuOgesi -No '0' -Ad $CikisMetni -NoGen $noGen -AdGen $adGen -TekSatir $true -Soluk
    }
}

function Read-Secim {
    param([string]$Ipucu = 'Seçiminiz')
    Write-Host ''
    Write-Host "  ► $Ipucu" -NoNewline -ForegroundColor Yellow
    Write-Host ': ' -NoNewline -ForegroundColor Yellow
    $giris = Read-Host
    if ($null -eq $giris) { return '' }
    return $giris.Trim()
}

function Wait-Devam {
    Write-Host ''
    Write-Host ('  ' + ('─' * 66)) -ForegroundColor DarkGray
    Write-Host '  Devam etmek için Enter tuşuna basın...' -NoNewline -ForegroundColor DarkGray
    [void](Read-Host)
}

function Read-Onay {
    param([string]$Soru)
    Write-Host "  ? $Soru " -NoNewline -ForegroundColor Yellow
    Write-Host '(E/H): ' -NoNewline -ForegroundColor DarkGray
    $cevap = Read-Host
    return ($cevap -match '^\s*(e|evet|y|yes)\s*$')
}

function Write-GecersizSecim {
    Write-Uyari 'Geçersiz seçim, lütfen listedeki numaralardan birini girin.'
    Start-Sleep -Seconds 1
}

function Format-Boyut {
    param([double]$Bayt)
    if ($Bayt -ge 1GB)     { return '{0:N2} GB' -f ($Bayt / 1GB) }
    elseif ($Bayt -ge 1MB) { return '{0:N1} MB' -f ($Bayt / 1MB) }
    elseif ($Bayt -ge 1KB) { return '{0:N0} KB' -f ($Bayt / 1KB) }
    else                   { return '{0:N0} bayt' -f $Bayt }
}

function Get-KlasorBoyutu {
    param([string]$Yol)
    if (-not (Test-Path -LiteralPath $Yol)) { return [int64]0 }
    $toplam = (Get-ChildItem -LiteralPath $Yol -Recurse -Force -File -ErrorAction SilentlyContinue |
               Measure-Object -Property Length -Sum).Sum
    if ($toplam) { return [int64]$toplam } else { return [int64]0 }
}

function Get-BosAlan {
    param([string]$Surucu = $env:SystemDrive)
    $disk = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='$Surucu'" -ErrorAction SilentlyContinue
    if ($disk) { return [int64]$disk.FreeSpace } else { return [int64]0 }
}

# Harici komutu aynı pencerede canlı çıktıyla çalıştırır, çıkış kodunu $script:SonKod'a yazar
function Invoke-Harici {
    param(
        [Parameter(Mandatory = $true)][string]$Dosya,
        [string]$Arguman = '',
        [string]$Aciklama
    )
    if ($Aciklama) { Write-Adim $Aciklama }
    Write-Log "Komut: $Dosya $Arguman"
    try {
        $parametre = @{ FilePath = $Dosya; NoNewWindow = $true; PassThru = $true; ErrorAction = 'Stop' }
        if ($Arguman) { $parametre.ArgumentList = $Arguman }
        $islem = Start-Process @parametre
        $null = $islem.Handle
        $islem.WaitForExit()
        $script:SonKod = $islem.ExitCode
        Write-Log "Çıkış kodu: $script:SonKod"
    } catch {
        $script:SonKod = -1
        Write-Hata "$Dosya çalıştırılamadı: $($_.Exception.Message)"
    }
}

function Write-Sonuc {
    param([string]$IslemAdi)
    if ($script:SonKod -eq 0) { Write-Basari "$IslemAdi tamamlandı." }
    else { Write-Uyari "$IslemAdi tamamlandı, çıkış kodu: $script:SonKod (ayrıntılar İşlem geçmişinde)." }
}

function Open-Hedef {
    param([string]$Dosya, [string]$Arguman)
    try {
        if ($Arguman) { Start-Process -FilePath $Dosya -ArgumentList $Arguman -ErrorAction Stop }
        else          { Start-Process -FilePath $Dosya -ErrorAction Stop }
        Write-Log "Açıldı: $Dosya $Arguman"
    } catch {
        Write-Hata "Açılamadı: $($_.Exception.Message)"
        Start-Sleep -Seconds 2
    }
}

function Read-Surucu {
    $giris = (Read-Host "  Sürücü harfi [$($env:SystemDrive.TrimEnd(':'))]").Trim().TrimEnd(':')
    if (-not $giris) { return $env:SystemDrive }
    if ($giris -match '^[A-Za-z]$') { return ($giris.ToUpper() + ':') }
    Write-Uyari 'Geçersiz sürücü harfi.'
    return $null
}
