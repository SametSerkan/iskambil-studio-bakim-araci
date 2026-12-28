<#
    =====================================================================
     İskambil Studio Bakım Aracı v1.3
    =====================================================================
     Birleştirilen scriptler:
       - Windows Uygulama ve Ayar Yöneticisi.bat  (ayar kısayolları)
       - birleşmiş.ps1                            (bakım, ağ, güvenlik)
       - powershell.ps1                           (sistem araçları)
       - a.bat                                    (DISM + SFC onarımı)
       - düzelt.bat                               (internet testi, winget)
       - temizle(temp).bat / temizleme hızlı.bat  (temizlik)
       - update.ps1                               (Windows Update)
       - WingetYukleyici.ps1                      (WinDeck klasörü, Uygulama Yükleyici)

     Kod, moduller klasöründe özelliklerine göre ayrılmıştır; bu dosya
     onları yükler. Yeni bir bölüm eklenirse aşağıdaki listeye yazılır.

     WinDeck\katalog.json (isteğe bağlı) Uygulama Yükleyici
     listesine ek uygulamalar ekler.

     Kurulum:
       Kur.bat dosyasını çalıştırın (güncellemek için de aynısı).

     Kurmadan çalıştırma:
       Dosyaya sağ tıklayın > "PowerShell ile Çalıştır".
       Araç yönetici yetkisini kendisi ister.
       Çalışmazsa PowerShell'de şunu kullanın:
         powershell -ExecutionPolicy Bypass -File ".\IskambilStudio_Bakim_Araci.ps1"

     Hazırlayan: İskambil Studio

     Yapılan işlemler pencerenin altındaki günlükte görünür;
     dosyaya yazılmaz, uygulama kapanınca silinir.
    =====================================================================
#>

# Yönetici yetkisiyle çalışırken modüller kullanıcının yazabildiği klasörlerde aranmaz
$env:PSModulePath = "$PSHOME\Modules;$([Environment]::GetFolderPath('ProgramFiles'))\WindowsPowerShell\Modules"

$script:AracAdi = 'İskambil Studio Bakım Aracı'
$script:Surum   = '1.3'
$script:Hazirlayan = 'İskambil Studio'
$script:SonKod  = 0
# Bölüm dosyaları kendi yollarını değil bunları kullanır
$script:AnaBetik  = $PSCommandPath
$script:KokKlasor = $PSScriptRoot

# Beklenmeyen bir hata olursa pencere kapanmasın, hata ekranda kalsın
trap {
    if (Get-Command Set-KonsolGorunumu -ErrorAction SilentlyContinue) { Set-KonsolGorunumu 'Geri' }
    Write-Host ''
    Write-Host '  ==================== BEKLENMEYEN HATA ====================' -ForegroundColor Red
    Write-Host "  $($_.Exception.Message)" -ForegroundColor Red
    if ($_.InvocationInfo) {
        Write-Host ("  {0} satır {1}: {2}" -f (Split-Path "$($_.InvocationInfo.ScriptName)" -Leaf), $_.InvocationInfo.ScriptLineNumber, $_.InvocationInfo.Line.Trim()) -ForegroundColor Yellow
    }
    Write-Host '  ==========================================================' -ForegroundColor Red
    [void](Read-Host '  Kapatmak için Enter tuşuna basın')
    [Environment]::Exit(1)
}

if ($PSVersionTable.PSVersion.Major -lt 5) {
    Write-Host '  Bu araç PowerShell 5.1 veya üstünü gerektirir (Windows 10/11).' -ForegroundColor Red
    Write-Host "  Bu bilgisayardaki sürüm: $($PSVersionTable.PSVersion)" -ForegroundColor Red
    [void](Read-Host '  Kapatmak için Enter')
    exit
}

#region ------------------------- YÖNETİCİ KONTROLÜ -------------------------

function Test-Yonetici {
    $kimlik = [Security.Principal.WindowsIdentity]::GetCurrent()
    $rol    = New-Object Security.Principal.WindowsPrincipal($kimlik)
    return $rol.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-Yonetici)) {
    Write-Host ''
    Write-Host "  $script:AracAdi yönetici yetkisi gerektirir." -ForegroundColor Yellow
    if ($PSCommandPath) {
        Write-Host "  Yönetici olarak yeniden başlatılıyor, açılan pencerede `"Evet`" deyin..." -ForegroundColor Yellow
        try {
            Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" `
                -ArgumentList "-NoProfile -NoExit -ExecutionPolicy Bypass -File `"$PSCommandPath`"" `
                -Verb RunAs -ErrorAction Stop
        } catch {
            Write-Host "  Yönetici olarak başlatılamadı: $($_.Exception.Message)" -ForegroundColor Red
            [void](Read-Host '  Kapatmak için Enter')
        }
    } else {
        Write-Host "  PowerShell'i `"Yönetici olarak çalıştır`" ile açıp scripti yeniden başlatın." -ForegroundColor Red
        [void](Read-Host '  Çıkmak için Enter')
    }
    exit
}

try { $Host.UI.RawUI.WindowTitle = "$script:AracAdi v$script:Surum (Yönetici)" } catch { }

# 32 bit PowerShell'den çalıştırılırsa sfc/dism için doğru klasörü kullan
if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
    $script:Sys32 = Join-Path $env:SystemRoot 'Sysnative'
} else {
    $script:Sys32 = Join-Path $env:SystemRoot 'System32'
}

$masaustu = [Environment]::GetFolderPath('Desktop')
if (-not $masaustu -or -not (Test-Path -LiteralPath $masaustu)) { $masaustu = $env:USERPROFILE }
$script:Masaustu = $masaustu

#endregion


#region ------------------------- BÖLÜMLER -------------------------

# Sıra önemlidir: bazı bölümler yüklenirken kendinden önceki fonksiyonları çağırır.
$bolumler = @(
    'Cekirdek'
    'Temizlik'
    'SistemOnarimi'
    'Ag'
    'Guncellemeler'
    'Guvenlik'
    'SistemAraclari'
    'WindowsDestek'
    'SaglikKontrolu'
    'GeriYukleme'
    'DiskSagligi'
    'CokmeGecmisi'
    'MaviEkran'
    'KucukAraclar'
    'BaslangicProgramlari'
    'DonanimVeLisans'
    'SurucuYedegi'
    'SistemRaporu'
    'HizliErisim'
    'UygulamaYukleyici'
    'HizliBakim'
    'AnlikDurum'
    'Yedekleme'
    'ZamanlanmisBakim'
    'Kurulum'
    'Guncelleme'
    'Arayuz\IsTablosu'
    'Arayuz\IsCalistirma'
    'Arayuz\Gorunum'
    'Arayuz\Logo'
    'Arayuz\Acilis'
    'Arayuz\ZamanlamaPenceresi'
    'Arayuz\YedeklemePenceresi'
    'Arayuz\AnlikDurumPaneli'
    'Arayuz\Pencere'
)
# Bölümler yüklenirken boş beklenmesin diye önce açılış ekranı gösterilir
$script:AcilisEkrani = $null
if ($MyInvocation.InvocationName -ne '.') {
    try {
        foreach ($bolum in 'Gorunum', 'Logo', 'Acilis') { . (Join-Path $script:KokKlasor "moduller\Arayuz\$bolum.ps1") }
        $script:AcilisEkrani = Show-AcilisEkrani
    } catch { }
}

foreach ($bolum in $bolumler) { . (Join-Path $script:KokKlasor "moduller\$bolum.ps1") }

#endregion


#region ------------------------- BAŞLANGIÇ -------------------------

Write-Log ("{0} v{1} başlatıldı (kullanıcı: {2}, bilgisayar: {3})" -f $script:AracAdi, $script:Surum, $env:USERNAME, $env:COMPUTERNAME)

# Script dot-source edilirse (paralel kurulumun alt süreçleri böyle yükler)
# yalnızca fonksiyonlar tanımlanır, menü açılmaz.
if ($MyInvocation.InvocationName -eq '.') { return }

try { Start-BakimArayuzu }
catch {
    if ($script:AcilisEkrani) { $script:AcilisEkrani.Dispose() }
    $mesaj = "Pencere açılamadı: $($_.Exception.Message)"
    Write-Log $mesaj 'HATA'
    Set-KonsolGorunumu 'Geri'
    Write-Hata $mesaj
    try { [void][System.Windows.Forms.MessageBox]::Show($mesaj, $script:AracAdi, 'OK', 'Error') } catch { [void](Read-Host '  Kapatmak için Enter tuşuna basın') }
    [Environment]::Exit(1)
}
#endregion
