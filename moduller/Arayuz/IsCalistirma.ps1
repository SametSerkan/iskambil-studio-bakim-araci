# İşleri ayrı süreçte çalıştırma

# Alt süreçte çalışır: seçilen işi mevcut fonksiyonlarla yürütür.
# Aşağıdaki iç fonksiyonlar konsol sorularını pencereye yönlendirir.
function Invoke-PencereIsi {
    param([string]$Is)
    $script:PencereIsiModu = $true
    $okuyucu = New-Object System.IO.StreamReader([Console]::OpenStandardInput(), [System.Text.Encoding]::UTF8)

    function Send-PencereSorusu {
        param([string]$Tur, [string]$Soru)
        [Console]::Out.WriteLine()
        [Console]::Out.WriteLine("##SOR|$Tur|" + ($Soru.Trim() -replace '[\r\n]+', ' '))
        $cevap = $okuyucu.ReadLine()
        # Pencere kapandıysa sonsuz döngüye girmeden çık
        if ($null -eq $cevap) { [Environment]::Exit(1) }
        return $cevap.Trim([char]0xFEFF)
    }
    function Read-Host { param([string]$Prompt) Send-PencereSorusu 'METIN' $Prompt }
    function Read-Secim { param([string]$Ipucu = 'Seçiminiz') (Send-PencereSorusu 'METIN' $Ipucu).Trim() }
    function Read-Onay { param([string]$Soru) return ((Send-PencereSorusu 'ONAY' $Soru) -eq 'E') }
    function Wait-Devam { }
    function Write-Baslik { param([string]$Baslik) }

    $kayit = (Get-PencereIsleri)[$Is]
    if (-not $kayit -or -not $kayit.Is) { Write-Hata "Bilinmeyen iş: $Is"; return }
    try { & $kayit.Is }
    catch { Write-Hata "İşlem başarısız: $($_.Exception.Message)" }
}

# Alt sürecin bir çıktı satırını çözer; gösterilmeyecek satırlar için $null döner
function ConvertFrom-IsSatiri {
    param([string]$Satir)
    if (-not "$Satir".Trim()) { return $null }
    # -cmatch: Türkçe Windows'ta büyük/küçük harf duyarsız eşleşme 'I' harfini kaçırır
    if ($Satir -cmatch '^##IS\|([A-Z]+)\|(.*)$') {
        return @{ Tur = 'Kayit'; Seviye = $Matches[1]; Mesaj = $Matches[2]; Yuzde = $null }
    }
    if ($Satir -cmatch '^##SOR\|(ONAY|METIN)\|(.*)$') {
        return @{ Tur = 'Soru'; Seviye = $Matches[1]; Mesaj = $Matches[2]; Yuzde = $null }
    }
    # Scriptin açılışında yazılan bilgi satırları
    if ($Satir -cmatch '^\[(i|UYARI)\] katalog') { return $null }
    # Write-Bilgi / Write-Basari vb. satırlarının konsol kopyası
    if ($Satir -match '^\s*[•√!×►]\s') { return $null }
    $yuzde = $null
    # Yalnızca ilerleme satırları çubuğu hareket ettirir
    if ($Satir -match '^\s*\[|tamamlan|complete') {
        if ($Satir -match '(\d{1,3}(?:[.,]\d+)?)\s*%' -or $Satir -match '%\s*(\d{1,3})') {
            $yuzde = [double]($Matches[1] -replace ',', '.')
        }
    }
    # Tablo hizası bozulmasın diye baştaki boşluklar korunur
    return @{ Tur = 'Cikti'; Seviye = ''; Mesaj = $Satir.TrimEnd(); Yuzde = $yuzde }
}

function Get-PencereIsKomutu {
    param([string]$ScriptYolu, [string]$Is)
    $yol = $ScriptYolu -replace "'", "''"
    return "`$ProgressPreference = 'SilentlyContinue'; [Console]::OutputEncoding = [Text.Encoding]::UTF8; . '$yol'; Invoke-PencereIsi -Is '$Is'"
}

function Start-PencereSureci {
    param([string]$Komut)
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = Join-Path $PSHOME 'powershell.exe'
    $psi.Arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -Command ' + (Format-SurecArgumani $Komut)
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    $p = [System.Diagnostics.Process]::Start($psi)
    return @{ Surec = $p; Okuma = $p.StandardOutput.ReadLineAsync(); Hata = $p.StandardError.ReadToEndAsync(); CikisZamani = $null }
}

# Alt sürecin sorusuna cevap yazar (UTF-8)
function Send-PencereCevabi {
    param($Is, [string]$Cevap)
    $baytlar = (New-Object System.Text.UTF8Encoding $false).GetBytes(($Cevap -replace '[\r\n]+', ' ') + "`r`n")
    $akis = $Is.Surec.StandardInput.BaseStream
    $akis.Write($baytlar, 0, $baytlar.Length)
    $akis.Flush()
}

# Beklemeden, o ana kadar gelen satırları döndürür
function Read-PencereSureci {
    param($Is)
    $satirlar = New-Object System.Collections.Generic.List[string]
    while ($Is.Okuma -and $Is.Okuma.IsCompleted -and $satirlar.Count -lt 500) {
        $s = $Is.Okuma.Result
        if ($null -eq $s) { $Is.Okuma = $null; break }
        $satirlar.Add($s)
        $Is.Okuma = $Is.Surec.StandardOutput.ReadLineAsync()
    }
    $bitti = $false
    if ($Is.Surec.HasExited) {
        if (-not $Is.CikisZamani) { $Is.CikisZamani = Get-Date }
        # Alt sürecin başlattığı bir program çıktı kanalını açık tutarsa 3 saniye sonra vazgeç
        $bitti = (-not $Is.Okuma) -or (-not $Is.Okuma.IsCompleted -and ((Get-Date) - $Is.CikisZamani).TotalSeconds -gt 3)
    }
    $kod = $null
    if ($bitti) { $kod = $Is.Surec.ExitCode }
    return @{ Satirlar = $satirlar; Bitti = $bitti; Kod = $kod }
}

function Format-SurecArgumani {
    param([string]$Arguman)
    if ($Arguman -eq '') { return '""' }
    if ($Arguman -notmatch '[\s"]') { return $Arguman }
    $k = $Arguman -replace '(\\*)"', '$1$1\"'
    $k = $k -replace '(\\+)$', '$1$1'
    return '"' + $k + '"'
}
