# Android izinleri ve gerekçeleri

Bu belge, Kuaförüm uygulamasının mevcut kaynak kodunda kullanılan özelliklere göre Android izin politikasını açıklar.

## İzin listesi

| İzin | Durum | Neden |
|---|---|---|
| `android.permission.INTERNET` | Gerekli | Supabase Auth ile oturum açma/kayıt, profil ve akış verilerini okuma-yazma, fotoğraf/video yükleme ve çevrimiçi içerikleri görüntüleme için ağ erişimi gerekir. |

## Bilerek istenmeyen izinler

Mevcut uygulama akışında aşağıdaki Android izinleri gerekmiyor ve manifest'e eklenmemelidir:

- **Kamera:** Uygulama şu an kamerayı doğrudan açmıyor; fotoğraf/video seçimi sistem galerisinden yapılıyor.
- **Mikrofon:** Video kaydı yapılmıyor. Video yalnızca galeriden seçiliyor ve oynatılıyor.
- **Fotoğraflar / videolar / depolama:** `image_picker` sistem medya seçicisini kullanır. Kullanıcı yalnızca seçtiği dosyayı uygulamaya verir; tüm galeriye erişim izni istenmez.
- **Konum:** Yakındaki salonları bulma veya konum takibi mevcut kod akışında kullanılmıyor.
- **Kişiler / telefon / SMS:** Bu verilere erişen bir özellik yok.
- **Bildirimler:** Mevcut bağımlılıklarda push bildirim altyapısı bulunmuyor; Android 13+ bildirim izni istenmemelidir.

## Güvenlik notları

- İnternet izni çalışma zamanı izni değildir; kullanıcıdan açılır pencereyle onay istenmez.
- Supabase istemcisinde kullanılan publishable/anon anahtar istemci uygulamasında bulunabilir. Bu anahtar tek başına yönetici yetkisi vermez; veritabanı tabloları ve Storage için doğru Row Level Security (RLS) politikaları zorunludur.
- Supabase `service_role` anahtarı, veritabanı parolası veya özel sunucu anahtarı mobil uygulamaya ya da Git deposuna eklenmemelidir.
- Yeni bir özellik kamera, konum, mikrofon veya bildirim gerektirirse izin, ilgili özellik gerçekten eklendiğinde ve kullanım amacı kullanıcıya açıklanarak eklenmelidir.

## Derleme

GitHub Actions iş akışı Android platform klasörünü Flutter ile üretir, yalnızca `INTERNET` iznini garanti eder ve release APK ile Google Play AAB paketlerini oluşturur.