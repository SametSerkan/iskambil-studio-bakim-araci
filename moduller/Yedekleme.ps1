# Yedekleme: seçilen klasörleri başka bir diske kopyalar. Yedekten hiçbir şey silinmez.

# Ayar Program Files altında durur: zamanlanmış görev bunu okur, yalnızca yönetici değiştirebilmeli
$script:YedekAyarDosyasi = Join-Path $env:ProgramFiles 'IskambilStudio\yedek.json'
$script:YedekKayitDosyasi = Join-Path $env:LOCALAPPDATA 'IskambilStudio\yedek-kayit.txt'

function New-YedekKaynagi {
    param([string]$Yol, [object[]]$Mevcut = @())
    $temiz = $Yol.TrimEnd('\')
    if ($temiz -match '^[A-Za-z]:$') { $ad = $temiz.Substring(0, 1); $temiz += '\' } else { $ad = Split-Path $temiz -Leaf }
    # Yedekte iki klasör aynı yere yazılmasın
    $adlar = @($Mevcut | ForEach-Object { $_.Ad })
    $sonuc = $ad; $n = 2
    while ($adlar -contains $sonuc) { $sonuc = "$ad ($n)"; $n++ }
    return @{ Yol = $temiz; Ad = $sonuc }
}

# Kayıtlı ayar; hiç kaydedilmediyse Kayitli=$false ve boş liste
function Get-YedekAyari {
    param([string]$Dosya = $script:YedekAyarDosyasi)
    $a = @{ Kayitli = $false; Hedef = ''; Kaynaklar = @() }
    if (-not (Test-Path -LiteralPath $Dosya)) { return $a }
    try {
        $k = Get-Content -LiteralPath $Dosya -Raw -Encoding UTF8 | ConvertFrom-Json
        $a.Hedef = "$($k.Hedef)"
        $a.Kaynaklar = @($k.Kaynaklar | ForEach-Object { @{ Yol = "$($_.Yol)"; Ad = "$($_.Ad)" } })
        $a.Kayitli = $true
    } catch { Write-Log "Yedekleme ayarı okunamadı: $($_.Exception.Message)" 'UYARI' }
    return $a
}

function Assert-YedekAyari {
    param($Ayar)
    if (-not "$($Ayar.Hedef)".Trim()) { throw 'Hedef klasör seçilmedi.' }
    if ($Ayar.Hedef -notmatch '^[A-Za-z]:\\.*[^\\]') { throw 'Hedef, bir diskteki klasör olmalı (örneğin D:\IskambilYedek).' }
    if (-not @($Ayar.Kaynaklar).Count) { throw 'Yedeklenecek en az bir klasör seçin.' }
    $hedef = [IO.Path]::GetFullPath($Ayar.Hedef).TrimEnd('\') + '\'
    foreach ($yasak in $env:SystemRoot, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData) {
        if ($yasak -and $hedef.StartsWith($yasak.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Hedef, Windows veya program klasörlerinin içinde olamaz.' }
    }
    foreach ($k in $Ayar.Kaynaklar) {
        $kaynak = [IO.Path]::GetFullPath($k.Yol).TrimEnd('\') + '\'
        if ($hedef.StartsWith($kaynak, [StringComparison]::OrdinalIgnoreCase) -or $kaynak.StartsWith($hedef, [StringComparison]::OrdinalIgnoreCase)) {
            throw "Hedef ile yedeklenen klasör iç içe olamaz: $($k.Yol)"
        }
        if ("$($k.Ad)" -match '[\\/:*?"<>|]' -or "$($k.Ad)" -in '', '.', '..') { throw "Geçersiz yedek adı: $($k.Ad)" }
    }
}

function Save-YedekAyari {
    param($Ayar, [string]$Dosya = $script:YedekAyarDosyasi)
    Assert-YedekAyari $Ayar
    [void][IO.Directory]::CreateDirectory((Split-Path $Dosya -Parent))
    $veri = [ordered]@{ Hedef = $Ayar.Hedef; Kaynaklar = @($Ayar.Kaynaklar | ForEach-Object { [ordered]@{ Yol = $_.Yol; Ad = $_.Ad } }) }
    [IO.File]::WriteAllText($Dosya, ($veri | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding $true))
}

# Sistem diski dışında, sağlıklı ve en çok boş yeri olan disk
function Get-YedekHedefOnerisi {
    param([object[]]$Suruculer)
    $uygun = @($Suruculer | Where-Object { -not $_.Sistem -and -not $_.Sorunlu } | Sort-Object { $_.Bos } -Descending)
    if (-not $uygun.Count) { return '' }
    return "$($uygun[0].Harf):\IskambilYedek"
}

# 260 karakterden uzun yollar için
function Get-UzunYol {
    param([string]$Yol)
    if ($Yol.StartsWith('\\')) { return $Yol }
    return "\\?\$Yol"
}

# Bağlantı (junction / sembolik) mı? OneDrive klasörleri de "reparse" görünür ama bağlantı değildir.
function Test-Baglanti {
    param($Oge)
    if (-not ($Oge.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $false }
    return [bool](Get-Item -LiteralPath ($Oge.FullName -replace '^\\\\\?\\', '') -Force -ErrorAction SilentlyContinue).LinkType
}

# Neyin kopyalanacağını çıkarır; hiçbir şey yazmaz
function Get-YedekListesi {
    param($Ayar)
    $liste = New-Object System.Collections.Generic.List[object]
    $hatalar = New-Object System.Collections.Generic.List[string]
    $atlanan = 0
    # Yalnızca bulutta duran dosyalar (OneDrive) indirilmez
    $bulut = 0x1000 -bor 0x400000
    $hedefKok = [IO.Path]::GetFullPath($Ayar.Hedef).TrimEnd('\')
    # Yönetici yetkisiyle başka bir yere yazmamak için hedef yolundaki bağlantılar reddedilir
    $ust = $hedefKok
    while ($ust -and $ust.Length -gt 3) {
        $o = New-Object IO.DirectoryInfo (Get-UzunYol $ust)
        if ($o.Exists -and (Test-Baglanti $o)) { throw "Hedef yolunda bağlantı klasörü var, yedek alınmadı: $ust" }
        $ust = Split-Path $ust -Parent
    }
    foreach ($k in $Ayar.Kaynaklar) {
        if (-not (Test-Path -LiteralPath $k.Yol -PathType Container)) { $hatalar.Add("Klasör bulunamadı: $($k.Yol)"); continue }
        $kuyruk = New-Object System.Collections.Generic.Stack[object]
        $kuyruk.Push(@($k.Yol.TrimEnd('\'), "$hedefKok\$($k.Ad)"))
        while ($kuyruk.Count) {
            $kaynak, $hedef = $kuyruk.Pop()
            $hd = New-Object IO.DirectoryInfo (Get-UzunYol $hedef)
            if ($hd.Exists -and (Test-Baglanti $hd)) { $hatalar.Add("Yedekte bağlantı klasörü var, içine yazılmadı: $hedef"); continue }
            try { $ogeler = (New-Object IO.DirectoryInfo (Get-UzunYol "$kaynak\")).GetFileSystemInfos() }
            catch { $hatalar.Add("Okunamadı: $kaynak — $($_.Exception.Message)"); continue }
            foreach ($o in $ogeler) {
                if ($o -is [IO.DirectoryInfo]) {
                    if (-not (Test-Baglanti $o)) { $kuyruk.Push(@("$kaynak\$($o.Name)", "$hedef\$($o.Name)")) }
                    continue
                }
                if ([int]$o.Attributes -band $bulut) { $atlanan++; continue }
                if (Test-Baglanti $o) { continue }
                $hf = New-Object IO.FileInfo (Get-UzunYol "$hedef\$($o.Name)")
                $eskiBoyut = [int64]0
                if ($hf.Exists) {
                    $eskiBoyut = $hf.Length
                    if ($hf.Length -eq $o.Length -and [math]::Abs(($hf.LastWriteTimeUtc - $o.LastWriteTimeUtc).TotalSeconds) -le 2) { continue }
                }
                $liste.Add([pscustomobject]@{ Kaynak = "$kaynak\$($o.Name)"; Hedef = "$hedef\$($o.Name)"; Boyut = $o.Length; EskiBoyut = $eskiBoyut })
            }
        }
    }
    return @{ Dosyalar = $liste; Hatalar = $hatalar; Atlanan = $atlanan }
}

# Önce geçici ada kopyalar: yarıda kesilirse eski yedek bozulmaz
function Copy-YedekDosyasi {
    param([string]$Kaynak, [string]$Hedef)
    $h = Get-UzunYol $Hedef
    $gecici = "$h.yedekleniyor"
    [void][IO.Directory]::CreateDirectory((Get-UzunYol (Split-Path $Hedef -Parent)))
    if ([IO.File]::Exists($gecici)) { [IO.File]::SetAttributes($gecici, 'Normal'); [IO.File]::Delete($gecici) }
    try {
        [IO.File]::Copy((Get-UzunYol $Kaynak), $gecici, $false)
        if ([IO.File]::Exists($h)) { [IO.File]::SetAttributes($h, 'Normal'); [IO.File]::Delete($h) }
        [IO.File]::Move($gecici, $h)
    } finally {
        if ([IO.File]::Exists($gecici) -and [IO.File]::Exists($h)) { [IO.File]::SetAttributes($gecici, 'Normal'); [IO.File]::Delete($gecici) }
    }
}

function Add-YedekKaydi {
    param([string]$Dosya, [string[]]$Satirlar)
    [void][IO.Directory]::CreateDirectory((Split-Path $Dosya -Parent))
    $eski = @()
    if (Test-Path -LiteralPath $Dosya) { $eski = @(Get-Content -LiteralPath $Dosya -Encoding UTF8) }
    [IO.File]::WriteAllLines($Dosya, [string[]]@(@($eski) + $Satirlar | Select-Object -Last 500), (New-Object Text.UTF8Encoding $true))
}

function Invoke-Yedekleme {
    param($Ayar, [string]$Kayit = $script:YedekKayitDosyasi, [int64]$BosAlan = -1)
    $sonuc = [pscustomobject]@{ Kopyalanan = 0; Bayt = [int64]0; Hata = 0; Atlanan = 0; YerYok = $false }
    try { Assert-YedekAyari $Ayar } catch { Write-Hata $_.Exception.Message; $sonuc.Hata = 1; return $sonuc }
    Add-YedekKaydi $Kayit "$(Get-Date -Format 'dd.MM.yyyy HH:mm') — başladı"
    Write-Adim "Yedekleme: kopyalanacak dosyalar belirleniyor → $($Ayar.Hedef)"
    $hatalar = New-Object System.Collections.Generic.List[string]
    try {
        $l = Get-YedekListesi $Ayar
        $sonuc.Atlanan = $l.Atlanan
        foreach ($h in $l.Hatalar) { $hatalar.Add($h); Write-Hata $h }
        $toplam = [int64]0; $gereken = [int64]0; $enBuyuk = [int64]0
        foreach ($d in $l.Dosyalar) {
            $toplam += $d.Boyut; $gereken += $d.Boyut - $d.EskiBoyut
            if ($d.Boyut -gt $enBuyuk) { $enBuyuk = $d.Boyut }
        }
        if (-not $l.Dosyalar.Count) {
            Write-Basari 'Yeni veya değişen dosya yok.'
        } else {
            if ($BosAlan -lt 0) { $BosAlan = (New-Object IO.DriveInfo $Ayar.Hedef.Substring(0, 1)).AvailableFreeSpace }
            Write-Bilgi ("{0} dosya kopyalanacak ({1}); hedefte {2} boş." -f $l.Dosyalar.Count, (Format-Boyut $toplam), (Format-Boyut $BosAlan))
            if ($gereken + $enBuyuk -gt $BosAlan) {
                $sonuc.YerYok = $true
                $h = "Hedef diskte yeterli yer yok ({0} gerekli), hiçbir dosya kopyalanmadı." -f (Format-Boyut ($gereken + $enBuyuk))
                $hatalar.Add($h); Write-Hata $h
            } else {
                $biten = [int64]0; $yuzde = -1
                foreach ($d in $l.Dosyalar) {
                    try {
                        Copy-YedekDosyasi -Kaynak $d.Kaynak -Hedef $d.Hedef
                        $sonuc.Kopyalanan++; $sonuc.Bayt += $d.Boyut
                    } catch {
                        $h = "Kopyalanamadı: $($d.Kaynak) — $($_.Exception.GetBaseException().Message)"
                        $hatalar.Add($h)
                        if ($hatalar.Count -le 20) { Write-Hata $h }
                    }
                    $biten += $d.Boyut
                    $y = [int](100 * $biten / [math]::Max([int64]1, $toplam))
                    # Pencere bu satırdan ilerleme çubuğunu günceller
                    if ($y -ne $yuzde) { $yuzde = $y; Write-Host ('[{0,3}%]' -f $y) }
                }
            }
        }
    } catch {
        $hatalar.Add($_.Exception.Message); Write-Hata $_.Exception.Message
    }
    $sonuc.Hata = $hatalar.Count
    $ozet = "{0} dosya kopyalandı ({1}), {2} hata" -f $sonuc.Kopyalanan, (Format-Boyut $sonuc.Bayt), $sonuc.Hata
    if ($sonuc.Atlanan) { $ozet += ", $($sonuc.Atlanan) yalnız bulutta duran dosya atlandı" }
    $satirlar = @($hatalar | Select-Object -First 50 | ForEach-Object { "  ! $_" }) + "$(Get-Date -Format 'dd.MM.yyyy HH:mm') — $ozet"
    Add-YedekKaydi $Kayit $satirlar
    if ($sonuc.Hata) { Write-Uyari "Yedekleme bitti: $ozet. Ayrıntılar: $Kayit" } else { Write-Basari "Yedekleme bitti: $ozet." }
    return $sonuc
}

# Son yedeğin tek satırlık özeti; hiç yedek alınmadıysa $null
function Get-SonYedek {
    param([string]$Kayit = $script:YedekKayitDosyasi)
    if (-not (Test-Path -LiteralPath $Kayit)) { return $null }
    $son = @(Get-Content -LiteralPath $Kayit -Encoding UTF8 | Where-Object { $_ -match '^\d' })
    if (-not $son.Count) { return $null }
    if ($son[-1] -like '*— başladı') { return "Son yedek yarım kaldı veya hâlâ sürüyor ($($son[-1] -replace '\s*—\s*başladı$', ''))" }
    return "Son yedek: $($son[-1])"
}

# Hata veren fiziksel diskler ve sürücü harfleri
function Get-SorunluDiskler {
    foreach ($d in @(Get-DiskSagligi)) {
        $deg = Get-DiskDegerlendirmesi $d
        if ($deg.Seviye -lt 2) { continue }
        $harfler = @()
        try { $harfler = @(Get-Partition -DiskNumber ([int]$d.DiskNo) -ErrorAction Stop | Where-Object { $_.DriveLetter } | ForEach-Object { "$($_.DriveLetter)" }) } catch { }
        [pscustomobject]@{ Ad = $d.Ad; Harfler = $harfler; Metin = $deg.Metin }
    }
}

# Penceredeki "Yedek al" işi
function Start-KayitliYedek {
    $ayar = Get-YedekAyari
    if (-not $ayar.Kayitli) { Write-Uyari 'Önce "Yedekleme ayarları" ekranından klasörleri ve hedefi seçip kaydedin.'; return }
    $harf = $ayar.Hedef.Substring(0, 1)
    foreach ($d in @(Get-SorunluDiskler)) {
        if ($d.Harfler -contains $harf) { Write-Uyari "Hedef disk ($($d.Ad)) hata veriyor: $($d.Metin). Yedek için sağlam bir disk seçin." }
    }
    [void](Invoke-Yedekleme -Ayar $ayar)
}
