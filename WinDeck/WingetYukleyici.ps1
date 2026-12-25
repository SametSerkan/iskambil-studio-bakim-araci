#Requires -Version 5.1
<#
    WinDeck - Uygulama Yukleyici (winget tabanli)
    Iskambil Studio tarafindan gelistirilmistir.
    Batch (v4.1) surumunden PowerShell'e tasinmis, ek ozelliklerle genisletilmistir.
#>

[CmdletBinding()]
param(
    # Menusuz otomasyon: dogrudan bir paket kimligiyle calistirmak icin
    [ValidateSet('Ofis', 'Oyuncu', 'Gelistirici', 'IcerikUreticisi', 'Temel')]
    [string]$Paket,

    # Sessiz mod: hicbir soru sormadan calisir (yalnizca -Paket ile birlikte anlamli)
    [switch]$Sessiz,

    # GUI ortami olsa bile metin moduna zorlamak icin
    [switch]$MetinModu,

    # Grafik ana pencere yerine klasik konsol menusunu kullan
    [switch]$Konsol,

    # Yapilandirma dosyasindan kurulum (JSON/TXT/winget export). Menusuz calisir.
    [string]$Yapilandirma,

    # Grafik pencerenin hangi modda acilacagi (verilmezse son kullanilan mod)
    [ValidateSet('Kolay', 'Uzman')]
    [string]$Mod,

    # WinDeck.bat / masaustu kisayolu: pencere acilinca konsol penceresi gizlenir
    [switch]$GizliKonsol
)

$ErrorActionPreference = 'Stop'
$Script:GizliKonsol = [bool]$GizliKonsol
$Script:KonsolGizlendi = $false
$Script:Surum = '1.0'
$Script:Yapimci = 'İskambil Studio'
$Script:VeriKlasoru = if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'WingetYukleyici' } else { Join-Path $HOME '.wingetyukleyici' }
$Script:FavorilerDosyasi = Join-Path $Script:VeriKlasoru 'favoriler.json'
$Script:AyarlarDosyasi = Join-Path $Script:VeriKlasoru 'ayarlar.json'
$Script:KullaniciPaketleriDosyasi = Join-Path $Script:VeriKlasoru 'paketlerim.json'
# Grafik pencere modu: 'Kolay' (sade, herkes icin) veya 'Uzman' (IT personeli icin)
$Script:GuiMod = 'Kolay'
# Script'in kendi yolu (paralel kurulum ve kendini guncelleme icin)
$Script:BetikYolu = $MyInvocation.MyCommand.Path
# Paralel kurulum ve geri yukleme noktasi Windows PowerShell 5.1 ile yapilir
$Script:WinPowerShell = if ($env:SystemRoot) { Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe' } else { 'powershell.exe' }
# Uzman secenekleri (Araclar menusu; ayarlar.json'da saklanir)
$Script:GuiParalel = $false
$Script:GuiGeriYuklemeNoktasi = $false
$Script:GuiYenidenBaslatGerekli = $false
$Script:GuiHemenDurduruldu = $false
# WinUtil tarzi "Install/Upgrade": uygulama zaten kuruluysa atlamak yerine
# guncelleme dener. Bakim menusunden (T) acilip kapatilabilir.
$Script:KuruluysaGuncelle = $true

# ------------------------------------------------------------------
# Oturuma ozel sayaclar (sadece bellekte tutulur)
# ------------------------------------------------------------------
$Script:Ozet = [ordered]@{
    Kuruldu     = 0
    Atlandi     = 0
    Hata        = 0
    Kaldirildi  = 0
    Guncellendi = 0
}

function Write-OturumLog {
    param([string]$Islem, [string]$Detay, [hashtable]$Ek)
    # Kalici gecmis (Islem gecmisi ekrani): satir basina bir JSON kaydi
    try {
        if (-not (Test-Path -LiteralPath $Script:VeriKlasoru)) { [void](New-Item -ItemType Directory -Path $Script:VeriKlasoru -Force) }
        $id = ([string]$Detay -split ' - ')[0] -creplace '^önyüklü:\s*', ''
        $ad = if ($Script:AdSozlugu -and $Script:AdSozlugu.ContainsKey($id)) { [string]$Script:AdSozlugu[$id] } else { '' }
        $alanlar = [ordered]@{ Zaman = (Get-Date).ToString('s'); Islem = $Islem; Detay = $Detay; Ad = $ad }
        if ($Ek) { foreach ($k in $Ek.Keys) { if ($Ek[$k]) { $alanlar[$k] = [string]$Ek[$k] } } }
        $kayit = [pscustomobject]$alanlar | ConvertTo-Json -Compress
        [System.IO.File]::AppendAllText((Join-Path $Script:VeriKlasoru 'gecmis.jsonl'), $kayit + "`n", (New-Object System.Text.UTF8Encoding $false))
    }
    catch { }
}

# ------------------------------------------------------------------
# Uygulama katalogu (kategori -> uygulama listesi)
# ------------------------------------------------------------------
$Script:Kategoriler = [ordered]@{
    'Tarayicilar' = @(
        [pscustomobject]@{ Id = 'Google.Chrome'; Ad = 'Google Chrome' }
        [pscustomobject]@{ Id = 'Mozilla.Firefox'; Ad = 'Mozilla Firefox' }
        [pscustomobject]@{ Id = 'Microsoft.Edge'; Ad = 'Microsoft Edge' }
        [pscustomobject]@{ Id = 'Opera.Opera'; Ad = 'Opera' }
        [pscustomobject]@{ Id = 'Brave.Brave'; Ad = 'Brave' }
        [pscustomobject]@{ Id = 'Vivaldi.Vivaldi'; Ad = 'Vivaldi' }
        [pscustomobject]@{ Id = 'TorProject.TorBrowser'; Ad = 'Tor Browser' }
        [pscustomobject]@{ Id = 'DuckDuckGo.DesktopBrowser'; Ad = 'DuckDuckGo Browser' }
        [pscustomobject]@{ Id = 'Opera.OperaGX'; Ad = 'Opera GX' }
    )
    'Iletisim' = @(
        [pscustomobject]@{ Id = 'Microsoft.Teams'; Ad = 'Microsoft Teams' }
        [pscustomobject]@{ Id = 'Zoom.Zoom'; Ad = 'Zoom' }
        [pscustomobject]@{ Id = 'Discord.Discord'; Ad = 'Discord' }
        [pscustomobject]@{ Id = '9NKSQGP7F2NH'; Ad = 'WhatsApp (Microsoft Store)' }
        [pscustomobject]@{ Id = 'TeamSpeakSystems.TeamSpeakClient'; Ad = 'TeamSpeak Client' }
        [pscustomobject]@{ Id = 'TeamViewer.TeamViewer'; Ad = 'TeamViewer' }
        [pscustomobject]@{ Id = 'AnyDesk.AnyDesk'; Ad = 'AnyDesk' }
        [pscustomobject]@{ Id = 'SlackTechnologies.Slack'; Ad = 'Slack' }
        [pscustomobject]@{ Id = 'Telegram.TelegramDesktop'; Ad = 'Telegram' }
        [pscustomobject]@{ Id = 'OpenWhisperSystems.Signal'; Ad = 'Signal' }
        [pscustomobject]@{ Id = 'Rakuten.Viber'; Ad = 'Viber' }
        [pscustomobject]@{ Id = 'Mozilla.Thunderbird'; Ad = 'Mozilla Thunderbird' }
    )
    'Ofis ve Verimlilik' = @(
        [pscustomobject]@{ Id = 'Microsoft.Office'; Ad = 'Microsoft Office' }
        [pscustomobject]@{ Id = 'Adobe.Acrobat.Reader.64-bit'; Ad = 'Adobe Acrobat Reader' }
        [pscustomobject]@{ Id = 'Evernote.Evernote'; Ad = 'Evernote' }
        [pscustomobject]@{ Id = 'Notepad++.Notepad++'; Ad = 'Notepad++' }
        [pscustomobject]@{ Id = 'SublimeHQ.SublimeText.4'; Ad = 'Sublime Text' }
        [pscustomobject]@{ Id = 'Microsoft.PowerToys'; Ad = 'Microsoft PowerToys' }
        [pscustomobject]@{ Id = 'TheDocumentFoundation.LibreOffice'; Ad = 'LibreOffice' }
        [pscustomobject]@{ Id = 'Notion.Notion'; Ad = 'Notion' }
        [pscustomobject]@{ Id = 'Obsidian.Obsidian'; Ad = 'Obsidian' }
        [pscustomobject]@{ Id = 'Doist.Todoist'; Ad = 'Todoist' }
        [pscustomobject]@{ Id = 'Foxit.FoxitReader'; Ad = 'Foxit PDF Reader' }
        [pscustomobject]@{ Id = 'SumatraPDF.SumatraPDF'; Ad = 'SumatraPDF' }
        [pscustomobject]@{ Id = 'DigitalScholar.Zotero'; Ad = 'Zotero' }
        [pscustomobject]@{ Id = 'Logseq.Logseq'; Ad = 'Logseq' }
        [pscustomobject]@{ Id = 'ONLYOFFICE.DesktopEditors'; Ad = 'ONLYOFFICE Desktop Editors' }
    )
    'Medya' = @(
        [pscustomobject]@{ Id = 'VideoLAN.VLC'; Ad = 'VLC Media Player' }
        [pscustomobject]@{ Id = 'Spotify.Spotify'; Ad = 'Spotify' }
        [pscustomobject]@{ Id = '9PB2MZ1ZMB1S'; Ad = 'iTunes' }
        [pscustomobject]@{ Id = '9PKTQ5699M62'; Ad = 'iCloud' }
        [pscustomobject]@{ Id = 'OBSProject.OBSStudio'; Ad = 'OBS Studio' }
        [pscustomobject]@{ Id = 'HandBrake.HandBrake'; Ad = 'HandBrake' }
        [pscustomobject]@{ Id = 'Audacity.Audacity'; Ad = 'Audacity' }
        [pscustomobject]@{ Id = 'Skillbrains.Lightshot'; Ad = 'Lightshot' }
        [pscustomobject]@{ Id = 'GIMP.GIMP'; Ad = 'GIMP' }
        [pscustomobject]@{ Id = '9WZDNCRFJ27N'; Ad = 'Photoshop Express' }
        [pscustomobject]@{ Id = 'BlenderFoundation.Blender'; Ad = 'Blender' }
        [pscustomobject]@{ Id = 'KDE.Krita'; Ad = 'Krita' }
        [pscustomobject]@{ Id = 'Meltytech.Shotcut'; Ad = 'Shotcut' }
        [pscustomobject]@{ Id = 'AIMP.AIMP'; Ad = 'AIMP' }
        [pscustomobject]@{ Id = 'PeterPawlowski.foobar2000'; Ad = 'foobar2000' }
        [pscustomobject]@{ Id = 'dotPDN.PaintDotNet'; Ad = 'Paint.NET' }
        [pscustomobject]@{ Id = 'IrfanSkiljan.IrfanView'; Ad = 'IrfanView' }
        [pscustomobject]@{ Id = 'Inkscape.Inkscape'; Ad = 'Inkscape' }
        [pscustomobject]@{ Id = 'XBMCFoundation.Kodi'; Ad = 'Kodi' }
        [pscustomobject]@{ Id = 'Gyan.FFmpeg'; Ad = 'FFmpeg' }
        [pscustomobject]@{ Id = 'MPC-BE.MPC-BE'; Ad = 'MPC-BE' }
    )
    'Gelistirici Araclari' = @(
        [pscustomobject]@{ Id = 'Microsoft.VisualStudioCode'; Ad = 'Visual Studio Code' }
        [pscustomobject]@{ Id = 'Python.Python.3.12'; Ad = 'Python 3.12' }
        [pscustomobject]@{ Id = 'Git.Git'; Ad = 'Git' }
        [pscustomobject]@{ Id = 'OpenJS.NodeJS'; Ad = 'Node.js' }
        [pscustomobject]@{ Id = 'PuTTY.PuTTY'; Ad = 'PuTTY' }
        [pscustomobject]@{ Id = 'WinSCP.WinSCP'; Ad = 'WinSCP' }
        [pscustomobject]@{ Id = 'Postman.Postman'; Ad = 'Postman' }
        [pscustomobject]@{ Id = 'Docker.DockerDesktop'; Ad = 'Docker Desktop' }
        [pscustomobject]@{ Id = 'GitHub.GitHubDesktop'; Ad = 'GitHub Desktop' }
        [pscustomobject]@{ Id = 'JetBrains.IntelliJIDEA.Community'; Ad = 'IntelliJ IDEA Community' }
        [pscustomobject]@{ Id = 'Microsoft.DotNet.SDK.8'; Ad = '.NET SDK 8' }
        [pscustomobject]@{ Id = 'Insomnia.Insomnia'; Ad = 'Insomnia' }
        [pscustomobject]@{ Id = 'Anysphere.Cursor'; Ad = 'Cursor' }
        [pscustomobject]@{ Id = 'WinMerge.WinMerge'; Ad = 'WinMerge' }
        [pscustomobject]@{ Id = 'WiresharkFoundation.Wireshark'; Ad = 'Wireshark' }
        [pscustomobject]@{ Id = 'Microsoft.WindowsTerminal'; Ad = 'Windows Terminal' }
        [pscustomobject]@{ Id = 'Microsoft.PowerShell'; Ad = 'PowerShell 7' }
        [pscustomobject]@{ Id = 'Rustlang.Rustup'; Ad = 'Rust (rustup)' }
        [pscustomobject]@{ Id = 'GoLang.Go'; Ad = 'Go' }
        [pscustomobject]@{ Id = 'JetBrains.PyCharm.Community'; Ad = 'PyCharm Community' }
        [pscustomobject]@{ Id = 'Microsoft.WSL'; Ad = 'Windows Subsystem for Linux' }
    )
    'Oyun ve Eglence' = @(
        [pscustomobject]@{ Id = 'Valve.Steam'; Ad = 'Valve Steam' }
        [pscustomobject]@{ Id = 'EpicGames.EpicGamesLauncher'; Ad = 'Epic Games Launcher' }
        [pscustomobject]@{ Id = 'Ubisoft.Connect'; Ad = 'Ubisoft Connect' }
        [pscustomobject]@{ Id = 'ElectronicArts.EADesktop'; Ad = 'EA App' }
        [pscustomobject]@{ Id = 'GOG.Galaxy'; Ad = 'GOG Galaxy' }
        [pscustomobject]@{ Id = 'Playnite.Playnite'; Ad = 'Playnite' }
    )
    'Sistem Araclari' = @(
        [pscustomobject]@{ Id = '7zip.7zip'; Ad = '7-Zip' }
        [pscustomobject]@{ Id = 'RARLab.WinRAR'; Ad = 'WinRAR' }
        [pscustomobject]@{ Id = 'WinDirStat.WinDirStat'; Ad = 'WinDirStat' }
        [pscustomobject]@{ Id = 'voidtools.Everything'; Ad = 'Everything' }
        [pscustomobject]@{ Id = 'CPUID.CPU-Z'; Ad = 'CPU-Z' }
        [pscustomobject]@{ Id = 'Oracle.VirtualBox'; Ad = 'VirtualBox' }
        [pscustomobject]@{ Id = 'Piriform.CCleaner'; Ad = 'CCleaner' }
        [pscustomobject]@{ Id = 'Glarysoft.GlaryUtilities'; Ad = 'Glary Utilities' }
        [pscustomobject]@{ Id = 'JAMSoftware.TreeSize.Free'; Ad = 'TreeSize Free' }
        [pscustomobject]@{ Id = 'Rufus.Rufus'; Ad = 'Rufus' }
        [pscustomobject]@{ Id = 'RevoUninstaller.RevoUninstaller'; Ad = 'Revo Uninstaller' }
        [pscustomobject]@{ Id = 'qBittorrent.qBittorrent'; Ad = 'qBittorrent' }
        [pscustomobject]@{ Id = 'ShareX.ShareX'; Ad = 'ShareX' }
        [pscustomobject]@{ Id = 'BleachBit.BleachBit'; Ad = 'BleachBit' }
        [pscustomobject]@{ Id = 'REALiX.HWiNFO'; Ad = 'HWiNFO' }
        [pscustomobject]@{ Id = 'CrystalDewWorld.CrystalDiskInfo'; Ad = 'CrystalDiskInfo' }
        [pscustomobject]@{ Id = 'CrystalDewWorld.CrystalDiskMark'; Ad = 'CrystalDiskMark' }
        [pscustomobject]@{ Id = 'Balena.Etcher'; Ad = 'balenaEtcher' }
        [pscustomobject]@{ Id = 'Microsoft.Sysinternals.ProcessExplorer'; Ad = 'Process Explorer' }
        [pscustomobject]@{ Id = 'Microsoft.Sysinternals.Autoruns'; Ad = 'Autoruns' }
    )
    'Calisma Zamanlari' = @(
        [pscustomobject]@{ Id = 'Microsoft.VCRedist.2015+.x64'; Ad = 'Visual C++ 2015-2022 (x64)' }
        [pscustomobject]@{ Id = 'Microsoft.VCRedist.2015+.x86'; Ad = 'Visual C++ 2015-2022 (x86)' }
        [pscustomobject]@{ Id = 'Microsoft.VCRedist.2013.x64'; Ad = 'Visual C++ 2013 (x64)' }
        [pscustomobject]@{ Id = 'Microsoft.VCRedist.2012.x64'; Ad = 'Visual C++ 2012 (x64)' }
        [pscustomobject]@{ Id = 'Microsoft.VCRedist.2010.x64'; Ad = 'Visual C++ 2010 (x64)' }
        [pscustomobject]@{ Id = 'Microsoft.DotNet.DesktopRuntime.8'; Ad = '.NET Desktop Runtime 8' }
        [pscustomobject]@{ Id = 'Microsoft.DotNet.DesktopRuntime.9'; Ad = '.NET Desktop Runtime 9' }
        [pscustomobject]@{ Id = 'Microsoft.DotNet.DesktopRuntime.10'; Ad = '.NET Desktop Runtime 10' }
        [pscustomobject]@{ Id = 'Microsoft.DirectX'; Ad = 'DirectX End-User Runtime' }
        [pscustomobject]@{ Id = 'Microsoft.EdgeWebView2Runtime'; Ad = 'Edge WebView2 Runtime' }
        [pscustomobject]@{ Id = 'EclipseAdoptium.Temurin.17.JRE'; Ad = 'Java 17 JRE (Temurin)' }
        [pscustomobject]@{ Id = 'EclipseAdoptium.Temurin.21.JRE'; Ad = 'Java 21 JRE (Temurin)' }
        [pscustomobject]@{ Id = 'EclipseAdoptium.Temurin.21.JDK'; Ad = 'Java 21 JDK (Temurin)' }
    )
    'Guvenlik ve Sifre' = @(
        [pscustomobject]@{ Id = 'KeePassXCTeam.KeePassXC'; Ad = 'KeePassXC' }
        [pscustomobject]@{ Id = 'DominikReichl.KeePass'; Ad = 'KeePass' }
        [pscustomobject]@{ Id = 'Bitwarden.Bitwarden'; Ad = 'Bitwarden' }
        [pscustomobject]@{ Id = 'AgileBits.1Password'; Ad = '1Password' }
        [pscustomobject]@{ Id = 'Proton.ProtonVPN'; Ad = 'Proton VPN' }
        [pscustomobject]@{ Id = 'Proton.ProtonPass'; Ad = 'Proton Pass' }
        [pscustomobject]@{ Id = 'Cloudflare.Warp'; Ad = 'Cloudflare WARP' }
        [pscustomobject]@{ Id = 'Tailscale.Tailscale'; Ad = 'Tailscale' }
        [pscustomobject]@{ Id = 'WireGuard.WireGuard'; Ad = 'WireGuard' }
        [pscustomobject]@{ Id = 'Malwarebytes.Malwarebytes'; Ad = 'Malwarebytes' }
        [pscustomobject]@{ Id = 'Cryptomator.Cryptomator'; Ad = 'Cryptomator' }
    )
    'Bulut ve Senkronizasyon' = @(
        [pscustomobject]@{ Id = 'Dropbox.Dropbox'; Ad = 'Dropbox' }
        [pscustomobject]@{ Id = 'Google.GoogleDrive'; Ad = 'Google Drive' }
        [pscustomobject]@{ Id = 'Microsoft.OneDrive'; Ad = 'Microsoft OneDrive' }
        [pscustomobject]@{ Id = 'pCloudAG.pCloudDrive'; Ad = 'pCloud Drive' }
        [pscustomobject]@{ Id = 'Nextcloud.NextcloudDesktop'; Ad = 'Nextcloud Desktop' }
        [pscustomobject]@{ Id = 'Syncthing.Syncthing'; Ad = 'Syncthing' }
    )
}

$Script:Paketler = [ordered]@{
    'Ofis'            = @{ Ad = 'Ofis Paketi'; Uygulamalar = @('Microsoft.Office', 'Microsoft.Teams', 'Microsoft.Edge', 'Adobe.Acrobat.Reader.64-bit', 'Microsoft.PowerToys') }
    'Oyuncu'          = @{ Ad = 'Oyuncu Paketi'; Uygulamalar = @('Valve.Steam', 'Discord.Discord', 'EpicGames.EpicGamesLauncher', 'Playnite.Playnite', 'OBSProject.OBSStudio') }
    'Gelistirici'     = @{ Ad = 'Geliştirici Paketi'; Uygulamalar = @('Microsoft.VisualStudioCode', 'Git.Git', 'Python.Python.3.12', 'OpenJS.NodeJS', 'PuTTY.PuTTY') }
    'IcerikUreticisi' = @{ Ad = 'İçerik Üreticisi Paketi'; Uygulamalar = @('OBSProject.OBSStudio', 'Audacity.Audacity', 'HandBrake.HandBrake', 'Skillbrains.Lightshot', 'GIMP.GIMP') }
    'Temel'           = @{ Ad = 'Temel Paket'; Uygulamalar = @('Google.Chrome', 'VideoLAN.VLC', '7zip.7zip', 'Notepad++.Notepad++', 'Microsoft.PowerToys') }
}

# Tum katalogdan id -> ad sozlugu (arama/gosterim icin)
$Script:AdSozlugu = @{}
foreach ($kat in $Script:Kategoriler.Values) {
    foreach ($app in $kat) { $Script:AdSozlugu[$app.Id] = $app.Ad }
}

$Script:UygulamaAciklamalari = @{
    'Google.Chrome' = 'İnternet tarayıcısı'; 'Mozilla.Firefox' = 'Gizliliğe önem veren tarayıcı'; 'Microsoft.Edge' = 'Windows''un tarayıcısı'
    'Opera.Opera' = 'Ücretsiz VPN''li tarayıcı'; 'Brave.Brave' = 'Reklam engelleyen tarayıcı'; 'Vivaldi.Vivaldi' = 'Çok ayarlanabilir tarayıcı'
    'TorProject.TorBrowser' = 'İz bırakmadan gezinme'; 'DuckDuckGo.DesktopBrowser' = 'Takip engelleyen tarayıcı'; 'Opera.OperaGX' = 'Oyuncular için tarayıcı'
    'Zen-Team.Zen-Browser' = 'Sade, Firefox tabanlı tarayıcı'
    'Microsoft.Teams' = 'Görüntülü toplantı ve sohbet'; 'Zoom.Zoom' = 'Görüntülü toplantı'; 'Discord.Discord' = 'Sesli ve yazılı sohbet (oyuncular)'
    '9NKSQGP7F2NH' = 'Bilgisayardan WhatsApp'; 'TeamSpeakSystems.TeamSpeakClient' = 'Oyun içi sesli sohbet'; 'TeamViewer.TeamViewer' = 'Uzaktan bilgisayara bağlanma'
    'AnyDesk.AnyDesk' = 'Uzaktan bilgisayara bağlanma'; 'SlackTechnologies.Slack' = 'İş yeri mesajlaşması'; 'Telegram.TelegramDesktop' = 'Mesajlaşma'
    'OpenWhisperSystems.Signal' = 'Şifreli mesajlaşma'; 'Rakuten.Viber' = 'Mesajlaşma ve arama'; 'Mozilla.Thunderbird' = 'E-posta programı'
    'Microsoft.Office' = 'Word, Excel, PowerPoint'; 'Adobe.Acrobat.Reader.64-bit' = 'PDF açma ve okuma'; 'Evernote.Evernote' = 'Not alma'
    'Notepad++.Notepad++' = 'Gelişmiş not defteri'; 'SublimeHQ.SublimeText.4' = 'Hızlı metin/kod düzenleyici'; 'Microsoft.PowerToys' = 'Windows için ek araçlar'
    'TheDocumentFoundation.LibreOffice' = 'Ücretsiz ofis programı'; 'Notion.Notion' = 'Not, görev ve proje takibi'; 'Obsidian.Obsidian' = 'Bağlantılı notlar'
    'Doist.Todoist' = 'Yapılacaklar listesi'; 'Foxit.FoxitReader' = 'PDF okuma'; 'SumatraPDF.SumatraPDF' = 'Hafif PDF okuyucu'
    'DigitalScholar.Zotero' = 'Kaynakça ve makale düzenleme'; 'Logseq.Logseq' = 'Günlük ve notlar'; 'ONLYOFFICE.DesktopEditors' = 'Ücretsiz ofis programı'
    'VideoLAN.VLC' = 'Her videoyu açan oynatıcı'; 'Spotify.Spotify' = 'Müzik dinleme'; '9PB2MZ1ZMB1S' = 'Apple müzik ve iPhone yedekleme'
    '9PKTQ5699M62' = 'Apple iCloud fotoğraf ve dosyalar'; 'OBSProject.OBSStudio' = 'Ekran kaydı ve canlı yayın'; 'HandBrake.HandBrake' = 'Video dönüştürme/küçültme'
    'Audacity.Audacity' = 'Ses kaydı ve düzenleme'; 'Skillbrains.Lightshot' = 'Hızlı ekran görüntüsü'; 'GIMP.GIMP' = 'Ücretsiz fotoğraf düzenleme'
    '9WZDNCRFJ27N' = 'Basit fotoğraf düzenleme'; 'BlenderFoundation.Blender' = '3B modelleme ve animasyon'; 'KDE.Krita' = 'Dijital çizim'
    'Meltytech.Shotcut' = 'Ücretsiz video düzenleme'; 'AIMP.AIMP' = 'Müzik çalar'; 'PeterPawlowski.foobar2000' = 'Hafif müzik çalar'
    'dotPDN.PaintDotNet' = 'Kolay resim düzenleme'; 'IrfanSkiljan.IrfanView' = 'Hızlı resim görüntüleyici'; 'Inkscape.Inkscape' = 'Vektör çizim (logo, afiş)'
    'XBMCFoundation.Kodi' = 'Medya merkezi (TV için)'; 'Gyan.FFmpeg' = 'Komut satırı video/ses aracı'; 'MPC-BE.MPC-BE' = 'Hafif video oynatıcı'
    'Microsoft.VisualStudioCode' = 'Kod düzenleyici'; 'Python.Python.3.12' = 'Python programlama dili'; 'Git.Git' = 'Kod sürüm takibi'
    'OpenJS.NodeJS' = 'JavaScript çalıştırma ortamı'; 'PuTTY.PuTTY' = 'SSH ile sunucuya bağlanma'; 'WinSCP.WinSCP' = 'Sunucuya dosya aktarma'
    'Postman.Postman' = 'API deneme aracı'; 'Docker.DockerDesktop' = 'Konteyner çalıştırma'; 'GitHub.GitHubDesktop' = 'GitHub için görsel Git'
    'JetBrains.IntelliJIDEA.Community' = 'Java geliştirme ortamı'; 'Microsoft.DotNet.SDK.8' = '.NET ile program geliştirme'; 'Insomnia.Insomnia' = 'API deneme aracı'
    'Anysphere.Cursor' = 'Yapay zekalı kod düzenleyici'; 'WinMerge.WinMerge' = 'Dosya ve klasör karşılaştırma'; 'WiresharkFoundation.Wireshark' = 'Ağ trafiği inceleme'
    'Microsoft.WindowsTerminal' = 'Modern komut satırı'; 'Microsoft.PowerShell' = 'Yeni PowerShell sürümü'; 'Rustlang.Rustup' = 'Rust programlama dili'
    'GoLang.Go' = 'Go programlama dili'; 'JetBrains.PyCharm.Community' = 'Python geliştirme ortamı'; 'Microsoft.WSL' = 'Windows içinde Linux'
    'Valve.Steam' = 'Oyun mağazası ve kütüphanesi'; 'EpicGames.EpicGamesLauncher' = 'Oyun mağazası (ücretsiz oyunlar)'; 'Ubisoft.Connect' = 'Ubisoft oyunları'
    'ElectronicArts.EADesktop' = 'EA oyunları (FIFA vb.)'; 'GOG.Galaxy' = 'DRM''siz oyun mağazası'; 'Playnite.Playnite' = 'Tüm oyunlar tek kütüphanede'
    '7zip.7zip' = 'ZIP/RAR açma ve sıkıştırma'; 'RARLab.WinRAR' = 'RAR/ZIP açma ve sıkıştırma'; 'WinDirStat.WinDirStat' = 'Diskte yer kaplayanları gösterir'
    'voidtools.Everything' = 'Dosyaları anında bulur'; 'CPUID.CPU-Z' = 'İşlemci ve donanım bilgisi'; 'Oracle.VirtualBox' = 'Sanal bilgisayar'
    'Piriform.CCleaner' = 'Gereksiz dosya temizliği'; 'Glarysoft.GlaryUtilities' = 'Sistem bakım araçları'; 'JAMSoftware.TreeSize.Free' = 'Klasör boyutlarını gösterir'
    'Rufus.Rufus' = 'Önyüklenebilir USB hazırlama'; 'RevoUninstaller.RevoUninstaller' = 'Programı izleriyle kaldırma'; 'qBittorrent.qBittorrent' = 'Torrent indirme'
    'ShareX.ShareX' = 'Ekran görüntüsü ve kayıt'; 'BleachBit.BleachBit' = 'Gizlilik ve disk temizliği'; 'REALiX.HWiNFO' = 'Donanım ve sıcaklık bilgisi'
    'CrystalDewWorld.CrystalDiskInfo' = 'Disk sağlığını gösterir'; 'CrystalDewWorld.CrystalDiskMark' = 'Disk hız testi'; 'Balena.Etcher' = 'USB''ye imaj yazma'
    'Microsoft.Sysinternals.ProcessExplorer' = 'Gelişmiş görev yöneticisi'; 'Microsoft.Sysinternals.Autoruns' = 'Açılışta çalışanları yönetir'
    'Microsoft.VCRedist.2015+.x64' = 'Oyun/programlar için gerekli bileşen'; 'Microsoft.VCRedist.2015+.x86' = 'Oyun/programlar için gerekli bileşen'
    'Microsoft.VCRedist.2013.x64' = 'Eski programlar için bileşen'; 'Microsoft.VCRedist.2012.x64' = 'Eski programlar için bileşen'; 'Microsoft.VCRedist.2010.x64' = 'Eski programlar için bileşen'
    'Microsoft.DotNet.DesktopRuntime.8' = 'Programların çalışması için gerekli'; 'Microsoft.DotNet.DesktopRuntime.9' = 'Programların çalışması için gerekli'
    'Microsoft.DotNet.DesktopRuntime.10' = 'Programların çalışması için gerekli'; 'Microsoft.DirectX' = 'Eski oyunlar için gerekli'
    'Microsoft.EdgeWebView2Runtime' = 'Bazı programlar için gerekli'; 'EclipseAdoptium.Temurin.17.JRE' = 'Java programları (Minecraft vb.)'
    'EclipseAdoptium.Temurin.21.JRE' = 'Java programları (Minecraft vb.)'; 'EclipseAdoptium.Temurin.21.JDK' = 'Java ile program geliştirme'
    'KeePassXCTeam.KeePassXC' = 'Şifre kasası (çevrimdışı)'; 'DominikReichl.KeePass' = 'Şifre kasası (çevrimdışı)'; 'Bitwarden.Bitwarden' = 'Ücretsiz şifre yöneticisi'
    'AgileBits.1Password' = 'Şifre yöneticisi'; 'Proton.ProtonVPN' = 'Ücretsiz VPN'; 'Proton.ProtonPass' = 'Şifre yöneticisi'
    'Cloudflare.Warp' = 'Daha hızlı/güvenli internet (1.1.1.1)'; 'Tailscale.Tailscale' = 'Cihazlarınızı özel ağda birleştirir'; 'WireGuard.WireGuard' = 'VPN bağlantısı'
    'Malwarebytes.Malwarebytes' = 'Zararlı yazılım tarayıcı'; 'Cryptomator.Cryptomator' = 'Bulut dosyalarını şifreler'; 'Dropbox.Dropbox' = 'Bulut depolama'
    'Google.GoogleDrive' = 'Google bulut depolama'; 'Microsoft.OneDrive' = 'Microsoft bulut depolama'; 'pCloudAG.pCloudDrive' = 'Bulut depolama'
    'Nextcloud.NextcloudDesktop' = 'Kendi bulutunuz için eşitleme'; 'Syncthing.Syncthing' = 'Cihazlar arası dosya eşitleme'
    'Anthropic.Claude' = 'Yapay zeka asistanı'; 'Ollama.Ollama' = 'Yapay zekayı bilgisayarda çalıştırma'; 'ElementLabs.LMStudio' = 'Yerel yapay zeka (görsel)'
    'Jan.Jan' = 'Yerel yapay zeka sohbeti'
}

# ------------------------------------------------------------------
# Dis katalog dosyasi (katalog.json): script'in yaninda bu dosya varsa,
# icindeki kategorilere/uygulamalara otomatik olarak dahili listeye
# eklenir veya uzerine yazilir. Boylece yeni cikan uygulamalari veya
# yeni kategorileri eklemek icin script kodunu degistirmek GEREKMEZ -
# sadece bu JSON dosyasini duzenlemek yeterlidir. Dosya formati:
#   {
#     "Kategoriler": {
#       "Mevcut Kategori Adi": [ { "Id": "Yayinci.Uygulama", "Ad": "Gorunen Ad" } ],
#       "Yeni Kategori Adi":   [ { "Id": "Yayinci.Uygulama2", "Ad": "Baska Uygulama" } ]
#     }
#   }
# - Mevcut bir kategori adi verilirse, oradaki uygulamalar dahili
#   listeye EKLENIR (ayni Id zaten varsa tekrar eklenmez).
# - Yeni bir kategori adi verilirse, YENI bir kategori olarak eklenir.
# NOT: Uygulama versiyonlari burada tutulmaz - winget kurulum sirasinda
# her zaman otomatik olarak en guncel surumu indirir, bu dosyada
# versiyon bilgisi belirtmeye gerek yoktur.
# ------------------------------------------------------------------
# ------------------------------------------------------------------
# Kolay modda "Ne ise yarar" sutunu icin kisa Turkce aciklamalar
# ------------------------------------------------------------------
function Import-DisKatalog {
    $kokKlasor = if ($PSScriptRoot) { $PSScriptRoot } else { Get-Location }
    $dosyaYolu = Join-Path $kokKlasor 'katalog.json'
    if (-not (Test-Path $dosyaYolu)) { return }

    try {
        $disVeri = Get-Content $dosyaYolu -Raw -Encoding UTF8 | ConvertFrom-Json
        if (-not $disVeri.Kategoriler) { return }

        $eklenenSayisi = 0
        $yeniKategoriSayisi = 0
        foreach ($katAdi in $disVeri.Kategoriler.PSObject.Properties.Name) {
            $yeniUygulamalar = @($disVeri.Kategoriler.$katAdi | ForEach-Object {
                    # Istege bagli "Aciklama" alani: listede "Ne ise yarar" sutununda gorunur
                    if ($_.Aciklama -and $_.Id) { $Script:UygulamaAciklamalari[[string]$_.Id] = [string]$_.Aciklama }
                    [pscustomobject]@{ Id = $_.Id; Ad = $_.Ad }
                })
            if ($Script:Kategoriler.Contains($katAdi)) {
                $mevcutIdler = @($Script:Kategoriler[$katAdi] | ForEach-Object { $_.Id })
                $eklenecekler = @($yeniUygulamalar | Where-Object { $mevcutIdler -notcontains $_.Id })
                if ($eklenecekler.Count -gt 0) {
                    $Script:Kategoriler[$katAdi] = @($Script:Kategoriler[$katAdi]) + $eklenecekler
                    $eklenenSayisi += $eklenecekler.Count
                }
            }
            else {
                $Script:Kategoriler[$katAdi] = $yeniUygulamalar
                $yeniKategoriSayisi++
                $eklenenSayisi += $yeniUygulamalar.Count
            }
        }

        if ($eklenenSayisi -gt 0) {
            # AdSozlugu'nu yeni eklenenleri de kapsayacak sekilde yeniden olustur
            $Script:AdSozlugu = @{}
            foreach ($kat in $Script:Kategoriler.Values) {
                foreach ($app in $kat) { $Script:AdSozlugu[$app.Id] = $app.Ad }
            }
            Write-Host "[i] katalog.json yuklendi: $eklenenSayisi uygulama, $yeniKategoriSayisi yeni kategori eklendi." -ForegroundColor DarkGray
        }
    }
    catch {
        Write-Host "[UYARI] katalog.json okunamadi, dahili liste kullanilacak: $($_.Exception.Message)" -ForegroundColor Yellow
    }
}
Import-DisKatalog

# ------------------------------------------------------------------
# Ortam tespiti
# ------------------------------------------------------------------

# Grafik pencere (System.Windows.Forms) yoksa metin moduna dusulur
# (orn. uzak/Server Core oturumlari).
function Test-GuiModu {
    if ($MetinModu) { return 'Metin' }
    if (-not [Environment]::UserInteractive) { return 'Metin' }
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        Add-Type -AssemblyName System.Drawing -ErrorAction Stop
        return 'Forms'
    }
    catch {
        # Forms yuklenemedi, metin moduna dus
    }
    return 'Metin'
}
$Script:GuiModu = Test-GuiModu

# ------------------------------------------------------------------
# System.Windows.Forms tabanli, koyu temali, sutunlu (Ad/Id/Versiyon)
# ve filtrelenebilir secim penceresi (tek ya da coklu secim).
# ------------------------------------------------------------------
function Show-CokluSecimFormu {
    param(
        [Parameter(Mandatory)][object[]]$Ogeler,
        [string]$Baslik = 'Uygulama Secin',
        [switch]$TekSecim,
        # Ana eylem butonunun metni (orn. 'Kur', 'Kaldir', 'Ekle', 'Sec').
        # Varsayilan, TekSecim durumuna gore otomatik secilir.
        [string]$EylemMetni,
        # Listenin uzerindeki aciklama etiketi. Bos birakilirsa TekSecim
        # durumuna gore varsayilan (kurulum baglaminda) bir metin kullanilir.
        [string]$EtiketMetni
    )
    if (-not $EylemMetni) { $EylemMetni = if ($TekSecim) { 'Sec' } else { 'Kur' } }
    if (-not $EtiketMetni) {
        $EtiketMetni = if ($TekSecim) { 'Kurmak istediginiz uygulamayi secin:' } else { 'Kurmak istediklerinizi isaretleyin (Ctrl/Shift ile de secebilirsiniz):' }
    }

    $tema = Initialize-GuiTema
    $C = [System.Drawing.Color]
    $cZemin = (Get-Renk 16 18 24)
    $cYuzey = (Get-Renk 23 26 34)
    $cYuzey2 = (Get-Renk 31 35 46)
    $cKenar = (Get-Renk 50 56 73)
    $cYazi = (Get-Renk 234 236 242)
    $cSoluk = (Get-Renk 142 150 170)
    $cVurgu = (Get-Renk 82 145 255)
    $cSecim = (Get-Renk 42 52 78)

    $versiyonVarMi = [bool]($Ogeler | Where-Object { $_.Versiyon })

    $form = New-Object System.Windows.Forms.Form
    $form.Text = $Baslik
    $form.Size = New-Object System.Drawing.Size(680, 580)
    $form.StartPosition = 'CenterScreen'
    $form.Topmost = $true
    $form.FormBorderStyle = 'Sizable'
    $form.MinimumSize = New-Object System.Drawing.Size(480, 380)
    $form.BackColor = $cZemin
    $form.ForeColor = $cYazi
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $form.Padding = New-Object System.Windows.Forms.Padding(20, 16, 20, 0)
    if ($tema) { [WyTema]::PencereyeUygula($form) }

    # --- Ust: aciklama + arama kutusu ---
    $ust = New-Object System.Windows.Forms.Panel
    $ust.Dock = 'Top'
    $ust.Height = 92
    $ust.BackColor = $cZemin
    $etiket = New-Object System.Windows.Forms.Label
    $etiket.Text = $EtiketMetni
    $etiket.Location = New-Object System.Drawing.Point(0, 0)
    $etiket.AutoSize = $true
    $etiket.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 11.5)
    $etiket.ForeColor = $cYazi
    $ust.Controls.Add($etiket)
    $sayiEtiket = New-Object System.Windows.Forms.Label
    $sayiEtiket.Location = New-Object System.Drawing.Point(0, 26)
    $sayiEtiket.AutoSize = $true
    $sayiEtiket.ForeColor = $cSoluk
    $sayiEtiket.Font = New-Object System.Drawing.Font('Segoe UI', 9)
    $ust.Controls.Add($sayiEtiket)

    if ($tema) {
        $aramaKap = New-Object WyPanel
        $aramaKap.Dolgu = $cYuzey2
        $aramaKap.Cerceve = $cKenar
        $aramaKap.OdakCerceve = $cVurgu
        $aramaKap.Yaricap = 8
    }
    else {
        $aramaKap = New-Object System.Windows.Forms.Panel
        $aramaKap.BackColor = $cYuzey2
    }
    $aramaKap.Location = New-Object System.Drawing.Point(0, 50)
    $aramaKap.Size = New-Object System.Drawing.Size(600, 36)
    $aramaKap.Anchor = 'Top,Left,Right'
    $filtreKutusu = New-Object System.Windows.Forms.TextBox
    $filtreKutusu.BorderStyle = 'None'
    $filtreKutusu.BackColor = $cYuzey2
    $filtreKutusu.ForeColor = $cYazi
    $filtreKutusu.Font = New-Object System.Drawing.Font('Segoe UI', 10.5)
    $filtreKutusu.Location = New-Object System.Drawing.Point(34, 8)
    $filtreKutusu.Size = New-Object System.Drawing.Size(556, 22)
    $filtreKutusu.Anchor = 'Top,Left,Right'
    $filtreIpucu = New-Object System.Windows.Forms.Label
    $filtreIpucu.Text = 'Listede ara...'
    $filtreIpucu.ForeColor = $cSoluk
    $filtreIpucu.BackColor = $cYuzey2
    $filtreIpucu.Font = $filtreKutusu.Font
    $filtreIpucu.Location = New-Object System.Drawing.Point(33, 8)
    $filtreIpucu.AutoSize = $true
    $filtreIpucu.Add_Click({ $filtreKutusu.Focus() })
    $buyutec = New-Object System.Windows.Forms.Label
    $buyutec.Text = [string][char]0x2315
    $buyutec.Font = New-Object System.Drawing.Font('Segoe UI Symbol', 12)
    $buyutec.ForeColor = $cSoluk
    $buyutec.BackColor = $cYuzey2
    $buyutec.Location = New-Object System.Drawing.Point(10, 5)
    $buyutec.AutoSize = $true
    $aramaKap.Controls.Add($filtreIpucu)
    $aramaKap.Controls.Add($filtreKutusu)
    $aramaKap.Controls.Add($buyutec)
    $filtreIpucu.BringToFront()
    $ust.Controls.Add($aramaKap)
    $ust.Add_Resize({ $aramaKap.Width = $ust.ClientSize.Width })

    # --- Liste (ozel cizim, ana pencereyle ayni gorunum) ---
    $liste = if ($tema) { New-Object WyListe } else { New-Object System.Windows.Forms.ListView }
    $liste.Dock = 'Fill'
    $liste.View = 'Details'
    $liste.FullRowSelect = $true
    $liste.HideSelection = $false
    $liste.MultiSelect = $false
    $liste.CheckBoxes = (-not $TekSecim)
    $liste.BackColor = $cYuzey
    $liste.ForeColor = $cYazi
    $liste.BorderStyle = 'None'
    $liste.OwnerDraw = $true
    $liste.HeaderStyle = 'Nonclickable'
    [void]$liste.Columns.Add('Ad', 300)
    [void]$liste.Columns.Add('Kimlik', 200)
    if ($versiyonVarMi) { [void]$liste.Columns.Add('Sürüm', 100) }
    try {
        $il = New-Object System.Windows.Forms.ImageList
        $il.ImageSize = New-Object System.Drawing.Size(1, 36)
        $liste.SmallImageList = $il
        $ozellik = [System.Windows.Forms.Control].GetProperty('DoubleBuffered', [System.Reflection.BindingFlags]'NonPublic,Instance')
        $ozellik.SetValue($liste, $true, $null)
    }
    catch { }
    $cz = @{
        Zemin = New-Object System.Drawing.SolidBrush($cYuzey)
        Alt = New-Object System.Drawing.SolidBrush((Get-Renk 27 30 40))
        Secim = New-Object System.Drawing.SolidBrush($cSecim)
        Vurgu = New-Object System.Drawing.SolidBrush($cVurgu)
        Baslik = New-Object System.Drawing.SolidBrush($cZemin)
        Kenar = New-Object System.Drawing.Pen($cKenar, 1)
        Kutu = New-Object System.Drawing.Pen((Get-Renk 95 104 128), 1.5)
        Tik = New-Object System.Drawing.Pen($C::White, 2)
        Font = New-Object System.Drawing.Font('Segoe UI', 10.5)
        FontKucuk = New-Object System.Drawing.Font('Segoe UI', 9.5)
        FontBaslik = New-Object System.Drawing.Font('Segoe UI Semibold', 8.5)
        TF = [System.Windows.Forms.TextFormatFlags]'Left, VerticalCenter, EndEllipsis, NoPrefix'
        Yazi = $cYazi; Soluk = $cSoluk; Tek = [bool]$TekSecim
    }
    $liste.Add_DrawColumnHeader({
            param($s, $ea)
            $g = $ea.Graphics
            $g.FillRectangle($cz.Baslik, $ea.Bounds)
            $k = New-Object System.Drawing.Rectangle(($ea.Bounds.X + 12), $ea.Bounds.Y, [Math]::Max($ea.Bounds.Width - 12, 1), $ea.Bounds.Height)
            [System.Windows.Forms.TextRenderer]::DrawText($g, $ea.Header.Text.ToUpperInvariant(), $cz.FontBaslik, $k, $cz.Soluk, $cz.TF)
            $g.DrawLine($cz.Kenar, $ea.Bounds.X, ($ea.Bounds.Bottom - 1), $ea.Bounds.Right, ($ea.Bounds.Bottom - 1))
        })
    $liste.Add_DrawItem({ param($s, $ea) })
    $liste.Add_DrawSubItem({
            param($s, $ea)
            try {
                $g = $ea.Graphics
                $b = $ea.Bounds
                if ($ea.ColumnIndex -eq 0) { $b = New-Object System.Drawing.Rectangle(0, $b.Y, $s.Columns[0].Width, $b.Height) }
                $sec = $ea.Item.Selected
                $z = if ($sec) { $cz.Secim } elseif (($ea.ItemIndex % 2) -eq 1) { $cz.Alt } else { $cz.Zemin }
                $g.FillRectangle($z, $b)
                if ($ea.ColumnIndex -eq 0) {
                    $x = $b.X + 12
                    if (-not $cz.Tek) {
                        $g.SmoothingMode = 'AntiAlias'
                        $ky = $b.Y + [int](($b.Height - 18) / 2)
                        $yol = New-GuiYuvarlakYol $x $ky 18 18 4
                        if ($ea.Item.Checked) {
                            $g.FillPath($cz.Vurgu, $yol)
                            $g.DrawLines($cz.Tik, [System.Drawing.Point[]]@(
                                    (New-Object System.Drawing.Point(($x + 4), ($ky + 9))),
                                    (New-Object System.Drawing.Point(($x + 8), ($ky + 13))),
                                    (New-Object System.Drawing.Point(($x + 14), ($ky + 5)))))
                        }
                        else { $g.DrawPath($cz.Kutu, $yol) }
                        $yol.Dispose()
                        $g.SmoothingMode = 'Default'
                        $x += 30
                    }
                    elseif ($sec) { $g.FillRectangle($cz.Vurgu, $b.X, ($b.Y + 6), 3, ($b.Height - 12)) }
                    $k = New-Object System.Drawing.Rectangle($x, $b.Y, [Math]::Max($b.Right - $x, 1), $b.Height)
                    [System.Windows.Forms.TextRenderer]::DrawText($g, $ea.SubItem.Text, $cz.Font, $k, $cz.Yazi, $cz.TF)
                }
                else {
                    $k = New-Object System.Drawing.Rectangle(($b.X + 12), $b.Y, [Math]::Max($b.Width - 12, 1), $b.Height)
                    [System.Windows.Forms.TextRenderer]::DrawText($g, $ea.SubItem.Text, $cz.FontKucuk, $k, $cz.Soluk, $cz.TF)
                }
            }
            catch { $s.OwnerDraw = $false }
        })
    # Satirin herhangi bir yerine tiklamak isareti degistirir
    if (-not $TekSecim) {
        $liste.Add_MouseDown({
                param($s, $ea)
                if ($ea.Button -ne 'Left' -or $ea.Clicks -ne 1) { return }
                $v = $s.HitTest($ea.X, $ea.Y)
                if ($v.Item -and $v.Location -ne [System.Windows.Forms.ListViewHitTestLocations]::StateImage) { $v.Item.Checked = -not $v.Item.Checked }
            })
        $liste.Add_ItemChecked({
                param($s, $ea)
                $s.Invalidate($ea.Item.Bounds)
                $sayiEtiket.Text = "$($s.CheckedItems.Count) / $($Ogeler.Count) işaretli"
            })
    }
    $liste.Add_Resize({
            $w = $liste.Width - [System.Windows.Forms.SystemInformation]::VerticalScrollBarWidth
            if ($liste.Columns.Count -eq 3) { $liste.Columns[0].Width = [int]($w * 0.48); $liste.Columns[1].Width = [int]($w * 0.32); $liste.Columns[2].Width = $w - $liste.Columns[0].Width - $liste.Columns[1].Width - 4 }
            else { $liste.Columns[0].Width = [int]($w * 0.58); $liste.Columns[1].Width = $w - $liste.Columns[0].Width - 4 }
        })

    function Update-ListeIcerigi {
        param([string]$FiltreMetni)
        $liste.BeginUpdate()
        $liste.Items.Clear()
        for ($i = 0; $i -lt $Ogeler.Count; $i++) {
            $oge = $Ogeler[$i]
            if ($FiltreMetni -and $oge.Ad -notlike "*$FiltreMetni*" -and $oge.Id -notlike "*$FiltreMetni*") { continue }
            $satir = New-Object System.Windows.Forms.ListViewItem([string]$oge.Ad)
            $satir.SubItems.Add([string]$oge.Id) | Out-Null
            if ($versiyonVarMi) { $satir.SubItems.Add("$($oge.Versiyon)") | Out-Null }
            $satir.Tag = $i
            [void]$liste.Items.Add($satir)
        }
        $liste.EndUpdate()
        $sayiEtiket.Text = if ($TekSecim) { "$($liste.Items.Count) seçenek" } else { "$($liste.CheckedItems.Count) / $($Ogeler.Count) işaretli" }
    }
    Update-ListeIcerigi -FiltreMetni ''

    $filtreKutusu.Add_TextChanged({
            $filtreIpucu.Visible = [string]::IsNullOrEmpty($filtreKutusu.Text)
            Update-ListeIcerigi -FiltreMetni $filtreKutusu.Text
        })
    if ($tema) {
        $filtreKutusu.Add_GotFocus({ $aramaKap.Odakli = $true; $aramaKap.Invalidate() })
        $filtreKutusu.Add_LostFocus({ $aramaKap.Odakli = $false; $aramaKap.Invalidate() })
    }

    # Listenin cevresinde ince cerceve
    $listeKap = New-Object System.Windows.Forms.Panel
    $listeKap.Dock = 'Fill'
    $listeKap.BackColor = $cKenar
    $listeKap.Padding = New-Object System.Windows.Forms.Padding(1)
    $listeKap.Controls.Add($liste)

    # --- Alt: dugmeler ---
    $altPanel = New-Object System.Windows.Forms.Panel
    $altPanel.Height = 70
    $altPanel.Dock = 'Bottom'
    $altPanel.BackColor = $cZemin
    $altPanel.Padding = New-Object System.Windows.Forms.Padding(0, 16, 0, 18)

    $okButon = New-GuiButon $EylemMetni 0 0 130 $cVurgu 36
    $okButon.Dock = 'Right'
    $okButon.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $bosluk = New-Object System.Windows.Forms.Panel
    $bosluk.Dock = 'Right'
    $bosluk.Width = 10
    $bosluk.BackColor = $cZemin
    $iptalButon = New-GuiButon 'İptal' 0 0 110 $cYuzey2 36 -Ikincil
    $iptalButon.Dock = 'Right'
    $iptalButon.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $altPanel.Controls.Add($iptalButon)
    $altPanel.Controls.Add($bosluk)
    $altPanel.Controls.Add($okButon)
    if (-not $TekSecim) {
        $tumuButon = New-GuiButon 'Tümünü işaretle' 0 0 150 $cYuzey2 36 -Ikincil
        $tumuButon.Dock = 'Left'
        $tumuButon.Add_Click({
                $hepsi = ($liste.CheckedItems.Count -lt $liste.Items.Count)
                foreach ($it in $liste.Items) { $it.Checked = $hepsi }
                $tumuButon.Text = if ($hepsi) { 'İşaretleri kaldır' } else { 'Tümünü işaretle' }
            })
        $altPanel.Controls.Add($tumuButon)
    }
    $form.AcceptButton = $okButon
    $form.CancelButton = $iptalButon

    $form.Controls.Add($listeKap)
    $form.Controls.Add($altPanel)
    $form.Controls.Add($ust)

    if ($TekSecim) {
        $liste.Add_MouseDoubleClick({ $form.DialogResult = [System.Windows.Forms.DialogResult]::OK; $form.Close() })
        if ($liste.Items.Count -gt 0) { $liste.Items[0].Selected = $true }
    }

    # ONEMLI: Secim sonuclari $form.Dispose() CAGRILMADAN ONCE okunmali.
    # Dispose() sonrasi $liste.CheckedItems her zaman BOS doner.
    $sahip = if ($tema) { [WyMesaj]::Sahip } else { $null }
    if ($sahip -and -not $sahip.IsDisposed -and $sahip.Visible) {
        $form.StartPosition = 'CenterParent'
        $sonuc = $form.ShowDialog($sahip)
    }
    else { $sonuc = $form.ShowDialog() }

    $donenDeger = @()
    if ($sonuc -eq [System.Windows.Forms.DialogResult]::OK) {
        if ($TekSecim) {
            if ($liste.SelectedItems.Count -gt 0) { $donenDeger = @($Ogeler[$liste.SelectedItems[0].Tag]) }
        }
        else {
            $donenDeger = @($liste.CheckedItems | ForEach-Object { $Ogeler[$_.Tag] })
        }
    }

    $form.Dispose()
    foreach ($v in $cz.Values) { if ($v -is [System.IDisposable]) { $v.Dispose() } }
    return $donenDeger
}

# winget.exe komut yolunu belirle (batch surumundeki ayni fallback mantigi)
function Get-WingetYolu {
    $cmd = Get-Command winget.exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    if ($env:LOCALAPPDATA) {
        $alt = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
        if (Test-Path $alt) { return $alt }
    }
    return $null
}

# ------------------------------------------------------------------
# Yardimci: renkli baslik
# ------------------------------------------------------------------
function Write-Banner {
    Write-Host ('═' * 100) -ForegroundColor Cyan
    Write-Host '  WINDECK UYGULAMA YUKLEYICI' -ForegroundColor Cyan -NoNewline
    Write-Host "  -  v$Script:Surum (PowerShell)" -ForegroundColor White
    Write-Host '  Iskambil Studio tarafindan gelistirilmistir' -ForegroundColor DarkGray
    Write-Host ('═' * 100) -ForegroundColor Cyan
}

function Write-Bolum($Baslik) {
    Write-Host ''
    Write-Host $Baslik -ForegroundColor Magenta
    Write-Host ('─' * 100) -ForegroundColor Cyan
}

# ------------------------------------------------------------------
# Internet baglantisi kontrolu
# ------------------------------------------------------------------
function Test-InternetBaglantisi {
    # ICMP (ping) yerine dogrudan TCP 443 baglantisi test ediyoruz: bircok
    # kurumsal/guvenlik duvarli agda ICMP engellenir ama internet calisir -
    # ICMP kullanmak yanlis pozitif "internet yok" sonucuna ve gereksiz
    # gecikmeye yol acar. Winget'in ihtiyaci HTTPS oldugu icin bu test
    # gercege daha yakin ve cok daha hizli (2 saniye/host timeout).
    foreach ($hedef in 'www.msftconnecttest.com', 'www.google.com') {
        try {
            $istemci = [System.Net.Sockets.TcpClient]::new()
            $baglanma = $istemci.BeginConnect($hedef, 443, $null, $null)
            $basarili = $baglanma.AsyncWaitHandle.WaitOne(2000)
            if ($basarili -and $istemci.Connected) {
                $istemci.Close()
                return $true
            }
            $istemci.Close()
        }
        catch {
            # Bu hedef basarisiz oldu, siradaki hedefi dene
        }
    }
    return $false
}

# ------------------------------------------------------------------
# Disk alani kontrolu
# ------------------------------------------------------------------
function Test-DiskAlani {
    try {
        $surucuHarfi = $env:SystemDrive.Substring(0, 1)
        $surucu = Get-PSDrive -Name $surucuHarfi -ErrorAction Stop
        $bosGB = [math]::Round($surucu.Free / 1GB, 1)
        if ($bosGB -lt 3) {
            Write-Host ('═' * 100) -ForegroundColor Yellow
            Write-Host "  [UYARI] Sistem surucusunde yaklasik $bosGB GB bos alan var." -ForegroundColor Yellow
            Write-Host '  Buyuk uygulamalar icin bu yetersiz olabilir, dikkatli olun.' -ForegroundColor Yellow
            Write-Host ('═' * 100) -ForegroundColor Yellow
            Read-Host "Devam etmek icin Enter'a basin" | Out-Null
        }
    }
    catch {
        # Disk bilgisi alinamazsa sessizce devam et, bu kritik bir ozellik degil
    }
}

# ------------------------------------------------------------------
# Resmi Microsoft.WinGet.Client modulu var mi (varsa zenginlestirilmis
# arama/kurulum icin kullanilir, yoksa dogrudan winget.exe CLI'a dusulur)
# ------------------------------------------------------------------
function Test-WingetModulu {
    return [bool](Get-Module -ListAvailable -Name Microsoft.WinGet.Client -ErrorAction SilentlyContinue)
}

# ------------------------------------------------------------------
# "winget search / list" tablosunu satir satir hucrelere ayirir. Uzun ad
# kisaltilinca sutunlar arasinda TEK bosluk kaldigi icin, sutunlar baslik
# satirindaki konumlara gore kesilir. Konum tutmazsa (genis karakterli
# adlar) iki bosluga gore bolunur. Her satir icin bir hucre dizisi doner.
# ------------------------------------------------------------------
function ConvertFrom-WingetTablo {
    param([string[]]$Satirlar)
    $sonuc = New-Object System.Collections.Generic.List[object]
    $konumlar = @()
    $ayracGeldi = $false
    $baslik = ''
    foreach ($ham in $Satirlar) {
        $satir = [string]$ham
        $cr = $satir.LastIndexOf("`r")
        if ($cr -ge 0) { $satir = $satir.Substring($cr + 1) }
        if ($satir -match '^-+$') {
            $konumlar = @([regex]::Matches($baslik, '\S+') | ForEach-Object { $_.Index })
            $ayracGeldi = $true
            continue
        }
        $baslik = $satir
        if (-not $ayracGeldi -or [string]::IsNullOrWhiteSpace($satir)) { continue }
        $uyumlu = ($konumlar.Count -ge 3 -and $satir.Length -gt $konumlar[2])
        if ($uyumlu) { $uyumlu = ($satir[$konumlar[1] - 1] -eq ' ' -and $satir[$konumlar[2] - 1] -eq ' ') }
        if ($uyumlu) {
            $hucreler = @(for ($n = 0; $n -lt $konumlar.Count; $n++) {
                    $bas = $konumlar[$n]
                    $son = if ($n + 1 -lt $konumlar.Count) { [Math]::Min($konumlar[$n + 1], $satir.Length) } else { $satir.Length }
                    if ($bas -ge $satir.Length) { '' } else { $satir.Substring($bas, $son - $bas).Trim() }
                })
        }
        else { $hucreler = @($satir.Trim() -split '\s{2,}') }
        if ($hucreler.Count -ge 2) { $sonuc.Add([string[]]$hucreler) }
    }
    return , $sonuc
}

# ------------------------------------------------------------------
# Arama: once resmi Microsoft.WinGet.Client modulunu dener (varsa
# yapilandirilmis nesneler doner - versiyon bilgisi dahil, metin
# ayristirmaya gerek kalmaz). Modul yoksa veya hata verirse dogrudan
# winget.exe CLI ciktisini ayristirmaya duser (Ad/Id/Versiyon).
# ------------------------------------------------------------------
function Search-WingetUygulama {
    param([Parameter(Mandatory)][string]$Sorgu)

    if (Test-WingetModulu) {
        try {
            Import-Module Microsoft.WinGet.Client -ErrorAction Stop
            $bulunanlar = Find-WinGetPackage -Query $Sorgu -ErrorAction Stop
            return @($bulunanlar | ForEach-Object {
                    [pscustomobject]@{ Ad = $_.Name; Id = $_.Id; Versiyon = $_.Version; Kaynak = $_.Source }
                })
        }
        catch {
            Write-Host "[i] Microsoft.WinGet.Client modulu kullanilamadi, CLI'a dusuluyor." -ForegroundColor DarkGray
            # CLI fallback asagida devam eder
        }
    }

    $wingetYolu = Get-WingetYolu
    $ciktiSatirlari = Invoke-WingetCikti -WingetYolu $wingetYolu -Argumanlar @('search', $Sorgu, '--accept-source-agreements')

    $sonuclar = New-Object System.Collections.Generic.List[object]
    foreach ($h in (ConvertFrom-WingetTablo -Satirlar $ciktiSatirlari)) {
        # Kisaltilmis kimlikle kurulum yapilamaz
        if (-not $h[1] -or $h[1].EndsWith([string][char]0x2026)) { continue }
        $versiyon = if ($h.Count -ge 3) { $h[2] } else { $null }
        if ($versiyon -cmatch '^(winget|msstore)$') { $versiyon = $null }
        # Son sutun kaynaktir (winget / msstore)
        $kaynak = if ($h[$h.Count - 1] -cmatch '(?:^|\s)(winget|msstore)$') { $Matches[1] } else { $null }
        $sonuclar.Add([pscustomobject]@{ Ad = $h[0]; Id = $h[1]; Versiyon = $versiyon; Kaynak = $kaynak })
    }
    # NOT: @($sonuclar) KULLANILMAZ - List[object]'i @() ile sarmak bazi
    # PowerShell surumlerinde "Argument types do not match" hatasi verir
    # (bkz. Save-Favoriler'deki ayni sorun). [array] donusumu guvenlidir.
    return [array]$sonuclar
}

function Get-KuruluUygulamalar {
    $wingetYolu = Get-WingetYolu

    # Invoke-WingetCikti ciktiyi UTF-8 okur (5.1'in Turkce kod sayfasi sorunu yok)
    # ve grafik pencere acikken pencereyi dondurmaz.
    $ciktiSatirlari = Invoke-WingetCikti -WingetYolu $wingetYolu -Argumanlar @('list', '--accept-source-agreements')

    $sonuclar = New-Object System.Collections.Generic.List[object]
    $gorulen = @{}
    foreach ($h in (ConvertFrom-WingetTablo -Satirlar $ciktiSatirlari)) {
        $id = $h[1]
        if (-not $id -or $gorulen.ContainsKey($id)) { continue }
        $gorulen[$id] = $true
        $versiyon = if ($h.Count -ge 3 -and $h[2]) { $h[2] } else { $null }
        # "ARP\..." (klasik Programlar ve Ozellikler kaydi) veya
        # "MSIX\..." ile baslayan ID'ler gercek bir winget kaynagi
        # tarafindan yonetilmez - bunlarin kaldirilmasi winget'in
        # kendi bilinen bir sinirlamasi yuzunden guvenilir olmayabilir
        # (orn. "0x800401f5 : Application not found" hatasi).
        $yerelSistem = $id -match '^(ARP|MSIX)\\'
        $sonuclar.Add([pscustomobject]@{ Ad = $h[0]; Id = $id; Versiyon = $versiyon; YerelSistem = $yerelSistem })
    }

    # "winget list" tablosu, yonlendirilmis ciktida sutunlari kisaltabilir (uzun
    # kimlikler "..." ile kesilir) ve bu yuzden bazi kurulu uygulamalar eslesmez.
    # "winget export" ise kimlikleri JSON olarak tam verir; eksikleri buradan tamamlariz.
    $gecici = Join-Path ([System.IO.Path]::GetTempPath()) ("wy_export_{0}.json" -f ([guid]::NewGuid().ToString('N')))
    try {
        [void](Invoke-WingetCikti -WingetYolu $wingetYolu -Argumanlar @('export', '-o', $gecici, '--include-versions', '--accept-source-agreements'))
        if (Test-Path -LiteralPath $gecici) {
            $json = Get-Content -LiteralPath $gecici -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($kaynak in @($json.Sources)) {
                foreach ($paket in @($kaynak.Packages)) {
                    $id = [string]$paket.PackageIdentifier
                    if (-not $id -or $gorulen.ContainsKey($id)) { continue }
                    $gorulen[$id] = $true
                    $ver = if ($paket.Version) { [string]$paket.Version } else { $null }
                    $ad = if ($Script:AdSozlugu.ContainsKey($id)) { $Script:AdSozlugu[$id] } else { $id }
                    $sonuclar.Add([pscustomobject]@{ Ad = $ad; Id = $id; Versiyon = $ver; YerelSistem = $false })
                }
            }
        }
    }
    catch { }
    finally { if (Test-Path -LiteralPath $gecici) { Remove-Item -LiteralPath $gecici -Force -ErrorAction SilentlyContinue } }

    # [array] donusumu kullanilir - @() ile List[object] sarmak bazi
    # PowerShell surumlerinde hataya yol acar (bkz. Save-Favoriler notu).
    return [array]$sonuclar
}

# ------------------------------------------------------------------
# Guncellemesi olan uygulamalar ("winget upgrade" ciktisi).
# Sutunlar bazen TEK boslukla ayrildigi icin (orn. "1.0.110 1.0.111")
# satirlar "iki bosluga gore bol" yerine baslik satirindaki sutun
# KONUMLARINA gore kesilir. Ikinci tablo ("explicit targeting") da okunur.
# Kesilmis kimlikler ("…" ile biten) -TamIdler icindeki tam kimlikle tamamlanir.
# Doner: Id -> [pscustomobject]@{ Id; Ad; Mevcut; Yeni }
# ------------------------------------------------------------------
function ConvertFrom-WingetUpgradeCiktisi {
    param([string[]]$Satirlar, [string[]]$TamIdler = @())
    $sonuc = [ordered]@{}
    $konumlar = $null
    for ($i = 0; $i -lt $Satirlar.Count; $i++) {
        $satir = [string]$Satirlar[$i]
        # Ilerleme animasyonu artiklari: son \r sonrasini al
        $cr = $satir.LastIndexOf("`r")
        if ($cr -ge 0) { $satir = $satir.Substring($cr + 1) }
        if ($satir -match '^-{10,}\s*$') { continue }
        $sonraki = if ($i + 1 -lt $Satirlar.Count) { [string]$Satirlar[$i + 1] } else { '' }
        if ($sonraki -match '^-{10,}\s*$') {
            # Baslik satiri: her kelimenin baslangic konumu bir sutun baslangicidir
            $konumlar = @([regex]::Matches($satir, '\S+') | ForEach-Object { $_.Index })
            if ($konumlar.Count -lt 4) { $konumlar = $null }
            continue
        }
        if (-not $konumlar -or [string]::IsNullOrWhiteSpace($satir)) { continue }
        if ($satir.Length -le $konumlar[3]) { $konumlar = $null; continue }   # tablo bitti (ozet satiri)

        $hucre = {
            param($n)
            $bas = $konumlar[$n]
            $son = if ($n + 1 -lt $konumlar.Count) { [Math]::Min($konumlar[$n + 1], $satir.Length) } else { $satir.Length }
            if ($bas -ge $satir.Length) { return '' }
            return $satir.Substring($bas, $son - $bas).Trim()
        }
        $ad = & $hucre 0
        $id = & $hucre 1
        $mevcut = & $hucre 2
        $yeni = & $hucre 3
        if (-not $id -or -not $yeni) { continue }
        if ($id.EndsWith([string][char]0x2026) -or $id.EndsWith('...')) {
            $onEk = $id.TrimEnd([char]0x2026, '.')
            $tam = @($TamIdler | Where-Object { $_ -and $_.StartsWith($onEk, [System.StringComparison]::OrdinalIgnoreCase) })
            if ($tam.Count -eq 1) { $id = $tam[0] } else { continue }
        }
        if ($id -cnotmatch '^[A-Za-z0-9][A-Za-z0-9._+\-]*$') { continue }
        $sonuc[$id] = [pscustomobject]@{ Id = $id; Ad = $ad; Mevcut = $mevcut; Yeni = $yeni }
    }
    return $sonuc
}

function Get-GuncellemeListesi {
    param([string[]]$TamIdler = @())
    $wingetYolu = Get-WingetYolu
    $satirlar = @(Invoke-WingetCikti -WingetYolu $wingetYolu -Argumanlar @('upgrade', '--accept-source-agreements'))
    return (ConvertFrom-WingetUpgradeCiktisi -Satirlar $satirlar -TamIdler $TamIdler)
}

# Kayit defterindeki "Programlar ve Ozellikler" adlari: winget'in tanimadigi veya
# elle kurulmus uygulamalari yakalamak icin (yalnizca ipucu, kesin kimlik eslesmesi degil)
function ConvertTo-GuiAnahtar {
    param([string]$Metin)
    if (-not $Metin) { return '' }
    # -creplace: Turkce kulturde -replace 'i' harfini de silebiliyordu
    return ($Metin.ToLowerInvariant() -creplace '[^a-z0-9]', '')
}

function Get-KayitDefteriAnahtarlari {
    $yollar = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    $liste = New-Object System.Collections.Generic.List[string]
    # Ayrica uygulama simgesi yollari (DisplayIcon): listedeki logolar icin
    $Script:GuiKayitSimgeleri = @{}
    $Script:GuiSimgeler = @{}   # tarama yenilendi: simgeler yeniden aranir
    try {
        foreach ($k in @(Get-ItemProperty -Path $yollar -ErrorAction SilentlyContinue)) {
            if ($k.DisplayName) {
                $a = ConvertTo-GuiAnahtar $k.DisplayName
                if ($a) {
                    $liste.Add($a)
                    if ($k.DisplayIcon -and -not $Script:GuiKayitSimgeleri.ContainsKey($a)) { $Script:GuiKayitSimgeleri[$a] = [string]$k.DisplayIcon }
                }
            }
        }
    }
    catch { }
    return $liste.ToArray()
}

# --- Uygulama simgeleri ---------------------------------------------
# Kurulu uygulamanin kendi simgesi (kayit defterindeki DisplayIcon), yoksa $null.
# Sonuc onbellege alinir; bulunamayanlar icin $false saklanir.
$Script:GuiSimgeler = @{}
$Script:GuiKayitSimgeleri = @{}

function Get-GuiSimge {
    param([string]$Id, [string]$Ad)
    if ($Script:GuiSimgeler.ContainsKey($Id)) {
        $s = $Script:GuiSimgeler[$Id]
        if ($s) { return $s } else { return $null }
    }
    $sonuc = $false
    try {
        $a = ConvertTo-GuiAnahtar ($Ad -creplace '^★\s*', '' -creplace '\s*\(Microsoft Store\)$', '')
        $yol = $null
        if ($a.Length -ge 4) {
            if ($Script:GuiKayitSimgeleri.ContainsKey($a)) { $yol = $Script:GuiKayitSimgeleri[$a] }
            else {
                foreach ($k in $Script:GuiKayitSimgeleri.Keys) { if ($k.StartsWith($a)) { $yol = $Script:GuiKayitSimgeleri[$k]; break } }
            }
        }
        if ($yol) {
            # "C:\...\app.exe,0" veya tirnakli yol -> dosya yolu
            $dosya = ($yol -creplace ',\s*-?\d+\s*$', '').Trim().Trim('"')
            if ($dosya -and (Test-Path -LiteralPath $dosya -PathType Leaf)) {
                $ikon = if ($dosya -match '\.ico$') { New-Object System.Drawing.Icon($dosya, 32, 32) } else { [System.Drawing.Icon]::ExtractAssociatedIcon($dosya) }
                if ($ikon) {
                    $bmp = New-Object System.Drawing.Bitmap(32, 32)
                    $g = [System.Drawing.Graphics]::FromImage($bmp)
                    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                    $g.DrawImage($ikon.ToBitmap(), 0, 0, 32, 32)
                    $g.Dispose(); $ikon.Dispose()
                    $sonuc = $bmp
                }
            }
        }
    }
    catch { $sonuc = $false }
    # Kurulu degilse ya da simgesi yoksa: internetten logo (indirildiyse diskten)
    if (-not $sonuc) {
        $web = $null
        try { $web = Get-GuiWebLogo -Id $Id } catch { }
        if ($web) { $sonuc = $web }
    }
    $Script:GuiSimgeler[$Id] = $sonuc
    if ($sonuc) { return $sonuc } else { return $null }
}

# Uygulamalarin web siteleri (logolari buradan alinir; winget show Homepage'den derlendi)
$Script:UygulamaSiteleri = @{
    'Google.Chrome' = 'https://chromeenterprise.google/'
    'Mozilla.Firefox' = 'https://www.mozilla.org/firefox/'
    'Microsoft.Edge' = 'https://www.microsoft.com/en-us/edge'
    'Opera.Opera' = 'https://www.opera.com/browsers/opera'
    'Brave.Brave' = 'https://brave.com/download'
    'Vivaldi.Vivaldi' = 'https://vivaldi.com/desktop/'
    'TorProject.TorBrowser' = 'https://www.torproject.org/'
    'DuckDuckGo.DesktopBrowser' = 'https://duckduckgo.com/windows'
    'Opera.OperaGX' = 'https://www.opera.com/gx'
    'Microsoft.Teams' = 'https://teams.live.com/'
    'Zoom.Zoom' = 'https://zoom.us/'
    'Discord.Discord' = 'https://discord.com/download'
    '9NKSQGP7F2NH' = 'https://www.whatsapp.com/'
    'TeamSpeakSystems.TeamSpeakClient' = 'https://www.teamspeak.com/en/'
    'TeamViewer.TeamViewer' = 'https://www.teamviewer.com/en/download/windows/'
    'AnyDesk.AnyDesk' = 'https://anydesk.com/'
    'SlackTechnologies.Slack' = 'https://slack.com/'
    'Telegram.TelegramDesktop' = 'https://desktop.telegram.org/'
    'OpenWhisperSystems.Signal' = 'https://www.signal.org/'
    'Rakuten.Viber' = 'https://www.viber.com/'
    'Mozilla.Thunderbird' = 'https://www.thunderbird.net/'
    'Microsoft.Office' = 'https://www.office.com/'
    'Adobe.Acrobat.Reader.64-bit' = 'https://www.adobe.com/acrobat/'
    'Evernote.Evernote' = 'https://evernote.com/download'
    'Notepad++.Notepad++' = 'https://notepad-plus-plus.org/'
    'SublimeHQ.SublimeText.4' = 'https://www.sublimetext.com/'
    'Microsoft.PowerToys' = 'https://learn.microsoft.com/windows/powertoys/'
    'TheDocumentFoundation.LibreOffice' = 'https://www.libreoffice.org/'
    'Notion.Notion' = 'https://www.notion.com/'
    'Obsidian.Obsidian' = 'https://obsidian.md/'
    'Doist.Todoist' = 'https://todoist.com/'
    'Foxit.FoxitReader' = 'https://www.foxitsoftware.com/pdf-reader/'
    'SumatraPDF.SumatraPDF' = 'https://www.sumatrapdfreader.org/'
    'DigitalScholar.Zotero' = 'https://www.zotero.org/'
    'Logseq.Logseq' = 'https://logseq.com/'
    'ONLYOFFICE.DesktopEditors' = 'https://www.onlyoffice.com/en/desktop.aspx'
    'VideoLAN.VLC' = 'https://www.videolan.org/vlc/'
    'Spotify.Spotify' = 'https://www.spotify.com/download/windows/'
    '9PB2MZ1ZMB1S' = 'https://www.apple.com/itunes/'
    '9PKTQ5699M62' = 'https://support.apple.com/HT204301'
    'OBSProject.OBSStudio' = 'https://obsproject.com/'
    'HandBrake.HandBrake' = 'https://handbrake.fr/'
    'Audacity.Audacity' = 'https://www.audacityteam.org/'
    'Skillbrains.Lightshot' = 'https://app.prntscr.com/en'
    'GIMP.GIMP' = 'https://www.gimp.org/downloads/'
    '9WZDNCRFJ27N' = 'https://www.adobe.com/express/photos'
    'BlenderFoundation.Blender' = 'https://www.blender.org/'
    'KDE.Krita' = 'https://krita.org/'
    'Meltytech.Shotcut' = 'https://shotcut.org/'
    'AIMP.AIMP' = 'https://www.aimp.ru'
    'PeterPawlowski.foobar2000' = 'https://www.foobar2000.org/'
    'dotPDN.PaintDotNet' = 'https://getpaint.net/'
    'IrfanSkiljan.IrfanView' = 'https://www.irfanview.com/'
    'Inkscape.Inkscape' = 'https://inkscape.org/release/'
    'XBMCFoundation.Kodi' = 'https://kodi.tv/download/windows/'
    'Gyan.FFmpeg' = 'https://www.gyan.dev/ffmpeg/builds/'
    'MPC-BE.MPC-BE' = 'https://sourceforge.net/projects/mpcbe'
    'Microsoft.VisualStudioCode' = 'https://code.visualstudio.com/'
    'Python.Python.3.12' = 'https://www.python.org/'
    'Git.Git' = 'https://gitforwindows.org/'
    'OpenJS.NodeJS' = 'https://nodejs.org/'
    'PuTTY.PuTTY' = 'https://www.chiark.greenend.org.uk/~sgtatham/putty/'
    'WinSCP.WinSCP' = 'https://winscp.net/'
    'Postman.Postman' = 'https://www.postman.com/downloads/'
    'Docker.DockerDesktop' = 'https://www.docker.com/products/docker-desktop'
    'GitHub.GitHubDesktop' = 'https://github.com/apps/desktop'
    'JetBrains.IntelliJIDEA.Community' = 'https://www.jetbrains.com/idea'
    'Microsoft.DotNet.SDK.8' = 'https://dotnet.microsoft.com'
    'Insomnia.Insomnia' = 'https://insomnia.rest/'
    'Anysphere.Cursor' = 'https://www.cursor.com/'
    'WinMerge.WinMerge' = 'https://winmerge.org/'
    'WiresharkFoundation.Wireshark' = 'https://www.wireshark.org/'
    'Microsoft.WindowsTerminal' = 'https://docs.microsoft.com/windows/terminal'
    'Microsoft.PowerShell' = 'https://microsoft.com/PowerShell'
    'Rustlang.Rustup' = 'https://rust-lang.github.io/rustup/'
    'GoLang.Go' = 'https://go.dev/dl/'
    'JetBrains.PyCharm.Community' = 'https://www.jetbrains.com/pycharm/'
    'Microsoft.WSL' = 'https://learn.microsoft.com/windows/wsl/'
    'Valve.Steam' = 'https://store.steampowered.com/about/'
    'EpicGames.EpicGamesLauncher' = 'https://epicgames.com/download'
    'Ubisoft.Connect' = 'https://ubisoftconnect.com/'
    'ElectronicArts.EADesktop' = 'https://www.ea.com/ea-app'
    'GOG.Galaxy' = 'https://www.gog.com/galaxy'
    'Playnite.Playnite' = 'https://playnite.link/'
    '7zip.7zip' = 'https://7-zip.org/download.html'
    'RARLab.WinRAR' = 'https://www.win-rar.com/'
    'WinDirStat.WinDirStat' = 'https://windirstat.net/'
    'voidtools.Everything' = 'https://www.voidtools.com/'
    'CPUID.CPU-Z' = 'https://www.cpuid.com/softwares/cpu-z.html'
    'Oracle.VirtualBox' = 'https://www.virtualbox.org/'
    'Piriform.CCleaner' = 'https://www.ccleaner.com/ccleaner'
    'Glarysoft.GlaryUtilities' = 'https://www.glarysoft.com/'
    'JAMSoftware.TreeSize.Free' = 'https://www.jam-software.com/treesize_free'
    'Rufus.Rufus' = 'https://rufus.ie/'
    'RevoUninstaller.RevoUninstaller' = 'https://www.revouninstaller.com/products/revo-uninstaller-free/'
    'qBittorrent.qBittorrent' = 'https://www.qbittorrent.org/'
    'ShareX.ShareX' = 'https://getsharex.com/'
    'BleachBit.BleachBit' = 'https://www.bleachbit.org/'
    'REALiX.HWiNFO' = 'https://www.hwinfo.com/download/'
    'CrystalDewWorld.CrystalDiskInfo' = 'https://crystalmark.info/en/software/crystaldiskinfo/'
    'CrystalDewWorld.CrystalDiskMark' = 'https://crystalmark.info/en/software/crystaldiskmark/'
    'Balena.Etcher' = 'https://etcher.balena.io/'
    'Microsoft.Sysinternals.ProcessExplorer' = 'https://learn.microsoft.com/en-us/sysinternals/downloads/process-explorer'
    'Microsoft.Sysinternals.Autoruns' = 'https://learn.microsoft.com/en-us/sysinternals/downloads/autoruns'
    'Microsoft.VCRedist.2015+.x64' = 'https://learn.microsoft.com/tr-tr/cpp/windows/latest-supported-vc-redist'
    'Microsoft.VCRedist.2015+.x86' = 'https://learn.microsoft.com/cpp/windows/latest-supported-vc-redist'
    'Microsoft.VCRedist.2013.x64' = 'https://support.microsoft.com/en-us/help/4032938/update-for-visual-c-2013-redistributable-package'
    'Microsoft.VCRedist.2012.x64' = 'https://www.microsoft.com/en-us/'
    'Microsoft.VCRedist.2010.x64' = 'https://www.microsoft.com/download/details.aspx?id=26999'
    'Microsoft.DotNet.DesktopRuntime.8' = 'https://dotnet.microsoft.com'
    'Microsoft.DotNet.DesktopRuntime.9' = 'https://dotnet.microsoft.com'
    'Microsoft.DotNet.DesktopRuntime.10' = 'https://dotnet.microsoft.com'
    'Microsoft.DirectX' = 'https://www.microsoft.com/en-gb/download/details.aspx?id=35'
    'Microsoft.EdgeWebView2Runtime' = 'https://developer.microsoft.com/microsoft-edge/webview2/'
    'EclipseAdoptium.Temurin.17.JRE' = 'https://adoptium.net/'
    'EclipseAdoptium.Temurin.21.JRE' = 'https://adoptium.net/'
    'EclipseAdoptium.Temurin.21.JDK' = 'https://adoptium.net/'
    'KeePassXCTeam.KeePassXC' = 'https://keepassxc.org/'
    'DominikReichl.KeePass' = 'https://keepass.info/'
    'Bitwarden.Bitwarden' = 'https://bitwarden.com/'
    'AgileBits.1Password' = 'https://1password.com/downloads/windows'
    'Proton.ProtonVPN' = 'https://protonvpn.com/'
    'Proton.ProtonPass' = 'https://proton.me/pass'
    'Cloudflare.Warp' = 'https://one.one.one.one/'
    'Tailscale.Tailscale' = 'https://tailscale.com/download'
    'WireGuard.WireGuard' = 'https://www.wireguard.com/install/'
    'Malwarebytes.Malwarebytes' = 'https://www.malwarebytes.com/mwb-download'
    'Cryptomator.Cryptomator' = 'https://cryptomator.org/'
    'Dropbox.Dropbox' = 'https://www.dropbox.com/'
    'Google.GoogleDrive' = 'https://drive.google.com/'
    'Microsoft.OneDrive' = 'https://www.microsoft.com/microsoft-365/onedrive/download'
    'pCloudAG.pCloudDrive' = 'https://www.pcloud.com/download-free-online-cloud-file-storage.html'
    'Nextcloud.NextcloudDesktop' = 'https://nextcloud.com/'
    'Syncthing.Syncthing' = 'https://syncthing.net/'
    'Zen-Team.Zen-Browser' = 'https://zen-browser.app/'
    'Anthropic.Claude' = 'https://claude.ai/'
    'Ollama.Ollama' = 'https://ollama.com/'
    'ElementLabs.LMStudio' = 'https://lmstudio.ai/'
    'Jan.Jan' = 'https://jan.ai/'
}
# --- Internetten uygulama logolari ------------------------------------
# Kurulu olmayan (ya da simgesi bulunamayan) uygulamalarin logosu, uygulamanin
# web sitesinin simgesinden alinir: once Google'in simge servisi (64 px), o yoksa
# DuckDuckGo. Indirilenler VeriKlasoru\simgeler altinda saklanir, bir daha indirilmez.
# Indirme arka planda (Task) yapilir; pencere zamanlayicisi bitenleri toplar.
$Script:GuiLogoKuyrugu = New-Object System.Collections.Generic.Queue[string]
$Script:GuiLogoBekleyen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
$Script:GuiLogoIsler = New-Object System.Collections.Generic.List[object]
$Script:GuiLogoIstemci = $null
$Script:GuiLogoAcik = $true

function Get-GuiLogoKlasoru { return (Join-Path $Script:VeriKlasoru 'simgeler') }
function Get-GuiLogoDosyaAdi {
    param([string]$Id)
    return ([regex]::Replace($Id, '[^A-Za-z0-9._-]', '_'))
}

# Uygulamanin web sitesi: dahili liste, yoksa winget show onbellegi
function Get-GuiUygulamaSitesi {
    param([string]$Id)
    if ($Script:UygulamaSiteleri.ContainsKey($Id)) { return [string]$Script:UygulamaSiteleri[$Id] }
    if ($Script:GuiBilgiOnbellek -and $Script:GuiBilgiOnbellek.ContainsKey($Id)) {
        $h = $Script:GuiBilgiOnbellek[$Id]
        if ($h['Homepage']) { return [string]$h['Homepage'] }
        if ($h['Publisher Url']) { return [string]$h['Publisher Url'] }
    }
    return ''
}

# 32x32 bitmap'e yuksek kaliteyle olcekler
# Koyu logolar (or. Spotify, GitHub) koyu zeminde kaybolmasin diye acik bir
# yuvarlak zemin uzerine cizilir.
function ConvertTo-GuiSimgeBitmap {
    param([System.Drawing.Image]$Resim)
    $ham = New-Object System.Drawing.Bitmap(32, 32)
    $g = [System.Drawing.Graphics]::FromImage($ham)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.DrawImage($Resim, 0, 0, 32, 32)
    $g.Dispose()
    # Opak piksellerin ortalama parlakligi
    $top = 0.0; $n = 0
    for ($y = 0; $y -lt 32; $y += 2) {
        for ($x = 0; $x -lt 32; $x += 2) {
            $p = $ham.GetPixel($x, $y)
            if ($p.A -gt 128) { $top += (0.299 * $p.R + 0.587 * $p.G + 0.114 * $p.B); $n++ }
        }
    }
    if ($n -eq 0 -or ($top / $n) -ge 70) { return $ham }
    $bmp = New-Object System.Drawing.Bitmap(32, 32)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $yol = New-GuiYuvarlakYol 0 0 31 31 8
    $f = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(232, 235, 242))
    $g.FillPath($f, $yol); $f.Dispose(); $yol.Dispose()
    $g.DrawImage($ham, 4, 4, 24, 24)
    $g.Dispose(); $ham.Dispose()
    return $bmp
}

# Diskteki logo (varsa) ya da indirme kuyruguna ekler; hemen $null doner
function Get-GuiWebLogo {
    param([string]$Id)
    if (-not $Script:GuiLogoAcik -or -not $Id) { return $null }
    $ad = Get-GuiLogoDosyaAdi $Id
    $klasor = Get-GuiLogoKlasoru
    $png = Join-Path $klasor "$ad.png"
    if (Test-Path -LiteralPath $png) {
        try {
            # Dosyayi kilitlememek icin bellege okunur
            $ms = New-Object System.IO.MemoryStream(, [System.IO.File]::ReadAllBytes($png))
            $im = [System.Drawing.Image]::FromStream($ms)
            $bmp = ConvertTo-GuiSimgeBitmap $im
            $im.Dispose(); $ms.Dispose()
            return $bmp
        }
        catch { return $null }
    }
    # Daha once bulunamadiysa 14 gun tekrar denenmez
    $yok = Join-Path $klasor "$ad.yok"
    if ((Test-Path -LiteralPath $yok) -and ((Get-Item -LiteralPath $yok).LastWriteTime -gt (Get-Date).AddDays(-14))) { return $null }
    $site = Get-GuiUygulamaSitesi -Id $Id
    if ($site -and -not $Script:GuiLogoBekleyen.Contains($Id)) {
        [void]$Script:GuiLogoBekleyen.Add($Id)
        $Script:GuiLogoKuyrugu.Enqueue($Id)
    }
    return $null
}

function Start-GuiLogoIsi {
    param([string]$Id, [int]$Asama)
    $site = Get-GuiUygulamaSitesi -Id $Id
    if (-not $site) { return $false }
    if ($Asama -eq 0) {
        $url = 'https://t2.gstatic.com/faviconV2?client=SOCIAL&type=FAVICON&fallback_opts=TYPE,SIZE,URL&size=64&url=' + [uri]::EscapeDataString($site)
    }
    else {
        try { $alan = ([uri]$site).Host } catch { return $false }
        if (-not $alan) { return $false }
        $url = "https://icons.duckduckgo.com/ip3/$alan.ico"
    }
    $is = $Script:GuiLogoIstemci.GetByteArrayAsync($url)
    $Script:GuiLogoIsler.Add([pscustomobject]@{ Id = $Id; Asama = $Asama; Is = $is })
    return $true
}

# Zamanlayicidan cagrilir: biten indirmeleri kaydeder, kuyruktan yenilerini baslatir.
# Bir logo geldiyse $true doner (liste yeniden cizilir).
function Step-GuiLogoIndirme {
    if (-not $Script:GuiLogoAcik) { return $false }
    if ($Script:GuiLogoIsler.Count -eq 0 -and $Script:GuiLogoKuyrugu.Count -eq 0) { return $false }
    if (-not $Script:GuiLogoIstemci) {
        try {
            Add-Type -AssemblyName System.Net.Http
            [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
            $Script:GuiLogoIstemci = New-Object System.Net.Http.HttpClient
            $Script:GuiLogoIstemci.Timeout = [TimeSpan]::FromSeconds(12)
            $Script:GuiLogoIstemci.DefaultRequestHeaders.UserAgent.ParseAdd('Mozilla/5.0 (Windows NT 10.0; Win64; x64)')
        }
        catch { $Script:GuiLogoAcik = $false; return $false }
    }
    $degisti = $false
    $klasor = Get-GuiLogoKlasoru
    foreach ($is in @($Script:GuiLogoIsler.ToArray())) {
        if (-not $is.Is.IsCompleted) { continue }
        [void]$Script:GuiLogoIsler.Remove($is)
        $ad = Get-GuiLogoDosyaAdi $is.Id
        $tamam = $false
        if ($is.Is.Status -eq [System.Threading.Tasks.TaskStatus]::RanToCompletion) {
            try {
                $bayt = $is.Is.Result
                $ms = New-Object System.IO.MemoryStream(, $bayt)
                $im = [System.Drawing.Image]::FromStream($ms)
                if ($im.Width -ge 16) {
                    if (-not (Test-Path -LiteralPath $klasor)) { [void](New-Item -ItemType Directory -Path $klasor -Force) }
                    $im.Save((Join-Path $klasor "$ad.png"), [System.Drawing.Imaging.ImageFormat]::Png)
                    $tamam = $true
                }
                $im.Dispose(); $ms.Dispose()
            }
            catch { }
        }
        if ($tamam) {
            [void]$Script:GuiLogoBekleyen.Remove($is.Id)
            $Script:GuiSimgeler.Remove($is.Id)
            $degisti = $true
        }
        # Ilk kaynak olmadiysa ikinci kaynak denenir; o da baslamazsa "logo yok" diye isaretlenir
        elseif ($is.Asama -ne 0 -or -not (Start-GuiLogoIsi -Id $is.Id -Asama 1)) {
            [void]$Script:GuiLogoBekleyen.Remove($is.Id)
            try {
                if (-not (Test-Path -LiteralPath $klasor)) { [void](New-Item -ItemType Directory -Path $klasor -Force) }
                [System.IO.File]::WriteAllText((Join-Path $klasor "$ad.yok"), '')
            }
            catch { }
        }
    }
    while ($Script:GuiLogoIsler.Count -lt 6 -and $Script:GuiLogoKuyrugu.Count -gt 0) {
        $id = $Script:GuiLogoKuyrugu.Dequeue()
        try { if (-not (Start-GuiLogoIsi -Id $id -Asama 0)) { [void]$Script:GuiLogoBekleyen.Remove($id) } }
        catch { [void]$Script:GuiLogoBekleyen.Remove($id) }
    }
    return $degisti
}

# Simgesi olmayan uygulamalar icin bas harf rozetinin rengi (kimlige gore hep ayni)
$Script:GuiRozetRenkleri = @(
    @(79, 140, 255), @(46, 170, 120), @(222, 134, 50), @(170, 100, 230),
    @(220, 80, 110), @(40, 160, 190), @(200, 160, 40), @(110, 130, 160))
function Get-GuiRozetRengi {
    param([string]$Id)
    $h = 0
    foreach ($ch in $Id.ToCharArray()) { $h = (($h * 31) + [int]$ch) % 100003 }
    $r = $Script:GuiRozetRenkleri[$h % $Script:GuiRozetRenkleri.Count]
    return [System.Drawing.Color]::FromArgb($r[0], $r[1], $r[2])
}

function Get-UygulamaVersiyonlari {
    param([Parameter(Mandatory)][string]$Id)
    $wingetYolu = Get-WingetYolu
    $ciktiSatirlari = Invoke-WingetCikti -WingetYolu $wingetYolu -Argumanlar @('show', '--id', $Id, '-e', '--versions', '--accept-source-agreements')
    $versiyonlar = New-Object System.Collections.Generic.List[string]
    $ayracGeldi = $false
    foreach ($satir in $ciktiSatirlari) {
        if ($satir -match '^-+$') { $ayracGeldi = $true; continue }
        if (-not $ayracGeldi) { continue }
        $temiz = $satir.Trim()
        if ($temiz) { $versiyonlar.Add($temiz) }
    }
    return @($versiyonlar)
}

# ------------------------------------------------------------------
# Toast bildirimi (native WinRT; modul kurulumu gerektirmez).
# Basarisiz olursa sessizce yutulur - bu "nice to have" bir ozellik,
# script'in akisini asla kesmemeli.
# ------------------------------------------------------------------
function Send-ToastBildirimi {
    param([string]$Baslik, [string]$Mesaj)
    try {
        [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
        [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom, ContentType = WindowsRuntime] | Out-Null

        $sablon = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent([Windows.UI.Notifications.ToastTemplateType]::ToastText02)
        $metinNodlari = $sablon.GetElementsByTagName('text')
        $metinNodlari.Item(0).AppendChild($sablon.CreateTextNode($Baslik)) | Out-Null
        $metinNodlari.Item(1).AppendChild($sablon.CreateTextNode($Mesaj)) | Out-Null

        $toast = [Windows.UI.Notifications.ToastNotification]::new($sablon)
        [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('WinDeck').Show($toast)
    }
    catch {
        # WinRT toast API'si her ortamda calismayabilir (ornegin sunucu surumleri,
        # ya da PowerShell 7'de tip yuklemesi engellenebilir). Sessizce atla.
    }
}

# ------------------------------------------------------------------
# Tek bir uygulamayi kur: zaten kurulu mu kontrolu, kurulum, basarisiz
# olursa 1 kez otomatik yeniden deneme, kurulum sonrasi dogrulama.
# Sonucu bir nesne olarak dondurur (paralel/sirali kullanim icin ortak).
# ------------------------------------------------------------------
# Winget'i calistirir ve cikis kodunu dondurur. Grafik pencere acikken
# ($Script:Pompa dolu) winget gizli bir surec olarak baslatilir ve
# beklerken pencere olaylari islenir, boylece pencere donmaz.
$Script:Pompa = $null
# Calisan surecler (Durdur > "Hemen durdur" bunlari sonlandirir)
$Script:GuiAktifSurecler = New-Object System.Collections.Generic.List[System.Diagnostics.Process]

# Windows komut satiri kurallarina gore tek bir argumani tirnaklar
function Format-SurecArgumani {
    param([string]$Arguman)
    if ($Arguman -eq '') { return '""' }
    if ($Arguman -notmatch '[\s"]') { return $Arguman }
    $k = $Arguman -replace '(\\*)"', '$1$1\"'
    $k = $k -replace '(\\+)$', '$1$1'
    return '"' + $k + '"'
}

# Bir programi pencere acmadan baslatir; ciktisi UTF-8 olarak yakalanir.
function Start-GizliSurec {
    param([Parameter(Mandatory)][string]$Dosya, [string[]]$Argumanlar = @(), [switch]$Akis)
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Dosya
    $psi.Arguments = (@($Argumanlar | ForEach-Object { Format-SurecArgumani $_ }) -join ' ')
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    $p = [System.Diagnostics.Process]::Start($psi)
    # Tampon dolup surec kilitlenmesin diye iki akis da hemen okunmaya baslar
    # (-Akis: standart cikti parca parca, cagiran tarafindan okunur)
    $p | Add-Member -NotePropertyName CiktiGorevi -NotePropertyValue $(if ($Akis) { $null } else { $p.StandardOutput.ReadToEndAsync() })
    $p | Add-Member -NotePropertyName HataGorevi -NotePropertyValue $p.StandardError.ReadToEndAsync()
    return $p
}

function ConvertTo-CiktiSatirlari {
    param([string]$Metin)
    if (-not $Metin) { return @() }
    return @($Metin -split "`r?`n")
}

# Sureci baslatir, biterken pencere olaylarini isler (pencere donmaz).
# Doner: @{ Kod; Satirlar }
function Invoke-PompaliSurec {
    param([Parameter(Mandatory)][string]$Dosya, [string[]]$Argumanlar = @())
    # $Script:SurecIlerleme doluysa cikti canli okunur ve winget'in ilerleme
    # bilgisi ("12 MB / 30 MB", "%45", "Kuruluyor") bu scriptblock'a verilir.
    $izle = $Script:SurecIlerleme
    $p = Start-GizliSurec -Dosya $Dosya -Argumanlar $Argumanlar -Akis:([bool]$izle)
    [void]$Script:GuiAktifSurecler.Add($p)
    try {
        $sb = $null; $tampon = $null; $okuma = $null; $son = ''
        if ($izle) {
            $sb = New-Object System.Text.StringBuilder
            $tampon = New-Object char[] 8192
            $okuma = $p.StandardOutput.ReadAsync($tampon, 0, $tampon.Length)
        }
        while (-not $p.HasExited) {
            if ($izle) {
                while ($okuma.IsCompleted) {
                    $n = $okuma.Result
                    if ($n -le 0) { break }
                    [void]$sb.Append($tampon, 0, $n)
                    $bilgi = Get-WingetIlerlemeBilgisi ([string]::new($tampon, 0, $n))
                    if ($bilgi -and $bilgi.Metin -ne $son) {
                        $son = $bilgi.Metin
                        try { & $izle $bilgi } catch { }
                    }
                    $okuma = $p.StandardOutput.ReadAsync($tampon, 0, $tampon.Length)
                }
            }
            if ($Script:Pompa) { & $Script:Pompa }
            Start-Sleep -Milliseconds 60
        }
        $p.WaitForExit()
        $cikti = ''
        if ($izle) {
            try {
                while ($true) {
                    $n = $okuma.Result
                    if ($n -le 0) { break }
                    [void]$sb.Append($tampon, 0, $n)
                    $okuma = $p.StandardOutput.ReadAsync($tampon, 0, $tampon.Length)
                }
            }
            catch { }
            $cikti = $sb.ToString()
        }
        else { try { $cikti = $p.CiktiGorevi.Result } catch { } }
        return [pscustomobject]@{ Kod = $p.ExitCode; Satirlar = (ConvertTo-CiktiSatirlari $cikti) }
    }
    finally { [void]$Script:GuiAktifSurecler.Remove($p) }
}

# winget ciktisinin son parcasindan ilerleme bilgisi cikarir.
# Doner: @{ Metin; Yuzde } (Yuzde bilinmiyorsa -1) ya da $null.
# winget ilerleme cubugunu \r ile ayni satira yazar; en son parca esas alinir.
function Get-WingetIlerlemeBilgisi {
    param([string]$Metin)
    if (-not $Metin) { return $null }
    $parcalar = @($Metin -split '[\r\n]+' | Where-Object { $_.Trim() })
    for ($i = $parcalar.Count - 1; $i -ge 0; $i--) {
        $s = $parcalar[$i]
        $m = [regex]::Match($s, '(\d+(?:[.,]\d+)?)\s*(KB|MB|GB)\s*/\s*(\d+(?:[.,]\d+)?)\s*(KB|MB|GB)')
        if ($m.Success) {
            $carp = @{ KB = 1KB; MB = 1MB; GB = 1GB }
            $a = [double]($m.Groups[1].Value -replace ',', '.') * $carp[$m.Groups[2].Value]
            $b = [double]($m.Groups[3].Value -replace ',', '.') * $carp[$m.Groups[4].Value]
            $y = if ($b -gt 0) { [int][Math]::Min(100, 100 * $a / $b) } else { 0 }
            return [pscustomobject]@{ Metin = "İndiriliyor  %$y   ($($m.Groups[1].Value) $($m.Groups[2].Value) / $($m.Groups[3].Value) $($m.Groups[4].Value))"; Yuzde = $y }
        }
        $m = [regex]::Match($s, '(?<![\d.])(\d{1,3})\s?%')
        if ($m.Success -and [int]$m.Groups[1].Value -le 100) {
            return [pscustomobject]@{ Metin = "İlerliyor  %$($m.Groups[1].Value)"; Yuzde = [int]$m.Groups[1].Value }
        }
        if ($s -cmatch 'Starting package install|Starting package uninstall|Paket yükleme|Paket kaldırma|Installing|Uninstalling') {
            return [pscustomobject]@{ Metin = 'Kuruluyor...'; Yuzde = -1 }
        }
        if ($s -cmatch 'Successfully verified|doğrulandı') { return [pscustomobject]@{ Metin = 'İndirildi, doğrulandı'; Yuzde = 100 } }
        if ($s -cmatch 'Downloading|İndiriliyor') { return [pscustomobject]@{ Metin = 'İndiriliyor...'; Yuzde = 0 } }
    }
    return $null
}

# winget'i calistirir ve CIKTISINI dondurur. Grafik pencere acikken
# (Pompa dolu) gizli surec olarak calisir ve pencere donmaz.
function Invoke-WingetCikti {
    param([Parameter(Mandatory)][string]$WingetYolu, [Parameter(Mandatory)][string[]]$Argumanlar)
    if ($Script:Pompa) {
        $r = Invoke-PompaliSurec -Dosya $WingetYolu -Argumanlar $Argumanlar
        $Script:SonWingetKodu = $r.Kod
        return $r.Satirlar
    }
    # Konsol: winget UTF-8 yazar, 5.1 ise konsol kod sayfasiyla okur - gecici UTF-8
    $eskiKodlama = $null
    try { $eskiKodlama = [Console]::OutputEncoding; [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 }
    catch { $eskiKodlama = $null }
    try {
        $satirlar = @(& $WingetYolu @Argumanlar 2>$null)
        $Script:SonWingetKodu = $LASTEXITCODE
    }
    finally { if ($eskiKodlama) { try { [Console]::OutputEncoding = $eskiKodlama } catch { } } }
    return $satirlar
}

# winget'i calistirir ve cikis kodunu dondurur
function Invoke-Winget {
    param(
        [Parameter(Mandatory)][string]$WingetYolu,
        [Parameter(Mandatory)][string[]]$Argumanlar
    )
    if ($Script:GuiMod -eq 'Uzman' -and $Script:UI -and $Script:UI.Log -and @('install', 'upgrade', 'uninstall') -contains $Argumanlar[0] -and (($Argumanlar -contains '--id') -or ($Argumanlar -contains '--all'))) {
        Write-GuiLog "> winget $($Argumanlar -join ' ')" 'Gray'
    }
    if ($Script:Pompa) {
        $r = Invoke-PompaliSurec -Dosya $WingetYolu -Argumanlar $Argumanlar
        return $r.Kod
    }
    & $WingetYolu @Argumanlar *> $null
    return $LASTEXITCODE
}

# "Hemen durdur": calisan winget surecini ve alt sureclerini (kurulum
# programi dahil) sonlandirir.
function Stop-AktifSurecler {
    foreach ($p in $Script:GuiAktifSurecler.ToArray()) {
        try {
            if (-not $p.HasExited) { & taskkill.exe /T /F /PID $p.Id *> $null }
        }
        catch { }
    }
}

# ------------------------------------------------------------------
# winget / kurulum programi cikis kodlarinin Turkce aciklamasi.
# Kaynak: winget "returnCodes" belgesi ve standart MSI kodlari.
# ------------------------------------------------------------------
$Script:WingetHataKodlari = @{
    '8A150008' = 'İndirme başarısız oldu. İnternet bağlantınızı kontrol edin.'
    '8A150010' = 'Bu bilgisayara uygun kurulum dosyası yok (Windows sürümü veya işlemci türü uymuyor).'
    '8A150011' = 'İndirilen dosya doğrulanamadı (güvenlik özeti uyuşmuyor). Bir süre sonra tekrar deneyin.'
    '8A150014' = 'Paket winget kataloğunda bulunamadı. Kimliği değişmiş olabilir.'
    '8A150016' = 'Birden fazla paket eşleşti; kimlik belirsiz.'
    '8A15002B' = 'Uygulanabilir güncelleme yok.'
    '8A150101' = 'Uygulama şu an açık. Kapatıp tekrar deneyin.'
    '8A150102' = 'Başka bir kurulum sürüyor. O bitince tekrar deneyin.'
    '8A150103' = 'Bir dosya kullanımda. Uygulamayı kapatıp tekrar deneyin.'
    '8A150104' = 'Gerekli bir bileşen eksik.'
    '8A150105' = 'Diskte yer kalmadı.'
    '8A150106' = 'Bellek yetersiz.'
    '8A150107' = 'İnternet bağlantısı yok.'
    '8A150108' = 'Kurulum programı hata verdi. Uygulamanın destek sayfasına bakın.'
    '8A150109' = 'Kuruldu; tamamlanması için bilgisayarı yeniden başlatın.'
    '8A15010A' = 'Kurulumdan önce bilgisayarı yeniden başlatmak gerekiyor.'
    '8A15010B' = 'Kurulum bilgisayarı yeniden başlatıyor.'
    '8A15010C' = 'Kurulum iptal edildi.'
    '8A15010D' = 'Uygulama zaten kurulu.'
    '8A15010E' = 'Daha yeni bir sürüm zaten kurulu.'
    '8A15010F' = 'Kurum politikası (grup ilkesi) bu kurulumu engelliyor.'
    '8A150110' = 'Bağımlı bileşenler kurulamadı.'
    '8A150111' = 'Uygulama başka bir program tarafından kullanılıyor.'
    '8A150113' = 'Bu Windows sürümü desteklenmiyor.'
    '8A150114' = 'Bu paket güncellemeyi desteklemiyor. Kaldırıp yeniden kurun.'
    '80072EE7' = 'Sunucu adı çözülemedi. İnternet veya DNS ayarlarını kontrol edin.'
    '80072EFD' = 'Sunucuya bağlanılamadı. İnternet bağlantınızı kontrol edin.'
    '80072EE2' = 'Bağlantı zaman aşımına uğradı. İnternet bağlantınızı kontrol edin.'
    '800704C7' = 'İşlem iptal edildi (yönetici izni reddedilmiş olabilir).'
    '00000642' = 'Kurulum iptal edildi.'                                  # MSI 1602
    '00000643' = 'Kurulum programı hata verdi (MSI 1603).'               # MSI 1603
    '00000652' = 'Başka bir kurulum sürüyor. O bitince tekrar deneyin.'  # MSI 1618
    '00000666' = 'Bu uygulamanın başka bir sürümü zaten kurulu.'         # MSI 1638
    '00000BC2' = 'Kuruldu; tamamlanması için bilgisayarı yeniden başlatın.' # 3010
    '00000669' = 'Kuruldu; bilgisayar yeniden başlatılıyor.'             # 1641
}
# Basarili sayilan ama yeniden baslatma isteyen kodlar
$Script:YenidenBaslatmaKodlari = @('8A150109', '00000BC2', '00000669', '8A15010B')
# Bu kodlarda pencereli (etkilesimli) kurulumu denemek ise yaramaz
$Script:TekrarDenenmeyecekKodlar = @(
    '8A150008', '8A150010', '8A150011', '8A150014', '8A150016', '8A150101', '8A150102', '8A150103',
    '8A150105', '8A150106', '8A150107', '8A15010A', '8A15010C', '8A15010D', '8A15010E', '8A15010F',
    '8A150113', '80072EE7', '80072EFD', '80072EE2', '800704C7', '00000642', '00000652', '00000666'
)
# Paralel kurulumda "baska kurulum suruyor" - sonra sirayla tekrar denenir
$Script:CakismaKodlari = @('8A150102', '00000652')

function ConvertTo-KodHex {
    param([long]$Kod)
    return ('{0:X8}' -f ($Kod -band 0xFFFFFFFFL))
}

function Get-WingetHataAciklamasi {
    param([long]$Kod)
    $hex = ConvertTo-KodHex $Kod
    if ($Script:WingetHataKodlari.ContainsKey($hex)) { return $Script:WingetHataKodlari[$hex] }
    return "Bilinmeyen hata (kod 0x$hex)."
}

# ------------------------------------------------------------------
# Turkce surum tercihi (Windows Turkce ise, Ayarlar'dan kapatilabilir).
# winget'te cogu uygulamanin tek, cok dilli kurulum dosyasi vardir; "--locale
# tr-TR" her birine eklenirse "uygun kurulum yok" hatasi verir. Bu yuzden
# yalnizca gercekten ayri Turkce kurulumu olanlar asagida listelenir.
# ------------------------------------------------------------------
$Script:TurkcePaketler = @{ 'Mozilla.Firefox' = 'Mozilla.Firefox.tr'; 'Mozilla.Thunderbird' = 'Mozilla.Thunderbird.tr' }
$Script:TurkceYerelli = @('RARLab.WinRAR')

function Test-TurkceTercih {
    if ((Get-UICulture).Name -notlike 'tr*') { return $false }
    return ((Get-Ayarlar)['TurkceTercih'] -ne $false)
}

function Install-TekUygulama {
    param(
        [Parameter(Mandatory)][string]$WingetYolu,
        [Parameter(Mandatory)][string]$Id,
        [string]$Ad = $Id,
        [string]$Versiyon
    )

    # Sonuc her zaman istenen kimlikle doner (liste satiri ve gunluk onu kullanir)
    $istenen = $Id
    $sonucYap = {
        param($Durum, $Mesaj, $Kod = 0, [bool]$YenidenBaslat = $false)
        [pscustomobject]@{ Id = $istenen; Ad = $Ad; Durum = $Durum; Mesaj = $Mesaj; Kod = $Kod; YenidenBaslat = $YenidenBaslat }
    }
    $dilArg = @()
    if (Test-TurkceTercih) {
        if ($Script:TurkcePaketler.ContainsKey($Id)) {
            # Ingilizcesi zaten kuruluysa dokunulmaz, o guncellenir
            if ((Invoke-Winget -WingetYolu $WingetYolu -Argumanlar @('list', '--id', $Id, '-e')) -ne 0) { $Id = $Script:TurkcePaketler[$Id] }
        }
        elseif ($Script:TurkceYerelli -contains $Id) { $dilArg = @('--locale', 'tr-TR') }
    }
    # Microsoft Store urun kimlikleri 12 karakterlik buyuk harf/rakamdir (orn. 9NKSQGP7F2NH):
    # kaynagi acikca belirtmek aramayi hizlandirir ve "birden fazla eslesme" hatasini onler.
    $kaynakArg = if ($Id -cmatch '^[0-9A-Z]{12}$') { @('--source', 'msstore') } else { @() }

    $kod = Invoke-Winget -WingetYolu $WingetYolu -Argumanlar @('list', '--id', $Id, '-e')
    if ($kod -eq 0 -and -not $Versiyon) {
        if (-not $Script:KuruluysaGuncelle) { return (& $sonucYap 'Atlandi' 'Zaten kurulu') }
        # WinUtil tarzi Install/Upgrade: kuruluysa guncelleme dene
        $kod = Invoke-Winget -WingetYolu $WingetYolu -Argumanlar (@('upgrade', '--id', $Id, '-e', '--silent', '--accept-source-agreements', '--accept-package-agreements') + $kaynakArg)
        $hex = ConvertTo-KodHex $kod
        if ($kod -eq 0) { return (& $sonucYap 'Guncellendi' 'Yeni sürüme güncellendi') }
        if ($Script:YenidenBaslatmaKodlari -contains $hex) { return (& $sonucYap 'Guncellendi' (Get-WingetHataAciklamasi $kod) $kod $true) }
        if ($hex -eq '8A15002B' -or $hex -eq '8A150014') { return (& $sonucYap 'Atlandi' 'Zaten kurulu ve güncel') }
        return (& $sonucYap 'Hata' ("Güncellenemedi: " + (Get-WingetHataAciklamasi $kod)) $kod)
    }

    # Ninite mantigi: once sessiz kurulum. Olmazsa ve hata turu buna uygunsa
    # kurulum programinin kendi penceresiyle (--interactive) bir kez daha dene.
    $temelArgs = @('install', '--id', $Id, '-e', '--accept-source-agreements', '--accept-package-agreements') + $kaynakArg
    if ($Versiyon) { $temelArgs += @('--version', $Versiyon, '--force') }

    $kurKod = Invoke-Winget -WingetYolu $WingetYolu -Argumanlar ($temelArgs + $dilArg + '--silent')
    $hex = ConvertTo-KodHex $kurKod
    # Bu surumun Turkce kurulumu yoksa dil sartsiz dene
    if ($dilArg.Count -and $hex -eq '8A150010') {
        $dilArg = @()
        $kurKod = Invoke-Winget -WingetYolu $WingetYolu -Argumanlar ($temelArgs + '--silent')
        $hex = ConvertTo-KodHex $kurKod
    }
    if ($kurKod -ne 0 -and $Script:YenidenBaslatmaKodlari -notcontains $hex -and $Script:TekrarDenenmeyecekKodlar -notcontains $hex) {
        if ($Script:GuiKurulumLog) { & $Script:GuiKurulumLog "  Sessiz kurulum olmadı ($(Get-WingetHataAciklamasi $kurKod)) Kurulum penceresi açılıyor..." 'Orange' }
        Start-Sleep -Seconds 2
        $kurKod = Invoke-Winget -WingetYolu $WingetYolu -Argumanlar ($temelArgs + $dilArg + '--interactive')
        $hex = ConvertTo-KodHex $kurKod
    }
    $yenidenBaslat = $Script:YenidenBaslatmaKodlari -contains $hex

    $kod = Invoke-Winget -WingetYolu $WingetYolu -Argumanlar @('list', '--id', $Id, '-e')
    # Surum istenmediyse: once kurulu degildi, simdi listede -> kuruldu.
    # Surum istendiyse eski surum zaten listede olabilir; o yuzden kod 0 olmali.
    if ($kod -eq 0 -and ($kurKod -eq 0 -or $yenidenBaslat -or -not $Versiyon)) {
        $mesaj = if ($yenidenBaslat) { Get-WingetHataAciklamasi $kurKod } else { 'Başarılı' }
        return (& $sonucYap 'Kuruldu' $mesaj $kurKod $yenidenBaslat)
    }
    if ($yenidenBaslat) { return (& $sonucYap 'Kuruldu' (Get-WingetHataAciklamasi $kurKod) $kurKod $true) }
    $aciklama = if ($kurKod -ne 0) { Get-WingetHataAciklamasi $kurKod } else { 'Kurulum bitti ama uygulama listede görünmüyor (doğrulanamadı).' }
    return (& $sonucYap 'Hata' $aciklama $kurKod)
}

# ------------------------------------------------------------------
# Bir uygulama listesini sirayla kurar ve Write-Progress ile ilerleme gosterir.
# ------------------------------------------------------------------
function Install-UygulamaListesi {
    param(
        [Parameter(Mandatory)][string[]]$IdListesi
    )

    $wingetYolu = Get-WingetYolu
    $toplam = $IdListesi.Count
    $sonuclar = New-Object System.Collections.Generic.List[object]

    $i = 0
    foreach ($id in $IdListesi) {
        $i++
        $ad = if ($Script:AdSozlugu.ContainsKey($id)) { $Script:AdSozlugu[$id] } else { $id }
        $yuzde = [int](($i - 1) / $toplam * 100)
        Write-Progress -Activity 'Uygulamalar kuruluyor' -Status "$i / $toplam tamamlandi - $ad" -PercentComplete $yuzde
        $sonuc = Install-TekUygulama -WingetYolu $wingetYolu -Id $id -Ad $ad
        $sonuclar.Add($sonuc)
    }
    Write-Progress -Activity 'Uygulamalar kuruluyor' -Completed

    foreach ($sonuc in $sonuclar) {
        switch ($sonuc.Durum) {
            'Atlandi' {
                Write-Host "[i] $($sonuc.Ad): $($sonuc.Mesaj), atlaniyor." -ForegroundColor Yellow
                Write-OturumLog -Islem 'ATLANDI - zaten kurulu' -Detay $sonuc.Id
                $Script:Ozet.Atlandi++
            }
            'Guncellendi' {
                Write-Host "[OK] Guncellendi: $($sonuc.Ad)" -ForegroundColor Green
                Write-OturumLog -Islem 'GUNCELLENDI' -Detay $sonuc.Id
                $Script:Ozet.Guncellendi++
            }
            'Kuruldu' {
                Write-Host "[OK] Kurulum dogrulandi: $($sonuc.Ad)" -ForegroundColor Green
                Write-OturumLog -Islem 'KURULDU' -Detay $sonuc.Id
                $Script:Ozet.Kuruldu++
            }
            'Hata' {
                Write-Host "[X] Kurulum dogrulanamadi: $($sonuc.Ad)" -ForegroundColor Red
                Write-OturumLog -Islem 'HATA - dogrulanamadi' -Detay $sonuc.Id
                $Script:Ozet.Hata++
            }
        }
    }

    if ($toplam -gt 1) {
        Send-ToastBildirimi -Baslik 'WinDeck' -Mesaj "Toplu kurulum tamamlandi: $($Script:Ozet.Kuruldu) kuruldu, $($Script:Ozet.Hata) hata."
    }
}

# ------------------------------------------------------------------
# Toplu kurulum paketleri
# ------------------------------------------------------------------
function Show-PaketMenusu {
    Write-Bolum 'TOPLU KURULUM PAKETLERI'
    $anahtarlar = @($Script:Paketler.Keys)
    for ($i = 0; $i -lt $anahtarlar.Count; $i++) {
        $p = $Script:Paketler[$anahtarlar[$i]]
        $appAdlari = ($p.Uygulamalar | ForEach-Object { $Script:AdSozlugu[$_] }) -join ', '
        Write-Host ("  {0}. {1}  " -f ($i + 1), $p.Ad) -ForegroundColor Green -NoNewline
        Write-Host "($appAdlari)" -ForegroundColor DarkGray
    }
    Write-Host '  0. Geri Don' -ForegroundColor Red
    Write-Host ('─' * 100) -ForegroundColor Cyan
    $secim = Read-Host 'Seciminiz'
    if ($secim -match '^\d+$' -and [int]$secim -ge 1 -and [int]$secim -le $anahtarlar.Count) {
        $secilenPaket = $Script:Paketler[$anahtarlar[[int]$secim - 1]]
        Install-UygulamaListesi -IdListesi $secilenPaket.Uygulamalar
    }
}

function Install-PaketAdiIle {
    param([Parameter(Mandatory)][string]$PaketAdi)
    if (-not $Script:Paketler.Contains($PaketAdi)) {
        Write-Host "[X] Bilinmeyen paket: $PaketAdi" -ForegroundColor Red
        return
    }
    Install-UygulamaListesi -IdListesi $Script:Paketler[$PaketAdi].Uygulamalar
}

# ------------------------------------------------------------------
# Favoriler (JSON olarak kalici, oturumlar arasi korunur)
# ------------------------------------------------------------------
function Get-Favoriler {
    if (-not (Test-Path $Script:FavorilerDosyasi)) { return @() }
    try {
        # NOT: @(... | ConvertFrom-Json) KULLANILMAZ - 5.1 diziyi tek oge olarak verir
        $veri = Get-Content $Script:FavorilerDosyasi -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    catch { return @() }
    # Eski surumun ic ice yazdigi dosyalar da acilir, ayni uygulama bir kez alinir
    $liste = New-Object System.Collections.Generic.List[object]
    $gorulen = @{}
    $kuyruk = New-Object System.Collections.Generic.Queue[object]
    $kuyruk.Enqueue($veri)
    while ($kuyruk.Count -gt 0) {
        $o = $kuyruk.Dequeue()
        if ($null -eq $o) { continue }
        if ($o -is [array]) { foreach ($alt in $o) { $kuyruk.Enqueue($alt) } }
        elseif ($o.value) { $kuyruk.Enqueue($o.value) }
        elseif ($o.Id -is [string] -and -not $gorulen.ContainsKey($o.Id)) {
            $gorulen[$o.Id] = $true
            $liste.Add($o)
        }
    }
    return [array]$liste
}
function Save-Favoriler($Liste) {
    $klasor = Split-Path $Script:FavorilerDosyasi -Parent
    if (-not (Test-Path $klasor)) { New-Item -ItemType Directory -Path $klasor -Force | Out-Null }
    # NOT: @($Liste) burada KULLANILMAZ - PowerShell'in bazi surumlerinde
    # System.Collections.Generic.List[object] gibi genel koleksiyonlari
    # @() ile sarmaya calismak "Argument types do not match" hatasi
    # verebilir (gercekten test ederken bu hatayla karsilastik). [array]
    # donusumu tum durumlarda (null, tekil obje, dizi, List[object]) dogru
    # calisir.
    $diziliListe = [array]$Liste
    # ConvertTo-Json'un tek elemanli veya bos dizilerde JSON dizisi yerine
    # ciplak obje / null uretmesini engellemek icin durumlara gore elle
    # JSON dizisi olusturuyoruz (-AsArray, Windows PowerShell 5.1'de yok).
    if ($diziliListe.Count -eq 0) {
        Set-Content -Path $Script:FavorilerDosyasi -Value '[]' -Encoding UTF8
    }
    elseif ($diziliListe.Count -eq 1) {
        $tekJson = $diziliListe[0] | ConvertTo-Json
        Set-Content -Path $Script:FavorilerDosyasi -Value "[$tekJson]" -Encoding UTF8
    }
    else {
        $diziliListe | ConvertTo-Json | Set-Content -Path $Script:FavorilerDosyasi -Encoding UTF8
    }
}

# ------------------------------------------------------------------
# Oturum ozeti ve loglar
# ------------------------------------------------------------------
function Show-OturumOzeti {
    $toplam = $Script:Ozet.Kuruldu + $Script:Ozet.Atlandi + $Script:Ozet.Hata + $Script:Ozet.Kaldirildi + $Script:Ozet.Guncellendi
    if ($toplam -eq 0) { return }
    Write-Host ''
    Write-Host ('═' * 100) -ForegroundColor Cyan
    Write-Host '  OTURUM OZETI' -ForegroundColor Cyan
    Write-Host ('═' * 100) -ForegroundColor Cyan
    Write-Host "  Kurulan uygulama sayisi      : $($Script:Ozet.Kuruldu)" -ForegroundColor Green
    Write-Host "  Atlanan - zaten kurulu       : $($Script:Ozet.Atlandi)" -ForegroundColor Yellow
    Write-Host "  Kaldirilan uygulama sayisi   : $($Script:Ozet.Kaldirildi)" -ForegroundColor Cyan
    Write-Host "  Guncellenen uygulama sayisi  : $($Script:Ozet.Guncellendi)" -ForegroundColor Cyan
    Write-Host "  Hata alan islem sayisi       : $($Script:Ozet.Hata)" -ForegroundColor Red
    Write-Host ('═' * 100) -ForegroundColor Cyan
}

# ------------------------------------------------------------------
# GRAFIK ANA PENCERE (WinUtil / Ninite tarzi tek pencere)
# Solda kategoriler, ortada tik kutulu uygulama listesi, ustte arama,
# altta Kur / Kaldir / Guncelle dugmeleri, ilerleme cubugu ve canli
# gunluk. Mantik (kurulum dongusu, filtreleme) arayuzden ayridir; arayuz
# kodu sadece ince bir baglanti katmanidir. Pencere acilamazsa script
# otomatik olarak konsol menusune duser.
# ------------------------------------------------------------------
$Script:GuiKonsolIstendi = $false
$Script:GuiMesgul = $false
$Script:GuiIptal = $false
$Script:GuiYukleniyor = $false
$Script:GuiSecili = New-Object 'System.Collections.Generic.HashSet[string]'
$Script:GuiKurulu = @{}
$Script:GuiGuncellemeler = [ordered]@{}
$Script:GuiFavoriler = $null
$Script:YenidenBaslatIstendi = $false
$Script:GuiKayitAnahtarlari = @()
# winget list'teki gorunen adlar (Store/MSIX dahil): ad anahtari -> surum
$Script:GuiKuruluAdlari = @{}
# "Kurulu Uygulamalar" bolumunun icerigi (winget list'ten, sistem parcalari elenmis)
$Script:GuiKuruluListe = @()
# Katalog adi kurulu adindan cok farkliysa elle takma ad (kimlik -> ad anahtari)
$Script:KuruluAdTakmaAdlari = @{
    'Adobe.Acrobat.Reader.64-bit' = 'adobeacrobat'
    'Adobe.Acrobat.Reader.32-bit' = 'adobeacrobat'
}
$Script:GuiAramaSonuclari = @()
$Script:GuiKatAnahtarlari = @()
$Script:GuiPaketAnahtarlari = @()
$Script:UI = @{}
# Kurulum sirasinda satirlarda gosterilen canli durum (Id -> metin)
$Script:GuiCanliDurum = @{}
$Script:SurecIlerleme = $null

# --- Saf mantik: arayuzden bagimsiz, test edilebilir ---------------

function Get-GuiGorunenOgeler {
    param([string]$Kategori, [string]$Filtre)

    $kaynaklar = New-Object System.Collections.Generic.List[object]
    if ($Kategori -eq '__KURULU__') {
        # Yalnizca bilgisayarda kurulu olanlar; arama kutusu bu liste icinde suzer
        foreach ($k in @($Script:GuiKuruluListe)) { $kaynaklar.Add($k) }
    }
    elseif ($Filtre) {
        # Arama yazildiysa tum katalogda (ve varsa arama sonuclarinda) ara
        foreach ($k in $Script:Kategoriler.Keys) { foreach ($a in @($Script:Kategoriler[$k])) { $kaynaklar.Add($a) } }
        foreach ($a in @($Script:GuiAramaSonuclari)) { $kaynaklar.Add($a) }
    }
    elseif ($Kategori -eq '__ARAMA__') {
        foreach ($a in @($Script:GuiAramaSonuclari)) { $kaynaklar.Add($a) }
    }
    elseif ($Kategori -eq '__FAVORI__') {
        foreach ($f in @(Get-Favoriler)) {
            if (-not $f.Id) { continue }
            $ad = if ($Script:AdSozlugu.ContainsKey([string]$f.Id)) { $Script:AdSozlugu[[string]$f.Id] } elseif ($f.Ad) { [string]$f.Ad } else { [string]$f.Id }
            $kaynaklar.Add([pscustomobject]@{ Id = [string]$f.Id; Ad = $ad })
        }
    }
    elseif ($Kategori -eq '__GUNCELLEME__') {
        foreach ($g in @($Script:GuiGuncellemeler.Values)) {
            $ad = if ($Script:AdSozlugu.ContainsKey($g.Id)) { $Script:AdSozlugu[$g.Id] } else { $g.Ad }
            $kaynaklar.Add([pscustomobject]@{ Id = $g.Id; Ad = $ad })
        }
    }
    elseif ($Kategori -eq '__ONERILEN__') {
        foreach ($id in $Script:OnerilenIdler) { if ($Script:AdSozlugu.ContainsKey($id)) { $kaynaklar.Add([pscustomobject]@{ Id = $id; Ad = $Script:AdSozlugu[$id] }) } }
    }
    elseif ($Kategori.StartsWith('__GRUP__')) {
        foreach ($k in $Kategori.Substring(8).Split('+')) { if ($Script:Kategoriler.Contains($k)) { foreach ($a in @($Script:Kategoriler[$k])) { $kaynaklar.Add($a) } } }
    }
    elseif ($Kategori) {
        foreach ($a in @($Script:Kategoriler[$Kategori])) { $kaynaklar.Add($a) }
    }
    else {
        foreach ($k in $Script:Kategoriler.Keys) { foreach ($a in @($Script:Kategoriler[$k])) { $kaynaklar.Add($a) } }
    }

    $liste = New-Object System.Collections.Generic.List[object]
    $gorulen = @{}
    # Yazarken yapilan winget aramasinin sonuclari (ayni sorgu icinse) katalogun altina
    $canli = @()
    if ($Filtre -and $Kategori -ne '__KURULU__' -and $Script:GuiCanliSorgu -and $Filtre -eq $Script:GuiCanliSorgu) { $canli = @($Script:GuiCanliSonuclar) }
    foreach ($a in $kaynaklar) {
        if (-not $a) { continue }
        if ($gorulen.ContainsKey($a.Id)) { continue }
        if ($Filtre) {
            $adEsles = ([string]$a.Ad).IndexOf($Filtre, [System.StringComparison]::OrdinalIgnoreCase) -ge 0
            $idEsles = ([string]$a.Id).IndexOf($Filtre, [System.StringComparison]::OrdinalIgnoreCase) -ge 0
            if (-not ($adEsles -or $idEsles)) { continue }
        }
        $gorulen[$a.Id] = $true
        $liste.Add($a)
    }
    foreach ($a in $canli) {
        if (-not $a -or $gorulen.ContainsKey($a.Id)) { continue }
        $gorulen[$a.Id] = $true
        $liste.Add($a)
    }
    return $liste.ToArray()
}

function Get-AdByIdGui {
    param([string]$Id)
    if ($Script:AdSozlugu.ContainsKey($Id)) { return $Script:AdSozlugu[$Id] }
    return $Id
}

# Secili uygulamalari sirayla kurar/gunceller. Log ve Ilerleme, arayuzun
# verdigi geri cagirimlardir (testte duz scriptblock olabilir).
# Bir kurulum sonucunu gunluge yazar, sayaclari gunceller. Basariliysa $true.
function Write-GuiKurulumSonucu {
    param($Sonuc, [scriptblock]$Log)
    $ad = $Sonuc.Ad
    $sonMetin = switch ($Sonuc.Durum) { 'Kuruldu' { '✓ Kuruldu' } 'Guncellendi' { '✓ Güncellendi' } 'Atlandi' { '✓ Zaten güncel' } default { '✗ ' + $Sonuc.Mesaj } }
    if ($Script:UI.Liste) { Set-GuiCanliDurum -Id $Sonuc.Id -Metin $sonMetin }
    $ek = if ($Sonuc.YenidenBaslat) { '  (yeniden başlatma gerekiyor)' } else { '' }
    if ($Sonuc.YenidenBaslat) { $Script:GuiYenidenBaslatGerekli = $true }
    switch ($Sonuc.Durum) {
        'Atlandi' {
            & $Log "  $ad - $($Sonuc.Mesaj)" 'Yellow'
            Write-OturumLog -Islem 'ATLANDI' -Detay "$($Sonuc.Id) - $($Sonuc.Mesaj)"
            $Script:Ozet.Atlandi++
            return $false
        }
        'Guncellendi' {
            & $Log "  $ad - güncellendi$ek" 'LimeGreen'
            # Eski surum kaydedilir: gerekirse "Onceki surume don" ile geri kurulur
            $surumEk = $null
            if ($Script:GuiGuncellemeler -and $Script:GuiGuncellemeler.Contains([string]$Sonuc.Id)) {
                $g = $Script:GuiGuncellemeler[[string]$Sonuc.Id]
                $surumEk = @{ Eski = $g.Mevcut; Yeni = $g.Yeni }
            }
            elseif ($Script:GuiKurulu -and $Script:GuiKurulu.ContainsKey([string]$Sonuc.Id)) { $surumEk = @{ Eski = $Script:GuiKurulu[[string]$Sonuc.Id] } }
            Write-OturumLog -Islem 'GUNCELLENDI' -Detay $Sonuc.Id -Ek $surumEk
            $Script:Ozet.Guncellendi++
            return $true
        }
        'Kuruldu' {
            & $Log "  $ad - kuruldu$ek" 'LimeGreen'
            Write-OturumLog -Islem 'KURULDU' -Detay $Sonuc.Id
            $Script:Ozet.Kuruldu++
            return $true
        }
        default {
            $kodMetni = if ($Sonuc.Kod) { " [0x$(ConvertTo-KodHex $Sonuc.Kod)]" } else { '' }
            & $Log "  $ad - KURULAMADI: $($Sonuc.Mesaj)$kodMetni" 'Tomato'
            Write-OturumLog -Islem 'HATA' -Detay "$($Sonuc.Id) - $($Sonuc.Mesaj)$kodMetni"
            $Script:Ozet.Hata++
            if ($null -ne $Script:GuiSonHatalar) { $Script:GuiSonHatalar.Add("${ad}: $($Sonuc.Mesaj)") }
            return $false
        }
    }
}

function Invoke-GuiKurulumDongusu {
    param([string[]]$Idler, [scriptblock]$Log, [scriptblock]$Ilerleme)

    $w = Get-WingetYolu
    $basarili = New-Object System.Collections.Generic.List[string]
    $Script:GuiKurulumLog = $Log
    try {
        if ($Script:GuiParalel -and $Idler.Count -gt 1 -and $Script:BetikYolu) {
            foreach ($id in @(Invoke-GuiParalelKurulum -Idler $Idler -WingetYolu $w -Log $Log -Ilerleme $Ilerleme)) { $basarili.Add($id) }
            return $basarili.ToArray()
        }
        $i = 0
        foreach ($id in $Idler) { Set-GuiCanliDurum -Id $id -Metin 'Sırada' }
        # winget'in canli ciktisi: satirdaki durum + genel ilerleme cubugu
        $Script:GuiAdimToplam = [Math]::Max($Idler.Count, 1)
        Set-GuiSurecIzleyici
        foreach ($id in $Idler) {
            if ($Script:GuiIptal) { & $Log 'Kullanıcı tarafından durduruldu.' 'Yellow'; break }
            $ad = Get-AdByIdGui -Id $id
            & $Ilerleme $i $Idler.Count $ad
            $Script:GuiAdim = $i
            $Script:GuiAktifId = $id
            $Script:GuiAktifAd = $ad
            Set-GuiCanliDurum -Id $id -Metin 'Başlıyor...'
            $i++
            & $Log "İşleniyor ($i/$($Idler.Count)): $ad" 'Cyan'
            $sonuc = Install-TekUygulama -WingetYolu $w -Id $id -Ad $ad
            if ($Script:GuiHemenDurduruldu) { $sonuc.Durum = 'Hata'; $sonuc.Mesaj = 'Kullanıcı durdurdu (kurulum yarıda kesildi).' }
            if (Write-GuiKurulumSonucu -Sonuc $sonuc -Log $Log) { $basarili.Add($id) }
        }
        & $Ilerleme $i $Idler.Count ''
    }
    finally {
        $Script:GuiKurulumLog = $null
        $Script:SurecIlerleme = $null
        # Durdurulunca baslamamis olanlarin "Sirada" yazisi kalmasin
        foreach ($k in @($Script:GuiCanliDurum.Keys)) { if ($Script:GuiCanliDurum[$k] -eq 'Sırada') { Set-GuiCanliDurum -Id $k -Metin '' } }
    }
    return $basarili.ToArray()
}

# Listede bir uygulamanin durum sutununa canli metin yazar ('' = kaldir)
function Set-GuiCanliDurum {
    param([string]$Id, [string]$Metin)
    if (-not $Id) { return }
    if ($Metin) { $Script:GuiCanliDurum[$Id] = $Metin } else { [void]$Script:GuiCanliDurum.Remove($Id) }
    $lv = $Script:UI.Liste
    if (-not $lv) { return }
    if ($Script:GuiMod -ne 'Uzman' -and $Script:UI.Kartlar -and $Metin) {
        foreach ($kart in $Script:UI.Kartlar.Kartlar) {
            if ($kart.Id -eq $Id) {
                $kart.Durum = $Metin
                if ($Metin.StartsWith('✓')) { $kart.Tur = 2; $kart.Dugme = 'Tamam' }
                elseif ($Metin.StartsWith('✗')) { $kart.Tur = 0; $kart.Dugme = 'Tekrar dene' }
                else { $kart.Tur = 4; $kart.Dugme = 'Bekleyin...' }
                $Script:UI.Kartlar.Invalidate()
                break
            }
        }
    }
    foreach ($li in $lv.Items) {
        if ([string]$li.Tag -eq $Id) {
            if ($Metin) { $li.SubItems[2].Text = $Metin }
            $lv.Invalidate($li.Bounds)
            break
        }
    }
}

# Uzman: ayni anda en fazla 3 kurulum. Her kurulum ayri bir (gizli)
# Windows PowerShell surecinde, bu script'in Install-TekUygulama
# fonksiyonuyla yapilir. "Baska kurulum suruyor" hatasi alanlar
# sonunda sirayla yeniden denenir.
function Invoke-GuiParalelKurulum {
    param([string[]]$Idler, [string]$WingetYolu, [scriptblock]$Log, [scriptblock]$Ilerleme, [int]$EnFazla = 3)

    $basarili = New-Object System.Collections.Generic.List[string]
    $kuyruk = New-Object System.Collections.Generic.Queue[string]
    foreach ($id in $Idler) { $kuyruk.Enqueue($id) }
    $calisan = New-Object System.Collections.Generic.List[object]
    $cakisan = New-Object System.Collections.Generic.List[string]
    $toplam = $Idler.Count
    $biten = 0
    $betik = $Script:BetikYolu -replace "'", "''"
    $wYol = $WingetYolu -replace "'", "''"
    $guncelle = if ($Script:KuruluysaGuncelle) { '$true' } else { '$false' }
    & $Log "Paralel kurulum: $toplam uygulama, aynı anda en fazla $EnFazla." 'Cyan'
    foreach ($id in $Idler) { Set-GuiCanliDurum -Id $id -Metin 'Sırada' }

    while ($kuyruk.Count -gt 0 -or $calisan.Count -gt 0) {
        if ($Script:GuiIptal -and $kuyruk.Count -gt 0) {
            & $Log "Durduruldu: sıradaki $($kuyruk.Count) uygulama başlatılmayacak." 'Yellow'
            $kuyruk.Clear()
        }
        while ($calisan.Count -lt $EnFazla -and $kuyruk.Count -gt 0) {
            $id = $kuyruk.Dequeue()
            $ad = Get-AdByIdGui -Id $id
            # Cikti UTF-8: yoksa Turkce harfler '?' olarak gelir
            $komut = "[Console]::OutputEncoding = [Text.Encoding]::UTF8; . '$betik'; `$Script:KuruluysaGuncelle = $guncelle; " +
            "`$r = Install-TekUygulama -WingetYolu '$wYol' -Id '$($id -replace "'", "''")' -Ad '$($ad -replace "'", "''")'; " +
            "'SONUC:' + (`$r | ConvertTo-Json -Compress)"
            $b64 = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($komut))
            $p = Start-GizliSurec -Dosya $Script:WinPowerShell -Argumanlar @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $b64)
            [void]$Script:GuiAktifSurecler.Add($p)
            $calisan.Add([pscustomobject]@{ Id = $id; Ad = $ad; Surec = $p })
            & $Log "Başladı: $ad" 'Cyan'
            Set-GuiCanliDurum -Id $id -Metin 'Kuruluyor... (paralel)'
        }
        # NOT: @($calisan) KULLANILMAZ - 5.1'de List[object]'i @() ile sarmak
        # "Argument types do not match" hatasi verir ve dongu hic bitmez.
        for ($ci = $calisan.Count - 1; $ci -ge 0; $ci--) {
            $c = $calisan[$ci]
            if (-not $c.Surec.HasExited) { continue }
            $c.Surec.WaitForExit()
            [void]$Script:GuiAktifSurecler.Remove($c.Surec)
            $calisan.RemoveAt($ci)
            $biten++
            & $Ilerleme $biten $toplam $c.Ad
            $sonuc = $null
            try {
                $satir = @(ConvertTo-CiktiSatirlari $c.Surec.CiktiGorevi.Result | Where-Object { $_ -like 'SONUC:*' }) | Select-Object -Last 1
                if ($satir) { $sonuc = $satir.Substring(6) | ConvertFrom-Json }
            }
            catch { }
            if (-not $sonuc) {
                $sonuc = [pscustomobject]@{ Id = $c.Id; Ad = $c.Ad; Durum = 'Hata'; Mesaj = 'Kurulum süreci yarıda kesildi.'; Kod = 0; YenidenBaslat = $false }
            }
            if ($sonuc.Durum -eq 'Hata' -and $Script:CakismaKodlari -contains (ConvertTo-KodHex $sonuc.Kod)) {
                & $Log "  $($c.Ad) - başka kurulumla çakıştı, sonra sırayla denenecek." 'Orange'
                $cakisan.Add($c.Id)
                continue
            }
            if (Write-GuiKurulumSonucu -Sonuc $sonuc -Log $Log) { $basarili.Add($c.Id) }
        }
        if ($Script:Pompa) { & $Script:Pompa }
        Start-Sleep -Milliseconds 100
    }

    foreach ($id in $cakisan) {
        if ($Script:GuiIptal) { break }
        $ad = Get-AdByIdGui -Id $id
        & $Log "Sırayla yeniden deneniyor: $ad" 'Cyan'
        $sonuc = Install-TekUygulama -WingetYolu $WingetYolu -Id $id -Ad $ad
        if (Write-GuiKurulumSonucu -Sonuc $sonuc -Log $Log) { $basarili.Add($id) }
    }
    return $basarili.ToArray()
}

# winget'in canli ciktisini satir durumuna ve ilerleme cubuguna baglar. winget cogu
# zaman yuzde vermez (yalniz "indiriliyor / dogrulandi / kuruluyor"); o sirada
# cubuk dolu ya da bos durmak yerine kayarak ilerler.
function Set-GuiSurecIzleyici {
    $Script:SurecIlerleme = {
        param($b)
        Set-GuiCanliDurum -Id $Script:GuiAktifId -Metin $b.Metin
        if ($b.Yuzde -gt 0 -and $b.Yuzde -lt 100) {
            $Script:GuiBelirsiz = $false
            Set-GuiIlerleme (100.0 * ($Script:GuiAdim + $b.Yuzde / 100.0) / $Script:GuiAdimToplam)
        }
        else { $Script:GuiBelirsiz = $true }
        $Script:UI.Durum.Text = "$($Script:GuiAktifAd): $($b.Metin)"
    }
}

function Invoke-GuiKaldirmaDongusu {
    param([string[]]$Idler, [scriptblock]$Log, [scriptblock]$Ilerleme)

    $w = Get-WingetYolu
    $basarili = New-Object System.Collections.Generic.List[string]
    $i = 0
    foreach ($id in $Idler) { Set-GuiKaldirmaDurumu -Id $id -Metin 'Sırada' }
    foreach ($id in $Idler) {
        if ($Script:GuiIptal) { & $Log 'Kullanıcı tarafından durduruldu.' 'Yellow'; break }
        $ad = Get-AdByIdGui -Id $id
        & $Ilerleme $i $Idler.Count $ad
        $i++
        & $Log "Kaldırılıyor ($i/$($Idler.Count)): $ad" 'Cyan'
        Set-GuiKaldirmaDurumu -Id $id -Metin 'Kaldırılıyor...'
        $Script:GuiBelirsiz = $true
        $kaldirKod = Invoke-Winget -WingetYolu $w -Argumanlar @('uninstall', '--id', $id, '-e', '--silent', '--accept-source-agreements')
        $kod = Invoke-Winget -WingetYolu $w -Argumanlar @('list', '--id', $id, '-e')
        if ($kod -ne 0) {
            $ek = if ($Script:YenidenBaslatmaKodlari -contains (ConvertTo-KodHex $kaldirKod)) { $Script:GuiYenidenBaslatGerekli = $true; '  (yeniden başlatma gerekiyor)' } else { '' }
            & $Log "  $ad - kaldırıldı$ek" 'LimeGreen'
            Write-OturumLog -Islem 'KALDIRILDI' -Detay $id
            $Script:Ozet.Kaldirildi++
            $basarili.Add($id)
            Set-GuiKaldirmaDurumu -Id $id -Metin '✓ Kaldırıldı'
        }
        else {
            # Kart eski haline doner: "Tekrar dene" dugmesi kurulum baslatacagi icin ✗ yazilmaz
            Set-GuiKaldirmaDurumu -Id $id -Metin ''
            $sebep = if ($kaldirKod -ne 0) { Get-WingetHataAciklamasi $kaldirKod } else { 'Uygulama hâlâ listede görünüyor.' }
            & $Log "  $ad - KALDIRILAMADI: $sebep (Ayarlar > Uygulamalar'dan da deneyebilirsiniz)" 'Tomato'
            Write-OturumLog -Islem 'HATA - kaldirilamadi' -Detay "$id - $sebep"
            $Script:Ozet.Hata++
        }
    }
    & $Ilerleme $i $Idler.Count ''
    # Durdurulduysa sirada kalanlar temizlenir
    foreach ($id in $Idler) { foreach ($k in @($id, $Script:GuiKaldirmaEsi[$id])) { if ($k -and $Script:GuiCanliDurum[$k] -eq 'Sırada') { Set-GuiCanliDurum -Id $k -Metin '' } } }
    return $basarili.ToArray()
}

# Adindan eslesen uygulamada ekrandaki kimlik ile kaldirilan kimlik farkli olabilir
$Script:GuiKaldirmaEsi = @{}
function Set-GuiKaldirmaDurumu {
    param([string]$Id, [string]$Metin)
    Set-GuiCanliDurum -Id $Id -Metin $Metin
    if ($Script:GuiKaldirmaEsi[$Id]) { Set-GuiCanliDurum -Id $Script:GuiKaldirmaEsi[$Id] -Metin $Metin }
    # Durum silinince kart/satir hemen eski haline donsun
    if (-not $Metin) { Update-GuiListe }
}

# --- Arayuz yardimcilari ------------------------------------------

function Write-GuiLog {
    param([string]$Metin, [string]$Renk = 'LightGray')
    $rtb = $Script:UI.Log
    if (-not $rtb) { return }
    $zaman = Get-Date -Format 'HH:mm:ss'
    $rtb.SelectionStart = $rtb.TextLength
    $rtb.SelectionLength = 0
    $rtb.SelectionColor = Get-GuiLogRengi $Renk
    $rtb.AppendText("[$zaman] $Metin`n")
    if ($null -ne $Script:UI.LogKayit) { $Script:UI.LogKayit.Add(@{ Metin = "[$zaman] $Metin`n"; Renk = $Renk }) }
    $rtb.SelectionColor = $rtb.ForeColor
    $rtb.ScrollToCaret()
    # Gunluk kapaliyken son satir basligin yaninda gorunur
    if ($Script:GuiMod -eq 'Uzman' -and -not $Script:GuiGunlukAcik -and $Script:UI.GunlukBaslik) { $Script:UI.GunlukBaslik.Text = "▸  GÜNLÜK      $Metin" }
}

# Alttaki gunluk alanini ac/kapat (tercih ayarlara kaydedilir)
$Script:GuiGunlukAcik = $true
$Script:GuiGunlukTercih = $null
function Update-GuiAltYukseklik {
    $u = $Script:UI
    if (-not $u.Alt -or -not $u.Bar) { return }
    if ($Script:GuiMod -ne 'Uzman' -and $u.Kartlar) {
        $u.Bar.Visible = [bool]$Script:GuiMesgul
        $u.Log.Visible = $false
        $u.GunlukBaslik.Text = ''
        $u.Alt.Height = $u.GunlukBaslik.Height + $(if ($Script:GuiMesgul) { $u.Bar.Height } else { 0 })
        return
    }
    $u.Bar.Visible = $true
    $u.Log.Visible = $true
    if ($Script:GuiGunlukAcik) {
        # Kucuk pencerede gunluk kisalir, tabloya yer kalir
        $u.Alt.Height = if ($u.Form) { [Math]::Min(250, [Math]::Max(170, $u.Form.ClientSize.Height - 460)) } else { 250 }
        $u.GunlukBaslik.Text = '▾  GÜNLÜK'
    }
    else {
        $u.Alt.Height = $u.Bar.Height + $u.GunlukBaslik.Height
        $son = ''
        $satirlar = $u.Log.Lines
        for ($i = $satirlar.Count - 1; $i -ge 0; $i--) { if ($satirlar[$i].Trim()) { $son = $satirlar[$i] -creplace '^\[\d\d:\d\d:\d\d\]\s*', ''; break } }
        $u.GunlukBaslik.Text = "▸  GÜNLÜK      $son"
    }
}

function Switch-GuiGunluk {
    if ($Script:GuiMod -ne 'Uzman') { return }
    $Script:GuiGunlukAcik = -not $Script:GuiGunlukAcik
    $Script:GuiGunlukTercih = $Script:GuiGunlukAcik
    Set-Ayar -Ad 'GunlukAcik' -Deger $Script:GuiGunlukAcik
    Update-GuiAltYukseklik
}

function Invoke-GuiGuvenli {
    param([scriptblock]$Is)
    try { & $Is }
    catch {
        try { Write-GuiLog "BEKLENMEYEN HATA: $($_.Exception.Message)" 'Tomato' } catch { }
        try { Set-GuiMesgul $false } catch { }
    }
}

function Update-GuiSayac {
    $n = $Script:GuiSecili.Count
    $Script:UI.Sayac.Text = if ($n -eq 0) { 'Seçim yok' } else { "$n uygulama seçili" }
    # "Tumunu sec" dugmesi: listedekilerin hepsi isaretliyse "Secimi kaldir" olur
    $b = $Script:UI.KatSec
    if ($b) { $b.Text = if (Test-GuiListeTumuSecili) { 'Seçimi kaldır' } else { 'Tümünü seç' } }
}

function Test-GuiListeTumuSecili {
    $lv = $Script:UI.Liste
    if (-not $lv -or $lv.Items.Count -eq 0) { return $false }
    foreach ($li in $lv.Items) { if (-not $li.Checked) { return $false } }
    return $true
}

# Ozel ilerleme cubugu: yuzde (0-100) ya da belirsiz (animasyonlu) kayan blok
function Set-GuiIlerleme {
    param([double]$Yuzde)
    $k = $Script:UI.IlerlemeKap
    $d = $Script:UI.IlerlemeDolu
    if (-not $k -or -not $d) { return }
    $oran = [Math]::Max(0.0, [Math]::Min(100.0, $Yuzde))
    $d.Left = 0
    $d.Width = [int]($oran / 100.0 * $k.ClientSize.Width)
    $Script:GuiIlerlemeYuzde = $oran
    if ($Script:UI.IlerlemeBilgi) { $Script:UI.IlerlemeBilgi.Invalidate() }
}

function Update-GuiBelirsiz {
    $k = $Script:UI.IlerlemeKap
    $d = $Script:UI.IlerlemeDolu
    if (-not $k -or -not $d) { return }
    $gen = [int]($k.ClientSize.Width * 0.25)
    $tur = 1600
    $t = [Math]::Abs([Environment]::TickCount % $tur)
    $d.Width = $gen
    $d.Left = [int]($t / $tur * ($k.ClientSize.Width + $gen)) - $gen
}

function Set-GuiMesgul {
    param([bool]$Mesgul)
    $Script:GuiMesgul = $Mesgul
    # Liste, kategori ve arama kutusu bilerek kilitlenmez (kilitli kontrol soluk/gri gorunur)
    foreach ($ad in 'Kur', 'Kaldir', 'TumunuGuncelle', 'Yenile', 'KatSec', 'Temizle', 'KonsolBtn', 'Ara', 'Paketler', 'ModBtn', 'Sihirbaz', 'KolaySihirbaz', 'KolayMod', 'SecimBtn') {
        if ($Script:UI.ContainsKey($ad)) { $Script:UI[$ad].Enabled = -not $Mesgul }
    }
    $Script:UI.Durdur.Enabled = $Mesgul
    if ($Script:UI.Detay -and $Script:UI.Detay.Visible) {
        if ($Mesgul) { foreach ($d in 'Kur', 'Kaldir', 'Sabit') { $Script:UI.DetayOgeleri[$d].Enabled = $false } }
        else { $Script:UI.DetayOgeleri.Sabit.Enabled = $true; Update-GuiDetay }
    }
    # Durdur yalnizca bir islem surerken gorunur
    $Script:UI.Durdur.Visible = $Mesgul
    # Mesgulken alt cubukta islem bilgisi gorunur, ustteki durum yazisi gizlenir
    if ($Script:UI.IlerlemeBilgi) {
        $Script:UI.Sayac.Visible = -not $Mesgul
        $Script:UI.Temizle.Visible = -not $Mesgul
        if ($Script:UI.SecimBtn) { $Script:UI.SecimBtn.Visible = (-not $Mesgul) -and ($Script:GuiMod -eq 'Uzman') }
        $Script:UI.IlerlemeBilgi.Visible = $Mesgul
        $Script:UI.Durum.Visible = -not $Mesgul
        if ($Mesgul) { $Script:GuiIlerlemeYuzde = 0; $Script:GuiIlerlemeAdimMetni = ''; $Script:UI.IlerlemeBilgi.Invalidate() }
    }
    if (-not $Mesgul) {
        $Script:UI.Durdur.Text = 'Durdur'
        $Script:GuiBelirsiz = $false
        Set-GuiIlerleme 0
        $Script:UI.Durum.Text = ''
    }
    if ($Script:UI.Kartlar) {
        $Script:UI.Kartlar.Kilitli = $Mesgul
        $Script:UI.Kartlar.Invalidate()
        Update-GuiKolayCubugu
        if ($Script:GuiMod -ne 'Uzman') { Update-GuiAltYukseklik }
    }
}

function Update-GuiKolonlar {
    param([int]$ListeGenisligi = 0)
    $lv = $Script:UI.Liste
    if (-not $lv -or $lv.Columns.Count -lt 3) { return }
    # Dikey kaydirma cubugunun yeri her zaman ayrilir: liste dolunca cubuk
    # belirdiginde sutunlar tasip yatay kaydirma cubugu cikarmasin
    $lg = if ($ListeGenisligi -gt 0) { $ListeGenisligi } else { $lv.Width }
    $w = $lg - [System.Windows.Forms.SystemInformation]::VerticalScrollBarWidth
    if ($w -lt 300) { return }
    if ($Script:GuiMod -eq 'Uzman' -and $lv.Columns.Count -ge 6) {
        $lv.Columns[1].Text = 'Paket kimliği'
        # Dar listede kimlik ve kaynak gizlenir (kimlik ayrinti panelinde yazar)
        $oranlar = if ($w -lt 800) { @{ 0 = 0.42; 1 = 0.0; 3 = 0.18; 4 = 0.18; 5 = 0.0 } }
        else { @{ 0 = 0.27; 1 = 0.27; 3 = 0.12; 4 = 0.12; 5 = 0.08 } }
        $kalan = $w - 2
        foreach ($i in $oranlar.Keys) { $g = [int]($w * $oranlar[$i]); $lv.Columns[$i].Width = $g; $kalan -= $g }
        $lv.Columns[2].Width = $kalan
        return
    }
    else {
        # Kolay modda teknik "paket kimligi" yerine kisa Turkce aciklama
        $c0 = [int]($w * 0.36)
        $c1 = [int]($w * 0.36)
        $lv.Columns[1].Text = 'Ne işe yarar'
    }
    $lv.Columns[0].Width = $c0
    $lv.Columns[1].Width = $c1
    # Birkac piksel pay: yoksa yatay kaydirma cubugu cikar
    $lv.Columns[2].Width = $w - $c0 - $c1 - 2
}

# Uygulama adindan sonra gelen parca yalnizca surum / mimari / dil gibi ekler mi?
# "Opera Stable 110" -> Opera'dir; "Opera GX" ya da "Notion Calendar" baska uygulamadir.
function Test-GuiAdEki {
    param([string]$Ek)
    return ($Ek -cmatch '^(?>forwindows|windows|win|passwordsafe|professional|proplus|plus|standard|enterprise|business|student|home|ltsc|lts|edition|version|stable|preview|redistributable|additional|minimum|runtime|desktop|browser|music|machine|user|amd64|arm64|x64|x86|64bit|32bit|bit|enus|en|trtr|tr|dc|v|\d)*$')
}

function Test-GuiKayitEslesme {
    param([string]$Ad)
    $a = ConvertTo-GuiAnahtar $Ad
    if ($a.Length -lt 4) { return $false }
    foreach ($k in $Script:GuiKayitAnahtarlari) {
        # Onunde uretici adi olabilir ("oraclevmvirtualbox"); sonrasi yalnizca ek olmali
        $i = $k.IndexOf($a, [System.StringComparison]::Ordinal)
        if ($i -ge 0 -and (Test-GuiAdEki $k.Substring($i + $a.Length))) { return $true }
    }
    return $false
}
# Kimlik eslesmedigi halde winget'in "kurulu" diye listeledigi uygulamayi adindan bulur.
# Ozellikle Microsoft Store (MSIX) uygulamalari katalogdakinden farkli kimlikle gelir
# (orn. "MSIX\SpotifyAB.SpotifyMusic_..."), kayit defterinde de yoktur.
function Get-GuiAdEslesmesi {
    param([string]$Ad, [string]$Id)
    if (-not $Script:GuiKuruluAdlari -or $Script:GuiKuruluAdlari.Count -eq 0) { return $null }
    $adaylar = New-Object System.Collections.Generic.List[string]
    if ($Id -and $Script:KuruluAdTakmaAdlari.ContainsKey($Id)) { $adaylar.Add($Script:KuruluAdTakmaAdlari[$Id]) }
    $temiz = ($Ad -replace '\s*\([^)]*\)', '').Trim()
    $tam = ConvertTo-GuiAnahtar $temiz
    if ($tam.Length -ge 5) { $adaylar.Add($tam) }
    # "Microsoft PowerToys" -> "powertoys"; cok kisa kalanlar (Teams gibi) yanlis eslesir, atlanir
    $sade = ($temiz -replace '^(Microsoft|Adobe|Google|Mozilla)\s+', '')
    if ($sade -ne $temiz) { $k = ConvertTo-GuiAnahtar $sade; if ($k.Length -ge 6) { $adaylar.Add($k) } }
    $takma = if ($Id) { $Script:KuruluAdTakmaAdlari[$Id] } else { $null }
    foreach ($aday in $adaylar) {
        # once birebir ad, yoksa bu adin surum/mimari ekli en kisa hali
        $bulunan = if ($Script:GuiKuruluAdlari.ContainsKey($aday)) { $aday }
        else { @($Script:GuiKuruluAdlari.Keys | Where-Object { $_.StartsWith($aday) -and ((Test-GuiAdEki $_.Substring($aday.Length)) -or (ConvertTo-GuiAnahtar (($Script:GuiKuruluAdlari[$_].Ad -split '\s[-–—]\s')[0])) -ceq $aday) } | Sort-Object Length)[0] }
        if ($bulunan) {
            $k = $Script:GuiKuruluAdlari[$bulunan]
            return [pscustomobject]@{ Surum = $k.Surum; Id = $k.Id; Ad = $k.Ad; TakmaAdla = ($aday -eq $takma) }
        }
    }
    return $null
}

# ------------------------------------------------------------------
# Kolay mod: kartlar. Icerik ve durum gizli listeden alinir; boylece
# suzme ve "kurulu mu" mantigi iki modda ayni kalir.
# ------------------------------------------------------------------
$Script:GuiKolayKategori = '__ONERILEN__'
$Script:OnerilenIdler = @('Google.Chrome', 'Mozilla.Firefox', 'VideoLAN.VLC', '7zip.7zip', 'Adobe.Acrobat.Reader.64-bit', '9NKSQGP7F2NH', 'Zoom.Zoom',
    'Discord.Discord', 'Spotify.Spotify', 'Valve.Steam', 'TheDocumentFoundation.LibreOffice', 'RARLab.WinRAR')
$Script:KolayKategoriler = @(
    @('__ONERILEN__', 'Önerilen'), @('__GRUP__Tarayicilar+Iletisim', 'İnternet'), @('__GRUP__Ofis ve Verimlilik', 'Ofis'),
    @('__GRUP__Medya', 'Medya'), @('__GRUP__Oyun ve Eglence', 'Oyun'), @('__GRUP__Guvenlik ve Sifre+Bulut ve Senkronizasyon', 'Güvenlik'),
    @('', 'Tümü'), @('__KURULU__', 'Kurulu'), @('__GUNCELLEME__', 'Güncellemeler'))

function Set-GuiKolayKategori {
    param([string]$Anahtar)
    $Script:GuiKolayKategori = $Anahtar
    if ($Script:UI.Arama.Text) { $Script:UI.Arama.Text = '' }
    Update-GuiListe
    if ($Script:UI.Kartlar) { $Script:UI.Kartlar.Yenile($true) }
}

function Update-GuiKolayCubugu {
    $u = $Script:UI
    if (-not $u.Cipler) { return }
    $n = $Script:GuiGuncellemeler.Count
    foreach ($b in $u.Cipler) {
        $secili = ([string]$b.Tag -eq $Script:GuiKolayKategori) -and -not $u.Arama.Text.Trim()
        $b.BackColor = if ($secili) { [WyTema]::Vurgu } else { [WyTema]::Yuzey2 }
        $b.ForeColor = if ($secili) { [System.Drawing.Color]::White } else { [WyTema]::Yazi }
        if ([string]$b.Tag -eq '__GUNCELLEME__') { $b.Visible = ($n -gt 0) }
        $b.Invalidate()
    }
    $u.GuncelleBtn.Text = if ($n -gt 0) { "Bilgisayarımı güncelle ($n)" }
    elseif ($Script:GuiGuncellemeDurumu -eq 'Tamam') { '✓  Her şey güncel' }
    elseif ($Script:GuiGuncellemeDurumu -eq 'Hata') { 'Güncelleme denetlenemedi' }
    else { 'Güncellemeler denetleniyor…' }
    $u.GuncelleBtn.Enabled = ($n -gt 0) -and -not $Script:GuiMesgul
}

function Update-GuiKartlar {
    $u = $Script:UI
    $k = $u.Kartlar
    if (-not $k) { return }
    $k.Kartlar.Clear()
    $kurulular = ($Script:GuiKolayKategori -eq '__KURULU__')
    foreach ($li in $u.Liste.Items) {
        $id = [string]$li.Tag
        $kart = New-Object WyKart
        $kart.Id = $id
        $kart.Ad = $li.Text
        $kart.Aciklama = $li.SubItems[1].Text
        $durum = $li.SubItems[2].Text
        if ($Script:GuiCanliDurum.ContainsKey($id)) {
            $kart.Durum = $durum
            if ($durum.StartsWith('✓')) { $kart.Tur = 2; $kart.Dugme = 'Tamam' }
            elseif ($durum.StartsWith('✗')) { $kart.Tur = 0; $kart.Dugme = 'Tekrar dene' }
            else { $kart.Tur = 4; $kart.Dugme = 'Bekleyin...' }
        }
        elseif ($durum.StartsWith('Güncelleme')) { $kart.Tur = 1; $kart.Dugme = 'Güncelle'; $kart.Durum = $durum }
        elseif ($durum.StartsWith('Kurulu?')) { $kart.Tur = 0; $kart.Dugme = 'Kur'; $kart.Durum = 'Kurulu olabilir' }
        elseif ($durum.StartsWith('Kurulu') -or $durum.StartsWith('Sabit') -or $kurulular) {
            $kart.Durum = $durum
            if ($kurulular) { $kart.Tur = 3; $kart.Dugme = 'Kaldır' } else { $kart.Tur = 2; $kart.Dugme = '✓  Kurulu' }
        }
        $kart.Rozet = Get-GuiRozetRengi -Id $id
        $simge = Get-GuiSimge -Id $id -Ad $li.Text
        if ($simge) { $kart.Simge = $simge }
        $k.Kartlar.Add($kart)
    }
    $k.BosMetin = if ($u.Arama.Text.Trim()) { 'Listede yok. "Daha fazla bul" düğmesine basın.' }
    elseif ($kurulular) { 'Kurulu uygulamalar taranıyor...' } else { 'Burada uygulama yok.' }
    $k.Kilitli = [bool]$Script:GuiMesgul
    $k.Yenile($false)
}

# Internetten gelen logolar kartlara da islensin
function Update-GuiKartSimgeleri {
    $k = $Script:UI.Kartlar
    if (-not $k) { return }
    foreach ($kart in $k.Kartlar) {
        $s = Get-GuiSimge -Id $kart.Id -Ad $kart.Ad
        if ($s) { $kart.Simge = $s }
    }
    $k.Invalidate()
}
function Update-GuiListe {
    $lv = $Script:UI.Liste
    $kat = ''
    $idx = $Script:UI.Kategoriler.SelectedIndex
    if ($idx -ge 0 -and $idx -lt $Script:GuiKatAnahtarlari.Count) { $kat = $Script:GuiKatAnahtarlari[$idx] }
    $kolay = ($Script:GuiMod -ne 'Uzman') -and $Script:UI.Kartlar
    if ($kolay) { $kat = $Script:GuiKolayKategori }
    $filtre = $Script:UI.Arama.Text.Trim()
    $ogeler = @(Get-GuiGorunenOgeler -Kategori $kat -Filtre $filtre)

    $Script:GuiYukleniyor = $true
    try {
        $lv.BeginUpdate()
        $lv.Items.Clear()
        foreach ($o in $ogeler) {
            $gorunenAd = if ($Script:GuiFavoriler -and $Script:GuiFavoriler.Contains([string]$o.Id)) { "★ $($o.Ad)" } else { [string]$o.Ad }
            $li = New-Object System.Windows.Forms.ListViewItem($gorunenAd)
            $ikinci = [string]$o.Id
            if ($Script:GuiMod -ne 'Uzman') {
                $ikinci = if ($Script:UygulamaAciklamalari.ContainsKey($ikinci)) { $Script:UygulamaAciklamalari[$ikinci] }
                elseif ($kat -eq '__KURULU__') { 'Bilgisayarınızda kurulu' }
                elseif ($o.Kaynak -eq 'msstore') { 'Microsoft Store uygulaması' } elseif ($o.Kaynak) { 'winget kataloğundan' } else { '' }
            }
            [void]$li.SubItems.Add($ikinci)
            $durum = ''
            if ($Script:GuiCanliDurum.ContainsKey([string]$o.Id)) {
                $durum = $Script:GuiCanliDurum[[string]$o.Id]
            }
            elseif ($Script:GuiSabitler.Contains([string]$o.Id) -and $Script:GuiKurulu.ContainsKey($o.Id)) {
                $v = $Script:GuiKurulu[$o.Id]
                $durum = if ($v) { "Sabit  v$v  (güncelleme yok sayılıyor)" } else { 'Sabit  (güncelleme yok sayılıyor)' }
            }
            elseif ($Script:GuiGuncellemeler.Contains([string]$o.Id)) {
                $g = $Script:GuiGuncellemeler[[string]$o.Id]
                $durum = if ($g.Mevcut) { "Güncelleme var  $($g.Mevcut) → $($g.Yeni)" } else { "Güncelleme var  → $($g.Yeni)" }
            }
            elseif ($Script:GuiKurulu.ContainsKey($o.Id)) {
                $durum = 'Kurulu'
                if ($Script:GuiKurulu[$o.Id]) { $durum = "Kurulu  v$($Script:GuiKurulu[$o.Id])" }
            }
            elseif ($adEsl = Get-GuiAdEslesmesi -Ad ([string]$o.Ad) -Id ([string]$o.Id)) {
                $durum = if ($adEsl.Surum) { "Kurulu  v$($adEsl.Surum)" } else { 'Kurulu' }
            }
            elseif (Test-GuiKayitEslesme -Ad ([string]$o.Ad)) {
                $durum = if ($Script:GuiMod -eq 'Uzman') { 'Kurulu? (winget dışı)' } else { 'Kurulu? (muhtemelen)' }
            }
            $mevcut = ''; $yeni = ''
            if ($Script:GuiMod -eq 'Uzman') {
                if ($Script:GuiKurulu.ContainsKey($o.Id)) { $mevcut = [string]$Script:GuiKurulu[$o.Id] }
                elseif ($durum.StartsWith('Kurulu  v')) { $mevcut = $durum.Substring(9) }
                if ($Script:GuiGuncellemeler.Contains([string]$o.Id)) { $yeni = [string]$Script:GuiGuncellemeler[[string]$o.Id].Yeni }
                # Surumler ayri sutunda: durum kisa kalir
                if (-not $Script:GuiCanliDurum.ContainsKey([string]$o.Id)) {
                    if ($durum.StartsWith('Güncelleme')) { $durum = 'Güncelleme var' }
                    elseif ($durum.StartsWith('Kurulu  v')) { $durum = 'Kurulu' }
                    elseif ($durum.StartsWith('Sabit')) { $durum = 'Sabit' }
                }
            }
            $kaynak = if ($o.Kaynak) { [string]$o.Kaynak } elseif ([string]$o.Id -cmatch '^[0-9A-Z]{12}$') { 'msstore' } elseif ([string]$o.Id -match '^(ARP|MSIX)\\') { 'yerel' } else { 'winget' }
            [void]$li.SubItems.Add($durum)
            [void]$li.SubItems.Add($mevcut)
            [void]$li.SubItems.Add($yeni)
            [void]$li.SubItems.Add($kaynak)
            $li.Tag = [string]$o.Id
            $li.Checked = $Script:GuiSecili.Contains([string]$o.Id)
            [void]$lv.Items.Add($li)
        }
    }
    finally {
        $lv.EndUpdate()
        $Script:GuiYukleniyor = $false
    }
    if ($kolay) { Update-GuiKolayCubugu; Update-GuiKartlar }
    if ($filtre) { $Script:UI.Baslik.Text = "Arama: '$filtre'   ·   $($ogeler.Count) sonuç" }
    elseif ($kolay) {
        $ad = 'Arama sonuçları'
        foreach ($kk in $Script:KolayKategoriler) { if ($kk[0] -eq $kat) { $ad = $kk[1] } }
        $Script:UI.Baslik.Text = "$ad   ·   $($ogeler.Count)"
    }
    elseif ($idx -ge 0) {
        $ham = [string]$Script:UI.Kategoriler.SelectedItem
        $Script:UI.Baslik.Text = ($ham -replace '\s*\(\d+\)$', '') + "   ·   $($ogeler.Count)"
    }
    Update-GuiSayac
    # Acik ayrinti paneli guncel kalsin (kurulum/kaldirma sonrasi)
    if ($Script:UI.Detay -and $Script:UI.Detay.Visible) { Update-GuiDetay }
}

function Update-GuiKuruluListesi {
    # Tarama gizli sureclerle yapilir; pencere bu sirada donmaz ama
    # cakisma olmasin diye islem dugmeleri kilitlenir.
    $zatenMesgul = $Script:GuiMesgul
    if (-not $zatenMesgul) { Set-GuiMesgul $true; $Script:GuiBelirsiz = $true }
    $Script:UI.Durum.Text = 'Kurulu uygulamalar taranıyor...'
    try {
        $harita = @{}
        $adlar = @{}
        $kuruluTum = @(Get-KuruluUygulamalar)
        foreach ($u in $kuruluTum) {
            if ($u.Id) { $harita[$u.Id] = $(if ($u.Versiyon -eq 'Unknown') { $null } else { $u.Versiyon }) }
            if ($u.Ad -and -not (Test-GuiSistemParcasi -Ad $u.Ad -Id $u.Id)) { $ak = ConvertTo-GuiAnahtar $u.Ad; if ($ak.Length -ge 4 -and -not $adlar.ContainsKey($ak)) { $adlar[$ak] = [pscustomobject]@{ Surum = $(if ($u.Versiyon -eq 'Unknown') { '' } else { [string]$u.Versiyon }); Id = [string]$u.Id; Ad = [string]$u.Ad } } }
        }
        $Script:GuiKurulu = $harita
        $Script:GuiKuruluAdlari = $adlar
        $Script:GuiKuruluListe = @(Get-GuiKuruluGosterimListesi -Uygulamalar $kuruluTum)
        Update-GuiKuruluKategorisi
        $Script:GuiKayitAnahtarlari = @(Get-KayitDefteriAnahtarlari)
        # Kurulu bilgisi gelir gelmez listeyi guncelle, guncellemeler sonra eklenir
        Update-GuiListe
        $Script:UI.Durum.Text = 'Güncellemeler kontrol ediliyor...'
        try { $Script:GuiGuncellemeler = Get-GuncellemeListesi -TamIdler ([string[]]@($harita.Keys)); $Script:GuiGuncellemeDurumu = 'Tamam' }
        catch { $Script:GuiGuncellemeler = [ordered]@{}; $Script:GuiGuncellemeDurumu = 'Hata' }
        Hide-GuiSabitGuncellemeler
        foreach ($g in @($Script:GuiGuncellemeler.Values)) {
            if ($g.Ad -and -not $Script:AdSozlugu.ContainsKey($g.Id)) { $Script:AdSozlugu[$g.Id] = $g.Ad }
        }
    }
    finally {
        if (-not $zatenMesgul) { Set-GuiMesgul $false }
    }
    $Script:UI.Durum.Text = ''
    Write-GuiLog "Kurulu uygulama taraması: $($Script:GuiKurulu.Count) winget kaydı, $($Script:GuiKayitAnahtarlari.Count) Programlar ve Özellikler girdisi." 'LightGray'
    $n = $Script:GuiGuncellemeler.Count
    if ($n -gt 0) {
        Write-GuiLog "$n uygulamanın güncellemesi var. Soldaki ""Güncelleme Var"" bölümünden seçip Kur'a basabilirsiniz." 'DeepSkyBlue'
    }
    else { Write-GuiLog 'Tüm uygulamalar güncel.' 'LimeGreen' }
    # Tarama bitti: basarili satirlar gercek durumunu gostersin, hatalar (✗) kalsin
    foreach ($k in @($Script:GuiCanliDurum.Keys)) { if (-not $Script:GuiCanliDurum[$k].StartsWith('✗')) { [void]$Script:GuiCanliDurum.Remove($k) } }
    Update-GuiGuncellemeKategorisi
    Update-GuiListe
}

function Add-GuiAramaKategorisi {
    $kutu = $Script:UI.Kategoriler
    $metin = "Arama Sonuçları ($($Script:GuiAramaSonuclari.Count))"
    $konum = [array]::IndexOf($Script:GuiKatAnahtarlari, '__ARAMA__')
    if ($konum -ge 0) {
        $kutu.Items[$konum] = $metin
    }
    else {
        $Script:GuiKatAnahtarlari = @($Script:GuiKatAnahtarlari) + '__ARAMA__'
        [void]$kutu.Items.Add($metin)
        $konum = $kutu.Items.Count - 1
    }
    $kutu.SelectedIndex = $konum
}

function New-GuiIlerlemeBlogu {
    param($Toplam)
    return [scriptblock]::Create('param($d, $t, $ad) $Script:GuiBelirsiz = $false; $max = [Math]::Max([int]$t, 1); $Script:GuiIlerlemeAdimMetni = if ([int]$t -gt 1 -and $ad) { "$([Math]::Min([int]$d + 1, [int]$t)) / $t" } else { $Script:GuiIlerlemeAdimMetni }; Set-GuiIlerleme (100.0 * [int]$d / $max); if ($ad) { $Script:UI.Durum.Text = "' + $Toplam + ': $ad" }')
}

# Uzman secenegi: kurulumdan once sistem geri yukleme noktasi
function New-GuiGeriYuklemeNoktasi {
    if (-not (Test-Yonetici)) {
        Write-GuiLog 'Geri yükleme noktası atlandı: script yönetici olarak çalışmıyor.' 'Orange'
        return
    }
    Write-GuiLog 'Geri yükleme noktası oluşturuluyor (biraz sürebilir)...' 'Cyan'
    $Script:UI.Durum.Text = 'Geri yükleme noktası oluşturuluyor...'
    $komut = "try { Checkpoint-Computer -Description 'WinDeck - kurulum oncesi' -RestorePointType APPLICATION_INSTALL -ErrorAction Stop -WarningVariable u 3>`$null; if (`$u) { 'UYARI:' + (`$u -join ' ') }; exit 0 } catch { 'HATA:' + `$_.Exception.Message; exit 1 }"
    $b64 = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($komut))
    $r = Invoke-PompaliSurec -Dosya $Script:WinPowerShell -Argumanlar @('-NoProfile', '-EncodedCommand', $b64)
    $mesaj = (@($r.Satirlar | Where-Object { $_ -match '^(UYARI|HATA):' }) -join ' ') -replace '^(UYARI|HATA):', ''
    if ($r.Kod -eq 0 -and -not $mesaj) { Write-GuiLog 'Geri yükleme noktası oluşturuldu.' 'LimeGreen' }
    elseif ($r.Kod -eq 0) { Write-GuiLog "Geri yükleme noktası: $mesaj (Windows 24 saatte bir nokta oluşturur)" 'Orange' }
    else { Write-GuiLog "Geri yükleme noktası oluşturulamadı: $mesaj" 'Tomato' }
}

# Bilinen uygulamalarin surec adlari (kimlikten tahmin edilemeyenler)
$Script:BilinenSurecler = @{
    'Microsoft.VisualStudioCode' = @('Code'); 'Microsoft.Edge' = @('msedge'); 'Microsoft.Teams' = @('ms-teams', 'Teams')
    'OBSProject.OBSStudio' = @('obs64'); '7zip.7zip' = @('7zFM'); 'Notepad++.Notepad++' = @('notepad++')
    'Telegram.TelegramDesktop' = @('Telegram'); 'Zoom.Zoom' = @('Zoom'); 'Valve.Steam' = @('steam', 'steamwebhelper')
    'EpicGames.EpicGamesLauncher' = @('EpicGamesLauncher'); 'Discord.Discord' = @('Discord'); 'Spotify.Spotify' = @('Spotify')
    'Google.Chrome' = @('chrome'); 'Mozilla.Firefox' = @('firefox'); 'Brave.Brave' = @('brave'); 'Opera.Opera' = @('opera')
    'Opera.OperaGX' = @('opera'); 'VideoLAN.VLC' = @('vlc'); 'Microsoft.PowerToys' = @('PowerToys'); 'GIMP.GIMP' = @('gimp-2.10', 'gimp')
    'Microsoft.Office' = @('WINWORD', 'EXCEL', 'POWERPNT', 'OUTLOOK'); 'Adobe.Acrobat.Reader.64-bit' = @('Acrobat', 'AcroRd32')
    'RARLab.WinRAR' = @('WinRAR'); 'Git.Git' = @(); 'Microsoft.AppInstaller' = @(); 'Microsoft.PowerShell' = @('pwsh')
    # Windows Terminal bu script'in kendi penceresi olabilir: asla kapatilmaz
    'Microsoft.WindowsTerminal' = @()
}

# Guncellenecek (zaten kurulu) uygulamalardan su an acik olanlari bulur.
# Bu script'in kendisini calistiran surecler (powershell, terminal) asla listelenmez.
function Get-GuiAcikUygulamalar {
    param([string[]]$Idler)
    $kendi = New-Object 'System.Collections.Generic.HashSet[int]'
    try {
        $tum = @{}
        foreach ($s in @(Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId -ErrorAction Stop)) { $tum[[int]$s.ProcessId] = [int]$s.ParentProcessId }
        $pidNo = $PID
        while ($pidNo -and $kendi.Add($pidNo) -and $tum.ContainsKey($pidNo)) { $pidNo = $tum[$pidNo] }
    }
    catch { [void]$kendi.Add($PID) }

    $surecler = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -ne 0 -and -not $kendi.Contains($_.Id) })
    $sonuc = New-Object System.Collections.Generic.List[object]
    foreach ($id in $Idler) {
        if (-not ($Script:GuiKurulu.ContainsKey($id) -or $Script:GuiGuncellemeler.Contains([string]$id))) { continue }
        $bilinen = $Script:BilinenSurecler.ContainsKey($id)
        $adaylar = if ($bilinen) { @($Script:BilinenSurecler[$id]) } else { @($id -split '\.' | Where-Object { $_.Length -ge 3 }) }
        if ($adaylar.Count -eq 0) { continue }
        $eslesen = @($surecler | Where-Object {
                $sa = $_.ProcessName
                $adaylar | Where-Object { [string]::Equals($sa, $_, [StringComparison]::OrdinalIgnoreCase) }
            })
        # Tahminle bulunanlarda yalnizca penceresi olan sureclere guven
        if (-not $bilinen) { $eslesen = @($eslesen | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero }) }
        if ($eslesen.Count -gt 0) { $sonuc.Add([pscustomobject]@{ Id = $id; Ad = (Get-AdByIdGui -Id $id); Surecler = $eslesen }) }
    }
    return [array]$sonuc
}

# Acik uygulamalari kapatir: once nazikce (pencereyi kapat), 5 sn sonra zorla.
function Close-GuiAcikUygulamalar {
    param($Liste)
    $hepsi = @($Liste | ForEach-Object { $_.Surecler } | Where-Object { $_ })
    foreach ($p in $hepsi) { try { if ($p.MainWindowHandle -ne [IntPtr]::Zero) { [void]$p.CloseMainWindow() } } catch { } }
    $bitis = [Environment]::TickCount + 5000
    while ([Environment]::TickCount -lt $bitis) {
        if (-not @($hepsi | Where-Object { try { -not $_.HasExited } catch { $false } })) { break }
        if ($Script:Pompa) { & $Script:Pompa }
        Start-Sleep -Milliseconds 100
    }
    foreach ($p in $hepsi) { try { if (-not $p.HasExited) { $p.Kill() } } catch { } }
    foreach ($u in $Liste) { Write-GuiLog "Kapatıldı: $($u.Ad)" 'LightGray' }
}

# Kurulumdan once: guncellenecek uygulama aciksa kullaniciya sor.
# Doner: $true = devam, $false = vazgec
function Confirm-GuiAcikUygulamalar {
    param([string[]]$Idler)
    $acik = @(Get-GuiAcikUygulamalar -Idler $Idler)
    if ($acik.Count -eq 0) { return $true }
    $adlar = ($acik | ForEach-Object { '  - ' + $_.Ad }) -join "`n"
    $c = $Script:MesajKutusu::Show(
        "Güncellenecek şu uygulamalar şu an AÇIK:`n`n$adlar`n`nAçık uygulama güncellenemeyebilir. Kaydedilmemiş işiniz varsa önce kaydedin.`n`nEvet: kapat ve devam et`nHayır: kapatmadan devam et`nİptal: vazgeç",
        'Açık uygulamalar', 'YesNoCancel', 'Warning', 'Button1')
    if ($c -eq [System.Windows.Forms.DialogResult]::Cancel) { return $false }
    if ($c -eq [System.Windows.Forms.DialogResult]::Yes) { Close-GuiAcikUygulamalar -Liste $acik }
    else { Write-GuiLog "Açık uygulamalar kapatılmadan devam ediliyor: $(($acik | ForEach-Object { $_.Ad }) -join ', ')" 'Orange' }
    return $true
}

# winget kurulum boyutunu bildirmez; bu yuzden tahmin kullanilir: buyuk uygulamalar
# icin asagidaki tablo, digerleri icin 0,5 GB (GB, indirme + kurulu boyut).
$Script:TahminiBoyutlarGB = @{
    'Microsoft.Office' = 5.0; 'Docker.DockerDesktop' = 3.0; 'JetBrains.IntelliJIDEA.Community' = 3.0
    'JetBrains.PyCharm.Community' = 3.0; 'TheDocumentFoundation.LibreOffice' = 1.5; 'BlenderFoundation.Blender' = 1.5
    'Microsoft.DotNet.SDK.8' = 1.0; 'Microsoft.WSL' = 1.5; 'Adobe.Acrobat.Reader.64-bit' = 1.5; 'Oracle.VirtualBox' = 1.0
    'GIMP.GIMP' = 1.0; 'KDE.Krita' = 1.0; 'Ollama.Ollama' = 6.0; 'ElementLabs.LMStudio' = 2.0
}

# Sistem surucusunde yer yetmeyecek gibiyse kurulumdan once sorar. $false = vazgecildi.
function Test-GuiDiskAlani {
    param([string[]]$Idler, [double]$BosGB = -1)
    $surucu = if ($env:SystemDrive) { $env:SystemDrive } else { 'C:' }
    if ($BosGB -lt 0) {
        try { $BosGB = (New-Object System.IO.DriveInfo($surucu)).AvailableFreeSpace / 1GB }
        catch { return $true }
    }
    $gerek = 0.0
    foreach ($id in $Idler) { $gerek += if ($Script:TahminiBoyutlarGB.ContainsKey($id)) { $Script:TahminiBoyutlarGB[$id] } else { 0.5 } }
    Write-GuiLog ('Disk: {0} sürücüsünde {1:N1} GB boş, tahmini ihtiyaç {2:N1} GB.' -f $surucu, $BosGB, $gerek) 'LightGray'
    # 2 GB pay: Windows dolu diskte duzgun calismaz
    if ($BosGB -ge ($gerek + 2)) { return $true }
    $metin = ('{0} sürücüsünde yalnızca {1:N1} GB boş yer var.' -f $surucu, $BosGB) + "`n" +
    ('Seçilen {0} uygulama için tahminen {1:N1} GB, Windows''un rahat çalışması için 2 GB daha gerekiyor.' -f @($Idler).Count, $gerek) +
    "`n`nÖnce yer açmanız önerilir (Ayarlar > Sistem > Depolama).`nYine de devam edilsin mi?"
    $c = $Script:MesajKutusu::Show($metin, 'Disk alanı az', 'YesNo', 'Warning', 'Button2')
    if ($c -eq [System.Windows.Forms.DialogResult]::Yes) { return $true }
    Write-GuiLog 'Kurulum yapılmadı: disk alanı az.' 'Orange'
    return $false
}

function Start-GuiKurulum {
    param([string[]]$Idler, [string]$Versiyon)
    # Cagiran, gercekten neyin kuruldugunu buradan okur (vazgecilirse bos kalir)
    $Script:GuiSonBasarili = @()
    $idler = if ($Idler) { @($Idler) } else { @($Script:GuiSecili | ForEach-Object { $_ }) }
    if ($idler.Count -eq 0) {
        [void]$Script:MesajKutusu::Show('Önce listeden en az bir uygulama işaretleyin.', 'Bilgi', 'OK', 'Information')
        return
    }
    if (-not (Test-GuiDiskAlani -Idler ([string[]]$idler))) { return }
    if (-not (Confirm-GuiAcikUygulamalar -Idler $idler)) { return }
    $Script:GuiCanliDurum.Clear()
    $Script:GuiIptal = $false
    $Script:GuiHemenDurduruldu = $false
    $Script:GuiYenidenBaslatGerekli = $false
    $once = @{ Kuruldu = $Script:Ozet.Kuruldu; Guncellendi = $Script:Ozet.Guncellendi; Atlandi = $Script:Ozet.Atlandi; Hata = $Script:Ozet.Hata }
    $Script:GuiSonHatalar = New-Object System.Collections.Generic.List[string]
    Set-GuiMesgul $true
    $log = { param($m, $r) Write-GuiLog $m $r }
    $ilerleme = New-GuiIlerlemeBlogu 'Çalışıyor'
    try {
        if ($Script:GuiGeriYuklemeNoktasi) { New-GuiGeriYuklemeNoktasi }
        if ($Versiyon) {
            $ad = Get-AdByIdGui -Id $idler[0]
            Write-GuiLog "$ad, $Versiyon sürümü kuruluyor..." 'Cyan'
            $Script:GuiKurulumLog = $log
            $Script:GuiAdim = 0; $Script:GuiAdimToplam = 1
            $Script:GuiAktifId = $idler[0]; $Script:GuiAktifAd = $ad
            & $ilerleme 0 1 $ad
            $Script:GuiBelirsiz = $true
            Set-GuiSurecIzleyici
            try { $sonuc = Install-TekUygulama -WingetYolu (Get-WingetYolu) -Id $idler[0] -Ad $ad -Versiyon $Versiyon }
            finally { $Script:GuiKurulumLog = $null; $Script:SurecIlerleme = $null; $Script:GuiBelirsiz = $false }
            $basarili = @(if (Write-GuiKurulumSonucu -Sonuc $sonuc -Log $log) { $idler[0] })
        }
        else {
            Write-GuiLog "$($idler.Count) uygulama işleniyor..." 'Cyan'
            $basarili = @(Invoke-GuiKurulumDongusu -Idler ([string[]]$idler) -Log $log -Ilerleme $ilerleme)
        }
        $Script:GuiSonBasarili = @($basarili)
        foreach ($b in $basarili) { [void]$Script:GuiSecili.Remove($b) }
        Write-GuiLog "Bitti: $($Script:Ozet.Kuruldu - $once.Kuruldu) kuruldu, $($Script:Ozet.Guncellendi - $once.Guncellendi) güncellendi, $($Script:Ozet.Atlandi - $once.Atlandi) atlandı, $($Script:Ozet.Hata - $once.Hata) hata." 'LimeGreen'
        if ($Script:GuiYenidenBaslatGerekli) { Write-GuiLog 'Bazı uygulamaların tamamlanması için bilgisayarı yeniden başlatın.' 'Orange' }
        Send-ToastBildirimi -Baslik 'WinDeck' -Mesaj "İşlem tamamlandı: $($Script:Ozet.Kuruldu - $once.Kuruldu) kuruldu, $($Script:Ozet.Hata - $once.Hata) hata."
    }
    finally { Set-GuiMesgul $false }
    Update-GuiSayac
    Update-GuiKuruluListesi
    if (-not (Invoke-GuiBitinceIslem) -and $Script:GuiMod -ne 'Uzman') {
        Show-GuiSonucOzeti -Once $once -Hatalilar ([string[]]$Script:GuiSonHatalar)
    }
}

function Start-GuiKaldirma {
    param([string[]]$Idler)
    $kaynak = if ($Idler) { @($Idler) } else { @($Script:GuiSecili) }
    # Adindan eslesip "Kurulu" gorunenlerde gercek kurulu kimlik kullanilir; onay
    # penceresinde kurulu uygulamanin kendi adi yazar. Takma adla eslesen (orn.
    # Acrobat Reader -> Acrobat Pro) farkli urun olabilecegi icin kaldirilmaz.
    $Script:GuiKaldirmaEsi = @{}
    $kaynak = @(foreach ($k in $kaynak) {
            if ($Script:GuiKurulu.ContainsKey($k) -or $Script:GuiGuncellemeler.Contains([string]$k)) { $k; continue }
            $e = Get-GuiAdEslesmesi -Ad (Get-AdByIdGui -Id $k) -Id $k
            if ($e -and $e.Id -and -not $e.TakmaAdla) { $Script:AdSozlugu[$e.Id] = $e.Ad; if ($e.Id -ne $k) { $Script:GuiKaldirmaEsi[$e.Id] = $k }; $e.Id } else { $k }
        })
    $adaylar = @($kaynak | Where-Object { $Script:GuiKurulu.ContainsKey($_) -or $Script:GuiGuncellemeler.Contains([string]$_) } | Select-Object -Unique)
    if ($adaylar.Count -eq 0) {
        [void]$Script:MesajKutusu::Show("İşaretli uygulamalar arasında kurulu olan yok.`nKurulu olanlar listede yeşil noktayla gösterilir.", 'Bilgi', 'OK', 'Information')
        return
    }
    $adlar = ($adaylar | Select-Object -First 15 | ForEach-Object { '  - ' + (Get-AdByIdGui -Id $_) }) -join "`n"
    if ($adaylar.Count -gt 15) { $adlar += "`n  ... ve $($adaylar.Count - 15) uygulama daha" }
    $c = $Script:MesajKutusu::Show("Şu uygulamalar KALDIRILACAK:`n`n$adlar`n`nDevam edilsin mi?", 'Kaldırma onayı', 'YesNo', 'Warning', 'Button2')
    if ($c -ne [System.Windows.Forms.DialogResult]::Yes) { return }

    $Script:GuiIptal = $false
    Set-GuiMesgul $true
    $log = { param($m, $r) Write-GuiLog $m $r }
    $ilerleme = New-GuiIlerlemeBlogu 'Kaldırılıyor'
    $Script:GuiHemenDurduruldu = $false
    try {
        $basarili = @(Invoke-GuiKaldirmaDongusu -Idler ([string[]]$adaylar) -Log $log -Ilerleme $ilerleme)
        foreach ($b in $basarili) { [void]$Script:GuiSecili.Remove($b) }
        Write-GuiLog "Kaldırma bitti: $($basarili.Count) uygulama kaldırıldı." 'LimeGreen'
        if ($Script:GuiMod -ne 'Uzman') {
            $kalan = $adaylar.Count - $basarili.Count
            $metin = "$($basarili.Count) uygulama kaldırıldı."
            if ($kalan -gt 0) { $metin += "`n$kalan uygulama kaldırılamadı. Ayarlar > Uygulamalar bölümünden deneyebilirsiniz." }
            [void]$Script:MesajKutusu::Show($metin, 'Kaldırma tamamlandı', 'OK', $(if ($kalan) { 'Warning' } else { 'Information' }))
        }
    }
    finally { Set-GuiMesgul $false }
    Update-GuiSayac
    Update-GuiKuruluListesi
}

function Start-GuiTumunuGuncelle {
    # Guncelleme listesi biliniyorsa uygulama uygulama guncelle: canli ilerleme,
    # acik uygulama uyarisi ve Turkce hata aciklamalari bu yolla gelir.
    $liste = @($Script:GuiGuncellemeler.Keys)
    if ($liste.Count -gt 0) {
        $c = $Script:MesajKutusu::Show("Güncellemesi olan $($liste.Count) uygulama güncellenecek.`nBu biraz sürebilir. Devam edilsin mi?", 'Tümünü güncelle', 'YesNo', 'Question')
        if ($c -eq [System.Windows.Forms.DialogResult]::Yes) { Start-GuiKurulum -Idler ([string[]]$liste) }
        return
    }
    $c = $Script:MesajKutusu::Show("Bilinen bir güncelleme yok. Yine de 'winget upgrade --all' çalıştırılsın mı?", 'Tümünü güncelle', 'YesNo', 'Question')
    if ($c -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    $w = Get-WingetYolu
    $Script:GuiIptal = $false
    Set-GuiMesgul $true
    $Script:GuiBelirsiz = $true
    $Script:UI.Durum.Text = 'Tüm uygulamalar güncelleniyor...'
    try {
        Write-GuiLog 'winget upgrade --all çalışıyor, lütfen bekleyin...' 'Cyan'
        $kod = Invoke-Winget -WingetYolu $w -Argumanlar @('upgrade', '--all', '--silent', '--accept-source-agreements', '--accept-package-agreements')
        if ($kod -eq 0) { Write-GuiLog 'Güncellemeler tamamlandı.' 'LimeGreen' }
        elseif ($kod -eq -1978335189) { Write-GuiLog 'Güncellenecek uygulama bulunamadı.' 'Yellow' }
        else { Write-GuiLog "Bitti (çıkış kodu $kod). Bazı uygulamalar güncellenememiş olabilir." 'Orange' }
        Write-OturumLog -Islem 'GUNCELLEME' -Detay "upgrade --all, cikis kodu $kod"
    }
    finally { Set-GuiMesgul $false }
    Update-GuiKuruluListesi
    [void](Invoke-GuiBitinceIslem)
}

# ------------------------------------------------------------------
# Onyuklu (Windows ile gelen) uygulamalari kaldirma. Yalnizca bu listede
# olan ve guvenle kaldirilabilecek uygulamalar gosterilir; Store, Hesap
# Makinesi, Fotograflar gibi temel uygulamalar listede yoktur.
# Kaldirma yalnizca bu kullanici icindir; Microsoft Store'dan geri kurulabilir.
# ------------------------------------------------------------------
$Script:OnyukluUygulamalar = [ordered]@{
    'Microsoft.BingNews' = 'Haberler'; 'Microsoft.BingWeather' = 'Hava Durumu'; 'Microsoft.BingSearch' = 'Bing Arama'
    'Microsoft.GetHelp' = 'Yardım Al'; 'Microsoft.Getstarted' = 'İpuçları'; 'Microsoft.MicrosoftSolitaireCollection' = 'Solitaire Collection'
    'Microsoft.MicrosoftOfficeHub' = 'Microsoft 365 (Office) tanıtımı'; 'Microsoft.People' = 'Kişiler'; 'Microsoft.WindowsFeedbackHub' = 'Geri Bildirim Merkezi'
    'Microsoft.WindowsMaps' = 'Haritalar'; 'Microsoft.ZuneVideo' = 'Filmler ve TV'; 'Microsoft.YourPhone' = 'Telefon Bağlantısı'
    'Microsoft.GamingApp' = 'Xbox uygulaması'; 'Microsoft.XboxApp' = 'Xbox Konsol Yardımcısı'; 'Microsoft.XboxGamingOverlay' = 'Xbox Game Bar (oyun içi kayıt)'
    'Microsoft.XboxSpeechToTextOverlay' = 'Xbox konuşmayı metne çevirme'; 'Clipchamp.Clipchamp' = 'Clipchamp video düzenleyici'; 'Microsoft.Todos' = 'Microsoft To Do'
    'Microsoft.PowerAutomateDesktop' = 'Power Automate'; 'MicrosoftCorporationII.QuickAssist' = 'Hızlı Yardım'; 'Microsoft.549981C3F5F10' = 'Cortana'
    'MicrosoftTeams' = 'Teams (ücretsiz/ev)'; 'MSTeams' = 'Teams (ev)'; 'Microsoft.SkypeApp' = 'Skype'; 'Microsoft.MixedReality.Portal' = 'Karma Gerçeklik Portalı'
    'Microsoft.Microsoft3DViewer' = '3B Görüntüleyici'; 'Microsoft.OutlookForWindows' = 'Yeni Outlook'; 'Microsoft.Copilot' = 'Copilot'
    'Microsoft.MicrosoftJournal' = 'Journal'; 'Microsoft.Windows.DevHome' = 'Dev Home'
}
# Uretici adi degisebilen ucuncu taraf reklam uygulamalari (joker ile)
$Script:OnyukluJoker = [ordered]@{
    '*CandyCrush*' = 'Candy Crush'; '*Disney*' = 'Disney+'; '*SpotifyMusic*' = 'Spotify (önyüklü)'; '*TikTok*' = 'TikTok'
    '*Instagram*' = 'Instagram'; '*Facebook*' = 'Facebook'; '*LinkedIn*' = 'LinkedIn'; '*Netflix*' = 'Netflix'; '*BubbleWitch*' = 'Bubble Witch'
    '*MarchofEmpires*' = 'March of Empires'; '*HiddenCity*' = 'Hidden City'; '*PrimeVideo*' = 'Prime Video'
}

function Get-OnyukluAdaylar {
    param($Paketler)
    $adaylar = New-Object System.Collections.Generic.List[object]
    foreach ($p in $Paketler) {
        $ad = $null
        if ($Script:OnyukluUygulamalar.Contains($p.Name)) { $ad = $Script:OnyukluUygulamalar[$p.Name] }
        else { foreach ($j in $Script:OnyukluJoker.Keys) { if ($p.Name -like $j) { $ad = $Script:OnyukluJoker[$j]; break } } }
        if ($ad -and -not @($adaylar | Where-Object { $_.Id -eq $p.Name })) { $adaylar.Add([pscustomobject]@{ Ad = $ad; Id = $p.Name; Paket = $p.PackageFullName }) }
    }
    return [array]$adaylar
}

function Remove-GuiOnyukluUygulamalar {
    $Script:UI.Durum.Text = 'Önyüklü uygulamalar okunuyor...'
    $Script:UI.Form.Refresh()
    try { $paketler = @(Get-AppxPackage -ErrorAction Stop | Where-Object { -not $_.IsFramework -and -not $_.NonRemovable }) }
    catch {
        [void]$Script:MesajKutusu::Show("Windows uygulama listesi okunamadı: $($_.Exception.Message)", 'Önyüklü uygulamalar', 'OK', 'Warning')
        return
    }
    finally { $Script:UI.Durum.Text = '' }
    $adaylar = @(Get-OnyukluAdaylar -Paketler $paketler)
    if ($adaylar.Count -eq 0) {
        [void]$Script:MesajKutusu::Show('Kaldırılabilecek önyüklü uygulama bulunamadı (zaten temiz).', 'Önyüklü uygulamalar', 'OK', 'Information')
        return
    }
    $secim = @(Show-CokluSecimFormu -Ogeler ([object[]]($adaylar | Sort-Object Ad)) -Baslik 'Önyüklü Windows uygulamaları' -EylemMetni 'Kaldır' `
            -EtiketMetni 'Kaldırmak istediklerinizi işaretleyin (Microsoft Store''dan geri kurulabilir):')
    if ($secim.Count -eq 0) { return }
    $c = $Script:MesajKutusu::Show("$($secim.Count) uygulama bu kullanıcı için kaldırılacak:`n`n$(($secim | ForEach-Object { '  - ' + $_.Ad }) -join "`n")`n`nDevam edilsin mi?", 'Önyüklü uygulamalar', 'YesNo', 'Warning', 'Button2')
    if ($c -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    Set-GuiMesgul $true
    $Script:GuiBelirsiz = $true
    $basarili = 0
    try {
        foreach ($s in $secim) {
            $hedef = @($adaylar | Where-Object { $_.Id -eq $s.Id } | Select-Object -First 1)
            if (-not $hedef) { continue }
            $Script:UI.Durum.Text = "Kaldırılıyor: $($s.Ad)"
            if ($Script:Pompa) { & $Script:Pompa }
            try {
                Remove-AppxPackage -Package $hedef[0].Paket -ErrorAction Stop
                Write-GuiLog "  $($s.Ad) - kaldırıldı" 'LimeGreen'
                Write-OturumLog -Islem 'KALDIRILDI' -Detay "önyüklü: $($s.Id)"
                $basarili++
            }
            catch { Write-GuiLog "  $($s.Ad) - KALDIRILAMADI: $($_.Exception.Message)" 'Tomato' }
        }
    }
    finally { Set-GuiMesgul $false }
    Write-GuiLog "Önyüklü uygulamalar: $basarili / $($secim.Count) kaldırıldı." 'Cyan'
}

# Acilista guncelleme varsa Windows bildirimi gosterir; tiklayinca
# pencere one gelir ve "Guncelleme Var" bolumu acilir.
function Show-GuiGuncellemeBildirimi {
    $n = $Script:GuiGuncellemeler.Count
    if ($n -le 0) { return }
    $ni = $Script:UI.Bildirim
    if (-not $ni) {
        $ni = New-Object System.Windows.Forms.NotifyIcon
        $ni.Icon = if ($Script:UI.Form.Icon) { $Script:UI.Form.Icon } else { [System.Drawing.SystemIcons]::Information }
        $ni.Text = 'WinDeck'
        $git = { Invoke-GuiGuvenli { Open-GuiGuncellemeKategorisi } }
        $ni.Add_BalloonTipClicked($git)
        $ni.Add_MouseClick($git)
        $Script:UI.Bildirim = $ni
    }
    $ni.Visible = $true
    $adlar = @($Script:GuiGuncellemeler.Values | Select-Object -First 3 | ForEach-Object { if ($_.Ad) { $_.Ad } else { $_.Id } })
    $metin = ($adlar -join ', ') + $(if ($n -gt 3) { " ve $($n - 3) uygulama daha" } else { '' }) + '. Güncellemek için tıklayın.'
    $ni.ShowBalloonTip(10000, "$n uygulamanın güncellemesi var", $metin, [System.Windows.Forms.ToolTipIcon]::Info)
}

function Open-GuiGuncellemeKategorisi {
    $f = $Script:UI.Form
    if ($f.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized) { $f.WindowState = [System.Windows.Forms.FormWindowState]::Normal }
    $f.Activate()
    $konum = [array]::IndexOf($Script:GuiKatAnahtarlari, '__GUNCELLEME__')
    if ($konum -ge 0) { $Script:UI.Kategoriler.SelectedIndex = $konum }
    if ($Script:GuiMod -ne 'Uzman' -and $Script:UI.Kartlar) { Set-GuiKolayKategori '__GUNCELLEME__' }
}

function Start-GuiAra {
    if ($Script:GuiMesgul) { return }
    $q = $Script:UI.Arama.Text.Trim()
    if (-not $q) {
        [void]$Script:MesajKutusu::Show("Önce üst taraftaki kutuya aradığınız uygulamanın adını yazın.", 'Bilgi', 'OK', 'Information')
        return
    }
    # Arama sirasinda pencere acik kalir; araya kurulum girmesin diye dugmeler kilitlenir
    Set-GuiMesgul $true
    $Script:GuiBelirsiz = $true
    $Script:UI.Durdur.Visible = $false
    $Script:UI.Durum.Text = "winget'te aranıyor: $q"
    $Script:UI.Form.Refresh()
    $Script:UI.Form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    try { $bulunan = @(Search-WingetUygulama -Sorgu $q) }
    finally {
        $Script:UI.Form.Cursor = [System.Windows.Forms.Cursors]::Default
        Set-GuiMesgul $false
    }

    # Microsoft Store sonuclari adinin yaninda belirtilir ve winget sonuclarindan sonra gelir
    $Script:GuiAramaSonuclari = @($bulunan | Select-Object -First 80 | Sort-Object { if ($_.Kaynak -eq 'msstore') { 1 } else { 0 } } | ForEach-Object {
            $ad = [string]$_.Ad
            if ($_.Kaynak -eq 'msstore') { $ad = "$ad  (Microsoft Store)" }
            [pscustomobject]@{ Id = [string]$_.Id; Ad = $ad; Kaynak = [string]$_.Kaynak }
        })
    foreach ($s in $Script:GuiAramaSonuclari) { $Script:AdSozlugu[$s.Id] = $s.Ad }
    $Script:UI.Arama.Text = ''
    Add-GuiAramaKategorisi
    $Script:GuiKolayKategori = '__ARAMA__'
    Update-GuiListe
    if ($Script:UI.Kartlar) { $Script:UI.Kartlar.Yenile($true) }
    $store = @($Script:GuiAramaSonuclari | Where-Object { $_.Kaynak -eq 'msstore' }).Count
    Write-GuiLog "Arama: '$q' için $($Script:GuiAramaSonuclari.Count) sonuç$(if ($store) { " ($store tanesi Microsoft Store'dan)" })." 'Cyan'
    $Script:UI.Durum.Text = ''
}

# ==================================================================
# Surum sabitleme: "Bu surumde kalsin" (guncellemeyi yok say)
# Liste ayarlar.json'da (Sabitlenenler) tutulur; ayrica winget pin ile
# winget'e de bildirilir ki 'upgrade --all' de bu uygulamayi atlasin.
# ==================================================================
$Script:GuiSabitler = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
$Script:GuiGizliGuncellemeler = @{}

function Get-SabitIdler {
    $s = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($id in @((Get-Ayarlar)['Sabitlenenler'])) { if ($id) { [void]$s.Add([string]$id) } }
    return , $s
}

# Sabitlenen uygulamalari guncelleme listesinden ayirir (taramadan sonra cagrilir)
function Hide-GuiSabitGuncellemeler {
    foreach ($id in @($Script:GuiGuncellemeler.Keys)) {
        if ($Script:GuiSabitler.Contains([string]$id)) {
            $Script:GuiGizliGuncellemeler[[string]$id] = $Script:GuiGuncellemeler[$id]
            $Script:GuiGuncellemeler.Remove($id)
        }
    }
}

function Set-GuiSabit {
    param([Parameter(Mandatory)][string]$Id, [bool]$Sabit)
    $ad = Get-AdByIdGui -Id $Id
    if ($Sabit) { [void]$Script:GuiSabitler.Add($Id) } else { [void]$Script:GuiSabitler.Remove($Id) }
    Set-Ayar -Ad 'Sabitlenenler' -Deger @($Script:GuiSabitler)
    $islem = if ($Sabit) { 'add' } else { 'remove' }
    try {
        $yol = Get-WingetYolu
        if ($yol) { [void](Invoke-WingetCikti -WingetYolu $yol -Argumanlar @('pin', $islem, '--id', $Id, '-e', '--accept-source-agreements', '--disable-interactivity')) }
    }
    catch { }
    if ($Sabit) {
        if ($Script:GuiGuncellemeler.Contains($Id)) {
            $Script:GuiGizliGuncellemeler[$Id] = $Script:GuiGuncellemeler[$Id]
            $Script:GuiGuncellemeler.Remove($Id)
        }
        Write-GuiLog "$ad bu sürümde sabitlendi: güncellemeleri yok sayılacak." 'Gold'
        Write-OturumLog -Islem 'SABITLENDI' -Detay $Id
    }
    else {
        if ($Script:GuiGizliGuncellemeler.ContainsKey($Id)) {
            $Script:GuiGuncellemeler[$Id] = $Script:GuiGizliGuncellemeler[$Id]
            $Script:GuiGizliGuncellemeler.Remove($Id)
        }
        Write-GuiLog "$ad için sabitleme kaldırıldı: güncellemeler yeniden gösterilecek." 'Cyan'
        Write-OturumLog -Islem 'SABIT KALDIRILDI' -Detay $Id
    }
    Update-GuiGuncellemeKategorisi
    Update-GuiListe
    Update-GuiDetay
}

# Araclar: sabitlenenleri listele, secilenlerin sabitlemesini kaldir
function Show-GuiSabitlenenler {
    $ogeler = @($Script:GuiSabitler | ForEach-Object { [pscustomobject]@{ Ad = (Get-AdByIdGui -Id $_); Id = $_ } })
    if ($ogeler.Count -eq 0) {
        [void]$Script:MesajKutusu::Show("Sabitlenmiş uygulama yok.`n`nBir uygulamayı sabitlemek için listede sağ tıklayıp 'Bu sürümde kalsın' seçin.", 'Sabitlenen uygulamalar', 'OK', 'Information')
        return
    }
    $secim = @(Show-CokluSecimFormu -Ogeler $ogeler -Baslik 'Sabitlenen uygulamalar' -EylemMetni 'Sabitlemeyi kaldır' -EtiketMetni 'Bu uygulamaların güncellemeleri yok sayılıyor. Serbest bırakmak istediklerinizi işaretleyin:')
    foreach ($s in $secim) { Set-GuiSabit -Id ([string]$s.Id) -Sabit $false }
}

# ==================================================================
# Islem gecmisi: Write-OturumLog'un kalici kayitlari (gecmis.jsonl)
# ==================================================================
function Get-GecmisDosyasi { return (Join-Path $Script:VeriKlasoru 'gecmis.jsonl') }

# Islem adini Turkce etikete ve renge cevirir
function Get-GecmisTuru {
    param([string]$Islem)
    $i = [string]$Islem
    if ($i.StartsWith('HATA')) { return @{ Ad = 'Hata'; Grup = 'Hata'; Renk = @(235, 100, 90) } }
    if ($i.StartsWith('KURULDU')) { return @{ Ad = 'Kuruldu'; Grup = 'Kurulum'; Renk = @(64, 214, 145) } }
    if ($i.StartsWith('GUNCELLE') -or $i -ceq 'ZAMANLANMIS' -or $i -ceq 'TOPLU') { return @{ Ad = 'Güncellendi'; Grup = 'Guncelleme'; Renk = @(110, 165, 255) } }
    if ($i.StartsWith('KALDIRILDI')) { return @{ Ad = 'Kaldırıldı'; Grup = 'Kaldirma'; Renk = @(240, 160, 70) } }
    if ($i.StartsWith('ATLANDI')) { return @{ Ad = 'Zaten güncel'; Grup = 'Diger'; Renk = @(142, 150, 170) } }
    if ($i -ceq 'GERI ALINDI') { return @{ Ad = 'Eski sürüme dönüldü'; Grup = 'Guncelleme'; Renk = @(240, 190, 80) } }
    if ($i -ceq 'INDIRILDI') { return @{ Ad = 'Pakete indirildi'; Grup = 'Diger'; Renk = @(110, 200, 230) } }
    if ($i -ceq 'SABITLENDI') { return @{ Ad = 'Sabitlendi'; Grup = 'Diger'; Renk = @(190, 140, 255) } }
    if ($i -ceq 'SABIT KALDIRILDI') { return @{ Ad = 'Sabit kaldırıldı'; Grup = 'Diger'; Renk = @(190, 140, 255) } }
    $ad = if ($i) { $i.Substring(0, 1) + $i.Substring(1).ToLowerInvariant() } else { '?' }
    return @{ Ad = $ad; Grup = 'Diger'; Renk = @(142, 150, 170) }
}

function Get-GecmisKayitlari {
    param([int]$Son = 600)
    $liste = New-Object System.Collections.Generic.List[object]
    $dosya = Get-GecmisDosyasi
    if (-not (Test-Path -LiteralPath $dosya)) { return , $liste }
    $satirlar = [System.IO.File]::ReadAllLines($dosya, [System.Text.Encoding]::UTF8)
    $bas = [Math]::Max(0, $satirlar.Count - $Son)
    for ($i = $satirlar.Count - 1; $i -ge $bas; $i--) {
        $s = $satirlar[$i]
        if (-not $s.Trim()) { continue }
        try { $liste.Add(($s | ConvertFrom-Json)) } catch { }
    }
    return , $liste
}

# "Bugun 14:32" / "Dun 09:10" / "12 Ara 2026  18:00"
function Format-GecmisZamani {
    param([string]$Zaman)
    try { $t = [datetime]::Parse($Zaman, [System.Globalization.CultureInfo]::InvariantCulture) } catch { return $Zaman }
    $saat = $t.ToString('HH:mm')
    if ($t.Date -eq (Get-Date).Date) { return "Bugün  $saat" }
    if ($t.Date -eq (Get-Date).Date.AddDays(-1)) { return "Dün  $saat" }
    $tr = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
    return $t.ToString('d MMM yyyy', $tr) + "  $saat"
}

# ------------------------------------------------------------------
# "Is bitince": kurulum/guncelleme bitince bilgisayari kapat ya da uyut.
# Secim tek seferliktir ve kaydedilmez; sonraki acilista yine "hicbir sey".
# ------------------------------------------------------------------
$Script:GuiBitinceIslem = 'Yok'

function Set-GuiBitinceIslem {
    param([ValidateSet('Yok', 'Kapat', 'Uyut')][string]$Islem)
    $Script:GuiBitinceIslem = $Islem
    $e = $Script:UI.Bitince
    if (-not $e) { return }
    $e.Text = switch ($Islem) {
        'Kapat' { '⏻  İş bitince: bilgisayarı KAPAT  ▾' }
        'Uyut' { '⏻  İş bitince: UYUT  ▾' }
        default { '⏻  İş bitince: hiçbir şey yapma  ▾' }
    }
    $e.ForeColor = if ($Islem -eq 'Yok') { (Get-Renk 142 150 170) } else { (Get-Renk 240 190 80) }
}

# Geri sayimli onay. $true = islemi yap, $false = vazgecildi.
function Show-GuiGeriSayim {
    param([string]$Islem, [int]$Saniye = 60)
    $tema = Initialize-GuiTema
    $ne = if ($Islem -eq 'Kapat') { 'Bilgisayar kapanacak' } else { 'Bilgisayar uyku moduna geçecek' }
    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'İş bitti'
    $form.ClientSize = New-Object System.Drawing.Size(440, 170)
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false; $form.MinimizeBox = $false
    $form.StartPosition = 'CenterScreen'
    $form.TopMost = $true
    $form.BackColor = (Get-Renk 23 26 34)
    $form.ForeColor = (Get-Renk 234 236 242)
    if (Get-WinDeckSimge) { $form.Icon = Get-WinDeckSimge }
    if ($tema) { [WyTema]::PencereyeUygula($form) }
    $yazi = New-Object System.Windows.Forms.Label
    $yazi.Location = New-Object System.Drawing.Point(22, 18)
    $yazi.Size = New-Object System.Drawing.Size(396, 80)
    $yazi.Font = New-Object System.Drawing.Font('Segoe UI', 11)
    $vazgec = New-GuiButon 'İptal' 300 112 118 ((Get-Renk 31 35 46)) 40 -Ikincil
    $simdi = New-GuiButon $(if ($Islem -eq 'Kapat') { 'Şimdi kapat' } else { 'Şimdi uyut' }) 150 112 138 ((Get-Renk 59 111 224)) 40
    $form.Controls.AddRange([System.Windows.Forms.Control[]]@($yazi, $simdi, $vazgec))
    $durum = @{ Kalan = $Saniye; Sonuc = $false }
    $sayac = New-Object System.Windows.Forms.Timer
    $sayac.Interval = 1000
    $guncelle = { $yazi.Text = "İşlem tamamlandı.`n${ne}: $($durum.Kalan) saniye.`nKaydedilmemiş işleriniz varsa İptal'e basın." }
    & $guncelle
    $sayac.Add_Tick({
            $durum.Kalan--
            if ($durum.Kalan -le 0) { $sayac.Stop(); $durum.Sonuc = $true; $form.Close() }
            else { & $guncelle }
        }.GetNewClosure())
    $simdi.Add_Click({ $sayac.Stop(); $durum.Sonuc = $true; $form.Close() }.GetNewClosure())
    $vazgec.Add_Click({ $sayac.Stop(); $form.Close() }.GetNewClosure())
    $form.KeyPreview = $true
    $form.Add_KeyDown({ param($s, $ea) if ($ea.KeyCode -eq [System.Windows.Forms.Keys]::Escape) { $sayac.Stop(); $form.Close() } }.GetNewClosure())
    $sayac.Start()
    try {
        $form.ActiveControl = $vazgec
        [void]$form.ShowDialog()
    }
    finally { $sayac.Dispose(); $form.Dispose() }
    return $durum.Sonuc
}

# Gercek guc islemi (ayri fonksiyon: testte degistirilebilsin)
function Start-GuiGucIslemi {
    param([string]$Islem)
    if ($Islem -eq 'Kapat') {
        # /f yok: kaydedilmemis isi olan program kapanmayi durdurabilir
        Start-Process -FilePath "$env:SystemRoot\System32\shutdown.exe" -ArgumentList '/s', '/t', '0' -WindowStyle Hidden
    }
    else { [void][System.Windows.Forms.Application]::SetSuspendState([System.Windows.Forms.PowerState]::Suspend, $false, $false) }
}

# Islem sonunda cagrilir. Secim yapilmissa $true doner (ozet kutusu gosterilmez).
function Invoke-GuiBitinceIslem {
    $islem = $Script:GuiBitinceIslem
    if ($islem -eq 'Yok') { return $false }
    # Durdur'a basildiysa secim de sifirlanir: sonraki kurulumda beklenmedik kapanma olmasin
    if ($Script:GuiIptal) { Set-GuiBitinceIslem 'Yok'; return $false }
    Set-GuiBitinceIslem 'Yok'
    if (-not (Show-GuiGeriSayim -Islem $islem)) {
        Write-GuiLog 'Kapatma / uyku iptal edildi.' 'Yellow'
        return $true
    }
    Write-GuiLog $(if ($islem -eq 'Kapat') { 'Bilgisayar kapatılıyor...' } else { 'Bilgisayar uyutuluyor...' }) 'Cyan'
    Start-GuiGucIslemi -Islem $islem
    return $true
}

# ------------------------------------------------------------------
# Yeni bilgisayar sihirbazi: kullanim amacina gore onerilen uygulamalar.
# ------------------------------------------------------------------
$Script:SihirbazAmaclari = [ordered]@{
    'Oyun'    = @{ Ad = 'Oyun'; Uygulamalar = @('Valve.Steam', 'EpicGames.EpicGamesLauncher', 'Discord.Discord') }
    'Ofis'    = @{ Ad = 'Ofis ve okul'; Uygulamalar = @('TheDocumentFoundation.LibreOffice', 'Zoom.Zoom', 'Microsoft.Teams', 'Microsoft.Office') }
    'Yazilim' = @{ Ad = 'Yazılım'; Uygulamalar = @('Microsoft.VisualStudioCode', 'Git.Git', 'Python.Python.3.12', 'OpenJS.NodeJS') }
    'Tasarim' = @{ Ad = 'Tasarım ve video'; Uygulamalar = @('GIMP.GIMP', 'Inkscape.Inkscape', 'OBSProject.OBSStudio', 'Audacity.Audacity', 'HandBrake.HandBrake') }
}
$Script:SihirbazTemel = @('Google.Chrome', '7zip.7zip', 'VideoLAN.VLC', 'Adobe.Acrobat.Reader.64-bit')
# Ucretli oldugu icin listede gorunur ama isaretsiz gelir
$Script:SihirbazIsaretsiz = @('Microsoft.Office')

# Secilen amaclara gore satirlar: Id, Ad, Kurulu, Varsayilan
function Get-GuiSihirbazListesi {
    param([string[]]$Amaclar)
    $idler = New-Object System.Collections.Generic.List[string]
    foreach ($id in $Script:SihirbazTemel) { $idler.Add($id) }
    foreach ($a in $Script:SihirbazAmaclari.Keys) {
        if ($Amaclar -contains $a) { foreach ($id in $Script:SihirbazAmaclari[$a].Uygulamalar) { if (-not $idler.Contains($id)) { $idler.Add($id) } } }
    }
    foreach ($id in $idler) {
        $ad = Get-AdByIdGui -Id $id
        $kurulu = $Script:GuiKurulu.ContainsKey($id) -or [bool](Get-GuiAdEslesmesi -Ad $ad -Id $id) -or (Test-GuiKayitEslesme -Ad $ad)
        [pscustomobject]@{ Id = $id; Ad = $ad; Kurulu = $kurulu; Varsayilan = ($Script:SihirbazIsaretsiz -notcontains $id) }
    }
}

function Show-GuiSihirbaz {
    $tema = Initialize-GuiTema
    $C = [System.Drawing.Color]
    $cZemin = (Get-Renk 16 18 24); $cYuzey2 = (Get-Renk 31 35 46); $cYazi = (Get-Renk 234 236 242)
    $cSoluk = (Get-Renk 142 150 170); $cMavi = (Get-Renk 59 111 224); $cYesil = (Get-Renk 22 132 82)

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'Yeni bilgisayar sihirbazı'
    $form.ClientSize = New-Object System.Drawing.Size(660, 600)
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false; $form.MinimizeBox = $false
    $form.StartPosition = 'CenterParent'
    $form.ShowInTaskbar = $false
    $form.BackColor = $cZemin; $form.ForeColor = $cYazi
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    if (Get-WinDeckSimge) { $form.Icon = Get-WinDeckSimge }
    if ($tema) { [WyTema]::PencereyeUygula($form) }

    $yazi = {
        param($Metin, $X, $Y, $G, $Y2, $Font, $Renk)
        $l = New-Object System.Windows.Forms.Label
        $l.Text = $Metin; $l.Location = New-Object System.Drawing.Point($X, $Y); $l.Size = New-Object System.Drawing.Size($G, $Y2)
        $l.Font = $Font; $l.ForeColor = $Renk
        $form.Controls.Add($l); return $l
    }
    $f1 = New-Object System.Drawing.Font('Segoe UI Semibold', 14)
    $f2 = New-Object System.Drawing.Font('Segoe UI', 9.5)
    [void](& $yazi 'Bu bilgisayarı ne için kullanacaksınız?' 22 16 610 30 $f1 $cYazi)
    [void](& $yazi 'Birden fazla seçebilirsiniz. Tarayıcı, arşiv, video ve PDF uygulamaları her durumda önerilir.' 22 48 616 22 $f2 $cSoluk)

    $secilen = New-Object 'System.Collections.Generic.HashSet[string]'
    $cikarilan = @{}   # kullanicinin elle degistirdigi isaretler: Id -> bool
    $durum = @{ Satirlar = @(); Dolduruluyor = $false }

    $kutu = New-Object System.Windows.Forms.CheckedListBox
    $kutu.Location = New-Object System.Drawing.Point(22, 136)
    $kutu.Size = New-Object System.Drawing.Size(616, 344)
    $kutu.BackColor = $cYuzey2; $kutu.ForeColor = $cYazi
    $kutu.BorderStyle = 'None'
    $kutu.CheckOnClick = $true
    $kutu.IntegralHeight = $false
    $kutu.Font = New-Object System.Drawing.Font('Segoe UI', 11.5)
    $form.Controls.Add($kutu)
    $kuruluYazi = & $yazi '' 22 488 616 40 $f2 $cSoluk

    $kur = New-GuiButon 'Kur' 458 540 180 $cYesil 42
    $isaretle = New-GuiButon 'Listede işaretle' 290 540 158 $cYuzey2 42 -Ikincil
    $isaretle.Visible = ($Script:GuiMod -eq 'Uzman')
    $vazgec = New-GuiButon 'Vazgeç' 22 540 110 $cYuzey2 42 -Ikincil
    $form.Controls.AddRange([System.Windows.Forms.Control[]]@($kur, $isaretle, $vazgec))

    $sayimGuncelle = {
        $n = $kutu.CheckedItems.Count
        $kur.Text = if ($n) { "Kur ($n uygulama)" } else { 'Kur' }
        $kur.Enabled = $n -gt 0; $isaretle.Enabled = $n -gt 0
    }
    $doldur = {
        $durum.Dolduruluyor = $true
        $hepsi = @(Get-GuiSihirbazListesi -Amaclar @($secilen))
        $durum.Satirlar = @($hepsi | Where-Object { -not $_.Kurulu })
        $kutu.Items.Clear()
        foreach ($s in $durum.Satirlar) {
            $isaret = if ($cikarilan.ContainsKey($s.Id)) { $cikarilan[$s.Id] } else { $s.Varsayilan }
            $ek = if ($s.Varsayilan) { '' } else { '   (ücretli, isterseniz işaretleyin)' }
            [void]$kutu.Items.Add(($s.Ad + $ek), [bool]$isaret)
        }
        $kurulu = @($hepsi | Where-Object { $_.Kurulu } | ForEach-Object { $_.Ad })
        $kuruluYazi.Text = if ($kurulu.Count) { "Zaten kurulu olduğu için listeye eklenmedi: $($kurulu -join ', ')" } else { '' }
        $durum.Dolduruluyor = $false
        & $sayimGuncelle
    }
    $kutu.Add_ItemCheck({
            param($s, $ea)
            if ($durum.Dolduruluyor) { return }
            $cikarilan[$durum.Satirlar[$ea.Index].Id] = ($ea.NewValue -eq [System.Windows.Forms.CheckState]::Checked)
            # ItemCheck degisiklikten ONCE gelir; sayim yeni duruma gore yapilir
            $n = $kutu.CheckedItems.Count + $(if ($ea.NewValue -eq [System.Windows.Forms.CheckState]::Checked) { 1 } else { -1 })
            $kur.Text = if ($n) { "Kur ($n uygulama)" } else { 'Kur' }
            $kur.Enabled = $n -gt 0; $isaretle.Enabled = $n -gt 0
        })

    $x = 22
    foreach ($a in $Script:SihirbazAmaclari.Keys) {
        $b = New-GuiButon $Script:SihirbazAmaclari[$a].Ad $x 80 148 $cYuzey2 42 -Ikincil
        $b.Tag = $a
        $b.Add_Click({
                param($s, $ea)
                $anahtar = [string]$s.Tag
                if ($secilen.Contains($anahtar)) { [void]$secilen.Remove($anahtar); $s.BackColor = $cYuzey2; $s.ForeColor = $cYazi }
                else { [void]$secilen.Add($anahtar); $s.BackColor = $cMavi; $s.ForeColor = $C::White }
                $s.Invalidate()
                & $doldur
            })
        $form.Controls.Add($b)
        $x += 156
    }

    $iste = {
        param([bool]$Kur)
        $idler = @(foreach ($i in $kutu.CheckedIndices) { $durum.Satirlar[$i].Id })
        $Script:GuiSihirbazIstek = @{ Idler = $idler; Kur = $Kur }
        $form.Close()
    }
    $kur.Add_Click({ & $iste $true })
    $isaretle.Add_Click({ & $iste $false })
    $vazgec.Add_Click({ $form.Close() })
    $form.CancelButton = $null
    $form.KeyPreview = $true
    $form.Add_KeyDown({ param($s, $ea) if ($ea.KeyCode -eq [System.Windows.Forms.Keys]::Escape) { $form.Close() } })

    $Script:GuiSihirbazIstek = $null
    & $doldur
    try { [void]$form.ShowDialog($Script:UI.Form) } finally { $form.Dispose() }

    $istek = $Script:GuiSihirbazIstek
    if (-not $istek -or -not $istek.Idler.Count) { return }
    foreach ($id in $istek.Idler) { [void]$Script:GuiSecili.Add($id) }
    Update-GuiListe
    if ($istek.Kur) { Start-GuiKurulum -Idler ([string[]]$istek.Idler) }
    else { Write-GuiLog "Sihirbaz: $($istek.Idler.Count) uygulama işaretlendi. Kurmak için yeşil düğmeye basın." 'Cyan' }
}

# Kullanim kilavuzu: KULLANIM.md program icinde gosterilir (tek kaynak)
function Show-GuiYardim {
    if ($Script:YardimPencere -and -not $Script:YardimPencere.IsDisposed) { $Script:YardimPencere.Activate(); return }
    $tema = Initialize-GuiTema
    $cZemin = (Get-Renk 16 18 24); $cYazi = (Get-Renk 234 236 242); $cBaslik = (Get-Renk 80 145 255)

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'WinDeck - Nasıl kullanılır?'
    $form.Size = New-Object System.Drawing.Size(720, 640)
    $form.MinimumSize = New-Object System.Drawing.Size(480, 360)
    $form.StartPosition = 'Manual'
    $form.BackColor = $cZemin
    $form.ForeColor = $cYazi
    $form.Padding = New-Object System.Windows.Forms.Padding(24, 16, 8, 16)
    $form.ShowInTaskbar = $false
    $form.KeyPreview = $true
    $form.Add_KeyDown({ param($s, $ea) if ($ea.KeyCode -eq [System.Windows.Forms.Keys]::Escape) { $s.Close() } })
    if (Get-WinDeckSimge) { $form.Icon = Get-WinDeckSimge }
    if ($tema) { [WyTema]::PencereyeUygula($form) }

    $metin = New-Object System.Windows.Forms.RichTextBox
    $metin.Dock = 'Fill'
    $metin.ReadOnly = $true
    $metin.BorderStyle = 'None'
    $metin.BackColor = $cZemin
    $metin.ForeColor = $cYazi
    $metin.DetectUrls = $false
    $metin.ScrollBars = 'Vertical'
    $form.Controls.Add($metin)

    $fNormal = New-Object System.Drawing.Font('Segoe UI', 10.5)
    $fKalin = New-Object System.Drawing.Font('Segoe UI', 10.5, [System.Drawing.FontStyle]::Bold)
    $basliklar = @{
        1 = New-Object System.Drawing.Font('Segoe UI Semibold', 17)
        2 = New-Object System.Drawing.Font('Segoe UI Semibold', 14)
        3 = New-Object System.Drawing.Font('Segoe UI Semibold', 11.5)
    }
    $yaz = {
        param($yazi, $font, $renk)
        $metin.SelectionStart = $metin.TextLength
        $metin.SelectionFont = $font
        $metin.SelectionColor = $renk
        $metin.SelectedText = $yazi
    }

    $dosya = Join-Path (Split-Path -Parent $Script:BetikYolu) 'KULLANIM.md'
    $satirlar = if (Test-Path -LiteralPath $dosya) { [System.IO.File]::ReadAllLines($dosya, [System.Text.Encoding]::UTF8) }
    else { @('# Kılavuz bulunamadı', '', 'KULLANIM.md dosyası program klasöründe olmalı.') }

    foreach ($s in $satirlar) {
        $s = $s.Replace('`', '')
        if ($s -match '^(#{1,3}) (.*)$') {
            $duzey = $Matches[1].Length
            & $yaz "$($Matches[2])`n" $basliklar[$duzey] $(if ($duzey -eq 2) { $cBaslik } else { $cYazi })
            continue
        }
        if ($s -match '^\|[\s\-|]+\|$' -or $s -match '^\| *Ne *\|') { continue }
        if ($s -match '^\|(.+)\|(.+)\|$') { $s = "  •  $($Matches[1].Trim()):  $($Matches[2].Trim())" }
        elseif ($s -match '^- (.*)$') { $s = "  •  $($Matches[1])" }
        $parcalar = $s -split '\*\*'
        for ($i = 0; $i -lt $parcalar.Count; $i++) {
            if ($parcalar[$i]) { & $yaz $parcalar[$i] $(if ($i % 2) { $fKalin } else { $fNormal }) $cYazi }
        }
        & $yaz "`n" $fNormal $cYazi
    }
    $metin.SelectionStart = 0
    $metin.ScrollToCaret()

    # Kurulum surerken de acilabilsin diye pencere kilitlemez
    $ana = $Script:UI.Form
    if ($ana) {
        $form.Location = New-Object System.Drawing.Point(($ana.Left + [int](($ana.Width - $form.Width) / 2)), ($ana.Top + [int](($ana.Height - $form.Height) / 2)))
    }
    $Script:YardimPencere = $form
    if ($ana) { $form.Show($ana) } else { $form.Show() }
}
function Show-GuiGecmis {
    $tema = Initialize-GuiTema
    $C = [System.Drawing.Color]
    $cZemin = (Get-Renk 16 18 24); $cYuzey = (Get-Renk 23 26 34); $cYuzey2 = (Get-Renk 31 35 46)
    $cKenar = (Get-Renk 50 56 73); $cYazi = (Get-Renk 234 236 242); $cSoluk = (Get-Renk 142 150 170)

    $tum = Get-GecmisKayitlari
    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'İşlem geçmişi'
    $form.Size = New-Object System.Drawing.Size(900, 620)
    $form.MinimumSize = New-Object System.Drawing.Size(640, 400)
    $form.StartPosition = 'CenterParent'
    $form.BackColor = $cZemin
    $form.ForeColor = $cYazi
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $form.Padding = New-Object System.Windows.Forms.Padding(20, 14, 20, 0)
    $form.ShowInTaskbar = $false
    if (Get-WinDeckSimge) { $form.Icon = Get-WinDeckSimge }
    if ($tema) { [WyTema]::PencereyeUygula($form) }

    # Ust: baslik + filtre + temizle
    $ust = New-Object System.Windows.Forms.Panel
    $ust.Dock = 'Top'; $ust.Height = 70; $ust.BackColor = $cZemin
    $baslik = New-Object System.Windows.Forms.Label
    $baslik.Text = 'İşlem geçmişi'
    $baslik.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 15)
    $baslik.AutoSize = $true; $baslik.Location = New-Object System.Drawing.Point(0, 2)
    $altYazi = New-Object System.Windows.Forms.Label
    $altYazi.ForeColor = $cSoluk; $altYazi.AutoSize = $true; $altYazi.Location = New-Object System.Drawing.Point(2, 38)
    $altYazi.Font = New-Object System.Drawing.Font('Segoe UI', 9)
    $akis = New-Object System.Windows.Forms.FlowLayoutPanel
    $akis.Dock = 'Right'; $akis.AutoSize = $true; $akis.WrapContents = $false; $akis.FlowDirection = 'RightToLeft'
    $akis.BackColor = $cZemin; $akis.Padding = New-Object System.Windows.Forms.Padding(0, 8, 0, 0)
    $temizle = New-GuiButon 'Geçmişi temizle' 0 0 140 $cYuzey2 34 -Ikincil
    $temizle.Margin = New-Object System.Windows.Forms.Padding(0)
    $filtre = if ($tema) { New-Object WyCombo } else { New-Object System.Windows.Forms.ComboBox }
    $filtre.DropDownStyle = 'DropDownList'
    $filtre.Size = New-Object System.Drawing.Size(180, 34)
    $filtre.Margin = New-Object System.Windows.Forms.Padding(0, 3, 10, 0)
    foreach ($m in 'Tüm işlemler', 'Kurulanlar', 'Güncellenenler', 'Kaldırılanlar', 'Hatalar') { [void]$filtre.Items.Add($m) }
    $filtre.SelectedIndex = 0
    $akis.Controls.Add($temizle); $akis.Controls.Add($filtre)
    $ust.Controls.Add($baslik); $ust.Controls.Add($altYazi); $ust.Controls.Add($akis)

    # Liste
    $liste = if ($tema) { New-Object WyListe } else { New-Object System.Windows.Forms.ListView }
    $liste.Dock = 'Fill'; $liste.View = 'Details'; $liste.FullRowSelect = $true; $liste.MultiSelect = $false
    $liste.BorderStyle = 'None'; $liste.BackColor = $cYuzey; $liste.ForeColor = $cYazi
    $liste.OwnerDraw = $true; $liste.HeaderStyle = 'Nonclickable'
    [void]$liste.Columns.Add('Zaman', 170)
    [void]$liste.Columns.Add('İşlem', 150)
    [void]$liste.Columns.Add('Uygulama', 260)
    [void]$liste.Columns.Add('Ayrıntı', 200)
    try {
        $il = New-Object System.Windows.Forms.ImageList
        $il.ImageSize = New-Object System.Drawing.Size(1, 38)
        $liste.SmallImageList = $il
        [System.Windows.Forms.Control].GetProperty('DoubleBuffered', [System.Reflection.BindingFlags]'NonPublic,Instance').SetValue($liste, $true, $null)
    }
    catch { }
    $gz = @{
        Zemin = New-Object System.Drawing.SolidBrush($cYuzey)
        Alt = New-Object System.Drawing.SolidBrush((Get-Renk 27 30 40))
        Secim = New-Object System.Drawing.SolidBrush((Get-Renk 42 52 78))
        Baslik = New-Object System.Drawing.SolidBrush($cZemin)
        Kenar = New-Object System.Drawing.Pen($cKenar, 1)
        Font = New-Object System.Drawing.Font('Segoe UI', 10)
        FontKucuk = New-Object System.Drawing.Font('Segoe UI', 9)
        FontHap = New-Object System.Drawing.Font('Segoe UI Semibold', 9)
        FontBaslik = New-Object System.Drawing.Font('Segoe UI Semibold', 8.5)
        TF = [System.Windows.Forms.TextFormatFlags]'Left, VerticalCenter, EndEllipsis, NoPrefix'
        TFOrta = [System.Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter, NoPrefix'
        Yazi = $cYazi; Soluk = $cSoluk
    }
    $liste.Add_DrawColumnHeader({
            param($s, $ea)
            $g = $ea.Graphics
            $g.FillRectangle($gz.Baslik, $ea.Bounds)
            $k = New-Object System.Drawing.Rectangle(($ea.Bounds.X + 14), $ea.Bounds.Y, [Math]::Max($ea.Bounds.Width - 14, 1), $ea.Bounds.Height)
            [System.Windows.Forms.TextRenderer]::DrawText($g, $ea.Header.Text.ToUpper(), $gz.FontBaslik, $k, $gz.Soluk, $gz.TF)
            $g.DrawLine($gz.Kenar, $ea.Bounds.X, ($ea.Bounds.Bottom - 1), $ea.Bounds.Right, ($ea.Bounds.Bottom - 1))
        })
    $liste.Add_DrawItem({ param($s, $ea) })
    $liste.Add_DrawSubItem({
            param($s, $ea)
            try {
                $g = $ea.Graphics
                $b = $ea.Bounds
                $z = if ($ea.Item.Selected) { $gz.Secim } elseif (($ea.ItemIndex % 2) -eq 1) { $gz.Alt } else { $gz.Zemin }
                $g.FillRectangle($z, $b)
                if ($ea.ColumnIndex -eq 1) {
                    # Islem: renkli hap
                    $r = $ea.Item.Tag.Renk
                    $renk = [System.Drawing.Color]::FromArgb($r[0], $r[1], $r[2])
                    $gen = [System.Windows.Forms.TextRenderer]::MeasureText($ea.SubItem.Text, $gz.FontHap).Width + 18
                    $hapR = New-Object System.Drawing.Rectangle(($b.X + 12), ($b.Y + 8), $gen, ($b.Height - 16))
                    $g.SmoothingMode = 'AntiAlias'
                    $yol = New-GuiYuvarlakYol $hapR.X $hapR.Y $hapR.Width $hapR.Height 10
                    $f = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(45, $renk))
                    $g.FillPath($f, $yol); $f.Dispose(); $yol.Dispose()
                    $g.SmoothingMode = 'Default'
                    [System.Windows.Forms.TextRenderer]::DrawText($g, $ea.SubItem.Text, $gz.FontHap, $hapR, $renk, $gz.TFOrta)
                }
                else {
                    $k = New-Object System.Drawing.Rectangle(($b.X + 14), $b.Y, [Math]::Max($b.Width - 14, 1), $b.Height)
                    $font = if ($ea.ColumnIndex -eq 2) { $gz.Font } else { $gz.FontKucuk }
                    $renk = if ($ea.ColumnIndex -eq 2) { $gz.Yazi } else { $gz.Soluk }
                    [System.Windows.Forms.TextRenderer]::DrawText($g, $ea.SubItem.Text, $font, $k, $renk, $gz.TF)
                }
            }
            catch { $s.OwnerDraw = $false }
        })
    $liste.Add_Resize({
            $w = $liste.Width - [System.Windows.Forms.SystemInformation]::VerticalScrollBarWidth
            $liste.Columns[0].Width = 170; $liste.Columns[1].Width = 150
            $kalan = [Math]::Max(200, $w - 320 - 4)
            $liste.Columns[2].Width = [int]($kalan * 0.55); $liste.Columns[3].Width = $kalan - $liste.Columns[2].Width
        })
    $listeKap = New-Object System.Windows.Forms.Panel
    $listeKap.Dock = 'Fill'; $listeKap.BackColor = $cKenar; $listeKap.Padding = New-Object System.Windows.Forms.Padding(1)
    $listeKap.Controls.Add($liste)

    # Bos durum
    $bos = New-Object System.Windows.Forms.Label
    $bos.Dock = 'Fill'; $bos.TextAlign = 'MiddleCenter'; $bos.ForeColor = $cSoluk; $bos.BackColor = $cYuzey
    $bos.Text = "Henüz kayıt yok.`n`nKurduğunuz, güncellediğiniz ve kaldırdığınız uygulamalar burada görünür."
    $bos.Visible = $false
    $listeKap.Controls.Add($bos)
    $bos.BringToFront()

    $altPanel = New-Object System.Windows.Forms.Panel
    $altPanel.Dock = 'Bottom'; $altPanel.Height = 66; $altPanel.BackColor = $cZemin
    $altPanel.Padding = New-Object System.Windows.Forms.Padding(0, 14, 0, 16)
    $kapat = New-GuiButon 'Kapat' 0 0 110 $cYuzey2 36 -Ikincil
    $kapat.Dock = 'Right'
    $kapat.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $altPanel.Controls.Add($kapat)
    $form.CancelButton = $kapat
    # Secili guncelleme kaydi icin: eski surume don
    $geriDon = New-GuiButon '↶  Önceki sürüme dön' 0 0 190 $cYuzey2 36 -Ikincil
    $geriDon.Dock = 'Left'
    $geriDon.Enabled = $false
    $altPanel.Controls.Add($geriDon)
    $ipucu = New-Object System.Windows.Forms.Label
    $ipucu.Dock = 'Fill'; $ipucu.ForeColor = $cSoluk; $ipucu.TextAlign = 'MiddleLeft'
    $ipucu.Padding = New-Object System.Windows.Forms.Padding(12, 0, 0, 0)
    $ipucu.Font = New-Object System.Drawing.Font('Segoe UI', 9)
    $ipucu.Text = 'Bir güncelleme sorun çıkardıysa satırını seçip önceki sürüme dönebilirsiniz.'
    $altPanel.Controls.Add($ipucu)
    $ipucu.BringToFront()
    $Script:GuiGeriDonIstek = $null
    $liste.Add_SelectedIndexChanged({
            $t = if ($liste.SelectedItems.Count) { $liste.SelectedItems[0].Tag } else { $null }
            $geriDon.Enabled = [bool]($t -and $t.Islem -ceq 'GUNCELLENDI' -and $Script:GuiKurulu.ContainsKey([string]$t.Id))
        })
    $geriDon.Add_Click({
            $t = $liste.SelectedItems[0].Tag
            $Script:GuiGeriDonIstek = @{ Id = [string]$t.Id; Eski = [string]$t.Eski }
            $form.Close()
        })

    $doldur = {
        $grup = @('', 'Kurulum', 'Guncelleme', 'Kaldirma', 'Hata')[$filtre.SelectedIndex]
        $liste.BeginUpdate()
        $liste.Items.Clear()
        $n = 0
        foreach ($k in $tum) {
            $tur = Get-GecmisTuru -Islem ([string]$k.Islem)
            if ($grup -and $tur.Grup -ne $grup) { continue }
            $detay = [string]$k.Detay
            $id = ($detay -split ' - ')[0] -creplace '^önyüklü:\s*', ''
            $ad = if ($k.Ad) { [string]$k.Ad } elseif ($Script:AdSozlugu -and $Script:AdSozlugu.ContainsKey($id)) { $Script:AdSozlugu[$id] } else { $id }
            $ayrinti = if ($k.Eski -and $k.Yeni) { "v$($k.Eski)  →  v$($k.Yeni)" } elseif ($k.Eski) { "önceki: v$($k.Eski)" } elseif ($detay -ne $id) { $detay } elseif ($ad -ne $id) { $id } else { '' }
            $li = New-Object System.Windows.Forms.ListViewItem((Format-GecmisZamani ([string]$k.Zaman)))
            [void]$li.SubItems.Add($tur.Ad)
            [void]$li.SubItems.Add($ad)
            [void]$li.SubItems.Add($ayrinti)
            $li.Tag = @{ Renk = $tur.Renk; Id = $id; Eski = [string]$k.Eski; Islem = [string]$k.Islem }
            [void]$liste.Items.Add($li)
            $n++
        }
        $liste.EndUpdate()
        $bos.Visible = ($n -eq 0)
        $altYazi.Text = if ($tum.Count -eq 0) { 'Bu bilgisayarda yapılan işlemler' } else { "$n kayıt gösteriliyor (toplam $($tum.Count))" }
    }
    $filtre.Add_SelectedIndexChanged({ & $doldur })
    $temizle.Add_Click({
            $c = $Script:MesajKutusu::Show("İşlem geçmişinin tamamı silinecek. Uygulamalar etkilenmez.`n`nDevam edilsin mi?", 'Geçmişi temizle', 'YesNo', 'Question', 'Button2')
            if ($c -ne [System.Windows.Forms.DialogResult]::Yes) { return }
            try { Remove-Item -LiteralPath (Get-GecmisDosyasi) -Force -ErrorAction Stop } catch { }
            $tum.Clear()
            & $doldur
        })
    & $doldur

    $form.Controls.Add($listeKap)
    $form.Controls.Add($altPanel)
    $form.Controls.Add($ust)
    $sahip = if ($tema) { [WyMesaj]::Sahip } else { $null }
    if ($sahip -and -not $sahip.IsDisposed -and $sahip.Visible) { [void]$form.ShowDialog($sahip) } else { $form.StartPosition = 'CenterScreen'; [void]$form.ShowDialog() }
    $form.Dispose()
    foreach ($v in $gz.Values) { if ($v -is [System.IDisposable]) { $v.Dispose() } }
    # Pencere kapandiktan sonra: istenen geri donus
    if ($Script:GuiGeriDonIstek) {
        $istek = $Script:GuiGeriDonIstek
        $Script:GuiGeriDonIstek = $null
        Restore-GuiOncekiSurum -Id $istek.Id -Eski $istek.Eski
    }
}

# ==================================================================
# Sagdaki ayrinti paneli: secili uygulamanin bilgileri ve hizli islemler
# winget show ciktisi Id basina onbellege alinir.
# ==================================================================
$Script:GuiBilgiOnbellek = @{}
$Script:GuiDetayId = $null
$Script:GuiArkaPlanIs = $false

# winget show ciktisini anahtar/deger tablosuna cevirir
function ConvertFrom-WingetShow {
    param([string[]]$Satirlar)
    $h = @{}
    $sonAnahtar = $null
    foreach ($ham in $Satirlar) {
        $s = [string]$ham
        $cr = $s.LastIndexOf("`r"); if ($cr -ge 0) { $s = $s.Substring($cr + 1) }
        $m = [regex]::Match($s, '^([A-Z][A-Za-z ]{1,30}):\s*(.*)$')
        if ($m.Success) {
            $sonAnahtar = $m.Groups[1].Value.Trim()
            if (-not $h.ContainsKey($sonAnahtar)) { $h[$sonAnahtar] = $m.Groups[2].Value.Trim() }
            else { $sonAnahtar = $null }
        }
        elseif ($sonAnahtar -eq 'Description' -and $s.StartsWith(' ') -and $s.Trim()) {
            $h['Description'] = ($h['Description'] + ' ' + $s.Trim()).Trim()
        }
        else { $sonAnahtar = $null }
    }
    return $h
}

function Get-GuiWingetBilgi {
    param([Parameter(Mandatory)][string]$Id)
    if ($Script:GuiBilgiOnbellek.ContainsKey($Id)) { return $Script:GuiBilgiOnbellek[$Id] }
    $yol = Get-WingetYolu
    if (-not $yol) { return $null }
    $arg = @('show', '--id', $Id, '-e', '--accept-source-agreements', '--disable-interactivity')
    if ($Id -cmatch '^[0-9A-Z]{12}$') { $arg += @('--source', 'msstore') }
    $satirlar = @(Invoke-WingetCikti -WingetYolu $yol -Argumanlar $arg)
    $h = ConvertFrom-WingetShow -Satirlar $satirlar
    if ($h.Count -gt 0) { $Script:GuiBilgiOnbellek[$Id] = $h }
    return $h
}

# Paneli secili uygulamaya gore doldurur. winget bilgisi yoksa
# kisa bir gecikmeyle (zamanlayici) arka planda getirilir.
function Update-GuiDetay {
    $u = $Script:UI
    $p = $u.Detay
    if (-not $p) { return }
    $id = $Script:GuiDetayId
    if (-not $id) { $p.Visible = $false; return }
    $d = $u.DetayOgeleri
    $ad = Get-AdByIdGui -Id $id
    $d.Ad.Text = $ad
    $d.Kimlik.Text = $id
    $d.Simge.Tag = $id
    $d.Simge.Invalidate()

    $kurulu = $Script:GuiKurulu.ContainsKey($id)
    $guncel = $Script:GuiGuncellemeler.Contains($id)
    $sabit = $Script:GuiSabitler.Contains($id)
    $surum = if ($kurulu) { [string]$Script:GuiKurulu[$id] } else { '' }
    # Adindan eslesen kurulu uygulama (orn. Store'dan kurulan Spotify)
    $adEsl = if (-not $kurulu -and -not $guncel) { Get-GuiAdEslesmesi -Ad (Get-AdByIdGui -Id $id) -Id $id } else { $null }
    if ($adEsl) { $kurulu = $true; $surum = $adEsl.Surum }
    if ($guncel) {
        $g = $Script:GuiGuncellemeler[$id]
        $d.Durum.Text = "Güncelleme var:  $($g.Mevcut) → $($g.Yeni)"; $d.Durum.ForeColor = $u.RenkGuncelleme
    }
    elseif ($sabit -and $kurulu) { $d.Durum.Text = "Sabitlendi:  v$surum (güncelleme yok sayılıyor)"; $d.Durum.ForeColor = $u.RenkSoluk }
    elseif ($kurulu) { $d.Durum.Text = if ($surum) { "Kurulu:  v$surum" } else { 'Kurulu' }; $d.Durum.ForeColor = $u.RenkYesil }
    else { $d.Durum.Text = 'Kurulu değil'; $d.Durum.ForeColor = $u.RenkSoluk }

    $tr = if ($Script:UygulamaAciklamalari.ContainsKey($id)) { $Script:UygulamaAciklamalari[$id] } else { '' }
    $d.Ozet.Text = $tr
    $d.Ozet.Visible = [bool]$tr

    # Dugmeler
    $d.Kur.Text = if ($guncel) { 'Güncelle' } elseif ($kurulu) { 'Güncel' } else { 'Kur' }
    $d.Kur.Enabled = -not $Script:GuiMesgul -and (-not $kurulu -or $guncel)
    $d.Kaldir.Visible = $kurulu -and -not ($adEsl -and $adEsl.TakmaAdla)
    $d.Kaldir.Enabled = -not $Script:GuiMesgul
    $d.Sabit.Visible = $kurulu -and -not $adEsl
    $d.Sabit.Text = if ($sabit) { 'Sabitlemeyi kaldır' } else { 'Bu sürümde kalsın' }
    $d.Sabit.Enabled = -not $Script:GuiMesgul
    $d.Favori.Text = if ($Script:GuiFavoriler -and $Script:GuiFavoriler.Contains($id)) { '★  Favorilerde' } else { '☆  Favorilere ekle' }

    # winget bilgileri
    if ($Script:GuiBilgiOnbellek.ContainsKey($id)) {
        $h = $Script:GuiBilgiOnbellek[$id]
        $satir = New-Object System.Collections.Generic.List[string]
        foreach ($c in @(@('Publisher', 'Yayıncı'), @('Version', 'Son sürüm'), @('License', 'Lisans'), @('Moniker', 'Kısa ad'))) {
            if ($h[$c[0]]) { $satir.Add("$($c[1]):  $($h[$c[0]])") }
        }
        $d.Bilgi.Text = ($satir -join "`n")
        $ac = [string]$h['Description']
        if ($ac.Length -gt 300) { $ac = $ac.Substring(0, 297).TrimEnd() + '...' }
        $d.Aciklama.Text = $ac
        $site = if ($h['Homepage']) { $h['Homepage'] } elseif ($h['Publisher Url']) { $h['Publisher Url'] } else { '' }
        $d.Site.Tag = $site
        $d.Site.Visible = [bool]$site
        $d.Site.Text = if ($site) { 'Web sitesini aç  ↗' } else { '' }
    }
    else {
        $d.Bilgi.Text = if ($Script:GuiMesgul) { 'Ayrıntılar işlem bitince yüklenecek.' } else { 'Ayrıntılar yükleniyor...' }
        $d.Aciklama.Text = ''
        $d.Site.Visible = $false
        if (-not $Script:GuiMesgul) { $u.DetayZamanlayici.Stop(); $u.DetayZamanlayici.Start() }
    }
    if (-not $p.Visible) {
        # Sutunlari once daralt, sonra paneli ac: yoksa liste bir an tasar ve yatay cubuk kalir
        Update-GuiKolonlar -ListeGenisligi ($u.Liste.Width - $p.Width)
        $p.Visible = $true
    }
}

# Zamanlayici: secim bir sure degismezse winget show calistirilir
function Invoke-GuiDetayYukle {
    $u = $Script:UI
    $u.DetayZamanlayici.Stop()
    $id = $Script:GuiDetayId
    if (-not $id -or $Script:GuiBilgiOnbellek.ContainsKey($id)) { return }
    if ($Script:GuiMesgul -or $Script:GuiArkaPlanIs) { $u.DetayZamanlayici.Start(); return }
    $Script:GuiArkaPlanIs = $true
    try { [void](Get-GuiWingetBilgi -Id $id) }
    catch { }
    finally { $Script:GuiArkaPlanIs = $false }
    if (-not $Script:GuiBilgiOnbellek.ContainsKey($id)) { $Script:GuiBilgiOnbellek[$id] = @{} }
    # Web sitesi artik biliniyor: logosu yoksa indirilebilir
    if ($Script:GuiSimgeler.ContainsKey($id) -and -not $Script:GuiSimgeler[$id]) { $Script:GuiSimgeler.Remove($id); $Script:UI.Liste.Invalidate() }
    if ($Script:GuiDetayId -eq $id) { Update-GuiDetay }
}

# ==================================================================
# Yazarken arama: yazmayi biraktiktan kisa sure sonra winget'te de arar,
# sonuclar katalogdakilerin altina eklenir.
# ==================================================================
$Script:GuiCanliSorgu = ''
$Script:GuiCanliSonuclar = @()

function Invoke-GuiCanliArama {
    $u = $Script:UI
    $u.AramaZamanlayici.Stop()
    $q = $u.Arama.Text.Trim()
    if ($q.Length -lt 3 -or $q -eq $Script:GuiCanliSorgu) { return }
    if ($Script:GuiMesgul -or $Script:GuiArkaPlanIs) { $u.AramaZamanlayici.Start(); return }
    $Script:GuiArkaPlanIs = $true
    $u.Durum.Text = "winget'te de aranıyor: $q"
    try { $bulunan = @(Search-WingetUygulama -Sorgu $q) }
    catch { $bulunan = @() }
    finally { $Script:GuiArkaPlanIs = $false; $u.Durum.Text = '' }
    # Arama surerken metin degistiyse bu sonuclar eskidi
    if ($u.Arama.Text.Trim() -ne $q) { return }
    $Script:GuiCanliSorgu = $q
    $Script:GuiCanliSonuclar = @($bulunan | Select-Object -First 40 | Sort-Object { if ($_.Kaynak -eq 'msstore') { 1 } else { 0 } } | ForEach-Object {
            $ad = [string]$_.Ad
            if ($_.Kaynak -eq 'msstore') { $ad = "$ad  (Microsoft Store)" }
            [pscustomobject]@{ Id = [string]$_.Id; Ad = $ad; Kaynak = [string]$_.Kaynak }
        })
    foreach ($s in $Script:GuiCanliSonuclar) { if (-not $Script:AdSozlugu.ContainsKey($s.Id)) { $Script:AdSozlugu[$s.Id] = $s.Ad } }
    Update-GuiListe
}

# ==================================================================
# Onceki surume donme: guncelleme bir sey bozduysa, gecmiste kayitli
# eski surum tek tikla geri kurulur (istenirse o surumde sabitlenir).
# ==================================================================

# Bu uygulamanin gecmisteki en son guncelleme kaydi (eski surumu biliniyorsa)
function Get-GuiSonGuncelleme {
    param([string]$Id)
    $dosya = Get-GecmisDosyasi
    if (-not $Id -or -not (Test-Path -LiteralPath $dosya)) { return $null }
    $satirlar = [System.IO.File]::ReadAllLines($dosya, [System.Text.Encoding]::UTF8)
    for ($i = $satirlar.Count - 1; $i -ge 0; $i--) {
        if ($satirlar[$i].IndexOf($Id, [System.StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
        try { $k = $satirlar[$i] | ConvertFrom-Json } catch { continue }
        if ([string]$k.Detay -ne $Id) { continue }
        if ([string]$k.Islem -ceq 'GUNCELLENDI' -and $k.Eski) { return $k }
        # Daha yeni bir geri alma ya da kurulum varsa eski kayit gecersiz
        if ([string]$k.Islem -ceq 'GERI ALINDI') { return $null }
    }
    return $null
}

function Restore-GuiOncekiSurum {
    param([Parameter(Mandatory)][string]$Id, [string]$Eski)
    $ad = Get-AdByIdGui -Id $Id
    if ($Script:GuiMesgul) {
        [void]$Script:MesajKutusu::Show('Bir işlem sürüyor. Bitince tekrar deneyin.', 'Bilgi', 'OK', 'Information')
        return
    }
    if (-not $Eski) {
        $k = Get-GuiSonGuncelleme -Id $Id
        if ($k) { $Eski = [string]$k.Eski }
    }
    if (-not $Eski) {
        # Eski surum kayitli degil (or. bu ozellikten once guncellendi): surum secimi
        $c = $Script:MesajKutusu::Show("$ad için önceki sürüm kaydı yok.`n`nSürüm listesinden seçerek kurmak ister misiniz?", 'Önceki sürüme dön', 'YesNo', 'Question')
        if ($c -eq [System.Windows.Forms.DialogResult]::Yes) { Start-GuiSurumSecerekKur -Id $Id }
        return
    }
    $Script:UI.Durum.Text = "Sürümler kontrol ediliyor: $ad"
    try { $surumler = @(Get-UygulamaVersiyonlari -Id $Id) } catch { $surumler = @() }
    finally { $Script:UI.Durum.Text = '' }
    if ($surumler.Count -gt 0 -and -not ($surumler -contains $Eski)) {
        $c = $Script:MesajKutusu::Show("$ad için v$Eski artık winget'te bulunmuyor.`n`nBaşka bir sürüm seçmek ister misiniz?", 'Önceki sürüme dön', 'YesNo', 'Warning')
        if ($c -eq [System.Windows.Forms.DialogResult]::Yes) { Start-GuiSurumSecerekKur -Id $Id }
        return
    }
    $simdiki = if ($Script:GuiKurulu.ContainsKey($Id)) { [string]$Script:GuiKurulu[$Id] } else { '' }
    $neden = if ($simdiki -and $simdiki -ne $Eski) { "şu anki v$simdiki yerine v$Eski kurulacak." } else { "v$Eski kurulacak." }
    $c = $Script:MesajKutusu::Show("$ad önceki sürümüne döndürülecek: $neden`n`nBu sürümde sabitlensin mi? Sabitlenirse yeni sürüm yeniden önerilmez.`n`nEvet: geri dön ve sabitle`nHayır: yalnızca geri dön", 'Önceki sürüme dön', 'YesNoCancel', 'Question', 'Button1')
    if ($c -eq [System.Windows.Forms.DialogResult]::Cancel) { return }
    Start-GuiKurulum -Idler @($Id) -Versiyon $Eski
    if ($Script:GuiSonBasarili -contains $Id) {
        Write-OturumLog -Islem 'GERI ALINDI' -Detay $Id -Ek @{ Eski = $simdiki; Yeni = $Eski }
        Write-GuiLog "$ad, v$Eski sürümüne döndürüldü." 'LimeGreen'
        if ($c -eq [System.Windows.Forms.DialogResult]::Yes) { Set-GuiSabit -Id $Id -Sabit $true }
    }
}

# ==================================================================
# Cevrimdisi kurulum paketi: secilen uygulamalarin kurulum dosyalari
# (winget download) bir klasore indirilir; yanina, interneti olmayan
# bir bilgisayarda hepsini sessizce kuran KUR.bat yazilir.
# ==================================================================
$Script:CevrimdisiKurBetigi = @'
# Cevrimdisi uygulama kurulumu (WinDeck ile hazirlandi).
# Bu klasordeki her alt klasor bir uygulamadir: kurulum dosyasi + bilgi dosyasi (.yaml).
$kimlik = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $kimlik.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    try { Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"") }
    catch { Write-Host 'Yönetici izni verilmedi, kurulum yapılamadı.' -ForegroundColor Red; Read-Host 'Kapatmak için Enter' }
    exit
}
$kok = Split-Path -Parent $PSCommandPath
$Host.UI.RawUI.WindowTitle = 'Çevrimdışı uygulama kurulumu'
function Get-Alan([string]$Metin, [string]$Ad) {
    $m = [regex]::Match($Metin, "(?m)^\s*-?\s*$Ad\s*:\s*(.+?)\s*$")
    if ($m.Success) { return $m.Groups[1].Value.Trim().Trim("'").Trim('"') } else { return '' }
}
function Get-SessizParametre([string]$Tur) {
    switch ($Tur) {
        'inno' { return '/SP- /VERYSILENT /SUPPRESSMSGBOXES /NORESTART' }
        'nullsoft' { return '/S' }
        'burn' { return '/quiet /norestart' }
        default { return '' }
    }
}
Write-Host ''
Write-Host '  Çevrimdışı uygulama kurulumu' -ForegroundColor Cyan
Write-Host '  ----------------------------' -ForegroundColor DarkGray
$tamam = 0; $sorunlu = New-Object System.Collections.Generic.List[string]
foreach ($kl in @(Get-ChildItem -LiteralPath $kok -Directory | Sort-Object Name)) {
    $yaml = Get-ChildItem -LiteralPath $kl.FullName -Filter *.yaml -File | Select-Object -First 1
    if (-not $yaml) { continue }
    $bilgi = [System.IO.File]::ReadAllText($yaml.FullName)
    $ad = Get-Alan $bilgi 'PackageName'; if (-not $ad) { $ad = $kl.Name }
    $tur = (Get-Alan $bilgi 'InstallerType').ToLower()
    $icTur = (Get-Alan $bilgi 'NestedInstallerType').ToLower()
    $sessiz = Get-Alan $bilgi 'Silent'
    $dosya = Get-ChildItem -LiteralPath $kl.FullName -File | Where-Object { $_.Extension -ne '.yaml' -and $_.BaseName -eq $yaml.BaseName } | Select-Object -First 1
    Write-Host ''
    Write-Host "  $ad kuruluyor..." -ForegroundColor White
    if (-not $dosya) { Write-Host '    Kurulum dosyası bulunamadı.' -ForegroundColor Red; $sorunlu.Add($ad); continue }
    try {
        $yol = $dosya.FullName
        $programKlasoru = Join-Path $env:LOCALAPPDATA ('Programs\' + $kl.Name)
        if ($tur -eq 'zip') {
            $acilan = Join-Path $env:TEMP ('cevrimdisi_' + $kl.Name)
            Expand-Archive -LiteralPath $yol -DestinationPath $acilan -Force
            $ic = Get-Alan $bilgi 'RelativeFilePath'
            if ($icTur -eq 'portable' -or -not $ic) {
                [void](New-Item -ItemType Directory -Path $programKlasoru -Force)
                Copy-Item -Path (Join-Path $acilan '*') -Destination $programKlasoru -Recurse -Force
                Write-Host "    Klasöre kopyalandı: $programKlasoru" -ForegroundColor Green
                $tamam++; continue
            }
            $yol = Join-Path $acilan $ic
            $tur = $icTur
        }
        $kod = 0
        if ($tur -eq 'msi' -or $tur -eq 'wix') {
            $p = if ($sessiz) { $sessiz } else { '/qn /norestart' }
            $kod = (Start-Process msiexec.exe -ArgumentList "/i `"$yol`" $p" -Wait -PassThru).ExitCode
        }
        elseif ($tur -eq 'msix' -or $tur -eq 'appx') {
            Add-AppxPackage -Path $yol -ErrorAction Stop
        }
        elseif ($tur -eq 'portable') {
            [void](New-Item -ItemType Directory -Path $programKlasoru -Force)
            Copy-Item -LiteralPath $yol -Destination $programKlasoru -Force
            Write-Host "    Klasöre kopyalandı: $programKlasoru" -ForegroundColor Green
        }
        else {
            $p = if ($sessiz) { $sessiz } else { Get-SessizParametre $tur }
            if ($p) { $kod = (Start-Process -FilePath $yol -ArgumentList $p -Wait -PassThru).ExitCode }
            else {
                Write-Host '    Sessiz kurulum bilgisi yok: kurulum penceresi açılacak, adımları siz tamamlayın.' -ForegroundColor Yellow
                $kod = (Start-Process -FilePath $yol -Wait -PassThru).ExitCode
            }
        }
        if ($kod -eq 0 -or $kod -eq 3010 -or $kod -eq 1641) {
            Write-Host '    Kuruldu.' -ForegroundColor Green
            if ($kod -ne 0) { Write-Host '    (Bilgisayarı yeniden başlatmanız gerekebilir.)' -ForegroundColor Yellow }
            $tamam++
        }
        else { Write-Host "    Kurulum bitti ama hata kodu döndü: $kod" -ForegroundColor Yellow; $sorunlu.Add($ad) }
    }
    catch { Write-Host "    Kurulamadı: $($_.Exception.Message)" -ForegroundColor Red; $sorunlu.Add($ad) }
}
Write-Host ''
Write-Host "  Bitti: $tamam uygulama kuruldu." -ForegroundColor Cyan
if ($sorunlu.Count) { Write-Host ("  Sorun çıkanlar: " + ($sorunlu -join ', ')) -ForegroundColor Yellow }
Write-Host ''
Read-Host '  Kapatmak için Enter'
'@

function Save-GuiCevrimdisiPaket {
    # Klasor verilirse secim penceresi acilmaz (otomasyon/test); KlasoruAcma ile Explorer acilmaz
    param([string]$Klasor, [switch]$KlasoruAcma)
    $secili = @($Script:GuiSecili | ForEach-Object { [string]$_ })
    if ($secili.Count -eq 0) {
        [void]$Script:MesajKutusu::Show("Önce indirmek istediğiniz uygulamaları listeden işaretleyin.`n`nİşaretlenen uygulamaların kurulum dosyaları bir klasöre (ya da USB belleğe) indirilir. O klasördeki KUR.bat, interneti olmayan bir bilgisayarda hepsini kurar.", 'Çevrimdışı kurulum paketi', 'OK', 'Information')
        return
    }
    # Microsoft Store uygulamalari cevrimdisi indirilemez (Microsoft hesabi ister)
    $store = @($secili | Where-Object { $_ -cmatch '^[0-9A-Z]{12}$' })
    $idler = @($secili | Where-Object { $_ -cnotmatch '^[0-9A-Z]{12}$' })
    if ($idler.Count -eq 0) {
        [void]$Script:MesajKutusu::Show('Seçilenlerin hepsi Microsoft Store uygulaması. Store uygulamaları çevrimdışı pakete eklenemez.', 'Çevrimdışı kurulum paketi', 'OK', 'Information')
        return
    }
    if (-not $Klasor) {
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = "$($idler.Count) uygulamanın kurulum dosyaları nereye indirilsin? (USB bellek de seçebilirsiniz; içine yeni bir klasör açılır.)"
    $dlg.SelectedPath = [Environment]::GetFolderPath('Desktop')
    if ($dlg.ShowDialog($Script:UI.Form) -ne [System.Windows.Forms.DialogResult]::OK) { $dlg.Dispose(); return }
    $Klasor = $dlg.SelectedPath
    $dlg.Dispose()
    }
    $hedef = Join-Path $Klasor ('Uygulama Paketi ' + (Get-Date -Format 'yyyy-MM-dd HH.mm'))
    try { [void](New-Item -ItemType Directory -Path $hedef -Force -ErrorAction Stop) }
    catch {
        [void]$Script:MesajKutusu::Show("Klasör oluşturulamadı:`n$hedef`n`n$($_.Exception.Message)", 'Çevrimdışı kurulum paketi', 'OK', 'Error')
        return
    }
    $w = Get-WingetYolu
    $tamam = New-Object System.Collections.Generic.List[string]
    $sorunlu = New-Object System.Collections.Generic.List[string]
    $Script:GuiCanliDurum.Clear()
    $Script:GuiIptal = $false
    Set-GuiMesgul $true
    $ilerleme = New-GuiIlerlemeBlogu 'İndiriliyor'
    try {
        Write-GuiLog "$($idler.Count) uygulamanın kurulum dosyası indiriliyor: $hedef" 'Cyan'
        foreach ($id in $idler) { Set-GuiCanliDurum -Id $id -Metin 'Sırada' }
        $i = 0
        foreach ($id in $idler) {
            if ($Script:GuiIptal) { break }
            $i++
            $ad = Get-AdByIdGui -Id $id
            & $ilerleme ($i - 1) $idler.Count $ad
            Set-GuiCanliDurum -Id $id -Metin 'İndiriliyor...'
            $klasor = Join-Path $hedef (Get-GuiLogoDosyaAdi $id)
            [void](Invoke-WingetCikti -WingetYolu $w -Argumanlar @('download', '--id', $id, '-e', '-d', $klasor, '--accept-package-agreements', '--accept-source-agreements', '--disable-interactivity'))
            $kod = $Script:SonWingetKodu
            $yaml = @(Get-ChildItem -LiteralPath $klasor -Filter *.yaml -File -ErrorAction SilentlyContinue)
            if ($kod -eq 0 -and $yaml.Count -gt 0) {
                $boyut = (Get-ChildItem -LiteralPath $klasor -File -Recurse | Measure-Object Length -Sum).Sum
                Set-GuiCanliDurum -Id $id -Metin '✓ İndirildi'
                Write-GuiLog "  $ad indirildi ($([Math]::Round($boyut / 1MB, 1)) MB)" 'LimeGreen'
                Write-OturumLog -Islem 'INDIRILDI' -Detay $id
                $tamam.Add($ad)
            }
            else {
                $neden = if ($kod) { Get-WingetHataAciklamasi $kod } else { 'Kurulum dosyası alınamadı.' }
                Set-GuiCanliDurum -Id $id -Metin "✗ $neden"
                Write-GuiLog "  $ad indirilemedi: $neden" 'Tomato'
                $sorunlu.Add($ad)
                try { Remove-Item -LiteralPath $klasor -Recurse -Force -ErrorAction Stop } catch { }
            }
        }
        & $ilerleme $idler.Count $idler.Count ''
        if ($tamam.Count -gt 0) {
            $utf8Bom = New-Object System.Text.UTF8Encoding $true
            [System.IO.File]::WriteAllText((Join-Path $hedef 'Kur.ps1'), $Script:CevrimdisiKurBetigi.Replace("`r`n", "`n").Replace("`n", "`r`n"), $utf8Bom)
            [System.IO.File]::WriteAllText((Join-Path $hedef 'KUR.bat'), "@echo off`r`npowershell.exe -NoProfile -ExecutionPolicy Bypass -File `"%~dp0Kur.ps1`"`r`n", (New-Object System.Text.ASCIIEncoding))
            $benioku = @(
                'ÇEVRİMDIŞI UYGULAMA KURULUM PAKETİ'
                '=================================='
                ''
                "Hazırlanma: $(Get-Date -Format 'dd.MM.yyyy HH:mm')"
                ''
                'Bu klasörü (ya da USB belleği) kurulum yapılacak bilgisayara götürün ve'
                'KUR.bat dosyasına çift tıklayın. Yönetici izni istenir; ardından buradaki'
                'uygulamaların hepsi internet olmadan, sırayla ve sessizce kurulur.'
                ''
                'İçindeki uygulamalar:'
            ) + @($tamam | ForEach-Object { "  - $_" })
            [System.IO.File]::WriteAllLines((Join-Path $hedef 'BENİOKU.txt'), [string[]]$benioku, $utf8Bom)
        }
    }
    finally { Set-GuiMesgul $false }
    $metin = "$($tamam.Count) uygulamanın kurulum dosyası indirildi.`n`nKlasör: $hedef`n`nBu klasörü başka bilgisayara götürüp KUR.bat dosyasını çalıştırmanız yeterli; internet gerekmez."
    if ($sorunlu.Count) { $metin += "`n`nİndirilemeyenler: " + ($sorunlu -join ', ') }
    if ($store.Count) { $metin += "`n`nMicrosoft Store uygulamaları pakete eklenmedi ($($store.Count) adet)." }
    if ($Script:GuiIptal) { $metin = "İndirme durduruldu. $metin" }
    $ikon = if ($tamam.Count -eq 0) { 'Error' } elseif ($sorunlu.Count) { 'Warning' } else { 'Information' }
    [void]$Script:MesajKutusu::Show($metin, 'Çevrimdışı kurulum paketi', 'OK', $ikon)
    if ($tamam.Count -eq 0) { try { Remove-Item -LiteralPath $hedef -Recurse -Force -ErrorAction Stop } catch { } }
    elseif (-not $KlasoruAcma) { try { Start-Process explorer.exe -ArgumentList "`"$hedef`"" } catch { } }
}

# ==================================================================
# Pencere yerlesimi: acildigi ekrana sigar, son boyut/konum hatirlanir
# ==================================================================
function Set-GuiPencereYeri {
    param([System.Windows.Forms.Form]$Form, [int]$Gen, [int]$Yuk)
    $kayit = (Get-Ayarlar)['Pencere']
    if ($kayit) {
        try {
            $r = New-Object System.Drawing.Rectangle([int]$kayit.X, [int]$kayit.Y, [int]$kayit.W, [int]$kayit.H)
            # Kayitli yer bugun bagli bir ekranin icinde mi (ekran cikarilmis olabilir)
            foreach ($e in [System.Windows.Forms.Screen]::AllScreens) {
                $kesisim = [System.Drawing.Rectangle]::Intersect($e.WorkingArea, $r)
                if ($kesisim.Width * $kesisim.Height -ge ($r.Width * $r.Height * 0.8)) {
                    $Form.Bounds = $r
                    Resize-GuiPencereEkrana $Form
                    if ($kayit.Buyuk) { $Form.WindowState = [System.Windows.Forms.FormWindowState]::Maximized }
                    return
                }
            }
        }
        catch { }
    }
    $wa = ([System.Windows.Forms.Screen]::FromPoint([System.Windows.Forms.Cursor]::Position)).WorkingArea
    $Form.Size = New-Object System.Drawing.Size([Math]::Min($Gen, $wa.Width - 20), [Math]::Min($Yuk, $wa.Height - 20))
    $Form.Location = New-Object System.Drawing.Point(($wa.X + [int](($wa.Width - $Form.Width) / 2)), ($wa.Y + [int](($wa.Height - $Form.Height) / 2)))
}

# Pencere bulundugu ekrandan buyukse ya da tasiyorsa ekrana sigdirir
function Resize-GuiPencereEkrana {
    param([System.Windows.Forms.Form]$Form)
    if ($Form.WindowState -ne [System.Windows.Forms.FormWindowState]::Normal -or $Form.Left -le -5000) { return }
    $wa = ([System.Windows.Forms.Screen]::FromControl($Form)).WorkingArea
    $min = $Form.MinimumSize
    $yeniMin = New-Object System.Drawing.Size([Math]::Min($min.Width, $wa.Width), [Math]::Min($min.Height, $wa.Height))
    if ($yeniMin -ne $min) { $Form.MinimumSize = $yeniMin }
    $g = [Math]::Min($Form.Width, $wa.Width)
    $y = [Math]::Min($Form.Height, $wa.Height)
    $x = [Math]::Max($wa.X, [Math]::Min($Form.Left, $wa.Right - $g))
    $t = [Math]::Max($wa.Y, [Math]::Min($Form.Top, $wa.Bottom - $y))
    $yeni = New-Object System.Drawing.Rectangle($x, $t, $g, $y)
    if ($Form.Bounds -ne $yeni) { $Form.Bounds = $yeni }
}

function Save-GuiPencereYeri {
    param([System.Windows.Forms.Form]$Form)
    if ($Form.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized) { return }
    $b = if ($Form.WindowState -eq [System.Windows.Forms.FormWindowState]::Normal) { $Form.Bounds } else { $Form.RestoreBounds }
    if ($b.X -le -5000) { return }   # ekran disindaki test penceresi
    Set-Ayar -Ad 'Pencere' -Deger ([ordered]@{ X = $b.X; Y = $b.Y; W = $b.Width; H = $b.Height; Buyuk = ($Form.WindowState -eq [System.Windows.Forms.FormWindowState]::Maximized) })
}

# ==================================================================
# WinDeck logosu: koyu kare uzerinde ust uste uc kart (deste) ve
# indirme oku. Kod ile cizilir; her boyutta keskin durur.
# ==================================================================
$Script:UygulamaAdi = 'WinDeck'
$Script:UygulamaAltAdi = 'Uygulama Yükleyici'

function New-WinDeckLogo {
    param([int]$Boyut = 96)
    $bmp = New-Object System.Drawing.Bitmap($Boyut, $Boyut, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)
    # Tasarim 96x96 birimde yapildi, istenen boyuta olceklenir
    $o = $Boyut / 96.0
    $g.ScaleTransform([single]$o, [single]$o)
    $kutu = {
        param([single]$x, [single]$y, [single]$w, [single]$h, [single]$r)
        $p = New-Object System.Drawing.Drawing2D.GraphicsPath
        $p.AddArc($x, $y, 2 * $r, 2 * $r, 180, 90)
        $p.AddArc($x + $w - 2 * $r, $y, 2 * $r, 2 * $r, 270, 90)
        $p.AddArc($x + $w - 2 * $r, $y + $h - 2 * $r, 2 * $r, 2 * $r, 0, 90)
        $p.AddArc($x, $y + $h - 2 * $r, 2 * $r, 2 * $r, 90, 90)
        $p.CloseFigure()
        return , $p
    }
    $boya = {
        param($Yol, [int]$Kirmizi, [int]$Yesil, [int]$Mavi)
        $f = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb($Kirmizi, $Yesil, $Mavi))
        $g.FillPath($f, $Yol); $f.Dispose(); $Yol.Dispose()
    }
    & $boya (& $kutu 0 0 96 96 22) 20 26 43
    & $boya (& $kutu 24 30 36 44 6) 47 61 99
    & $boya (& $kutu 30 25 36 44 6) 59 111 224
    & $boya (& $kutu 36 20 36 44 6) 91 155 255
    # Indirme oku
    $kalem = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 4.5)
    $kalem.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $kalem.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $kalem.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $g.DrawLine($kalem, 54, 31, 54, 48)
    $g.DrawLines($kalem, [System.Drawing.PointF[]]@((New-Object System.Drawing.PointF(47, 42)), (New-Object System.Drawing.PointF(54, 49)), (New-Object System.Drawing.PointF(61, 42))))
    $kalem.Dispose()
    $g.Dispose()
    return $bmp
}

# Pencere/gorev cubugu simgesi (16-256 px, PNG gomulu .ico olarak bellekte)
function Get-WinDeckSimgeBaytlari {
    $boyutlar = @(16, 24, 32, 48, 64, 256)
    $pngler = foreach ($b in $boyutlar) {
        $bmp = New-WinDeckLogo -Boyut $b
        $ms = New-Object System.IO.MemoryStream
        $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
        $bmp.Dispose()
        , $ms.ToArray()
    }
    $cikis = New-Object System.IO.MemoryStream
    $w = New-Object System.IO.BinaryWriter($cikis)
    $w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$boyutlar.Count)
    $konum = 6 + 16 * $boyutlar.Count
    for ($i = 0; $i -lt $boyutlar.Count; $i++) {
        $b = $boyutlar[$i]
        $w.Write([byte]($b % 256)); $w.Write([byte]($b % 256))
        $w.Write([byte]0); $w.Write([byte]0)
        $w.Write([uint16]1); $w.Write([uint16]32)
        $w.Write([uint32]$pngler[$i].Length); $w.Write([uint32]$konum)
        $konum += $pngler[$i].Length
    }
    foreach ($p in $pngler) { $w.Write($p) }
    $w.Flush()
    return , $cikis.ToArray()
}

$Script:WinDeckSimge = $null
function Get-WinDeckSimge {
    if (-not $Script:WinDeckSimge) {
        try { $Script:WinDeckSimge = New-Object System.Drawing.Icon((New-Object System.IO.MemoryStream(, (Get-WinDeckSimgeBaytlari)))) }
        catch { $Script:WinDeckSimge = $null }
    }
    return $Script:WinDeckSimge
}

# ------------------------------------------------------------------
# Konsolsuz acilis. Konsol yalnizca grafik pencere acildiktan SONRA gizlenir;
# once cikan soru ve hatalar gorunur kalir. Soru sorulacaksa geri getirilir.
# (conhost ile acilir: Windows Terminal penceresi bu yolla gizlenemiyor.)
# ------------------------------------------------------------------
function Set-GuiKonsolGorunur {
    param([bool]$Gorunur)
    if (-not $Script:GizliKonsol) { return }
    try {
        if (-not ('WinDeckKonsol.Pencere' -as [type])) {
            Add-Type -Namespace WinDeckKonsol -Name Pencere -MemberDefinition '[DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow(); [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int n);'
        }
        $h = [WinDeckKonsol.Pencere]::GetConsoleWindow()
        if ($h -eq [IntPtr]::Zero) { return }
        [void][WinDeckKonsol.Pencere]::ShowWindow($h, $(if ($Gorunur) { 5 } else { 0 }))
        $Script:KonsolGizlendi = -not $Gorunur
    }
    catch { }
}

# Masaustu kisayolu (ve WinDeck.bat) icin calistirilacak komut
function Get-GuiBaslatmaKomutu {
    [pscustomobject]@{
        Program   = Join-Path $env:SystemRoot 'System32\conhost.exe'
        Arguman   = 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "{0}" -GizliKonsol' -f $Script:BetikYolu
    }
}

# Script'in yanina WinDeck.ico yazar (kisayol simgesi icin); varsa dokunmaz
function Save-WinDeckSimgeDosyasi {
    try {
        if (-not $Script:BetikYolu) { return }
        $yol = Join-Path (Split-Path -Parent $Script:BetikYolu) 'WinDeck.ico'
        if (-not (Test-Path -LiteralPath $yol)) { [System.IO.File]::WriteAllBytes($yol, (Get-WinDeckSimgeBaytlari)) }
    }
    catch { }
}

# ==================================================================
# Modern koyu tema motoru (C#). Pencere ilk acildiginda bir kez derlenir.
#  - WyTema   : renkler, koyu baslik cubugu / kaydirma cubugu, menuler
#  - WyButon  : yuvarlak koseli, yumusak gecisli dugme
#  - WyPanel  : yuvarlak koseli kutu (arama kutusu, logo, sayac)
#  - WyCombo  : koyu acilir liste
#  - WyMesaj  : koyu mesaj ve metin girisi kutulari (MessageBox/InputBox yerine)
# ==================================================================
$Script:TemaKodu = @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public static class WyTema
{
    public static Color Zemin = Color.FromArgb(16, 18, 24);
    public static Color Yuzey = Color.FromArgb(23, 26, 34);
    public static Color Yuzey2 = Color.FromArgb(31, 35, 46);
    public static Color Ust = Color.FromArgb(40, 45, 59);
    public static Color Kenar = Color.FromArgb(50, 56, 73);
    public static Color Yazi = Color.FromArgb(234, 236, 242);
    public static Color Soluk = Color.FromArgb(142, 150, 170);
    public static Color Pasif = Color.FromArgb(98, 105, 124);
    public static Color Vurgu = Color.FromArgb(82, 145, 255);
    public static Color Yesil = Color.FromArgb(34, 163, 104);
    public static Color Kirmizi = Color.FromArgb(214, 76, 82);
    public static Color Turuncu = Color.FromArgb(222, 142, 44);
    public static Color Secim = Color.FromArgb(42, 52, 78);

    [DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int s);
    [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)]
    private static extern int SetWindowTheme(IntPtr h, string app, string id);

    public static bool AcikMi = false;

    public static void TemaSec(bool acik)
    {
        AcikMi = acik;
        Zemin = acik ? Color.FromArgb(243, 245, 249) : Color.FromArgb(16, 18, 24);
        Yuzey = acik ? Color.FromArgb(255, 255, 255) : Color.FromArgb(23, 26, 34);
        Yuzey2 = acik ? Color.FromArgb(233, 236, 243) : Color.FromArgb(31, 35, 46);
        Ust = acik ? Color.FromArgb(224, 228, 238) : Color.FromArgb(40, 45, 59);
        Kenar = acik ? Color.FromArgb(205, 210, 222) : Color.FromArgb(50, 56, 73);
        Yazi = acik ? Color.FromArgb(28, 32, 42) : Color.FromArgb(234, 236, 242);
        Soluk = acik ? Color.FromArgb(92, 100, 120) : Color.FromArgb(142, 150, 170);
        Pasif = acik ? Color.FromArgb(150, 156, 172) : Color.FromArgb(98, 105, 124);
        Secim = acik ? Color.FromArgb(214, 227, 252) : Color.FromArgb(42, 52, 78);
    }

    public static GraphicsPath Yuvarlak(Rectangle r, int yaricap)
    {
        GraphicsPath p = new GraphicsPath();
        int d = Math.Max(1, Math.Min(yaricap * 2, Math.Min(r.Width, r.Height)));
        p.AddArc(r.X, r.Y, d, d, 180, 90);
        p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
        p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        p.CloseFigure();
        return p;
    }

    // c rengini zemine dogru "oran" kadar yaklastirir
    public static Color Karistir(Color c, Color zemin, double oran)
    {
        return Color.FromArgb((int)(c.R + (zemin.R - c.R) * oran), (int)(c.G + (zemin.G - c.G) * oran), (int)(c.B + (zemin.B - c.B) * oran));
    }

    public static Color Ac(Color c, int m)
    {
        // Acik renkli yuzeyde "ustune gelme" beyaza kacmasin: koyulastir
        if (AcikMi && c.R > 200 && c.G > 200) { m = m < 0 ? m : -m / 2; }
        return Color.FromArgb(c.A, Math.Max(0, Math.Min(255, c.R + m)), Math.Max(0, Math.Min(255, c.G + m)), Math.Max(0, Math.Min(255, c.B + m)));
    }

    // Koyu baslik cubugu + Windows 11 yuvarlak kose ve baslik rengi
    public static void KoyuBaslik(IntPtr h)
    {
        try
        {
            int bir = AcikMi ? 0 : 1;
            if (DwmSetWindowAttribute(h, 20, ref bir, 4) != 0) { DwmSetWindowAttribute(h, 19, ref bir, 4); }
            int renk = Zemin.R | (Zemin.G << 8) | (Zemin.B << 16);
            DwmSetWindowAttribute(h, 35, ref renk, 4);
            int kenar = Kenar.R | (Kenar.G << 8) | (Kenar.B << 16);
            DwmSetWindowAttribute(h, 34, ref kenar, 4);
            int kose = 2;
            DwmSetWindowAttribute(h, 33, ref kose, 4);
        }
        catch { }
    }

    public static void Cizim(Control c, bool acik)
    {
        if (!c.IsHandleCreated) { return; }
        SendMessage(c.Handle, 0x000B, (IntPtr)(acik ? 1 : 0), IntPtr.Zero);
        if (acik) { c.Invalidate(true); c.Update(); }
    }

    public static void KucukKose(IntPtr h)
    {
        try { int kose = 3; DwmSetWindowAttribute(h, 33, ref kose, 4); } catch { }
    }

    [DllImport("user32.dll")]
    private static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);

    public static void KoyuKaydirma(Control c)
    {
        try
        {
            SetWindowTheme(c.Handle, AcikMi ? "Explorer" : "DarkMode_Explorer", null);
            // Liste basliginin sutunlardan arta kalan kismi da koyu olsun
            if (c is ListView)
            {
                IntPtr baslik = SendMessage(c.Handle, 0x101F, IntPtr.Zero, IntPtr.Zero);
                if (baslik != IntPtr.Zero) { SetWindowTheme(baslik, AcikMi ? "ItemsView" : "DarkMode_ItemsView", null); }
            }
        }
        catch { }
    }

    public static void AgacaUygula(Control kok)
    {
        foreach (Control c in kok.Controls)
        {
            if (c is ListView || c is ListBox || c is RichTextBox || c is TreeView || c is ComboBox || (c is TextBox && ((TextBox)c).Multiline) || (c is ScrollableControl && ((ScrollableControl)c).AutoScroll))
            {
                KoyuKaydirma(c);
            }
            AgacaUygula(c);
        }
    }

    public static void PencereyeUygula(Form f)
    {
        f.HandleCreated += delegate(object s, EventArgs e) { KoyuBaslik(((Form)s).Handle); };
        if (f.IsHandleCreated) { KoyuBaslik(f.Handle); }
        f.Shown += delegate(object s, EventArgs e) { AgacaUygula((Form)s); };
    }

    // Menu ve tum alt menulerine koyu cizici uygular
    private static System.Collections.Generic.HashSet<object> islenen = new System.Collections.Generic.HashSet<object>();

    public static void Menu(ToolStripDropDown m)
    {
        if (!(m.Renderer is WyMenuCizici))
        {
            m.Renderer = new WyMenuCizici();
            m.BackColor = Yuzey2;
            m.ForeColor = Yazi;
            m.Font = new Font("Segoe UI", 10f);
            m.Padding = new Padding(2, 6, 2, 6);
            m.Opened += delegate(object s, EventArgs e) { KucukKose(((Control)s).Handle); };
        }
        foreach (ToolStripItem i in m.Items) { AltMenu(i); }
    }

    // Alt menuler sonradan doldurulabilir (orn. paket listesi): acilirken temayi yeniden uygula
    private static void AltMenu(ToolStripItem i)
    {
        i.Padding = new Padding(4, 5, 4, 5);
        ToolStripDropDownItem d = i as ToolStripDropDownItem;
        if (d == null) { return; }
        if (d.HasDropDownItems) { Menu(d.DropDown); }
        if (islenen.Add(d)) { d.DropDownOpening += delegate(object s, EventArgs e) { Menu(((ToolStripDropDownItem)s).DropDown); }; }
    }
}

public class WyMenuRenkleri : ProfessionalColorTable
{
    public override Color ToolStripDropDownBackground { get { return WyTema.Yuzey2; } }
    public override Color ImageMarginGradientBegin { get { return WyTema.Yuzey2; } }
    public override Color ImageMarginGradientMiddle { get { return WyTema.Yuzey2; } }
    public override Color ImageMarginGradientEnd { get { return WyTema.Yuzey2; } }
    public override Color MenuBorder { get { return WyTema.Kenar; } }
    public override Color MenuItemBorder { get { return WyTema.Secim; } }
    public override Color MenuItemSelected { get { return WyTema.Secim; } }
    public override Color SeparatorDark { get { return WyTema.Kenar; } }
    public override Color SeparatorLight { get { return WyTema.Kenar; } }
}

public class WyMenuCizici : ToolStripProfessionalRenderer
{
    public WyMenuCizici() : base(new WyMenuRenkleri()) { RoundedEdges = false; }

    protected override void OnRenderToolStripBackground(ToolStripRenderEventArgs e)
    {
        using (SolidBrush b = new SolidBrush(WyTema.Yuzey2)) { e.Graphics.FillRectangle(b, e.AffectedBounds); }
    }
    protected override void OnRenderToolStripBorder(ToolStripRenderEventArgs e)
    {
        using (Pen p = new Pen(WyTema.Kenar)) { e.Graphics.DrawRectangle(p, 0, 0, e.ToolStrip.Width - 1, e.ToolStrip.Height - 1); }
    }
    protected override void OnRenderImageMargin(ToolStripRenderEventArgs e) { }
    protected override void OnRenderMenuItemBackground(ToolStripItemRenderEventArgs e)
    {
        if (!e.Item.Selected || !e.Item.Enabled) { return; }
        Rectangle r = new Rectangle(5, 1, e.Item.Width - 10, e.Item.Height - 2);
        e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
        using (GraphicsPath yol = WyTema.Yuvarlak(r, 5))
        using (SolidBrush b = new SolidBrush(WyTema.Secim)) { e.Graphics.FillPath(b, yol); }
    }
    protected override void OnRenderItemText(ToolStripItemTextRenderEventArgs e)
    {
        e.TextColor = e.Item.Enabled ? WyTema.Yazi : WyTema.Pasif;
        base.OnRenderItemText(e);
    }
    protected override void OnRenderArrow(ToolStripArrowRenderEventArgs e)
    {
        e.ArrowColor = WyTema.Soluk;
        base.OnRenderArrow(e);
    }
    protected override void OnRenderSeparator(ToolStripSeparatorRenderEventArgs e)
    {
        int y = e.Item.Height / 2;
        using (Pen p = new Pen(WyTema.Kenar)) { e.Graphics.DrawLine(p, 12, y, e.Item.Width - 12, y); }
    }
    protected override void OnRenderItemCheck(ToolStripItemImageRenderEventArgs e)
    {
        Rectangle r = e.ImageRectangle;
        r = new Rectangle(r.X + (r.Width - 16) / 2, r.Y + (r.Height - 16) / 2, 16, 16);
        e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
        using (GraphicsPath yol = WyTema.Yuvarlak(r, 4))
        using (SolidBrush b = new SolidBrush(WyTema.Vurgu)) { e.Graphics.FillPath(b, yol); }
        using (Pen p = new Pen(Color.White, 2f))
        {
            e.Graphics.DrawLines(p, new Point[] { new Point(r.X + 4, r.Y + 8), new Point(r.X + 7, r.Y + 11), new Point(r.X + 12, r.Y + 5) });
        }
    }
}

// Yuvarlak koseli dugme. Cerceveli = ikincil (ince kenarli) dugme.
public class WyButon : Button
{
    private bool ustunde, basili;
    public bool Cerceveli;
    public int Yaricap = 8;

    public WyButon()
    {
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor, true);
        FlatStyle = FlatStyle.Flat;
        FlatAppearance.BorderSize = 0;
        Cursor = Cursors.Hand;
        ForeColor = Color.White;
    }
    protected override void OnMouseEnter(EventArgs e) { ustunde = true; Invalidate(); base.OnMouseEnter(e); }
    protected override void OnMouseLeave(EventArgs e) { ustunde = false; basili = false; Invalidate(); base.OnMouseLeave(e); }
    protected override void OnMouseDown(MouseEventArgs e) { basili = true; Invalidate(); base.OnMouseDown(e); }
    protected override void OnMouseUp(MouseEventArgs e) { basili = false; Invalidate(); base.OnMouseUp(e); }
    protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
    protected override void OnTextChanged(EventArgs e) { Invalidate(); base.OnTextChanged(e); }

    protected override void OnPaint(PaintEventArgs e)
    {
        Graphics g = e.Graphics;
        Color arka = Parent != null ? Parent.BackColor : WyTema.Zemin;
        g.Clear(arka);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        Color dolgu = BackColor;
        if (!Enabled) { dolgu = Cerceveli ? WyTema.Yuzey2 : WyTema.Karistir(BackColor, WyTema.Yuzey, 0.45); }
        else if (basili) { dolgu = WyTema.Ac(BackColor, -16); }
        else if (ustunde) { dolgu = WyTema.Ac(BackColor, 18); }
        Rectangle r = new Rectangle(0, 0, Width - 1, Height - 1);
        using (GraphicsPath yol = WyTema.Yuvarlak(r, Yaricap))
        {
            using (SolidBrush b = new SolidBrush(dolgu)) { g.FillPath(b, yol); }
            if (Cerceveli)
            {
                using (Pen p = new Pen(ustunde && Enabled ? WyTema.Ac(WyTema.Kenar, 30) : WyTema.Kenar)) { g.DrawPath(p, yol); }
            }
        }
        Color yazi = Enabled ? ForeColor : (Cerceveli ? WyTema.Pasif : WyTema.Yazi);
        TextRenderer.DrawText(g, Text, Font, new Rectangle(4, 0, Width - 8, Height), yazi,
            TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix);
    }
}

// Yuvarlak koseli kutu; Text varsa ortasina yazar (logo, sayac)
public class WyKart
{
    public string Id = "", Ad = "", Aciklama = "", Durum = "", Dugme = "Kur";
    public int Tur = 0;   // 0 Kur, 1 Guncelle, 2 Kurulu (pasif), 3 Kaldir, 4 islemde
    public Image Simge;
    public Color Rozet = Color.Gray;
}

// Kolay mod: buyuk kartlar, her kartta tek dugme
public class WyKartlar : Panel
{
    public System.Collections.Generic.List<WyKart> Kartlar = new System.Collections.Generic.List<WyKart>();
    public event EventHandler DugmeTik;
    public event EventHandler KartTik;
    public string TikId = "";
    public int TikTur = 0;
    public bool Kilitli = false;
    public string BosMetin = "";
    private const int Aralik = 12, Yukseklik = 164, EnAz = 216;
    private int uzerinde = -1;
    private bool dugmede = false;
    private readonly Font fAd = new Font("Segoe UI Semibold", 11f);
    private readonly Font fAciklama = new Font("Segoe UI", 9.5f);
    private readonly Font fKucuk = new Font("Segoe UI", 8.5f);
    private readonly Font fDugme = new Font("Segoe UI Semibold", 10f);
    private readonly Font fHarf = new Font("Segoe UI Semibold", 15f);

    public WyKartlar()
    {
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.Selectable, true);
        AutoScroll = true;
    }

    private int Sutun() { return Math.Max(1, (ClientSize.Width - Aralik) / (EnAz + Aralik)); }

    private Rectangle Alan(int i)
    {
        int s = Sutun();
        int g = (ClientSize.Width - Aralik - s * Aralik) / s;
        return new Rectangle(Aralik + (i % s) * (g + Aralik), Aralik + (i / s) * (Yukseklik + Aralik) + AutoScrollPosition.Y, g, Yukseklik);
    }

    private static Rectangle DugmeAlani(Rectangle k) { return new Rectangle(k.X + 14, k.Bottom - 46, k.Width - 28, 34); }

    public void Yenile(bool basaDon)
    {
        int s = Sutun();
        int satir = (Kartlar.Count + s - 1) / s;
        AutoScrollMinSize = new Size(0, Aralik + satir * (Yukseklik + Aralik));
        if (basaDon) { AutoScrollPosition = new Point(0, 0); }
        uzerinde = -1;
        Invalidate();
    }

    protected override void OnResize(EventArgs e) { base.OnResize(e); Yenile(false); }
    protected override void OnScroll(ScrollEventArgs se) { base.OnScroll(se); Invalidate(); }
    protected override void OnMouseWheel(MouseEventArgs e) { base.OnMouseWheel(e); Invalidate(); }

    protected override void OnPaint(PaintEventArgs e)
    {
        Graphics g = e.Graphics;
        g.Clear(BackColor);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.InterpolationMode = InterpolationMode.HighQualityBicubic;
        TextFormatFlags tek = TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix | TextFormatFlags.SingleLine;
        TextFormatFlags cok = TextFormatFlags.Left | TextFormatFlags.WordBreak | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix;
        TextFormatFlags orta = TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix;
        if (Kartlar.Count == 0 && BosMetin.Length > 0)
        {
            TextRenderer.DrawText(g, BosMetin, fAd, new Rectangle(0, 40, ClientSize.Width, 40), WyTema.Soluk, orta);
            return;
        }
        for (int i = 0; i < Kartlar.Count; i++)
        {
            Rectangle k = Alan(i);
            if (k.Bottom < 0 || k.Top > ClientSize.Height) { continue; }
            WyKart o = Kartlar[i];
            using (GraphicsPath yol = WyTema.Yuvarlak(new Rectangle(k.X, k.Y, k.Width - 1, k.Height - 1), 12))
            {
                using (SolidBrush b = new SolidBrush(WyTema.Yuzey)) { g.FillPath(b, yol); }
                using (Pen p = new Pen(i == uzerinde ? WyTema.Vurgu : WyTema.Kenar)) { g.DrawPath(p, yol); }
            }
            Rectangle s = new Rectangle(k.X + 14, k.Y + 14, 36, 36);
            if (o.Simge != null) { g.DrawImage(o.Simge, s); }
            else
            {
                using (GraphicsPath yol = WyTema.Yuvarlak(s, 9))
                using (SolidBrush b = new SolidBrush(o.Rozet)) { g.FillPath(b, yol); }
                string harf = o.Ad.TrimStart('★', ' ');
                if (harf.Length > 0) { TextRenderer.DrawText(g, harf.Substring(0, 1).ToUpper(), fHarf, s, Color.White, orta); }
            }
            TextRenderer.DrawText(g, o.Ad, fAd, new Rectangle(k.X + 58, k.Y + 14, k.Width - 68, 36), WyTema.Yazi, tek);
            TextRenderer.DrawText(g, o.Aciklama, fAciklama, new Rectangle(k.X + 14, k.Y + 56, k.Width - 28, 36), WyTema.Soluk, cok);
            if (o.Durum.Length > 0)
            {
                Color r = o.Durum.StartsWith("✗") ? WyTema.Kirmizi : (o.Tur == 1 ? WyTema.Vurgu : (o.Tur == 4 ? WyTema.Turuncu : WyTema.Yesil));
                TextRenderer.DrawText(g, o.Durum, fKucuk, new Rectangle(k.X + 14, k.Y + 96, k.Width - 28, 18), r, tek);
            }
            Rectangle d = DugmeAlani(k);
            Color dolgu = WyTema.Yuzey2, yazi = WyTema.Soluk, cerceve = Color.Empty;
            if (o.Tur == 0) { dolgu = Color.FromArgb(22, 132, 82); yazi = Color.White; }
            else if (o.Tur == 1) { dolgu = WyTema.Vurgu; yazi = Color.White; }
            else if (o.Tur == 3) { yazi = WyTema.Kirmizi; cerceve = WyTema.Kirmizi; }
            bool tiklanir = !Kilitli && o.Tur != 2 && o.Tur != 4;
            if (Kilitli && (o.Tur == 0 || o.Tur == 1 || o.Tur == 3)) { dolgu = WyTema.Yuzey2; yazi = WyTema.Pasif; cerceve = Color.Empty; }
            if (tiklanir && i == uzerinde && dugmede) { dolgu = WyTema.Ac(dolgu, 18); }
            using (GraphicsPath yol = WyTema.Yuvarlak(d, 8))
            {
                using (SolidBrush b = new SolidBrush(dolgu)) { g.FillPath(b, yol); }
                if (cerceve != Color.Empty) { using (Pen p = new Pen(cerceve)) { g.DrawPath(p, yol); } }
            }
            TextRenderer.DrawText(g, o.Dugme, fDugme, d, yazi, orta);
        }
    }

    private int Bul(Point p)
    {
        for (int i = 0; i < Kartlar.Count; i++) { if (Alan(i).Contains(p)) { return i; } }
        return -1;
    }

    protected override void OnMouseMove(MouseEventArgs e)
    {
        base.OnMouseMove(e);
        int i = Bul(e.Location);
        bool d = i >= 0 && DugmeAlani(Alan(i)).Contains(e.Location);
        if (i != uzerinde || d != dugmede)
        {
            uzerinde = i; dugmede = d;
            Cursor = i >= 0 ? Cursors.Hand : Cursors.Default;
            Invalidate();
        }
    }

    protected override void OnMouseLeave(EventArgs e) { base.OnMouseLeave(e); uzerinde = -1; dugmede = false; Invalidate(); }

    protected override void OnMouseClick(MouseEventArgs e)
    {
        base.OnMouseClick(e);
        if (e.Button != MouseButtons.Left) { return; }
        Focus();
        int i = Bul(e.Location);
        if (i < 0) { return; }
        TikId = Kartlar[i].Id;
        TikTur = Kartlar[i].Tur;
        if (DugmeAlani(Alan(i)).Contains(e.Location))
        {
            if (!Kilitli && TikTur != 2 && TikTur != 4 && DugmeTik != null) { DugmeTik(this, EventArgs.Empty); }
        }
        else if (KartTik != null) { KartTik(this, EventArgs.Empty); }
    }
}
public class WyPanel : Panel
{
    public int Yaricap = 10;
    public Color Cerceve = Color.Empty;
    public Color OdakCerceve = Color.Empty;
    public bool Odakli;
    public Color Dolgu = WyTema.Yuzey2;

    public WyPanel()
    {
        SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
    }
    [System.ComponentModel.Browsable(true)]
    public override string Text { get { return base.Text; } set { base.Text = value; Invalidate(); } }

    protected override void OnPaint(PaintEventArgs e)
    {
        Graphics g = e.Graphics;
        g.Clear(Parent != null ? Parent.BackColor : WyTema.Zemin);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        Rectangle r = new Rectangle(0, 0, Width - 1, Height - 1);
        using (GraphicsPath yol = WyTema.Yuvarlak(r, Yaricap))
        {
            using (SolidBrush b = new SolidBrush(Dolgu)) { g.FillPath(b, yol); }
            Color c = Odakli && OdakCerceve != Color.Empty ? OdakCerceve : Cerceve;
            if (c != Color.Empty) { using (Pen p = new Pen(c, Odakli ? 1.6f : 1f)) { g.DrawPath(p, yol); } }
        }
        if (!string.IsNullOrEmpty(Text))
        {
            TextRenderer.DrawText(g, Text.Trim(), Font, new Rectangle(0, 0, Width, Height), ForeColor,
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix);
        }
    }
}

// Koyu acilir liste (kapali hali ve acilan oge listesi)
public class WyCombo : ComboBox
{
    public WyCombo()
    {
        DrawMode = DrawMode.OwnerDrawFixed;
        DropDownStyle = ComboBoxStyle.DropDownList;
        FlatStyle = FlatStyle.Flat;
        BackColor = WyTema.Yuzey2;
        ForeColor = WyTema.Yazi;
        ItemHeight = 26;
    }
    protected override void OnDrawItem(DrawItemEventArgs e)
    {
        if (e.Index < 0) { return; }
        bool secili = (e.State & DrawItemState.Selected) != 0 && (e.State & DrawItemState.ComboBoxEdit) == 0;
        using (SolidBrush b = new SolidBrush(secili ? WyTema.Secim : WyTema.Yuzey2)) { e.Graphics.FillRectangle(b, e.Bounds); }
        TextRenderer.DrawText(e.Graphics, GetItemText(Items[e.Index]), Font, new Rectangle(e.Bounds.X + 8, e.Bounds.Y, e.Bounds.Width - 8, e.Bounds.Height), WyTema.Yazi,
            TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix);
    }
    protected override void WndProc(ref Message m)
    {
        base.WndProc(ref m);
        if (m.Msg != 0x000F) { return; }
        using (Graphics g = Graphics.FromHwnd(Handle))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            Rectangle r = new Rectangle(0, 0, Width - 1, Height - 1);
            using (SolidBrush z = new SolidBrush(Parent != null ? Parent.BackColor : WyTema.Zemin)) { g.FillRectangle(z, 0, 0, Width, Height); }
            using (GraphicsPath yol = WyTema.Yuvarlak(r, 7))
            {
                using (SolidBrush b = new SolidBrush(Enabled ? WyTema.Yuzey2 : WyTema.Yuzey)) { g.FillPath(b, yol); }
                using (Pen p = new Pen(Focused ? WyTema.Vurgu : WyTema.Kenar)) { g.DrawPath(p, yol); }
            }
            string metin = SelectedIndex >= 0 ? GetItemText(SelectedItem) : "";
            TextRenderer.DrawText(g, metin, Font, new Rectangle(10, 0, Width - 34, Height), Enabled ? WyTema.Yazi : WyTema.Pasif,
                TextFormatFlags.Left | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix);
            int ox = Width - 18, oy = Height / 2 - 2;
            using (Pen p = new Pen(WyTema.Soluk, 1.6f))
            {
                g.DrawLines(p, new Point[] { new Point(ox - 4, oy), new Point(ox, oy + 4), new Point(ox + 4, oy) });
            }
        }
    }
}

// Ozel cizimli liste: son satirin altindaki bos alani duz zemin rengiyle boyar
// (koyu temada orada beliren sutun cizgilerini gizler)
public class WyListe : ListView
{
    [DllImport("user32.dll")]
    private static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")]
    private static extern bool GetWindowRect(IntPtr h, out RECT r);
    [StructLayout(LayoutKind.Sequential)]
    private struct RECT { public int Sol, Ust, Sag, Alt; }

    protected override void WndProc(ref Message m)
    {
        base.WndProc(ref m);
        if (m.Msg != 0x000F || View != View.Details) { return; }
        try
        {
            int ust;
            if (Items.Count > 0) { ust = GetItemRect(Items.Count - 1).Bottom; }
            else
            {
                ust = 0;
                IntPtr baslik = SendMessage(Handle, 0x101F, IntPtr.Zero, IntPtr.Zero);
                RECT r;
                if (baslik != IntPtr.Zero && GetWindowRect(baslik, out r)) { ust = r.Alt - r.Ust; }
            }
            if (ust >= ClientSize.Height) { return; }
            using (Graphics g = Graphics.FromHwnd(Handle))
            using (SolidBrush b = new SolidBrush(BackColor))
            {
                g.FillRectangle(b, 0, Math.Max(ust, 0), ClientSize.Width, ClientSize.Height - Math.Max(ust, 0));
            }
        }
        catch { }
    }
}

// MessageBox / InputBox yerine koyu, Turkce dugmeli kutular
public static class WyMesaj
{
    private static WyButon Dugme(string metin, DialogResult sonuc, bool birincil)
    {
        WyButon b = new WyButon();
        b.Text = metin;
        b.DialogResult = sonuc;
        b.Font = new Font("Segoe UI Semibold", 9.5f);
        b.Height = 34;
        b.Width = Math.Max(96, TextRenderer.MeasureText(metin, b.Font).Width + 36);
        if (birincil) { b.BackColor = WyTema.Vurgu; b.ForeColor = Color.White; }
        else { b.BackColor = WyTema.Yuzey2; b.ForeColor = WyTema.Yazi; b.Cerceveli = true; }
        return b;
    }

    private static Form YeniForm(string baslik)
    {
        Form f = new Form();
        f.Text = string.IsNullOrEmpty(baslik) ? "Bilgi" : baslik;
        f.FormBorderStyle = FormBorderStyle.FixedDialog;
        f.MaximizeBox = false;
        f.MinimizeBox = false;
        f.ShowInTaskbar = false;
        if (Simge != null) { f.Icon = Simge; }
        f.BackColor = WyTema.Yuzey;
        f.ForeColor = WyTema.Yazi;
        f.Font = new Font("Segoe UI", 10f);
        f.StartPosition = SahipBul() != null ? FormStartPosition.CenterParent : FormStartPosition.CenterScreen;
        WyTema.PencereyeUygula(f);
        return f;
    }

    // Ana pencere (script ayarlar); yoksa o an etkin pencere
    public static Form Sahip;
    public static Icon Simge;

    private static Form SahipBul()
    {
        if (Sahip != null && !Sahip.IsDisposed && Sahip.Visible) { return Sahip; }
        return Form.ActiveForm;
    }

    private static DialogResult Goster(Form f)
    {
        Form sahip = SahipBul();
        return sahip != null && sahip != f ? f.ShowDialog(sahip) : f.ShowDialog();
    }

    public static DialogResult Show(string metin) { return Show(metin, "", MessageBoxButtons.OK, MessageBoxIcon.None, MessageBoxDefaultButton.Button1); }
    public static DialogResult Show(string metin, string baslik) { return Show(metin, baslik, MessageBoxButtons.OK, MessageBoxIcon.None, MessageBoxDefaultButton.Button1); }
    public static DialogResult Show(string metin, string baslik, MessageBoxButtons d) { return Show(metin, baslik, d, MessageBoxIcon.None, MessageBoxDefaultButton.Button1); }
    public static DialogResult Show(string metin, string baslik, MessageBoxButtons d, MessageBoxIcon s) { return Show(metin, baslik, d, s, MessageBoxDefaultButton.Button1); }

    public static DialogResult Show(string metin, string baslik, MessageBoxButtons d, MessageBoxIcon s, MessageBoxDefaultButton v)
    {
        using (Form f = YeniForm(baslik))
        {
            // Simge: renkli daire icinde isaret
            string isaret = null; Color renk = WyTema.Vurgu;
            switch (s)
            {
                case MessageBoxIcon.Information: isaret = "i"; renk = WyTema.Vurgu; break;
                case MessageBoxIcon.Warning: isaret = "!"; renk = WyTema.Turuncu; break;
                case MessageBoxIcon.Error: isaret = "✕"; renk = WyTema.Kirmizi; break;
                case MessageBoxIcon.Question: isaret = "?"; renk = WyTema.Vurgu; break;
            }
            int solX = 26;
            if (isaret != null)
            {
                WyPanel simge = new WyPanel();
                simge.Yaricap = 18; simge.Dolgu = renk; simge.Size = new Size(36, 36); simge.Location = new Point(24, 24);
                simge.Text = isaret; simge.ForeColor = Color.White; simge.Font = new Font("Segoe UI Semibold", 13f);
                f.Controls.Add(simge);
                solX = 76;
            }
            Label yazi = new Label();
            yazi.AutoSize = true;
            yazi.MaximumSize = new Size(500, 0);
            yazi.Text = metin;
            yazi.UseMnemonic = false;
            yazi.ForeColor = WyTema.Yazi;
            yazi.Location = new Point(solX, isaret != null ? 30 : 24);
            f.Controls.Add(yazi);
            Size ys = yazi.GetPreferredSize(new Size(500, 0));

            Panel alt = new Panel();
            alt.Dock = DockStyle.Bottom; alt.Height = 62; alt.BackColor = WyTema.Zemin;
            f.Controls.Add(alt);

            DialogResult[] sonuclar; string[] metinler;
            switch (d)
            {
                case MessageBoxButtons.OKCancel: sonuclar = new DialogResult[] { DialogResult.OK, DialogResult.Cancel }; metinler = new string[] { "Tamam", "İptal" }; break;
                case MessageBoxButtons.YesNo: sonuclar = new DialogResult[] { DialogResult.Yes, DialogResult.No }; metinler = new string[] { "Evet", "Hayır" }; break;
                case MessageBoxButtons.YesNoCancel: sonuclar = new DialogResult[] { DialogResult.Yes, DialogResult.No, DialogResult.Cancel }; metinler = new string[] { "Evet", "Hayır", "İptal" }; break;
                case MessageBoxButtons.RetryCancel: sonuclar = new DialogResult[] { DialogResult.Retry, DialogResult.Cancel }; metinler = new string[] { "Yeniden dene", "İptal" }; break;
                case MessageBoxButtons.AbortRetryIgnore: sonuclar = new DialogResult[] { DialogResult.Abort, DialogResult.Retry, DialogResult.Ignore }; metinler = new string[] { "Durdur", "Yeniden dene", "Yoksay" }; break;
                default: sonuclar = new DialogResult[] { DialogResult.OK }; metinler = new string[] { "Tamam" }; break;
            }
            int vars = v == MessageBoxDefaultButton.Button2 ? 1 : (v == MessageBoxDefaultButton.Button3 ? 2 : 0);
            if (vars >= sonuclar.Length) { vars = 0; }
            WyButon[] dugmeler = new WyButon[sonuclar.Length];
            int toplam = 0;
            for (int i = 0; i < sonuclar.Length; i++)
            {
                dugmeler[i] = Dugme(metinler[i], sonuclar[i], i == vars);
                toplam += dugmeler[i].Width + (i > 0 ? 10 : 0);
            }
            int gen = Math.Max(Math.Max(380, solX + ys.Width + 34), toplam + 40);
            int govde = Math.Max(isaret != null ? 84 : 0, yazi.Top + ys.Height + 26);
            f.ClientSize = new Size(gen, govde + alt.Height);
            int x = gen - 20;
            for (int i = dugmeler.Length - 1; i >= 0; i--)
            {
                x -= dugmeler[i].Width;
                dugmeler[i].Location = new Point(x, 14);
                alt.Controls.Add(dugmeler[i]);
                x -= 10;
            }
            f.AcceptButton = dugmeler[vars];
            int iptal = Array.IndexOf(sonuclar, DialogResult.Cancel);
            if (iptal < 0 && sonuclar.Length == 1) { iptal = 0; }
            if (iptal >= 0) { f.CancelButton = dugmeler[iptal]; }
            f.Shown += delegate(object o, EventArgs e) { dugmeler[vars].Focus(); };
            switch (s)
            {
                case MessageBoxIcon.Warning: System.Media.SystemSounds.Exclamation.Play(); break;
                case MessageBoxIcon.Error: System.Media.SystemSounds.Hand.Play(); break;
                case MessageBoxIcon.Question: System.Media.SystemSounds.Question.Play(); break;
                case MessageBoxIcon.Information: System.Media.SystemSounds.Asterisk.Play(); break;
            }
            DialogResult r = Goster(f);
            if (r == DialogResult.Cancel && iptal < 0) { r = sonuclar.Length > 1 ? sonuclar[sonuclar.Length - 1] : sonuclar[0]; }
            return r;
        }
    }

    // InputBox gibi: iptal edilirse bos metin doner
    public static string Input(string soru, string baslik, string varsayilan)
    {
        using (Form f = YeniForm(baslik))
        {
            Label yazi = new Label();
            yazi.AutoSize = true; yazi.MaximumSize = new Size(440, 0); yazi.Text = soru; yazi.UseMnemonic = false;
            yazi.Location = new Point(24, 22);
            f.Controls.Add(yazi);
            Size ys = yazi.GetPreferredSize(new Size(440, 0));
            WyPanel kap = new WyPanel();
            kap.Dolgu = WyTema.Yuzey2; kap.Cerceve = WyTema.Kenar; kap.OdakCerceve = WyTema.Vurgu; kap.Yaricap = 8;
            kap.Location = new Point(24, yazi.Top + ys.Height + 12); kap.Size = new Size(440, 38);
            TextBox kutu = new TextBox();
            kutu.BorderStyle = BorderStyle.None; kutu.BackColor = WyTema.Yuzey2; kutu.ForeColor = WyTema.Yazi;
            kutu.Font = new Font("Segoe UI", 10.5f); kutu.Location = new Point(12, 9); kutu.Width = 416;
            kutu.Text = varsayilan ?? "";
            kutu.GotFocus += delegate(object o, EventArgs e) { kap.Odakli = true; kap.Invalidate(); };
            kutu.LostFocus += delegate(object o, EventArgs e) { kap.Odakli = false; kap.Invalidate(); };
            kap.Controls.Add(kutu);
            f.Controls.Add(kap);
            Panel alt = new Panel();
            alt.Dock = DockStyle.Bottom; alt.Height = 62; alt.BackColor = WyTema.Zemin;
            f.Controls.Add(alt);
            WyButon tamam = Dugme("Tamam", DialogResult.OK, true);
            WyButon iptal = Dugme("İptal", DialogResult.Cancel, false);
            f.ClientSize = new Size(488, kap.Bottom + 24 + alt.Height);
            iptal.Location = new Point(f.ClientSize.Width - 20 - iptal.Width, 14);
            tamam.Location = new Point(iptal.Left - 10 - tamam.Width, 14);
            alt.Controls.Add(tamam); alt.Controls.Add(iptal);
            f.AcceptButton = tamam; f.CancelButton = iptal;
            f.Shown += delegate(object o, EventArgs e) { kutu.Focus(); kutu.SelectAll(); };
            return Goster(f) == DialogResult.OK ? kutu.Text : "";
        }
    }
}
'@

# Tema motorunu yukler (bir kez). Basarisiz olursa standart Windows kontrolleri kullanilir.
# ------------------------------------------------------------------
# Tema: Koyu (varsayilan) ya da Acik.
# Kodda renkler koyu degerleriyle yazilir; acik temada Get-Renk karsiligini verir.
# ------------------------------------------------------------------
$Script:AcikTema = $false
$Script:AcikRenkler = @{
    '16,18,24' = '243,245,249'; '23,26,34' = '255,255,255'; '23,26,35' = '255,255,255'; '31,35,46' = '233,236,243'
    '40,45,59' = '224,228,238'; '27,30,40' = '247,248,252'; '50,56,73' = '205,210,222'; '44,49,64' = '214,219,230'
    '36,41,54' = '220,224,234'; '42,52,78' = '214,227,252'; '36,47,74' = '220,232,253'; '11,13,18' = '251,252,254'
    '200,204,214' = '55,62,78'; '220,224,232' = '40,46,60'; '234,236,242' = '28,32,42'; '142,150,170' = '92,100,120'
    '95,104,128' = '140,148,168'; '240,190,80' = '170,110,0'; '240,176,68' = '170,110,0'; '235,100,90' = '190,45,40'
    '240,120,120' = '190,50,55'; '130,175,255' = '35,95,200'; '160,196,255' = '35,80,170'; '64,214,145' = '18,135,82'
}

function Get-Renk {
    param([int]$R, [int]$G, [int]$B)
    if ($Script:AcikTema) {
        $acik = $Script:AcikRenkler["$R,$G,$B"]
        if ($acik) { $p = $acik.Split(','); $R = [int]$p[0]; $G = [int]$p[1]; $B = [int]$p[2] }
    }
    return [System.Drawing.Color]::FromArgb($R, $G, $B)
}

# Gunluk satirlarinin renk adlari acik zeminde okunmaz; karsiliklarini ver
function Get-GuiLogRengi {
    param([string]$Ad)
    if (-not $Script:AcikTema) { return [System.Drawing.Color]::FromName($Ad) }
    $k = switch ($Ad) {
        'Green' { '20,125,60' } 'LightGreen' { '20,125,60' } 'LimeGreen' { '20,125,60' } 'Cyan' { '0,110,150' }
        'DeepSkyBlue' { '0,95,180' } 'Yellow' { '150,100,0' } 'Gold' { '150,100,0' } 'Orange' { '180,90,0' }
        'Red' { '185,35,35' } 'Tomato' { '185,35,35' } 'Gray' { '100,108,125' } 'LightGray' { '100,108,125' }
        default { '55,62,78' }
    }
    $p = $k.Split(',')
    return [System.Drawing.Color]::FromArgb([int]$p[0], [int]$p[1], [int]$p[2])
}

function Get-GuiTemaSecimi {
    if ([string](Get-Ayarlar)['Tema'] -eq 'Acik') { return 'Acik' }
    return 'Koyu'
}

# Pencere kurulmadan once cagrilir
function Update-GuiTema {
    $Script:AcikTema = ((Get-GuiTemaSecimi) -eq 'Acik')
    if (Initialize-GuiTema) { [WyTema]::TemaSec($Script:AcikTema) }
}

# ------------------------------------------------------------------
# Tema degisimi: pencere kapatilmaz, renkler oldugu yerde degistirilir
# (tarama ya da kurulum surerken de calisir)
# ------------------------------------------------------------------

# Ekrandaki temadan digerine renk esleme tablosu
function Get-GuiRenkCevirisi {
    param([bool]$Aciga)
    if ($Aciga) { return $Script:AcikRenkler }
    $ters = @{}
    foreach ($k in $Script:AcikRenkler.Keys) { $ters[$Script:AcikRenkler[$k]] = $k }
    # Iki koyu rengin ayni acik renge dustugu yerlerde asil kullanilani sec
    $ters['255,255,255'] = '23,26,34'
    $ters['170,110,0'] = '240,176,68'
    return $ters
}

function Convert-GuiRenk {
    param($Renk, [hashtable]$Ceviri, [switch]$BeyazKalsin)
    if ($Renk.A -ne 255) { return $Renk }
    $anahtar = "$($Renk.R),$($Renk.G),$($Renk.B)"
    # Renkli dugmelerin beyaz yazisi iki temada da beyazdir
    if ($BeyazKalsin -and $anahtar -eq '255,255,255') { return $Renk }
    $yeni = $Ceviri[$anahtar]
    if (-not $yeni) { return $Renk }
    $p = $yeni.Split(',')
    return [System.Drawing.Color]::FromArgb([int]$p[0], [int]$p[1], [int]$p[2])
}

# Bir ozelligi yalnizca rengi gercekten degisiyorsa yazar
function Set-GuiCevrilenRenk {
    param($Nesne, [string]$Ozellik, [hashtable]$Ceviri, [switch]$BeyazKalsin)
    $eski = $Nesne.$Ozellik
    $yeni = Convert-GuiRenk -Renk $eski -Ceviri $Ceviri -BeyazKalsin:$BeyazKalsin
    if ($yeni.ToArgb() -ne $eski.ToArgb()) { $Nesne.$Ozellik = $yeni }
}

function Update-GuiRenkAgaci {
    param($Kontrol, [hashtable]$Ceviri)
    Set-GuiCevrilenRenk $Kontrol 'BackColor' $Ceviri
    Set-GuiCevrilenRenk $Kontrol 'ForeColor' $Ceviri -BeyazKalsin
    $tur = $Kontrol.GetType().Name
    if ($tur -eq 'WyPanel') { foreach ($o in 'Dolgu', 'Cerceve', 'OdakCerceve') { Set-GuiCevrilenRenk $Kontrol $o $Ceviri } }
    if ($tur -eq 'LinkLabel') { foreach ($o in 'LinkColor', 'ActiveLinkColor') { Set-GuiCevrilenRenk $Kontrol $o $Ceviri } }
    foreach ($alt in $Kontrol.Controls) { Update-GuiRenkAgaci $alt $Ceviri }
}

# Sag tik ve acilir menuler kontrol agacinda degildir
function Update-GuiMenuRengi {
    param($Menu)
    $Menu.BackColor = [WyTema]::Yuzey2
    $Menu.ForeColor = [WyTema]::Yazi
    foreach ($oge in $Menu.Items) {
        if ($oge -is [System.Windows.Forms.ToolStripDropDownItem]) { Update-GuiMenuRengi $oge.DropDown }
    }
}

# Gunluk satirlari renk adiyla saklandigi icin yeni temaya gore yeniden yazilir
function Update-GuiGunlukRenkleri {
    $rtb = $Script:UI.Log
    $kayit = $Script:UI.LogKayit
    if (-not $rtb -or -not $kayit -or $kayit.Count -eq 0) { return }
    $rtb.Clear()
    foreach ($satir in $kayit) {
        $rtb.SelectionStart = $rtb.TextLength
        $rtb.SelectionColor = Get-GuiLogRengi $satir.Renk
        $rtb.AppendText($satir.Metin)
    }
    $rtb.SelectionColor = $rtb.ForeColor
    $rtb.ScrollToCaret()
}

function Update-GuiPencereTemasi {
    $u = $Script:UI
    $form = $u.Form
    if (-not $form) { return }
    $tema = [bool]('WyTema' -as [type])
    $ceviri = Get-GuiRenkCevirisi -Aciga $Script:AcikTema
    # Yarim boyanmis ekran gorunmesin: cizim durdurulur, hepsi bitince tek seferde boyanir
    if ($tema) { [WyTema]::Cizim($form, $false) }
    try {
        Update-GuiRenkAgaci $form $ceviri
        foreach ($anahtar in @($u.Keys)) {
            $nesne = $u[$anahtar]
            if ($anahtar -eq 'KalemTik' -or $anahtar -eq 'RenkBeyaz') { continue }
            if ($nesne -is [System.Drawing.SolidBrush] -or $nesne -is [System.Drawing.Pen]) { $nesne.Color = Convert-GuiRenk -Renk $nesne.Color -Ceviri $ceviri }
            elseif ($nesne -is [System.Drawing.Color]) { $u[$anahtar] = Convert-GuiRenk -Renk $nesne -Ceviri $ceviri }
        }
        $u.RenkSecimYazi = if ($Script:AcikTema) { Get-Renk 234 236 242 } else { [System.Drawing.Color]::White }
        if ($tema) {
            foreach ($menu in @($u.SagMenu, $u.BitinceMenu, $u.AraclarMenu, $u.SecimMenu)) { if ($menu) { Update-GuiMenuRengi $menu } }
            [WyTema]::KoyuBaslik($form.Handle)
            [WyTema]::AgacaUygula($form)
        }
        if ($u.Cipler) { Update-GuiKolayCubugu }
        Set-GuiBitinceIslem $Script:GuiBitinceIslem
        Update-GuiGunlukRenkleri
    }
    finally {
        if ($tema) { [WyTema]::Cizim($form, $true) } else { $form.Refresh() }
    }
    # Yardim penceresi aciksa yeni renklerle yeniden acilir
    $y = $Script:YardimPencere
    if ($y -and -not $y.IsDisposed -and $y.Visible) {
        $sinir = $y.Bounds
        $y.Close()
        Show-GuiYardim
        $Script:YardimPencere.Bounds = $sinir
    }
}

# Tema dugmesi: her tiklamada koyu <-> acik
function Switch-GuiTema {
    Set-GuiTemaSecimi $(if ($Script:AcikTema) { 'Koyu' } else { 'Acik' })
}

function Set-GuiTemaSecimi {
    param([ValidateSet('Koyu', 'Acik')][string]$Secim)
    Set-Ayar -Ad 'Tema' -Deger $Secim
    # Kayitli ayara degil ekrandaki renge bakilir (ikinci acik pencere ayari degistirmis olabilir)
    if (($Secim -eq 'Acik') -eq [bool]$Script:AcikTema) { return }
    $Script:AcikTema = ($Secim -eq 'Acik')
    if ('WyTema' -as [type]) { [WyTema]::TemaSec($Script:AcikTema) }
    Update-GuiPencereTemasi
}

function Start-GuiPencere {
    Show-AnaPencere
}
function Initialize-GuiTema {
    if ('WyTema' -as [type]) { $Script:MesajKutusu = [WyMesaj]; return $true }
    if ($Script:TemaHatasi) { return $false }
    try {
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing -ErrorAction Stop
        Add-Type -TypeDefinition $Script:TemaKodu -ReferencedAssemblies System.Windows.Forms, System.Drawing -ErrorAction Stop
        $Script:MesajKutusu = [WyMesaj]
        return $true
    }
    catch {
        $Script:TemaHatasi = $_.Exception.Message
        $Script:MesajKutusu = [System.Windows.Forms.MessageBox]
        return $false
    }
}

# InputBox yerine koyu metin girisi; iptalde bos metin doner
function Read-GuiMetin {
    param([string]$Soru, [string]$Baslik, [string]$Varsayilan = '')
    if (Initialize-GuiTema) { return [WyMesaj]::Input($Soru, $Baslik, $Varsayilan) }
    Add-Type -AssemblyName Microsoft.VisualBasic
    return [Microsoft.VisualBasic.Interaction]::InputBox($Soru, $Baslik, $Varsayilan)
}

function New-GuiYuvarlakYol {
    param([int]$X, [int]$Y, [int]$G, [int]$Y2, [int]$R)
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $R * 2
    $p.AddArc($X, $Y, $d, $d, 180, 90)
    $p.AddArc($X + $G - $d, $Y, $d, $d, 270, 90)
    $p.AddArc($X + $G - $d, $Y + $Y2 - $d, $d, $d, 0, 90)
    $p.AddArc($X, $Y + $Y2 - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    return $p
}

function New-GuiButon {
    param([string]$Metin, [int]$X, [int]$Y, [int]$G, $Arka, [int]$Yuk = 38, [switch]$Ikincil)
    if (Initialize-GuiTema) {
        # Modern dugme: yuvarlak kose, yumusak ustune gelme rengi
        $b = New-Object WyButon
        $b.Text = $Metin
        $b.Location = New-Object System.Drawing.Point($X, $Y)
        $b.Size = New-Object System.Drawing.Size($G, $Yuk)
        $b.BackColor = $Arka
        $b.Cerceveli = [bool]$Ikincil
        $b.ForeColor = if ($Ikincil) { [WyTema]::Yazi } else { [System.Drawing.Color]::White }
        $b.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
        $b.Yaricap = if ($Yuk -ge 40) { 9 } else { 8 }
        return $b
    }
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $Metin
    $b.Location = New-Object System.Drawing.Point($X, $Y)
    $b.Size = New-Object System.Drawing.Size($G, $Yuk)
    $b.FlatStyle = 'Flat'
    $b.FlatAppearance.BorderSize = 0
    $b.BackColor = $Arka
    $b.ForeColor = [System.Drawing.Color]::White
    $ac = [System.Drawing.Color]::FromArgb([Math]::Min($Arka.R + 22, 255), [Math]::Min($Arka.G + 22, 255), [Math]::Min($Arka.B + 22, 255))
    $kk = [System.Drawing.Color]::FromArgb([Math]::Max($Arka.R - 18, 0), [Math]::Max($Arka.G - 18, 0), [Math]::Max($Arka.B - 18, 0))
    $b.FlatAppearance.MouseOverBackColor = $ac
    $b.FlatAppearance.MouseDownBackColor = $kk
    $b.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $b.UseVisualStyleBackColor = $false
    return $b
}

# ==================================================================
# Pencere ozellikleri: ozel kategoriler, favoriler, ayrintilar, araclar
# ==================================================================

# "Tum Uygulamalar"in altina ozel kategori ekler/gunceller (Guncelleme Var, Favoriler)
function Set-GuiOzelKategori {
    param([string]$Anahtar, [string]$Metin, [int]$Konum = 1)
    $kutu = $Script:UI.Kategoriler
    $seciliAnahtar = $null
    $si = $kutu.SelectedIndex
    if ($si -ge 0 -and $si -lt $Script:GuiKatAnahtarlari.Count) { $seciliAnahtar = $Script:GuiKatAnahtarlari[$si] }
    $mevcut = [array]::IndexOf($Script:GuiKatAnahtarlari, $Anahtar)
    if ($mevcut -ge 0) { $kutu.Items[$mevcut] = $Metin }
    else {
        $Konum = [Math]::Min($Konum, $kutu.Items.Count)
        $kutu.Items.Insert($Konum, $Metin)
        $liste = [System.Collections.Generic.List[string]]@($Script:GuiKatAnahtarlari)
        $liste.Insert($Konum, $Anahtar)
        $Script:GuiKatAnahtarlari = $liste.ToArray()
    }
    if ($null -ne $seciliAnahtar) {
        $yeni = [array]::IndexOf($Script:GuiKatAnahtarlari, $seciliAnahtar)
        if ($yeni -ge 0 -and $kutu.SelectedIndex -ne $yeni) { $kutu.SelectedIndex = $yeni }
    }
    $kutu.Invalidate()
}

function Update-GuiGuncellemeKategorisi {
    Set-GuiOzelKategori -Anahtar '__GUNCELLEME__' -Metin "Güncelleme Var ($($Script:GuiGuncellemeler.Count))" -Konum 1
}

function Update-GuiFavoriKategorisi {
    $Script:GuiFavoriler = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($f in @(Get-Favoriler)) { if ($f.Id) { [void]$Script:GuiFavoriler.Add([string]$f.Id) } }
    $konum = [array]::IndexOf($Script:GuiKatAnahtarlari, '__GUNCELLEME__') + 1
    if ($konum -lt 1) { $konum = 1 }
    Set-GuiOzelKategori -Anahtar '__FAVORI__' -Metin "Favoriler ($($Script:GuiFavoriler.Count))" -Konum $konum
}

# Sistem parcalarini (surucu, calisma zamani, Store codec paketleri...) listeden eler
function Test-GuiSistemParcasi {
    param([string]$Ad, [string]$Id)
    if ($Ad -match 'Redistributable|Runtime|Framework|VCLibs|\.NET Native|Visual C\+\+|Security Update|^Update for|KB\d{6,}|Language Pack|Language Experience|Yerel Deneyim|Windows SDK|Service Pack|Compatibility|Uyumlulu|Context Menu|SparseApp|Video Extension|Image Extension|Media Extension|Uzantı|Eklenti|Driver|Sürücü|PhysX|HD Ses|Windows Software Development|Update Assistant|Güncelleme Yardımcısı|UXP WebView|Experience Pack|Deneyim|Package Manager Source|Identity Provider|Game Bar|Game Speech|GameInput|Native Client|File Validation|Enabling Services|NTService|FrameView|Yardım Alın|Mobil cihazlar|Uygulama Yükleyicisi|App Installer|Get Help') { return $true }
    if ($Id -match 'Microsoft\.(VCLibs|UI\.Xaml|NET\.Native|WinAppRuntime|DotNet\.Native|WindowsAppRuntime)|\.(Extension|Extensions)(_|$)|\\Microsoft\.(Windows|Xbox|Services)\.') { return $true }
    return $false
}

# winget list sonucundan "Kurulu Uygulamalar" bolumunun satirlarini uretir:
# sistem parcalari elenir, ayni uygulamanin ikinci kaydi (orn. "WinRAR" ve
# "WinRAR 7.23 (64 bit)") tek satira indirilir, adlar sadelestirilir.
function Get-GuiKuruluGosterimListesi {
    param($Uygulamalar)
    $adaylar = New-Object System.Collections.Generic.List[object]
    foreach ($u in @($Uygulamalar)) {
        if (-not $u.Id -or -not $u.Ad) { continue }
        if ($u.Ad -ceq $u.Id -and $u.Id -match '\.') { if ($u.Id -match 'VCRedist|DotNet|UI\.Xaml|VCLibs') { continue } }
        if (Test-GuiSistemParcasi -Ad $u.Ad -Id $u.Id) { continue }
        $temiz = ($u.Ad -replace '\s*\([^)]*\)', '').Trim()
        if (-not $temiz) { $temiz = [string]$u.Ad }
        $surum = if ($u.Versiyon -eq 'Unknown') { $null } else { $u.Versiyon }
        $goster = $temiz -replace '\s+(x64|x86)$', ''
        if ($goster -match '^(.{3,}?)\s+v?(\d+(\.\d+)+)(-x(64|86))?$' -and $surum -and ([string]$surum).StartsWith($Matches[2])) { $goster = $Matches[1] }
        $adaylar.Add([pscustomobject]@{ Id = [string]$u.Id; Ad = [string]$u.Ad; Temiz = $temiz; Goster = $goster; Surum = $surum; Gercek = ($u.Id -notmatch '^(ARP|MSIX)\\') })
    }
    $secilen = New-Object System.Collections.Generic.List[object]
    foreach ($a in @($adaylar | Sort-Object { $_.Temiz.Length })) {
        $es = $null
        foreach ($s in $secilen) {
            if ($a.Temiz.StartsWith($s.Temiz, [System.StringComparison]::OrdinalIgnoreCase) -and $a.Temiz.Substring($s.Temiz.Length) -match '^[\s\d\.\-_vVxX]*$') { $es = $s; break }
        }
        if ($es) {
            # Ayni uygulama: gercek winget kimligi olan kayit tercih edilir (kaldirma/guncelleme icin)
            if ($a.Gercek -and -not $es.Gercek) { $es.Id = $a.Id; $es.Gercek = $true }
            continue
        }
        $secilen.Add([pscustomobject]@{ Id = $a.Id; Ad = $a.Goster; Temiz = $a.Temiz; Gercek = $a.Gercek })
    }
    foreach ($s in $secilen) {
        if (-not $Script:AdSozlugu.ContainsKey($s.Id)) { $Script:AdSozlugu[$s.Id] = $s.Ad }
    }
    return @($secilen | Sort-Object { $_.Ad } | ForEach-Object { [pscustomobject]@{ Id = $_.Id; Ad = $_.Ad } })
}

function Update-GuiKuruluKategorisi {
    $konum = ([array]::IndexOf($Script:GuiKatAnahtarlari, '__FAVORI__')) + 1
    if ($konum -lt 1) { $konum = ([array]::IndexOf($Script:GuiKatAnahtarlari, '__GUNCELLEME__')) + 1 }
    if ($konum -lt 1) { $konum = 1 }
    Set-GuiOzelKategori -Anahtar '__KURULU__' -Metin "Kurulu Uygulamalar ($(@($Script:GuiKuruluListe).Count))" -Konum $konum
}

function Switch-GuiFavori {
    param([Parameter(Mandatory)][string]$Id)
    $liste = New-Object System.Collections.Generic.List[object]
    foreach ($f in @(Get-Favoriler)) { if ($f.Id -and $f.Id -ne $Id) { $liste.Add($f) } }
    if ($Script:GuiFavoriler -and $Script:GuiFavoriler.Contains($Id)) {
        Write-GuiLog "$(Get-AdByIdGui -Id $Id) favorilerden çıkarıldı." 'LightGray'
    }
    else {
        $liste.Add([pscustomobject]@{ Id = $Id; Ad = (Get-AdByIdGui -Id $Id) })
        Write-GuiLog "$(Get-AdByIdGui -Id $Id) favorilere eklendi." 'Gold'
    }
    Save-Favoriler $liste
    Update-GuiFavoriKategorisi
    Update-GuiListe
}

# Uzman: belirli bir surumu sec ve kur
function Start-GuiSurumSecerekKur {
    param([Parameter(Mandatory)][string]$Id)
    $ad = Get-AdByIdGui -Id $Id
    $Script:UI.Durum.Text = "Sürümler alınıyor: $ad"
    try { $surumler = @(Get-UygulamaVersiyonlari -Id $Id | Where-Object { $_ -and $_ -notmatch '\s{2,}' }) }
    finally { $Script:UI.Durum.Text = '' }
    if ($surumler.Count -eq 0) {
        [void]$Script:MesajKutusu::Show("$ad için sürüm listesi alınamadı.", 'Bilgi', 'OK', 'Information')
        return
    }
    $ogeler = @($surumler | ForEach-Object { [pscustomobject]@{ Ad = $_; Id = $Id } })
    $secim = @(Show-CokluSecimFormu -Ogeler $ogeler -Baslik "$ad - sürüm seçin" -TekSecim -EylemMetni 'Kur' -EtiketMetni "$ad için kurulacak sürümü seçin:")
    if ($secim.Count -eq 0) { return }
    Start-GuiKurulum -Idler @($Id) -Versiyon ([string]$secim[0].Ad)
}

# Haftalik otomatik guncelleme gorevi (konsoldaki ozelligin pencere karsiligi)
$Script:GorevAdi = 'WingetYukleyici_HaftalikGuncelleme'
function Test-OtomatikGuncellemeGorevi {
    try { return [bool](Get-ScheduledTask -TaskName $Script:GorevAdi -ErrorAction Stop) } catch { return $false }
}
function Switch-GuiOtomatikGuncelleme {
    if (Test-OtomatikGuncellemeGorevi) {
        try {
            Unregister-ScheduledTask -TaskName $Script:GorevAdi -Confirm:$false -ErrorAction Stop
            Write-GuiLog 'Haftalık otomatik güncelleme kapatıldı.' 'LightGray'
        }
        catch { Write-GuiLog "Görev kaldırılamadı: $($_.Exception.Message)" 'Tomato' }
        return
    }
    try {
        $eylem = New-ScheduledTaskAction -Execute (Get-WingetYolu) -Argument 'upgrade --all --accept-source-agreements --accept-package-agreements --silent'
        $tetik = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday -At 9am
        # Bilgisayar o saatte kapaliysa gorev ilk firsatta calisir
        $ayar = New-ScheduledTaskSettingsSet -StartWhenAvailable -RunOnlyIfNetworkAvailable
        Register-ScheduledTask -TaskName $Script:GorevAdi -Action $eylem -Trigger $tetik -Settings $ayar -Description 'WinDeck tarafindan olusturuldu' -Force -ErrorAction Stop | Out-Null
        Write-GuiLog 'Haftalık otomatik güncelleme açıldı (her pazartesi 09:00; kaçırılırsa ilk fırsatta).' 'LimeGreen'
        Write-OturumLog -Islem 'ZAMANLANMIS GOREV' -Detay 'haftalik guncelleme olusturuldu'
    }
    catch { Write-GuiLog "Görev oluşturulamadı: $($_.Exception.Message)" 'Tomato' }
}

# --- Ayarlar penceresi (Araclar > Ayarlar) ---
function Show-GuiAyarlar {
    $tema = Initialize-GuiTema
    $cZemin = (Get-Renk 23 26 34); $cYuzey2 = (Get-Renk 31 35 46); $cYazi = (Get-Renk 234 236 242); $cSoluk = (Get-Renk 142 150 170)
    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'Ayarlar'
    $form.ClientSize = New-Object System.Drawing.Size(460, 560)
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.ShowInTaskbar = $false
    $form.StartPosition = 'CenterParent'
    $form.BackColor = $cZemin
    $form.ForeColor = $cYazi
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $form.KeyPreview = $true
    $form.Add_KeyDown({ param($s, $ea) if ($ea.KeyCode -eq [System.Windows.Forms.Keys]::Escape) { $s.Close() } })
    if ($tema) { [WyTema]::PencereyeUygula($form) }

    $baslikEkle = {
        param([string]$Metin, [int]$Y)
        $l = New-Object System.Windows.Forms.Label
        $l.Text = $Metin; $l.AutoSize = $true; $l.ForeColor = $cSoluk
        $l.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 8.5)
        $l.Location = New-Object System.Drawing.Point(20, $Y)
        $form.Controls.Add($l)
    }

    # --- Secenekler: isaretleyince hemen uygulanir ---
    & $baslikEkle 'SEÇENEKLER' 16
    $secenekler = @(
        @('Guncelle', 'Kuruluysa güncelle'), @('Otomatik', 'Haftalık otomatik güncelleme'),
        @('GeriNokta', 'Kurulumdan önce geri yükleme noktası oluştur'), @('Paralel', 'Aynı anda 3 kurulum (deneysel)'),
        @('Turkce', 'Türkçe sürümü tercih et'))
    $y = 40
    $Script:AyarKutulari = @{}
    foreach ($s in $secenekler) {
        $k = New-Object System.Windows.Forms.CheckBox
        $k.Text = $s[1]; $k.Tag = $s[0]; $k.AutoSize = $true
        $k.Location = New-Object System.Drawing.Point(22, $y)
        $k.Checked = Get-GuiSecenek $s[0]
        $k.Add_Click({ param($s, $e) $ad = [string]$s.Tag; Invoke-GuiGuvenli { Switch-GuiSecenek $ad }; $s.Checked = Get-GuiSecenek $ad })
        $form.Controls.Add($k)
        $Script:AyarKutulari[$s[0]] = $k
        $y += 30
    }

    # --- Paketlerim ---
    & $baslikEkle 'PAKETLERİM' 206
    $liste = New-Object System.Windows.Forms.ListBox
    $liste.Location = New-Object System.Drawing.Point(22, 230)
    $liste.Size = New-Object System.Drawing.Size(280, 96)
    $liste.BorderStyle = 'FixedSingle'
    $liste.IntegralHeight = $false
    $liste.BackColor = $cYuzey2
    $liste.ForeColor = $cYazi
    foreach ($ad in (Get-KullaniciPaketleri).Keys) { [void]$liste.Items.Add($ad) }
    $sil = New-GuiButon 'Paketi sil' 314 230 124 $cYuzey2 36 -Ikincil
    $sil.Enabled = $false
    $bos = New-Object System.Windows.Forms.Label
    $bos.Text = 'Henüz paket yok. Uygulamaları işaretleyip "Seçim" düğmesinden kaydedebilirsiniz.'
    $bos.Location = New-Object System.Drawing.Point(22, 332)
    $bos.Size = New-Object System.Drawing.Size(416, 38)
    $bos.ForeColor = $cSoluk
    $bos.Font = New-Object System.Drawing.Font('Segoe UI', 9)
    $bos.Visible = ($liste.Items.Count -eq 0)
    $Script:AyarPaket = @{ Liste = $liste; Sil = $sil; Bos = $bos }
    $liste.Add_SelectedIndexChanged({ $Script:AyarPaket.Sil.Enabled = ($Script:AyarPaket.Liste.SelectedIndex -ge 0) })
    $sil.Add_Click({
            $ad = [string]$Script:AyarPaket.Liste.SelectedItem
            if (-not $ad) { return }
            Invoke-GuiGuvenli { Remove-GuiKullaniciPaketi -Ad $ad }
            $Script:AyarPaket.Liste.Items.Clear()
            foreach ($a in (Get-KullaniciPaketleri).Keys) { [void]$Script:AyarPaket.Liste.Items.Add($a) }
            $Script:AyarPaket.Sil.Enabled = $false
            $Script:AyarPaket.Bos.Visible = ($Script:AyarPaket.Liste.Items.Count -eq 0)
        })
    $form.Controls.Add($liste)
    $form.Controls.Add($sil)
    $form.Controls.Add($bos)

    # --- Gelismis: pencere kapanir, is ana pencerede calisir ---
    & $baslikEkle 'GELİŞMİŞ' 378
    $Script:AyarSonrakiIs = $null
    $i = 0
    foreach ($g in @(
            @('Günlüğü kaydet...', { Save-GuiGunluk }), @('Katalog kontrolü', { Test-GuiKatalog }),
            @('Güncellemeyi denetle', { Test-GuiBetikGuncellemesi }), @('Güncelleme adresi...', { Set-GuiGuncellemeAdresi }),
            @('Konsol menüsüne geç', { $Script:GuiKonsolIstendi = $true; $Script:UI.Form.Close() }))) {
        $b = New-GuiButon $g[0] (20 + ($i % 2) * 214) (402 + [Math]::Floor($i / 2) * 42) 204 $cYuzey2 34 -Ikincil
        $b.Tag = $g[1]
        $b.Add_Click({ param($s, $e) $Script:AyarSonrakiIs = $s.Tag; $s.FindForm().Close() })
        $form.Controls.Add($b)
        $i++
    }

    $kapat = New-GuiButon 'Kapat' 318 516 120 $cYuzey2 34 -Ikincil
    $kapat.Add_Click({ param($s, $e) $s.FindForm().Close() })
    $form.Controls.Add($kapat)

    try { [void]$form.ShowDialog($Script:UI.Form) }
    finally { $form.Dispose(); $Script:AyarKutulari = $null; $Script:AyarPaket = $null }
    if ($Script:AyarSonrakiIs) { $is = $Script:AyarSonrakiIs; $Script:AyarSonrakiIs = $null; Invoke-GuiGuvenli $is }
}

function Get-GuiSecenek {
    param([string]$Ad)
    switch ($Ad) {
        'Guncelle' { return [bool]$Script:KuruluysaGuncelle }
        'Otomatik' { return [bool](Test-OtomatikGuncellemeGorevi) }
        'GeriNokta' { return [bool]$Script:GuiGeriYuklemeNoktasi }
        'Paralel' { return [bool]$Script:GuiParalel }
        'Turkce' { return ((Get-Ayarlar)['TurkceTercih'] -ne $false) }
    }
    return $false
}

function Switch-GuiSecenek {
    param([string]$Ad)
    switch ($Ad) {
        'Guncelle' {
            $Script:KuruluysaGuncelle = -not $Script:KuruluysaGuncelle
            Set-Ayar -Ad 'KuruluysaGuncelle' -Deger $Script:KuruluysaGuncelle
        }
        'Otomatik' { Switch-GuiOtomatikGuncelleme }
        'GeriNokta' {
            $Script:GuiGeriYuklemeNoktasi = -not $Script:GuiGeriYuklemeNoktasi
            Set-Ayar -Ad 'GeriYuklemeNoktasi' -Deger $Script:GuiGeriYuklemeNoktasi
            Write-GuiLog "Kurulum öncesi geri yükleme noktası: $(if ($Script:GuiGeriYuklemeNoktasi) { 'AÇIK' } else { 'KAPALI' })" 'Cyan'
        }
        'Paralel' {
            $Script:GuiParalel = -not $Script:GuiParalel
            Set-Ayar -Ad 'Paralel' -Deger $Script:GuiParalel
            Write-GuiLog "Aynı anda 3 kurulum: $(if ($Script:GuiParalel) { 'AÇIK' } else { 'KAPALI' })" 'Cyan'
        }
        'Turkce' {
            $yeniDeger = -not ((Get-Ayarlar)['TurkceTercih'] -ne $false)
            Set-Ayar -Ad 'TurkceTercih' -Deger $yeniDeger
            Write-GuiLog "Türkçe sürümü tercih et: $(if ($yeniDeger) { 'AÇIK' } else { 'KAPALI' })" 'Cyan'
        }
    }
}

# --- Kendi paketlerin (paketlerim.json) ---
function Get-KullaniciPaketleri {
    $h = [ordered]@{}
    try {
        if (Test-Path -LiteralPath $Script:KullaniciPaketleriDosyasi) {
            $j = Get-Content -LiteralPath $Script:KullaniciPaketleriDosyasi -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($p in $j.PSObject.Properties) { $h[$p.Name] = @($p.Value | ForEach-Object { [string]$_ }) }
        }
    }
    catch { }
    return $h
}

function Save-KullaniciPaketleri {
    param($Paketler)
    if (-not (Test-Path -LiteralPath $Script:VeriKlasoru)) { [void](New-Item -ItemType Directory -Path $Script:VeriKlasoru -Force) }
    $nesne = [ordered]@{}
    foreach ($k in $Paketler.Keys) { $nesne[$k] = @($Paketler[$k]) }
    $nesne | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $Script:KullaniciPaketleriDosyasi -Encoding UTF8
}

# Kullanici paketlerini hazir paket listesine (K:ad anahtariyla) ekler
function Import-KullaniciPaketleri {
    foreach ($k in @($Script:Paketler.Keys)) { if ($k -like 'K:*') { $Script:Paketler.Remove($k) } }
    $kp = Get-KullaniciPaketleri
    foreach ($ad in $kp.Keys) {
        $Script:Paketler["K:$ad"] = @{ Ad = "★ $ad"; Uygulamalar = @($kp[$ad]) }
    }
}

function Update-GuiPaketKutusu {
    $kutu = $Script:UI.Paketler
    $kutu.Items.Clear()
    $Script:GuiPaketAnahtarlari = @($Script:Paketler.Keys)
    [void]$kutu.Items.Add('Hazır paket ekle...')
    foreach ($k in $Script:GuiPaketAnahtarlari) { [void]$kutu.Items.Add($Script:Paketler[$k].Ad) }
    if ($kutu.Items.Count -gt 0) { $kutu.SelectedIndex = 0 }
}

function Save-GuiSecimPaket {
    $idler = @(Get-GuiSeciliIdler)
    if ($idler.Count -eq 0) {
        [void]$Script:MesajKutusu::Show('Önce pakete girecek uygulamaları işaretleyin.', 'Bilgi', 'OK', 'Information')
        return
    }
    $ad = (Read-GuiMetin "$($idler.Count) uygulamalık paketin adı:" 'Paket olarak kaydet' 'Paketim').Trim()
    if (-not $ad) { return }
    $kp = Get-KullaniciPaketleri
    if ($kp.Contains($ad)) {
        $c = $Script:MesajKutusu::Show("'$ad' adlı paket zaten var. Üzerine yazılsın mı?", 'Paket', 'YesNo', 'Question')
        if ($c -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    }
    $kp[$ad] = $idler
    Save-KullaniciPaketleri $kp
    Import-KullaniciPaketleri
    Update-GuiPaketKutusu
    Write-GuiLog "'$ad' paketi kaydedildi ($($idler.Count) uygulama). Hazır paket listesinde ★ ile görünür." 'LimeGreen'
}

function Remove-GuiKullaniciPaketi {
    param([Parameter(Mandatory)][string]$Ad)
    $c = $Script:MesajKutusu::Show("'$Ad' paketi silinsin mi? (Uygulamalar kaldırılmaz, sadece paket silinir.)", 'Paketi sil', 'YesNo', 'Question', 'Button2')
    if ($c -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    $kp = Get-KullaniciPaketleri
    $kp.Remove($Ad)
    Save-KullaniciPaketleri $kp
    Import-KullaniciPaketleri
    Update-GuiPaketKutusu
    Write-GuiLog "'$Ad' paketi silindi." 'LightGray'
}

# --- Katalog kontrolu: katalogdaki kimlikler winget'te hala var mi? ---
function Test-GuiKatalog {
    $idler = New-Object System.Collections.Generic.List[string]
    foreach ($k in $Script:Kategoriler.Keys) { foreach ($a in @($Script:Kategoriler[$k])) { if ($a.Id -and -not $idler.Contains($a.Id)) { $idler.Add($a.Id) } } }
    $c = $Script:MesajKutusu::Show("Katalogdaki $($idler.Count) uygulamanın kimliği winget'te tek tek kontrol edilecek. Birkaç dakika sürebilir; Durdur ile kesebilirsiniz.`n`nBaşlansın mı?", 'Katalog kontrolü', 'YesNo', 'Question')
    if ($c -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    $w = Get-WingetYolu
    $Script:GuiIptal = $false
    $Script:GuiHemenDurduruldu = $false
    $sorunlu = New-Object System.Collections.Generic.List[string]
    Set-GuiMesgul $true
    $i = 0
    try {
        Write-GuiLog "Katalog kontrolü başladı: $($idler.Count) kimlik." 'Cyan'
        foreach ($id in $idler) {
            if ($Script:GuiIptal) { Write-GuiLog 'Katalog kontrolü durduruldu.' 'Yellow'; break }
            $i++
            Set-GuiIlerleme (100.0 * $i / $idler.Count)
            $Script:UI.Durum.Text = "Kontrol ($i/$($idler.Count)): $id"
            $r = Invoke-PompaliSurec -Dosya $w -Argumanlar @('show', '--id', $id, '-e', '--accept-source-agreements')
            if ($r.Kod -ne 0) {
                $sebep = Get-WingetHataAciklamasi $r.Kod
                $sorunlu.Add("$id  ($(Get-AdByIdGui -Id $id)) - $sebep")
                Write-GuiLog "  SORUNLU: $id - $sebep" 'Tomato'
            }
        }
    }
    finally { Set-GuiMesgul $false }
    Write-GuiLog "Katalog kontrolü bitti: $i kimlik denetlendi, $($sorunlu.Count) sorunlu." $(if ($sorunlu.Count) { 'Orange' } else { 'LimeGreen' })
    if ($sorunlu.Count -gt 0) {
        $liste = ($sorunlu | Select-Object -First 20) -join "`n"
        [void]$Script:MesajKutusu::Show("Şu kimlikler winget'te bulunamadı veya sorunlu:`n`n$liste`n`nBunları katalog.json'da veya script'te düzeltin.", 'Katalog kontrolü', 'OK', 'Warning')
    }
}

# --- Envanter raporu (HTML) ---
function Get-KayitDefteriProgramlari {
    $yollar = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    $gorulen = @{}
    $liste = New-Object System.Collections.Generic.List[object]
    foreach ($k in @(Get-ItemProperty -Path $yollar -ErrorAction SilentlyContinue)) {
        if (-not $k.DisplayName -or $k.SystemComponent -eq 1) { continue }
        $anahtar = "$($k.DisplayName)|$($k.DisplayVersion)"
        if ($gorulen.ContainsKey($anahtar)) { continue }
        $gorulen[$anahtar] = $true
        $liste.Add([pscustomobject]@{ Ad = [string]$k.DisplayName; Surum = [string]$k.DisplayVersion; Yayinci = [string]$k.Publisher })
    }
    return @($liste | Sort-Object Ad)
}

function Export-GuiEnvanter {
    param([string]$Yol, [switch]$Acma)
    $yol = $Yol
    if (-not $yol) {
        $dlg = New-Object System.Windows.Forms.SaveFileDialog
        $dlg.Filter = 'HTML rapor (*.html)|*.html'
        $dlg.FileName = "$($env:COMPUTERNAME)-envanter-$(Get-Date -Format 'yyyyMMdd').html"
        try {
            if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
            $yol = $dlg.FileName
        }
        finally { $dlg.Dispose() }
    }
    $H = { param($s) [System.Net.WebUtility]::HtmlEncode([string]$s) }
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
    $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
    $cpu = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
    $diskler = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction SilentlyContinue)
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('<!DOCTYPE html><html lang="tr"><head><meta charset="utf-8"><title>Envanter - ' + (& $H $env:COMPUTERNAME) + '</title><style>')
    [void]$sb.Append('body{font-family:Segoe UI,Arial,sans-serif;margin:24px;color:#1d2330}h1{margin:0 0 4px}h2{margin-top:28px;border-bottom:2px solid #4f8cff;padding-bottom:4px}')
    [void]$sb.Append('table{border-collapse:collapse;width:100%;font-size:13px}th,td{text-align:left;padding:5px 8px;border-bottom:1px solid #e3e6ee}th{background:#f2f4f8}')
    [void]$sb.Append('.g{color:#1e6fd9;font-weight:600}.k{color:#6b7385}</style></head><body>')
    [void]$sb.Append("<h1>$(& $H $env:COMPUTERNAME)</h1><div class='k'>WinDeck v$Script:Surum ile $(Get-Date -Format 'dd.MM.yyyy HH:mm') tarihinde oluşturuldu</div>")
    [void]$sb.Append('<h2>Sistem</h2><table>')
    $sat = { param($a, $b) [void]$sb.Append("<tr><th style='width:220px'>$(& $H $a)</th><td>$(& $H $b)</td></tr>") }
    & $sat 'Windows' "$($os.Caption) ($($os.Version))"
    & $sat 'Üretici / Model' "$($cs.Manufacturer) $($cs.Model)"
    & $sat 'İşlemci' "$($cpu.Name)"
    & $sat 'Bellek' ("{0:N1} GB" -f ($cs.TotalPhysicalMemory / 1GB))
    foreach ($d in $diskler) { & $sat "Disk $($d.DeviceID)" ("{0:N0} GB boş / {1:N0} GB" -f ($d.FreeSpace / 1GB), ($d.Size / 1GB)) }
    & $sat 'Kullanıcı' "$env:USERDOMAIN\$env:USERNAME"
    [void]$sb.Append('</table>')
    [void]$sb.Append("<h2>winget ile yönetilen uygulamalar ($($Script:GuiKurulu.Count))</h2><table><tr><th>Uygulama</th><th>Paket kimliği</th><th>Sürüm</th><th>Güncelleme</th></tr>")
    foreach ($id in @($Script:GuiKurulu.Keys | Sort-Object)) {
        $g = if ($Script:GuiGuncellemeler.Contains($id)) { "<span class='g'>→ $(& $H $Script:GuiGuncellemeler[$id].Yeni)</span>" } else { '' }
        [void]$sb.Append("<tr><td>$(& $H (Get-AdByIdGui -Id $id))</td><td class='k'>$(& $H $id)</td><td>$(& $H $Script:GuiKurulu[$id])</td><td>$g</td></tr>")
    }
    [void]$sb.Append('</table>')
    $prog = @(Get-KayitDefteriProgramlari)
    [void]$sb.Append("<h2>Programlar ve Özellikler ($($prog.Count))</h2><table><tr><th>Program</th><th>Sürüm</th><th>Yayıncı</th></tr>")
    foreach ($p in $prog) { [void]$sb.Append("<tr><td>$(& $H $p.Ad)</td><td>$(& $H $p.Surum)</td><td class='k'>$(& $H $p.Yayinci)</td></tr>") }
    [void]$sb.Append('</table></body></html>')
    [System.IO.File]::WriteAllText($yol, $sb.ToString(), (New-Object System.Text.UTF8Encoding($true)))
    Write-GuiLog "Envanter raporu kaydedildi: $yol" 'LimeGreen'
    if (-not $Acma) { try { Start-Process $yol } catch { } }
}

# --- Script'in kendi guncellemesi ---
# Adres: ham .ps1 dosyasinin internet adresi (orn. GitHub "raw" linki)
# ya da ag paylasimindaki/yereldeki bir dosya yolu (\\sunucu\paylasim\WingetYukleyici.ps1).
function Get-GuncellemeAdresi {
    $a = (Get-Ayarlar)['GuncellemeAdresi']
    if ($a) { return [string]$a }
    return $null
}

function Set-GuiGuncellemeAdresi {
    $mevcut = Get-GuncellemeAdresi
    $yeni = (Read-GuiMetin "Script'in yeni sürümünün bulunduğu adres:`n`n- İnternet: ham .ps1 linki (örn. GitHub raw)`n- Ağ paylaşımı: \\sunucu\paylasim\WingetYukleyici.ps1`n`nBoş bırakırsanız kontrol kapanır." 'Güncelleme adresi' ([string]$mevcut))
    Set-Ayar -Ad 'GuncellemeAdresi' -Deger $yeni.Trim()
    if ($yeni.Trim()) { Write-GuiLog "Güncelleme adresi ayarlandı: $($yeni.Trim())" 'LimeGreen' } else { Write-GuiLog 'Güncelleme adresi kaldırıldı.' 'LightGray' }
}

function Test-GuiBetikGuncellemesi {
    param([switch]$Sessiz)
    $adres = Get-GuncellemeAdresi
    if (-not $adres) {
        if (-not $Sessiz) { [void]$Script:MesajKutusu::Show("Güncelleme adresi ayarlanmamış.`nAraçlar > Ayarlar > Güncelleme adresi.", 'Script güncellemesi', 'OK', 'Information') }
        return
    }
    $gecici = Join-Path ([System.IO.Path]::GetTempPath()) ("wy_guncel_{0}.ps1" -f ([guid]::NewGuid().ToString('N')))
    $a = $adres -replace "'", "''"; $g = $gecici -replace "'", "''"
    # Indirme ayri bir surecte yapilir: pencere donmaz
    $komut = "[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072; try { [IO.File]::WriteAllBytes('$g', (New-Object Net.WebClient).DownloadData('$a')); exit 0 } catch { 'HATA:' + `$_.Exception.Message; exit 1 }"
    $b64 = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($komut))
    try {
        $r = Invoke-PompaliSurec -Dosya $Script:WinPowerShell -Argumanlar @('-NoProfile', '-EncodedCommand', $b64)
        if ($r.Kod -ne 0 -or -not (Test-Path -LiteralPath $gecici)) {
            $m = (@($r.Satirlar | Where-Object { $_ -like 'HATA:*' }) -join ' ') -replace '^HATA:', ''
            Write-GuiLog "Script güncellemesi denetlenemedi: $m" 'Orange'
            if (-not $Sessiz) { [void]$Script:MesajKutusu::Show("Güncelleme adresine ulaşılamadı:`n$m", 'Script güncellemesi', 'OK', 'Warning') }
            return
        }
        $metin = [System.IO.File]::ReadAllText($gecici, [System.Text.Encoding]::UTF8).TrimStart([char]0xFEFF)
    }
    finally { if (Test-Path -LiteralPath $gecici) { Remove-Item -LiteralPath $gecici -Force -ErrorAction SilentlyContinue } }

    $m = [regex]::Match($metin, "\`$Script:Surum\s*=\s*'([0-9.]+)'")
    if (-not $m.Success) {
        Write-GuiLog 'Güncelleme adresindeki dosya bu script değil (sürüm bulunamadı).' 'Orange'
        if (-not $Sessiz) { [void]$Script:MesajKutusu::Show('Adresteki dosya WinDeck script''i değil.', 'Script güncellemesi', 'OK', 'Warning') }
        return
    }
    $uzak = $m.Groups[1].Value
    if ([version]$uzak -le [version]$Script:Surum) {
        Write-GuiLog "Script güncel (v$Script:Surum)." 'LightGray'
        if (-not $Sessiz) { [void]$Script:MesajKutusu::Show("En güncel sürümü kullanıyorsunuz (v$Script:Surum).", 'Script güncellemesi', 'OK', 'Information') }
        return
    }
    Write-GuiLog "Yeni script sürümü var: v$uzak (şu an v$Script:Surum)." 'DeepSkyBlue'
    $c = $Script:MesajKutusu::Show("Yeni sürüm var: v$uzak (şu an v$Script:Surum).`n`nŞimdi güncellensin mi? Eski sürüm yedeklenir ve program yeniden açılır.", 'Script güncellemesi', 'YesNo', 'Question')
    if ($c -ne [System.Windows.Forms.DialogResult]::Yes) { return }
    Update-BetikDosyasi -Metin $metin -YeniSurum $uzak
}

function Update-BetikDosyasi {
    param([Parameter(Mandatory)][string]$Metin, [string]$YeniSurum)
    $hatalar = $null; $tok = $null
    [void][System.Management.Automation.Language.Parser]::ParseInput($Metin, [ref]$tok, [ref]$hatalar)
    if ($hatalar) {
        [void]$Script:MesajKutusu::Show("İndirilen dosya bozuk görünüyor ($($hatalar.Count) sözdizimi hatası). Güncelleme yapılmadı.", 'Script güncellemesi', 'OK', 'Error')
        return
    }
    if (-not $Script:BetikYolu) { return }
    $klasor = Split-Path -Parent $Script:BetikYolu
    $yedek = Join-Path $klasor ("WingetYukleyici_v{0}_yedek.ps1" -f $Script:Surum)
    Copy-Item -LiteralPath $Script:BetikYolu -Destination $yedek -Force
    [System.IO.File]::WriteAllText($Script:BetikYolu, $Metin, (New-Object System.Text.UTF8Encoding($true)))
    Write-OturumLog -Islem 'SCRIPT GUNCELLENDI' -Detay "v$Script:Surum -> v$YeniSurum"
    [void]$Script:MesajKutusu::Show("v$YeniSurum kuruldu. Eski sürüm yedeklendi:`n$yedek`n`nProgram şimdi yeniden açılacak.", 'Script güncellemesi', 'OK', 'Information')
    if ($Script:GizliKonsol) { $komut = Get-GuiBaslatmaKomutu; Start-Process -FilePath $komut.Program -ArgumentList $komut.Arguman }
    else { Start-Process -FilePath $Script:WinPowerShell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $Script:BetikYolu)) }
    $Script:YenidenBaslatIstendi = $true
    $Script:UI.Form.Close()
}

# Kategori anahtarlari katalog.json ile eslesmesi icin ASCII kalir;
# pencerede Turkce karakterli adlari gosterilir.
$Script:KategoriGorunenAdlar = @{
    'Tarayicilar'          = 'Tarayıcılar'
    'Iletisim'             = 'İletişim'
    'Gelistirici Araclari' = 'Geliştirici Araçları'
    'Oyun ve Eglence'      = 'Oyun ve Eğlence'
    'Sistem Araclari'      = 'Sistem Araçları'
    'Calisma Zamanlari'    = 'Çalışma Zamanları'
    'Guvenlik ve Sifre'    = 'Güvenlik ve Şifre'
}
function Get-KategoriGorunenAd {
    param([string]$Anahtar)
    if ($Script:KategoriGorunenAdlar.ContainsKey($Anahtar)) { return $Script:KategoriGorunenAdlar[$Anahtar] }
    return $Anahtar
}

# Kolay modda kurulum bitince gunluk yerine anlasilir bir ozet penceresi
function Show-GuiSonucOzeti {
    param([hashtable]$Once, [string[]]$Hatalilar)
    $kur = $Script:Ozet.Kuruldu - $Once.Kuruldu
    $gun = $Script:Ozet.Guncellendi - $Once.Guncellendi
    $atl = $Script:Ozet.Atlandi - $Once.Atlandi
    $hat = $Script:Ozet.Hata - $Once.Hata
    $satirlar = New-Object System.Collections.Generic.List[string]
    if ($kur) { $satirlar.Add("✔  $kur uygulama kuruldu") }
    if ($gun) { $satirlar.Add("↻  $gun uygulama güncellendi") }
    if ($atl) { $satirlar.Add("•  $atl uygulama zaten kurulu ve günceldi") }
    if ($hat) {
        $satirlar.Add("✖  $hat uygulama kurulamadı:")
        foreach ($h in @($Hatalilar | Select-Object -First 10)) { $satirlar.Add("      - $h") }
        $satirlar.Add('')
        $satirlar.Add('İnternet bağlantınızı kontrol edip tekrar deneyin. Sorun sürerse Uzman moddaki günlüğe bakın.')
    }
    if ($satirlar.Count -eq 0) { $satirlar.Add('İşlem durduruldu, hiçbir şey değişmedi.') }
    if ($Script:GuiYenidenBaslatGerekli) {
        $satirlar.Add('')
        $satirlar.Add('⟳  Bazı uygulamaların tamamlanması için bilgisayarı yeniden başlatın.')
    }
    $ikon = if ($hat) { 'Warning' } else { 'Information' }
    [void]$Script:MesajKutusu::Show(($satirlar -join "`n"), 'İşlem tamamlandı', 'OK', $ikon)
}

# Uzman: bu bilgisayardaki tum kurulu uygulamalari winget export ile dosyaya yazar
function Export-GuiBilgisayar {
    $dlg = New-Object System.Windows.Forms.SaveFileDialog
    $dlg.Filter = 'winget export (*.json)|*.json'
    $dlg.FileName = "$($env:COMPUTERNAME)-uygulamalar.json"
    try {
        if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
        $yol = $dlg.FileName
    }
    finally { $dlg.Dispose() }
    $w = Get-WingetYolu
    Set-GuiMesgul $true
    $Script:GuiBelirsiz = $true
    $Script:UI.Durum.Text = 'Kurulu uygulamalar dışa aktarılıyor...'
    try {
        if (Test-Path -LiteralPath $yol) { Remove-Item -LiteralPath $yol -Force }
        $Script:UI.Form.Refresh()
        [void](Invoke-WingetCikti -WingetYolu $w -Argumanlar @('export', '-o', $yol, '--include-versions', '--accept-source-agreements'))
        if (Test-Path -LiteralPath $yol) {
            $adet = @(Get-YapilandirmaIdleri -Yol $yol).Count
            Write-GuiLog "Bu bilgisayardaki $adet uygulama dışa aktarıldı: $yol" 'LimeGreen'
            Write-GuiLog '  Yeni bilgisayarda "Dosyadan Seç" ile açıp Kur deyin ya da -Yapilandirma ile kurun.' 'LightGray'
        }
        else { Write-GuiLog "Dışa aktarma başarısız (winget çıkış kodu $Script:SonWingetKodu)." 'Tomato' }
    }
    finally { Set-GuiMesgul $false }
}

# Uzman: gunluk + oturum ozetini metin dosyasina kaydeder (destek kaydi icin)
function Save-GuiGunluk {
    $dlg = New-Object System.Windows.Forms.SaveFileDialog
    $dlg.Filter = 'Metin dosyası (*.txt)|*.txt'
    $dlg.FileName = "WinDeck-gunluk-$($env:COMPUTERNAME)-$(Get-Date -Format 'yyyyMMdd-HHmm').txt"
    try {
        if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
        $yol = $dlg.FileName
    }
    finally { $dlg.Dispose() }
    $icerik = New-Object System.Collections.Generic.List[string]
    $icerik.Add("WinDeck v$Script:Surum - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
    $icerik.Add("Bilgisayar: $env:COMPUTERNAME   Kullanıcı: $env:USERNAME   Yönetici: $(Test-Yonetici)")
    $icerik.Add("Windows: $([Environment]::OSVersion.VersionString)   PowerShell: $($PSVersionTable.PSVersion)")
    $icerik.Add("Özet: $($Script:Ozet.Kuruldu) kuruldu, $($Script:Ozet.Guncellendi) güncellendi, $($Script:Ozet.Atlandi) atlandı, $($Script:Ozet.Kaldirildi) kaldırıldı, $($Script:Ozet.Hata) hata")
    $icerik.Add(('-' * 60))
    $icerik.Add($Script:UI.Log.Text)
    $icerik | Set-Content -LiteralPath $yol -Encoding UTF8
    Write-GuiLog "Günlük kaydedildi: $yol" 'LimeGreen'
}

# --- Kolay / Uzman mod ----------------------------------------------
# Kolay mod: sade ekran (kaldirma, konsol, teknik kimlikler ve ayrintili
# gunluk gizli). Uzman mod: IT personeli icin tum dugmeler + secimi dosyaya
# kaydetme/yukleme ve dagitim komutu kopyalama. Secilen mod ayarlar.json'a
# yazilir ve bir sonraki acilista hatirlanir.
# ayarlar.json: Mod, GuncellemeAdresi, Paralel, GeriYuklemeNoktasi, KuruluysaGuncelle
function Get-Ayarlar {
    $h = @{}
    try {
        if (Test-Path -LiteralPath $Script:AyarlarDosyasi) {
            $a = Get-Content -LiteralPath $Script:AyarlarDosyasi -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($p in $a.PSObject.Properties) { $h[$p.Name] = $p.Value }
        }
    }
    catch { }
    return $h
}

function Set-Ayar {
    param([Parameter(Mandatory)][string]$Ad, $Deger)
    try {
        $h = Get-Ayarlar
        $h[$Ad] = $Deger
        if (-not (Test-Path -LiteralPath $Script:VeriKlasoru)) { [void](New-Item -ItemType Directory -Path $Script:VeriKlasoru -Force) }
        $h | ConvertTo-Json | Set-Content -LiteralPath $Script:AyarlarDosyasi -Encoding UTF8
    }
    catch { }
}

function Get-KayitliGuiMod {
    $m = (Get-Ayarlar)['Mod']
    if ($m -in 'Kolay', 'Uzman') { return [string]$m }
    return 'Kolay'
}

function Save-GuiMod { Set-Ayar -Ad 'Mod' -Deger $Script:GuiMod }

function Set-GuiMod {
    param([ValidateSet('Kolay', 'Uzman')][string]$Yeni, [switch]$Kaydetme)
    $Script:GuiMod = $Yeni
    $u = $Script:UI
    $uzman = ($Yeni -eq 'Uzman')

    # Gorunurluk: Kaldir ve Araclar yalnizca Uzman modda
    foreach ($ad in 'Kaldir', 'KonsolBtn', 'SecimBtn') {
        if ($u.ContainsKey($ad)) { $u[$ad].Visible = $uzman }
    }

    # Iki ayri ekran: Uzman = tablo + arac cubugu, Kolay = kartlar + ust dugmeler
    if ($u.Kartlar) {
        foreach ($ad in 'Liste', 'Sol', 'AracAkis', 'Kur', 'TumunuGuncelle') { $u[$ad].Visible = $uzman }
        foreach ($ad in 'Kartlar', 'KolayUst', 'KolayAkis') { $u[$ad].Visible = -not $uzman }
        if (-not $uzman) { $Script:GuiSecili.Clear() }
    }

    # Uzman'da gunluk daha buyuk
    # Gunluk: kullanici hic secmediyse Kolay'da kapali, Uzman'da acik
    if ($null -eq $Script:GuiGunlukTercih) { $Script:GuiGunlukAcik = $uzman }
    Update-GuiAltYukseklik

    $u.Ara.Text = if ($uzman) { "winget'te ara" } else { 'Daha fazla bul' }
    $u.AltBaslik.Text = if ($uzman) {
        "v$Script:Surum   -   Uzman mod   -   Yönetici: $(if (Test-Yonetici) { 'Evet' } else { 'Hayır' })"
    }
    else {
        "v$Script:Surum   -   İstediğiniz uygulamanın Kur düğmesine basın"
    }
    $u.ModBtn.Text = if ($uzman) { '◄  Kolay moda geç' } else { 'Uzman mod (IT)  ►' }

    Update-GuiKolonlar
    Update-GuiListe
    if ($u.Kartlar -and -not $uzman) { $u.Kartlar.Yenile($true) }
    if (-not $Kaydetme) {
        Save-GuiMod
        Write-GuiLog "$Yeni moda geçildi." 'Cyan'
    }
}

function Get-GuiSeciliIdler {
    return @($Script:GuiSecili | ForEach-Object { [string]$_ } | Sort-Object)
}

# Secili uygulamalari, -Yapilandirma ile kullanilabilen bir JSON dosyasina yazar
function Save-GuiSecim {
    $idler = @(Get-GuiSeciliIdler)
    if ($idler.Count -eq 0) {
        [void]$Script:MesajKutusu::Show('Kaydetmek için önce listeden uygulama işaretleyin.', 'Bilgi', 'OK', 'Information')
        return
    }
    $dlg = New-Object System.Windows.Forms.SaveFileDialog
    $dlg.Filter = 'Uygulama listesi (*.json)|*.json|Tüm dosyalar (*.*)|*.*'
    $dlg.FileName = 'uygulama-listesi.json'
    try {
        if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
        $yol = $dlg.FileName
    }
    finally { $dlg.Dispose() }

    $veri = [ordered]@{
        Aciklama    = "WinDeck v$Script:Surum ile $(Get-Date -Format 'yyyy-MM-dd HH:mm') tarihinde kaydedildi"
        Uygulamalar = @($idler | ForEach-Object { [ordered]@{ Id = $_; Ad = (Get-AdByIdGui -Id $_) } })
    }
    $veri | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $yol -Encoding UTF8
    Write-GuiLog "$($idler.Count) uygulama kaydedildi: $yol" 'LimeGreen'
    $betik = if ($PSCommandPath) { $PSCommandPath } else { 'WingetYukleyici.ps1' }
    Write-GuiLog "Başka bilgisayarda sessiz kurulum için:" 'LightGray'
    Write-GuiLog "  powershell -ExecutionPolicy Bypass -File `"$betik`" -Yapilandirma `"$yol`" -Sessiz" 'LightGray'
}

# Bir liste dosyasini (JSON / metin / winget export) okuyup uygulamalari isaretler
function Import-GuiSecim {
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Filter = 'Uygulama listesi (*.json;*.txt)|*.json;*.txt|Tüm dosyalar (*.*)|*.*'
    try {
        if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
        $yol = $dlg.FileName
    }
    finally { $dlg.Dispose() }

    try { $idler = @(Get-YapilandirmaIdleri -Yol $yol) }
    catch {
        [void]$Script:MesajKutusu::Show("Dosya okunamadı:`n$($_.Exception.Message)", 'Hata', 'OK', 'Error')
        return
    }
    $katalogDisi = 0
    foreach ($id in $idler) {
        [void]$Script:GuiSecili.Add($id)
        if (-not $Script:AdSozlugu.ContainsKey($id)) { $katalogDisi++ }
    }
    Update-GuiListe
    Update-GuiSayac
    Write-GuiLog "$($idler.Count) uygulama dosyadan işaretlendi: $yol" 'Cyan'
    if ($katalogDisi -gt 0) {
        Write-GuiLog "  $katalogDisi tanesi katalogda yok; listede görünmez ama Kur'a basınca kurulur." 'Yellow'
    }
}

# Secili uygulamalar icin winget komutlarini panoya kopyalar (betik/RMM/GPO icin)
function Copy-GuiKomutlar {
    $idler = @(Get-GuiSeciliIdler)
    if ($idler.Count -eq 0) {
        [void]$Script:MesajKutusu::Show('Önce listeden uygulama işaretleyin.', 'Bilgi', 'OK', 'Information')
        return
    }
    $satirlar = @($idler | ForEach-Object {
            "winget install --id $_ -e --silent --accept-package-agreements --accept-source-agreements"
        })
    try {
        Set-Clipboard -Value ($satirlar -join [Environment]::NewLine)
        Write-GuiLog "$($idler.Count) winget komutu panoya kopyalandı." 'LimeGreen'
    }
    catch {
        Write-GuiLog 'Panoya kopyalanamadı; komutlar aşağıda:' 'Orange'
        foreach ($s in $satirlar) { Write-GuiLog "  $s" 'LightGray' }
    }
}

function Show-AnaPencere {
    Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
    Add-Type -AssemblyName System.Drawing -ErrorAction Stop
    [System.Windows.Forms.Application]::EnableVisualStyles()

    $Script:GuiKonsolIstendi = $false
    $Script:GuiMesgul = $false
    $Script:GuiBelirsiz = $false
    $Script:GuiGuncellemeDurumu = 'Bekliyor'
    $Script:GuiSecili.Clear()
    $Script:UI = @{}
    $C = [System.Drawing.Color]

    # --- Tema (modern koyu, mavi vurgu) ---
    Update-GuiTema
    $tema = Initialize-GuiTema
    $cZemin = (Get-Renk 16 18 24)
    $cYuzey = (Get-Renk 23 26 34)
    $cYuzey2 = (Get-Renk 31 35 46)
    $cKenar = (Get-Renk 44 49 64)
    $cYazi = (Get-Renk 234 236 242)
    $cSoluk = (Get-Renk 142 150 170)
    $cVurgu = (Get-Renk 82 145 255)
    $cYesil = (Get-Renk 64 214 145)
    $cSecimZemin = (Get-Renk 36 47 74)
    $cBtnYesil = (Get-Renk 22 132 82)
    $cBtnMavi = (Get-Renk 60 116 224)
    $cBtnTuruncu = (Get-Renk 214 134 40)

    $ui = $Script:UI
    $ui.FircaZemin = New-Object System.Drawing.SolidBrush($cYuzey)
    $ui.FircaAlt = New-Object System.Drawing.SolidBrush($cYuzey2)
    $ui.FircaSecim = New-Object System.Drawing.SolidBrush($cSecimZemin)
    $ui.FircaVurgu = New-Object System.Drawing.SolidBrush($cVurgu)
    $ui.FircaYesil = New-Object System.Drawing.SolidBrush($cYesil)
    $ui.FircaSari = New-Object System.Drawing.SolidBrush((Get-Renk 240 176 68))
    $ui.FircaSoluk = New-Object System.Drawing.SolidBrush($cSoluk)
    $ui.FircaKirmizi = New-Object System.Drawing.SolidBrush((Get-Renk 235 100 90))
    $ui.RenkKirmizi = (Get-Renk 235 100 90)
    $ui.FircaBaslik = New-Object System.Drawing.SolidBrush($cZemin)
    $ui.FircaKatZemin = New-Object System.Drawing.SolidBrush($cZemin)
    $ui.FircaKatSecim = New-Object System.Drawing.SolidBrush($cYuzey2)
    $ui.KalemKenar = New-Object System.Drawing.Pen($cKenar, 1)
    $ui.KalemKutu = New-Object System.Drawing.Pen((Get-Renk 95 104 128), 1.5)
    $ui.KalemTik = New-Object System.Drawing.Pen($C::White, 2)
    $ui.RenkYazi = $cYazi
    $ui.RenkSoluk = $cSoluk
    $ui.RenkYesil = $cYesil
    $ui.RenkSari = (Get-Renk 240 176 68)
    $ui.RenkGuncelleme = (Get-Renk 130 175 255)
    $ui.RenkBeyaz = $C::White
    $ui.RenkSecimYazi = if ($Script:AcikTema) { Get-Renk 234 236 242 } else { $C::White }
    $ui.FontNormal = New-Object System.Drawing.Font('Segoe UI', 10.5)
    $ui.FontKucuk = New-Object System.Drawing.Font('Segoe UI', 9.5)
    $ui.FontBaslik = New-Object System.Drawing.Font('Segoe UI Semibold', 8.5)
    $ui.FontKat = New-Object System.Drawing.Font('Segoe UI', 11)
    $ui.FontKatKalin = New-Object System.Drawing.Font('Segoe UI Semibold', 11)
    $ui.TF = [System.Windows.Forms.TextFormatFlags]::Left -bor [System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::EndEllipsis -bor [System.Windows.Forms.TextFormatFlags]::NoPrefix
    $ui.FontRozet = New-Object System.Drawing.Font('Segoe UI Semibold', 10)
    $ui.TFOrta = [System.Windows.Forms.TextFormatFlags]::HorizontalCenter -bor [System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::NoPrefix
    $ui.TFSag =[System.Windows.Forms.TextFormatFlags]::Right -bor [System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::NoPrefix

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "$Script:UygulamaAdi  ·  $Script:UygulamaAltAdi  v$Script:Surum  ·  $Script:Yapimci"
    $simge = Get-WinDeckSimge
    if ($simge) { $form.Icon = $simge }
    Save-WinDeckSimgeDosyasi
    $form.StartPosition = 'CenterScreen'
    # Pencere, farenin bulundugu ekrana gore boyutlanir; son boyut ve konum hatirlanir
    $calisma = ([System.Windows.Forms.Screen]::FromPoint([System.Windows.Forms.Cursor]::Position)).WorkingArea
    $yuk = [Math]::Min(800, $calisma.Height - 20)
    $gen = [Math]::Min(1240, $calisma.Width - 20)
    $form.Size = New-Object System.Drawing.Size($gen, $yuk)
    $form.MinimumSize = New-Object System.Drawing.Size([Math]::Min(1100, $gen), [Math]::Min(580, $yuk))
    if ($form.StartPosition -eq 'CenterScreen') { $form.StartPosition = 'Manual'; Set-GuiPencereYeri -Form $form -Gen 1240 -Yuk 800 }
    # Baska (daha kucuk) bir ekrana tasinirsa ona sigdir
    $form.Add_ResizeEnd({ try { Resize-GuiPencereEkrana $this } catch { } })
    $form.BackColor = $cZemin
    $form.ForeColor = $cYazi
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    # Koyu baslik cubugu, Windows 11 yuvarlak kose, koyu kaydirma cubuklari
    if ($tema) { [WyTema]::PencereyeUygula($form); [WyMesaj]::Sahip = $form; [WyMesaj]::Simge = $simge }
    $ui.Form = $form

    # ===== Orta: uygulama listesi (ozel cizim) =====
    $lv = if ($tema) { New-Object WyListe } else { New-Object System.Windows.Forms.ListView }
    $lv.Dock = 'Fill'
    $lv.View = 'Details'
    $lv.CheckBoxes = $true
    $lv.FullRowSelect = $true
    $lv.HideSelection = $false
    $lv.MultiSelect = $false
    $lv.BorderStyle = 'None'
    $lv.BackColor = $cYuzey
    $lv.ForeColor = $cYazi
    $lv.OwnerDraw = $true
    [void]$lv.Columns.Add('Uygulama', 420)
    [void]$lv.Columns.Add('Paket kimliği', 330)
    [void]$lv.Columns.Add('Durum', 200)
    [void]$lv.Columns.Add('Kurulu sürüm', 110)
    [void]$lv.Columns.Add('Yeni sürüm', 110)
    [void]$lv.Columns.Add('Kaynak', 80)
    # Durum ekranda en sonda dursun (sutun sirasi ayni kalir)
    $lv.Columns[2].DisplayIndex = 5
    # Satir yuksekligi: 1 piksel genislikte, 40 piksel yuksekliginde bos bir ImageList
    try {
        $il = New-Object System.Windows.Forms.ImageList
        $il.ImageSize = New-Object System.Drawing.Size(1, 44)
        $lv.SmallImageList = $il
    }
    catch { }
    # Titreme olmasin diye cift tamponlama (korumali alan, yansima ile)
    try {
        $bayrak = [System.Reflection.BindingFlags]'NonPublic,Instance'
        $ozellik = [System.Windows.Forms.Control].GetProperty('DoubleBuffered', $bayrak)
        $ozellik.SetValue($lv, $true, $null)
    }
    catch { }
    $ui.Liste = $lv

    $lv.Add_DrawColumnHeader({
            param($gonderen, $ea)
            try {
                $u = $Script:UI
                $g = $ea.Graphics
                $g.FillRectangle($u.FircaBaslik, $ea.Bounds)
                $kutu = New-Object System.Drawing.Rectangle(($ea.Bounds.X + 14), $ea.Bounds.Y, [Math]::Max($ea.Bounds.Width - 14, 1), $ea.Bounds.Height)
                [System.Windows.Forms.TextRenderer]::DrawText($g, $ea.Header.Text.ToUpper(), $u.FontBaslik, $kutu, $u.RenkSoluk, $u.TF)
                $g.DrawLine($u.KalemKenar, $ea.Bounds.X, ($ea.Bounds.Bottom - 1), $ea.Bounds.Right, ($ea.Bounds.Bottom - 1))
            }
            catch { $ea.DrawDefault = $true }
        })

    $lv.Add_DrawItem({
            param($gonderen, $ea)
            # Cizim DrawSubItem'da yapilir
        })

    $lv.Add_DrawSubItem({
            param($gonderen, $ea)
            try {
                $u = $Script:UI
                $g = $ea.Graphics
                $b = $ea.Bounds
                if ($ea.ColumnIndex -eq 0) {
                    # Ilk sutunda .NET'in verdigi sinirlar onay kutusu alanini disarida birakabilir
                    $b = New-Object System.Drawing.Rectangle(0, $ea.Bounds.Y, $Script:UI.Liste.Columns[0].Width, $ea.Bounds.Height)
                }
                $secili = $ea.Item.Selected
                if ($secili) { $zemin = $u.FircaSecim }
                elseif (($ea.ItemIndex % 2) -eq 1) { $zemin = $u.FircaAlt }
                else { $zemin = $u.FircaZemin }
                $g.FillRectangle($zemin, $b)

                if ($ea.ColumnIndex -eq 0) {
                    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
                    $kx = $b.X + 14
                    $ky = $b.Y + [int](($b.Height - 18) / 2)
                    $yol = New-GuiYuvarlakYol $kx $ky 18 18 4
                    try {
                        if ($ea.Item.Checked) {
                            $g.FillPath($u.FircaVurgu, $yol)
                            $g.DrawLines($u.KalemTik, [System.Drawing.Point[]]@(
                                    (New-Object System.Drawing.Point(($kx + 4), ($ky + 9))),
                                    (New-Object System.Drawing.Point(($kx + 8), ($ky + 13))),
                                    (New-Object System.Drawing.Point(($kx + 14), ($ky + 5)))
                                ))
                            $g.FillRectangle($u.FircaVurgu, $b.X, ($b.Y + 6), 3, ($b.Height - 12))
                        }
                        else {
                            $g.DrawPath($u.KalemKutu, $yol)
                        }
                    }
                    finally { $yol.Dispose() }
                    # Uygulama simgesi: kendi logosu ya da renkli bas harf rozeti
                    $sx = $b.X + 44
                    $sy = $b.Y + [int](($b.Height - 26) / 2)
                    $simge = Get-GuiSimge -Id ([string]$ea.Item.Tag) -Ad $ea.SubItem.Text
                    if ($simge) { $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic; $g.DrawImage($simge, $sx, $sy, 26, 26) }
                    else {
                        $rozet = New-GuiYuvarlakYol $sx $sy 26 26 7
                        $firca = New-Object System.Drawing.SolidBrush((Get-GuiRozetRengi -Id ([string]$ea.Item.Tag)))
                        $g.FillPath($firca, $rozet)
                        $firca.Dispose(); $rozet.Dispose()
                        $harf = ($ea.SubItem.Text -creplace '^★\s*', '').Trim()
                        $harf = if ($harf) { $harf.Substring(0, 1).ToUpper() } else { '?' }
                        [System.Windows.Forms.TextRenderer]::DrawText($g, $harf, $u.FontRozet, (New-Object System.Drawing.Rectangle($sx, $sy, 26, 26)), $u.RenkBeyaz, $u.TFOrta)
                    }
                    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::Default
                    $kutu = New-Object System.Drawing.Rectangle(($b.X + 82), $b.Y, [Math]::Max($b.Width - 82, 1), $b.Height)
                    $yazi = if ($ea.Item.Checked -or $secili) { $u.RenkSecimYazi } else { $u.RenkYazi }
                    [System.Windows.Forms.TextRenderer]::DrawText($g, $ea.SubItem.Text, $u.FontNormal, $kutu, $yazi, $u.TF)
                }
                elseif ($ea.ColumnIndex -eq 1) {
                    $kutu = New-Object System.Drawing.Rectangle(($b.X + 6), $b.Y, [Math]::Max($b.Width - 6, 1), $b.Height)
                    [System.Windows.Forms.TextRenderer]::DrawText($g, $ea.SubItem.Text, $u.FontKucuk, $kutu, $u.RenkSoluk, $u.TF)
                }
                elseif ($ea.ColumnIndex -ge 3) {
                    $kutu = New-Object System.Drawing.Rectangle(($b.X + 6), $b.Y, [Math]::Max($b.Width - 6, 1), $b.Height)
                    $renk = if ($ea.ColumnIndex -eq 4) { $u.RenkGuncelleme } else { $u.RenkSoluk }
                    [System.Windows.Forms.TextRenderer]::DrawText($g, $ea.SubItem.Text, $u.FontKucuk, $kutu, $renk, $u.TF)
                }
                else {
                    if ($ea.SubItem.Text) {
                        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
                        $elle = $ea.SubItem.Text.StartsWith('Kurulu?')
                        $guncellemeVar = $ea.SubItem.Text.StartsWith('Güncelleme')
                        $sabitDurum = $ea.SubItem.Text.StartsWith('Sabit')
                        # Kurulum sirasindaki canli durum: surerken sari, hatada kirmizi
                        $hata = $ea.SubItem.Text.StartsWith('✗')
                        if (-not $hata -and $Script:GuiCanliDurum.ContainsKey([string]$ea.Item.Tag) -and -not $ea.SubItem.Text.StartsWith('✓')) { $elle = $true }
                        $nokta = if ($hata) { $u.FircaKirmizi } elseif ($sabitDurum) { $u.FircaSoluk } elseif ($guncellemeVar) { $u.FircaVurgu } elseif ($elle) { $u.FircaSari } else { $u.FircaYesil }
                        $g.FillEllipse($nokta, ($b.X + 6), ($b.Y + [int](($b.Height - 9) / 2)), 9, 9)
                        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::Default
                        $kutu = New-Object System.Drawing.Rectangle(($b.X + 22), $b.Y, [Math]::Max($b.Width - 22, 1), $b.Height)
                        $yaziRenk = if ($hata) { $u.RenkKirmizi } elseif ($sabitDurum) { $u.RenkSoluk } elseif ($guncellemeVar) { $u.RenkGuncelleme } elseif ($elle) { $u.RenkSari } else { $u.RenkYesil }
                        [System.Windows.Forms.TextRenderer]::DrawText($g, $ea.SubItem.Text, $u.FontKucuk, $kutu, $yaziRenk, $u.TF)
                    }
                }
            }
            catch {
                # Ozel cizim basarisiz olursa varsayilan cizime don (liste yine kullanilabilir kalir)
                try { $Script:UI.Liste.OwnerDraw = $false } catch { }
            }
        })

    # Satirin herhangi bir yerine tiklayinca isaretle/kaldir (yerel onay kutusu alani haric)
    $lv.Add_MouseDown({
            param($gonderen, $ea)
            try {
                if ($ea.Button -ne [System.Windows.Forms.MouseButtons]::Left) { return }
                if ($ea.Clicks -ne 1) { return }
                $vurus = $Script:UI.Liste.HitTest($ea.X, $ea.Y)
                if ($vurus.Item -and $vurus.Location -ne [System.Windows.Forms.ListViewHitTestLocations]::StateImage) {
                    $vurus.Item.Checked = -not $vurus.Item.Checked
                }
            }
            catch { }
        })
    # Cift tik: ilk tikla degisen isareti geri al ve ayrintilari ac
    $lv.Add_MouseDoubleClick({
            param($gonderen, $ea)
            try {
                $vurus = $Script:UI.Liste.HitTest($ea.X, $ea.Y)
                if ($vurus.Item -and $vurus.Location -ne [System.Windows.Forms.ListViewHitTestLocations]::StateImage) {
                    $vurus.Item.Checked = -not $vurus.Item.Checked
                    $id = [string]$vurus.Item.Tag
                    $Script:GuiDetayId = $id
                    Invoke-GuiGuvenli { Update-GuiDetay }
                }
            }
            catch { }
        })

    # Sag tik menusu: Kur/Guncelle, Kaldir, Ayrintilar, Favori (+ Uzman: surum sec, kimligi kopyala)
    $sagMenu = New-Object System.Windows.Forms.ContextMenuStrip
    $sagMenu.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $miKur = $sagMenu.Items.Add('Kur')
    $miKaldir = $sagMenu.Items.Add('Kaldır')
    $miAyrinti = $sagMenu.Items.Add('Ayrıntılar...')
    $miFavori = $sagMenu.Items.Add('Favorilere ekle')
    $miSabit = $sagMenu.Items.Add('Bu sürümde kalsın (güncellemeyi yok say)')
    $miAyirici = $sagMenu.Items.Add('-')
    $miSurum = $sagMenu.Items.Add('Belirli bir sürümü kur...')
    $miGeri = $sagMenu.Items.Add('Önceki sürüme dön...')
    $miGeri.Add_Click({ $id = $Script:GuiSagTikId; Invoke-GuiGuvenli { Restore-GuiOncekiSurum -Id $id } })
    $miKopyala = $sagMenu.Items.Add('Paket kimliğini kopyala')
    $ui.SagMenu = $sagMenu
    $ui.SagMenuOgeleri = @{ Kur = $miKur; Kaldir = $miKaldir; Ayrinti = $miAyrinti; Favori = $miFavori; Sabit = $miSabit; Ayirici = $miAyirici; Surum = $miSurum; Geri = $miGeri; Kopyala = $miKopyala }
    $miSabit.Add_Click({ $id = $Script:GuiSagTikId; Invoke-GuiGuvenli { Set-GuiSabit -Id $id -Sabit (-not $Script:GuiSabitler.Contains($id)) } })
    $miKur.Add_Click({ $id = $Script:GuiSagTikId; Invoke-GuiGuvenli { Start-GuiKurulum -Idler @($id) } })
    $miKaldir.Add_Click({ $id = $Script:GuiSagTikId; Invoke-GuiGuvenli { Start-GuiKaldirma -Idler @($id) } })
    $miAyrinti.Add_Click({ $Script:GuiDetayId = $Script:GuiSagTikId; Invoke-GuiGuvenli { Update-GuiDetay } })
    $miFavori.Add_Click({ $id = $Script:GuiSagTikId; Invoke-GuiGuvenli { Switch-GuiFavori -Id $id } })
    $miSurum.Add_Click({ $id = $Script:GuiSagTikId; Invoke-GuiGuvenli { Start-GuiSurumSecerekKur -Id $id } })
    $miKopyala.Add_Click({ try { Set-Clipboard -Value $Script:GuiSagTikId; Write-GuiLog "Panoya kopyalandı: $($Script:GuiSagTikId)" 'LightGray' } catch { } })
    if ($tema) { [WyTema]::Menu($sagMenu) }
    $lv.Add_MouseUp({
            param($gonderen, $ea)
            try {
                if ($ea.Button -ne [System.Windows.Forms.MouseButtons]::Right) { return }
                $vurus = $Script:UI.Liste.HitTest($ea.X, $ea.Y)
                if (-not $vurus.Item) { return }
                $vurus.Item.Selected = $true
                $id = [string]$vurus.Item.Tag
                $Script:GuiSagTikId = $id
                $o = $Script:UI.SagMenuOgeleri
                $guncel = $Script:GuiGuncellemeler.Contains($id)
                $kurulu = $guncel -or $Script:GuiKurulu.ContainsKey($id)
                $adEsl = if (-not $kurulu) { Get-GuiAdEslesmesi -Ad (Get-AdByIdGui -Id $id) -Id $id } else { $null }
                $uzman = ($Script:GuiMod -eq 'Uzman')
                if ($guncel) { $o.Kur.Text = "Güncelle  ($($Script:GuiGuncellemeler[$id].Mevcut) → $($Script:GuiGuncellemeler[$id].Yeni))" }
                elseif ($kurulu -or $adEsl) { $o.Kur.Text = 'Kurulu (güncel)' }
                else { $o.Kur.Text = 'Kur' }
                $o.Kur.Enabled = (-not $Script:GuiMesgul) -and ($guncel -or -not ($kurulu -or $adEsl))
                $o.Kaldir.Enabled = (-not $Script:GuiMesgul) -and ($kurulu -or ($adEsl -and -not $adEsl.TakmaAdla))
                $o.Favori.Text = if ($Script:GuiFavoriler -and $Script:GuiFavoriler.Contains($id)) { 'Favorilerden çıkar' } else { 'Favorilere ekle  ★' }
                $o.Sabit.Visible = $kurulu
                $o.Sabit.Enabled = -not $Script:GuiMesgul
                $o.Sabit.Text = if ($Script:GuiSabitler.Contains($id)) { 'Sabitlemeyi kaldır (güncellemeleri göster)' } else { 'Bu sürümde kalsın (güncellemeyi yok say)' }
                $o.Ayirici.Visible = $uzman
                $o.Surum.Visible = $uzman
                $o.Geri.Visible = $kurulu -and [bool](Get-GuiSonGuncelleme -Id $id)
                $o.Geri.Enabled = -not $Script:GuiMesgul
                $o.Surum.Enabled = -not $Script:GuiMesgul
                $o.Kopyala.Visible = $uzman
                $Script:UI.SagMenu.Show($Script:UI.Liste, $ea.Location)
            }
            catch { }
        })

    # ===== Sol: kategoriler (ozel cizim) =====
    $sol = New-Object System.Windows.Forms.Panel
    $sol.Dock = 'Left'
    $sol.Width = 258
    $sol.BackColor = $cZemin
    $sol.Padding = New-Object System.Windows.Forms.Padding(0, 0, 1, 0)
    # Sag kenarda ince ayirici cizgi
    $sol.Add_Paint({ param($s, $ea) $p = New-Object System.Drawing.Pen((Get-Renk 44 49 64)); $ea.Graphics.DrawLine($p, ($s.Width - 1), 0, ($s.Width - 1), $s.Height); $p.Dispose() })
    $kutu = New-Object System.Windows.Forms.ListBox
    $kutu.Dock = 'Fill'
    $kutu.BorderStyle = 'None'
    $kutu.BackColor = $cZemin
    $kutu.ForeColor = $cYazi
    $kutu.IntegralHeight = $false
    $kutu.DrawMode = 'OwnerDrawFixed'
    $kutu.ItemHeight = 42
    $solBaslik = New-Object System.Windows.Forms.Label
    $solBaslik.Text = 'KATEGORİLER'
    $solBaslik.Dock = 'Top'
    $solBaslik.Height = 40
    $solBaslik.TextAlign = 'BottomLeft'
    $solBaslik.Padding = New-Object System.Windows.Forms.Padding(18, 0, 0, 8)
    $solBaslik.ForeColor = $cSoluk
    $solBaslik.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 8.5)

    $btnMod = New-GuiButon 'Uzman mod (IT)  ►' 0 0 230 $cYuzey2 40 -Ikincil
    $btnMod.Dock = 'Fill'
    $modKap = New-Object System.Windows.Forms.Panel
    $modKap.Dock = 'Bottom'
    $modKap.Height = 112
    $modKap.BackColor = $cZemin
    $modKap.Padding = New-Object System.Windows.Forms.Padding(12, 10, 12, 14)
    $btnMod.Dock = 'Bottom'
    $modKap.Controls.Add($btnMod)
    $btnSihirbaz = New-GuiButon 'Yeni bilgisayar sihirbazı' 0 0 230 $cYuzey2 40 -Ikincil
    $btnSihirbaz.Dock = 'Top'
    $btnSihirbaz.Add_Click({ Invoke-GuiGuvenli { Show-GuiSihirbaz } })
    $modKap.Controls.Add($btnSihirbaz)
    $ui.Sihirbaz = $btnSihirbaz
    $sol.Controls.Add($kutu)
    $sol.Controls.Add($solBaslik)
    $sol.Controls.Add($modKap)
    $ui.Kategoriler = $kutu
    $ui.ModBtn = $btnMod

    $kutu.Add_DrawItem({
            param($gonderen, $ea)
            try {
                if ($ea.Index -lt 0) { return }
                $u = $Script:UI
                $g = $ea.Graphics
                $b = $ea.Bounds
                $secili = (($ea.State -band [System.Windows.Forms.DrawItemState]::Selected) -ne 0)
                $g.FillRectangle($u.FircaKatZemin, $b)
                if ($secili) {
                    # Secili kategori: yuvarlak koseli "hap" + solda kisa vurgu cizgisi
                    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
                    $hap = New-GuiYuvarlakYol ($b.X + 8) ($b.Y + 3) ($b.Width - 16) ($b.Height - 6) 8
                    $g.FillPath($u.FircaKatSecim, $hap)
                    $hap.Dispose()
                    $cizgi = New-GuiYuvarlakYol ($b.X + 8) ($b.Y + 13) 3 ($b.Height - 26) 1
                    $g.FillPath($u.FircaVurgu, $cizgi)
                    $cizgi.Dispose()
                    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::Default
                }
                $ham = [string]$gonderen.Items[$ea.Index]
                $m = [regex]::Match($ham, '^(.*) \((\d+)\)$')
                $ad = $ham
                $sayi = ''
                if ($m.Success) { $ad = $m.Groups[1].Value; $sayi = $m.Groups[2].Value }
                $adKutu = New-Object System.Drawing.Rectangle(($b.X + 20), $b.Y, [Math]::Max($b.Width - 74, 1), $b.Height)
                $font = if ($secili) { $u.FontKatKalin } else { $u.FontKat }
                $renk = if ($secili) { $u.RenkSecimYazi } else { $u.RenkYazi }
                [System.Windows.Forms.TextRenderer]::DrawText($g, $ad, $font, $adKutu, $renk, $u.TF)
                if ($sayi) {
                    $sayiKutu = New-Object System.Drawing.Rectangle($b.X, $b.Y, ($b.Width - 16), $b.Height)
                    [System.Windows.Forms.TextRenderer]::DrawText($g, $sayi, $u.FontKucuk, $sayiKutu, $u.RenkSoluk, $u.TFSag)
                }
            }
            catch { $ea.DrawBackground() }
        })

    # ===== Alt: eylem cubugu + ilerleme + gunluk =====
    $alt = New-Object System.Windows.Forms.Panel
    $alt.Dock = 'Bottom'
    $alt.Height = 250
    $alt.BackColor = $cZemin

    $log = New-Object System.Windows.Forms.RichTextBox
    $log.Dock = 'Fill'
    $log.ReadOnly = $true
    $log.BorderStyle = 'None'
    $log.BackColor = (Get-Renk 11 13 18)
    $log.ForeColor = (Get-Renk 200 204 214)
    $log.Font = New-Object System.Drawing.Font('Consolas', 9.5)
    $ui.Log = $log
    $ui.LogKayit = New-Object System.Collections.Generic.List[object]

    $logBaslik = New-Object System.Windows.Forms.Label
    $logBaslik.Text = '▾  GÜNLÜK'
    $logBaslik.Cursor = [System.Windows.Forms.Cursors]::Hand
    $logBaslik.AutoEllipsis = $true
    $logBaslik.Add_Click({ Invoke-GuiGuvenli { Switch-GuiGunluk } })
    $logBaslik.Add_MouseEnter({ $Script:UI.GunlukBaslik.ForeColor = (Get-Renk 234 236 242) })
    $logBaslik.Add_MouseLeave({ $Script:UI.GunlukBaslik.ForeColor = (Get-Renk 142 150 170) })
    $ui.GunlukBaslik = $logBaslik
    $logBaslik.Dock = 'Top'
    $logBaslik.Height = 30
    $logBaslik.TextAlign = 'MiddleLeft'
    $logBaslik.Padding = New-Object System.Windows.Forms.Padding(18, 0, 0, 0)
    $logBaslik.BackColor = $cZemin
    $logBaslik.ForeColor = $cSoluk
    $logBaslik.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 8.5)

    # ===== Alt eylem cubugu: tek sira =====
    # Sol: secim sayaci + Temizle    Sag: [Durdur] [Kaldir] [Tumunu Guncelle] [KUR]
    $bar = New-Object System.Windows.Forms.Panel
    $bar.Dock = 'Top'
    $bar.Height = 72
    $bar.BackColor = $cYuzey

    # Ilerleme cubugu (alt cubugun ust kenarinda; islem yokken ince bir cizgi)
    $ilerKap = New-Object System.Windows.Forms.Panel
    $ilerKap.Dock = 'Top'
    $ilerKap.Height = 6
    $ilerKap.BackColor = (Get-Renk 36 41 54)
    $ilerDolu = New-Object System.Windows.Forms.Panel
    $ilerDolu.Location = New-Object System.Drawing.Point(0, 0)
    $ilerDolu.Size = New-Object System.Drawing.Size(0, 6)
    $ilerDolu.BackColor = (Get-Renk 64 214 145)
    $ilerKap.Controls.Add($ilerDolu)
    $ui.IlerlemeKap = $ilerKap
    $ui.IlerlemeDolu = $ilerDolu

    $solAkis = New-Object System.Windows.Forms.FlowLayoutPanel
    $solAkis.Dock = 'Left'
    $solAkis.AutoSize = $true
    $solAkis.WrapContents = $false
    $solAkis.BackColor = $cYuzey
    $solAkis.Padding = New-Object System.Windows.Forms.Padding(18, 16, 0, 0)
    $sagAkis = New-Object System.Windows.Forms.FlowLayoutPanel
    $sagAkis.Dock = 'Right'
    $sagAkis.AutoSize = $true
    $sagAkis.WrapContents = $false
    $sagAkis.FlowDirection = 'RightToLeft'
    $sagAkis.BackColor = $cYuzey
    $sagAkis.Padding = New-Object System.Windows.Forms.Padding(0, 15, 18, 0)

    # Secili sayaci: yuvarlak "hap" etiket
    if ($tema) {
        $sayac = New-Object WyPanel
        $sayac.Dolgu = $cSecimZemin
        $sayac.Yaricap = 19
    }
    else {
        $sayac = New-Object System.Windows.Forms.Label
        $sayac.TextAlign = 'MiddleCenter'
        $sayac.BackColor = $cSecimZemin
    }
    $sayac.Size = New-Object System.Drawing.Size(130, 38)
    $sayac.Margin = New-Object System.Windows.Forms.Padding(0, 0, 8, 0)
    $sayac.ForeColor = (Get-Renk 160 196 255)
    $sayac.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 10)
    $sayac.Text = 'Seçim yok'
    $btnTemizle = New-GuiButon 'Temizle' 0 0 92 $cYuzey2 38 -Ikincil
    $btnTemizle.Margin = New-Object System.Windows.Forms.Padding(0)
    $solAkis.Controls.Add($sayac)
    $solAkis.Controls.Add($btnTemizle)
    # Isaretli uygulamalarla yapilan isler (yalnizca Uzman modda)
    $btnSecim = New-GuiButon 'Seçim  ▾' 0 0 96 $cYuzey2 38 -Ikincil
    $btnSecim.Margin = New-Object System.Windows.Forms.Padding(8, 0, 0, 0)
    $solAkis.Controls.Add($btnSecim)
    $ui.SecimBtn = $btnSecim
    $secimMenu = New-Object System.Windows.Forms.ContextMenuStrip
    $secimMenu.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $secimliler = @(
        foreach ($s in @(
                @('USB kurulum paketi hazırla...', { Save-GuiCevrimdisiPaket }), @('Kurulum komutlarını kopyala', { Copy-GuiKomutlar }),
                @('Seçimi dosyaya kaydet...', { Save-GuiSecim }), @('Seçimi paket olarak kaydet...', { Save-GuiSecimPaket }))) {
            $oge = $secimMenu.Items.Add($s[0])
            $oge.Tag = $s[1]
            $oge.Add_Click({ param($s, $e) Invoke-GuiGuvenli $s.Tag })
            $oge
        }
    )
    [void]$secimMenu.Items.Add('-')
    $oge = $secimMenu.Items.Add('Dosyadan seç...')
    $oge.Add_Click({ Invoke-GuiGuvenli { Import-GuiSecim } })
    if ($tema) { [WyTema]::Menu($secimMenu) }
    $ui.SecimMenu = $secimMenu
    $ui.SecimliOgeler = $secimliler
    $secimMenu.Add_Opening({ foreach ($o in $Script:UI.SecimliOgeler) { $o.Enabled = ($Script:GuiSecili.Count -gt 0) } })
    $btnSecim.Add_Click({ $Script:UI.SecimMenu.Show($Script:UI.SecimBtn, (New-Object System.Drawing.Point(0, 0)), [System.Windows.Forms.ToolStripDropDownDirection]::AboveRight) })
    # Islem surerken: ne yapiliyor, yuzde kac, kacinci uygulama
    $ilerBilgi = New-Object System.Windows.Forms.Panel
    $ilerBilgi.Size = New-Object System.Drawing.Size(440, 42)
    $ilerBilgi.Margin = New-Object System.Windows.Forms.Padding(0, -2, 0, 0)
    $ilerBilgi.BackColor = $cYuzey
    $ilerBilgi.Visible = $false
    try { [System.Windows.Forms.Control].GetProperty('DoubleBuffered', [System.Reflection.BindingFlags]'NonPublic,Instance').SetValue($ilerBilgi, $true, $null) } catch { }
    $ui.IlerlemeFont1 = New-Object System.Drawing.Font('Segoe UI Semibold', 10.5)
    $ui.IlerlemeFont2 = New-Object System.Drawing.Font('Segoe UI', 9)
    $ilerBilgi.Add_Paint({
            param($s, $ea)
            try {
                $u = $Script:UI
                $g = $ea.Graphics
                $tf = [System.Windows.Forms.TextFormatFlags]'Left, VerticalCenter, EndEllipsis, NoPrefix, SingleLine'
                $ust = [string]$u.Durum.Text
                if (-not $ust) { $ust = 'Çalışıyor...' }
                [System.Windows.Forms.TextRenderer]::DrawText($g, $ust, $u.IlerlemeFont1, (New-Object System.Drawing.Rectangle(0, 0, $s.Width, 22)), (Get-Renk 234 236 242), $tf)
                $parca = New-Object System.Collections.Generic.List[string]
                if ($Script:GuiBelirsiz) { $parca.Add('Lütfen bekleyin') } else { $parca.Add('%' + [int]$Script:GuiIlerlemeYuzde) }
                if ($Script:GuiIlerlemeAdimMetni) { $parca.Add($Script:GuiIlerlemeAdimMetni + ' uygulama') }
                [System.Windows.Forms.TextRenderer]::DrawText($g, ($parca -join '   ·   '), $u.IlerlemeFont2, (New-Object System.Drawing.Rectangle(0, 22, $s.Width, 20)), (Get-Renk 64 214 145), $tf)
            }
            catch { }
        })
    $solAkis.Controls.Add($ilerBilgi)
    $ui.IlerlemeBilgi = $ilerBilgi

    $btnKur = New-GuiButon 'Seçilenleri Kur / Güncelle' 0 0 236 $cBtnYesil 42
    $btnTumu = New-GuiButon 'Tümünü Güncelle' 0 0 168 $cYuzey2 42 -Ikincil
    $btnKaldir = New-GuiButon 'Kaldır' 0 0 104 $cYuzey2 42 -Ikincil
    $btnKaldir.ForeColor = (Get-Renk 240 120 120)
    $btnDurdur = New-GuiButon 'Durdur' 0 0 130 $cBtnTuruncu 42
    $btnDurdur.Enabled = $false
    $btnDurdur.Visible = $false
    $btnKur.Margin = New-Object System.Windows.Forms.Padding(0)
    foreach ($b in @($btnTumu, $btnKaldir, $btnDurdur)) { $b.Margin = New-Object System.Windows.Forms.Padding(0, 0, 10, 0) }
    foreach ($b in @($btnKur, $btnTumu, $btnKaldir, $btnDurdur)) { $sagAkis.Controls.Add($b) }

    $bar.Controls.Add($solAkis)
    $bar.Controls.Add($sagAkis)
    $bar.Controls.Add($ilerKap)
    $alt.Controls.Add($log)
    $bitince = New-Object System.Windows.Forms.Label
    $bitince.Dock = 'Right'
    $bitince.Width = 290
    $bitince.TextAlign = 'MiddleRight'
    $bitince.Padding = New-Object System.Windows.Forms.Padding(0, 0, 14, 0)
    $bitince.Cursor = [System.Windows.Forms.Cursors]::Hand
    $bitince.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 8.5)
    $logBaslik.Padding = New-Object System.Windows.Forms.Padding(18, 0, 300, 0)
    $logBaslik.Controls.Add($bitince)
    $bitinceMenu = New-Object System.Windows.Forms.ContextMenuStrip
    $bitinceMenu.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    [void]$bitinceMenu.Items.Add('Hiçbir şey yapma')
    [void]$bitinceMenu.Items.Add('Bilgisayarı kapat')
    [void]$bitinceMenu.Items.Add('Uyku moduna al')
    $bitinceMenu.Items[0].Add_Click({ Invoke-GuiGuvenli { Set-GuiBitinceIslem 'Yok' } })
    $bitinceMenu.Items[1].Add_Click({ Invoke-GuiGuvenli { Set-GuiBitinceIslem 'Kapat' } })
    $bitinceMenu.Items[2].Add_Click({ Invoke-GuiGuvenli { Set-GuiBitinceIslem 'Uyut' } })
    if ($tema) { [WyTema]::Menu($bitinceMenu) }
    $ui.Bitince = $bitince
    $ui.BitinceMenu = $bitinceMenu
    $bitince.Add_Click({ $Script:UI.BitinceMenu.Show($Script:UI.Bitince, (New-Object System.Drawing.Point(0, 0)), [System.Windows.Forms.ToolStripDropDownDirection]::AboveRight) })
    Set-GuiBitinceIslem 'Yok'
    $alt.Controls.Add($logBaslik)
    $alt.Controls.Add($bar)

    # ===== Liste ustu arac cubugu: [Hazir paket v] [Tumunu sec] [Yenile] [Araclar v] =====
    $aracAkis = New-Object System.Windows.Forms.FlowLayoutPanel
    $aracAkis.Dock = 'Right'
    $aracAkis.AutoSize = $true
    $aracAkis.WrapContents = $false
    $aracAkis.FlowDirection = 'RightToLeft'
    $aracAkis.BackColor = $cZemin
    $aracAkis.Padding = New-Object System.Windows.Forms.Padding(0, 9, 14, 0)
    $btnKonsol = New-GuiButon 'Araçlar  ▾' 0 0 112 $cYuzey2 34 -Ikincil
    $btnYenile = New-GuiButon '⟳  Yenile' 0 0 98 $cYuzey2 34 -Ikincil
    $btnKatSec = New-GuiButon 'Tümünü seç' 0 0 112 $cYuzey2 34 -Ikincil
    if ($tema) { $paketKutu = New-Object WyCombo }
    else {
        $paketKutu = New-Object System.Windows.Forms.ComboBox
        $paketKutu.DropDownStyle = 'DropDownList'
        $paketKutu.FlatStyle = 'Flat'
        $paketKutu.BackColor = $cYuzey2
        $paketKutu.ForeColor = $cYazi
    }
    $paketKutu.Size = New-Object System.Drawing.Size(200, 34)
    $paketKutu.Font = New-Object System.Drawing.Font('Segoe UI', 9.5)
    $btnKonsol.Margin = New-Object System.Windows.Forms.Padding(0)
    $btnGecmis = New-GuiButon 'Geçmiş' 0 0 86 $cYuzey2 34 -Ikincil
    foreach ($b in @($btnYenile, $btnGecmis, $btnKatSec)) { $b.Margin = New-Object System.Windows.Forms.Padding(0, 0, 8, 0) }
    $paketKutu.Margin = New-Object System.Windows.Forms.Padding(0, 3, 8, 0)
    foreach ($b in @($btnKonsol, $btnYenile, $btnGecmis, $btnKatSec, $paketKutu)) { $aracAkis.Controls.Add($b) }
    $btnGecmis.Add_Click({ Invoke-GuiGuvenli { Show-GuiGecmis } })

    Import-KullaniciPaketleri
    $ui.Paketler = $paketKutu
    Update-GuiPaketKutusu

    $ui.Kur = $btnKur
    $ui.Kaldir = $btnKaldir
    $ui.TumunuGuncelle = $btnTumu
    $ui.Durdur = $btnDurdur
    $ui.Sayac = $sayac
    $ui.KatSec = $btnKatSec
    $ui.Temizle = $btnTemizle
    $ui.Yenile = $btnYenile
    $ui.KonsolBtn = $btnKonsol
    $ui.Bar = $bar
    $ui.Alt = $alt

    # ===== Ust: logo, baslik, arama =====
    $ust = New-Object System.Windows.Forms.Panel
    $ust.Dock = 'Top'
    $ust.Height = 72
    $ust.BackColor = $cYuzey
    # WinDeck logosu (kodla cizilir)
    $logo = New-Object System.Windows.Forms.PictureBox
    $logo.Location = New-Object System.Drawing.Point(18, 14)
    $logo.Size = New-Object System.Drawing.Size(44, 44)
    $logo.BackColor = $cYuzey
    $logo.Image = New-WinDeckLogo -Boyut 44
    $baslik = New-Object System.Windows.Forms.Label
    $baslik.Text = $Script:UygulamaAdi
    $baslik.Location = New-Object System.Drawing.Point(74, 11)
    $baslik.AutoSize = $true
    $baslik.ForeColor = $cYazi
    $baslik.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 15)
    # Adin yaninda soluk "Uygulama Yukleyici"
    $baslikEk = New-Object System.Windows.Forms.Label
    $baslikEk.Text = "$Script:UygulamaAltAdi  ·  $Script:Yapimci"
    $baslikEk.AutoSize = $true
    $baslikEk.ForeColor = $cSoluk
    $baslikEk.Font = New-Object System.Drawing.Font('Segoe UI', 11)
    $baslikEk.Location = New-Object System.Drawing.Point((74 + [System.Windows.Forms.TextRenderer]::MeasureText('WinDeck', $baslik.Font).Width + 2), 17)
    $ust.Controls.Add($baslikEk)
    $altBaslik = New-Object System.Windows.Forms.Label
    $altBaslik.Text = "v$Script:Surum   -   İşaretle, sonra alttaki Kur düğmesine bas"
    $altBaslik.Location = New-Object System.Drawing.Point(76, 42)
    $altBaslik.AutoSize = $true
    $altBaslik.ForeColor = $cSoluk
    $altBaslik.Font = New-Object System.Drawing.Font('Segoe UI', 9)
    $ui.AltBaslik = $altBaslik

    # Arama kutusu: yuvarlak kose, odaklaninca mavi kenar, solda buyutec
    if ($tema) {
        $aramaKap = New-Object WyPanel
        $aramaKap.Dolgu = $cYuzey2
        $aramaKap.Cerceve = $cKenar
        $aramaKap.OdakCerceve = $cVurgu
        $aramaKap.Yaricap = 10
    }
    else {
        $aramaKap = New-Object System.Windows.Forms.Panel
        $aramaKap.BackColor = $cYuzey2
    }
    $aramaKap.Location = New-Object System.Drawing.Point(440, 17)
    $aramaKap.Size = New-Object System.Drawing.Size(300, 38)
    $buyutec = New-Object System.Windows.Forms.Label
    $buyutec.Text = [string][char]0x2315
    $buyutec.Font = New-Object System.Drawing.Font('Segoe UI Symbol', 12)
    $buyutec.ForeColor = $cSoluk
    $buyutec.BackColor = $cYuzey2
    $buyutec.Location = New-Object System.Drawing.Point(10, 6)
    $buyutec.AutoSize = $true
    $aramaKap.Controls.Add($buyutec)
    $arama = New-Object System.Windows.Forms.TextBox
    $arama.Location = New-Object System.Drawing.Point(36, 9)
    $arama.Size = New-Object System.Drawing.Size(294, 24)
    $arama.BorderStyle = 'None'
    $arama.BackColor = $cYuzey2
    $arama.ForeColor = $cYazi
    $arama.Font = New-Object System.Drawing.Font('Segoe UI', 11)
    $aramaIpucu = New-Object System.Windows.Forms.Label
    $aramaIpucu.Text = 'Uygulama ara...'
    $aramaIpucu.Location = New-Object System.Drawing.Point(35, 9)
    $aramaIpucu.AutoSize = $true
    $aramaIpucu.BackColor = $cYuzey2
    $aramaIpucu.ForeColor = $cSoluk
    $aramaIpucu.Font = New-Object System.Drawing.Font('Segoe UI', 11)
    $aramaKap.Controls.Add($aramaIpucu)
    $aramaKap.Controls.Add($arama)
    $aramaIpucu.BringToFront()
    $btnAra = New-GuiButon "winget'te ara" 752 17 130 $cBtnMavi 38
    $durum = New-Object System.Windows.Forms.Label
    $durum.Location = New-Object System.Drawing.Point(894, 17)
    $durum.Size = New-Object System.Drawing.Size(220, 38)
    $durum.TextAlign = 'MiddleLeft'
    $durum.ForeColor = $cSoluk
    $durum.Font = New-Object System.Drawing.Font('Segoe UI', 9)
    $btnYardim = New-GuiButon '?  Yardım' 996 18 84 $cYuzey2 36 -Ikincil
    $btnYardim.Add_Click({ Invoke-GuiGuvenli { Show-GuiYardim } })
    $ust.Controls.Add($btnYardim)
    $btnTema = New-GuiButon '◐  Tema' 900 18 84 $cYuzey2 36 -Ikincil
    $btnTema.Add_Click({ Invoke-GuiGuvenli { Switch-GuiTema } })
    $ust.Controls.Add($btnTema)
    # Yardim her zaman sag kosede; durum yazisi kalan bosluga sigar
    $ust.Add_Resize({
            $btnYardim.Left = $ust.ClientSize.Width - $btnYardim.Width - 14
            $btnTema.Left = $btnYardim.Left - $btnTema.Width - 8
            $durum.Width = [Math]::Max(0, $btnTema.Left - 8 - $durum.Left)
        }.GetNewClosure())
    foreach ($ctl in @($logo, $baslik, $altBaslik, $aramaKap, $btnAra, $durum)) { $ust.Controls.Add($ctl) }
    $ui.Arama = $arama
    $ui.AramaIpucu = $aramaIpucu
    $ui.Ara = $btnAra
    $ui.Durum = $durum
    $durum.Add_TextChanged({ if ($Script:UI.IlerlemeBilgi -and $Script:UI.IlerlemeBilgi.Visible) { $Script:UI.IlerlemeBilgi.Invalidate() } })
    $aramaIpucu.Add_Click({ $Script:UI.Arama.Focus() })
    $buyutec.Add_Click({ $Script:UI.Arama.Focus() })
    if ($tema) {
        $ui.AramaKap = $aramaKap
        $arama.Add_GotFocus({ $Script:UI.AramaKap.Odakli = $true; $Script:UI.AramaKap.Invalidate() })
        $arama.Add_LostFocus({ $Script:UI.AramaKap.Odakli = $false; $Script:UI.AramaKap.Invalidate() })
    }

    # Ust ince ayirici cizgi
    $serit = New-Object System.Windows.Forms.Panel
    $serit.Dock = 'Top'
    $serit.Height = 1
    $serit.BackColor = $cKenar

    # Liste basligi
    $baslikEtiket = New-Object System.Windows.Forms.Label
    $baslikEtiket.Dock = 'Fill'
    $baslikEtiket.AutoEllipsis = $true
    $baslikEtiket.TextAlign = 'MiddleLeft'
    # Ust/alt bosluk tek satira yer birakir: uzun baslik alt satira kaymaz, '...' ile kisalir
    $baslikEtiket.Padding = New-Object System.Windows.Forms.Padding(18, 14, 0, 12)
    $baslikEtiket.BackColor = $cZemin
    $baslikEtiket.ForeColor = $cYazi
    $baslikEtiket.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 13)
    $ui.Baslik = $baslikEtiket
    # Baslik solda, arac cubugu sagda ayni satirda
    $listeUst = New-Object System.Windows.Forms.Panel
    $listeUst.Dock = 'Top'
    $listeUst.Height = 54
    $listeUst.BackColor = $cZemin
    $listeUst.Controls.Add($baslikEtiket)
    $listeUst.Controls.Add($aracAkis)

    # ===== Kolay mod: kartlar, ust dugme sirasi ve sag ustteki iki buyuk islem =====
    $kartlar = $null; $kolayUst = $null; $kolayAkis = $null
    if ($tema) {
        $Script:GuiKolayKategori = '__ONERILEN__'
        $kartlar = New-Object WyKartlar
        $kartlar.Dock = 'Fill'
        $kartlar.BackColor = $cZemin
        $kartlar.Visible = $false
        $kartlar.add_DugmeTik({ param($s, $e)
                $id = $s.TikId; $tur = $s.TikTur
                Invoke-GuiGuvenli { if ($tur -eq 3) { Start-GuiKaldirma -Idler @($id) } else { Start-GuiKurulum -Idler @($id) } }
            })
        $kartlar.add_KartTik({ param($s, $e) $Script:GuiDetayId = $s.TikId; Invoke-GuiGuvenli { Update-GuiDetay } })

        $kolayUst = New-Object System.Windows.Forms.Panel
        $kolayUst.Dock = 'Top'; $kolayUst.Height = 54; $kolayUst.BackColor = $cZemin; $kolayUst.Visible = $false
        $cipAkis = New-Object System.Windows.Forms.FlowLayoutPanel
        $cipAkis.Dock = 'Fill'; $cipAkis.WrapContents = $false; $cipAkis.BackColor = $cZemin
        $cipAkis.Padding = New-Object System.Windows.Forms.Padding(12, 10, 0, 0)
        $cipler = New-Object System.Collections.Generic.List[object]
        $cipFont = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)
        foreach ($kk in $Script:KolayKategoriler) {
            $gen = [System.Windows.Forms.TextRenderer]::MeasureText($kk[1], $cipFont).Width + 24
            $b = New-GuiButon $kk[1] 0 0 $gen $cYuzey2 36 -Ikincil
            $b.Tag = $kk[0]
            $b.Margin = New-Object System.Windows.Forms.Padding(0, 0, 7, 0)
            $b.Add_Click({ param($s, $e) $a = [string]$s.Tag; Invoke-GuiGuvenli { Set-GuiKolayKategori $a } })
            $cipAkis.Controls.Add($b)
            $cipler.Add($b)
        }
        $sagUst = New-Object System.Windows.Forms.FlowLayoutPanel
        $sagUst.Dock = 'Right'; $sagUst.AutoSize = $true; $sagUst.WrapContents = $false; $sagUst.BackColor = $cZemin
        $sagUst.Padding = New-Object System.Windows.Forms.Padding(0, 10, 14, 0)

        $kMod = New-GuiButon 'Uzman mod  ►' 0 0 122 $cYuzey2 36 -Ikincil

        $kMod.Margin = New-Object System.Windows.Forms.Padding(0)

        $kMod.Add_Click({ Invoke-GuiGuvenli { Set-GuiMod -Yeni 'Uzman' } })
        $sagUst.Controls.Add($kMod)
        $kolayUst.Controls.Add($cipAkis); $kolayUst.Controls.Add($sagUst)

        $kolayAkis = New-Object System.Windows.Forms.FlowLayoutPanel
        $kolayAkis.Dock = 'Right'; $kolayAkis.AutoSize = $true; $kolayAkis.WrapContents = $false; $kolayAkis.BackColor = $cZemin
        $kolayAkis.FlowDirection = 'RightToLeft'; $kolayAkis.Visible = $false
        $kolayAkis.Padding = New-Object System.Windows.Forms.Padding(0, 7, 14, 0)
        $kGuncelle = New-GuiButon 'Bilgisayarımı güncelle' 0 0 232 $cBtnYesil 40
        $kSihirbaz = New-GuiButon 'Yeni bilgisayar sihirbazı' 0 0 214 $cYuzey2 40 -Ikincil
        $kGuncelle.Margin = New-Object System.Windows.Forms.Padding(0)
        $kSihirbaz.Margin = New-Object System.Windows.Forms.Padding(0, 0, 10, 0)
        $kGuncelle.Add_Click({ Invoke-GuiGuvenli { Start-GuiTumunuGuncelle } })
        $kSihirbaz.Add_Click({ Invoke-GuiGuvenli { Show-GuiSihirbaz } })
        $kolayAkis.Controls.Add($kGuncelle); $kolayAkis.Controls.Add($kSihirbaz)

        $listeUst.Controls.Add($kolayAkis)
        $ui.Kartlar = $kartlar; $ui.Cipler = $cipler.ToArray(); $ui.KolayUst = $kolayUst; $ui.KolayAkis = $kolayAkis
        $ui.GuncelleBtn = $kGuncelle; $ui.KolaySihirbaz = $kSihirbaz; $ui.KolayMod = $kMod
        $ui.Sol = $sol; $ui.AracAkis = $aracAkis
    }
    # ===== Sag: ayrinti paneli (bir uygulamaya tiklayinca acilir) =====
    $detay = New-Object System.Windows.Forms.Panel
    $detay.Dock = 'Right'
    $detay.Width = 340
    $detay.BackColor = $cYuzey
    $detay.Padding = New-Object System.Windows.Forms.Padding(22, 16, 20, 18)
    $detay.Visible = $false
    $detay.Add_Paint({ param($s, $ea) $p = New-Object System.Drawing.Pen((Get-Renk 44 49 64)); $ea.Graphics.DrawLine($p, 0, 0, 0, $s.Height); $p.Dispose() })
    $icGen = 298

    $dUst = New-Object System.Windows.Forms.Panel
    $dUst.Dock = 'Top'; $dUst.Height = 64; $dUst.BackColor = $cYuzey; $dUst.Width = $icGen
    $dSimge = New-Object System.Windows.Forms.Panel
    $dSimge.Size = New-Object System.Drawing.Size(52, 52)
    $dSimge.Location = New-Object System.Drawing.Point(0, 2)
    $dSimge.BackColor = $cYuzey
    try { [System.Windows.Forms.Control].GetProperty('DoubleBuffered', [System.Reflection.BindingFlags]'NonPublic,Instance').SetValue($dSimge, $true, $null) } catch { }
    $dSimge.Add_Paint({
            param($s, $ea)
            try {
                $id = [string]$s.Tag
                if (-not $id) { return }
                $g = $ea.Graphics
                $g.SmoothingMode = 'AntiAlias'
                $ad = Get-AdByIdGui -Id $id
                $simge = Get-GuiSimge -Id $id -Ad $ad
                $yol = New-GuiYuvarlakYol 0 0 51 51 12
                if ($simge) {
                    $f = New-Object System.Drawing.SolidBrush((Get-Renk 31 35 46))
                    $g.FillPath($f, $yol); $f.Dispose()
                    $g.InterpolationMode = 'HighQualityBicubic'
                    $g.DrawImage($simge, 10, 10, 32, 32)
                }
                else {
                    $f = New-Object System.Drawing.SolidBrush((Get-GuiRozetRengi -Id $id))
                    $g.FillPath($f, $yol); $f.Dispose()
                    $harf = ($ad -creplace '^★\s*', '').Trim()
                    $harf = if ($harf) { $harf.Substring(0, 1).ToUpper() } else { '?' }
                    $font = New-Object System.Drawing.Font('Segoe UI Semibold', 18)
                    [System.Windows.Forms.TextRenderer]::DrawText($g, $harf, $font, (New-Object System.Drawing.Rectangle(0, 0, 52, 52)), [System.Drawing.Color]::White, ([System.Windows.Forms.TextFormatFlags]'HorizontalCenter, VerticalCenter, NoPrefix'))
                    $font.Dispose()
                }
                $yol.Dispose()
            }
            catch { }
        })
    $dKapat = New-GuiButon '✕' 0 0 32 $cYuzey 32 -Ikincil
    $dKapat.Anchor = 'Top,Right'
    $dKapat.Location = New-Object System.Drawing.Point(($icGen - 32), 0)
    $dKapat.Add_Click({ $Script:GuiDetayId = $null; $Script:UI.Detay.Visible = $false })
    $dUst.Controls.Add($dSimge)
    $dUst.Controls.Add($dKapat)

    $dGovde = New-Object System.Windows.Forms.FlowLayoutPanel
    $dGovde.Dock = 'Fill'
    $dGovde.FlowDirection = 'TopDown'
    $dGovde.WrapContents = $false
    $dGovde.AutoScroll = $true
    $dGovde.BackColor = $cYuzey
    $yeniEtiket = {
        param([string]$FontAd, [single]$Boyut, $Renk, [int]$Ust)
        $l = New-Object System.Windows.Forms.Label
        $l.AutoSize = $true
        # Dikey kaydirma cubugu cikarsa yatay cubuk cikmasin diye pay birakilir
        $l.MaximumSize = New-Object System.Drawing.Size(($icGen - 22), 0)
        $l.Font = New-Object System.Drawing.Font($FontAd, $Boyut)
        $l.ForeColor = $Renk
        $l.UseMnemonic = $false
        $l.Margin = New-Object System.Windows.Forms.Padding(0, $Ust, 0, 0)
        $dGovde.Controls.Add($l)
        return $l
    }
    $dAd = & $yeniEtiket 'Segoe UI Semibold' 15 $cYazi 6
    $dKimlik = & $yeniEtiket 'Consolas' 9 $cSoluk 2
    $dDurum = & $yeniEtiket 'Segoe UI Semibold' 10 $cYesil 10
    $dOzet = & $yeniEtiket 'Segoe UI' 10.5 $cYazi 10
    $dAyir = New-Object System.Windows.Forms.Panel
    $dAyir.Size = New-Object System.Drawing.Size(($icGen - 22), 1)
    $dAyir.BackColor = $cKenar
    $dAyir.Margin = New-Object System.Windows.Forms.Padding(0, 16, 0, 0)
    $dGovde.Controls.Add($dAyir)
    $dBilgiBaslik = & $yeniEtiket 'Segoe UI Semibold' 8.5 $cSoluk 12
    $dBilgiBaslik.Text = 'BİLGİLER'
    $dBilgi = & $yeniEtiket 'Segoe UI' 9.5 $cYazi 6
    $dAciklama = & $yeniEtiket 'Segoe UI' 9 $cSoluk 10
    $dSite = New-Object System.Windows.Forms.LinkLabel
    $dSite.AutoSize = $true
    $dSite.Margin = New-Object System.Windows.Forms.Padding(0, 10, 0, 0)
    $dSite.LinkColor = $cVurgu
    $dSite.ActiveLinkColor = (Get-Renk 234 236 242)
    $dSite.LinkBehavior = 'HoverUnderline'
    $dSite.Font = New-Object System.Drawing.Font('Segoe UI', 9.5)
    $dSite.Add_LinkClicked({ param($s, $e) try { if ($s.Tag) { Start-Process ([string]$s.Tag) } } catch { } })
    $dGovde.Controls.Add($dSite)

    # Alt: islem dugmeleri
    $dAlt = New-Object System.Windows.Forms.FlowLayoutPanel
    $dAlt.Dock = 'Bottom'
    $dAlt.FlowDirection = 'TopDown'
    $dAlt.WrapContents = $false
    $dAlt.AutoSize = $true
    $dAlt.BackColor = $cYuzey
    $dKur = New-GuiButon 'Kur' 0 0 $icGen $cBtnYesil 40
    $dFavori = New-GuiButon '☆  Favorilere ekle' 0 0 $icGen $cYuzey2 34 -Ikincil
    $dSabit = New-GuiButon 'Bu sürümde kalsın' 0 0 $icGen $cYuzey2 34 -Ikincil
    $dKaldir = New-GuiButon 'Kaldır' 0 0 $icGen $cYuzey2 34 -Ikincil
    $dKaldir.ForeColor = (Get-Renk 240 120 120)
    $dKur.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 0)
    foreach ($b in @($dFavori, $dSabit, $dKaldir)) { $b.Margin = New-Object System.Windows.Forms.Padding(0, 8, 0, 0) }
    foreach ($b in @($dKur, $dFavori, $dSabit, $dKaldir)) { $dAlt.Controls.Add($b) }
    $dKur.Add_Click({ $id = $Script:GuiDetayId; if ($id) { Invoke-GuiGuvenli { Start-GuiKurulum -Idler @($id) } } })
    $dKaldir.Add_Click({ $id = $Script:GuiDetayId; if ($id) { Invoke-GuiGuvenli { Start-GuiKaldirma -Idler @($id) } } })
    $dFavori.Add_Click({ $id = $Script:GuiDetayId; if ($id) { Invoke-GuiGuvenli { Switch-GuiFavori -Id $id; Update-GuiDetay } } })
    $dSabit.Add_Click({ $id = $Script:GuiDetayId; if ($id) { Invoke-GuiGuvenli { Set-GuiSabit -Id $id -Sabit (-not $Script:GuiSabitler.Contains($id)) } } })

    $detay.Controls.Add($dGovde)
    $detay.Controls.Add($dAlt)
    $detay.Controls.Add($dUst)
    $ui.Detay = $detay
    $ui.DetayOgeleri = @{ Simge = $dSimge; Ad = $dAd; Kimlik = $dKimlik; Durum = $dDurum; Ozet = $dOzet; Bilgi = $dBilgi; Aciklama = $dAciklama; Site = $dSite; Kur = $dKur; Favori = $dFavori; Sabit = $dSabit; Kaldir = $dKaldir }

    # Zamanlayicilar: ayrinti bilgisi ve yazarken arama (yazma/secim durunca calisir)
    $dz = New-Object System.Windows.Forms.Timer
    $dz.Interval = 450
    $dz.Add_Tick({ Invoke-GuiGuvenli { Invoke-GuiDetayYukle } })
    $ui.DetayZamanlayici = $dz
    # Logo indirmeleri: bitenleri toplayip listeyi yeniden cizer
    $lz = New-Object System.Windows.Forms.Timer
    $lz.Interval = 300
    $lz.Add_Tick({
            try {
                if (Step-GuiLogoIndirme) {
                    $Script:UI.Liste.Invalidate()
                    if ($Script:GuiMod -ne 'Uzman') { Update-GuiKartSimgeleri }
                    if ($Script:UI.DetayOgeleri) { $Script:UI.DetayOgeleri.Simge.Invalidate() }
                }
            }
            catch { }
        })
    $lz.Start()
    $ui.LogoZamanlayici = $lz
    $az = New-Object System.Windows.Forms.Timer
    $az.Interval = 900
    $az.Add_Tick({ Invoke-GuiGuvenli { Invoke-GuiCanliArama } })
    $ui.AramaZamanlayici = $az

    $lv.Add_SelectedIndexChanged({
            try {
                $l = $Script:UI.Liste
                if ($l.SelectedItems.Count -eq 0) { return }
                $id = [string]$l.SelectedItems[0].Tag
                if ($id -eq $Script:GuiDetayId -and $Script:UI.Detay.Visible) { return }
                $Script:GuiDetayId = $id
                Invoke-GuiGuvenli { Update-GuiDetay }
            }
            catch { }
        })
    $lv.Add_Resize({ try { Update-GuiKolonlar } catch { } })

    # Docking sirasi: once Fill, sonra kenar panelleri (en son eklenen en once yerlesir)
    $form.Controls.Add($lv)
    if ($kartlar) { $form.Controls.Add($kartlar) }
    $form.Controls.Add($detay)
    $form.Controls.Add($listeUst)
    $form.Controls.Add($sol)
    $form.Controls.Add($alt)
    if ($kolayUst) { $form.Controls.Add($kolayUst) }
    $form.Controls.Add($serit)
    $form.Controls.Add($ust)

    # --- Kategori listesi doldur ---
    $Script:GuiKatAnahtarlari = @('')
    $toplamBenzersiz = @(Get-GuiGorunenOgeler -Kategori '' -Filtre '').Count
    [void]$kutu.Items.Add("Tüm Uygulamalar ($toplamBenzersiz)")
    foreach ($k in $Script:Kategoriler.Keys) {
        [void]$kutu.Items.Add("$(Get-KategoriGorunenAd $k) ($(@($Script:Kategoriler[$k]).Count))")
        $Script:GuiKatAnahtarlari = @($Script:GuiKatAnahtarlari) + $k
    }

    # --- Olaylar ---
    $kutu.Add_SelectedIndexChanged({ Invoke-GuiGuvenli { Update-GuiListe } })
    $arama.Add_TextChanged({
            Invoke-GuiGuvenli {
                $Script:UI.AramaIpucu.Visible = ($Script:UI.Arama.Text.Length -eq 0)
                Update-GuiListe
                # Yazmayi birakinca winget'te de ara
                $Script:UI.AramaZamanlayici.Stop()
                if ($Script:UI.Arama.Text.Trim().Length -ge 3) { $Script:UI.AramaZamanlayici.Start() }
            }
        })
    $arama.Add_KeyDown({
            param($gonderen, $ea)
            if ($ea.KeyCode -eq [System.Windows.Forms.Keys]::Enter) {
                $ea.SuppressKeyPress = $true
                Invoke-GuiGuvenli { Start-GuiAra }
            }
        })
    $lv.Add_ItemChecked({
            param($gonderen, $ea)
            if ($Script:GuiYukleniyor) { return }
            try {
                $id = [string]$ea.Item.Tag
                if ($ea.Item.Checked) { [void]$Script:GuiSecili.Add($id) } else { [void]$Script:GuiSecili.Remove($id) }
                Update-GuiSayac
                $Script:UI.Liste.Invalidate($ea.Item.Bounds)
            }
            catch { }
        })
    $btnKur.Add_Click({ Invoke-GuiGuvenli { Start-GuiKurulum } })
    $btnKaldir.Add_Click({ Invoke-GuiGuvenli { Start-GuiKaldirma } })
    $btnTumu.Add_Click({ Invoke-GuiGuvenli { Start-GuiTumunuGuncelle } })
    # Durdur iki asamali: 1. tik siradakileri iptal eder, 2. tik ("Hemen Durdur")
    # o an calisan winget'i ve kurulum programini da sonlandirir.
    $btnDurdur.Add_Click({
            if (-not $Script:GuiIptal) {
                $Script:GuiIptal = $true
                $Script:UI.Durdur.Text = 'Hemen Durdur'
                Write-GuiLog 'Durdurma istendi: sıradaki uygulamalar başlatılmayacak. Şu anki işlemi de kesmek için "Hemen Durdur"a basın.' 'Orange'
                return
            }
            $c = $Script:MesajKutusu::Show("Şu an çalışan işlem yarıda kesilecek.`nKurulmakta olan uygulama yarım kalabilir ve yeniden kurmanız gerekebilir.`n`nHemen durdurulsun mu?", 'Hemen durdur', 'YesNo', 'Warning', 'Button2')
            if ($c -ne [System.Windows.Forms.DialogResult]::Yes) { return }
            $Script:GuiHemenDurduruldu = $true
            Stop-AktifSurecler
            Write-GuiLog 'Çalışan işlem sonlandırıldı.' 'Orange'
        })
    $btnAra.Add_Click({ Invoke-GuiGuvenli { Start-GuiAra } })
    $btnYenile.Add_Click({ Invoke-GuiGuvenli { Update-GuiKuruluListesi } })
    $btnKatSec.Add_Click({
            Invoke-GuiGuvenli {
                # Hepsi isaretliyse isaretleri kaldir, degilse hepsini isaretle (geri alinabilir)
                $isaretle = -not (Test-GuiListeTumuSecili)
                $Script:GuiYukleniyor = $true
                try {
                    foreach ($li in @($Script:UI.Liste.Items)) {
                        $li.Checked = $isaretle
                        if ($isaretle) { [void]$Script:GuiSecili.Add([string]$li.Tag) } else { [void]$Script:GuiSecili.Remove([string]$li.Tag) }
                    }
                }
                finally { $Script:GuiYukleniyor = $false }
                $Script:UI.Liste.Invalidate()
                Update-GuiSayac
            }
        })
    $btnTemizle.Add_Click({
            Invoke-GuiGuvenli {
                $Script:GuiSecili.Clear()
                Update-GuiListe
                Update-GuiSayac
            }
        })
    # Hazir paket: listeden secilince uygulamalari hemen isaretler, kutu basa doner
    $paketKutu.Add_SelectionChangeCommitted({
            Invoke-GuiGuvenli {
                $i = $Script:UI.Paketler.SelectedIndex - 1
                $Script:UI.Paketler.SelectedIndex = 0
                if ($i -ge 0 -and $i -lt $Script:GuiPaketAnahtarlari.Count) {
                    $anahtar = $Script:GuiPaketAnahtarlari[$i]
                    foreach ($id in $Script:Paketler[$anahtar].Uygulamalar) { [void]$Script:GuiSecili.Add([string]$id) }
                    Update-GuiListe
                    Update-GuiSayac
                    Write-GuiLog "$($Script:Paketler[$anahtar].Ad) seçildi." 'Cyan'
                }
            }
        })
    # ===== Araclar menusu (Uzman) =====
    $araclar = New-Object System.Windows.Forms.ContextMenuStrip
    $araclar.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $ui.AraclarMenu = $araclar
    foreach ($s in @(
            @('Envanter raporu (HTML)...', { Export-GuiEnvanter }), @('Uygulama listesini dışa aktar...', { Export-GuiBilgisayar }),
            @('Sabitlenen uygulamalar...', { Show-GuiSabitlenenler }), @('Önyüklü Windows uygulamalarını kaldır...', { Remove-GuiOnyukluUygulamalar }),
            $null, @('Ayarlar...', { Show-GuiAyarlar }))) {
        if ($null -eq $s) { [void]$araclar.Items.Add('-'); continue }
        $oge = $araclar.Items.Add($s[0])
        $oge.Tag = $s[1]
        $oge.Add_Click({ param($s, $e) Invoke-GuiGuvenli $s.Tag })
    }
    if ($tema) { [WyTema]::Menu($araclar) }
    $araclar.Add_Opening({
            foreach ($oge in $Script:UI.AraclarMenu.Items) { if ($oge -is [System.Windows.Forms.ToolStripMenuItem]) { $oge.Enabled = -not $Script:GuiMesgul } }
        })
    $btnKonsol.Add_Click({
            $b = $Script:UI.KonsolBtn
            $Script:UI.AraclarMenu.Show($b, (New-Object System.Drawing.Point(0, $b.Height)))
        })
    $btnMod.Add_Click({
            Invoke-GuiGuvenli {
                $yeni = if ($Script:GuiMod -eq 'Uzman') { 'Kolay' } else { 'Uzman' }
                Set-GuiMod -Yeni $yeni
            }
        })
    $form.Add_Resize({ try { if ($Script:GuiMod -eq 'Uzman') { Update-GuiAltYukseklik }; Update-GuiKolonlar } catch { } })
    $lv.Add_SizeChanged({ try { Update-GuiKolonlar } catch { } })

    # ===== Klavye kisayollari =====
    #  Ctrl+F arama | Ctrl+A tumunu sec/kaldir | Ctrl+Enter kur | Esc aramayi/secimi temizle | F5 yenile
    $form.KeyPreview = $true
    $form.Add_KeyDown({
            param($gonderen, $ea)
            try {
                $u = $Script:UI
                $aramada = $u.Arama.Focused
                if ($ea.Control -and $ea.KeyCode -eq 'F') {
                    $u.Arama.Focus(); $u.Arama.SelectAll(); $ea.SuppressKeyPress = $true
                }
                elseif ($ea.Control -and $ea.KeyCode -eq 'A' -and -not $aramada) {
                    if ($u.KatSec.Enabled) { $u.KatSec.PerformClick() }
                    $ea.SuppressKeyPress = $true
                }
                elseif ($ea.Control -and $ea.KeyCode -eq 'Return') {
                    if ($u.Kur.Enabled) { $u.Kur.PerformClick() }
                    $ea.SuppressKeyPress = $true
                }
                elseif ($ea.KeyCode -eq 'F1') {
                    Show-GuiYardim; $ea.SuppressKeyPress = $true
                }
                elseif ($ea.KeyCode -eq 'F5') {
                    if ($u.Yenile.Enabled) { $u.Yenile.PerformClick() }
                    $ea.SuppressKeyPress = $true
                }
                elseif ($ea.KeyCode -eq 'Escape') {
                    if ($aramada -and $u.Arama.Text) { $u.Arama.Clear() }
                    elseif ($Script:GuiSecili.Count -gt 0 -and $u.Temizle.Enabled) { $u.Temizle.PerformClick() }
                    $ea.SuppressKeyPress = $true
                }
            }
            catch { }
        })
    # Dugmelerin uzerine gelince kisayolu goster
    $ipucu = New-Object System.Windows.Forms.ToolTip
    $ipucu.InitialDelay = 400
    $ipucu.SetToolTip($btnKur, 'Ctrl+Enter')
    $ipucu.SetToolTip($btnKatSec, 'Ctrl+A')
    $ipucu.SetToolTip($btnTemizle, 'Esc')
    $ipucu.SetToolTip($btnYenile, 'F5')
    $ipucu.SetToolTip($arama, 'Ctrl+F')
    $ui.Ipucu = $ipucu
    $form.Add_FormClosing({
            param($gonderen, $ea)
            if ($Script:GuiMesgul) {
                $ea.Cancel = $true
                [void]$Script:MesajKutusu::Show('Bir işlem sürüyor. Önce Durdur düğmesine basıp bitmesini bekleyin.', 'Bilgi', 'OK', 'Information')
            }
            if (-not $ea.Cancel) { try { Save-GuiPencereYeri $gonderen } catch { } }
        })
    # Bildirim alani simgesi pencereyle birlikte kaybolsun
    $form.Add_FormClosed({
            try { if ($Script:UI.Bildirim) { $Script:UI.Bildirim.Visible = $false; $Script:UI.Bildirim.Dispose(); $Script:UI.Remove('Bildirim') } } catch { }
        })
    $form.Add_Shown({
            Set-GuiKonsolGorunur $false
            try { Resize-GuiPencereEkrana $Script:UI.Form } catch { }
            Invoke-GuiGuvenli {
                $ayarlar = Get-Ayarlar
                $Script:GuiParalel = [bool]$ayarlar['Paralel']
                $Script:GuiGeriYuklemeNoktasi = [bool]$ayarlar['GeriYuklemeNoktasi']
                if ($null -ne $ayarlar['KuruluysaGuncelle']) { $Script:KuruluysaGuncelle = [bool]$ayarlar['KuruluysaGuncelle'] }
                $Script:GuiSabitler = Get-SabitIdler
                $baslangicModu = if ($Script:Mod) { $Script:Mod } else { Get-KayitliGuiMod }
                if ($null -ne $ayarlar['GunlukAcik']) { $Script:GuiGunlukTercih = [bool]$ayarlar['GunlukAcik']; $Script:GuiGunlukAcik = $Script:GuiGunlukTercih }
                Set-GuiMod -Yeni $baslangicModu -Kaydetme
                $Script:UI.Kategoriler.SelectedIndex = 0
                Update-GuiFavoriKategorisi
                Write-GuiLog $(if ($Script:GuiMod -eq 'Uzman') { 'Hazır. Uygulamaları işaretleyip "Seçilenleri Kur / Güncelle" düğmesine basın. Sağ tık: ayrıntılar, kaldırma, favori.' } else { 'Hazır.' }) 'LimeGreen'
                Update-GuiSayac
                Update-GuiKuruluListesi
                if ($Script:GuiGuncellemeler.Count -gt 0) { Show-GuiGuncellemeBildirimi }
                # Guncelleme adresi ayarliysa sessizce yeni script surumu var mi bak
                if (Get-GuncellemeAdresi) { Test-GuiBetikGuncellemesi -Sessiz }
            }
        })

    # Winget calisirken pencere donmasin: bekleme dongusu olaylari isler
    $Script:Pompa = {
        [System.Windows.Forms.Application]::DoEvents()
        if ($Script:GuiBelirsiz) { Update-GuiBelirsiz }
    }
    try {
        [void]$form.ShowDialog()
    }
    finally {
        $Script:Pompa = $null
        try { $ui.LogoZamanlayici.Stop(); $ui.LogoZamanlayici.Dispose(); $ui.DetayZamanlayici.Stop(); $ui.AramaZamanlayici.Stop(); $ui.DetayZamanlayici.Dispose(); $ui.AramaZamanlayici.Dispose() } catch { }
        if ('WyMesaj' -as [type]) { [WyMesaj]::Sahip = $null }
        foreach ($anahtar in @($ui.Keys)) {
            $nesne = $ui[$anahtar]
            if ($nesne -is [System.Drawing.Brush] -or $nesne -is [System.Drawing.Pen] -or $nesne -is [System.Drawing.Font]) {
                try { $nesne.Dispose() } catch { }
            }
        }
        $form.Dispose()
    }
}

# ------------------------------------------------------------------
# Yapilandirma dosyasi (Chris Titus WinUtil'deki config mantigi):
# Bir dosyadaki uygulama listesini menusuz kurar. Desteklenen bicimler:
#   1) {"Uygulamalar": ["Git.Git", "7zip.7zip"]}   (veya Id/Ad nesneleri)
#   2) ["Git.Git", "7zip.7zip"]                    (duz JSON dizisi)
#   3) winget export ciktisi (Sources > Packages > PackageIdentifier)
#   4) Duz metin: her satirda bir paket kimligi (# ile baslayan satirlar yorum)
# Bu sayede "B. Yedekle" ile aldiginiz yedek dosyasi da dogrudan kullanilabilir.
# ------------------------------------------------------------------
function Get-YapilandirmaIdleri {
    param([Parameter(Mandatory)][string]$Yol)

    if (-not (Test-Path -LiteralPath $Yol)) { throw "Yapilandirma dosyasi bulunamadi: $Yol" }
    $ham = (Get-Content -LiteralPath $Yol -Raw -Encoding UTF8)
    if (-not $ham) { throw 'Yapilandirma dosyasi bos.' }
    $metin = $ham.TrimStart([char]0xFEFF).Trim()

    $adaylar = New-Object System.Collections.Generic.List[string]
    $ogeEkle = {
        param($oge)
        if ($null -eq $oge) { return }
        if ($oge -is [string]) { $adaylar.Add($oge); return }
        if ($oge.PackageIdentifier) { $adaylar.Add([string]$oge.PackageIdentifier); return }
        if ($oge.Id) { $adaylar.Add([string]$oge.Id); return }
    }

    if ($metin.StartsWith('{') -or $metin.StartsWith('[')) {
        $json = $metin | ConvertFrom-Json
        if ($json -is [string]) { & $ogeEkle $json }
        elseif ($json -is [array]) { foreach ($o in $json) { & $ogeEkle $o } }
        elseif ($json.Sources) {
            foreach ($kaynak in @($json.Sources)) {
                foreach ($paket in @($kaynak.Packages)) { & $ogeEkle $paket }
            }
        }
        elseif ($json.Uygulamalar) {
            foreach ($o in @($json.Uygulamalar)) { & $ogeEkle $o }
        }
        else { throw 'JSON icinde Uygulamalar / Sources bulunamadi.' }
    }
    else {
        foreach ($satir in ($metin -split "`n")) {
            $t = $satir.Trim()
            if ($t -and -not $t.StartsWith('#')) { $adaylar.Add($t) }
        }
    }

    $gecerli = New-Object System.Collections.Generic.List[string]
    foreach ($a in $adaylar) {
        $id = $a.Trim()
        # -cnotmatch (buyuk/kucuk harf duyarli): Turkce Windows'ta -notmatch
        # "I" harfini ı/İ kuralina gore katlar ve CPUID.CPU-Z gibi gecerli
        # kimlikleri yanlislikla reddeder.
        if ($id -cnotmatch '^[A-Za-z0-9][A-Za-z0-9._+\-]*$') {
            Write-Host "[UYARI] Gecersiz paket kimligi atlandi: $id" -ForegroundColor Yellow
            continue
        }
        if (-not $gecerli.Contains($id)) { $gecerli.Add($id) }
    }
    return $gecerli.ToArray()
}

function Install-YapilandirmaDosyasi {
    param([Parameter(Mandatory)][string]$Yol)
    $idler = @(Get-YapilandirmaIdleri -Yol $Yol)
    if ($idler.Count -eq 0) {
        Write-Host '[UYARI] Dosyada kurulacak paket bulunamadi.' -ForegroundColor Yellow
        return
    }
    Write-Host "[i] $($idler.Count) paket okundu: $Yol" -ForegroundColor Cyan
    Install-UygulamaListesi -IdListesi ([string[]]$idler)
}

function Show-YapilandirmaMenusu {
    Write-Bolum '[ YAPILANDIRMA DOSYASINDAN KUR ]'
    Write-Host 'JSON, metin (satir basina bir paket kimligi) veya winget export dosyasi.' -ForegroundColor DarkGray
    $yol = (Read-Host 'Dosya yolu (iptal icin bos birakin)').Trim().Trim('"').Trim("'")
    if (-not $yol) { return }
    try { Install-YapilandirmaDosyasi -Yol $yol }
    catch { Write-Host "[X] $($_.Exception.Message)" -ForegroundColor Red }
}

# ------------------------------------------------------------------
# Bakim ve Onarim (Chris Titus WinUtil'in "Config/Fixes" bolumunden
# esinlenildi). Sadece geri alinabilir, standart Windows araclarini
# kullanir - kayit defteri "tweak"leri veya telemetri kapatma gibi
# sistemi bozabilecek islemler bilerek EKLENMEMISTIR.
# ------------------------------------------------------------------
function Test-Yonetici {
    try {
        $kimlik = [Security.Principal.WindowsIdentity]::GetCurrent()
        $rol = New-Object Security.Principal.WindowsPrincipal($kimlik)
        return $rol.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }
    catch { return $false }
}

# ------------------------------------------------------------------
# Ana menu
# ------------------------------------------------------------------
function Show-AnaMenu {
    $devam = $true
    while ($devam) {
        Clear-Host
        Write-Banner
        Write-Host ''
        # Sade konsol menusu: pencere acilamadiginda (uzak masaustu/Server Core)
        # veya -Konsol ile cagrildiginda. Tum diger ozellikler pencerede.
        Write-Host '[ KONSOL MENUSU ]' -ForegroundColor Magenta
        Write-Host '  Tum ozellikler grafik penceredeyedir; burada yalnizca temel islemler var.' -ForegroundColor DarkGray
        Write-Host ''
        if ($Script:GuiModu -eq 'Forms') { Write-Host '  1. Grafik pencereyi ac' -ForegroundColor Green }
        Write-Host '  2. Hazir paket kur' -ForegroundColor Green
        Write-Host '  3. Tum uygulamalari guncelle' -ForegroundColor Green
        Write-Host '  4. Yapilandirma dosyasindan kur (JSON/TXT/winget export)' -ForegroundColor Green
        Write-Host '  5. Kurulu uygulamalar icin guncelleme listesi' -ForegroundColor Green
        Write-Host '  Y. Winget yardimi' -ForegroundColor Yellow
        Write-Host '  Q. Cikis' -ForegroundColor Red
        Write-Host ('─' * 100) -ForegroundColor Cyan
        $secim = Read-Host 'Seciminiz'

        switch ("$secim".ToUpperInvariant()) {
            '1' {
                if ($Script:GuiModu -eq 'Forms') {
                    $Script:GuiKonsolIstendi = $false
                    try { Start-GuiPencere } catch { Write-Host "[X] Pencere acilamadi: $($_.Exception.Message)" -ForegroundColor Red; Start-Sleep -Seconds 2 }
                    if (-not $Script:GuiKonsolIstendi) { $devam = $false }
                }
            }
            '2' { Show-PaketMenusu; Read-Host 'Devam etmek icin Enter' | Out-Null }
            '3' {
                $w = Get-WingetYolu
                Write-Host 'Tum uygulamalar guncelleniyor (winget upgrade --all)...' -ForegroundColor Cyan
                & $w upgrade --all --accept-source-agreements --accept-package-agreements
                if ($LASTEXITCODE -eq 0) { Write-Host '[OK] Guncelleme tamamlandi.' -ForegroundColor Green } else { Write-Host "[i] Sonuc: $(Get-WingetHataAciklamasi $LASTEXITCODE)" -ForegroundColor Yellow }
                Write-OturumLog -Islem 'TOPLU GUNCELLEME' -Detay "cikis kodu $LASTEXITCODE"
                Read-Host 'Devam etmek icin Enter' | Out-Null
            }
            '4' { Show-YapilandirmaMenusu; Read-Host 'Devam etmek icin Enter' | Out-Null }
            '5' { & (Get-WingetYolu) upgrade --accept-source-agreements; Read-Host 'Devam etmek icin Enter' | Out-Null }
            'Y' { Clear-Host; Write-Banner; Write-Host ''; Show-WingetBilgisi; Read-Host 'Devam etmek icin Enter' | Out-Null }
            'Q' { $devam = $false }
            default {
                Write-Host 'Gecersiz secim.' -ForegroundColor Red
                Start-Sleep -Seconds 1
            }
        }
    }
}

# ------------------------------------------------------------------
# Winget hakkinda bilgi / kurulum yardimi. Hem winget bulunamadiginda
# otomatik, hem de ana menuden "Y. Yardim" ile istege bagli gosterilir.
# ------------------------------------------------------------------
function Show-WingetBilgisi {
    Write-Host ('═' * 100) -ForegroundColor Cyan
    Write-Host '  WINGET HAKKINDA BILGI' -ForegroundColor Cyan
    Write-Host ('═' * 100) -ForegroundColor Cyan
    Write-Host "Winget, Windows 10 (1709+) ve Windows 11'de varsayilan olarak gelen bir paket yoneticisidir."
    Write-Host 'Eger bilgisayarinizda Winget yuklu/guncel degilse:'
    Write-Host ''
    Write-Host "1. Microsoft Store'u acin."
    Write-Host '2. Arama cubuguna "App Installer" yazin.'
    Write-Host '3. "App Installer" (Wingeti icerir) uygulamasini bulun ve guncelleyin/yukleyin.'
    Write-Host '4. Kurulum tamamlandiktan sonra bu scripti yeniden calistirin.'
    Write-Host ''
    Write-Host 'Alternatif olarak GitHub uzerinden manuel kurulum icin:'
    Write-Host 'https://github.com/microsoft/winget-cli/releases'
    Write-Host ''
    Write-Host 'Kaldirma islemleri hakkinda:' -ForegroundColor DarkGray
    Write-Host '  Winget bazen bir uygulamayi dogru sekilde bulsa bile, o uygulamanin' -ForegroundColor DarkGray
    Write-Host '  KENDI kaldirma programi bozuk/eksik oldugu icin kaldirma basarisiz' -ForegroundColor DarkGray
    Write-Host '  olabilir (orn. "0x800401f5 : Application not found" hatasi). Bu, bizim' -ForegroundColor DarkGray
    Write-Host '  scriptimizden degil, Windows/winget tarafindan bildirilen bir sorundur -' -ForegroundColor DarkGray
    Write-Host '  boyle durumlarda Ayarlar > Uygulamalar uzerinden kaldirmayi deneyin.' -ForegroundColor DarkGray
    Write-Host ('═' * 100) -ForegroundColor Cyan
}

# ------------------------------------------------------------------
# Giris noktasi
# ------------------------------------------------------------------
function Start-WingetYukleyici {
    $wingetYolu = Get-WingetYolu
    if (-not $wingetYolu) {
        Show-WingetBilgisi
        if (-not $Sessiz) { Write-Host ''; Read-Host 'Kapatmak icin Enter' | Out-Null }
        return
    }

    # -Yapilandirma parametresiyle cagrildiysa dosyadaki listeyi menusuz kur
    if ($Yapilandirma) {
        if (-not $Sessiz -and -not (Test-InternetBaglantisi)) {
            Write-Host '[UYARI] Internet baglantisi tespit edilemedi.' -ForegroundColor Yellow
            $devamEt = Read-Host 'Yine de devam etmek istiyor musunuz? (E/H)'
            if ($devamEt -ne 'E' -and $devamEt -ne 'e') { return }
        }
        try { Install-YapilandirmaDosyasi -Yol $Yapilandirma }
        catch { Write-Host "[X] $($_.Exception.Message)" -ForegroundColor Red }
        Show-OturumOzeti
        if (-not $Sessiz) { Write-Host ''; Read-Host 'Kapatmak icin Enter' | Out-Null }
        return
    }

    # -Paket parametresiyle cagrildiysa menusuz calis (otomasyon/zamanlanmis gorev senaryosu)
    if ($Paket) {
        if (-not $Sessiz) {
            if (-not (Test-InternetBaglantisi)) {
                Write-Host '[UYARI] Internet baglantisi tespit edilemedi.' -ForegroundColor Yellow
                $devamEt = Read-Host 'Yine de devam etmek istiyor musunuz? (E/H)'
                if ($devamEt -ne 'E' -and $devamEt -ne 'e') { return }
            }
        }
        Install-PaketAdiIle -PaketAdi $Paket
        Show-OturumOzeti
        if (-not $Sessiz) { Write-Host ''; Read-Host 'Kapatmak icin Enter' | Out-Null }
        return
    }

    if (-not (Test-InternetBaglantisi)) {
        Write-Host ('═' * 100) -ForegroundColor Yellow
        Write-Host '  [UYARI] Internet baglantisi tespit edilemedi.' -ForegroundColor Yellow
        Write-Host '  Winget, uygulamalari indirmek icin internet baglantisi gerektirir.' -ForegroundColor Yellow
        Write-Host ('═' * 100) -ForegroundColor Yellow
        $devamEt = Read-Host 'Yine de devam etmek istiyor musunuz? (E/H)'
        if ($devamEt -ne 'E' -and $devamEt -ne 'e') {
            Write-Host ''
            Read-Host 'Kapatmak icin Enter' | Out-Null
            return
        }
    }

    Write-Host 'Winget kaynaklari kontrol ediliyor...' -ForegroundColor DarkGray
    & $wingetYolu source update *> $null

    Test-DiskAlani

    switch ($Script:GuiModu) {
        'Forms'    { Write-Host '[i] Secim modu: Windows penceresi (fare ile coklu secim aktif)' -ForegroundColor DarkGray }
        'Metin'    { Write-Host '[i] Secim modu: metin - numara/virgul (GUI bu sistemde kullanilamiyor)' -ForegroundColor DarkGray }
    }
    Start-Sleep -Milliseconds 800

    # Grafik pencere varsayilan; acilamazsa veya -Konsol verilirse konsol menusu
    if ($Script:GuiModu -eq 'Forms' -and -not $Konsol) {
        try { Start-GuiPencere }
        catch {
            Write-Host "[UYARI] Grafik pencere acilamadi, konsol menusu kullanilacak: $($_.Exception.Message)" -ForegroundColor Yellow
            $Script:GuiKonsolIstendi = $true
            Start-Sleep -Seconds 2
        }
        # Script kendini guncelledi ve yeni surumu baslatti: bu kopya sessizce kapanir
        if ($Script:YenidenBaslatIstendi) { return }
        if ($Script:GuiKonsolIstendi) { Set-GuiKonsolGorunur $true; Show-AnaMenu }
    }
    else {
        Show-AnaMenu
    }
    # Konsol gizliyse (kisayoldan acildi, pencere kapatildi) sessizce cik
    if ($Script:KonsolGizlendi) { return }
    Show-OturumOzeti
    Write-Host ''
    Read-Host 'Kapatmak icin Enter' | Out-Null
}

# Script dogrudan calistirildiginda (dot-source degil) baslat.
# Bu sayede fonksiyonlar Pester/manuel test icin dot-source edilebilir
# ve bu durumda ana dongu otomatik baslamaz.
#
# GUVENLIK AGI: Start-WingetYukleyici icinde beklenmeyen bir hata
# olursa (ornegin winget'in beklenmedik bir cikti formati vermesi,
# bir .NET istisnasi vb.) bu try/catch onu yakalar, tam hatayi kirmizi
# renkte ekrana yazar ve pencereyi KAPATMADAN once kullanicidan Enter
# bekler. Boylece script nasil baslatilirsa baslatilsin (.bat, sag tik
# calistir, PowerShell penceresinden) beklenmeyen bir hata asla sessiz
# ve aciklamasiz bir "pencere kapandi" deneyimine donusmez.
if ($MyInvocation.InvocationName -ne '.') {
    try {
        Start-WingetYukleyici
    }
    catch {
        Set-GuiKonsolGorunur $true
        Write-Host ''
        Write-Host ('═' * 100) -ForegroundColor Red
        Write-Host '  BEKLENMEYEN BIR HATA OLUSTU' -ForegroundColor Red
        Write-Host ('═' * 100) -ForegroundColor Red
        Write-Host $_.Exception.Message -ForegroundColor Red
        Write-Host ''
        Write-Host 'Hatanin oldugu yer:' -ForegroundColor DarkGray
        Write-Host $_.InvocationInfo.PositionMessage -ForegroundColor DarkGray
        Write-Host ('═' * 100) -ForegroundColor Red
        if (-not $Sessiz) {
            Write-Host ''
            Read-Host 'Kapatmak icin Enter' | Out-Null
        }
    }
}
