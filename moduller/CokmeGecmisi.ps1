# Çökme geçmişi

function Get-CokmeKayitlari {
    param([int]$Gun = 30)
    $baslangic = (Get-Date).AddDays(-$Gun)
    $sonuc = @()

    foreach ($o in @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 1001; ProviderName = 'Microsoft-Windows-WER-SystemErrorReporting'; StartTime = $baslangic } -ErrorAction SilentlyContinue)) {
        $kod = [regex]::Match("$($o.Message)", '0x[0-9A-Fa-f]{8}').Value
        $detay = 'Mavi ekran'
        if ($kod) { $detay = "Hata kodu $kod" }
        $sonuc += [pscustomobject]@{ Zaman = $o.TimeCreated; Tur = 'Mavi ekran'; Detay = $detay }
    }
    foreach ($o in @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 41; ProviderName = 'Microsoft-Windows-Kernel-Power'; StartTime = $baslangic } -ErrorAction SilentlyContinue)) {
        $sonuc += [pscustomobject]@{ Zaman = $o.TimeCreated; Tur = 'Beklenmedik kapanma'; Detay = 'Donma, elektrik kesintisi veya güç tuşuyla kapatma' }
    }
    foreach ($o in @(Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Id = 1000, 1002; ProviderName = 'Application Error', 'Application Hang'; StartTime = $baslangic } -ErrorAction SilentlyContinue)) {
        $uygulama = ''
        if ($o.Properties.Count -gt 0) { $uygulama = "$($o.Properties[0].Value)" }
        $tur = 'Uygulama çöktü'
        if ($o.Id -eq 1002) { $tur = 'Uygulama yanıt vermedi' }
        $sonuc += [pscustomobject]@{ Zaman = $o.TimeCreated; Tur = $tur; Detay = $uygulama }
    }
    return @($sonuc | Sort-Object Zaman -Descending)
}

function Show-CokmeGecmisi {
    Write-Adim 'Son 30 günün çökme ve mavi ekran geçmişi'
    $kayitlar = Get-CokmeKayitlari -Gun 30
    $mavi    = @($kayitlar | Where-Object Tur -eq 'Mavi ekran')
    $kapanma = @($kayitlar | Where-Object Tur -eq 'Beklenmedik kapanma')
    $uyg     = @($kayitlar | Where-Object { $_.Tur -like 'Uygulama*' })

    Write-Host ('    {0,-24}' -f 'Mavi ekran') -NoNewline -ForegroundColor DarkGray
    Write-Host $mavi.Count -ForegroundColor $(if ($mavi.Count) { 'Red' } else { 'Green' })
    Write-Host ('    {0,-24}' -f 'Beklenmedik kapanma') -NoNewline -ForegroundColor DarkGray
    Write-Host $kapanma.Count -ForegroundColor $(if ($kapanma.Count) { 'Yellow' } else { 'Green' })
    Write-Host ('    {0,-24}' -f 'Uygulama çökmesi/donması') -NoNewline -ForegroundColor DarkGray
    Write-Host $uyg.Count -ForegroundColor $(if ($uyg.Count -gt 10) { 'Yellow' } else { 'White' })

    $dumpKlasoru = Join-Path $env:SystemRoot 'Minidump'
    $dumplar = @(Get-ChildItem -Path $dumpKlasoru -Filter '*.dmp' -ErrorAction SilentlyContinue)
    if ($dumplar.Count) { Write-Satir 'Kayıtlı çökme dökümü' "$($dumplar.Count) dosya ($dumpKlasoru)" }

    $sistem = @($mavi + $kapanma | Sort-Object Zaman -Descending | Select-Object -First 10)
    if ($sistem.Count) {
        Write-Host ''
        Write-Host '  Son sistem çökmeleri:' -ForegroundColor White
        foreach ($k in $sistem) {
            Write-Host ('    {0:dd.MM.yyyy HH:mm}  ' -f $k.Zaman) -NoNewline -ForegroundColor DarkGray
            Write-Host ('{0,-20}' -f $k.Tur) -NoNewline -ForegroundColor $(if ($k.Tur -eq 'Mavi ekran') { 'Red' } else { 'Yellow' })
            Write-Host $k.Detay -ForegroundColor DarkGray
        }
    }
    if ($uyg.Count) {
        Write-Host ''
        Write-Host '  En çok sorun çıkaran uygulamalar:' -ForegroundColor White
        $uyg | Group-Object Detay | Sort-Object Count -Descending | Select-Object -First 5 | ForEach-Object {
            Write-Host ('    {0,3} kez  ' -f $_.Count) -NoNewline -ForegroundColor Yellow
            Write-Host $_.Name -ForegroundColor White
        }
    }
    Write-Host ''
    if ($kayitlar.Count -eq 0) { Write-Basari 'Son 30 günde çökme kaydı yok.' }
    elseif ($mavi.Count) { Write-Uyari 'Mavi ekranlar genellikle sürücü, RAM veya disk sorunundan kaynaklanır. RAM testi ve disk sağlığı kontrolü önerilir.' }
    Write-Log ("Çökme geçmişi (30 gün): mavi ekran {0}, beklenmedik kapanma {1}, uygulama {2}" -f $mavi.Count, $kapanma.Count, $uyg.Count)
    if (Read-Onay 'Ayrıntılı geçmiş için Güvenilirlik İzleyicisi açılsın mı?') { Open-Hedef -Dosya 'perfmon.exe' -Arguman '/rel' }
}
