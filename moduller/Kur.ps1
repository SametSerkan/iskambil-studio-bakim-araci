# Kur.bat bunu çağırır: yönetici onayı alır, aracı kurar ve sonucu bir pencereyle bildirir
Add-Type -AssemblyName System.Windows.Forms
$yonetici = (New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
try {
    if (-not $yonetici) {
        Start-Process -FilePath 'powershell.exe' -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`"" -Verb RunAs -ErrorAction Stop
        exit
    }
    . (Join-Path (Split-Path $PSScriptRoot -Parent) 'IskambilStudio_Bakim_Araci.ps1')
    Install-BakimAraci
    [void][System.Windows.Forms.MessageBox]::Show("Kurulum tamamlandı.`n`nAracı masaüstündeki ya da Başlat menüsündeki kısayoldan açabilirsiniz.", 'İskambil Studio', 'OK', 'Information')
} catch {
    [void][System.Windows.Forms.MessageBox]::Show("Kurulum yapılamadı: $($_.Exception.Message)", 'İskambil Studio', 'OK', 'Error')
    exit 1
}
