# Renkler, satırlar, sayfalar ve kartlar

function Get-PencereRenk {
    param([ValidateSet('Zemin', 'Yuzey', 'Yuzey2', 'Kenar', 'Yazi', 'Soluk', 'Vurgu', 'Yesil', 'Sari', 'Kirmizi', 'BtnGri', 'BtnMavi', 'BtnYesil', 'BtnKirmizi')][string]$Ad)
    $d = @{
        Zemin = @(15, 17, 23); Yuzey = @(23, 26, 35); Yuzey2 = @(29, 33, 45); Kenar = @(42, 47, 62)
        Yazi = @(230, 232, 238); Soluk = @(139, 147, 167); Vurgu = @(79, 140, 255); Yesil = @(61, 220, 151)
        Sari = @(240, 176, 68); Kirmizi = @(240, 110, 115); BtnGri = @(40, 45, 60); BtnMavi = @(50, 104, 205)
        BtnYesil = @(30, 150, 96); BtnKirmizi = @(178, 60, 66)
    }[$Ad]
    return [System.Drawing.Color]::FromArgb($d[0], $d[1], $d[2])
}

function New-PencereEtiket {
    param([string]$Metin, [string]$Renk = 'Yazi', [single]$Boyut = 10, [switch]$Kalin)
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $Metin
    $l.AutoSize = $true
    $l.UseMnemonic = $false
    $l.ForeColor = Get-PencereRenk $Renk
    $aile = 'Segoe UI'; if ($Kalin) { $aile = 'Segoe UI Semibold' }
    $l.Font = New-Object System.Drawing.Font($aile, $Boyut)
    return $l
}

function New-YuvarlakYol {
    param([single]$X, [single]$Y, [single]$Gen, [single]$Yuk, [single]$R)
    $yol = New-Object System.Drawing.Drawing2D.GraphicsPath
    $c = 2 * $R
    $yol.AddArc($X, $Y, $c, $c, 180, 90)
    $yol.AddArc($X + $Gen - $c, $Y, $c, $c, 270, 90)
    $yol.AddArc($X + $Gen - $c, $Y + $Yuk - $c, $c, $c, 0, 90)
    $yol.AddArc($X, $Y + $Yuk - $c, $c, $c, 90, 90)
    $yol.CloseFigure()
    return $yol
}

# Kutunun köşelerini yuvarlatır. BackColor yüzey rengi kalır ki içindeki yazılar aynı zeminde dursun
function Set-YuvarlakKutu {
    param($Kutu)
    $ozellik = [System.Windows.Forms.Control].GetProperty('DoubleBuffered', [System.Reflection.BindingFlags]'Instance, NonPublic')
    $ozellik.SetValue($Kutu, $true, $null)
    $Kutu.Add_Paint({
            param($gonderen, $e)
            $e.Graphics.Clear((Get-PencereRenk 'Zemin'))
            $e.Graphics.SmoothingMode = 'AntiAlias'
            $yol = New-YuvarlakYol 0 0 ($gonderen.ClientSize.Width - 1) ($gonderen.ClientSize.Height - 1) (10 * $e.Graphics.DpiX / 96)
            $firca = New-Object System.Drawing.SolidBrush $gonderen.BackColor
            $e.Graphics.FillPath($firca, $yol)
            $firca.Dispose(); $yol.Dispose()
        })
    $Kutu.Add_Resize({ param($gonderen) $gonderen.Invalidate() })
}

# Başlık çubuğunu koyu yapar (desteklemeyen Windows'ta sessizce geçilir)
function Set-KoyuGorunum {
    param($Form)
    try {
        if (-not ('IskambilStudio.Tema' -as [type])) {
            Add-Type -Namespace IskambilStudio -Name Tema -MemberDefinition '[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(System.IntPtr h, int a, ref int v, int s);' -ErrorAction Stop
        }
        $acik = 1
        [void][IskambilStudio.Tema]::DwmSetWindowAttribute($Form.Handle, 20, [ref]$acik, 4)
    } catch { }
}

# Ad + açıklama + sağda düğme olan bir satır
function New-PencereSatiri {
    param([string]$Ad, [string]$Aciklama, [string]$DugmeMetni, [string]$Renk, [string]$Etiket, [scriptblock]$Tik)
    $satir = New-Object System.Windows.Forms.Panel
    $satir.Size = New-Object System.Drawing.Size(640, 58)
    $satir.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 8)
    $satir.BackColor = Get-PencereRenk 'Yuzey'

    $baslik = New-PencereEtiket $Ad -Kalin -Boyut 10.5
    $baslik.Location = New-Object System.Drawing.Point(14, 8)
    $alt = New-PencereEtiket $Aciklama -Renk 'Soluk' -Boyut 9
    $alt.Location = New-Object System.Drawing.Point(14, 32)
    $alt.AutoSize = $false
    $alt.AutoEllipsis = $true
    $alt.Size = New-Object System.Drawing.Size(470, 20)
    $alt.Anchor = 'Top, Left, Right'

    $dugme = New-GuiButon $DugmeMetni 496 12 130 (Get-PencereRenk $Renk) 34
    $dugme.Anchor = 'Top, Right'
    $dugme.Tag = $Etiket
    $dugme.Add_Click($Tik)

    $satir.Controls.AddRange(@($baslik, $alt, $dugme))
    Set-YuvarlakKutu $satir
    return @{ Panel = $satir; Dugme = $dugme }
}

# Yan yana iki satır; genişliği aralarında paylaşırlar
function New-PencereIkiliSatir {
    $kap = New-Object System.Windows.Forms.Panel
    $kap.Size = New-Object System.Drawing.Size(640, 58)
    $kap.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 8)
    $yerlestir = {
        param($gonderen)
        $gen = [int](($gonderen.ClientSize.Width - 8) / 2)
        $x = 0
        foreach ($c in $gonderen.Controls) { $c.Margin = New-Object System.Windows.Forms.Padding(0); $c.Left = $x; $c.Width = $gen; $x += $gen + 8 }
    }
    $kap.Add_Resize($yerlestir)
    $kap.Add_ControlAdded({ param($gonderen) $gen = [int](($gonderen.ClientSize.Width - 8) / 2); $x = 0; foreach ($c in $gonderen.Controls) { $c.Left = $x; $c.Width = $gen; $x += $gen + 8 } })
    return $kap
}

function New-PencereSayfasi {
    $s = New-Object System.Windows.Forms.FlowLayoutPanel
    $s.Dock = 'Fill'
    $s.FlowDirection = 'TopDown'
    $s.WrapContents = $false
    $s.AutoScroll = $true
    $s.Padding = New-Object System.Windows.Forms.Padding(20, 14, 20, 14)
    $s.Visible = $false
    # Satırlar sayfa genişliğine uyar
    $s.Add_SizeChanged({
            param($gonderen)
            $gen = $gonderen.ClientSize.Width - 45
            foreach ($c in $gonderen.Controls) {
                if ($gen -le 300) { continue }
                if ($c -is [System.Windows.Forms.Panel]) { $c.Width = $gen }
                elseif ($c -is [System.Windows.Forms.TextBox]) { $c.Width = $gen; $c.Height = [math]::Max(150, $gonderen.ClientSize.Height - 80) }
            }
        })
    return $s
}

function New-PencereKarti {
    param([string]$Baslik)
    $k = New-Object System.Windows.Forms.Panel
    $k.Size = New-Object System.Drawing.Size(210, 92)
    $k.Margin = New-Object System.Windows.Forms.Padding(0, 0, 10, 10)
    $k.BackColor = Get-PencereRenk 'Yuzey'
    $b = New-PencereEtiket $Baslik -Renk 'Soluk' -Boyut 9
    $b.Location = New-Object System.Drawing.Point(12, 8)
    $d = New-PencereEtiket '-' -Kalin -Boyut 14
    $d.Location = New-Object System.Drawing.Point(12, 30)
    $a = New-PencereEtiket '' -Renk 'Soluk' -Boyut 8.5
    $a.Location = New-Object System.Drawing.Point(12, 62)
    $a.AutoSize = $false
    $a.AutoEllipsis = $true
    $a.Size = New-Object System.Drawing.Size(190, 18)
    $k.Controls.AddRange(@($b, $d, $a))
    Set-YuvarlakKutu $k
    return @{ Panel = $k; Deger = $d; Alt = $a }
}

function Add-BakimGunluk {
    param($P, [string]$Seviye, [string]$Mesaj, [datetime]$Zaman = (Get-Date))
    $renk = @{ BASARI = 'Yesil'; UYARI = 'Sari'; HATA = 'Kirmizi'; ADIM = 'Vurgu'; BILGI = 'Yazi'; CIKTI = 'Soluk' }[$Seviye]
    if (-not $renk) { $renk = 'Yazi' }
    $rtb = $P.Gunluk
    if ($rtb.TextLength -gt 200000) { $rtb.Clear() }
    $rtb.SelectionStart = $rtb.TextLength
    $rtb.SelectionLength = 0
    $rtb.SelectionColor = Get-PencereRenk $renk
    $rtb.AppendText(('{0:HH:mm:ss}  {1}{2}' -f $Zaman, $Mesaj, "`n"))
    $rtb.ScrollToCaret()
}

function Update-BakimKartlari {
    param($P)
    $disk = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'" -ErrorAction SilentlyContinue
    if ($disk -and $disk.Size) {
        $oran = 100 * (1 - [double]$disk.FreeSpace / [double]$disk.Size)
        $P.Kartlar.Disk.Deger.Text = '%{0:N0} dolu' -f $oran
        $P.Kartlar.Disk.Alt.Text = "$(Format-Boyut $disk.FreeSpace) boş"
        $renk = 'Yazi'; if ($oran -ge 90) { $renk = 'Kirmizi' } elseif ($oran -ge 75) { $renk = 'Sari' }
        $P.Kartlar.Disk.Deger.ForeColor = Get-PencereRenk $renk
    }
    $w = $script:WinDestek
    if ($w) {
        $P.Kartlar.Windows.Deger.Text = (("{0} {1}" -f ($w.Urun -replace '^Windows\s+', ''), $w.Surum).Trim())
        $P.Kartlar.Windows.Alt.Text = $w.Kisa
        $renk = @{ Green = 'Yesil'; Yellow = 'Sari'; Red = 'Kirmizi' }["$($w.Renk)"]
        if ($renk) { $P.Kartlar.Windows.Alt.ForeColor = Get-PencereRenk $renk }
    }
    if ($script:AcilisZamani) {
        $f = (Get-Date) - $script:AcilisZamani
        if ($f.Days -gt 0) { $P.Kartlar.Acik.Deger.Text = '{0} gün {1} saat' -f $f.Days, $f.Hours }
        else { $P.Kartlar.Acik.Deger.Text = '{0} saat {1} dk' -f $f.Hours, $f.Minutes }
        $P.Kartlar.Acik.Alt.Text = $env:COMPUTERNAME
    }
}

function Set-BakimSayfasi {
    param($P, [string]$Ad)
    $P.SeciliSayfa = $Ad
    foreach ($k in $P.Sayfalar.Keys) {
        $secili = $k -eq $Ad
        $P.Sayfalar[$k].Visible = $secili
        $renk = 'Yuzey'; if ($secili) { $renk = 'BtnMavi' }
        $P.Menu[$k].BackColor = Get-PencereRenk $renk
    }
    if ($Ad -eq 'Gecmis') {
        $P.GecmisKutusu.Lines = @($script:Gecmis | ForEach-Object { '{0:HH:mm:ss}  {1,-6}  {2}' -f $_.Zaman, $_.Seviye, $_.Mesaj })
    }
}

function Set-BakimMesgul {
    param($P, [bool]$Mesgul)
    foreach ($d in $P.Dugmeler) { $d.Enabled = -not $Mesgul }
    foreach ($d in $P.Menu.Values) { $d.Enabled = -not $Mesgul }
    $P.IlerlemeKap.Visible = $Mesgul
    $P.DurumSerit.Visible = $Mesgul
    if (-not $Mesgul) { $P.DurdurDugme.Enabled = $false }
    if (-not $Mesgul) { $P.Yuzde = $null }
}

function New-GuiButon {
    param([string]$Metin, [int]$X, [int]$Y, [int]$G, $Arka, [int]$Yuk = 38)
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $Metin
    $b.Location = New-Object System.Drawing.Point($X, $Y)
    $b.Size = New-Object System.Drawing.Size($G, $Yuk)
    $b.FlatStyle = 'Flat'
    $b.FlatAppearance.BorderSize = 0
    $b.BackColor = $Arka
    $b.ForeColor = [System.Drawing.Color]::White
    $ac = [System.Drawing.Color]::FromArgb([Math]::Min($Arka.R + 22, 255), [Math]::Min($Arka.G + 22, 255), [Math]::Min($Arka.B + 22, 255))
    $kk = [System.Drawing.Color]::FromArgb([Math]::Max($Arka.R - 18, 0), [Math]::Max($Arka.G - 18, 0), [Math]::Max($Arka.B - 18, 0))
    $b.FlatAppearance.MouseOverBackColor = $ac
    $b.FlatAppearance.MouseDownBackColor = $kk
    $b.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $b.UseVisualStyleBackColor = $false
    return $b
}
