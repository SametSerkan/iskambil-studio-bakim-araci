# Windows ayar ve araç kısayolları

$script:KisayolGruplari = @(
    @{ N = '1'; Ad = 'Dosyalar ve klasörler'; Aciklama = 'Belgeler, kullanıcı klasörü, Geri Dönüşüm Kutusu' }
    @{ N = '2'; Ad = 'Sistem araçları'; Aciklama = 'Görev Yöneticisi, Aygıt Yöneticisi, Hizmetler, Geri Yükleme...' }
    @{ N = '3'; Ad = 'Ağ ve güvenlik'; Aciklama = 'Ağ bağlantıları, Güvenlik Duvarı, Windows Güvenliği, hesaplar' }
    @{ N = '4'; Ad = 'Donanım ve görünüm'; Aciklama = 'Klavye, fare, ses, ekran, tema, yazıcılar, güç' }
    @{ N = '5'; Ad = 'Windows ayarları'; Aciklama = 'Dil, varsayılan uygulamalar, erişilebilirlik, depolama, Update' }
)

$script:Kisayollar = @(
    @{ Grup = 'Dosyalar ve klasörler'; Ad = 'Belgeler'; Dosya = 'explorer.exe'; Arg = 'shell:DocumentsLibrary'; Aciklama = 'Belgeler klasörünü açar' }
    @{ Grup = 'Dosyalar ve klasörler'; Ad = 'Kullanıcı klasörü'; Dosya = 'explorer.exe'; Arg = $env:USERPROFILE; Aciklama = 'Masaüstü, İndirilenler, Resimler gibi klasörlerin bulunduğu yer' }
    @{ Grup = 'Dosyalar ve klasörler'; Ad = 'Geri Dönüşüm Kutusu'; Dosya = 'explorer.exe'; Arg = 'shell:RecycleBinFolder'; Aciklama = 'Silinen dosyaları görür, geri yüklersiniz' }
    @{ Grup = 'Sistem araçları'; Ad = 'Görev Yöneticisi'; Dosya = 'taskmgr.exe'; Arg = ''; Aciklama = 'Çalışan programları görür, donanları kapatırsınız' }
    @{ Grup = 'Sistem araçları'; Ad = 'Başlangıç uygulamaları'; Dosya = 'ms-settings:startupapps'; Arg = ''; Aciklama = 'Bilgisayar açılırken çalışan programları açıp kapatırsınız' }
    @{ Grup = 'Sistem araçları'; Ad = 'Görev Zamanlayıcı'; Dosya = 'taskschd.msc'; Arg = ''; Aciklama = 'Belirli zamanda otomatik çalışan görevleri yönetir' }
    @{ Grup = 'Sistem araçları'; Ad = 'Aygıt Yöneticisi'; Dosya = 'devmgmt.msc'; Arg = ''; Aciklama = 'Donanımları ve sürücü sorunlarını gösterir' }
    @{ Grup = 'Sistem araçları'; Ad = 'Bilgisayar Yönetimi'; Dosya = 'compmgmt.msc'; Arg = ''; Aciklama = 'Diskler, kullanıcılar, olay kayıtları tek pencerede' }
    @{ Grup = 'Sistem araçları'; Ad = 'Hizmetler'; Dosya = 'services.msc'; Arg = ''; Aciklama = 'Tüm Windows servislerinin listesi' }
    @{ Grup = 'Sistem araçları'; Ad = 'Windows Araçları'; Dosya = 'control.exe'; Arg = 'admintools'; Aciklama = 'Windows''un yönetim araçlarının tamamı' }
    @{ Grup = 'Sistem araçları'; Ad = 'Komut İstemi (CMD)'; Dosya = 'cmd.exe'; Arg = ''; Aciklama = 'Yeni bir komut satırı penceresi açar' }
    @{ Grup = 'Sistem araçları'; Ad = 'DirectX Tanı Aracı'; Dosya = 'dxdiag.exe'; Arg = ''; Aciklama = 'İşlemci, ekran kartı, ses gibi donanım bilgilerini gösterir' }
    @{ Grup = 'Sistem araçları'; Ad = 'Sistem Geri Yükleme'; Dosya = 'rstrui.exe'; Arg = ''; Aciklama = 'Bilgisayarı daha önceki sorunsuz bir tarihe döndürür' }
    @{ Grup = 'Sistem araçları'; Ad = 'Sistem Özellikleri'; Dosya = 'control.exe'; Arg = 'sysdm.cpl'; Aciklama = 'Bilgisayar adı, uzak bağlantı, sistem koruması' }
    @{ Grup = 'Sistem araçları'; Ad = 'Performans / Animasyonlar'; Dosya = 'SystemPropertiesPerformance.exe'; Arg = ''; Aciklama = 'Animasyonları ve görsel efektleri kapatıp hızlandırırsınız' }
    @{ Grup = 'Ağ ve güvenlik'; Ad = 'Ağ ve Paylaşım Merkezi'; Dosya = 'control.exe'; Arg = '/name Microsoft.NetworkAndSharingCenter'; Aciklama = 'Bağlı ağları ve paylaşım ayarlarını gösterir' }
    @{ Grup = 'Ağ ve güvenlik'; Ad = 'Ağ bağlantıları'; Dosya = 'control.exe'; Arg = 'ncpa.cpl'; Aciklama = 'Ethernet ve Wi-Fi kartlarını açıp kapatırsınız' }
    @{ Grup = 'Ağ ve güvenlik'; Ad = 'İnternet Seçenekleri'; Dosya = 'control.exe'; Arg = 'inetcpl.cpl'; Aciklama = 'Proxy ve eski internet ayarları' }
    @{ Grup = 'Ağ ve güvenlik'; Ad = 'Güvenlik Duvarı'; Dosya = 'control.exe'; Arg = 'firewall.cpl'; Aciklama = 'Hangi programların internete çıkabileceğini yönetir' }
    @{ Grup = 'Ağ ve güvenlik'; Ad = 'Windows Güvenliği'; Dosya = 'windowsdefender:'; Arg = ''; Aciklama = 'Virüs koruması ve güvenlik merkezi' }
    @{ Grup = 'Ağ ve güvenlik'; Ad = 'BitLocker'; Dosya = 'control.exe'; Arg = '/name Microsoft.BitLockerDriveEncryption'; Aciklama = 'Disk şifrelemeyi açar veya yönetir' }
    @{ Grup = 'Ağ ve güvenlik'; Ad = 'Hesap ayarları'; Dosya = 'control.exe'; Arg = '/name Microsoft.UserAccounts'; Aciklama = 'Kullanıcı hesaplarını ve hesap türünü yönetir' }
    @{ Grup = 'Ağ ve güvenlik'; Ad = 'Oturum açma seçenekleri'; Dosya = 'ms-settings:signinoptions'; Arg = ''; Aciklama = 'PIN, parola ve Windows Hello ayarları' }
    @{ Grup = 'Donanım ve görünüm'; Ad = 'Klavye'; Dosya = 'control.exe'; Arg = '/name Microsoft.Keyboard'; Aciklama = 'Tuş tekrar hızı ve imleç ayarları' }
    @{ Grup = 'Donanım ve görünüm'; Ad = 'Fare'; Dosya = 'control.exe'; Arg = 'main.cpl'; Aciklama = 'İşaretçi hızı, tuşlar ve tekerlek ayarları' }
    @{ Grup = 'Donanım ve görünüm'; Ad = 'Ses'; Dosya = 'control.exe'; Arg = 'mmsys.cpl'; Aciklama = 'Hoparlör, mikrofon ve varsayılan ses aygıtı' }
    @{ Grup = 'Donanım ve görünüm'; Ad = 'Ekran ve çözünürlük'; Dosya = 'ms-settings:display'; Arg = ''; Aciklama = 'Çözünürlük, ölçek ve birden fazla ekran ayarları' }
    @{ Grup = 'Donanım ve görünüm'; Ad = 'Tema ve kişiselleştirme'; Dosya = 'ms-settings:personalization'; Arg = ''; Aciklama = 'Duvar kağıdı, renkler, karanlık mod' }
    @{ Grup = 'Donanım ve görünüm'; Ad = 'Ekran koruyucu'; Dosya = 'control.exe'; Arg = 'desk.cpl,,@screensaver'; Aciklama = 'Ekran koruyucu seçimi ve bekleme süresi' }
    @{ Grup = 'Donanım ve görünüm'; Ad = 'Yazıcılar ve tarayıcılar'; Dosya = 'control.exe'; Arg = 'printers'; Aciklama = 'Yazıcı ekler, kaldırır veya sorunlarını giderir' }
    @{ Grup = 'Donanım ve görünüm'; Ad = 'Güç seçenekleri'; Dosya = 'control.exe'; Arg = 'powercfg.cpl'; Aciklama = 'Güç planı ve uyku ayarları' }
    @{ Grup = 'Windows ayarları'; Ad = 'Dil ve bölge'; Dosya = 'control.exe'; Arg = 'intl.cpl'; Aciklama = 'Tarih, saat, sayı ve para birimi biçimi' }
    @{ Grup = 'Windows ayarları'; Ad = 'Varsayılan uygulamalar'; Dosya = 'ms-settings:defaultapps'; Arg = ''; Aciklama = 'Dosyaların hangi programla açılacağını seçersiniz' }
    @{ Grup = 'Windows ayarları'; Ad = 'Erişilebilirlik'; Dosya = 'ms-settings:easeofaccess'; Arg = ''; Aciklama = 'Büyüteç, yüksek karşıtlık, ekran okuyucu' }
    @{ Grup = 'Windows ayarları'; Ad = 'Depolama ayarları'; Dosya = 'ms-settings:storagesense'; Arg = ''; Aciklama = 'Disk kullanımı ve otomatik temizlik (Depolama Algısı)' }
    @{ Grup = 'Windows ayarları'; Ad = 'Windows Update ayarları'; Dosya = 'ms-settings:windowsupdate'; Arg = ''; Aciklama = 'Güncelleme geçmişi ve güncelleme seçenekleri' }
)
