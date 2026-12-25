# WinDeck · Kullanım Kılavuzu

Bir **İskambil Studio** uygulamasıdır.

WinDeck, bilgisayarınıza uygulama kurmanızı, güncellemenizi ve kaldırmanızı tek pencereden sağlar. İndirme ve kurulum işini Windows'un kendi aracı olan **winget** yapar.

## Gerekenler

- Windows 10 ya da Windows 11
- İnternet bağlantısı
- winget (çoğu bilgisayarda hazır gelir). Yoksa Microsoft Store'dan **App Installer** (Uygulama Yükleyicisi) uygulamasını kurun.

## Açma

1. İndirdiğiniz dosya ZIP ise, açmadan önce ZIP'e sağ tıklayın → **Özellikler** → altta **Engellemeyi kaldır** kutusu varsa işaretleyin → **Tamam**.
2. ZIP'i bir klasöre çıkarın.
3. **WinDeck.bat** dosyasına çift tıklayın.

Windows güvenlik uyarısı gösterirse, dosyayı güvendiğiniz bir yerden indirdiğinize emin olun; sonra **Çalıştır** (ya da **Ek bilgi → Yine de çalıştır**) seçin.

Programın iki ekranı vardır: **Kolay mod** (herkes için) ve **Uzman mod** (IT personeli için). Sağ üstteki **Uzman mod** ve sol alttaki **Kolay moda geç** düğmeleriyle geçiş yapılır.

Bu kılavuzu program içinde sağ üstteki **? Yardım** düğmesiyle (ya da **F1** tuşuyla) açabilirsiniz.

## Kolay mod

### Uygulama kurma

1. Üstten bir bölüm seçin (Önerilen, İnternet, Ofis, Medya, Oyun, Güvenlik, Tümü) ya da arama kutusuna adını yazın.
2. Uygulamanın kartındaki **Kur** düğmesine basın.

- Aradığınız yoksa adını yazıp **Daha fazla bul** düğmesine basın.
- **✓ Kurulu** yazan uygulama zaten bilgisayarınızdadır.
- Karta (düğmenin dışına) tıklarsanız sağda ayrıntılar açılır.
- Windows izin penceresi açarsa **Evet** deyin.
- **Durdur** sıradaki uygulamaları başlatmaz. **Hemen Durdur** süren kurulumu yarıda keser; uygulama yarım kalabilir.

### Güncelleme

**Bilgisayarımı güncelle** düğmesi güncellemesi olan her şeyi günceller. Tek tek güncellemek için **Güncellemeler** bölümünü açın.

### Kaldırma

**Kurulu** bölümünü açın, kartta **Kaldır** düğmesine basın. Güncellemesi olan uygulamada karta tıklayıp sağdaki **Kaldır** düğmesini kullanın.

### Yeni bilgisayar

**Yeni bilgisayar sihirbazı**, ne için kullanacağınızı sorar (Oyun, Ofis ve okul, Yazılım, Tasarım ve video) ve uygulama önerir. İstemediklerinizin işaretini kaldırıp **Kur** deyin.

## Uzman mod (IT)

Uygulamalar tablo halinde görünür: paket kimliği, kurulu sürüm, yeni sürüm, kaynak ve durum.

- Uygulamaları işaretleyip **Seçilenleri Kur / Güncelle** ya da **Kaldır** düğmesine basın.
- **Sağ tık:** ayrıntılar, favori, sürümde sabitleme, belirli sürümü kurma, önceki sürüme dönme.
- **Seçim** düğmesi (altta, Temizle'nin yanında): USB kurulum paketi (internetsiz bilgisayar için), komutları kopyala, seçimi dosyaya ya da paket olarak kaydet, dosyadan seç.
- **Araçlar** menüsü (sağ üstte): envanter raporu, uygulama listesini dışa aktarma, sabitlenenler, önyüklü Windows uygulamalarını kaldırma.
- **Araçlar > Ayarlar:** haftalık otomatik güncelleme, geri yükleme noktası, Türkçe sürüm tercihi, paketlerinizi silme ve gelişmiş araçlar.
- **Günlük** çalışan winget komutlarını da gösterir.

## İki modda da

| Ne | Nerede |
|---|---|
| İş bitince bilgisayarı kapatma ya da uyutma | Sağ alttaki **İş bitince** |
| Koyu / Açık tema | Sağ üstteki **◐ Tema** düğmesine tıklayın. Tema hemen değişir; kurulum sürerken de kullanabilirsiniz. |

## Sorun olursa

- **Program açılmıyorsa** **WinDeck.bat** ile açın; hata olursa siyah pencerede kırmızı yazıyla görünür. O yazının fotoğrafını çekin.
- **Bir uygulama kurulmuyorsa** **Uzman mod**a geçin; nedeni alttaki **Günlük** bölümünde yazar.
- **"winget bulunamadı" uyarısı** çıkarsa Microsoft Store'dan **App Installer** uygulamasını kurun ya da güncelleyin.

## Kaldırmak isterseniz

WinDeck kurulum gerektirmez. Haftalık otomatik güncellemeyi açtıysanız önce kapatın, sonra program klasörünü silin. Ayarlarınız `%LOCALAPPDATA%\WingetYukleyici` klasöründedir; onu da silebilirsiniz.
