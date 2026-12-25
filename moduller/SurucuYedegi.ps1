# Sürücü yedeği alma ve geri yükleme

function Backup-Suruculer {
    $hedef = Join-Path $script:Masaustu ("Surucu_Yedegi_{0:yyyyMMdd_HHmm}" -f (Get-Date))
    try { New-Item -ItemType Directory -Path $hedef -Force -ErrorAction Stop | Out-Null }
    catch { Write-Hata "Klasör oluşturulamadı: $($_.Exception.Message)"; return }
    Invoke-Harici -Dosya (Join-Path $script:Sys32 'dism.exe') -Arguman "/Online /Export-Driver /Destination:`"$hedef`"" `
        -Aciklama 'Sürücüler yedekleniyor (Windows ile gelmeyen tüm sürücüler)'
    $adet = @(Get-ChildItem -LiteralPath $hedef -Directory -ErrorAction SilentlyContinue).Count
    if ($script:SonKod -eq 0 -and $adet -gt 0) {
        Write-Basari ("{0} sürücü yedeklendi ({1}): {2}" -f $adet, (Format-Boyut (Get-KlasorBoyutu $hedef)), $hedef)
        Write-Bilgi 'Yedeği bir USB belleğe veya buluta kopyalamanızı öneririz. Format sonrası "Yedekten sürücü yükle" ile geri yükleyebilirsiniz.'
    } else {
        Write-Uyari 'Sürücü yedeği alınamadı veya yedeklenecek sürücü bulunamadı.'
    }
}

function Restore-Suruculer {
    $son = Get-ChildItem -LiteralPath $script:Masaustu -Directory -Filter 'Surucu_Yedegi_*' -ErrorAction SilentlyContinue |
           Sort-Object Name -Descending | Select-Object -First 1
    $varsayilan = ''
    if ($son) { $varsayilan = $son.FullName; Write-Bilgi "Masaüstünde bulunan en yeni yedek: $($son.Name)" }
    $ek = ''
    if ($varsayilan) { $ek = ' [Enter = bu yedek]' }
    $yol = (Read-Host "  Sürücü yedek klasörünün yolu$ek").Trim().Trim('"')
    if (-not $yol) { $yol = $varsayilan }
    if (-not $yol -or -not (Test-Path -LiteralPath $yol -PathType Container)) { Write-Uyari 'Geçerli bir klasör girilmedi.'; return }
    $inf = @(Get-ChildItem -LiteralPath $yol -Filter '*.inf' -Recurse -File -ErrorAction SilentlyContinue)
    if ($inf.Count -eq 0) { Write-Uyari 'Bu klasörde sürücü dosyası (.inf) bulunamadı.'; return }
    Write-Bilgi "$($inf.Count) sürücü dosyası bulundu."
    if (-not (Read-Onay 'Bu sürücüler yüklensin mi?')) { return }
    Invoke-OnlemNoktasi 'Sürücü yükleme öncesi'
    Invoke-Harici -Dosya (Join-Path $script:Sys32 'pnputil.exe') -Arguman "/add-driver `"$yol\*.inf`" /subdirs /install" -Aciklama 'Sürücüler yükleniyor'
    if ($script:SonKod -in @(0, 3010)) {
        Write-Basari 'Sürücü yükleme tamamlandı.'
        if ($script:SonKod -eq 3010) { Write-Uyari 'Değişikliklerin geçerli olması için bilgisayarı yeniden başlatın.' }
    } else {
        Write-Uyari "Yükleme tamamlandı, çıkış kodu: $script:SonKod (bazı sürücüler zaten yüklü olabilir)."
    }
}
