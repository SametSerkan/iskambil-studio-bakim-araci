# Zamanlanmış bakım ayar penceresi

# Pencereyi kurar ama göstermez
function New-ZamanlamaPenceresi {
    param([string]$Klasor = $script:ZamanlamaKlasoru)
    $d = Get-ZamanlamaDurumu -Klasor $Klasor
    $z = @{ Klasor = $Klasor; Gorevler = [ordered]@{} }

    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'Zamanlanmış bakım'
    $f.StartPosition = 'CenterParent'
    $f.ClientSize = New-Object System.Drawing.Size(560, 528)
    $f.FormBorderStyle = 'FixedDialog'; $f.MinimizeBox = $false; $f.MaximizeBox = $false
    $f.BackColor = Get-PencereRenk 'Zemin'; $f.ForeColor = Get-PencereRenk 'Yazi'
    $f.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $z.Form = $f

    function Add-Kontrol($kontrol, [int]$x, [int]$y) {
        $kontrol.Location = New-Object System.Drawing.Point($x, $y)
        $f.Controls.Add($kontrol)
        return $kontrol
    }

    $z.Acik = New-Object System.Windows.Forms.CheckBox
    $z.Acik.Text = 'Zamanlanmış bakım açık'; $z.Acik.AutoSize = $true; $z.Acik.Checked = $d.Acik
    $z.Acik.Font = New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.FontStyle]::Bold)
    [void](Add-Kontrol $z.Acik 20 18)

    [void](Add-Kontrol (New-PencereEtiket 'Sıklık' -Renk 'Soluk' -Boyut 9) 20 62)
    [void](Add-Kontrol (New-PencereEtiket 'Gün' -Renk 'Soluk' -Boyut 9) 210 62)
    [void](Add-Kontrol (New-PencereEtiket 'Saat' -Renk 'Soluk' -Boyut 9) 420 62)
    $z.Siklik = New-Object System.Windows.Forms.ComboBox
    $z.Siklik.DropDownStyle = 'DropDownList'; $z.Siklik.Width = 170
    [void]$z.Siklik.Items.AddRange(@('Her gün', 'Haftada bir', 'Ayda bir'))
    [void](Add-Kontrol $z.Siklik 20 82)
    $z.Gun = New-Object System.Windows.Forms.ComboBox
    $z.Gun.DropDownStyle = 'DropDownList'; $z.Gun.Width = 190
    [void](Add-Kontrol $z.Gun 210 82)
    $z.Saat = New-Object System.Windows.Forms.DateTimePicker
    $z.Saat.Format = 'Custom'; $z.Saat.CustomFormat = 'HH:mm'; $z.Saat.ShowUpDown = $true; $z.Saat.Width = 110
    $parca = "$($d.Saat)".Split(':')
    $z.Saat.Value = (Get-Date).Date.AddHours([int]$parca[0]).AddMinutes([int]$parca[1])
    [void](Add-Kontrol $z.Saat 420 82)

    # Sıklığa göre gün listesi değişir. GetNewClosure betik fonksiyonlarını göremediği için durum Tag'de taşınır.
    $z.Siklik.Tag = $z
    $z.Siklik.Add_SelectedIndexChanged({
            param($g)
            $ekran = $g.Tag
            $ekran.Gun.Items.Clear()
            if ($g.SelectedIndex -eq 1) { [void]$ekran.Gun.Items.AddRange([object[]]$script:HaftaGunleri) }
            elseif ($g.SelectedIndex -eq 2) { [void]$ekran.Gun.Items.AddRange([object[]]@(1..28 | ForEach-Object { "Ayın $_. günü" })) }
            $ekran.Gun.Enabled = $ekran.Gun.Items.Count -gt 0
            if ($ekran.Gun.Enabled) { $ekran.Gun.SelectedIndex = 0 }
        })
    $z.Siklik.SelectedIndex = [array]::IndexOf(@('gunluk', 'haftalik', 'aylik'), $d.Siklik)
    if ($z.Gun.Enabled) { $z.Gun.SelectedIndex = [math]::Max(0, [math]::Min($z.Gun.Items.Count - 1, $d.Gun - 1)) }

    [void](Add-Kontrol (New-PencereEtiket 'Yapılacak işler' -Renk 'Vurgu' -Kalin -Boyut 10) 20 128)
    $y = 154
    $gorevler = Get-ZamanlamaGorevleri
    foreach ($ad in $gorevler.Keys) {
        $k = New-Object System.Windows.Forms.CheckBox
        $k.Text = $gorevler[$ad].Ad; $k.AutoSize = $true; $k.Checked = @($d.Gorevler) -contains $ad
        [void](Add-Kontrol $k 24 $y)
        $z.Gorevler[$ad] = $k
        $y += 28
    }

    $not = New-PencereEtiket ("Onarım, kurulum ve ağ ayarı işleri zamanlanmaz. Bilgisayar o saatte kapalıysa bakım sonraki açılışta yapılır. " +
        "Araç bu işi yapabilmek için kendisinin bir kopyasını Program Files klasörüne koyar.") -Renk 'Soluk' -Boyut 9
    $not.AutoSize = $false; $not.Size = New-Object System.Drawing.Size(520, 58)
    [void](Add-Kontrol $not 20 332)

    $son = Get-SonZamanlanmisBakim -Klasor $Klasor
    if (-not $son) { $son = 'Henüz hiç çalışmadı.' }
    $z.Son = New-PencereEtiket $son -Boyut 9
    $z.Son.AutoSize = $false; $z.Son.Size = New-Object System.Drawing.Size(520, 40)
    [void](Add-Kontrol $z.Son 20 402)
    $z.KayitDugme = Add-Kontrol (New-GuiButon 'Kaydı aç' 0 0 120 (Get-PencereRenk 'BtnGri') 32) 20 444
    $z.KayitDugme.Enabled = Test-Path -LiteralPath (Join-Path $Klasor 'kayit.txt')
    $z.KayitDugme.Tag = Join-Path $Klasor 'kayit.txt'
    $z.KayitDugme.Add_Click({ param($g) Open-Hedef -Dosya 'notepad.exe' -Arguman ('"{0}"' -f $g.Tag) })

    $z.Kaydet = Add-Kontrol (New-GuiButon 'Kaydet' 0 0 125 (Get-PencereRenk 'BtnYesil') 34) 280 480
    $vazgec = Add-Kontrol (New-GuiButon 'Kapat' 0 0 125 (Get-PencereRenk 'BtnGri') 34) 415 480
    $vazgec.DialogResult = 'Cancel'
    $f.CancelButton = $vazgec; $f.AcceptButton = $z.Kaydet
    return $z
}

function Get-ZamanlamaSecimi {
    param($Z)
    $gun = 1
    if ($Z.Gun.Items.Count) { $gun = $Z.Gun.SelectedIndex + 1 }
    return @{
        Siklik   = @('gunluk', 'haftalik', 'aylik')[$Z.Siklik.SelectedIndex]
        Gun      = $gun
        Saat     = '{0:00}:{1:00}' -f $Z.Saat.Value.Hour, $Z.Saat.Value.Minute
        Gorevler = @($Z.Gorevler.Keys | Where-Object { $Z.Gorevler[$_].Checked })
    }
}

# Ekrandaki seçimi uygular. Başarılıysa boş metin, değilse hata iletisi döner.
function Save-Zamanlama {
    param($Z, [string]$Klasor = $Z.Klasor)
    $ayar = Get-ZamanlamaSecimi $Z
    try {
        if ($Z.Acik.Checked) { Enable-Zamanlama -Ayar $ayar -Klasor $Klasor }
        else {
            Disable-Zamanlama -Klasor $Klasor
            Save-ZamanlamaAyari $ayar -Klasor $Klasor
            Write-Bilgi 'Zamanlanmış bakım kapalı; seçimleriniz kaydedildi.'
        }
        return ''
    } catch {
        Write-Hata "Zamanlanmış bakım kaydedilemedi: $($_.Exception.Message)"
        return $_.Exception.Message
    }
}

function Show-ZamanlamaPenceresi {
    $z = New-ZamanlamaPenceresi
    $z.Kaydet.Tag = $z
    $z.Kaydet.Add_Click({
            param($g)
            $ekran = $g.Tag
            $hata = Save-Zamanlama $ekran
            if ($hata) { [void][System.Windows.Forms.MessageBox]::Show($ekran.Form, $hata, 'Zamanlanmış bakım', 'OK', 'Warning') }
            else { $ekran.Form.DialogResult = 'OK' }
        })
    $z.Form.Add_Shown({ param($g) Set-KoyuGorunum $g })
    try {
        $sahip = $null
        if ($script:Pencere) { $sahip = $script:Pencere.Form }
        if ($z.Form.ShowDialog($sahip) -ne 'OK') { Write-Log 'Zamanlanmış bakım ekranı kapatıldı' }
    } finally { $z.Form.Dispose() }
}
