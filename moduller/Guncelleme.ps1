# Güncelleme: GitHub'daki son sürüme bakar, Setup dosyasını indirir, doğrular ve kurar.
# Araç yönetici yetkisiyle çalıştığı için hiçbir şey sorulmadan kurulmaz; dosya yalnızca bu
# depodan alınır ve GitHub'ın bildirdiği SHA256 özetiyle karşılaştırılır.

$script:SurumAdresi = 'https://api.github.com/repos/SametSerkan/iskambil-studio-bakim-araci/releases/latest'
$script:IndirmeKoku = 'https://github.com/SametSerkan/iskambil-studio-bakim-araci/releases/download/'

# Yayın bilgisinden kurulabilecek yeni sürümü çıkarır; yoksa $null
function ConvertFrom-SurumYaniti {
    param($Yanit, [string]$Mevcut)
    $yeni = $null; $eski = $null
    $metin = "$($Yanit.tag_name)" -replace '^v', ''
    if (-not [version]::TryParse($metin, [ref]$yeni) -or -not [version]::TryParse($Mevcut, [ref]$eski)) { return $null }
    if ($yeni -le $eski) { return $null }
    $dosya = @($Yanit.assets | Where-Object { $_.name -eq 'IskambilBakim-Setup.exe' })[0]
    if (-not $dosya) { return $null }
    if (-not "$($dosya.browser_download_url)".StartsWith($script:IndirmeKoku, [StringComparison]::Ordinal)) { return $null }
    if ("$($dosya.digest)" -notmatch '^sha256:([0-9a-fA-F]{64})$') { return $null }
    return @{ Surum = $metin; Adres = "$($dosya.browser_download_url)"; Ozet = $Matches[1].ToLower() }
}

# Ayrı bir çalışma alanında da koşar: bu yüzden metin olarak tutulur
function Get-GuncellemeSorgusuBetigi {
    return @"
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
`$ProgressPreference = 'SilentlyContinue'
Invoke-RestMethod -Uri '$script:SurumAdresi' -UserAgent 'IskambilBakim' -TimeoutSec 15 -ErrorAction Stop
"@
}

function Get-SonYayin { & ([scriptblock]::Create((Get-GuncellemeSorgusuBetigi))) }

# İndirilen dosya özeti tutmazsa silinir ve çalıştırılmaz
function Save-Guncelleme {
    param($Bilgi, [string]$Klasor, [scriptblock]$Indir)
    if (-not $Indir) {
        $Indir = {
            param($adres, $yol)
            $ProgressPreference = 'SilentlyContinue'
            Invoke-WebRequest -Uri $adres -OutFile $yol -UseBasicParsing -UserAgent 'IskambilBakim' -TimeoutSec 300 -ErrorAction Stop
        }
    }
    [void][IO.Directory]::CreateDirectory($Klasor)
    $yol = Join-Path $Klasor 'IskambilBakim-Setup.exe'
    & $Indir $Bilgi.Adres $yol
    if ((Get-FileHash -LiteralPath $yol -Algorithm SHA256).Hash -ne $Bilgi.Ozet) {
        Remove-Item -LiteralPath $yol -Force -ErrorAction SilentlyContinue
        throw 'İndirilen dosya doğrulanamadı; kurulmadı.'
    }
    return $yol
}

# Penceredeki "Güncelle" düğmesinin işi (alt süreçte çalışır)
function Update-BakimAraci {
    param(
        # Program Files altı: indirilen dosyayı yönetici olmayan programlar değiştiremez
        [string]$Klasor = (Join-Path $script:KurulumKoku 'Guncelleme'),
        [scriptblock]$Indir,
        [scriptblock]$Calistir
    )
    if (-not $Calistir) {
        $Calistir = { param($dosya, $arg) (Start-Process -FilePath $dosya -ArgumentList $arg -Wait -PassThru -ErrorAction Stop).ExitCode }
    }
    $bilgi = ConvertFrom-SurumYaniti (Get-SonYayin) $script:Surum
    if (-not $bilgi) { throw 'Kurulacak yeni bir sürüm bulunamadı.' }
    try {
        Write-Adim "v$($bilgi.Surum) indiriliyor"
        $yol = Save-Guncelleme $bilgi -Klasor $Klasor -Indir $Indir
        Write-Adim 'Kuruluyor'
        $kod = & $Calistir $yol @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/SP-')
        if ($kod -ne 0) { throw "Güncelleme kurulamadı (kod $kod)." }
        Write-Basari "v$($bilgi.Surum) kuruldu. Araç yeniden açılıyor."
    } finally {
        if (Test-Path -LiteralPath $Klasor) { Remove-Item -LiteralPath $Klasor -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

# Açılışı bekletmemek için arkada bakılır; internet yoksa sessizce geçilir
function Start-GuncellemeDenetimi {
    param($P, [string]$Betik = (Get-GuncellemeSorgusuBetigi))
    try {
        $ps = [PowerShell]::Create()
        [void]$ps.AddScript($Betik)
        $z = New-Object System.Windows.Forms.Timer
        $z.Interval = 250
        $z.Add_Tick({ Update-GuncellemeDenetimi $script:Pencere })
        $P.Guncelleme = @{ Sorgu = $ps; Bekleyen = $ps.BeginInvoke(); Zamanlayici = $z }
        $z.Start()
    } catch { }
}

function Update-GuncellemeDenetimi {
    param($P)
    $d = $P.Guncelleme
    if (-not $d -or -not $d.Bekleyen.IsCompleted) { return }
    $bilgi = $null
    try { $bilgi = ConvertFrom-SurumYaniti (@($d.Sorgu.EndInvoke($d.Bekleyen))[0]) $script:Surum } catch { }
    Stop-GuncellemeDenetimi $P
    if (-not $bilgi) { return }
    $P.GuncellemeSatiri.Panel.Controls[0].Text = "v$($bilgi.Surum) hazır"
    $P.GuncellemeSatiri.Panel.Visible = $true
    $mesaj = "Yeni sürüm hazır: v$($bilgi.Surum). Ana sayfadan güncelleyebilirsiniz."
    Write-Log $mesaj 'UYARI'
    Add-BakimGunluk $P 'UYARI' $mesaj
}

function Stop-GuncellemeDenetimi {
    param($P)
    if (-not $P.Guncelleme) { return }
    $P.Guncelleme.Zamanlayici.Dispose()
    $P.Guncelleme.Sorgu.Dispose()
    $P.Guncelleme = $null
}

# Kurulan yeni sürümü açar ve eski pencereyi kapatır
function Restart-BakimAraci {
    param($P, [string]$Exe = (Join-Path $script:KurulumKoku "Uygulama\$script:AracAdi.exe"))
    try {
        Start-Process -FilePath $Exe -ErrorAction Stop
        $P.Form.Close()
    } catch {
        Add-BakimGunluk $P 'UYARI' 'Güncelleme kuruldu. Aracı kapatıp masaüstündeki kısayoldan yeniden açın.'
    }
}
