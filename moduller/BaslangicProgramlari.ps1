# Başlangıçta açılan programlar

function Test-BaslangicAcik {
    param([string]$OnayYolu, [string]$DegerAdi)
    try {
        $anahtar = Get-Item -LiteralPath $OnayYolu -ErrorAction Stop
        $deger = $anahtar.GetValue($DegerAdi)
    } catch { return $true }
    if ($deger -is [byte[]] -and $deger.Length -gt 0) { return (($deger[0] -band 1) -eq 0) }
    return $true
}

function Get-BaslangicOgeleri {
    $onayKok = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'
    $kayitlar = @(
        @{ Yol = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run';             Onay = "HKCU:\$onayKok\Run";   Kapsam = 'Bu kullanıcı' }
        @{ Yol = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run';             Onay = "HKLM:\$onayKok\Run";   Kapsam = 'Tüm kullanıcılar' }
        @{ Yol = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Onay = "HKLM:\$onayKok\Run32"; Kapsam = 'Tüm kullanıcılar' }
    )
    $sonuc = @()
    foreach ($k in $kayitlar) {
        $anahtar = Get-Item -LiteralPath $k.Yol -ErrorAction SilentlyContinue
        if (-not $anahtar) { continue }
        foreach ($ad in $anahtar.GetValueNames()) {
            if (-not $ad) { continue }
            $sonuc += [pscustomobject]@{
                Ad = $ad; DegerAdi = $ad; Komut = "$($anahtar.GetValue($ad))"
                Kapsam = $k.Kapsam; OnayYolu = $k.Onay; Acik = (Test-BaslangicAcik $k.Onay $ad)
            }
        }
    }
    $klasorler = @(
        @{ Yol = [Environment]::GetFolderPath('Startup');       Onay = "HKCU:\$onayKok\StartupFolder"; Kapsam = 'Bu kullanıcı' }
        @{ Yol = [Environment]::GetFolderPath('CommonStartup'); Onay = "HKLM:\$onayKok\StartupFolder"; Kapsam = 'Tüm kullanıcılar' }
    )
    foreach ($k in $klasorler) {
        if (-not $k.Yol) { continue }
        foreach ($f in @(Get-ChildItem -LiteralPath $k.Yol -File -ErrorAction SilentlyContinue | Where-Object Name -ne 'desktop.ini')) {
            $sonuc += [pscustomobject]@{
                Ad = $f.BaseName; DegerAdi = $f.Name; Komut = $f.FullName
                Kapsam = $k.Kapsam; OnayYolu = $k.Onay; Acik = (Test-BaslangicAcik $k.Onay $f.Name)
            }
        }
    }
    return @($sonuc | Sort-Object Ad)
}

function Set-BaslangicDurumu {
    param($Oge, [bool]$Acik)
    if (-not (Test-Path -LiteralPath $Oge.OnayYolu)) { New-Item -Path $Oge.OnayYolu -Force | Out-Null }
    # Görev Yöneticisi ile aynı yöntem: ilk bayt 02 = açık, 03 = kapalı (+ kapatılma zamanı)
    $bayt = New-Object byte[] 12
    if ($Acik) { $bayt[0] = 2 }
    else {
        $bayt[0] = 3
        [Array]::Copy([BitConverter]::GetBytes((Get-Date).ToFileTimeUtc()), 0, $bayt, 4, 8)
    }
    New-ItemProperty -LiteralPath $Oge.OnayYolu -Name $Oge.DegerAdi -Value $bayt -PropertyType Binary -Force -ErrorAction Stop | Out-Null
}

function Show-BaslangicProgramlari {
    while ($true) {
        Write-Baslik 'Sistem Araçları › Başlangıç programları'
        Write-Host '  Bilgisayar açılırken kendiliğinden çalışan programlar. Gereksiz olanları kapatmak açılışı hızlandırır.' -ForegroundColor DarkGray
        Write-Host '  Kapatılan program silinmez, sadece açılışta başlamaz. İstediğiniz zaman tekrar açabilirsiniz.' -ForegroundColor DarkGray
        Write-Host ''
        $ogeler = Get-BaslangicOgeleri
        if ($ogeler.Count -eq 0) {
            Write-Bilgi 'Başlangıçta çalışan program bulunamadı.'
        } else {
            $genislik = 120
            try { $genislik = [Console]::WindowWidth } catch { }
            $adGen = [math]::Min(32, [int](($ogeler | ForEach-Object { $_.Ad.Length } | Measure-Object -Maximum).Maximum))
            for ($i = 0; $i -lt $ogeler.Count; $i++) {
                $o = $ogeler[$i]
                $ad = $o.Ad
                if ($ad.Length -gt $adGen) { $ad = $ad.Substring(0, $adGen - 1) + '…' }
                Write-Host ('  {0,5}  ' -f "[$($i + 1)]") -NoNewline -ForegroundColor Yellow
                Write-Host $ad.PadRight($adGen) -NoNewline -ForegroundColor White
                if ($o.Acik) { Write-Host '  AÇIK  ' -NoNewline -ForegroundColor Green }
                else         { Write-Host '  KAPALI' -NoNewline -ForegroundColor DarkGray }
                $kalan = $genislik - (9 + $adGen + 8 + 4 + $o.Kapsam.Length + 3) - 2
                $komut = $o.Komut
                if ($kalan -lt 10) { $komut = '' }
                elseif ($komut.Length -gt $kalan) { $komut = $komut.Substring(0, $kalan - 1) + '…' }
                Write-Host ("  {0}" -f $o.Kapsam) -NoNewline -ForegroundColor DarkCyan
                if ($komut) { Write-Host "  ·  $komut" -ForegroundColor DarkGray } else { Write-Host '' }
            }
        }
        Write-Host ''
        Write-Host ('  ' + ('─' * 66)) -ForegroundColor DarkGray
        Write-MenuOgesi -No 'A' -Ad 'Windows başlangıç ayarlarını aç' -Aciklama 'Microsoft Store uygulamaları da dahil' -NoGen 5 -AdGen 31
        Write-MenuOgesi -No '0' -Ad 'Geri' -NoGen 5 -AdGen 31 -Soluk
        $secim = Read-Secim 'Açıp kapatmak istediğiniz programın numarası'
        if ($secim -eq '0') { return }
        if ($secim -match '^[aA]$') { Open-Hedef -Dosya 'ms-settings:startupapps'; continue }
        if (-not $secim) { continue }
        $n = 0
        if (-not ([int]::TryParse($secim, [ref]$n) -and $n -ge 1 -and $n -le $ogeler.Count)) { Write-GecersizSecim; continue }
        $o = $ogeler[$n - 1]
        $yeni = -not $o.Acik
        $islem = 'kapatılsın'
        if ($yeni) { $islem = 'açılsın' }
        if (Read-Onay "`"$($o.Ad)`" açılışta çalışması $islem mı?") {
            try {
                Set-BaslangicDurumu -Oge $o -Acik $yeni
                if ($yeni) { Write-Basari "$($o.Ad) açılışta yeniden çalışacak." }
                else { Write-Basari "$($o.Ad) artık açılışta çalışmayacak." }
            } catch {
                Write-Hata "Değiştirilemedi: $($_.Exception.Message)"
            }
            Start-Sleep -Seconds 1
        }
    }
}
