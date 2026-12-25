# Ana sayfadaki anlık durum kutusu: iki halka gösterge ve program listesi (elle çizilir)

# Tasarım ölçüleri 170 piksel yüksekliğe göredir, ekran ölçeğiyle birlikte büyür
function Add-AnlikKutu {
    param($G, [single]$X, [single]$Y, [single]$Gen, [single]$Yuk, [single]$R, [string]$Renk)
    $firca = New-Object System.Drawing.SolidBrush (Get-PencereRenk $Renk)
    $yol = New-YuvarlakYol $X $Y $Gen $Yuk $R
    $G.FillPath($firca, $yol)
    $yol.Dispose(); $firca.Dispose()
}

function Add-AnlikYazi {
    param($G, [string]$Metin, $Font, [string]$Renk, [single]$X, [single]$Y, [single]$Gen, [string]$Hiza = 'Near')
    $firca = New-Object System.Drawing.SolidBrush (Get-PencereRenk $Renk)
    $bicim = New-Object System.Drawing.StringFormat
    $bicim.Alignment = $Hiza
    $bicim.Trimming = 'EllipsisCharacter'
    $bicim.FormatFlags = 'NoWrap'
    $kutu = New-Object System.Drawing.RectangleF($X, $Y, $Gen, ($Font.Size * 1.6))
    $G.DrawString($Metin, $Font, $firca, $kutu, $bicim)
    $bicim.Dispose(); $firca.Dispose()
}

# Yüzde bilinmiyorsa ($null) yalnızca boş halka çizilir
function Add-AnlikHalka {
    param($G, $Yazilar, [single]$X, [single]$Gen, [string]$Ad, $Yuzde, [string]$AltYazi)
    Add-AnlikKutu $G $X 0 $Gen 170 10 'Yuzey'
    Add-AnlikYazi $G $Ad $Yazilar.Baslik 'Soluk' $X 10 $Gen 'Center'

    $cap = 92
    $kare = New-Object System.Drawing.RectangleF(($X + ($Gen - $cap) / 2), 38, $cap, $cap)
    $kalem = New-Object System.Drawing.Pen((Get-PencereRenk 'Kenar'), 9)
    $G.DrawArc($kalem, $kare, 0, 360)
    $kalem.Dispose()

    $deger = '...'
    if ($null -ne $Yuzde) {
        $deger = "%$Yuzde"
        $renk = 'Vurgu'; if ($Yuzde -ge 90) { $renk = 'Kirmizi' } elseif ($Yuzde -ge 75) { $renk = 'Sari' }
        if ($Yuzde -gt 0) {
            $kalem = New-Object System.Drawing.Pen((Get-PencereRenk $renk), 9)
            $kalem.StartCap = 'Round'; $kalem.EndCap = 'Round'
            $G.DrawArc($kalem, $kare, -90, [single](3.6 * [math]::Min(100, $Yuzde)))
            $kalem.Dispose()
        }
    }
    Add-AnlikYazi $G $deger $Yazilar.Buyuk 'Yazi' $X 70 $Gen 'Center'
    Add-AnlikYazi $G $AltYazi $Yazilar.Kucuk 'Soluk' $X 143 $Gen 'Center'
}

function Write-AnlikDurumCizimi {
    param($G, [int]$Genislik, [int]$Yukseklik, $Veri)
    $olcek = $Yukseklik / 170
    if ($olcek -le 0) { return }
    $G.SmoothingMode = 'AntiAlias'
    $G.TextRenderingHint = 'ClearTypeGridFit'
    $G.ScaleTransform($olcek, $olcek)
    $gen = $Genislik / $olcek

    $yazilar = @{
        Baslik = New-Object System.Drawing.Font('Segoe UI Semibold', 13, [System.Drawing.GraphicsUnit]::Pixel)
        Buyuk  = New-Object System.Drawing.Font('Segoe UI Semibold', 22, [System.Drawing.GraphicsUnit]::Pixel)
        Kucuk  = New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.GraphicsUnit]::Pixel)
        Satir  = New-Object System.Drawing.Font('Segoe UI', 13, [System.Drawing.GraphicsUnit]::Pixel)
    }
    try {
        Add-AnlikHalka $G $yazilar 0 140 'İşlemci' $Veri.Islemci ''
        Add-AnlikHalka $G $yazilar 150 140 'RAM' $Veri.Ram $Veri.RamYazi

        # Program listesi kalan genişliği kaplar
        $x = 300; $g2 = $gen - $x
        Add-AnlikKutu $G $x 0 $g2 170 10 'Yuzey'
        $ramX = $x + $g2 - 84
        $cubukGen = [math]::Floor(($g2 - 160) * 0.35)
        # Çubuk bellek payıdır, bu yüzden RAM sütununun hemen solunda durur
        $cubukX = $ramX - $cubukGen - 4
        $islemciX = $cubukX - 64
        Add-AnlikYazi $G 'En çok yükleyen programlar' $yazilar.Baslik 'Soluk' ($x + 14) 10 ($islemciX - $x - 18)
        Add-AnlikYazi $G 'İşlemci' $yazilar.Kucuk 'Soluk' $islemciX 11 52 'Far'
        Add-AnlikYazi $G 'RAM' $yazilar.Kucuk 'Soluk' $ramX 11 72 'Far'

        if ($Veri.Mesaj) { Add-AnlikYazi $G $Veri.Mesaj $yazilar.Satir 'Soluk' ($x + 14) 40 ($g2 - 28) }
        $y = 36
        foreach ($p in $Veri.Programlar) {
            Add-AnlikYazi $G $p.Ad $yazilar.Satir 'Yazi' ($x + 14) $y ($islemciX - $x - 22)
            Add-AnlikKutu $G $cubukX ($y + 7) $cubukGen 5 2.5 'Kenar'
            $dolu = [single]($cubukGen * $p.Oran)
            if ($dolu -ge 5) { Add-AnlikKutu $G $cubukX ($y + 7) $dolu 5 2.5 'Vurgu' }
            Add-AnlikYazi $G $p.Islemci $yazilar.Satir 'Yazi' $islemciX $y 52 'Far'
            Add-AnlikYazi $G $p.Ram $yazilar.Satir 'Soluk' $ramX $y 72 'Far'
            $y += 26
        }
    } finally {
        foreach ($f in $yazilar.Values) { $f.Dispose() }
    }
}

function New-AnlikDurumPaneli {
    $panel = New-Object System.Windows.Forms.Panel
    $panel.Size = New-Object System.Drawing.Size(640, 170)
    $panel.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 8)
    $panel.BackColor = Get-PencereRenk 'Zemin'
    # Yenilenirken titremesin
    $ozellik = [System.Windows.Forms.Control].GetProperty('DoubleBuffered', [System.Reflection.BindingFlags]'Instance, NonPublic')
    $ozellik.SetValue($panel, $true, $null)
    $panel.Tag = @{ Islemci = $null; Ram = $null; RamYazi = ''; Programlar = @(); Mesaj = 'Ölçülüyor...' }
    $panel.Add_Paint({
            param($gonderen, $e)
            Write-AnlikDurumCizimi $e.Graphics $gonderen.ClientSize.Width $gonderen.ClientSize.Height $gonderen.Tag
        })
    $panel.Add_Resize({ param($gonderen) $gonderen.Invalidate() })
    return @{ Panel = $panel; Zamanlayici = $null; Sorgu = $null; Bekleyen = $null; Onceki = $null; OncekiAn = [datetime]::MinValue }
}

function Show-AnlikDurum {
    param($P, $Yuk, $Bellek)
    $panel = $P.Anlik.Panel
    $v = $panel.Tag
    if ($Bellek) {
        $v.Ram = $Bellek.Yuzde
        $v.RamYazi = '{0:N1} / {1:N0} GB' -f ($Bellek.Kullanilan / 1GB), ($Bellek.Toplam / 1GB)
    }
    if ($Yuk) {
        $v.Islemci = $Yuk.Islemci
        $enBuyuk = [double](@($Yuk.Programlar) | ForEach-Object { $_.Ram } | Measure-Object -Maximum).Maximum
        $v.Programlar = @(foreach ($x in $Yuk.Programlar) {
                $islemci = '...'; if ($null -ne $x.Islemci) { $islemci = "%$($x.Islemci)" }
                $oran = 0; if ($enBuyuk -gt 0) { $oran = $x.Ram / $enBuyuk }
                @{ Ad = $x.Ad; Islemci = $islemci; Ram = Format-Boyut $x.Ram; Oran = $oran }
            })
        $v.Mesaj = ''
    }
    $panel.Invalidate()
}

# Kimse bakmıyorsa ölçülmez: araç bilgisayarı boşuna yormasın
function Test-AnlikDurumGerekli {
    param($P)
    return [bool]($P.Form.Visible -and $P.Form.WindowState -ne 'Minimized' -and $P.SeciliSayfa -eq 'AnaSayfa')
}

# Saniyede birkaç kez çağrılır; sorgu arka planda sürerken pencere donmaz
function Update-AnlikDurum {
    param($P)
    if (-not (Test-AnlikDurumGerekli $P)) { return }
    $d = $P.Anlik
    try {
        if ($d.Bekleyen) {
            if (-not $d.Bekleyen.IsCompleted) { return }
            $olcum = @($d.Sorgu.EndInvoke($d.Bekleyen))
            $d.Bekleyen = $null
            $onceki = $d.Onceki
            # Uzun aradan sonra eski ölçümle karşılaştırılmaz
            if (((Get-Date) - $d.OncekiAn).TotalSeconds -gt 10) { $onceki = $null }
            $d.Onceki = $olcum
            $d.OncekiAn = Get-Date
            Show-AnlikDurum $P (Get-ProgramYuku -Onceki $onceki -Simdiki $olcum) (Get-BellekDurumu)
            return
        }
        if (((Get-Date) - $d.OncekiAn).TotalSeconds -lt 2) { return }
        if (-not $d.Sorgu) {
            $d.Sorgu = [PowerShell]::Create()
            [void]$d.Sorgu.AddScript("Get-CimInstance -Query '$script:SurecSorgusu'")
            Show-AnlikDurum $P $null (Get-BellekDurumu)
        }
        $d.Bekleyen = $d.Sorgu.BeginInvoke()
    } catch {
        $d.Bekleyen = $null
        $d.OncekiAn = Get-Date
        $d.Panel.Tag.Programlar = @()
        $d.Panel.Tag.Mesaj = "Anlık durum okunamadı: $($_.Exception.Message)"
        $d.Panel.Invalidate()
    }
}

function Start-AnlikDurum {
    param($P)
    $z = New-Object System.Windows.Forms.Timer
    $z.Interval = 300
    $z.Add_Tick({ Update-AnlikDurum $script:Pencere })
    $P.Anlik.Zamanlayici = $z
    $z.Start()
}

function Stop-AnlikDurum {
    param($P)
    if ($P.Anlik.Zamanlayici) { $P.Anlik.Zamanlayici.Dispose() }
    if ($P.Anlik.Sorgu) { $P.Anlik.Sorgu.Dispose(); $P.Anlik.Sorgu = $null }
}
