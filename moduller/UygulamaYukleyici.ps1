# Uygulama Yükleyici: WinDeck klasöründeki yükleyiciyi kendi penceresinde açar.
# WinDeck ayrı bir süreçtir; açıkken bakım aracı kullanılmaya devam eder.
$script:WinDeckSureci = $null

function Show-UygulamaYukleyici {
    $betik = Join-Path $script:KokKlasor 'WinDeck\WingetYukleyici.ps1'
    if (-not (Test-Path -LiteralPath $betik)) { Write-Hata "Uygulama Yükleyici bulunamadı: $betik"; return }
    if ($script:WinDeckSureci -and -not $script:WinDeckSureci.HasExited) { Write-Bilgi 'Uygulama Yükleyici zaten açık.'; return }
    # conhost: konsol penceresi -GizliKonsol ile gizlenebilsin (WinDeck.bat ile aynı)
    $conhost = Join-Path $env:SystemRoot 'System32\conhost.exe'
    try {
        $script:WinDeckSureci = Start-Process -FilePath $conhost -ArgumentList "`"$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe`" -NoProfile -ExecutionPolicy Bypass -File `"$betik`" -GizliKonsol" -PassThru -ErrorAction Stop
        Write-Bilgi 'Uygulama Yükleyici açılıyor.'
    } catch { Write-Hata "Uygulama Yükleyici açılamadı: $($_.Exception.Message)" }
}
