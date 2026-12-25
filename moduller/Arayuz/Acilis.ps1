# Açılışı hızlı gösteren parçalar: açılış ekranı ve arka plandaki disk denetimi

# Bölümler yüklenmeden önce çağrılır; yalnızca Gorunum ve Logo bölümlerine dayanır
function Show-AcilisEkrani {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing -ErrorAction Stop
    $f = New-Object System.Windows.Forms.Form
    $f.FormBorderStyle = 'None'
    $f.StartPosition = 'CenterScreen'
    $f.ShowInTaskbar = $false
    $f.AutoScaleDimensions = New-Object System.Drawing.SizeF(96, 96)
    $f.AutoScaleMode = 'Dpi'
    $f.ClientSize = New-Object System.Drawing.Size(320, 120)
    $f.BackColor = Get-PencereRenk 'Yuzey2'

    $logo = New-Object System.Windows.Forms.PictureBox
    $logo.Location = New-Object System.Drawing.Point(24, 28)
    $logo.Size = New-Object System.Drawing.Size(64, 64)
    $logo.SizeMode = 'Zoom'
    $logo.Image = New-LogoResmi 128
    $ad = New-PencereEtiket 'İskambil Studio' -Kalin -Boyut 14
    $ad.Location = New-Object System.Drawing.Point(104, 34)
    $alt = New-PencereEtiket 'Açılıyor...' -Renk 'Soluk' -Boyut 10
    $alt.Location = New-Object System.Drawing.Point(106, 66)
    $f.Controls.AddRange(@($logo, $ad, $alt))

    $f.Show()
    # Yükleme aynı iş parçacığında sürer, ekran şimdi çizilmeli
    [System.Windows.Forms.Application]::DoEvents()
    return $f
}

# Arka planda yalnızca disk denetimi için gereken bölümler yüklenir
function Get-DiskUyarisiBetigi {
    $yollar = foreach ($b in 'Cekirdek', 'DiskSagligi', 'Yedekleme') {
        ". '$((Join-Path $script:KokKlasor "moduller\$b.ps1") -replace "'", "''")'"
    }
    return (@($yollar) + 'Get-SorunluDiskler') -join "`r`n"
}

# Disk sağlığını okumak saniyeler sürebilir; pencere bunu beklemeden açılır
function Start-DiskUyarisi {
    param($P, [string]$Betik = (Get-DiskUyarisiBetigi))
    try {
        $ps = [PowerShell]::Create()
        [void]$ps.AddScript($Betik)
        $z = New-Object System.Windows.Forms.Timer
        $z.Interval = 250
        $z.Add_Tick({ Update-DiskUyarisi $script:Pencere })
        $P.DiskUyarisi = @{ Sorgu = $ps; Bekleyen = $ps.BeginInvoke(); Zamanlayici = $z }
        $z.Start()
    } catch { Write-Log "Disk denetimi başlatılamadı: $($_.Exception.Message)" 'UYARI' }
}

function Update-DiskUyarisi {
    param($P)
    $d = $P.DiskUyarisi
    if (-not $d -or -not $d.Bekleyen.IsCompleted) { return }
    try {
        foreach ($disk in @($d.Sorgu.EndInvoke($d.Bekleyen))) {
            $harfler = ($disk.Harfler | ForEach-Object { "${_}:" }) -join ', '
            $mesaj = "DİSK UYARISI: $($disk.Ad) ($harfler) — $($disk.Metin). Dosyalarınızı yedekleyin."
            Write-Log $mesaj 'HATA'
            Add-BakimGunluk $P 'HATA' $mesaj
        }
    } catch { Write-Log "Disk denetimi yapılamadı: $($_.Exception.Message)" 'UYARI' }
    Stop-DiskUyarisi $P
}

function Stop-DiskUyarisi {
    param($P)
    if (-not $P.DiskUyarisi) { return }
    $P.DiskUyarisi.Zamanlayici.Dispose()
    $P.DiskUyarisi.Sorgu.Dispose()
    $P.DiskUyarisi = $null
}
