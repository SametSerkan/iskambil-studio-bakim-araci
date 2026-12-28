# Penceredeki bütün düğmelerin tablosu

# Penceredeki bir seçeneğin tanımı. -Dogrudan olanlar alt süreç açmadan pencerede çalışır.
function New-PencereIsi {
    param(
        [string]$Bolum, [string]$Ad, [string]$Aciklama, [scriptblock]$Is,
        [string]$Grup = '', [string]$Onay = '', [string]$Uyari = '',
        [string]$Dugme = 'Çalıştır', [string]$Renk = 'BtnMavi', [switch]$Dogrudan
    )
    return @{ Bolum = $Bolum; Grup = $Grup; Ad = $Ad; Aciklama = $Aciklama; Is = $Is; Onay = $Onay; Uyari = $Uyari; Dugme = $Dugme; Renk = $Renk; Dogrudan = [bool]$Dogrudan; Kisayol = $null; Durdurulabilir = $false }
}

# Penceredeki işlemlerin tek listesi: hem pencere hem de alt süreç bunu kullanır
# Hızlı ve Genel Bakım'ın ortak yürütücüsü
function Invoke-BakimAdimlari {
    param([string]$Ad, [string[]]$Adimlar)
    Invoke-OnlemNoktasi "$Ad öncesi"
    $gorevler = Get-HizliBakimGorevleri
    foreach ($s in $Adimlar) {
        Write-Adim $gorevler[$s].Ad
        try { & $gorevler[$s].Is } catch { Write-Hata "Adım başarısız: $($_.Exception.Message)" }
    }
    Write-Basari "$Ad tamamlandı."
}

function Get-PencereIsleri {
    $l = [ordered]@{}

    $l.HizliBakim = New-PencereIsi 'AnaSayfa' 'Hızlı Bakım' '1 dakikadan kısa sürer' -Dugme 'Başlat' -Renk 'BtnYesil' `
        -Uyari "Çalıştırılacak işlemler:`n - Geçici dosyalar ve çöp kutusu`n - Update önbelleği ve eski loglar`n - DNS önbelleğini temizle`n`nGenellikle 1 dakikadan kısa sürer. Silinen dosyalar geri alınamaz." -Onay 'Başlatılsın mı?' -Is {
        Invoke-BakimAdimlari 'Hızlı Bakım' '1', '2', '4'
    }

    $l.GenelBakim = New-PencereIsi 'AnaSayfa' 'Genel Bakım' '40 dakikayı bulabilir' -Dugme 'Başlat' -Renk 'BtnMavi' `
        -Uyari "Çalıştırılacak işlemler:`n - Geçici dosyalar ve çöp kutusu`n - Update önbelleği ve eski loglar`n - Otomatik Disk Temizleme`n - DNS önbelleğini temizle`n`nDisk Temizleme yüzünden 5-40 dakika sürebilir ve bu sırada hareketsiz görünebilir; isterseniz Durdur ile kesebilirsiniz. Silinen dosyalar geri alınamaz." -Onay 'Başlatılsın mı?' -Is {
        Invoke-BakimAdimlari 'Genel Bakım' '1', '2', '3', '4'
    }
    $l.Guncelle = New-PencereIsi 'AnaSayfa' 'Yeni sürüm hazır' 'İndirilip doğrulanır ve kurulur; ayarlarınız ve yedekleriniz korunur' { Update-BakimAraci } -Dugme 'Güncelle' -Renk 'BtnYesil' `
        -Onay 'Yeni sürüm indirilip kurulacak ve araç yeniden açılacak. Açık bir Uygulama Yükleyici penceresi varsa önce kapatın. Devam edilsin mi?'

    $l.Saglik = New-PencereIsi 'AnaSayfa' 'Sağlık kontrolü' 'Disk, antivirüs, güncelleme ve aygıtları tek seferde kontrol eder; hiçbir şeyi değiştirmez' { Show-SaglikKontrolu } -Dugme 'Kontrol et' -Renk 'BtnYesil'

    # ---- Temizlik
    $l.TemizlikTaramasi = New-PencereIsi 'Temizlik' 'Önce tara' 'Hiçbir şey silmeden ne kadar yer açılabileceğini gösterir' { Show-TemizlikTaramasi } -Grup 'Önce bak' -Dugme 'Tara' -Renk 'BtnYesil'
    $l.BuyukDosya = New-PencereIsi 'Temizlik' 'Büyük dosyaları bul' 'Diski en çok dolduran dosyaları listeler; silme kararı sizde' { Show-BuyukDosyalar } -Grup 'Önce bak' -Dugme 'Bul' -Renk 'BtnYesil'
    $g = 'Hızlı temizlik'
    $l.Gecici = New-PencereIsi 'Temizlik' 'Geçici dosyalar' 'Geçici dosyaları ve internet önbelleğini siler' { [void](Invoke-GeciciDosyaTemizligi) } -Grup $g -Dugme 'Temizle' -Onay 'Geçici dosyalar kalıcı olarak silinecek. Devam edilsin mi?'
    $l.GeriDonusum = New-PencereIsi 'Temizlik' 'Geri Dönüşüm Kutusu' 'Tüm sürücülerdeki silinmiş dosyaları kalıcı olarak siler' { [void](Invoke-GeriDonusumTemizligi) } -Grup $g -Dugme 'Temizle' -Onay "Geri Dönüşüm Kutusu'ndaki tüm dosyalar kalıcı olarak silinecek. Devam edilsin mi?"
    $l.UpdateOnbellek = New-PencereIsi 'Temizlik' 'Windows Update önbelleği' 'Önceden indirilmiş eski güncelleme dosyalarını siler' { [void](Invoke-GuncellemeOnbellekTemizligi) } -Grup $g -Dugme 'Temizle' -Onay 'Windows Update önbelleği silinecek. Devam edilsin mi?'
    $l.EskiLog = New-PencereIsi 'Temizlik' 'Eski log dosyaları' 'Windows''un 7 günden eski kayıt dosyalarını siler' { [void](Invoke-LogTemizligi) } -Grup $g -Dugme 'Temizle' -Onay '7 günden eski Windows log dosyaları silinecek. Devam edilsin mi?'
    $l.Tarayici = New-PencereIsi 'Temizlik' 'Tarayıcı önbelleği' 'Chrome, Edge ve Firefox önbelleğini siler; çerez ve şifreler kalır' { [void](Invoke-TarayiciOnbellekTemizligi) } -Grup $g -Dugme 'Temizle' -Onay 'Tarayıcı önbelleği silinecek. Tarayıcıları kapatırsanız daha çok yer açılır. Devam edilsin mi?'
    $l.Hepsi = New-PencereIsi 'Temizlik' 'HEPSİNİ TEMİZLE' 'Yukarıdaki beş temizliği tek seferde yapar' -Grup $g -Dugme 'Temizle' -Renk 'BtnYesil' -Uyari 'Geçici dosyalar, Geri Dönüşüm Kutusu, Update önbelleği, eski loglar ve tarayıcı önbelleği kalıcı olarak silinecek.' -Onay 'Devam edilsin mi?' -Is {
        $toplam = [int64]0
        $toplam += Invoke-GeciciDosyaTemizligi
        $toplam += Invoke-GeriDonusumTemizligi
        $toplam += Invoke-GuncellemeOnbellekTemizligi
        $toplam += Invoke-LogTemizligi
        $toplam += Invoke-TarayiciOnbellekTemizligi
        Write-Basari ("TOPLAM TEMİZLENEN ALAN: {0}" -f (Format-Boyut $toplam))
    }
    $g = 'Windows Disk Temizleme'
    $l.DiskTemizleme = New-PencereIsi 'Temizlik' 'Otomatik Disk Temizleme' 'Windows temizlik aracını tüm seçeneklerle çalıştırır' { [void](Invoke-OtomatikDiskTemizleme) } -Grup $g -Onay 'Windows Disk Temizleme tüm kategorilerle çalıştırılsın mı?'
    $l.DiskAraci = New-PencereIsi 'Temizlik' 'Disk Temizleme aracını aç' 'Neyin silineceğini pencereden kendiniz seçersiniz' { Open-Hedef -Dosya (Join-Path $script:Sys32 'cleanmgr.exe') } -Grup $g -Dugme 'Aç' -Renk 'BtnGri' -Dogrudan
    $g = 'Gelişmiş'
    $l.Bilesen = New-PencereIsi 'Temizlik' 'Bileşen deposu temizliği' 'Eski Windows bileşenlerini (WinSxS) temizleyip yer açar' { Invoke-BilesenTemizligi } -Grup $g -Dugme 'Temizle'
    $l.BilesenDerin = New-PencereIsi 'Temizlik' 'Derin bileşen temizliği' 'Daha çok yer açar; güncellemeler artık kaldırılamaz' { Invoke-OnlemNoktasi 'Derin bileşen temizliği öncesi'; Invoke-BilesenTemizligi -ResetBase } -Grup $g -Dugme 'Temizle' -Renk 'BtnKirmizi' -Uyari 'ResetBase sonrası şu an yüklü olan güncellemeler bir daha KALDIRILAMAZ.' -Onay 'Yine de devam edilsin mi?'

    # ---- Sistem onarımı
    $l.TamOnarim = New-PencereIsi 'Onarim' 'TAM ONARIM' 'DISM ve SFC ile Windows''u baştan sona onarır (20-40 dk)' { Invoke-SistemOnarimi } -Renk 'BtnYesil' -Onay 'Tam onarım 20-40 dakika sürebilir ve yarıda durdurulamaz. Başlatılsın mı?'
    $g = 'Tek tek araçlar'
    $l.DismKontrol = New-PencereIsi 'Onarim' 'DISM hızlı kontrol' 'Windows''ta bozulma kaydı olup olmadığına birkaç saniyede bakar' -Grup $g -Is {
        Invoke-Harici -Dosya (Join-Path $script:Sys32 'dism.exe') -Arguman '/Online /Cleanup-Image /CheckHealth' -Aciklama 'DISM sağlık kontrolü'
        Write-Sonuc 'Sağlık kontrolü'
    }
    $l.DismTarama = New-PencereIsi 'Onarim' 'DISM derin tarama' 'Windows görüntüsünü baştan sona tarar, onarım yapmaz (5-15 dk)' -Grup $g -Is {
        Invoke-Harici -Dosya (Join-Path $script:Sys32 'dism.exe') -Arguman '/Online /Cleanup-Image /ScanHealth' -Aciklama 'DISM derin tarama (birkaç dakika sürebilir)'
        Write-Sonuc 'Derin tarama'
    }
    $l.DismOnarim = New-PencereIsi 'Onarim' 'DISM onarımı' 'Bozuk Windows bileşenlerini internetten indirip onarır (10-30 dk)' -Grup $g -Onay 'DISM onarımı 10-30 dakika sürebilir ve yarıda durdurulamaz. Başlatılsın mı?' -Is {
        Invoke-OnlemNoktasi 'DISM onarımı öncesi'
        Invoke-Harici -Dosya (Join-Path $script:Sys32 'dism.exe') -Arguman '/Online /Cleanup-Image /RestoreHealth' -Aciklama 'DISM onarımı (10-30 dk sürebilir)'
        Write-Sonuc 'DISM onarımı'
    }
    $l.Sfc = New-PencereIsi 'Onarim' 'SFC taraması' 'Korumalı sistem dosyalarını kontrol eder, bozuk olanları düzeltir' -Grup $g -Is {
        Invoke-OnlemNoktasi 'SFC taraması öncesi'
        Invoke-Harici -Dosya (Join-Path $script:Sys32 'sfc.exe') -Arguman '/scannow' -Aciklama 'SFC taraması'
        Write-Sonuc 'SFC taraması'
    }
    $l.DiskOpt = New-PencereIsi 'Onarim' 'Disk optimizasyonu' 'SSD''de TRIM, HDD''de birleştirme yaparak diski hızlandırır' { $s = Read-Surucu; if ($s) { Invoke-DiskOptimizasyonu -Surucu $s } } -Grup 'Disk'
    $l.DiskDenetim = New-PencereIsi 'Onarim' 'Disk hata denetimi' 'Dosya sistemindeki hataları bulur, gerekirse onarır' { Invoke-DiskHataDenetimi } -Grup 'Disk'
    $l.StoreOnar = New-PencereIsi 'Onarim' 'Microsoft Store''u onar' 'Store açılmıyor veya indirme yapmıyorsa önbelleğini sıfırlar' { Invoke-StoreOnarimi } -Grup 'Uygulamalar'
    $g = 'Sorun giderme'
    $l.YaziciKuyrugu = New-PencereIsi 'Onarim' 'Yazıcı kuyruğunu temizle' 'Takılan yazdırma işlerini siler, yazdırma hizmetini yeniden başlatır' { Clear-YaziciKuyrugu } -Grup $g -Dugme 'Temizle' -Onay 'Bekleyen tüm yazdırma işleri silinecek ve yazdırılmayacak. Devam edilsin mi?'
    $l.SimgeOnar = New-PencereIsi 'Onarim' 'Simge onarımı' 'Bozuk veya boş görünen simgeler için simge önbelleğini yeniler' { Repair-Simgeler } -Grup $g -Dugme 'Onar' -Onay 'Açık klasör pencereleri kapanacak ve görev çubuğu bir an kaybolacak. Devam edilsin mi?'

    # ---- Uygulamalar
    $l.Yukleyici = New-PencereIsi 'Uygulamalar' 'Uygulama Yükleyici' 'Programları listeden seçip kurar, günceller, kaldırır' { Show-UygulamaYukleyici } -Dugme 'Aç' -Dogrudan

    # ---- Ağ
    $g = 'Bilgi ve teşhis'
    $l.AgBilgi = New-PencereIsi 'Ag' 'Ağ bilgileri' 'IP, MAC, ağ geçidi ve DNS adreslerinizi gösterir' { Show-AgBilgisi } -Grup $g
    $l.IpAyrinti = New-PencereIsi 'Ag' 'Ayrıntılı IP bilgisi' 'Tüm ağ kartlarının ayrıntılarını gösterir (ipconfig /all)' { Invoke-Harici -Dosya 'ipconfig.exe' -Arguman '/all' -Aciklama 'IP yapılandırması' } -Grup $g
    $l.InternetTest = New-PencereIsi 'Ag' 'İnternet bağlantı testi' 'Modem, internet ve DNS''i test edip sorunu söyler' { Test-InternetBaglantisi } -Grup $g -Renk 'BtnYesil'
    $g = 'Onarım'
    $l.SorunGiderici = New-PencereIsi 'Ag' 'İnternet sorun giderici' 'DNS, IP ve Winsock''u sıfırlayarak bağlantı sorunlarını giderir' { Invoke-InternetSorunGiderici } -Grup $g
    $l.DnsTemizle = New-PencereIsi 'Ag' 'DNS önbelleğini temizle' 'Siteler açılmıyor veya yavaş açılıyorsa işe yarar' -Grup $g -Is {
        Invoke-Harici -Dosya 'ipconfig.exe' -Arguman '/flushdns' -Aciklama 'DNS önbelleği temizleniyor'
        Write-Sonuc 'DNS önbelleği temizliği'
    }
    $l.IpYenile = New-PencereIsi 'Ag' 'IP adresini yenile' 'Modemden yeni bir IP adresi alır' -Grup $g -Onay 'Bağlantı birkaç saniye kesilecek. Devam edilsin mi?' -Is {
        Invoke-Harici -Dosya 'ipconfig.exe' -Arguman '/release' -Aciklama 'IP adresi bırakılıyor'
        Invoke-Harici -Dosya 'ipconfig.exe' -Arguman '/renew' -Aciklama 'IP adresi yenileniyor'
        Write-Sonuc 'IP yenileme'
    }
    $g = 'Ayarlar'
    $l.StatikIp = New-PencereIsi 'Ag' 'Statik IP ayarla' 'Bilgisayara elle sabit bir IP adresi verir' { Set-StatikIP } -Grup $g
    $l.OtomatikIp = New-PencereIsi 'Ag' 'Otomatik IP''ye dön' 'IP ve DNS ayarlarını yeniden modemden otomatik almaya döner' { Set-OtomatikIP } -Grup $g
    $l.DnsDegistir = New-PencereIsi 'Ag' 'DNS sunucusunu değiştir' 'Google, Cloudflare ya da kendi DNS adresinizi seçersiniz' { Set-DNSSunucusu } -Grup $g
    $l.Ping = New-PencereIsi 'Ag' 'Ping at' 'Bir adrese ulaşılıp ulaşılamadığını ve gecikmeyi ölçer' { Invoke-Ping } -Grup 'Araçlar'
    $l.Baglantilar = New-PencereIsi 'Ag' 'Aktif bağlantılar' 'Hangi programın internette nereye bağlı olduğunu gösterir' { Show-AktifBaglantilar } -Grup 'Araçlar'

    # ---- Güncellemeler
    $l.WinGuncelle = New-PencereIsi 'Guncellemeler' 'Windows güncellemeleri' 'Bekleyen güncellemeleri bulur ve yükler' { Invoke-WindowsGuncelleme } -Renk 'BtnYesil'
    $g = 'Uygulamalar (winget)'
    $l.WingetHepsi = New-PencereIsi 'Guncellemeler' 'Tüm uygulamaları güncelle' 'Yüklü programların hepsini son sürüme günceller' { Update-WingetUygulamalari } -Grup $g -Onay 'Yüklü tüm programlar güncellenecek. Başlatılsın mı?'
    $l.WingetListe = New-PencereIsi 'Guncellemeler' 'Güncellenebilir uygulamalar' 'Hangi programların yeni sürümü olduğunu listeler' -Grup $g -Is {
        if (Test-Winget) { Invoke-Harici -Dosya 'winget.exe' -Arguman 'upgrade --accept-source-agreements' -Aciklama 'Güncellenebilir uygulamalar' }
    }
    $l.UygulamaAra = New-PencereIsi 'Guncellemeler' 'Uygulama ara ve yükle' 'Uygulama Yükleyici penceresini açar' { Show-UygulamaYukleyici } -Grup $g -Dugme 'Aç' -Dogrudan
    $l.YukluMu = New-PencereIsi 'Guncellemeler' 'Uygulama yüklü mü?' 'Bir programın kurulu olup olmadığına bakar' { Find-YukluUygulama } -Grup $g
    $g = 'Sürücüler ve hizmetler'
    $l.Suruculer = New-PencereIsi 'Guncellemeler' 'Sürücüleri listele' 'Eski sürücüleri gösterir, güncelleme sayfasını açar' { Show-Suruculer } -Grup $g
    $l.UpdateSifirla = New-PencereIsi 'Guncellemeler' 'Update hizmetlerini sıfırla' 'Windows Update takıldığında veya hata verdiğinde işe yarar' { Restart-GuncellemeServisleri } -Grup $g

    $l.GuncellemeKaldir = New-PencereIsi 'Guncellemeler' 'Güncelleme kaldır' 'Sorun çıkaran son Windows güncellemesini geri alır' { Remove-Guncelleme } -Grup $g

    # ---- Güvenlik
    $g = 'Windows Defender'
    $l.HizliTarama = New-PencereIsi 'Guvenlik' 'Hızlı tarama' 'Sık kullanılan yerleri birkaç dakikada tarar' { Start-DefenderTaramasi -Tur QuickScan } -Grup $g -Renk 'BtnYesil'
    $l.TamTarama = New-PencereIsi 'Guvenlik' 'Tam tarama' 'Tüm diski tarar, bir saatten uzun sürebilir' { Start-DefenderTaramasi -Tur FullScan } -Grup $g -Onay 'Tam tarama bir saatten uzun sürebilir. İsterseniz Durdur düğmesiyle kesebilirsiniz. Başlatılsın mı?'
    $l.TanimGuncelle = New-PencereIsi 'Guvenlik' 'Virüs tanımlarını güncelle' 'Defender''ın yeni virüsleri tanıyabilmesi için günceller' -Grup $g -Is {
        if (Test-Defender) {
            Write-Adim 'Virüs tanımları güncelleniyor'
            try { Update-MpSignature -ErrorAction Stop; Write-Basari 'Virüs tanımları güncellendi.' }
            catch { Write-Hata "Güncellenemedi: $($_.Exception.Message)" }
        }
    }
    $g = 'Durum ve kontrol'
    $l.GuvenlikDurum = New-PencereIsi 'Guvenlik' 'Güvenlik durumu' 'Antivirüs ve güvenlik duvarı açık mı gösterir' { Show-GuvenlikDurumu } -Grup $g
    $l.AcikPortlar = New-PencereIsi 'Guvenlik' 'Açık portlar' 'Dışarıdan bağlantı bekleyen programları listeler' { Show-AcikPortlar } -Grup $g
    $l.WinGuvenlik = New-PencereIsi 'Guvenlik' 'Windows Güvenliği''ni aç' 'Windows''un güvenlik merkezini açar' { Open-Hedef -Dosya 'windowsdefender:' } -Grup $g -Dugme 'Aç' -Renk 'BtnGri' -Dogrudan

    $l.CevrimdisiTarama = New-PencereIsi 'Guvenlik' 'Çevrimdışı virüs taraması' 'Windows açılmadan tarar; inatçı virüsler için (yeniden başlatır)' { Start-CevrimdisiTarama } -Grup 'Açılışta tarama' -Dugme 'Başlat' -Renk 'BtnKirmizi' -Uyari 'Bilgisayar HEMEN yeniden başlayacak ve tarama yaklaşık 15 dakika sürecek. Açık belgelerinizi kaydedin.' -Onay 'Yeniden başlatılıp taransın mı?'

    # ---- Tanılama
    $g = 'Sağlık kontrolleri'
    $l.DestekDurum = New-PencereIsi 'Tanilama' 'Windows destek durumu' 'Windows sürümünüz hâlâ güvenlik güncellemesi alıyor mu?' { Show-WindowsDestekDurumu } -Grup $g
    $l.SorunluAygit = New-PencereIsi 'Tanilama' 'Sorunlu aygıtlar' 'Hata veren aygıtları ve ne yapılacağını gösterir' { Show-SorunluAygitlar } -Grup $g
    $l.DiskSaglik = New-PencereIsi 'Tanilama' 'Disk sağlığı (SMART)' 'Diskin sağlığını, sıcaklığını ve kalan ömrünü gösterir' { Show-DiskSagligi } -Grup $g -Renk 'BtnYesil'
    $l.Cokme = New-PencereIsi 'Tanilama' 'Çökme geçmişi' 'Son 30 günün mavi ekran, kapanma ve uygulama çökmeleri' { Show-CokmeGecmisi } -Grup $g
    $l.MaviEkran = New-PencereIsi 'Tanilama' 'Mavi ekran analizi' 'Her mavi ekranın nedenini açıklar ve şüpheli sürücüyü arar' { Show-MaviEkranAnalizi } -Grup $g -Dugme 'İncele'
    $l.Pil = New-PencereIsi 'Tanilama' 'Pil durumu' 'Dizüstü pilinin ne kadar yıprandığını gösterir, rapor oluşturur' { Show-PilRaporu } -Grup $g
    $l.Ram = New-PencereIsi 'Tanilama' 'Bellek (RAM) testi' 'RAM hatalarını bulur; yeniden başlatma gerekir (10-20 dk)' { Show-BellekTesti } -Grup 'Testler'
    $l.Lisans = New-PencereIsi 'Tanilama' 'Windows lisans durumu' 'Windows etkinleştirilmiş mi ve lisans türü nedir?' { Show-LisansDurumu } -Grup 'Testler'
    $l.Rapor = New-PencereIsi 'Tanilama' 'Sistem raporu oluştur' 'Tüm bilgileri tek bir HTML sayfasına döküp masaüstüne kaydeder' { New-SistemRaporu } -Grup 'Rapor'

    $l.Zamanlama = New-PencereIsi 'Tanilama' 'Zamanlanmış bakım' 'Temizlik, virüs taraması ve sağlık kontrolünü seçtiğiniz zamanda kendiliğinden yapar' { Show-ZamanlamaPenceresi } -Grup 'Zamanlama' -Dugme 'Ayarla' -Dogrudan

    # ---- Sistem araçları
    $g = 'Bilgi'
    $l.SistemBilgi = New-PencereIsi 'Araclar' 'Sistem bilgisi' 'Windows sürümü, işlemci, RAM, ekran kartı ve açık kalma süresi' { Show-SistemBilgisi } -Grup $g
    $l.DiskAlani = New-PencereIsi 'Araclar' 'Disk alanı' 'Tüm disklerin doluluk durumunu gösterir' { Show-DiskAlani } -Grup $g
    $g = 'Ayarlar ve araçlar'
    $l.GucPlani = New-PencereIsi 'Araclar' 'Güç planı' 'Yüksek performans, dengeli veya güç tasarrufu modunu seçer' { Show-GucPlaniMenusu } -Grup $g
    $l.Gezgin = New-PencereIsi 'Araclar' 'Explorer''ı yeniden başlat' 'Görev çubuğu, Başlat menüsü veya masaüstü donduğunda işe yarar' { Restart-Gezgin } -Grup $g
    $l.Saat = New-PencereIsi 'Araclar' 'Saati eşitle' 'Bilgisayar saatini internetteki zaman sunucusuyla düzeltir' { Sync-Saat } -Grup $g
    $l.Servis = New-PencereIsi 'Araclar' 'Servis yönetimi' 'Bir Windows servisini başlatır, durdurur veya yeniden başlatır' { Show-ServisYonetimi } -Grup $g
    $l.Baslangic = New-PencereIsi 'Araclar' 'Başlangıç programları' 'Açılışta çalışan programları açıp kapatırsınız' { Show-BaslangicProgramlari } -Grup $g -Renk 'BtnYesil'
    $g = 'Yedekleme ve geri yükleme'
    $l.NoktaAl = New-PencereIsi 'Araclar' 'Geri yükleme noktası al' 'Sistemin şu anki halini kaydeder, sorun olursa geri dönülür' { [void](New-GeriYuklemeNoktasi) } -Grup $g
    $l.Noktalar = New-PencereIsi 'Araclar' 'Geri yükleme noktaları' 'Kayıtlı noktaları listeler, bilgisayarı geri döndürür' { Show-GeriYuklemeNoktalari } -Grup $g
    $l.YedekAl = New-PencereIsi 'Araclar' 'Yedek al' 'Seçtiğiniz klasörlerdeki yeni ve değişen dosyaları yedek diskine kopyalar' { Start-KayitliYedek } -Grup $g -Dugme 'Yedekle' -Renk 'BtnYesil'
    $l.YedekAyar = New-PencereIsi 'Araclar' 'Yedekleme ayarları' 'Hangi klasörlerin nereye yedekleneceğini seçersiniz' { Show-YedeklemePenceresi } -Grup $g -Dugme 'Ayarla' -Dogrudan
    $l.SurucuYedek = New-PencereIsi 'Araclar' 'Sürücüleri yedekle' 'Tüm sürücüleri masaüstündeki bir klasöre kopyalar' { Backup-Suruculer } -Grup $g
    $l.SurucuYukle = New-PencereIsi 'Araclar' 'Yedekten sürücü yükle' 'Format sonrası yedeklenen sürücüleri tek seferde kurar' { Restore-Suruculer } -Grup $g

    # Yalnızca okuyan ya da yarıda kesilmesi sisteme zarar vermeyen işler durdurulabilir.
    # Onarım, kurulum, güncelleme ve ağ ayarı işleri bilerek bu listede yok.
    foreach ($ad in 'HizliBakim', 'GenelBakim', 'Saglik', 'TemizlikTaramasi', 'BuyukDosya', 'Gecici', 'GeriDonusum', 'EskiLog', 'Tarayici', 'Hepsi',
        'DiskTemizleme', 'DismKontrol', 'DismTarama', 'AgBilgi', 'IpAyrinti', 'InternetTest', 'Ping', 'Baglantilar', 'WingetListe',
        'HizliTarama', 'TamTarama', 'GuvenlikDurum', 'AcikPortlar', 'DestekDurum', 'DiskSaglik', 'Cokme', 'MaviEkran', 'Lisans', 'Rapor', 'SistemBilgi', 'DiskAlani', 'YedekAl') {
        $l[$ad].Durdurulabilir = $true
    }

    # ---- Hızlı erişim
    $i = 0
    foreach ($k in $script:Kisayollar) {
        $i++
        $kayit = New-PencereIsi 'HizliErisim' $k.Ad $k.Aciklama { param($x) Open-Hedef -Dosya $x.Kisayol.Dosya -Arguman $x.Kisayol.Arg } -Grup $k.Grup -Dugme 'Aç' -Renk 'BtnGri' -Dogrudan
        $kayit.Kisayol = $k
        $l["Kisayol$i"] = $kayit
    }
    return $l
}
