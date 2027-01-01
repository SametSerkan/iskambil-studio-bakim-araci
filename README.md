# İskambil Studio Bakım Aracı

Windows bakımı, onarımı ve tanılaması için tek pencereli, Türkçe bir araç. PowerShell ile yazılmıştır.

**Sürüm 1.3**

![Ana sayfa](docs/anasayfa.png)

## Ekran görüntüleri

| Temizlik | Tanılama |
|---|---|
| ![Temizlik sayfası](docs/temizlik.png) | ![Tanılama sayfası](docs/tanilama.png) |

**Uygulama Yükleyici (WinDeck)**

![WinDeck](docs/windeck.png)

*Görüntülerdeki program listesi ve günlük satırları örnektir.*

## Önemli uyarı

- Araç **yönetici yetkisiyle** çalışır; dosya siler, sistem ayarı değiştirir ve bazı işlemlerde bilgisayarı yeniden başlatır.
- Şu ana kadar yalnızca **bir Windows 11 bilgisayarda** denendi.
- **Kendi sorumluluğunuzda kullanın.** Onay sorularını okuyun, önemli dosyalarınızı önceden yedekleyin.

## Gereksinimler

- Windows 10 veya 11
- Windows PowerShell 5.1 (Windows ile gelir)
- Uygulama yükleme ve güncelleme için `winget`

## Kurulum

1. Bu sayfanın sağındaki **Releases** bölümünden `IskambilBakim-Setup.exe` dosyasını indirin.
2. Çift tıklayın, yönetici onayını verin ve kurulumu tamamlayın.
3. Masaüstündeki ya da Başlat menüsündeki kısayoldan açın.

Kurulum dosyası imzasız olduğu için Windows **"Windows kişisel bilgisayarınızı korudu"** uyarısı gösterebilir: **Ek bilgi > Yine de çalıştır**. Ne çalıştırdığınızdan emin olmak isterseniz kodu önce inceleyin.

**Kaynak koddan kurmak isterseniz:** **Code > Download ZIP** ile indirin, klasöre çıkarın ve `Kur.bat` dosyasını çalıştırın. Kurmadan denemek için `Baslat.bat`.

- **Güncellemek için:** yeni sürüm çıkınca ana sayfada **Güncelle** düğmesi görünür (1.1 ve sonrası). Araç bunun için açılışta GitHub'daki son sürüme bakar, başka bilgi göndermez. Güncelle düğmesi olmayan eski bir sürüm (1.0) kullanıyorsanız son Setup dosyasını bir kez elle kurun.
- **Kaldırmak için:** Ayarlar > Uygulamalar > Yüklü uygulamalar. Yedeklerinize dokunulmaz.

## Özellikler

| Bölüm | Neler yapar |
|---|---|
| Ana sayfa | İşlemci ve RAM kullanımı, en çok yük bindiren programlar, hızlı bakım, genel bakım, sağlık kontrolü |
| Temizlik | Geçici dosyalar, Geri Dönüşüm Kutusu, güncelleme ve tarayıcı önbelleği, büyük dosya bulma |
| Onarım | DISM ve SFC, disk denetimi, Store, yazıcı kuyruğu ve simge onarımı |
| Uygulamalar | **WinDeck**: listeden program kurma, güncelleme, kaldırma ([kullanım](WinDeck/KULLANIM.md)) |
| Ağ | Ağ bilgileri, bağlantı testi, DNS ve IP ayarları |
| Güncellemeler | Windows ve uygulama güncellemeleri, güncelleme kaldırma |
| Güvenlik | Defender taramaları, güvenlik durumu, açık portlar |
| Tanılama | Disk sağlığı, mavi ekran analizi, sorunlu aygıtlar, sistem raporu, zamanlanmış bakım |
| Sistem araçları | Yedekleme, geri yükleme noktaları, sürücü yedeği, başlangıç programları |
| Hızlı erişim | Sık kullanılan Windows ayar ekranlarına kısayollar |

Mavi ekran analizinde şüpheli sürücüyü bulmak için Microsoft'un **WinDbg** aracı gerekir. WinDbg ilk analizde Microsoft'un sunucusundan sembol dosyaları indirir.

## Geliştirme

- Özellikler `moduller` klasöründe ayrı dosyalardadır.
- `WinDeck` klasörü tek başına da çalışır (`WinDeck.bat`).
- `WinDeck\katalog.json` ile Uygulama Yükleyici listesine kendi programlarınızı ekleyebilirsiniz.

## Lisans

[MIT](LICENSE)

Hazırlayan: İskambil Studio
