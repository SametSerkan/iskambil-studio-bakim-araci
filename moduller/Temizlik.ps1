# Temizlik, tarama ve büyük dosyalar

function Clear-KlasorIcerigi {
    param([string]$Yol, [string]$Ad)
    if (-not (Test-Path -LiteralPath $Yol)) {
        Write-Uyari "$Ad bulunamadı, atlandı."
        return [int64]0
    }
    $once = Get-KlasorBoyutu $Yol
    Get-ChildItem -LiteralPath $Yol -Force -ErrorAction SilentlyContinue | ForEach-Object {
        Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue
    }
    $sonra  = Get-KlasorBoyutu $Yol
    $kazanc = [math]::Max([int64]0, ($once - $sonra))
    $mesaj  = '{0}: {1} temizlendi' -f $Ad, (Format-Boyut $kazanc)
    if ($sonra -gt 0) { $mesaj += ' (kullanımda olduğu için silinemeyen: {0})' -f (Format-Boyut $sonra) }
    Write-Basari $mesaj
    return [int64]$kazanc
}

function Invoke-GeciciDosyaTemizligi {
    Write-Adim 'Geçici dosyalar temizleniyor'
    $toplam = [int64]0
    foreach ($k in (Get-GeciciKlasorler)) {
        if ($k.Ad -eq 'İndirilmiş Program Dosyaları' -and -not (Test-Path -LiteralPath $k.Yol)) { continue }
        $toplam += Clear-KlasorIcerigi -Yol $k.Yol -Ad $k.Ad
    }
    return [int64]$toplam
}

function Invoke-GeriDonusumTemizligi {
    Write-Adim "Geri Dönüşüm Kutusu boşaltılıyor (tüm sürücüler)"
    $suruculer = @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction SilentlyContinue |
                   ForEach-Object { $_.DeviceID })
    $once = [int64]0
    foreach ($s in $suruculer) { $once += Get-KlasorBoyutu "$s\`$Recycle.Bin" }

    if (Get-Command Clear-RecycleBin -ErrorAction SilentlyContinue) {
        try { Clear-RecycleBin -Force -ErrorAction Stop } catch { }
    } else {
        foreach ($s in $suruculer) {
            Get-ChildItem -LiteralPath "$s\`$Recycle.Bin" -Force -ErrorAction SilentlyContinue |
                Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    $sonra = [int64]0
    foreach ($s in $suruculer) { $sonra += Get-KlasorBoyutu "$s\`$Recycle.Bin" }
    $kazanc = [math]::Max([int64]0, ($once - $sonra))
    Write-Basari ("Geri Dönüşüm Kutusu boşaltıldı: {0}" -f (Format-Boyut $kazanc))
    return [int64]$kazanc
}

function Invoke-GuncellemeOnbellekTemizligi {
    Write-Adim 'Windows Update önbelleği temizleniyor'
    $servisler = @('wuauserv', 'bits')
    foreach ($s in $servisler) { Stop-Service -Name $s -Force -ErrorAction SilentlyContinue }
    $kazanc = Clear-KlasorIcerigi -Yol (Join-Path $env:SystemRoot 'SoftwareDistribution\Download') -Ad 'Windows Update indirme önbelleği'
    foreach ($s in $servisler) { Start-Service -Name $s -ErrorAction SilentlyContinue }
    return [int64]$kazanc
}

function Invoke-LogTemizligi {
    Write-Adim '7 günden eski Windows log dosyaları temizleniyor'
    $sinir    = (Get-Date).AddDays(-7)
    $dosyalar = @(Get-ChildItem -Path (Join-Path $env:SystemRoot 'Logs') -Filter '*.log' -Recurse -Force -File -ErrorAction SilentlyContinue |
                  Where-Object { $_.LastWriteTime -lt $sinir })
    $kazanc = [int64]0
    $adet   = 0
    foreach ($d in $dosyalar) {
        $boyut = $d.Length
        try {
            Remove-Item -LiteralPath $d.FullName -Force -ErrorAction Stop
            $kazanc += $boyut
            $adet++
        } catch { }
    }
    Write-Basari ("{0} eski log dosyası silindi: {1}" -f $adet, (Format-Boyut $kazanc))
    return [int64]$kazanc
}

# Windows Disk Temizleme'yi tüm kategoriler seçili olarak sessizce çalıştırır.
# İndirilenler klasörü bilerek hariç tutulur.
# Yalnızca önbellek klasörleri. Çerez, şifre ve geçmiş dosyalarına dokunulmaz.
function Get-TarayiciOnbellekKlasorleri {
    param([string]$Yerel = $env:LOCALAPPDATA)
    $tanimlar = @(
        @{ Tarayici = 'Chrome';  Kok = 'Google\Chrome\User Data';    Alt = @('Cache', 'Code Cache', 'GPUCache') }
        @{ Tarayici = 'Edge';    Kok = 'Microsoft\Edge\User Data';   Alt = @('Cache', 'Code Cache', 'GPUCache') }
        @{ Tarayici = 'Firefox'; Kok = 'Mozilla\Firefox\Profiles';   Alt = @('cache2') }
    )
    foreach ($t in $tanimlar) {
        $kok = Join-Path $Yerel $t.Kok
        if (-not (Test-Path -LiteralPath $kok)) { continue }
        foreach ($profil in @(Get-ChildItem -LiteralPath $kok -Directory -Force -ErrorAction SilentlyContinue)) {
            foreach ($alt in $t.Alt) {
                $yol = Join-Path $profil.FullName $alt
                if (Test-Path -LiteralPath $yol) { [pscustomobject]@{ Tarayici = $t.Tarayici; Yol = $yol } }
            }
        }
    }
}

function Invoke-TarayiciOnbellekTemizligi {
    param([string]$Yerel = $env:LOCALAPPDATA)
    Write-Adim 'Tarayıcı önbelleği temizleniyor (çerez ve şifrelere dokunulmaz)'
    $klasorler = @(Get-TarayiciOnbellekKlasorleri -Yerel $Yerel)
    if (-not $klasorler.Count) { Write-Bilgi 'Chrome, Edge veya Firefox önbelleği bulunamadı.'; return [int64]0 }
    $toplam = [int64]0
    foreach ($grup in ($klasorler | Group-Object Tarayici)) {
        $once = [int64]0; $sonra = [int64]0
        foreach ($k in $grup.Group) {
            $once += Get-KlasorBoyutu $k.Yol
            Get-ChildItem -LiteralPath $k.Yol -Force -ErrorAction SilentlyContinue | ForEach-Object {
                Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue
            }
            $sonra += Get-KlasorBoyutu $k.Yol
        }
        $mesaj = '{0}: {1} temizlendi' -f $grup.Name, (Format-Boyut ($once - $sonra))
        if ($sonra -gt 0) { $mesaj += ' (tarayıcı açık olduğu için silinemeyen: {0})' -f (Format-Boyut $sonra) }
        Write-Basari $mesaj
        $toplam += $once - $sonra
    }
    return [int64]$toplam
}

function Get-GeciciKlasorler {
    return @(
        @{ Ad = 'Kullanıcı Temp klasörü'; Yol = $env:TEMP }
        @{ Ad = 'Windows Temp klasörü'; Yol = (Join-Path $env:SystemRoot 'Temp') }
        @{ Ad = 'İnternet önbelleği (INetCache)'; Yol = (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\INetCache') }
        @{ Ad = 'İndirilmiş Program Dosyaları'; Yol = (Join-Path $env:SystemRoot 'Downloaded Program Files') }
    )
}

# Temizliklerin dokunduğu yerler. Tarama bu listeyi okur, hiçbir şey silmez.
function Get-TemizlikHedefleri {
    $liste = @(Get-GeciciKlasorler | ForEach-Object { @{ Ad = $_.Ad; Yollar = @($_.Yol) } })
    $suruculer = @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction SilentlyContinue | ForEach-Object { $_.DeviceID })
    $liste += @{ Ad = 'Geri Dönüşüm Kutusu'; Yollar = @($suruculer | ForEach-Object { "$_\`$Recycle.Bin" }) }
    $liste += @{ Ad = 'Windows Update indirme önbelleği'; Yollar = @(Join-Path $env:SystemRoot 'SoftwareDistribution\Download') }
    $liste += @{ Ad = '7 günden eski loglar'; Yollar = @(Join-Path $env:SystemRoot 'Logs'); Filtre = '*.log'; GunOnce = 7 }
    $liste += @{ Ad = 'Tarayıcı önbelleği'; Yollar = @(Get-TarayiciOnbellekKlasorleri | ForEach-Object { $_.Yol }) }
    return $liste
}

function Get-TemizlikTaramasi {
    param([object[]]$Hedefler = (Get-TemizlikHedefleri))
    foreach ($h in $Hedefler) {
        $toplam = [int64]0
        foreach ($yol in $h.Yollar) {
            if (-not (Test-Path -LiteralPath $yol)) { continue }
            if ($h.Filtre) {
                $sinir = (Get-Date).AddDays(-$h.GunOnce)
                $olcum = Get-ChildItem -LiteralPath $yol -Recurse -Force -File -Filter $h.Filtre -ErrorAction SilentlyContinue |
                    Where-Object { $_.LastWriteTime -lt $sinir } | Measure-Object -Property Length -Sum
                $toplam += [int64]$olcum.Sum
            } else {
                $toplam += Get-KlasorBoyutu $yol
            }
        }
        [pscustomobject]@{ Ad = $h.Ad; Boyut = $toplam }
    }
}

function Show-TemizlikTaramasi {
    Write-Adim 'Temizlenebilecek alan hesaplanıyor (hiçbir şey silinmez)'
    $genel = [int64]0
    foreach ($h in (Get-TemizlikHedefleri)) {
        $s = Get-TemizlikTaramasi -Hedefler @($h)
        Write-Host ('    {0,-34} {1}' -f $s.Ad, (Format-Boyut $s.Boyut))
        $genel += $s.Boyut
    }
    Write-Basari ("Temizlenebilecek toplam: en çok {0} (kullanımda olan dosyalar silinemez)" -f (Format-Boyut $genel))
}

# Seyrek ve sıkıştırılmış dosyaların diskte gerçekten kapladığı alan
function Get-DisktekiBoyut {
    param([string]$Yol, [int64]$Gorunen)
    if (-not ('Bakim.Dosya' -as [type])) {
        Add-Type -Namespace Bakim -Name Dosya -MemberDefinition '[System.Runtime.InteropServices.DllImport("kernel32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode, SetLastError = true)] public static extern uint GetCompressedFileSizeW(string ad, out uint ust);'
    }
    $ust = [uint32]0
    $alt = [Bakim.Dosya]::GetCompressedFileSizeW($Yol, [ref]$ust)
    if ($alt -eq [uint32]::MaxValue -and [System.Runtime.InteropServices.Marshal]::GetLastWin32Error() -ne 0) { return $Gorunen }
    return [int64](([int64]$ust -shl 32) -bor [int64]$alt)
}

function Get-BuyukDosyalar {
    param([string]$Yol, [int64]$EnAz = 100MB, [int]$Adet = 30)
    $bulunan = New-Object System.Collections.Generic.List[object]
    $kuyruk = New-Object System.Collections.Generic.Stack[string]
    $kuyruk.Push($Yol)
    # Yalnızca bulutta duran dosyalar (OneDrive) diskte yer kaplamaz
    $bulut = 0x1000 -bor 0x400000
    while ($kuyruk.Count) {
        $klasor = $kuyruk.Pop()
        try { $ogeler = (New-Object System.IO.DirectoryInfo $klasor).GetFileSystemInfos() } catch { continue }
        foreach ($o in $ogeler) {
            if ($o -is [System.IO.DirectoryInfo]) {
                # Bağlantı klasörleri izlenirse aynı dosyalar tekrar sayılır ya da döngüye girilir
                if (($o.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -and (Get-Item -LiteralPath $o.FullName -Force -ErrorAction SilentlyContinue).LinkType) { continue }
                $kuyruk.Push($o.FullName)
            } elseif ($o.Length -ge $EnAz -and -not ([int]$o.Attributes -band $bulut)) {
                $boyut = $o.Length
                if ([int]$o.Attributes -band 0xA00) { $boyut = Get-DisktekiBoyut -Yol $o.FullName -Gorunen $boyut }
                if ($boyut -ge $EnAz) { $bulunan.Add([pscustomobject]@{ Yol = $o.FullName; Boyut = $boyut }) }
            }
        }
    }
    return @($bulunan.ToArray() | Sort-Object Boyut -Descending | Select-Object -First $Adet)
}

function Show-BuyukDosyalar {
    $yol = (Read-Host "  Taranacak klasör [$env:USERPROFILE]").Trim().Trim('"')
    if (-not $yol) { $yol = $env:USERPROFILE }
    if ($yol -match '^[A-Za-z]:$') { $yol += '\' }
    if (-not (Test-Path -LiteralPath $yol -PathType Container)) { Write-Uyari "Klasör bulunamadı: $yol"; return }
    Write-Adim "100 MB'tan büyük dosyalar aranıyor: $yol (hiçbir şey silinmez)"
    $liste = @(Get-BuyukDosyalar -Yol $yol)
    if (-not $liste.Count) { Write-Basari "100 MB'tan büyük dosya bulunamadı."; return }
    for ($i = 0; $i -lt $liste.Count; $i++) {
        Write-Host ('   {0,2}. {1,10}  {2}' -f ($i + 1), (Format-Boyut $liste[$i].Boyut), $liste[$i].Yol)
    }
    Write-Basari ("En büyük {0} dosya listelendi, toplam {1}." -f $liste.Count, (Format-Boyut (($liste | Measure-Object Boyut -Sum).Sum)))
    while ($true) {
        $n = 0
        $c = Read-Secim 'Klasörünü açmak istediğiniz dosyanın numarası (bitirmek için boş bırakın)'
        if (-not [int]::TryParse($c, [ref]$n) -or $n -lt 1 -or $n -gt $liste.Count) { break }
        Open-Hedef -Dosya 'explorer.exe' -Arguman ('/select,"{0}"' -f $liste[$n - 1].Yol)
    }
}

function Invoke-OtomatikDiskTemizleme {
    Write-Adim 'Otomatik Disk Temizleme çalıştırılıyor (40 dakikayı bulabilir; Durdur ile kesebilirsiniz)'
    Write-Bilgi 'İndirilenler klasörü bu temizliğe dahil edilmez.'
    $anahtar = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\VolumeCaches'
    $haric   = @('DownloadsFolder')
    try {
        Get-ChildItem -Path $anahtar -ErrorAction Stop | ForEach-Object {
            if ($haric -contains $_.PSChildName) {
                Remove-ItemProperty -Path $_.PSPath -Name 'StateFlags0099' -ErrorAction SilentlyContinue
            } else {
                New-ItemProperty -Path $_.PSPath -Name 'StateFlags0099' -Value 2 -PropertyType DWord -Force -ErrorAction SilentlyContinue | Out-Null
            }
        }
    } catch {
        Write-Hata "Disk Temizleme ayarları hazırlanamadı: $($_.Exception.Message)"
        return [int64]0
    }
    $once = Get-BosAlan
    Invoke-Harici -Dosya (Join-Path $script:Sys32 'cleanmgr.exe') -Arguman '/sagerun:99'
    $kazanc = [math]::Max([int64]0, ((Get-BosAlan) - $once))
    Write-Basari ("Disk Temizleme tamamlandı. Kazanılan alan: yaklaşık {0}" -f (Format-Boyut $kazanc))
    return [int64]$kazanc
}

function Invoke-BilesenTemizligi {
    param([switch]$ResetBase)
    $arg = '/Online /Cleanup-Image /StartComponentCleanup'
    if ($ResetBase) { $arg += ' /ResetBase' }
    Invoke-Harici -Dosya (Join-Path $script:Sys32 'dism.exe') -Arguman $arg -Aciklama 'Bileşen deposu (WinSxS) temizleniyor'
    Write-Sonuc 'Bileşen deposu temizliği'
}
