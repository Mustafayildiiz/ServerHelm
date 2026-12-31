# ServerHelm mobil

Flutter uygulaması. Kurallar: [08 - Kodlama Standartları](../docs/08-kodlama-standartlari.md) · Tasarım: [MASTER](../design-system/serverhelm/MASTER.md), [BILESENLER](../design-system/serverhelm/BILESENLER.md)

## Komutlar
```sh
flutter pub get
flutter run                                                    # debug derleme, backend: http://10.0.2.2:8080
flutter run --dart-define=USE_FAKE_API=true                    # backend olmadan, örnek veriyle
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter test tool/motion.dart                                  # kayan seçimlerin kareleri, build/screenshots/hareket-*
flutter test tool/screenshots.dart                             # bileşen galerisi, build/screenshots/ altına PNG yazar
flutter test tool/screens.dart                                 # bitmiş ekranlar ve durumları, aynı klasöre
```

## Derleme ayarları
| Ayar | Nerede | Verilmezse |
|---|---|---|
| `API_BASE_URL` | `--dart-define`, yolsuz adres | debug: `http://10.0.2.2:8080`, diğer: `https://serverhelm.invalid` |
| `USE_FAKE_API` | `--dart-define` | `false` |
| `SUPPORT_EMAIL` | `--dart-define`, destek adresi | yok: "E-posta gönder" satırı görünmez |
| Firebase | `android/app/google-services.json` (git dışında) | push kapalı kalır, uygulama ve testler aynı çalışır |
| `serverhelm.linkHost` | `android/local.properties` (git dışında) | `serverhelm.invalid`; davet ve sıfırlama bağlantıları uygulamayı açmaz |

Düz HTTP yalnızca debug derlemede çalışır. Manifest bunu Dart soketlerinde uygulamadığı için `lib/core/config.dart` da denetler.

## Yapı
| Klasör | İçerik |
|---|---|
| `lib/models` | [11](../docs/11-api-sozlesmesi.md)'deki nesneler. Tanınmayan enum değeri `unknown` olur, tanınmayan izin kodu atlanır. |
| `lib/services` | `ApiClient` (tek ağ noktası), `SessionManager` (token'lar), `AuthService`, `AppLinks`, `PushService` (FCM), `AppearanceStore` (görünüm ayarları) |
| `lib/repositories` | Alan başına arayüz ve gerçek uygulama; `fake/` altında sahte uygulama |
| `lib/providers` | Riverpod girişleri: `repositoriesProvider`, `authServiceProvider`, `sessionProvider`, `currentUserProvider`, `appearanceProvider` |
| `lib/core/router.dart` | Rotalar ve açılış yönlendirmesi; yollar `routes.dart` içinde |

- **Hatalar:** Ağ katmanından yalnızca `ApiException` çıkar. Eylem hatası `showApiError`, yükleme hatası `DataView` ile gösterilir; 403 ve 404 davranışı ikisinde de hazırdır.
- **Yenileme:** `AutoRefresh` (öne gelme, aşağı çekme, isteğe bağlı aralık). Riverpod'un kendi yeniden denemesi kapalıdır.
- **Oturum:** Yönlendirici oturumu izler; ekran giriş veya çıkıştan sonra yönlendirme yapmaz.
- **Formlar:** Ekran başına bir `FormNotifier` (`lib/providers/form_notifier.dart`): alan hataları, tek gönderim, kilit ve 429 sonrası bekleme hazırdır. Düğmesi `SubmitButton`, sonucu `showFormResult`. Örnek: `lib/providers/auth_providers.dart` ve `lib/screens/auth/`.
- **Geri sayım:** `Wait` başlangıcı ve süreyi tutar, kalanı değil; telefon uyusa da doğru kalır. Saat `clockProvider`'dan okunur, `Countdown` gösterir.
- **Geri dönüş:** Silinen veya erişimi kalkan bir kaydın ekranından `leaveFor` (`routes.dart`) ile çıkılır. `go`, terk edilen sekmenin açık sayfalarını kapatmaz; sekmeye dönünce aynı ekran yeniden gelirdi.
- **Kaydedilmemiş değişiklik:** Sayfa `LeaveGuard` ile sarılır. Geri düğmesi, sistemin geri tuşu ve açık sekmeye yeniden dokunma önce "Değişiklikler silinsin mi?" diye sorar; başka sekme sayfayı koruduğu için sormaz, oturumun bitmesi de beklemez.
- **Paylaşma:** `ShareSheet` (`lib/services/share_sheet.dart`) metni `MainActivity.kt` içindeki `serverhelm/share` kanalıyla Android'in paylaşım sayfasına verir; paket kullanılmaz.
- **Komutlar:** `sendCommand` (`lib/screens/services/service_commands.dart`) gönderir ve hataları gösterir, `CommandPoll` ekran görünürken son duruma kadar 2 sn'de bir sorar. Durum `lib/providers/service_providers.dart` içindedir; servis listesi ve detayı aynı komutu izler. Görünürlüğe bağlı her zamanlayıcı `Repeat` bileşenini kullanır.
- **Gizli değerler:** Davet kodu, eşleştirme kodu, sıfırlama token'ı ve e-posta rotaya, `extra` alanına veya loga yazılmaz. Bağlantıdaki değerler `inviteCodeProvider` ve `resetTokenProvider` ile okunur.

- **Sayfa sayfa gelen liste:** `PagedNotifier` (`lib/providers/paged_list.dart`) ve listenin sonunda `LoadMore`. Yenileme yüklenmiş sayfaları korur, eski yanıt yeni listenin üzerine yazılmaz. 403 ve 404 yüklenmiş sayfaları da kaldırır; `DataView` hatayı gösterir veya listeye döner. Örnek: `NotificationList` ve `lib/screens/alerts/alert_list_screen.dart`.
- **Günlere bölünmüş uzun liste:** `ListGroup` bütün satırlarını birden kurar. Uzun grupta her satır `ListGroupRow` ile ayrı kurulur, `AppPageList.isJoined` aralarındaki boşluğu kaldırır. Örnek: `lib/screens/servers/audit_screen.dart`.
- **Listedeki bir kaydı değiştirme:** `showChangeResult` hatayı gösterir ve kayıt artık yoksa listeyi yeniler. Alt sayfa snackbar'ı örteceği için form hatası sayfanın içinde kalır; yetki veya kayıt kalktıysa sayfa kapanır.

## Bildirimler
`pushProvider` (`lib/providers/push_provider.dart`) cihazı açılışta, her girişte ve token değişince kaydeder; olmadıysa uygulama öne gelince yeniden dener. Oturum nasıl biterse bitsin token cihazdan silinir, çıkışta backend'e de bildirilir. Token loga, hataya veya ekrana yazılmaz.

- **`google-services.json` yoksa** Gradle eklentisi uygulanmaz, `Firebase.initializeApp` başarısız olur ve uygulama sessizce push'suz çalışır. Sahte API ile de push yoktur.
- **Uygulama kapalı veya arka plandayken** bildirimi Android gösterir; `alerts` kanalını `MainActivity.kt` açar. Dokununca `/alerts/:id` açılır; oturum yoksa girişten sonra.
- **Uygulama açıkken** Android bildirimi göstermez; başlık ve metin cam snackbar olarak görünür, uyarı ve bildirim listeleri yenilenir. Bunun için ek paket gerekmez.
- **İzin** (Android 13 ve üstü) giriş başına bir kez sorulur; `serverhelm/notifications` kanalı `MainActivity.kt` içindedir. İzin kapalıysa Ayarlar'da uyarı çıkar.
- **Test:** `test/support/fake_push.dart` içindeki `FakePush` ve `FakePermission`, `TestApp.start`'a verilir.
- Backend `fcm_token` beklediği için paketin kullanımdan kaldırılan token çağrıları kullanılır; yerine gelen kurulum kimliği sözleşme değişikliği ister.

## Kamera ve QR
Ekran 5 kamerayı `QrScanner` arayüzünden (`lib/services/qr_scanner.dart`) kullanır; testte yerine `test/support/fake_scanner.dart` geçer. İzin ve "Ayarları aç" `MainActivity.kt` içindeki `serverhelm/camera` kanalındadır. Önizleme yalnızca izin verilmişken ekrandadır; ekran kapanınca, örtülünce veya uygulama arka plana geçince kalkar ve kamera kapanır.

Paket [`qr_code_scanner_plus`](https://pub.dev/packages/qr_code_scanner_plus) (BSD-2): kodu cihazda ZXing ile çözer; Google Play hizmetleri, model indirme ve ağ kullanmaz. `mobile_scanner` seçilmedi, çünkü ML Kit ile uygulamayı birkaç MB büyütür ve ML Kit, Google'ın açıklamasına göre kullanım verisi gönderir. Paketin manifestteki `CaptureActivity` ekranı kullanılmadığı için birleştirmede çıkarılır.

## Sahte API
Veri `assets/fake/` içindedir, [11](../docs/11-api-sozlesmesi.md) ile aynı biçimdedir (`test/models/contract_test.dart` karşılaştırır) ve zamanları açılış anına kaydırılır. Değişiklikler ve oturum uygulama kapanınca silinir.

| Ne | Değer |
|---|---|
| Kullanıcılar | [12 - Örnek veri](../docs/12-kurulum-ve-yayin.md#örnek-veri)'deki dört adres; 10 karakter ve üstü her parola geçerlidir |
| Doğrulama kodu | `123456` |
| Eşleştirme kodu | `K7F2-9QXM`; QR içeriği `serverhelm://pair?code=K7F29QXM` |
| Davet kodları | geçerli `AAAA-BBBB-CCCC` · süresi dolmuş `DDDD-DDDD-DDDD` · iptal `EEEE-EEEE-EEEE` · tükenmiş `FFFF-FFFF-FFFF`. Örnek kullanıcılar her sunucunun üyesidir; katılma akışı yeni bir hesap açılarak denenir |
| Sıfırlama token'ı | `expired` reddedilir, diğerleri bir kez çalışır |

Komutlar 1, 2 ve 5 saniyede ilerler; çevrimdışı sunucuda 5 dakika sonra zaman aşımına düşer. Testlerde `test/support/fake_api.dart` saati elle ilerletir; `failNext` ve `planNextCommand` hata üretir. Denetim kaydı sabittir, uygulamadaki eylemler ona eklenmez.

## Tema ve bileşenler
- Renk, yazı, boşluk, yarıçap ve hareket yalnızca `lib/core/theme` içinden gelir. `lib/screens` ve `lib/widgets` içinde ham renk yazılırsa `test/core/raw_values_test.dart` kırılır.
- Bileşenler `lib/widgets/widgets.dart` ile içe aktarılır. Hepsi **Bileşen galerisi** ekranındadır; ekran yalnızca debug derlemede, giriş ekranındaki marka karosuna uzun basınca açılır.
- Biten ekranların durumları `test/support/*_scenes.dart` içindedir. `tool/screens.dart` resimlerini çizer, `test/screens/layout_test.dart` küçük ekranda ve 2.0 yazı ölçeğinde taşma arar.
- **Görünüm ayarları:** Tema, ana renk, cam efekti ve animasyonlar `appearanceProvider`'dadır; `shared_preferences` ile saklanır ve ilk kareden önce okunur. Renk `context.colors`, cam `AppEffects.glassOf`, süre `AppMotion.of` ile okunur. "Animasyonlar" ve telefonun "animasyonları kaldır" ayarı `AppFrame` içinde birleşir; camı etkilemez.
- **Yeni ekranın yerleşimi:** `AppPage` > `AppPageColumns` (iki sütun), uzun listede `AppPageList` (kartlar görününce kurulur). Büyük başlığı onlar ekler. Yataydaki sabit satır için arama, segment veya yazılı ana düğme (`HeaderButton`) `tool` ile, artı düğmesi `action` ile verilir; `tool` dikeyde görünmez, içeriğe ayrıca konur (`AppPage.hasHeaderRow`). Dikeyde değişiklik varken altta çıkan kaydetme çubuğu `saveBar` ve `showsSaveBar` ile verilir (ekran 13).
- **Sayılar:** Değişen sayıda `AppText.<stil>.tabular` kullanılır; Barlow'un rakamları yoksa farklı genişliktedir.

### Akıcılık kuralları
- Yana kayan kartlar `CardCarousel` ile yapılır: kaydırma yalnızca noktaları yeniden kurar, her kart kendi katmanındadır. Kartın içinde `LayoutBuilder` kullanılmaz, yükseklik önceden ölçülür.
- Bulanıklık (`BackdropFilter`) yalnızca menüdedir. Alt sayfa, diyalog ve bağlam menüsü `showGlassSheet`, `showGlassDialog`, `showGlassContextMenu` ile açılır; bunlar `LayerScope`'a yazılır ve menü o sürede opak çizilir.
- Klavye yüksekliğini (`viewInsets`) yalnızca `keyboard_space.dart` okur. Ekranda okunursa klavyenin her karesinde sayfa yeniden kurulur.
- Alt sayfa kayarken içeriği kurulmaz; alana `autofocus` verilmez, klavye harekete karışır.
- Sağlayıcı, ekranın `build`'inde bütün olarak izlenmez: `AppPage.builder` içinde `Consumer`, tek değer için `select`. Süreli yenilemede değişmeyen kart ve satırı `Keep` korur; anahtarı ekranda görünen her değeri içerir.
- Tek seçimin işareti `SlidingMark` ile kayar; hap çizilirken yalnızca seçenekler kurulur, sayfa kurulmaz. Sayfa seçimden sonra başka bir listeye geçiyorsa `Segment`'e `GlobalKey` verilir, yoksa hap atlar. Seçili görünüm `SelectionFade` ile karıştırılır; renk canlandırılırsa tema değişince eski palet görünür.
- Kendi çizimi olan bileşen (`Gauge`, `LineChart`) `RepaintBoundary` içindedir ve `shouldRepaint` veriyi karşılaştırır. `Opacity` kullanılmaz.

## Gömülü dosyalar
| Dosya | Kaynak | Lisans |
|---|---|---|
| `assets/fonts/barlow` | [Barlow ve Barlow Semi Condensed 1.408](https://github.com/google/fonts/tree/main/ofl/barlow) | OFL 1.1 |
| `assets/fonts/jetbrains_mono` | [JetBrains Mono 2.304](https://github.com/JetBrains/JetBrainsMono/releases/tag/v2.304) | OFL 1.1 |
| Uygulama ve bildirim ikonu | [Phosphor](https://github.com/phosphor-icons/core) `hard-drives` | MIT |

Lisans metinleri `assets/licenses` altındadır ve uygulamanın lisans sayfasında görünür.
