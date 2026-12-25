# Kurulum ve kaldırma: araç Program Files'a kopyalanır, logolu kısayollar ve kaldırma kaydı eklenir.
# Program Files'ı yalnızca yönetici değiştirebildiği için araç oradan çalışınca başka programlar
# dosyalarını değiştirip yönetici yetkisi kazanamaz.

$script:KurulumKoku = Join-Path $env:ProgramFiles 'IskambilStudio'
$script:KaldirmaAnahtari = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\IskambilStudioBakim'

# Her boyut ayrı PNG olarak saklanan bir .ico dosyası
function Save-LogoSimgesi {
    param([string]$Yol)
    $boyutlar = 16, 32, 48, 64, 256
    $resimler = @(foreach ($b in $boyutlar) {
            $resim = New-LogoResmi $b
            $akis = New-Object IO.MemoryStream
            $resim.Save($akis, [System.Drawing.Imaging.ImageFormat]::Png)
            $resim.Dispose()
            , $akis.ToArray()
        })
    $dosya = New-Object IO.BinaryWriter([IO.File]::Create($Yol))
    try {
        $dosya.Write([uint16]0); $dosya.Write([uint16]1); $dosya.Write([uint16]$boyutlar.Count)
        $konum = 6 + 16 * $boyutlar.Count
        for ($i = 0; $i -lt $boyutlar.Count; $i++) {
            $kenar = [byte]($boyutlar[$i] % 256)   # 256 piksel 0 yazılır
            $dosya.Write($kenar); $dosya.Write($kenar); $dosya.Write([byte]0); $dosya.Write([byte]0)
            $dosya.Write([uint16]1); $dosya.Write([uint16]32)
            $dosya.Write([uint32]$resimler[$i].Length); $dosya.Write([uint32]$konum)
            $konum += $resimler[$i].Length
        }
        foreach ($r in $resimler) { $dosya.Write([byte[]]$r) }
    } finally { $dosya.Dispose() }
}

# Başlatıcı .exe, Windows 10/11 ile gelen .NET derleyicisiyle üretilir.
# GitHub bunu Setup.exe için önceden derler (.github\workflows\kurulum.yml).
function Build-AracBaslatici {
    param([string]$Cikti, [string]$Simge)
    $csc = Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
    if (-not (Test-Path -LiteralPath $csc)) { throw "Derleyici bulunamadı: $csc" }
    $kaynak = Join-Path $script:KokKlasor 'moduller'
    $sonuc = & $csc /nologo /target:winexe /codepage:65001 "/out:$Cikti" "/win32icon:$Simge" "/win32manifest:$(Join-Path $kaynak 'Baslatici.manifest')" (Join-Path $kaynak 'Baslatici.cs')
    if ($LASTEXITCODE -ne 0) { throw "Başlatıcı derlenemedi: $($sonuc -join ' ')" }
}

# Hazır derlenmiş başlatıcı varsa (Setup.exe) o kopyalanır, yoksa (Kur.bat) burada derlenir
function New-AracBaslatici {
    param([string]$Hedef)
    $son = Join-Path $Hedef "$script:AracAdi.exe"
    $hazir = Join-Path $script:KokKlasor 'hazir\baslatici.exe'
    if (Test-Path -LiteralPath $hazir) { Copy-Item -LiteralPath $hazir -Destination $son -Force -ErrorAction Stop; return }
    # Türkçe ad derlemeden sonra verilir
    $gecici = Join-Path $Hedef 'baslatici.exe'
    Build-AracBaslatici -Cikti $gecici -Simge (Join-Path $Hedef 'logo.ico')
    Move-Item -LiteralPath $gecici -Destination $son -Force -ErrorAction Stop
}
function New-AracKisayolu {
    param([string]$Klasor, [string]$Hedef)
    $gecici = Join-Path $Klasor 'IskambilBakim-gecici.lnk'
    $k = (New-Object -ComObject WScript.Shell).CreateShortcut($gecici)
    $k.TargetPath = Join-Path $Hedef 'baslatici-hedef.exe'
    $k.WorkingDirectory = $Hedef
    $k.Save()
    # WScript.Shell bazı sistemlerde Türkçe harfleri bozuyor: hedef Shell.Application ile yazılır
    $kabuk = New-Object -ComObject Shell.Application
    $baglanti = $kabuk.NameSpace($Klasor).ParseName('IskambilBakim-gecici.lnk').GetLink
    $baglanti.Path = Join-Path $Hedef "$script:AracAdi.exe"
    $baglanti.WorkingDirectory = $Hedef
    $baglanti.Description = $script:AracAdi
    $baglanti.Save()
    Move-Item -LiteralPath $gecici -Destination (Join-Path $Klasor "$script:AracAdi.lnk") -Force -ErrorAction Stop
}
function Install-BakimAraci {
    param(
        [string]$Hedef = (Join-Path $script:KurulumKoku 'Uygulama'),
        [string]$MasaustuKlasoru = [Environment]::GetFolderPath('CommonDesktopDirectory'),
        [string]$BaslatKlasoru = [Environment]::GetFolderPath('CommonPrograms'),
        [string]$KayitAnahtari = $script:KaldirmaAnahtari
    )
    if ($Hedef.TrimEnd('\') -eq $script:KokKlasor.TrimEnd('\')) { throw 'Kurulu kopyadan kurulum yapılamaz. İndirdiğiniz klasördeki Kur.bat dosyasını çalıştırın.' }
    Add-Type -AssemblyName System.Drawing -ErrorAction Stop

    [void][IO.Directory]::CreateDirectory($Hedef)
    $eski = Join-Path $Hedef 'moduller'
    if (Test-Path -LiteralPath $eski) { Remove-Item -LiteralPath $eski -Recurse -Force -ErrorAction Stop }
    Copy-Item -LiteralPath (Join-Path $script:KokKlasor 'moduller') -Destination $Hedef -Recurse -Force -ErrorAction Stop
    Copy-Item -LiteralPath $script:AnaBetik -Destination $Hedef -Force -ErrorAction Stop
    $winDeck = Join-Path $Hedef 'WinDeck'
    if (Test-Path -LiteralPath $winDeck) { Remove-Item -LiteralPath $winDeck -Recurse -Force -ErrorAction Stop }
    Copy-Item -LiteralPath (Join-Path $script:KokKlasor 'WinDeck') -Destination $Hedef -Recurse -Force -ErrorAction Stop
    # Önceki sürümün kök klasördeki katalog dosyası artık kullanılmıyor
    Remove-Item -LiteralPath (Join-Path $Hedef 'katalog.json') -Force -ErrorAction SilentlyContinue
    Get-ChildItem -LiteralPath $Hedef -Recurse -File | Unblock-File -ErrorAction SilentlyContinue

    Save-LogoSimgesi (Join-Path $Hedef 'logo.ico')
    New-AracBaslatici -Hedef $Hedef
    foreach ($klasor in $MasaustuKlasoru, $BaslatKlasoru) { New-AracKisayolu -Klasor $klasor -Hedef $Hedef }

    $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (-not (Test-Path $KayitAnahtari)) { [void](New-Item -Path $KayitAnahtari -Force -ErrorAction Stop) }
    $degerler = @{
        DisplayName     = $script:AracAdi
        DisplayVersion  = $script:Surum
        Publisher       = $script:Hazirlayan
        DisplayIcon     = Join-Path $Hedef 'logo.ico'
        InstallLocation = $Hedef
        UninstallString = "`"$powershell`" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$(Join-Path $Hedef 'moduller\Kaldir.ps1')`""
    }
    foreach ($d in $degerler.Keys) { Set-ItemProperty -Path $KayitAnahtari -Name $d -Value $degerler[$d] -ErrorAction Stop }
    foreach ($d in 'NoModify', 'NoRepair') { Set-ItemProperty -Path $KayitAnahtari -Name $d -Value 1 -Type DWord -ErrorAction Stop }
    Write-Basari "Kurulum tamamlandı: $Hedef"
}

# Yedeklere (hedef diskteki kopyalara) dokunulmaz
function Uninstall-BakimAraci {
    param(
        [string]$Kok = $script:KurulumKoku,
        [string]$MasaustuKlasoru = [Environment]::GetFolderPath('CommonDesktopDirectory'),
        [string]$BaslatKlasoru = [Environment]::GetFolderPath('CommonPrograms'),
        [string]$KayitAnahtari = $script:KaldirmaAnahtari
    )
    # Yanlış bir yol verilirse başka klasör silinmesin
    if ((Split-Path $Kok -Leaf) -ne 'IskambilStudio') { throw "Beklenmeyen kurulum klasörü: $Kok" }
    Remove-ZamanlanmisGorev $script:ZamanlamaGorevAdi
    Remove-ZamanlanmisGorev $script:YedekGorevAdi
    foreach ($klasor in $MasaustuKlasoru, $BaslatKlasoru) {
        $lnk = Join-Path $klasor "$script:AracAdi.lnk"
        if (Test-Path -LiteralPath $lnk) { Remove-Item -LiteralPath $lnk -Force -ErrorAction Stop }
    }
    # Aynı klasörde başka bir program da olabilir: yalnızca bu aracın yazdıkları silinir
    foreach ($ad in 'Uygulama', 'Bakim', 'MaviEkran', 'Guncelleme', 'yedek.json') {
        $yol = Join-Path $Kok $ad
        if (Test-Path -LiteralPath $yol) { Remove-Item -LiteralPath $yol -Recurse -Force -ErrorAction Stop }
    }
    if ((Test-Path -LiteralPath $Kok) -and -not (Get-ChildItem -LiteralPath $Kok -Force)) { Remove-Item -LiteralPath $Kok -Force -ErrorAction Stop }
    if (Test-Path $KayitAnahtari) { Remove-Item -Path $KayitAnahtari -Recurse -Force -ErrorAction Stop }
    Write-Basari 'Araç kaldırıldı.'
}
