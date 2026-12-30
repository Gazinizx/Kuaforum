# Kuaförüm

Kadın kuaförleri için premium salon keşif, randevu ve sosyal paylaşım uygulaması.

## Sürüm 1.2

Müşteri, çalışan, işletme ve yönetici ekranları aynı renk, metin, form ve pencere stillerini kullanır. Bodoni Moda ve Manrope yazı tipleri OFL lisanslarıyla birlikte uygulamaya dahildir. Salon arama ve paylaşım ekranlarındaki kapaklar uygulama için üretildi. Salon portfolyoları kendi gönderilerini gösterir.

Yapay test verileriyle 320 ve 390 piksel genişlikte ekranları denetlemek ve PNG görüntülerini `build/` dizinine kaydetmek için aşağıdaki komutu çalıştırın.

```bash
flutter test --dart-define=CAPTURE=true test/design_test.dart
```

## Sürüm 1.1

- Salon sayfasında sohbet simgesiyle işletmeye ulaşılabilir. Sohbetler gün ve saat bilgisiyle listelenir. Mesajlar ekranı açıkken yeni mesajlar listeyi yeniler.
- Bildirim zili okunmamış kayıt sayısını gösterir. Bildirimler toplu olarak okundu işaretlenebilir.
- İşletme birden çok günün çalışma saatlerini birlikte belirleyebilir. Çalışan tam gün izin isteyebilir.
- Test paketi ve mağaza paketi farklı anahtarlarla imzalanır. Mağaza imzası yalnızca Android APK and AAB iş akışında kullanılır.

## Salon ve randevu dalı

Bu dal mevcut e-posta ile giriş, kayıt, oturum kodunu korur. İstemci, aşağıdaki veritabanı güncellemelerini gerektirir. Yalnızca uygulamayı güncellemek yeterli değildir.

- Müşteri salonları ada, adrese, hizmete ve bütçeye göre süzer. Şu anda açık olanları seçebilir, eşleşen hizmetlerin fiyatına göre sıralayabilir ve favorilerine salon ekleyebilir. Keşfet paylaşımından ilgili salona ve varsa çalışana geçer. Salon ekranında son 12 çalışmayı inceleyebilir.
- Keşfet ve Takip ekranları gönderileri 12’şer yükler. Arama, fotoğraf ve video filtreleri yüklenmiş gönderilerde çalışır. Daha eski gönderiler için **Daha fazla göster** seçilir.
- Müşteri hizmet, uzman, gün ve saat seçer. Randevulara üst çubuktaki takvimden ulaşır. Günlük veya haftalık görünümde tarih seçebilir. Fiyatı ve hizmet adı kaydedilen yeni randevularda tarihi değiştirmek yeniden salon onayı gerektirir. Tamamlanan hizmete bir kez puan ve yorum verilebilir.
- İşletme sahibi profilinden başvuru yapar. Yönetici başvuruyu onayladığında işletme sahibi çalışma saatlerini ve hizmetleri tanımlar. İşletme sahibi de uzman olarak listelenir. Her hizmeti tüm ekip veya yalnızca seçilen uzmanlar için açabilir.
- İşletme sahibi **Profil → Raporlar ve müşteriler** bölümünde tarih aralığına ve salona göre tamamlanan işlemleri, iptalleri, gelmeyen müşterileri ve uzmanların işlem sayılarını inceleyebilir. Müşteri adına göre randevu geçmişi aranabilir.
- İşletme sahibinin ürettiği tek kullanımlık davet kodu 7 gün geçerlidir. Çalışan müşteri profilinden daveti kabul eder. Ekipten çıkarma açık randevuları ve kullanılmamış davetleri kontrol eder.
- Takvim, izin ve müsaitlik saatleri Türkiye saatine göredir. İleriye dönük 90 gün, salonun randevu aralığı ve hizmetin tam süresi esas alınır. Fiyat veya süre değişmişse müşteri yeniden seçim yapar.
- Yeni talep ve durum değişiklikleri ilgili kişilerin uygulama içi bildirimlerine düşer. Cihaz bildirimi gönderilmez. İşletme özetindeki hizmet bedelleri ödeme kaydı sayılmaz.
- Yönetici kullanıcı dizinini inceleyebilir, işletme başvurularını ve şikâyetleri karara bağlayabilir. Keşfet anahtarı mevcut veritabanı izinlerinin gösterdiği içerikleri uygulama akışından ayrıca süzer. Bu anahtar kapalı bir veritabanı iznini açmaz.

## Veritabanı ve doğrulama

Önce mevcut Supabase projesinin izole bir test kopyasında doğrulayın. Bu depo üretim şemasının tamamını içermiyor. Mevcut profiles, employees, businesses, feed_posts ve mesajlaşma tabloları ile depolama ve rol politikaları gereklidir. Özellikle profiles.account_type değerlerini, çalışan ve salon ekleme için zorunlu sütunları, işletme durumlarını ve mevcut görünürlük politikalarını karşılaştırın. Geçici kapatma için önceki set_business_temporarily_closed fonksiyonu gerekir.

1. Mevcut randevu, hizmet, çalışma saatleri, bildirim ve sohbet tablolarını kullanan üç 20261230 güncellemesini sırasıyla henüz güncellenmemiş test kopyasında uygulayın. supabase/tests/legacy yalnızca eski testlere aittir. private şemasını API üzerinden erişime açmayın.
2. Dört ayrı test hesabıyla başvuru, onay, çalışma saatleri, hizmet, ekip daveti ve müşteri rezervasyonu akışını deneyin. İki ayrı oturumdan aynı saati talep ederek tek randevu oluştuğunu ve yalnızca ilgili hesapların takvimde görebildiğini doğrulayın.
3. Saat değişikliği, iptal, yeniden rezervasyon, izin, tamamlanma ve yorum adımlarını doğrulayın. Uygulama sürümünden önce veritabanı değişiklikleri hazır olmalıdır.

supabase/tests altındaki fixture dosyaları yalnızca boş ve geçici bir PostgreSQL veritabanı içindir. Üretim veya test projesine kurulmaz. Yerel SQL testleri için boş bir PostgreSQL üzerinde Bash ile çalıştırın.

```bash
for f in supabase/tests/{booking,operations}_fixture.sql supabase/tests/live/{fixture,inbox_fixture}.sql supabase/migrations/20261230*.sql supabase/tests/live/{booking,inbox}.sql; do
  psql -X -v ON_ERROR_STOP=1 -f "$f" || exit 1
done
```

Salon checks iş akışı izole PostgreSQL testlerini ve Android için test imzalı release derlemesini çalıştırır. Dağıtım veya canlı veritabanına bağlantı yapmaz.

## Android test derlemesi

GitHub Actions, her `main` güncellemesinde Android platform dosyalarını oluşturur; bağımlılıkları indirir, analiz ve testleri çalıştırır ve başarılı olursa release APK ile AAB paketlerini `kuaforum-android-release` adlı artifact olarak yükler. Release imzalama için depo Actions secrets alanında `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` ve `ANDROID_KEY_PASSWORD` tanımlı olmalıdır.

Yerel derleme komutları:

```bash
flutter create . --platforms=android --org com.gazinizx --no-pub
bash tool/android/prepare.sh
flutter pub get
flutter analyze
flutter test
flutter build apk --release
flutter build appbundle --release
```

## Android izinleri ve Google Play paketi

- Uygulamanın kullandığı izinler ve gerekçeleri için [`IZINLER.md`](IZINLER.md) dosyasına bakın.
- Android release iş akışı hem APK (cihaz testi) hem AAB (Google Play yüklemesi) üretir.
- GitHub Actions çalıştırma sayfasındaki `kuaforum-android-release` artifact'inden iki paket de indirilebilir.
