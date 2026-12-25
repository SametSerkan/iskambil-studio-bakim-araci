# Yedekleme ayar penceresi

# Kayıt yoksa önerilen klasörler: Masaüstü, Belgeler, Videolar işaretli; Resimler işaretsiz
function Get-YedekKlasorOnerileri {
    $liste = @()
    foreach ($t in @(@('Desktop', $true), @('MyDocuments', $true), @('MyVideos', $true), @('MyPictures', $false))) {
        $yol = [Environment]::GetFolderPath($t[0])
        if ($yol -and (Test-Path -LiteralPath $yol)) {
            $k = New-YedekKaynagi -Yol $yol -Mevcut @($liste | ForEach-Object { $_.Kaynak })
            $liste += @{ Kaynak = $k; Secili = $t[1] }
        }
    }
    return $liste
}

function Get-SurucuListesi {
    $sorunlu = @(Get-SorunluDiskler | ForEach-Object { $_.Harfler })
    foreach ($d in [IO.DriveInfo]::GetDrives()) {
        if ($d.DriveType -ne 'Fixed' -or -not $d.IsReady) { continue }
        $harf = $d.Name.Substring(0, 1)
        @{ Harf = $harf; Bos = $d.AvailableFreeSpace; Sistem = ("$harf`:" -eq $env:SystemDrive); Sorunlu = ($sorunlu -contains $harf) }
    }
}

function Add-YedekKlasoru {
    param($E, [string]$Yol, [bool]$Secili = $true)
    $temiz = $Yol.TrimEnd('\')
    foreach ($k in $E.Kaynaklar) { if ($k.Yol.TrimEnd('\') -eq $temiz) { return } }
    $k = New-YedekKaynagi -Yol $Yol -Mevcut $E.Kaynaklar.ToArray()
    $E.Kaynaklar.Add($k)
    [void]$E.Liste.Items.Add($k.Yol, $Secili)
}

# Pencereyi kurar ama göstermez
function New-YedeklemePenceresi {
    param([string]$Dosya = $script:YedekAyarDosyasi, [string]$Kayit = $script:YedekKayitDosyasi)
    $ayar = Get-YedekAyari -Dosya $Dosya
    $e = @{ Dosya = $Dosya; Kaynaklar = New-Object System.Collections.Generic.List[object] }

    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'Yedekleme ayarları'
    $f.StartPosition = 'CenterParent'
    $f.ClientSize = New-Object System.Drawing.Size(620, 470)
    $f.FormBorderStyle = 'FixedDialog'; $f.MinimizeBox = $false; $f.MaximizeBox = $false
    $f.BackColor = Get-PencereRenk 'Zemin'; $f.ForeColor = Get-PencereRenk 'Yazi'
    $f.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $e.Form = $f

    function Add-Kontrol($kontrol, [int]$x, [int]$y) {
        $kontrol.Location = New-Object System.Drawing.Point($x, $y)
        $f.Controls.Add($kontrol)
        return $kontrol
    }

    [void](Add-Kontrol (New-PencereEtiket 'Yedeklenecek klasörler' -Renk 'Vurgu' -Kalin -Boyut 10) 20 16)
    $e.Liste = New-Object System.Windows.Forms.CheckedListBox
    $e.Liste.Size = New-Object System.Drawing.Size(580, 170); $e.Liste.CheckOnClick = $true
    $e.Liste.HorizontalScrollbar = $true; $e.Liste.IntegralHeight = $false; $e.Liste.BorderStyle = 'None'
    $e.Liste.BackColor = Get-PencereRenk 'Yuzey'; $e.Liste.ForeColor = Get-PencereRenk 'Yazi'
    [void](Add-Kontrol $e.Liste 20 42)
    if ($ayar.Kayitli) {
        foreach ($k in $ayar.Kaynaklar) { $e.Kaynaklar.Add($k); [void]$e.Liste.Items.Add($k.Yol, $true) }
    } else {
        foreach ($o in Get-YedekKlasorOnerileri) { $e.Kaynaklar.Add($o.Kaynak); [void]$e.Liste.Items.Add($o.Kaynak.Yol, $o.Secili) }
    }
    $ekle = Add-Kontrol (New-GuiButon '+ Klasör ekle' 0 0 140 (Get-PencereRenk 'BtnGri') 32) 20 220

    [void](Add-Kontrol (New-PencereEtiket 'Hedef (yedeğin konacağı klasör)' -Renk 'Vurgu' -Kalin -Boyut 10) 20 270)
    $e.Hedef = New-Object System.Windows.Forms.TextBox
    $e.Hedef.Width = 450; $e.Hedef.BackColor = Get-PencereRenk 'Yuzey2'; $e.Hedef.ForeColor = Get-PencereRenk 'Yazi'
    $e.Hedef.Text = if ($ayar.Kayitli) { $ayar.Hedef } else { Get-YedekHedefOnerisi -Suruculer @(Get-SurucuListesi) }
    [void](Add-Kontrol $e.Hedef 20 298)
    $sec = Add-Kontrol (New-GuiButon 'Seç…' 0 0 120 (Get-PencereRenk 'BtnGri') 28) 480 297

    $not = New-PencereEtiket ('İlk yedekte hepsi, sonrakilerde yalnızca yeni ve değişen dosyalar kopyalanır. Yedekten hiçbir şey silinmez. ' +
        'Kopyalamayı "Sistem araçları > Yedek al" başlatır; zamanlamak için "Zamanlanmış bakım" ekranını kullanın.') -Renk 'Soluk' -Boyut 9
    $not.AutoSize = $false; $not.Size = New-Object System.Drawing.Size(580, 56)
    [void](Add-Kontrol $not 20 334)

    $son = Get-SonYedek -Kayit $Kayit
    if (-not $son) { $son = 'Henüz yedek alınmadı.' }
    $sonEtiket = New-PencereEtiket $son -Boyut 9
    $sonEtiket.AutoSize = $false; $sonEtiket.Size = New-Object System.Drawing.Size(580, 36)
    [void](Add-Kontrol $sonEtiket 20 392)

    $e.Kaydet = Add-Kontrol (New-GuiButon 'Kaydet' 0 0 125 (Get-PencereRenk 'BtnYesil') 34) 340 426
    $vazgec = Add-Kontrol (New-GuiButon 'Kapat' 0 0 125 (Get-PencereRenk 'BtnGri') 34) 475 426
    $vazgec.DialogResult = 'Cancel'
    $f.CancelButton = $vazgec

    # GetNewClosure betik fonksiyonlarını göremediği için durum denetimlerin Tag'inde taşınır
    $ekle.Tag = $e; $sec.Tag = $e
    $ekle.Add_Click({
            param($g)
            $d = New-Object System.Windows.Forms.FolderBrowserDialog
            $d.Description = 'Yedeklenecek klasörü seçin'
            if ($d.ShowDialog($g.Tag.Form) -eq 'OK') { Add-YedekKlasoru $g.Tag $d.SelectedPath }
            $d.Dispose()
        })
    $sec.Add_Click({
            param($g)
            $d = New-Object System.Windows.Forms.FolderBrowserDialog
            $d.Description = 'Yedeğin konacağı klasörü seçin'
            if ($d.ShowDialog($g.Tag.Form) -eq 'OK') {
                $yol = $d.SelectedPath
                # Sürücü kökü seçildiyse içinde ayrı bir klasör kullanılır
                if ($yol -match '^[A-Za-z]:\\?$') { $yol = $yol.Substring(0, 2) + '\IskambilYedek' }
                $g.Tag.Hedef.Text = $yol
            }
            $d.Dispose()
        })
    return $e
}

# Ekrandaki seçimi kaydeder. Başarılıysa boş metin, değilse hata iletisi döner.
function Save-Yedekleme {
    param($E)
    $secili = @(for ($i = 0; $i -lt $E.Liste.Items.Count; $i++) { if ($E.Liste.GetItemChecked($i)) { $E.Kaynaklar[$i] } })
    $ayar = @{ Hedef = $E.Hedef.Text.Trim(); Kaynaklar = $secili }
    try {
        Save-YedekAyari $ayar -Dosya $E.Dosya
        Write-Basari "Yedekleme ayarı kaydedildi: $($secili.Count) klasör → $($ayar.Hedef)"
        return ''
    } catch {
        Write-Uyari "Yedekleme ayarı kaydedilmedi: $($_.Exception.Message)"
        return $_.Exception.Message
    }
}

function Show-YedeklemePenceresi {
    $e = New-YedeklemePenceresi
    $e.Kaydet.Tag = $e
    $e.Kaydet.Add_Click({
            param($g)
            $hata = Save-Yedekleme $g.Tag
            if ($hata) { [void][System.Windows.Forms.MessageBox]::Show($g.Tag.Form, $hata, 'Yedekleme', 'OK', 'Warning') }
            else { $g.Tag.Form.DialogResult = 'OK' }
        })
    $e.Form.Add_Shown({ param($g) Set-KoyuGorunum $g })
    try {
        $sahip = $null
        if ($script:Pencere) { $sahip = $script:Pencere.Form }
        if ($e.Form.ShowDialog($sahip) -ne 'OK') { Write-Log 'Yedekleme ayarları ekranı kapatıldı' }
    } finally { $e.Form.Dispose() }
}
