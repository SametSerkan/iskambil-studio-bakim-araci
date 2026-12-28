# Ana pencere ve olayları

# Alt sürecin sorusunu sorar. ONAY: 'E'/'H'. METIN: yazılan metin, vazgeçilirse $null
function Show-PencereSorusu {
    param([string]$Tur, [string]$Soru, [string[]]$Baglam)
    $baslik = 'İskambil Studio'
    if ($script:Pencere.Is) { $baslik = $script:Pencere.Is.Ad }
    if ($Tur -eq 'ONAY') {
        $c = [System.Windows.Forms.MessageBox]::Show($script:Pencere.Form, $Soru, $baslik, 'YesNo', 'Question', 'Button2')
        if ($c -eq 'Yes') { return 'E' }
        return 'H'
    }
    $f = New-Object System.Windows.Forms.Form
    $f.Text = $baslik
    $f.StartPosition = 'CenterParent'
    $f.ClientSize = New-Object System.Drawing.Size(760, 470)
    $f.MinimizeBox = $false; $f.MaximizeBox = $false
    $f.BackColor = Get-PencereRenk 'Zemin'; $f.ForeColor = Get-PencereRenk 'Yazi'
    $f.Font = New-Object System.Drawing.Font('Segoe UI', 10)

    $liste = New-Object System.Windows.Forms.TextBox
    $liste.Multiline = $true; $liste.ReadOnly = $true; $liste.ScrollBars = 'Both'; $liste.WordWrap = $false; $liste.BorderStyle = 'None'
    $liste.BackColor = Get-PencereRenk 'Yuzey'; $liste.ForeColor = Get-PencereRenk 'Yazi'
    $liste.Font = New-Object System.Drawing.Font('Consolas', 9.5)
    $liste.Location = New-Object System.Drawing.Point(12, 12); $liste.Size = New-Object System.Drawing.Size(736, 320)
    $liste.Lines = @($Baglam)
    $etiket = New-PencereEtiket $Soru -Kalin
    $etiket.AutoSize = $false; $etiket.Location = New-Object System.Drawing.Point(12, 340); $etiket.Size = New-Object System.Drawing.Size(736, 40)
    $kutu = New-Object System.Windows.Forms.TextBox
    $kutu.Location = New-Object System.Drawing.Point(12, 384); $kutu.Width = 736
    $kutu.BackColor = Get-PencereRenk 'Yuzey2'; $kutu.ForeColor = Get-PencereRenk 'Yazi'
    $tamam = New-GuiButon 'Tamam' 488 422 125 (Get-PencereRenk 'BtnMavi') 34
    $tamam.DialogResult = 'OK'
    $vazgec = New-GuiButon 'İptal' 623 422 125 (Get-PencereRenk 'BtnGri') 34
    $vazgec.DialogResult = 'Cancel'
    $f.Controls.AddRange(@($liste, $etiket, $kutu, $tamam, $vazgec))
    $f.AcceptButton = $tamam; $f.CancelButton = $vazgec
    $f.Add_Shown({ param($g) Set-KoyuGorunum $g; $g.ActiveControl = $g.Controls[2] })
    try {
        if ($f.ShowDialog($script:Pencere.Form) -eq 'OK') { return $kutu.Text }
        return $null
    } finally { $f.Dispose() }
}

# Yalnızca durdurulabilir işlerde: alt süreci ve başlattığı programları kapatır
function Stop-BakimIsi {
    param($P)
    if (-not $P.Is -or -not $P.Is.Durdurulabilir -or $P.Is.Durduruldu) { return }
    $P.Is.Durduruldu = $true
    $P.DurdurDugme.Enabled = $false
    $surec = $P.Is.Surec.Surec
    if (-not $surec.HasExited) { & (Join-Path $script:Sys32 'taskkill.exe') /PID $surec.Id /T /F 2>&1 | Out-Null }
    # Virüs taraması Defender hizmetinde sürer, ayrıca iptal edilmesi gerekir
    if ($P.Is.Kimlik -in 'HizliTarama', 'TamTarama') {
        $mp = Join-Path $env:ProgramFiles 'Windows Defender\MpCmdRun.exe'
        if ((Test-Path -LiteralPath $mp)) { Start-Process -FilePath $mp -ArgumentList '-Scan -Cancel' -WindowStyle Hidden }
    }
    # Update önbelleği temizliği yarıda kesildiyse durdurulan hizmetler geri başlatılır
    if ($P.Is.Kimlik -in 'Hepsi', 'HizliBakim', 'GenelBakim') {
        foreach ($s in 'wuauserv', 'bits') { Start-Service -Name $s -ErrorAction SilentlyContinue }
    }
}

function Start-BakimIsi {
    param($P, [string]$Is, [scriptblock]$Onayla)
    if ($P.Is) { return $false }
    $k = (Get-PencereIsleri)[$Is]
    if ($k.Dogrudan) {
        try { & $k.Is $k }
        catch { Write-Log "$($k.Ad) açılamadı: $($_.Exception.Message)" 'HATA' }
        Set-KonsolGorunumu 'Kucult'
        $son = $script:Gecmis[$script:Gecmis.Count - 1]
        if ($son) { Add-BakimGunluk $P $son.Seviye $son.Mesaj }
        return $false
    }
    if ($k.Onay) {
        if (-not $Onayla) {
            $Onayla = {
                param($metin, $baslik)
                [System.Windows.Forms.MessageBox]::Show($script:Pencere.Form, $metin, $baslik, 'YesNo', 'Warning', 'Button2') -eq 'Yes'
            }
        }
        $metin = @($k.Uyari, $k.Onay | Where-Object { $_ }) -join "`n`n"
        if (-not (& $Onayla $metin $k.Ad)) { return $false }
    }
    Write-Log "$($k.Ad) başlatıldı" 'ADIM'
    Add-BakimGunluk $P 'ADIM' "$($k.Ad) başlatıldı"
    Set-BakimMesgul $P $true
    try {
        $surec = Start-PencereSureci (Get-PencereIsKomutu -ScriptYolu $script:AnaBetik -Is $Is)
    } catch {
        Write-Log "$($k.Ad) başlatılamadı: $($_.Exception.Message)" 'HATA'
        Add-BakimGunluk $P 'HATA' "$($k.Ad) başlatılamadı: $($_.Exception.Message)"
        Set-BakimMesgul $P $false
        return $false
    }
    $P.Is = @{ Ad = $k.Ad; Kimlik = $Is; Surec = $surec; Baglam = New-Object System.Collections.Generic.List[string]; Iptal = $false; Durdurulabilir = $k.Durdurulabilir; Durduruldu = $false }
    $P.DurdurDugme.Enabled = $k.Durdurulabilir
    $P.DurumEtiketi.Text = if ($k.Durdurulabilir) { "$($k.Ad) çalışıyor" } else { "$($k.Ad) çalışıyor — bu işlem yarıda durdurulamaz" }
    $P.Zamanlayici.Start()
    return $true
}

# Zamanlayıcıyla çağrılır: çıktıyı günlüğe aktarır, iş bitince pencereyi açar
function Update-BakimIsi {
    param($P)
    if (-not $P.Is) { $P.Zamanlayici.Stop(); return }
    # Belirsiz ilerleme: yüzde bilgisi yoksa kayan blok
    $gen = $P.IlerlemeKap.ClientSize.Width
    if ($null -ne $P.Yuzde) {
        $P.IlerlemeDolu.Left = 0
        $P.IlerlemeDolu.Width = [int]($gen * [math]::Min(100, $P.Yuzde) / 100)
    } else {
        $blok = [int]($gen * 0.25)
        $P.IlerlemeDolu.Width = $blok
        $P.IlerlemeDolu.Left = [int](([math]::Abs([Environment]::TickCount % 1600) / 1600) * ($gen + $blok)) - $blok
    }
    $bitti = $false
    $kod = $null
    try {
        $o = Read-PencereSureci $P.Is.Surec
        foreach ($satir in $o.Satirlar) {
            $s = ConvertFrom-IsSatiri $satir
            if (-not $s) { continue }
            if ($null -ne $s.Yuzde) { $P.Yuzde = $s.Yuzde }
            if ($s.Tur -eq 'Soru') {
                $P.Zamanlayici.Stop()
                $cevap = & $P.Sorucu $s.Seviye $s.Mesaj $P.Is.Baglam.ToArray()
                $P.Is.Baglam.Clear()
                if ($null -eq $cevap) {
                    # Süreç soru beklerken kapatılır, yarıda kalan bir işlem olmaz
                    $P.Is.Iptal = $true
                    if (-not $P.Is.Surec.Surec.HasExited) { $P.Is.Surec.Surec.Kill() }
                } else {
                    Send-PencereCevabi $P.Is.Surec $cevap
                }
                $P.Zamanlayici.Start()
            } elseif ($s.Tur -eq 'Kayit') {
                Write-Log $s.Mesaj $s.Seviye
                Add-BakimGunluk $P $s.Seviye $s.Mesaj
                $P.Is.Baglam.Add($s.Mesaj)
            } elseif ($null -eq $s.Yuzde -or $s.Mesaj -notmatch '^\s*\[') {
                Add-BakimGunluk $P 'CIKTI' $s.Mesaj
                $P.Is.Baglam.Add($s.Mesaj)
            }
            while ($P.Is.Baglam.Count -gt 200) { $P.Is.Baglam.RemoveAt(0) }
        }
        $bitti = $o.Bitti
        $kod = $o.Kod
    } catch {
        $bitti = $true
        $kod = -1
        Write-Log "İşlem çıktısı okunamadı: $($_.Exception.Message)" 'HATA'
        Add-BakimGunluk $P 'HATA' "İşlem çıktısı okunamadı: $($_.Exception.Message)"
    }
    if (-not $bitti) { return }
    $P.Zamanlayici.Stop()
    if ($P.Is.Durduruldu) {
        Write-Log "$($P.Is.Ad): kullanıcı durdurdu" 'UYARI'
        Add-BakimGunluk $P 'UYARI' "$($P.Is.Ad) durduruldu."
    } elseif ($P.Is.Iptal) {
        Write-Log "$($P.Is.Ad): İptal edildi" 'BILGI'
        Add-BakimGunluk $P 'UYARI' "$($P.Is.Ad): İptal edildi"
    } elseif ($kod -ne 0) {
        $ayrinti = ''
        try {
            if ($P.Is.Surec.Hata.IsCompleted) { $ayrinti = @("$($P.Is.Surec.Hata.Result)" -split "`r?`n" | Where-Object { $_.Trim() })[0] }
        } catch { }
        $mesaj = "$($P.Is.Ad) başarısız oldu (çıkış kodu $kod) $ayrinti".Trim()
        Write-Log $mesaj 'HATA'
        Add-BakimGunluk $P 'HATA' $mesaj
    } else {
        Add-BakimGunluk $P 'BASARI' "$($P.Is.Ad) bitti."
    }
    $guncellendi = $P.Is.Kimlik -eq 'Guncelle' -and $kod -eq 0 -and -not $P.Is.Iptal
    $P.Is = $null
    Set-BakimMesgul $P $false
    if ($guncellendi) { Restart-BakimAraci $P; return }
    Update-BakimKartlari $P
}

# Pencereyi kurar ama göstermez
function New-BakimPenceresi {
    Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
    Add-Type -AssemblyName System.Drawing -ErrorAction Stop
    [System.Windows.Forms.Application]::EnableVisualStyles()

    $P = @{ DiskUyarisi = $null; Guncelleme = $null; GuncellemeDugmesi = $null; Menu = [ordered]@{}; Sayfalar = [ordered]@{}; Kartlar = @{}; Dugmeler = New-Object System.Collections.Generic.List[object]; Is = $null; Yuzde = $null; Sorucu = { param($tur, $soru, $baglam) Show-PencereSorusu $tur $soru $baglam } }
    $script:Pencere = $P

    $form = New-Object System.Windows.Forms.Form
    $form.AutoScaleDimensions = New-Object System.Drawing.SizeF(96, 96)
    $form.AutoScaleMode = 'Dpi'
    $form.Text = "$script:AracAdi v$script:Surum"
    $form.StartPosition = 'CenterScreen'
    $alan = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $form.Size = New-Object System.Drawing.Size([math]::Min(1100, $alan.Width), [math]::Min(740, $alan.Height))
    $form.MinimumSize = New-Object System.Drawing.Size([math]::Min(900, $alan.Width), [math]::Min(600, $alan.Height))
    $form.BackColor = Get-PencereRenk 'Zemin'
    $form.ForeColor = Get-PencereRenk 'Yazi'
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $form.Icon = New-LogoSimgesi
    $P.Form = $form

    # Üst başlık
    $ust = New-Object System.Windows.Forms.Panel
    $ust.Dock = 'Top'; $ust.Height = 56; $ust.BackColor = Get-PencereRenk 'Yuzey2'
    $logo = New-Object System.Windows.Forms.PictureBox
    $logo.Location = New-Object System.Drawing.Point(14, 9)
    $logo.Size = New-Object System.Drawing.Size(38, 38)
    $logo.SizeMode = 'Zoom'
    $logo.Image = New-LogoResmi 128
    $baslik = New-PencereEtiket $script:AracAdi -Kalin -Boyut 14
    $baslik.Location = New-Object System.Drawing.Point(62, 14)
    $hazirlayan = New-PencereEtiket "v$script:Surum  ·  Hazırlayan: $script:Hazirlayan" -Renk 'Soluk' -Boyut 9
    $hazirlayan.Dock = 'Right'
    $hazirlayan.Padding = New-Object System.Windows.Forms.Padding(0, 20, 16, 0)
    # Güncelleme düğmesi yalnızca yeni sürüm bulununca görünür; başlıkta durduğu için sayfayı itmez
    $yenilik = New-Object System.Windows.Forms.Panel
    $yenilik.Dock = 'Right'; $yenilik.Width = 190
    $P.GuncellemeDugmesi = New-GuiButon 'Güncelle' 6 11 176 (Get-PencereRenk 'BtnYesil') 34
    $P.GuncellemeDugmesi.Visible = $false
    $yenilik.Controls.Add($P.GuncellemeDugmesi)
    $ust.Controls.AddRange(@($logo, $baslik, $yenilik, $hazirlayan))

    # Sol menü
    $sol = New-Object System.Windows.Forms.FlowLayoutPanel
    $sol.Dock = 'Left'; $sol.Width = 190; $sol.FlowDirection = 'TopDown'; $sol.WrapContents = $false; $sol.AutoScroll = $true
    $sol.Padding = New-Object System.Windows.Forms.Padding(8, 10, 8, 8)
    $sol.BackColor = Get-PencereRenk 'Yuzey'

    # Alt: ilerleme çubuğu ve günlük
    $alt = New-Object System.Windows.Forms.Panel
    $alt.Dock = 'Bottom'; $alt.Height = 170; $alt.Padding = New-Object System.Windows.Forms.Padding(12, 6, 12, 10)
    $rtb = New-Object System.Windows.Forms.RichTextBox
    $rtb.WordWrap = $false; $rtb.ScrollBars = 'Both'
    $rtb.Dock = 'Fill'; $rtb.ReadOnly = $true; $rtb.BorderStyle = 'None'; $rtb.DetectUrls = $false
    $rtb.BackColor = [System.Drawing.Color]::FromArgb(11, 13, 18)
    $rtb.ForeColor = Get-PencereRenk 'Yazi'
    $rtb.Font = New-Object System.Drawing.Font('Consolas', 9.5)
    $kap = New-Object System.Windows.Forms.Panel
    $kap.Dock = 'Top'; $kap.Height = 4; $kap.BackColor = Get-PencereRenk 'Kenar'; $kap.Visible = $false
    $dolu = New-Object System.Windows.Forms.Panel
    $dolu.Height = 4; $dolu.Width = 0; $dolu.BackColor = Get-PencereRenk 'Vurgu'
    $kap.Controls.Add($dolu)
    # İş sürerken görünen şerit: ne çalışıyor ve Durdur düğmesi
    $serit = New-Object System.Windows.Forms.Panel
    $serit.Dock = 'Top'; $serit.Height = 36; $serit.Visible = $false
    $durum = New-PencereEtiket '' -Renk 'Soluk' -Boyut 9
    $durum.Location = New-Object System.Drawing.Point(0, 9)
    $durdur = New-GuiButon 'Durdur' 0 0 110 (Get-PencereRenk 'BtnKirmizi') 30
    $durdur.Dock = 'Right'; $durdur.Enabled = $false
    $durdur.Add_Click({ Stop-BakimIsi $script:Pencere })
    $serit.Controls.AddRange(@($durum, $durdur))
    $alt.Controls.AddRange(@($rtb, $serit, $kap))
    $P.DurumSerit = $serit; $P.DurumEtiketi = $durum; $P.DurdurDugme = $durdur
    $P.Gunluk = $rtb; $P.IlerlemeKap = $kap; $P.IlerlemeDolu = $dolu

    $icerik = New-Object System.Windows.Forms.Panel
    $icerik.Dock = 'Fill'

    $bolumler = [ordered]@{
        AnaSayfa = 'Ana sayfa'; Temizlik = 'Temizlik'; Onarim = 'Sistem onarımı'; Uygulamalar = 'Uygulamalar'; Ag = 'Ağ'
        Guncellemeler = 'Güncellemeler'; Guvenlik = 'Güvenlik'; Tanilama = 'Tanılama'; Araclar = 'Sistem araçları'
        HizliErisim = 'Hızlı erişim'; Gecmis = 'İşlem geçmişi'
    }
    foreach ($ad in $bolumler.Keys) {
        $m = New-GuiButon $bolumler[$ad] 0 0 172 (Get-PencereRenk 'Yuzey') 36
        $m.TextAlign = 'MiddleLeft'
        $m.Padding = New-Object System.Windows.Forms.Padding(10, 0, 0, 0)
        $m.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 3)
        $m.Tag = $ad
        $m.Add_Click({ param($g) Set-BakimSayfasi $script:Pencere $g.Tag })
        $sol.Controls.Add($m)
        $P.Menu[$ad] = $m

        $sayfa = New-PencereSayfasi
        $t = New-PencereEtiket $bolumler[$ad] -Kalin -Boyut 15
        $t.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 12)
        $sayfa.Controls.Add($t)
        $icerik.Controls.Add($sayfa)
        $P.Sayfalar[$ad] = $sayfa
    }

    $isTiki = { param($g) [void](Start-BakimIsi $script:Pencere $g.Tag) }
    $isler = Get-PencereIsleri

    # Ana sayfa
    $ana = $P.Sayfalar.AnaSayfa
    $kartSirasi = New-Object System.Windows.Forms.FlowLayoutPanel
    $kartSirasi.Size = New-Object System.Drawing.Size(660, 104)
    $kartSirasi.Margin = New-Object System.Windows.Forms.Padding(0)
    foreach ($c in @(@('Disk', "$env:SystemDrive diski"), @('Windows', 'Windows'), @('Acik', 'Açık kalma süresi'))) {
        $kart = New-PencereKarti $c[1]
        $kartSirasi.Controls.Add($kart.Panel)
        $P.Kartlar[$c[0]] = $kart
    }
    $ana.Controls.Add($kartSirasi)
    $P.Anlik = New-AnlikDurumPaneli
    $ana.Controls.Add($P.Anlik.Panel)
    foreach ($anahtar in $isler.Keys) {
        $is = $isler[$anahtar]
        if ($anahtar -eq 'Guncelle') {
            $P.GuncellemeDugmesi.Tag = $anahtar
            $P.GuncellemeDugmesi.Add_Click($isTiki)
            $P.Dugmeler.Add($P.GuncellemeDugmesi)
            continue
        }
        $sayfa = $P.Sayfalar[$is.Bolum]
        if ($is.Grup -and $sayfa.Tag -ne $is.Grup) {
            $sayfa.Tag = $is.Grup
            $g = New-PencereEtiket $is.Grup -Renk 'Vurgu' -Kalin -Boyut 10
            $g.Margin = New-Object System.Windows.Forms.Padding(0, 6, 0, 6)
            $sayfa.Controls.Add($g)
        }
        $satir = New-PencereSatiri $is.Ad $is.Aciklama $is.Dugme $is.Renk $anahtar $isTiki
        # İki bakım seçeneği yan yana durur; ana sayfa kaydırma gerektirmesin
        if ($anahtar -eq 'HizliBakim') { $bakimSatiri = New-PencereIkiliSatir; $sayfa.Controls.Add($bakimSatiri) }
        if ($anahtar -in 'HizliBakim', 'GenelBakim') { $bakimSatiri.Controls.Add($satir.Panel) }
        else { $sayfa.Controls.Add($satir.Panel) }
        $P.Dugmeler.Add($satir.Dugme)
    }
    # İşlem geçmişi
    $kutu = New-Object System.Windows.Forms.TextBox
    $kutu.Multiline = $true; $kutu.ReadOnly = $true; $kutu.ScrollBars = 'Vertical'; $kutu.BorderStyle = 'None'
    $kutu.BackColor = Get-PencereRenk 'Yuzey'; $kutu.ForeColor = Get-PencereRenk 'Yazi'
    $kutu.Font = New-Object System.Drawing.Font('Consolas', 9.5)
    $kutu.Size = New-Object System.Drawing.Size(640, 300)
    $P.Sayfalar.Gecmis.Controls.Add($kutu)
    $P.GecmisKutusu = $kutu

    # Günlüğün yüksekliği fareyle sürüklenerek değiştirilebilir
    $ayirici = New-Object System.Windows.Forms.Splitter
    $ayirici.Dock = 'Bottom'; $ayirici.Height = 6; $ayirici.BackColor = Get-PencereRenk 'Kenar'
    $form.Controls.AddRange(@($icerik, $ayirici, $alt, $sol, $ust))

    $zamanlayici = New-Object System.Windows.Forms.Timer
    $zamanlayici.Interval = 100
    $zamanlayici.Add_Tick({ Update-BakimIsi $script:Pencere })
    $P.Zamanlayici = $zamanlayici

    $form.Add_FormClosing({
            param($g, $e)
            if ($script:Pencere.Is) {
                $e.Cancel = $true
                Add-BakimGunluk $script:Pencere 'UYARI' 'İşlem sürüyor; bitmesini bekleyin (durdurulabiliyorsa Durdur düğmesine basın).'
            }
        })

    Set-KoyuGorunum $form
    foreach ($k in $script:Gecmis) { Add-BakimGunluk $P $k.Seviye $k.Mesaj $k.Zaman }
    Update-BakimKartlari $P
    Set-BakimSayfasi $P 'AnaSayfa'
    Start-AnlikDurum $P
    return $P
}

# Pencerenin arkasındaki siyah konsolu küçültür / geri getirir
function Set-KonsolGorunumu {
    param([ValidateSet('Kucult', 'Geri')][string]$Durum)
    try {
        if (-not ('IskambilStudio.Konsol' -as [type])) {
            Add-Type -Namespace IskambilStudio -Name Konsol -MemberDefinition '[DllImport("kernel32.dll")] public static extern System.IntPtr GetConsoleWindow(); [DllImport("user32.dll")] public static extern bool ShowWindow(System.IntPtr h, int n); [DllImport("user32.dll")] public static extern bool IsWindowVisible(System.IntPtr h);' -ErrorAction Stop
        }
        $kod = 9; if ($Durum -eq 'Kucult') { $kod = 6 }
        $konsol = [IskambilStudio.Konsol]::GetConsoleWindow()
        # Kısayoldan gizli açıldıysa küçültmek onu görev çubuğuna çıkarırdı
        if ($Durum -eq 'Kucult' -and -not [IskambilStudio.Konsol]::IsWindowVisible($konsol)) { return }
        [void][IskambilStudio.Konsol]::ShowWindow($konsol, $kod)
    } catch { }
}

function Show-BakimPenceresi {
    Set-GorevCubuguKimligi
    $P = New-BakimPenceresi
    try {
        Set-KonsolGorunumu 'Kucult'
        # ShowDialog'dan önce kapatılır: açık kalırsa ana pencerenin sahibi olur ve kapanırken onu da kapatır
        if ($script:AcilisEkrani) { $script:AcilisEkrani.Dispose(); $script:AcilisEkrani = $null }
        $P.Form.Add_Shown({
                $script:Pencere.Form.Activate()
                Start-DiskUyarisi $script:Pencere
                Start-GuncellemeDenetimi $script:Pencere
            })
        [void]$P.Form.ShowDialog()
    } finally {
        $P.Zamanlayici.Dispose()
        Stop-AnlikDurum $P
        Stop-DiskUyarisi $P
        Stop-GuncellemeDenetimi $P
        $P.Form.Dispose()
    }
}

function Start-BakimArayuzu {
    Initialize-Zamanlama
    Show-BakimPenceresi
    Write-Log "===== $script:AracAdi kapatıldı ====="
    [Environment]::Exit(0)
}
