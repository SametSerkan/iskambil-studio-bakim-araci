# "Yüklü uygulamalar" listesindeki Kaldır düğmesi bunu çağırır
Add-Type -AssemblyName System.Windows.Forms
$yonetici = (New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
try {
    if (-not $yonetici) {
        Start-Process -FilePath 'powershell.exe' -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`"" -Verb RunAs -ErrorAction Stop
        exit
    }
    $cevap = [System.Windows.Forms.MessageBox]::Show("İskambil Studio Bakım Aracı kaldırılsın mı?`n`nKısayollar ve zamanlanmış görevler de silinir. Aldığınız yedeklere dokunulmaz.", 'İskambil Studio', 'YesNo', 'Question', 'Button2')
    if ($cevap -ne 'Yes') { exit }
    . (Join-Path (Split-Path $PSScriptRoot -Parent) 'IskambilStudio_Bakim_Araci.ps1')
    # Silinecek klasörün içinde durulmaz
    Set-Location -LiteralPath $env:SystemRoot
    Uninstall-BakimAraci
    [void][System.Windows.Forms.MessageBox]::Show('Araç kaldırıldı.', 'İskambil Studio', 'OK', 'Information')
} catch {
    [void][System.Windows.Forms.MessageBox]::Show("Kaldırılamadı: $($_.Exception.Message)", 'İskambil Studio', 'OK', 'Error')
    exit 1
}
