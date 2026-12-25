# Zamanlanmış yedek: Görev Zamanlayıcı bunu yönetici yetkisi OLMADAN çalıştırır.
# Program Files altındaki kopyadan yalnızca yedekleme için gereken bölümler yüklenir.
. (Join-Path $PSScriptRoot 'Cekirdek.ps1')
. (Join-Path $PSScriptRoot 'Yedekleme.ps1')

$ayar = Get-YedekAyari
if ($ayar.Kayitli) { [void](Invoke-Yedekleme -Ayar $ayar) }
