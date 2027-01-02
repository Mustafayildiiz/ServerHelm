# 17 - Ekran Ayrıntıları

Her ekranın içeriği, metinleri ve davranışı. Rota, izin ve uç listesi: [05](05-ui-ux.md). Bileşen ölçüleri: [BILESENLER](../design-system/serverhelm/BILESENLER.md). Ortak metinler (hata, durum, denetim cümlesi, biçimler): [18](18-metinler.md).

**Görseller yerleşim içindir; metin ve davranışta bu dosya geçerlidir.** Görüntülerdeki bazı metinler ("12 gündür çalışıyor", `serverhelm.app`) [bilinçli sapmalar](05-ui-ux.md#figmadan-bilinçli-sapmalar) listesindedir. "Çizilmedi" yazan yüzeyler bu dosyadaki tarife göre mevcut bileşenlerle kurulur.

## Ortak kurallar
**Üst bar**
- Kök ekranlar (3, 4, 11, 17): sağda arama ve bildirim. Arama → Sunucular ekranını arama alanı odaklı açar. Bildirim → Uyarılar ekranının **Bildirimler** bölümü; okunmamış varsa ikonda 8 dp `status/error` nokta (`GET /notifications?limit=1` → `unread_count`).
- Detay ekranları: solda geri, ortada başlık. Sağdaki "daha fazla" düğmesi yalnızca **ekran 6**'da ve `server.manage` varsa görünür; diğerlerinde yeri boş kalır.
- **Yatay (3-17, 24-26):** başlık satırı sabittir: geri · başlık · araç · düğmeler ([ölçüler](../design-system/serverhelm/BILESENLER.md#ekran-düzeni)). Araç, ekranın kendi maddesinde yazar. İçerik altında kayar. Sütun dağılımı verilmemişse kartlar soldan sağa, yukarıdan aşağıya iki sütuna dizilir.

**Açılış ekranı** ([koyu](ekranlar/acilis-dikey.png) · [açık](ekranlar/acilis-acik-dikey.png) · [yatay](ekranlar/acilis-yatay.png))
- Uygulama açılırken, tüm ekranların üstünde bir kez görünür: iki sunucunun ışıkları sırayla yanar, "ServerHelm" belirir, sonra altındaki ekran açılır. Süreler: [MASTER §7](../design-system/serverhelm/MASTER.md#7-hareket).
- **Uygulamayı bekletmez.** Ekran altında normal yüklenir. Genel'in sunucuları geldiği veya alınamadığı anda açılış ekranı yarıda da olsa kapanır. Giriş, tanıtım ve e-posta doğrulamada beklenecek veri olmadığı için hemen kapanır. Yanıt gecikirse de kendi süresinden uzun kalmaz.
- Telefonun ilk kareden önce gösterdiği görüntü aynı işaretin ışıkları sönük halidir, aynı boy ve yerdedir. Rengi telefonun temasını izler, çünkü uygulamanın ayarı o sırada henüz okunmamıştır.
- Animasyonlar kapalıyken hiç görünmez. Kapanana kadar dokunuş almaz, ekran okuyucuya okunmaz, yazısı yazı boyutuyla büyümez.
- Telefonda uygulama açık kaldıysa yeniden görünmez.

**Menü:** seçili sekmeye yeniden dokunmak o sekmenin kök ekranına döner; kökteyse bir şey yapmaz. Alt sayfa, diyalog veya bağlam menüsü açıkken menü opak çizilir ([MASTER §6](../design-system/serverhelm/MASTER.md#6-cam-tarifi)).

**Bölüm başlıkları** cümle düzenindedir ("Komut geçmişi"), büyük harfe çevrilmez.

**Form:** Etiket hep görünür. Alan hatası ilk gönderimde ve sonra her değişiklikte gösterilir. Gönderilirken düğme meşgul olur ve form kilitlenir. Sunucudan gelen `fields` ilgili alana yazılır; diğer hatalar snackbar (Error) olur. 429'da düğme, `Retry-After` süresince geri sayımla kapalı kalır.

**Alt sayfa:** Kaydedilmemiş değişiklik varken kapatılırsa "Değişiklikler silinsin mi?" sorulur (Vazgeç / Sil).

**Onay diyaloğu:** solda Vazgeç, sağda eylemin adı (dolu Danger; tehlikesiz eylemde Primary). Sayfadaki ve alt sayfadaki tehlikeli düğmeler Danger quiet'tir. Ekran 26 aynı metin ve düğmeleri diyalog yerine alt panelinde gösterir.

| Eylem | Başlık | Metin | Düğme |
|---|---|---|---|
| Durdur | {servis} durdurulsun mu? | Bu servisi kullananların bağlantısı kesilir. | Durdur |
| Yeniden başlat | {servis} yeniden başlatılsın mı? | Servis kısa süre kullanılamaz. | Yeniden başlat |
| Üye çıkar | {ad} çıkarılsın mı? | Üye bu sunucuya artık erişemez. Oluşturduğu davetler iptal edilir. | Çıkar |
| Üye yönetebilen kişinin yetkisini azalt | Yetkiler azaltılsın mı? | {ad} tarafından oluşturulan davetlerden artık verme yetkisi olmayanlar iptal edilir. | Kaydet |
| Ajan iptal | Ajan anahtarı iptal edilsin mi? | Sunucu izlenemez. Yeniden bağlamak için eşleştirme gerekir. | İptal et |
| Sunucu sil | {sunucu} silinsin mi? | Metrikler, servisler, üyeler ve uyarılar kalıcı olarak silinir. Onaylamak için sunucu adını yaz. | Sil (ad birebir yazılınca açılır) |
| Davet iptal | Davet iptal edilsin mi? | Bağlantı ve kod artık çalışmaz. | İptal et |
| Kural sil | Kural silinsin mi? | Bu kurala bağlı açık uyarılar çözülür. | Sil |
| Çıkış | Çıkış yapılsın mı? | Bu telefona bildirim gelmez. | Çıkış yap |

**Boş durumlar**

| Ekran | Başlık | Metin |
|---|---|---|
| 3 ve 4, sunucu yok | Henüz sunucu yok | İlk sunucunu eklemek veya davet koduyla katılmak için + düğmesine dokun. (3'te: Secondary düğme "Sunucu ekle") |
| 4, filtre sonucu | Sonuç yok | Aramayı veya filtreyi değiştir. |
| 7 | Henüz metrik yok | Ajan veri gönderince grafikler burada görünür. |
| 8 | Servis bulunamadı | Ajan bu sunucuda paylaşılan konteyner bildirmedi. Sunucuda `sudo serverhelm-agent add` ile ekleyebilirsin. |
| 9, komut geçmişi | Henüz komut yok | - |
| 10 | Henüz kural yok | Kural eklemek için + düğmesine dokun. |
| 11 Uyarılar | Açık uyarı yok / Onaylanan uyarı yok / Çözülen uyarı yok | Her şey yolunda. (yalnızca Açık) |
| 11 Bildirimler | Bildirim yok | Yeni uyarılar burada listelenir. |
| 13, servis seçimi | Servis bulunamadı | Ajan bağlanıp servisleri bildirince seçebilirsin. |
| 16 | Kayıt yok | Filtreyi veya tarih aralığını değiştir. |

Hata durumu başlıkları: "{Sunucular / Sunucu (ekran 6) / Servisler / Metrikler / Uyarılar / Bildirimler / Kurallar / Üyeler / Yetkiler / Rapor / Denetim kaydı / İşlemler (ekran 3)} yüklenemedi" + bağlantı metni + "Yeniden dene".

Örnekler: <img src="ekranlar/durum-sunucular-bos.png" width="170" alt="Sunucu listesi boş"> <img src="ekranlar/durum-sunucular-yukleniyor.png" width="170" alt="Sunucu listesi yükleniyor"> <img src="ekranlar/durum-sunucular-hata.png" width="170" alt="Sunucu listesi hata"> <img src="ekranlar/durum-servisler-bos.png" width="170" alt="Servis listesi boş"> <img src="ekranlar/durum-servisler-yukleniyor.png" width="170" alt="Servis listesi yükleniyor"> <img src="ekranlar/durum-servisler-hata.png" width="170" alt="Servis listesi hata">

---

## 1. Giriş
<img src="ekranlar/01-dikey.png" width="220" alt="Giriş dikey"> <img src="ekranlar/01-dikey-acik.png" width="220" alt="Giriş dikey açık tema"> <img src="ekranlar/01-yatay.png" width="420" alt="Giriş yatay"> <img src="ekranlar/01-yatay-acik.png" width="420" alt="Giriş yatay açık tema">

- Marka karosu · **ServerHelm** · "Sunucularını mobilden izle, yetkiyle paylaş."
- E-posta (ipucu `ornek@mail.com`) · Parola (ipucu "Parolan"; sağda göster/gizle `eye`)
- Sağa yaslı bağlantı "Parolamı unuttum" → 18 · **Giriş yap** · "Hesabın yok mu? Kayıt ol" → 2
- Başarı: doğrulanmamışsa 22, saklı davet varsa 25, aksi hâlde 3. `invalid_credentials` parola alanının altında gösterilir.
- Oturum kapandığı için gelindiyse snackbar: "Oturumun sona erdi. Yeniden giriş yap."

## 2. Kayıt
<img src="ekranlar/02-dikey.png" width="220" alt="Kayıt dikey"> <img src="ekranlar/02-yatay.png" width="420" alt="Kayıt yatay">

- **Hesap oluştur** · "Ev ve ekip sunucularını yetki bazlı paylaşmak için hesap aç."
- Ad soyad (ipucu "Adın ve soyadın") · E-posta · Parola (ipucu "En az 10 karakter", göster/gizle) · **Hesap oluştur** · "Zaten hesabın var mı? Giriş yap"
- **Hesap oluştur** düğmesinin altında (Footnote, `text/secondary`): "Hesap oluşturarak Kullanım şartları'nı kabul edersin. Verilerinin nasıl işlendiği Gizlilik politikası'nda yazar." Altında iki bağlantı: "Kullanım şartları" · "Gizlilik politikası" → 30. Dönünce yazılanlar durur.
- Başarı → 22. `email_taken` e-posta alanının altında.

## 3. Genel
<img src="ekranlar/03-dikey.png" width="220" alt="Genel dikey"> <img src="ekranlar/03-dikey-acik.png" width="220" alt="Genel dikey açık tema"> <img src="ekranlar/03-yatay.png" width="420" alt="Genel yatay"> <img src="ekranlar/03-yatay-acik.png" width="420" alt="Genel yatay açık tema">

Sayfanın tamamı: <img src="ekranlar/03-dikey-tam.png" width="220" alt="Genel, kaydırılınca görünen bölümlerle">

Uyarı yok, çevrimdışı, izleyici ve eşleşme bekleyen: <img src="ekranlar/durum-genel-uyari-yok.png" width="190" alt="Genel, açık uyarı yok"> <img src="ekranlar/durum-genel-cevrimdisi.png" width="190" alt="Genel, görünen sunucu çevrimdışı"> <img src="ekranlar/durum-genel-izleyici.png" width="190" alt="Genel, izleyici görünümü"> <img src="ekranlar/durum-genel-bekleyen.png" width="190" alt="Genel, görünen sunucu eşleşme bekliyor">

Üçten fazla sunucu ve cam efekti kapalı: <img src="ekranlar/durum-genel-cok-sunucu.png" width="190" alt="Genel, üçten fazla sunucu"> <img src="ekranlar/durum-genel-cam-kapali.png" width="190" alt="Genel, cam efekti kapalı">

Sunucu pille çalışırken: <img src="ekranlar/sistem-genel-pil.png" width="190" alt="Genel kartında ping ve pil">

Kişiselleştirilmiş: <img src="ekranlar/durum-genel-cubuk.png" width="190" alt="Genel, çubuklu kart ve değişen sıra"> <img src="ekranlar/durum-genel-sayi.png" width="190" alt="Genel, sayılı kart, koyu gri zemin"> <img src="ekranlar/durum-genel-bolumsuz.png" width="190" alt="Genel, bütün bölümler gizli">

Varsayılan sıra, yukarıdan aşağıya: (varsa) yeni sürüm satırı · uyarı satırı · sunucu kartları · (çevrimdışıysa) bilgi kutusu · Servisler · Son 24 saat · Son işlemler. Uyarı satırı **bütün** sunuculara, kartların altındaki bölümler **görünen karttaki** sunucuya aittir.

- **Yeni sürüm satırı** (`Row/Setting`, ikon `download-simple`; çizilmedi): yalnızca telefondakinden yüksek bir sürüm varken, sunucu olmasa da en üstte. Metin [18](18-metinler.md#yeni-sürüm)'de. Dokununca APK'nın adresi tarayıcıda açılır. Kapatma düğmesi yoktur; sürüm kurulunca kalkar. Yatayda sağ sütunun başındadır. Yeni sürüm bildirimine dokununca Genel açılır ve aynı adres kendiliğinden açılır; oturum yoksa yalnızca adres açılır. Uygulama açıkken gelen bildirim snackbar göstermez, satır belirir.
- **Uyarı satırı** (`Row/Alert`): n = sunucuların `open_alert_count` toplamı; 0 ise satır yoktur.
  - Birden çok uyarı: başlık "{n} açık uyarı", alt metin "Son: {en yeni uyarının başlığı}, {sunucu}"; ikon, gelen `open` + `acknowledged` uyarıların **en yüksek** önemidir. Dokununca 11.
  - Tek uyarı: uyarının kendisi; alt metin "{sunucu}, {geçen zaman}". Dokununca 24.
- **Sunucu kartları:** yana kayan tek satır, kart başına bir sunucu (`Card/Server`, "Overview" çeşidi); sıra "Sunucular" sekmesiyle aynıdır. Altında ayrı bir sunucu listesi yoktur.
  - **Dikey:** kart içerik genişliğindedir, sıradaki kartın 24'lük ucu ekranın sağ kenarında görünür. Kaydırma her zaman bir kartta durur, bir savurma bir kart ilerletir. Son kart içeriğin sağ kenarına yaslanır.
  - Altında sayfa noktaları; ekran okuyucu bunları okumaz. Tek sunucuda kart tam genişliktedir, nokta ve kaydırma yoktur.
  - Bütün kartlar en yüksek kart kadar yüksektir.
  - Yenilemede satır yerinden oynamaz. Sıra değişse, başka bir sunucu silinse veya telefon çevrilse de görünen sunucu aynı kalır; o sunucu silinirse yerine gelen görünür.
- **Kartın içeriği:** başlık satırı aşağıdaki kurallarla aynıdır.
  - Üç kadran (`Gauge`): CPU, RAM, Disk; [32](#32-genel-ekranı-ayarı)'de seçilirse çubuk veya sayı. Yayın rengi değerin düzeyinden gelir (aşağıda); sunucunun durumunu başlıktaki ikon verir.
  - Altında bilgi satırı: Sıcaklık (`temp_c` `null` değilse) · Ping (`system.ping_ms` `null` değilse) · "Pilde, %{battery_pct}" (yalnızca `on_battery = true`) · "{n} açık uyarı" (`open_alert_count` 0'dan büyükse). Sığmayan bilgi alt satıra geçer. Sunucu çevrimdışıyken Ping ve pil yazılmaz.
  - Eşleşme bekleyen kartta kadran ve bilgi satırı yerine ortada ikon ve not vardır: eşleştirebilen kişide `qr-code`, diğerlerinde saat.
  - Dokununca 6. Ekran okuyucu kartı tek cümle okur: "Ev Sunucusu, Çevrimiçi, CPU yüzde 34, RAM yüzde 61, Disk yüzde 72", ardından kartta yazan diğer bilgiler; değer yoksa "bilinmiyor". Kalem düğmesi ayrı okunur.
- **Görünen sunucunun bölümleri:** kart yerine oturunca o sunucuya geçer; kaydırırken aradaki sunucular için istek gönderilmez. Her bölüm kendi yükleniyor ve hata durumunu gösterir, biri yüklenemezse diğerleri kalır. Sunucu `pending` ise hiçbiri görünmez.
  - **Çevrimdışı kutusu** (uyarı): "Ajan çevrimdışı" / "Son bilinen durum gösteriliyor. Komutlar 5 dakika kuyrukta bekler." Karttaki çevrimdışı notunun yerini alır.
  - **Servisler** (`service.view`): başlığın yanında "{çalışan}/{toplam} çalışıyor" (`missing` sayılmaz; sunucu çevrimdışıysa yerine "Son bilinen durum"), sağda "Tümü" → 8. Altında en çok 4 `Row/ServiceCompact`; sıra: Sağlıksız, Durdu, Yeniden başlıyor, Çalışıyor; aynı durumda ada göre. `missing` servis gösterilmez. Servis yoksa 8'in boş durum metni.
    - Satırda tek düğme: [ekran 9'un tablosuna](#9-servis-detayı) göre Başlat, yoksa Yeniden başlat. İkisi de yoksa ok. Durdur ve log yalnızca 9'dadır. Satıra dokununca 9.
    - Onay, komut akışı ve snackbar'lar ekran 9 ile aynıdır. Etkin komut varken düğme kapalıdır, alt metin "{Eylem} · {komut durumu}" olur. 403'te snackbar gösterilir ve servisler yenilenir; kalıcı kutu yoktur.
  - **Son 24 saat** (`Card/Metric`, Overview): "CPU, son 24 saat" · "En yüksek %{en büyük cpu_max}" · grafik (`cpu_avg`; eksen, boşluk ve ekran okuyucu metni [ekran 7](#7-metrik-grafikleri) gibi). Çizgi her zaman ana renktedir. Dokununca 7. Hiç nokta yoksa kart görünmez.
  - **Son işlemler:** `GET servers/{id}/commands?limit=20` yanıtındaki ilk 3 komut, log istekleri (`logs_tail`) hariç. `Row/Command`: ikon komut durumundan · "{servis} · {Eylem}" · "{ad}, {geçen zaman}"; sonuç `succeeded` değilse başına durum etiketi: "Başarısız, {ad}, dün". Satır dokunulmaz. `audit.read` varsa başlığın sağında "Tümü" → 16. `command.history` yoksa yalnızca kişinin kendi komutları gelir. Komut yoksa bölüm görünmez.
- **Düzenleme ([32](#32-genel-ekranı-ayarı)):** Servisler, Son 24 saat ve Son işlemler kullanıcının sırasındadır. Gizlenen bölüm için istek gönderilmez. Üçü de gizliyse yerlerinde "Genel ekranını düzenle" bağlantısı → 32. Yeni sürüm, uyarı satırı ve çevrimdışı kutusu gizlenemez.
- **Sabit servisler ([33](#33-sabit-servisler)):** sıra: Sağlıksız olanlar, sonra seçilenler kendi sırasıyla, sonra diğerleri yukarıdaki kuralla 4'e tamamlanana kadar. Seçilenlerin hepsi ve sağlıksızların hepsi görünür. Dört servis seçiliyken seçilmemiş **durmuş** servis görünmez, yalnızca başlıktaki sayıdan anlaşılır. Silinmiş servis yer tutmaz.
- Hiç sunucu yoksa yeni sürüm satırı dışında hepsinin yerine boş durum görünür.
- **Yatay:** sol sütun sunucu kartları (sütunda bir kart, uç görünmez) ve Son 24 saat; sağ sütun uyarı satırı, çevrimdışı kutusu, Servisler ve Son işlemler. Kullanıcının sırası sağ sütunu etkiler, grafik hep kartın altındadır. Sağ sütun boşsa ve sol sütunda yalnızca kartlar varsa (eşleşme bekleyen sunucu, uyarı yok) kart satırı bütün genişliği kullanır. Bir sütuna 240 px (yazı ölçeğiyle çarpılır) düşmüyorsa bölümler yatayda da dikeydeki sırayla alt alta gelir.

**`Card/Server` kuralları (3, 4, 6)**
- Sunucuya simge seçildiyse ([34](#34-sunucu-sırası-ve-simgeler)) başlıkta durum ikonunun yerine `ServerMark` durur; durum ikonu onun köşesindedir.
- Durum ikonu ve rengi `health`'ten ([18](18-metinler.md#durum-etiketleri)); ekran okuyucu durum etiketini okur.
- Alt metin çevrimiçiyken çalışma süresi, çevrimdışıyken "{geçen zaman} görüldü".
- Gösterge ve kadran düzeyi: < 80 Normal, 80-90 Warning, > 90 Error. `latest_metrics = null` ise değer "-", dolgu ve yay yok.
- Çevrimdışıyken gösterge ve kadranlar son bilinen değeri neutral renkle gösterir; altında (4 ve 6) not: "Ajan çevrimdışı. Komutlar 5 dakika kuyrukta bekler."
- **Kalem düğmesi** yalnızca `server.manage` varsa görünür (ekran okuyucu: "{sunucu}: Sunucuyu düzenle"). [Ekran 6](#6-sunucu-detayı)'daki alt sayfayı bulunulan ekranın üstünde açar. Kaydedince veya anahtar iptal edilince aynı ekranda kalınır ve kart yenilenir; silinince 3 ve 4'te kart listeden kalkar, 6'dan 4'e dönülür.
- Eşleşme bekleyen sunucuda gösterge ve kadran çizilmez, yalnızca not vardır: "Eşleştirmeyi tamamlamak için dokun." (yalnızca `server.manage`; diğerlerinde "Sahibin eşleştirmesi bekleniyor."). `agent_paired = true` ise herkeste "Eşleştirildi. Ajan bağlanıyor…".

## 4. Sunucu listesi
<img src="ekranlar/04-dikey.png" width="220" alt="Sunucu listesi dikey"> <img src="ekranlar/04-yatay.png" width="420" alt="Sunucu listesi yatay">

- **Sunucular** · arama "Sunucu ara" (300 ms gecikmeli `q`; huni düğmesi **yok**, çipler yeterli). Kartta CPU, RAM ve Disk. Yatayda araç: arama; `+` başlık satırında
- Sıra [34](#34-sunucu-sırası-ve-simgeler)'te seçilen sıradır, arama ve süzgeç sonucunda da. Sırada olmayan (yeni) sunucular sonda, sunucudan geldiği gibi.
- Çipler: Tümü · Çevrimiçi (`ok`) · Uyarı (`warning`) · Çevrimdışı (`offline`) · Bekleyen (`pending`, yalnızca varsa)
- **+** düğmesi bağlam menüsü açar (çizilmedi): "Sunucu ekle" (`hard-drives`) → 5 · "Davet koduyla katıl" (`user-plus`) → 25

## 5. Sunucu ekle / eşleştir
<img src="ekranlar/05-dikey.png" width="220" alt="Sunucu ekle dikey"> <img src="ekranlar/05-yatay.png" width="420" alt="Sunucu ekle yatay">

**Adım 1 - Bilgi (çizilmedi), `/servers/add`:** başlık "Sunucu ekle" · Sunucu adı (zorunlu, ipucu "Ev Sunucusu") · Açıklama (isteğe bağlı, ipucu "Salondaki mini PC") · **Devam et** → `POST servers`, sonra adım 2 (geçmişte yerine geçer; geri tuşu ikinci bir kayıt oluşturmaz).

**Adım 2 - Eşleştir (görseldeki), `/servers/:id/pair`:** başlık "Eşleştir"
- Üstte bilgi metni: "Sunucunda şu komutu çalıştır:" + kopyalanabilir Mono `sudo serverhelm-agent pair`
- Vizör: kamera önizlemesi, "QR kodu ajanın terminalinde". İzin istenmeden önce düğme: "Kamerayı aç". İzin reddedilirse: "Kamera izni yok. Kodu elle gir veya ayarlardan izin ver." + "Ayarları aç". İzin var ama kamera açılamazsa: "Kamera açılamadı. Kodu elle gir veya yeniden dene." + "Yeniden dene".
- **Kodu elle gir:** Eşleştirme kodu (`XXXX-XXXX`, otomatik büyük harf ve tire) · "Kod 10 dakika geçerli ve tek kullanımlıktır." · **Eşleştir** (8 karakter dolunca açılır)
- Geçerli QR okununca titreşim ve otomatik gönderim; yabancı QR'da snackbar "Bu bir ServerHelm kodu değil" (aynı içerik için 3 sn'de bir).
- Başarı → 6 ve snackbar "Eşleştirildi. Ajan bağlanıyor…". Sunucu `online` olana kadar 6, 3 sn'de bir yenilenir (en çok 60 sn).

## 6. Sunucu detayı
<img src="ekranlar/06-dikey.png" width="220" alt="Sunucu detayı ve düzenleme sayfası dikey"> <img src="ekranlar/06-yatay.png" width="420" alt="Sunucu detayı yatay"> <img src="ekranlar/durum-sunucu-duzenle-acik.png" width="220" alt="Sunucuyu düzenle açık tema"> <img src="ekranlar/durum-ajan-cevrimdisi.png" width="220" alt="Ajan çevrimdışı durumu">

- `Card/Server`; altında varsa açıklama ve "{os_info} · ajan {agent_version}" (Footnote)
- **Kutular** (`online` iken, açıklama satırının altında, bu sırayla; kapatma düğmesi yoktur, durum düzelince kalkar):
  - `power.on_battery = true`: uyarı, "Sunucu pille çalışıyor" / "%{battery_pct} kaldı. Fişi veya elektriği kontrol et."
  - `reboot_required = true`: bilgi, "Yeniden başlatma gerekiyor" / "Sistem güncellemesi yeniden başlatınca tamamlanır." Uygulama sunucuyu yeniden başlatmaz.
- **Sistem** (`Card/System`, `server.view`; yalnızca `online` iken): iki sütun, yazı ölçeği 1,5'i aşınca tek sütun. Değerler 30 sn'de bir ekranla birlikte yenilenir. Kart dokunulmaz.

| Sıra | Etiket | Değer ([biçim](18-metinler.md#biçimler)) |
|---|---|---|
| 1 | Ping | `ping_ms` |
| 2 | Güç | "Prizde, %{battery_pct}" · "Pilde, %{battery_pct}" (başında `warning` 16) |
| 3, 4 | İndirme, Yükleme | `net_rx_bps`, `net_tx_bps` |
| 5, 6 | RAM, Disk | kullanılan / toplam |
| 7 | Sıcaklık | `latest_metrics.temp_c` |
| 8 | Pil sağlığı | `battery_health_pct` |

  Değeri `null` olan hücre çizilmez, sonrakiler yerini doldurur; Güç yoksa yerine Sıcaklık gelir. Hiç değer yoksa bölüm görünmez. Ekran okuyucu etiket ve değeri birlikte okur.

  Laptop, pilde, pilsiz, açık tema ve yatay: <img src="ekranlar/sistem-detay.png" width="190" alt="Sistem bölümü, laptop prizde"> <img src="ekranlar/sistem-detay-pil.png" width="190" alt="Sunucu pille çalışıyor"> <img src="ekranlar/sistem-detay-masaustu.png" width="190" alt="Pilsiz sunucu, yeniden başlatma gerekiyor"> <img src="ekranlar/sistem-detay-acik.png" width="190" alt="Sistem bölümü, açık tema"> <img src="ekranlar/sistem-detay-yatay.png" width="420" alt="Sistem bölümü yatay">
- **İzleme** grubu:

| Satır (ikon) | Değer | Görünürlük |
|---|---|---|
| Metrikler (`chart-line`) → 7 | "CPU, RAM, Disk" | `server.view` |
| Servisler (`hard-drives`) → 8 | `service_count` | `service.view` |
| Konsol (`terminal-window`) → 26 | "Komut ve log" | `service.view` |
| Terminal (`terminal`) → 31 | "Tam erişim" · "Bağlı değil" · "Kapalı" | `terminal.open` |
| Üyeler (`users`) → 12 | `member_count` | `member.manage` |
| Raporlar (`file-text`) → 15 | - | `report.view` |
| Denetim kaydı (`shield-check`) → 16 | - | `audit.read` |

- **Yönetim (yalnızca sahip)** grubu, `server.manage`: Sunucuyu düzenle (`pencil-simple`) → alt sayfa · Sunucuyu sil (`trash`, `status/error`) → onay. "Daha fazla" menüsü aynı eylemlere ek olarak "Ajan anahtarını iptal et" (`key`) içerir.
- **Alt sayfa "Sunucuyu düzenle":** Sunucu adı · Açıklama · **Kaydet** · Ajan anahtarını iptal et (Secondary; `agent_paired = false` iken gizli, "Daha fazla" menüsünde de) · Sunucuyu sil (Danger quiet). Klavye açılınca alt sayfa yukarı çıkar, arkadaki ekran yeniden yerleşmez.
- **Yatay:** sol sütun kart, kutular, Sistem ve Yönetim; sağ sütun İzleme.
- **`pending`, `agent_paired = false`:** bilgi kutusu "Eşleştirme tamamlanmadı" + **Eşleştir** → 5 adım 2.
- **`pending`, `agent_paired = true`:** eşleştirme kutusu yok, karta dokunmak eşleştirmeyi açmaz; kart notu (3 ve 4'te de) "Eşleştirildi. Ajan bağlanıyor…". Ajan hiç bağlanmazsa çıkış yolu anahtarı iptal edip yeniden eşleştirmektir.
- Kaydettikten sonra snackbar "Sunucu güncellendi"; anahtar iptalinden sonra "Ajan anahtarı iptal edildi".
- **`offline`:** uyarı kutusu "{n} komut kuyrukta bekliyor" / "Ajan 5 dakika içinde bağlanmazsa komutlar iptal olur." · **Kuyruktaki komutlar** (`GET servers/{id}/commands?status=queued`; `command.history` yoksa yalnızca kendi komutları gelir ve sayılır): "{servis} · {Eylem}" + "Kuyrukta" · altta "Metrikler ve servis durumu, ajan bağlanana kadar güncellenmez." Kuyruk boşsa kutu ve liste görünmez, alttaki not kalır.
- Silme sonrası 4 ve snackbar "Sunucu silindi".

## 7. Metrik grafikleri
<img src="ekranlar/07-dikey.png" width="220" alt="Metrik grafikleri dikey"> <img src="ekranlar/07-yatay.png" width="420" alt="Metrik grafikleri yatay">

- Segment: 1 sa · **24 sa** (varsayılan) · 7 gün. Yatayda araç: segment; dört kart 2×2, Compact
- Kartlar: CPU (`cpu`, `cpu_avg`) · RAM (`memory`, `mem_avg`) · Disk (`hard-drives`, `disk_max`) · Sıcaklık (`thermometer`, `temp_max`; tüm noktalar `null` ise kart yok)
- Başlıktaki değer: son noktanın değeri. Yüzde ekseni 0-100 sabit; sıcaklık ekseni en düşük-en yüksek ± 5.
- Uyarı rengi: son değer yüzde ≥ 80 veya sıcaklık ≥ 75.
- Eksen: 4 eşit aralıklı etiket; 1 sa ve 24 sa'da saat, 7 günde gün ("12 Ara"). Boşlukta çizgi kesilir ([11](11-api-sozlesmesi.md#sunucu-uçları)). Dokunma ile değer gösterme yoktur.
- Erişilebilirlik: grafiğe "CPU, son 24 saat, şu an yüzde 34, en yüksek yüzde 92" gibi `Semantics` metni verilir.

## 8. Servis listesi
<img src="ekranlar/08-dikey.png" width="220" alt="Servis listesi dikey"> <img src="ekranlar/08-yatay.png" width="420" alt="Servis listesi yatay">

- Yatayda araç: arama ve huni
- Arama "Servis ara" · huni → filtre sayfası (çizilmedi): Durum (Çalışıyor, Durdu, Yeniden başlıyor, Sağlıksız, Kaldırılmış; tek seçim) · Tür (Tümü, Konteyner, Oyun sunucusu) · **Uygula** / Temizle
- Çipler: Tümü · Çalışıyor · Durdu
- **Gruplar:** servisler `group_name`'e göre gruplanır (ada göre sıralı), grubu olmayanlar en altta "Diğer" başlığı altındadır. Hiçbir serviste grup yoksa başlık yoktur, liste düzdür. Gruplu liste yatayda da tek sütundur.
  - Başlık: grup adı · "{çalışan}/{toplam} çalışıyor" (listelenen servisler; `missing` sayılmaz).
  - **Tümünü başlat:** grupta şu an başlatılabilecek (durmuş, `service.start` izinli, etkin komutu olmayan) servis varsa ve sunucu çevrimiçiyse görünür. Onay sormaz. Komutlar listedeki sırayla tek tek gönderilir; biri son duruma ulaşmadan sonrakine geçilmez, başarısız olan atlanır. Sürerken "Başlatılıyor {i}/{n}", bitince snackbar "{grup}: {başarılı}/{n} servis başlatıldı". Ekrandan çıkılırsa kalanlar gönderilmez. Compose `depends_on` sırası izlenmez. "Diğer" grubunda düğme yoktur.
- `Row/Service` → 9. Satırdaki düğmeler ekran 9 ile **aynı** kuralları ve onayları kullanır; log düğmesi 9'u açar ve logu hemen ister.
- Etkin komut varken düğmeler kapalı, rozetin yerinde komut durumu yazar.

## 9. Servis detayı
<img src="ekranlar/09-dikey.png" width="220" alt="Servis detayı dikey"> <img src="ekranlar/09-dikey-acik.png" width="220" alt="Servis detayı dikey açık tema"> <img src="ekranlar/09-yatay.png" width="420" alt="Servis detayı yatay"> <img src="ekranlar/09-yatay-acik.png" width="420" alt="Servis detayı yatay açık tema">

Role göre: <img src="ekranlar/durum-servis-sahip.png" width="190" alt="Sahip görünümü"> <img src="ekranlar/durum-servis-operator.png" width="190" alt="İzinli operatör görünümü"> <img src="ekranlar/durum-servis-izleyici.png" width="190" alt="İzleyici görünümü"> <img src="ekranlar/durum-yetkisiz-403.png" width="190" alt="403 durumu">
Onay: <img src="ekranlar/durum-onay-durdur.png" width="190" alt="Durdurma onayı"> <img src="ekranlar/durum-onay-cam-kapali.png" width="190" alt="Cam efekti kapalıyken onay">

**Düğmeler** = `capabilities` ∩ durum (görsellerde çalışan serviste Başlat da görünür; uygulanmaz):

| `status` | Başlat | Yeniden başlat | Durdur | Log |
|---|---|---|---|---|
| `running`, `unhealthy` | - | ✓ | ✓ | ✓ |
| `stopped` | ✓ | - | - | ✓ |
| `restarting` | - | - | ✓ | ✓ |
| `missing` | - | - | - | - |

- Durum görsellerindeki "Rol: …" hapı yalnızca anlatım içindir, **uygulanmaz**.
- **Komut akışı:** (onay) → `POST commands` → düğmeler kapanır, satırın altında durum metni ("Kuyrukta…", "Yürütülüyor…") → son durumda servis yenilenir. Snackbar: gönderilince "Komut kuyruğa alındı"; başarı "{servis} başlatıldı / durduruldu / yeniden başlatıldı"; başarısız "{Eylem} tamamlanamadı: {message veya durum etiketi}". Sunucu çevrimdışıysa gönderince bilgi: "Ajan çevrimdışı. 5 dakika içinde bağlanmazsa komut iptal olur."
- Ekrandan çıkılırsa sorgu durur; geri gelince `active_command` varsa sürer.
- **Log (son {n} satır)** (`logs.read`): ilk durumda yalnızca "Logu getir" (Secondary). İsteyince "Log isteniyor…", sonra kutu (en çok 320 yüksek, içi kayar, en alta kaydırılmış, metin seçilebilir) ve "Logu yenile". `lines` = 200. Boş çıktı: "Log boş."
- **Yatay:** sol sütun servis satırı ve komut geçmişi, sağ sütun log; "Logu yenile" log başlığının sağında.
- **Komut geçmişi** (`command.history`): `GET servers/{id}/commands?service_id=` son 20. Cümle: "{ad}, {Eylem} komutunu verdi", alt satır zaman + sonuç rozeti. İzni olmayan ama eylem izni olana: "Komut geçmişi yalnızca yönetici ve sahibe görünür."
- **Hiç eylem ve log izni yoksa** bilgi kutusu: "Yalnızca durum görünür" / "Bu serviste eylem ve log iznin yok. Yetki için sunucu sahibine başvur."
- **403:** snackbar "Bu eylem için yetkin yok (403)" + kalıcı hata kutusu "İşlem reddedildi (403)" / "{servis} servisini {durdurma / başlatma / yeniden başlatma} iznin yok. Sunucu sahibinden izin iste." + servis yeniden yüklenir, düğme kaybolur. Kutu, sonraki başarılı eylemde veya ekrandan çıkınca kalkar.
- **`missing`:** bilgi kutusu "Servis kaldırılmış" / "Konteyner sunucuda bulunamadı. Geri gelirse izinler korunur."

## 10. Uyarı kuralları
<img src="ekranlar/10-dikey.png" width="220" alt="Uyarı kuralları dikey"> <img src="ekranlar/10-yatay.png" width="420" alt="Uyarı kuralları yatay">

- `alert.manage` izni olan her sunucu bir bölümdür (başlık sunucu adı). Satır: kural özeti + Açık/Kapalı + anahtar (`PATCH enabled`; hata olursa geri döner). Satıra dokununca düzenleme sayfası.
- Özet: "CPU > %90 · 5 dk" · "Sıcaklık > 75 °C · 5 dk" · "Ajan çevrimdışı · 2 dk" · "Servis durdu · tüm servisler" / "Servis durdu · minecraft"
- Yatayda `+` başlık satırında.
- Alt not: "Kural tetiklenince sunucu üyelerine, bildirim tercihlerine göre haber gider."
- **+ / satır → alt sayfa (çizilmedi)** "Kural ekle" / "Kuralı düzenle":

| Alan | Bileşen | Ne zaman |
|---|---|---|
| Sunucu | seçim çipleri | eklerken, birden çok sunucu varsa |
| Tür | çipler: CPU, RAM, Disk, Sıcaklık, Ajan çevrimdışı, Servis durdu | yalnızca eklerken (sonradan değişmez) |
| Servis | çipler: Tüm servisler + servisler | Servis durdu; yalnızca eklerken |
| Koşul | segment: Üzerinde (`gt`) / Altında (`lt`) | metrik türleri |
| Eşik | sayı | metrik türleri |
| Süre | sayı + birim (dakika; Servis durdu'da saniye) | hepsi |
| Önem | segment: Uyarı / Hata | hepsi |

**Kaydet** · düzenlerken "Kuralı sil" (Danger). Varsayılanlar türe göre [varsayılan kurallardan](moduller/uyarilar-ve-bildirimler.md#varsayılan-kurallar) dolar.

Snackbar: kaydedince "Kural kaydedildi", silince "Kural silindi". Listedeki açma/kapama anahtarı mesaj göstermez.

## 11. Uyarılar / Bildirimler
<img src="ekranlar/11-dikey.png" width="220" alt="Uyarılar dikey"> <img src="ekranlar/11-yatay.png" width="420" alt="Uyarılar yatay">

- **Uyarılar** başlığının altında segment: Uyarılar · Bildirimler ({okunmamış})
- **Uyarılar:** çipler Açık · Onaylanan · Çözülen; yalnızca seçilen durum listelenir. `Row/Alert` → 24, alt metin "{sunucu}, {geçen zaman}". `can_ack` ise satırın altında Onayla (yalnızca `open`) ve Çöz; ikisi de Secondary (listede art arda dolu düğme olmasın diye; Primary yalnızca 24'tedir). Snackbar: "Uyarı onaylandı" / "Uyarı çözüldü". Çöz onay istemez.
- Listenin altında "Uyarı kuralları" satırı → 10; yalnızca en az bir sunucuda `alert.manage` varsa. Sayı gösterilmez.
- **Bildirimler (çizilmedi):** satır: okunmamışsa solda 8 dp accent nokta · başlık (Body Strong) · gövde (Footnote) · zaman. Dokununca okundu işaretlenir ve `alert_id` varsa 24 açılır; `alert_id = null` ise yalnızca okundu olur. Üstte sağda "Tümünü okundu yap".
- İkisi de sonsuz kaydırma.
- **Yatay:** araç segment; altında çipler ve sağda "Uyarı kuralları" düğmesi (Secondary, y 40); satırlar tam genişlikte, Onayla ve Çöz satırın içinde sağda.

## 12. Üyeler
<img src="ekranlar/12-dikey.png" width="220" alt="Üyeler dikey"> <img src="ekranlar/12-yatay.png" width="420" alt="Üyeler yatay">

- Üye listesi (`Row/Member`): ad (kendi satırında "{ad} (sen)") · özet · ön ayar hapı · `can_edit` ise `caret-right`
- **Özet:** sahip "Tüm yetkiler" · `customized` ise "Özelleştirilmiş" · yönetici "Servisler ve üyeler" · operatör "Tüm servisler" · izleyici "Yalnızca görür"
- Üyeye dokununca → 13. `can_edit = false` ise yerine snackbar (Info): kendisi "Kendi yetkilerini değiştiremezsin." · sahip "Sahibin yetkileri değiştirilemez." · diğerleri "Bu üyenin yetkilerini değiştiremezsin."
- **Üye davet et** → 14 (yatayda başlık satırında) · not (yalnızca dikeyde): "Yetkilerini görmek veya değiştirmek için bir üyeye dokun."

## 13. Üye yetkileri
<img src="ekranlar/13-dikey.png" width="220" alt="Üye yetkileri dikey"> <img src="ekranlar/13-dikey-acik.png" width="220" alt="Üye yetkileri dikey açık tema"> <img src="ekranlar/13-yatay.png" width="420" alt="Üye yetkileri yatay"> <img src="ekranlar/13-yatay-acik.png" width="420" alt="Üye yetkileri yatay açık tema">

Durumlar: <img src="ekranlar/durum-yetki-degisiklik.png" width="190" alt="Kaydedilmemiş değişiklik"> <img src="ekranlar/durum-yetki-servis.png" width="190" alt="Servis seçimi"> <img src="ekranlar/durum-yetki-sinirli.png" width="190" alt="Sınırlı yönetici: kilitli satırlar"> <img src="ekranlar/durum-yetki-servis-sinirli.png" width="190" alt="Sınırlı yönetici: servis seçimi"> <img src="ekranlar/durum-yetki-terminal.png" width="190" alt="Terminal yetkisi onayı"> <img src="ekranlar/durum-onay-uye-cikar.png" width="190" alt="Üye çıkarma onayı">

Veri: `GET …/permissions`. Dikeyde alt menü yoktur. Yatayda sol sütun üye, ön ayar ve servisler; sağ sütun diğer yetkilerdir.

- **Üye:** avatar · ad · e-posta
- **Ön ayar:** `Segment` Yönetici · Operatör · İzleyici. Seçince bütün satırlar o ön ayarın içeriğine döner. Altındaki satır:
  - Ön ayarla aynıysa açıklama: Yönetici "Her şeyi yönetir; sunucuyu düzenleyemez ve silemez." · Operatör "Servisleri yönetir, uyarıları onaylar." · İzleyici "Yalnızca görür, işlem yapamaz."
  - Farklıysa "{Ön ayar}, özelleştirilmiş" ve **Ön ayara dön** (`Chip/Action`). Kullanıcı bu ön ayarı seçemiyorsa düğme çıkmaz
- **Servisler:** Başlat · Durdur · Yeniden başlat · Log oku. Değer "Tümü" / "{n} servis" / "Kapalı". Dokununca **servis seçimi** alt sayfası:
  - Başlık yetkinin adı · soru "{ad} hangi servisleri başlatabilsin? / durdurabilsin? / yeniden başlatabilsin?" · log: "{ad} hangi servislerin logunu okuyabilsin?" ({ad}: görünen adın ilk kelimesi)
  - `Segment` Kapalı · Seçtiklerim · Tümü. "Seçtiklerim"de servis listesi ve anahtarları; "Tümü"nde yalnızca "Sonradan eklenen servisler de buna dahildir."
  - **Tamam** sayfayı kapatır, kaydetmez. Hiç servis seçilmediyse değer "Kapalı" olur. Alt sayfa kapatılırsa seçim korunur; "Değişiklikler silinsin mi?" burada sorulmaz.
- **Uyarılar:** Onayla ve çöz ("Açık uyarıları kapatabilir") · Kuralları düzenle ("Hangi durumda uyarı çıkacağını seçer")
- **Kayıtlar:** Tüm komut geçmişi ("Kapalıyken yalnızca kendi komutlarını görür") · Raporlar ("Çalışma süresi ve kullanım özetleri") · Denetim kaydı ("Kimin ne yaptığını görür")
- **Üyeler:** Üyeleri yönet ("Davet eder, çıkarır ve yetki verir") · Terminal ("Sunucuda her komutu çalıştırabilir")
  - Terminal hiçbir ön ayarda yoktur. Üyeleri yönet kapalıyken kapalı ve soluktur; o yeniden açılınca kendiliğinden açılmaz. Sahip olmayan yönetici kilitli görür: "Yalnızca sahip verebilir".
  - Açarken onay: "{ad} için terminal açılsın mı?" · "Sunucuda her komutu çalıştırabilir ve Linux parolanı ele geçirip tam yönetici olabilir. Yalnızca tam güvendiğin kişiye aç. Yetkiyi sonra kapatman, o sırada açtığı erişimi geri almaz." · Vazgeç / Aç (Danger). Kayıt yine **Kaydet** ile yapılır.
- Not: "Her üye sunucuyu, servisleri ve uyarıları görür. Sunucuyu düzenleme, silme ve ajan eşleştirme yalnızca sahiptedir."
- **Üyeyi çıkar** (Danger quiet) → onay → 12, snackbar "Üye çıkarıldı"

**Kilitli satırlar** (`grantable` ve `presets`'ten): anahtar yerine `lock`. Açıklama `member.manage` için "Yalnızca sahip verebilir", diğerlerinde "Bu yetki sende yok". Servis satırı tümüyle kapalıysa `caret-right` yerine `lock` ve değer "Bu yetki sende yok". Alt sayfada verilemeyen servis aynı biçimde kilitlidir; "Tümü" seçilemiyorsa soluktur ve altında "“Tümü”nü yalnızca bütün servislerde yetkisi olan verebilir." yazar. Seçilemeyen ön ayar soluktur ve dokununca bir şey yapmaz; Yönetici seçilemiyorsa altında "Yönetici ön ayarını yalnızca sahip verebilir." yazar.

**Kaydetme:** Değişiklikler yerelde tutulur. Dikeyde değişiklik varken altta `Bar/Save` çıkar: "{n} değişiklik" · Vazgeç · Kaydet; içeriğin alt boşluğu bar kadar artar. Yatayda **Kaydet** başlık satırındadır, değişiklik yokken kapalıdır. {n}: değeri kayıttakinden farklı yetki sayısı; yalnızca ön ayar değiştiyse 1. Başarıda snackbar "Yetkiler kaydedildi". 403'te hata mesajı gösterilir ve veri yeniden yüklenir.

**Kaydetmeden çıkış:** "Kaydetmeden çıkılsın mı?" · "{ad} için yaptığın {n} değişiklik silinir." · Kal / Kaydetmeden çık (Danger).

## 14. Davet oluştur
<img src="ekranlar/14-dikey.png" width="220" alt="Davet oluştur dikey"> <img src="ekranlar/14-yatay.png" width="420" alt="Davet oluştur yatay">

- **Rol:** çipler `Server.assignable_roles`; varsayılan İzleyici · not: "Sahip rolü davetle verilemez." (yönetici için ek: "Yönetici rolünü yalnızca sahip verebilir.")
- **Geçerlilik süresi:** 1 gün · **7 gün** · 30 gün · Kullanım sayısı (varsayılan 1) · **Davet bağlantısı oluştur** (yatayda başlık satırında; sağ sütunda kullanım sayısı ve sonuç kartı)
- **Sonuç kartı** (yalnızca bu ekranda ve bir kez): "Davet bağlantısı" · link (Mono) · "Kod: XXXX-XXXX-XXXX" · "{n} gün geçerli · en fazla {n} kullanım · rol: {Rol}" · Kopyala (Secondary) ve Paylaş (Primary) · "Bu bağlantı bir daha gösterilmez." Rol operatörse: "Operatör katılınca bütün servisleri yönetebilir. Yetkilerini Üyeler ekranından değiştirebilirsin."
- **Etkin davetler (çizilmedi):** satır "{Rol} · {used}/{max} kullanım", alt metin "{oluşturan} · {geçerlilik bitişi}", sağda `trash` → onay. Boşsa bölüm görünmez.

## 15. Raporlar
<img src="ekranlar/15-dikey.png" width="220" alt="Raporlar dikey"> <img src="ekranlar/15-yatay.png" width="420" alt="Raporlar yatay">

- Segment 7 gün · **30 gün** · 90 gün. Yatayda araç: segment; solda dört kart 2×2, sağda grafik
- Kartlar: Çalışma süresi (`uptime_pct`; alt "Son {n} gün"; `null` ise "-" ve "Henüz veri yok") · Komut sayısı (`total`; alt "{denied} reddedildi") · Açılan uyarı (`opened`; alt "{resolved} çözüldü") · Çevrimdışı (`offline_seconds`; alt "Toplam süre")
- "Günlük komut sayısı" kartı: değer `total`, `daily_commands` çizgisi; eksende 4 tarih etiketi; dikey eksen 0'dan başlar

## 16. Denetim kaydı
<img src="ekranlar/16-dikey.png" width="220" alt="Denetim kaydı dikey"> <img src="ekranlar/16-yatay.png" width="420" alt="Denetim kaydı yatay">

- Arama "Kullanıcı veya hedef ara" · huni → filtre sayfası (çizilmedi): Başlangıç ve Bitiş tarihi (`calendar-blank`, sistem tarih seçici) · Kullanıcı (üye çipleri, `GET members`) · **Uygula** / Temizle. Etkin filtre varken hunide accent nokta.
- Çipler: Tümü · Başarılı · Reddedilen. Yatayda araç: arama ve huni; liste tek sütun, tam genişlikte
- Gün başlıkları Bugün / Dün / "12 Aralık", yeniden eskiye; satır: avatar (`actor = null` ise `hard-drives` ikonu) · [cümle](18-metinler.md#denetim-cümleleri) · saat · sonuç rozeti. Sunucu adı yazılmaz (ekran zaten tek sunucunun). Sonsuz kaydırma.

## 17. Ayarlar ve profil
<img src="ekranlar/17-dikey.png" width="220" alt="Ayarlar dikey"> <img src="ekranlar/17-dikey-alt.png" width="220" alt="Ayarlar dikey, aşağı kaydırılmış"> <img src="ekranlar/17-dikey-acik.png" width="220" alt="Ayarlar dikey açık tema"> <img src="ekranlar/17-yatay.png" width="420" alt="Ayarlar yatay"> <img src="ekranlar/17-yatay-acik.png" width="420" alt="Ayarlar yatay açık tema">

Ana renk örnekleri: <img src="ekranlar/durum-ayarlar-turkuaz.png" width="190" alt="Ana renk Turkuaz"> <img src="ekranlar/durum-ayarlar-mor-acik.png" width="190" alt="Ana renk Mor, açık tema"> <img src="ekranlar/durum-ayarlar-koyu-gri.png" width="190" alt="Koyu gri zemin, ana renk Limon">

- Profil satırı (ad, e-posta; rol rozeti yok)
- **Görünüm** (aşağıdaki tablo)
- **Kişiselleştirme:** Genel ekranı (`house`) → 32 · Sunucu sırası ve simgeler (`hard-drives`) → 34 · Terminal görünümü (`terminal`) → 35. Altında: "Bu ayarlar yalnızca bu telefonda geçerlidir."
- **Bildirimler:** Uyarı bildirimleri (anahtar = `push_enabled`) · Sessiz saatler {23:00-07:00} (anahtar) · Bildirim tercihleri (`bell`) → alt sayfa
- **Hesap:** Profili düzenle (`user`, değer "Ad") · Parolayı değiştir (`lock`) · Hesabı sil (`trash`, `status/error`) → alt sayfa
- **Bilgi:** Yardım ve destek (`question`) → 28 · Hakkında (`info`) → 29
- **Çıkış yap** (Secondary) → onay · yeni sürüm varsa üstünde aynı davranışla "Yeni sürüm" satırı · en altta sürüm: "ServerHelm {sürüm}"
- **Yatay:** sol sütun profil, Görünüm ve Kişiselleştirme, sağ sütun Bildirimler, Hesap, Bilgi ve çıkış.

| Görünüm ayarı | Bileşen | Seçenekler (varsayılan kalın) | Açıklama metni |
|---|---|---|---|
| Tema | `Row/Theme` | **Sistem** · Açık · Koyu | - |
| Koyu tema zemini | `Row/Segment` | **Siyah** · Koyu gri | yalnızca tema Sistem veya Koyu iken görünür |
| Ana renk | `Row/Accent` | **Grafit** · Mavi · Turkuaz · Mor · Limon · Pembe · Kum | sağda seçilenin adı |
| Cam efekti | `Row/Toggle` | **açık** · kapalı | Kapatınca menü düz renk olur, eski telefonlarda daha akıcıdır. |
| Animasyonlar | `Row/Toggle` | **açık** · kapalı | Kapatınca geçişler anında olur. |

- Seçim hemen uygulanır, kaydet düğmesi yoktur. Yalnızca cihazda saklanır (`shared_preferences`), sunucuya gönderilmez; çıkış yapınca ve hesap değişince kalır. Kayıt okunamaz veya değer tanınmazsa varsayılan geçerlidir.
- Ayarlar ilk kare çizilmeden okunur; açılışta yanlış tema görünmez. Durum çubuğu ikonlarının rengi telefonun değil, uygulamanın temasını izler.
- Telefonda "animasyonları kaldır" açıksa "Animasyonlar" anahtarı ne olursa olsun hareket yoktur; anahtar kullanıcının seçimini göstermeye devam eder.

**Alt sayfalar** ("Hesabı sil" dışındakiler çizilmedi)
- *Profili düzenle:* Ad soyad · E-posta (salt okunur, "E-posta değiştirilemez.") · **Kaydet**. Başarı: snackbar "Ad güncellendi".
- *Parolayı değiştir:* Mevcut parola · Yeni parola · Yeni parolayı doğrula · kural listesi (ekran 20'deki gibi) · **Parolayı güncelle**. Başarı: "Parolan güncellendi. Diğer oturumlar kapatıldı."
- *Hesabı sil:* <img src="ekranlar/durum-hesap-sil.png" width="190" alt="Hesabı sil alt sayfası"> <img src="ekranlar/durum-hesap-sil-sunucu.png" width="190" alt="Önce sunucularını sil uyarısı">
  - "Hesabın kalıcı olarak silinir, geri alınamaz." · maddeler: "Adın, e-posta adresin, oturumların ve bildirimlerin silinir." · "Paylaşılan sunuculara erişimin biter. Geçmişteki işlemlerin 'Silinmiş kullanıcı' adıyla kalır." · "Sahibi olduğun sunucuları önce silmen gerekir." · Parola (göster/gizle) · **Hesabı sil** (Danger quiet; parola boşken kapalı). Parola onay yerine geçer, ayrıca diyalog açılmaz.
  - `invalid_credentials` parola alanının altında: "Parola hatalı."
  - `owned_servers_exist`: uyarı kutusu "Önce sunucularını sil" / "Sahibi olduğun sunucuları sildikten sonra hesabını silebilirsin." + "Sunuculara git" → 4. Mobil sahipliği kendisi hesaplamaz.
  - Başarı: çıkıştaki yerel temizliğin aynısı yapılır (oturum ve FCM token'ı; görünüm ayarları kalır) → 1, snackbar "Hesabın silindi."
  - Bağlantı koptuysa sonuç bilinmez: 18'deki bağlantı metni gösterilir, sayfa açık kalır. Hesap silinmişse yeniden denemede gelen 401 oturumu kapatır.
- *Bildirim tercihleri:* üstte kapsam çipleri: Genel + sunucular. Sunucu seçiliyken anahtar "Bu sunucu için özel ayar" (kapatınca `DELETE`, genel geçerli olur). İçerik: Uyarı bildirimleri anahtarı · **Uyarı türleri** altı anahtar · Sessiz saatler anahtarı + başlangıç/bitiş saat seçici (açılınca 23:00-07:00) · "Sessiz saatte bildirim gelmez ama Uyarılar'da görünür." · **Kaydet**. Başarı: snackbar "Tercihler kaydedildi"; ekrandaki anahtarlar mesaj göstermez.
- `PUT` her zaman tam nesne gönderir; `timezone` sunucudan geldiği gibi geri yazılır.
- Android bildirim izni kapalıysa Bildirimler başında uyarı kutusu: "Bildirim izni kapalı" / "Uyarı alabilmek için izin ver." + "Ayarları aç".

## 18. Parolamı unuttum
<img src="ekranlar/18-dikey.png" width="220" alt="Parolamı unuttum dikey"> <img src="ekranlar/18-yatay.png" width="420" alt="Parolamı unuttum yatay">

- **Parolanı sıfırla** · "Hesabına bağlı e-posta adresini gir. Sıfırlama bağlantısını bu adrese göndereceğiz." · E-posta (girişte yazılan dolu gelir) · **Bağlantı gönder** → 19 · "Girişe dön"

## 19. Sıfırlama bağlantısı gönderildi
<img src="ekranlar/19-dikey.png" width="220" alt="Bağlantı gönderildi dikey"> <img src="ekranlar/19-yatay.png" width="420" alt="Bağlantı gönderildi yatay">

- `envelope-simple` · **E-postanı kontrol et** · "Bu adrese kayıtlı bir hesap varsa sıfırlama bağlantısı gönderdik: {e-posta}. Bağlantı 30 dakika geçerlidir ve yalnızca bir kez kullanılabilir." (hesabın varlığı sızdırılmaz)
- **E-posta uygulamasını aç** (varsayılan e-posta uygulaması; yoksa düğme gizli) · "Tekrar gönder · {00:59}" 60 sn kapalı · "E-posta adresini değiştir" → 18

## 20. Yeni parola belirle
<img src="ekranlar/20-dikey.png" width="220" alt="Yeni parola dikey"> <img src="ekranlar/20-yatay.png" width="420" alt="Yeni parola yatay"> <img src="ekranlar/durum-baglanti-gecersiz.png" width="190" alt="Bağlantı geçersiz durumu">

- **Yeni parola belirle** · "Parolan en az 10 karakter olmalı. Başka hesaplarda kullandığın bir parolayı seçme." · Yeni parola · Parolayı doğrula (hata: "Parolalar eşleşmiyor") · kurallar: "En az 10 karakter", "Parolalar eşleşiyor" (`check-circle` / `x-circle`) · **Parolayı güncelle** (iki kural sağlanınca açılır) → 21
- Token önceden denetlenmez. 410 gelirse aynı ekranda: `clock-counter-clockwise` · **Bağlantının süresi doldu** · "Bu sıfırlama bağlantısı artık geçerli değil. Yeni bir bağlantı iste." · **Yeni bağlantı iste** → 18 · "Girişe dön"

## 21. Parola güncellendi
<img src="ekranlar/21-dikey.png" width="220" alt="Parola güncellendi dikey"> <img src="ekranlar/21-yatay.png" width="420" alt="Parola güncellendi yatay">

- `check-circle` · **Parolan güncellendi** · "Yeni parolanla giriş yapabilirsin." · **Giriş yap** → 1. Geri tuşu da 1'e gider.

## 22. E-posta doğrulama
<img src="ekranlar/22-dikey.png" width="220" alt="E-posta doğrulama dikey"> <img src="ekranlar/22-yatay.png" width="420" alt="E-posta doğrulama yatay"> <img src="ekranlar/durum-kod-hatali.png" width="190" alt="Hatalı kod durumu">

- **E-postanı doğrula** · "{e-posta} adresine 6 haneli bir kod gönderdik. Kodu aşağıya gir." · 6 hane (tek klavye alanı; yapıştırma ve otomatik doldurma çalışır; 6. hanede kendiliğinden gönderir) · "Kodu tekrar gönder · {00:59}" · **Doğrula** · "E-posta adresini değiştir" · "Hesabı sil" → ekran 17'deki alt sayfa
- Hatalı kod: haneler Error, "Kod hatalı. Kontrol edip tekrar dene.", ilk değişiklikte temizlenir. `code_expired`: aynı görünüm, "Kodun süresi doldu." + "Yeni kod iste".
- "E-posta adresini değiştir" alt sayfası (çizilmedi): E-posta · **Kaydet** → `PATCH me/email`, snackbar "Yeni kod gönderildi".
- Geri düğmesi çıkış onayı açar (oturum açık olduğu için).

## 23. E-posta doğrulandı
<img src="ekranlar/23-dikey.png" width="220" alt="E-posta doğrulandı dikey"> <img src="ekranlar/23-yatay.png" width="420" alt="E-posta doğrulandı yatay">

- `check-circle` · **E-postan doğrulandı** · "Hesabın hazır. Şimdi ilk sunucunu ekleyebilirsin." · **Devam et** → saklı davet varsa 25, yoksa 3

## 24. Uyarı detayı
<img src="ekranlar/24-dikey.png" width="220" alt="Uyarı detayı dikey"> <img src="ekranlar/durum-push.png" width="220" alt="Push bildirimi">

- `Row/Alert` (ok işareti yok) · bilgi grubu: Sunucu (`hard-drives`) → 6 · Servis (varsa) → 9 · Tür (`cpu`) · Eşik / değer (`warning`; yalnızca metrik) · Başlangıç (`clock-counter-clockwise`; "14:41 · 5 dk önce") · Onaylayan ve Çözen (varsa: ad ve zaman; sistem çözdüyse "Kendiliğinden")
- Metrik türünde `Card/Metric`: `metrics` ucundan ilgili seri; uyarı 1 saatten yeniyse `1h`, 24 saatten yeniyse `24h`, 7 günden yeniyse `7d`, daha eskiyse grafik yok
- `can_ack` ve çözülmemişse Onayla (Secondary; yalnızca `open`) ve Çöz (Primary)
- Push'tan soğuk açılışta geri tuşu 11'e gider.
- **Yatay (çizilmedi):** sol sütun satır ve bilgi grubu, sağ sütun grafik ve düğmeler.

## 25. Daveti kabul et (çizilmedi)
Başlık "Davete katıl". Yerleşim ekran 5'in elle giriş bölümü gibidir; yatayda sol sütun kod, sağ sütun önizleme.

1. **Kod:** "Sana gönderilen kodu gir." · Davet kodu (`XXXX-XXXX-XXXX`, otomatik büyük harf ve tire) · **Devam et** → `invites/preview`. Derin bağlantıyla gelince alan dolu olur ve önizleme kendiliğinden istenir.
2. **Önizleme:** liste grubu: Sunucu · Rolün · Davet eden · Geçerlilik ("{tarih} tarihine kadar") · rol açıklaması (aşağıda) · **Katıl** → `invites/accept` → 6, snackbar "{sunucu} sunucusuna katıldın" · Vazgeç → 3
3. **Hatalar:** 404 ve 410 kod alanının altında [18](18-metinler.md#api-hata-mesajları)'deki metinle. `already_member`: bilgi kutusu "Bu sunucunun zaten üyesisin." + "Sunuculara git" → 4.

Rol açıklamaları: Yönetici "Servisleri yönetir, üye ve uyarı kuralı ekler." · Operatör "Servisleri yönetir, uyarıları onaylar." · İzleyici "Yalnızca durumu ve metrikleri görür."

## 26. Konsol
<img src="ekranlar/26-dikey.png" width="220" alt="Konsol dikey"> <img src="ekranlar/26-dikey-acik.png" width="220" alt="Konsol dikey açık tema"> <img src="ekranlar/26-yatay.png" width="420" alt="Konsol yatay"> <img src="ekranlar/26-yatay-acik.png" width="420" alt="Konsol yatay açık tema">

Durumlar: <img src="ekranlar/durum-konsol-onay.png" width="190" alt="Panelde durdurma onayı"> <img src="ekranlar/durum-konsol-operator.png" width="190" alt="İzinli operatör: reddedilen ve bilinmeyen komut">

Ekran 9'daki eylemlerin yazılarak veya öneriye dokunularak verildiği yer. **Kabuk değildir:** aşağıdaki yedi komuttan başkası sunucuya gitmez. Görsellerdeki servis adları örnektir; adlar sunucunun listesinden gelir.

**Yerleşim**
- Üst bar: geri · "Konsol", altında sunucu adı (Footnote) · "Ekranı temizle" (`eraser`, `clear` ile aynı). Yatayda sunucu adı başlığın yanındadır.
- Dikey: çıktı üstte, `Console/Panel` altta; alt menü yok. Yatay: yan menü · solda çıktı · sağda panel.
- Klavye açılınca panel onun üstüne çıkar, çıktı kısalır ve sonda kalır. Yatayda klavye açıkken öneriler tek satırda yana kayar; panel sığmıyorsa üst bar gizlenir. Yan menü yerinde kalır, klavye üstünü örter.
- Girdi: ipucu "Komut yaz", ekran okuyucu adı "Komut". Otomatik düzeltme, öneri ve büyük harf kapalı; klavyenin gönder tuşu gönder düğmesiyle ("Çalıştır") aynıdır.
- Yeni kayıtta çıktı sona kayar; kullanıcı yukarı kaydırmışsa yerinde kalır. Metin seçilebilir. Bir komutun başlığına dokunmak onu girdiye yeniden yazar, çalıştırmaz.
- İlk durumda: "Aşağıdan bir komut seç veya yaz. Yalnızca iznin olan komutlar önerilir."

**Komutlar**

| Komut | Ne yapar | `help` açıklaması |
|---|---|---|
| `status` | Sunucuyu ve servisleri yeniden yükler, yazar | sunucu ve servis durumu |
| `logs {servis}` | `POST logs`, `lines` = 200 | son log satırları |
| `restart {servis}` | onay → `POST commands` | servisi yeniden başlat |
| `start {servis}` | `POST commands` | servisi başlat |
| `stop {servis}` | onay → `POST commands` | servisi durdur |
| `help` | Önerilen komutları açıklamasıyla yazar | bu liste |
| `clear` | Çıktıyı siler, süren komutu etkilemez | ekranı temizle |

- **Ayrıştırma:** ilk sözcük komut, **kalanın tamamı** servis adıdır (ad boşluk içerebilir). Baştaki ve sondaki boşluk atılır. Komutta ve adda büyük/küçük harf ayrımı yoktur; I, İ, ı ve i aynı sayılır.
- **Öneriler:** girdi boşken veya komut yazılırken komutlar, komuttan sonra servisler; yazılana göre süzülür. Komut, en az bir serviste izni varsa önerilir; `status`, `help` ve `clear` her zaman. Servisler [ekran 9'un tablosuna](#9-servis-detayı) göre süzülür: izin var, durum uygun, etkin komut yok (log için aranmaz).
- `status`, `help` veya `clear` önerisine dokunmak hemen çalıştırır; diğerleri girdiye yazılır ve servisler çıkar. Servise dokunmak çalıştırır veya onay sorar.
- Öneri yoksa yerinde: "Böyle bir komut yok." · "Uyan servis yok." · "Başlatabileceğin durmuş servis yok." · "Bunu yapabileceğin çalışan servis yok."
- **Onay:** panel, onay diyaloğu tablosundaki başlık, metin ve düğmeleri gösterir; klavye kapanır. Geri tuşu önce onayı kapatır. Vazgeçilen komut çıktıya yazılmaz.
- **`status` çıktısı:** "CPU %34, RAM %61, Disk %72" (değer yoksa "-"), sonra servis başına ikon · ad · [durum etiketi](18-metinler.md#durum-etiketleri). Sunucu `offline` ise ilk satır "Metrikler ve servis durumu, ajan bağlanana kadar güncellenmez."; `pending` ise durum etiketi. Servis yoksa ekran 8'in boş durum başlığı.

**Komut akışı** ekran 9 ile aynıdır; snackbar ve kutu yerine kayda yazılır ve aynı satır güncellenir:

| Durum | Satır |
|---|---|
| Gönderildi | "Kuyrukta…", sonra "Yürütülüyor…" (`clock-counter-clockwise`); logda "Log isteniyor…" |
| Başarılı | "{servis} başlatıldı / durduruldu / yeniden başlatıldı" (`check-circle`, `status/success`); logda satırlar, boşsa "Log boş." |
| Başarısız | "{Eylem} tamamlanamadı: {message veya durum etiketi}" (`x-circle`, `status/error`) |
| Sunucu çevrimdışı | ayrıca "Ajan çevrimdışı. 5 dakika içinde bağlanmazsa komut iptal olur." |
| 403 | ekran 9'daki "{servis} servisini … iznin yok. Sunucu sahibinden izin iste."; logda "{servis} servisinin logunu okuma iznin yok. Sunucu sahibinden izin iste." Servisler yenilenir |
| Diğer API ve bağlantı hataları | [18](18-metinler.md#api-hata-mesajları)'deki metin |

**İzin mobilde karara bağlanmaz:** izni olmayan komut elle yazılırsa istek yine gönderilir ve backend'in 403'ü gösterilir. Aşağıdakiler ise gönderilmeden yanıtlanır:

| Durum | Satır |
|---|---|
| Bilinmeyen komut | "{x}" diye bir komut yok. Komutları görmek için help yaz. |
| Servis yazılmadı | Hangi servis? Örnek: {komut} {ilk servis} |
| Servis bulunamadı | "{x}" adlı bir servis yok. Servisleri görmek için status yaz. |
| Aynı adı taşıyan birden çok servis | "{x}" adında birden çok servis var. Komutu servisin kendi sayfasından ver. |
| Zaten çalışıyor (`start`; `running`, `unhealthy`) | {servis} zaten çalışıyor. |
| Yeniden başlıyor (`start`, `restart`; `restarting`) | {servis} yeniden başlıyor. Bitmesini bekle. |
| Zaten durmuş (`stop`, `restart`) | {servis} zaten durmuş. (`service.start` varsa:) Başlatmak için: start {servis} |
| Etkin komut var | `command_in_progress` metni |
| `missing` | `service_missing` metni |

Son beş satır eski bilgiye dayanmasın diye servis listesi, yanıttan önce bir kez yenilenir. Aynı adı taşıyan servisler önerilmez.

**Bellek:** Çıktı cihaza yazılmaz (logda sır olabilir), ekrandan çıkınca silinir ve en çok son 50 komutu tutar. Çıkınca sorgu durur, gönderilmiş komut sürer; sonucu yeniden girince `status` ile görülür. Uzun log satır satır kurulur, tek metin olarak çizilmez.

## 27. Tanıtım
<img src="ekranlar/27-dikey.png" width="220" alt="Tanıtım dikey"> <img src="ekranlar/27-dikey-acik.png" width="220" alt="Tanıtım dikey açık tema"> <img src="ekranlar/27-yatay.png" width="420" alt="Tanıtım yatay"> <img src="ekranlar/27-yatay-acik.png" width="420" alt="Tanıtım yatay açık tema">

2. ve 3. sayfa: <img src="ekranlar/27-dikey-2.png" width="220" alt="Tanıtım, ikinci sayfa"> <img src="ekranlar/27-dikey-3.png" width="220" alt="Tanıtım, üçüncü sayfa">

Uygulama ilk açıldığında, girişten önce. Üç sayfa; yana kaydırılır veya düğmeyle ilerlenir.

| Sayfa | Örnek | Başlık | Metin |
|---|---|---|---|
| 1 | Bir sunucu kartı | Sunucuların cebinde | CPU, RAM, disk ve servislerin durumunu telefonundan gör. |
| 2 | İki uyarı satırı | Sorunu ilk sen bil | Bir servis durunca veya sınır aşılınca telefonuna bildirim gelir. |
| 3 | Üç üye satırı | Yetki vererek paylaş | Arkadaşlarını davet et, kimin neyi yapabileceğini sen seç. |

- Altta sayfa noktaları · **Devam et** (son sayfada **Başla**) → 1 · üst sağda "Atla" → 1 (son sayfada yok). Örnekler uygulamanın kendi bileşenleridir, değerleri uydurmadır; dokunulmaz ve ekran okuyucu okumaz. İllüstrasyon yoktur.
- Görüldüğü yalnızca cihazda saklanır. Oturumu açık olan ve davet ya da sıfırlama bağlantısıyla açılan uygulamada **gösterilmez**. Kayıt okunamazsa gösterilir.
- Geri tuşu önceki sayfaya, ilk sayfada uygulamadan çıkar. 28'den açılınca **Başla** ve "Atla" 28'e döner.
- Yatay: solda örnek, sağda metin; altta solda noktalar, sağda düğme. "Animasyonlar" kapalıysa sayfa anında değişir. Bildirim ve kamera izni burada istenmez.

## 28. Yardım ve destek
<img src="ekranlar/28-dikey.png" width="220" alt="Yardım ve destek dikey"> <img src="ekranlar/28-dikey-acik.png" width="220" alt="Yardım ve destek dikey açık tema"> <img src="ekranlar/28-yatay.png" width="420" alt="Yardım ve destek yatay"> <img src="ekranlar/28-yatay-acik.png" width="420" alt="Yardım ve destek yatay açık tema">

Üst bar: geri · "Yardım ve destek". Bütün içerik uygulamadadır.

**Rehber:** satıra dokununca altında açılır, aynı anda biri açıktır.

| Soru | Yanıt |
|---|---|
| Sunucumu nasıl eklerim? | Önce sunucuna ServerHelm ajanını kur. Sonra Sunucular'da + düğmesine dokun, sunucuya ad ver. Sunucunda `sudo serverhelm-agent pair` komutunu çalıştır ve çıkan QR kodu okut ya da kodu yaz. |
| Servislerim neden görünmüyor? | Ajan yalnızca paylaştığın konteynerleri gösterir. Sunucunda `sudo serverhelm-agent list` ile adları gör, `sudo serverhelm-agent add {ad}` ile ekle. |
| Birini nasıl davet ederim? | Sunucunun Üyeler ekranında "Üye davet et"e dokun, rolü seç ve bağlantıyı gönder. Yetkilerini sonra tek tek değiştirebilirsin. |
| Davet koduyla nasıl katılırım? | Sunucular'da + düğmesine dokun, "Davet koduyla katıl"ı seç ve kodu gir. |
| Bildirim gelmiyor, ne yapmalıyım? | Telefonun ayarlarında ServerHelm bildirimlerine izin ver. Ayarlar'da uyarı bildirimlerinin açık, sessiz saatin kapalı olduğunu denetle. |
| Ajan çevrimdışı görünüyor. | Sunucunun açık ve internete bağlı olduğunu denetle. Sunucunda `sudo serverhelm-agent status` komutu bağlantı durumunu gösterir. |
| Terminali nasıl açarım? | Sunucunda `sudo serverhelm-agent terminal enable` komutunu çalıştır. Sonra sunucu sayfasında Terminal'e dokun ve ServerHelm parolanı yaz. |
| Hesabımı nasıl silerim? | Ayarlar'da "Hesabı sil"e dokun ve parolanı yaz. Sahibi olduğun sunucuları önce silmen gerekir. |

- Altında satır "Tanıtımı yeniden izle" → 27
- **Destek:** E-posta gönder (`envelope-simple`; alıcı `{destek}`, konu "ServerHelm destek", gövdede yalnızca uygulama sürümü ve Android sürümü; adres verilmemiş derlemede satır yok) · Hata bildir (`bug`; `https://github.com/Mustafayildiiz/ServerHelm/issues`)
- Not: "GitHub'daki bildirimler herkese açıktır. Parola, kod, adres veya log paylaşma."
- Uygulama açılamazsa snackbar: "Açılamadı. Adres: {adres}"

## 29. Hakkında
<img src="ekranlar/29-dikey.png" width="220" alt="Hakkında dikey"> <img src="ekranlar/29-dikey-acik.png" width="220" alt="Hakkında dikey açık tema"> <img src="ekranlar/29-yatay.png" width="420" alt="Hakkında yatay"> <img src="ekranlar/29-yatay-acik.png" width="420" alt="Hakkında yatay açık tema">

Üst bar: geri · "Hakkında".

- Marka karosu · **ServerHelm** · "Sunucularını mobilden izle, yetkiyle paylaş." · "Sürüm {sürüm}"
- "ServerHelm, ev sunucularını telefondan izlemek ve güvenle paylaşmak için geliştirildi. Yalnızca paylaştığın servisleri, verdiğin yetki kadar yönetir. Komut satırı erişimi, sen sunucunda ayrıca açmadıkça kapalıdır."
- Liste grubu: Gizlilik politikası (`shield-check`) → 30 · Kullanım şartları (`file-text`) → 30 · Kaynak kodu (`github-logo`) → `https://github.com/Mustafayildiiz/ServerHelm` · Açık kaynak lisansları (`scales`) → Flutter lisans sayfası

## 30. Gizlilik politikası ve Kullanım şartları
<img src="ekranlar/30-dikey.png" width="220" alt="Gizlilik politikası dikey"> <img src="ekranlar/30-dikey-acik.png" width="220" alt="Kullanım şartları dikey açık tema"> <img src="ekranlar/30-yatay.png" width="420" alt="Gizlilik politikası yatay">

Üst bar: geri · sayfanın adı. İçerik [19](19-yasal-metinler.md)'daki metnin aynısıdır: "Son güncelleme" (Footnote) · bölüm başlıkları · paragraflar ve maddeler. Metin seçilebilir; `{destek}` adresine dokununca e-posta uygulaması açılır. Yatayda tek sütundur, satır en çok 640 genişliktedir.

## 31. Terminal
<img src="ekranlar/31-dikey.png" width="220" alt="Terminal dikey"> <img src="ekranlar/31-dikey-acik.png" width="220" alt="Terminal dikey açık tema"> <img src="ekranlar/31-yatay.png" width="420" alt="Terminal yatay"> <img src="ekranlar/31-yatay-acik.png" width="420" alt="Terminal yatay açık tema">

Durumlar: <img src="ekranlar/durum-terminal-parola.png" width="190" alt="Parola sayfası"> <img src="ekranlar/durum-terminal-bitti.png" width="190" alt="Bitmiş oturum"> <img src="ekranlar/durum-terminal-kapali.png" width="190" alt="Sunucuda açılmamış terminal"> <img src="ekranlar/durum-terminal-cevrimdisi.png" width="190" alt="Terminal programı bağlı değil">

Davranış, sınırlar ve kapanma nedenlerinin metinleri: [20](20-terminal.md#31-terminal-serversidterminal). Burada yerleşim vardır. Kendi sayfasıdır, alt ve yan menü yoktur.

**Parola sayfası:** ekran açılınca alt sayfa kendiliğinden gelir: "Terminali aç" · "{sunucu} üzerinde tam erişim açılır. Devam etmek için ServerHelm parolanı yaz." · Parola · **Bağlan**. Bütün hatalar alanın altında yazar. Bağlanmadan kapatılırsa ekrandan çıkılır. Alan her kapanışta boşaltılır.

**Terminal**
- Üst bar: geri · sunucu adı, altında "Terminal" · Yapıştır (`clipboard-text`). Ayrı bir Kapat düğmesi yoktur, geri aynı işi yapar. Yatayda klavye açıkken üst bar gizlenir.
- Çıktı: JetBrains Mono, 12 dp ([35](#35-terminal-görünümü)'te 10 veya 15 seçilebilir); iki parmakla 8-24 dp. Telefonun yazı boyutu ayarını izlemez, çünkü sütun sayısı azalırdı. Dokunmak klavyeyi açar. Uzun basmak sözcük seçer, seçim varken sağ üstte **Kopyala** çıkar.
- Tuşlar, dikeyde iki satır: `Esc / - | ↑ ~` ve `Tab Ctrl ^C ← ↓ →`. Yatayda tek satır: `Esc Tab Ctrl ^C / - | ~ ← ↓ ↑ →`. Dokunma alanı en az 48 dp yüksektir. Ctrl dolu `accent` olunca sonraki tuşla birlikte gider, sonra kendiliğinden söner. `^C` tek dokunuşta Ctrl+C'dir. Tuşlar klavyeyi kapatmaz.
- Sunucudaki programlar telefonun panosuna yazamaz.

**Renkler** (35'te "Uygulamayla aynı" seçiliyken): arka plan `bg/canvas`, yazı `text/primary`. Siyah arka planla, beyaz yazıyla aynıdır; parlak siyah `text/tertiary`, diğer parlak renkler normalleriyle aynıdır.

| | Kırmızı | Yeşil | Sarı | Mavi | Mor | Camgöbeği |
|---|---|---|---|---|---|---|
| Koyu | `#FF7A70` | `#4CD07D` | `#FFB340` | `#6EA8FF` | `#D59BFF` | `#4FC3D0` |
| Açık | `#B0251D` | `#146843` | `#7A4900` | `#1F49C6` | `#7A2FA8` | `#0A5E6B` |

**Çıkış onayı:** "Terminal kapatılsın mı?" · "Çalışan işlem durur." · Vazgeç / Kapat. Bitmiş oturumda sorulmaz.

**Bitince:** çıktı kalır ve seçilebilir, tuşların yerine neden ve **Yeniden bağlan** gelir. Yeni oturum boş ekranla başlar.

**Sunucuda açılmamışsa (`disabled`):** başlık "Terminal"
- Bilgi kutusu: "Bu sunucuda terminal kapalı" · "Terminal, telefondan SSH gibi her komutu çalıştırmanı sağlar."
- Uyarı kutusu: "Açmadan önce bil" · "Terminale erişen kişi, seçtiğin Linux kullanıcısının yapabildiği her şeyi yapabilir."
- "Açmak için sunucunda çalıştır": `sudo serverhelm-agent terminal enable`, kopyala düğmesiyle
- Not: "Açınca bu sayfa kendiliğinden yenilenir."

**Program bağlı değilse (`offline`):** uyarı kutusu "Terminal bağlı değil" · "Sunucudaki terminal programına ulaşılamıyor. Sunucunun açık olduğunu denetle." Not: "Bağlanınca bu sayfa kendiliğinden yenilenir."

**İzin yoksa:** 403 alan ekranla aynıdır.

## 32. Genel ekranı ayarı
<img src="ekranlar/32-dikey.png" width="220" alt="Genel ekranı ayarı dikey"> <img src="ekranlar/32-dikey-acik.png" width="220" alt="Genel ekranı ayarı, sayı görünümü, açık tema"> <img src="ekranlar/32-yatay.png" width="420" alt="Genel ekranı ayarı yatay">

32 - 35 Ayarlar'dan açılır, kendi sayfalarıdır ve dikeyde alt menüleri yoktur. Değişiklik hemen uygulanır, kaydet düğmesi yoktur (simge sayfası dışında). Saklama kuralları Görünüm ayarlarıyla aynıdır: yalnızca telefonda, çıkıştan sonra da kalır; okunamayan bir değer yalnızca kendi ayarını varsayılana döndürür.

- **Sunucu kartı:** örnek verili kart, altında `Segment`: **Kadran** · Çubuk · Sayı. Yalnızca Genel'deki kartı değiştirir.
- **Bölümler:** Servisler, "CPU, son 24 saat", Son işlemler. Tutamaç (`dots-six-vertical`) sürüklenince sıra, anahtarla görünürlük değişir. Ekran okuyucu satırda "Yukarı taşı" ve "Aşağı taşı" eylemlerini sunar. Not: "Sırayı değiştirmek için tutamacı sürükle. Uyarılar ve çevrimdışı bilgisi gizlenemez."
- **Sabit servisler:** `service.view` olan ve eşleşmiş her sunucu için satır; değer "Otomatik" veya "{n} servis" → 33. Böyle bir sunucu yoksa bölüm görünmez.

## 33. Sabit servisler
<img src="ekranlar/33-dikey.png" width="220" alt="Sabit servisler dikey"> <img src="ekranlar/33-yatay.png" width="420" alt="Sabit servisler yatay, açık tema">

- Üst barda sunucunun adı. Başlık "Genel'de hep görünenler" ve "{n}/4"; seçilenler sürüklenerek sıralanır, anahtarla çıkarılır. Hiçbiri seçili değilse: "Servis seçmezsen sırayı uygulama belirler."
- Not: "Sağlıksız bir servis, sabit olmasa da en üstte görünür."
- **Diğer servisler:** anahtarla eklenir. Dört servis doluysa kalanlar soluklaşır ve widget ayarındaki aynı not görünür. `missing` servis listelenmez.

## 34. Sunucu sırası ve simgeler
<img src="ekranlar/34-dikey.png" width="220" alt="Sunucu sırası dikey"> <img src="ekranlar/durum-sunucu-simge.png" width="190" alt="Simge seçme alt sayfası"> <img src="ekranlar/34-yatay.png" width="420" alt="Sunucu sırası yatay, açık tema">

- Başlık "Sunucular". Not: "Genel ve Sunucular sekmesi bu sırayı kullanır. Simgeyi değiştirmek için sunucuya dokun."
- Satır: tutamaç · simge · ad · "{simge}, {renk}" veya "Simge seçilmedi" · ok. Yatayda da tek sütundur.
- "Ada göre sırala": Türk alfabesine göre, bir kez uygulanır.
- **Simge alt sayfası:** 12 simge (Sunucu, Laptop, Masaüstü, Ev, Oyun kolu, Film, Fotoğraf, Bulut, Veritabanı, Dünya, Kod, Robot) · yedi ana renk · "Yalnızca bu telefonda görünür; sunucunun adı ve diğer üyeler etkilenmez." · **Kaydet** (simge seçilmeden kapalı) · Simgeyi kaldır (yalnızca simge varken). `server.manage` gerekmez.

## 35. Terminal görünümü
<img src="ekranlar/35-dikey.png" width="220" alt="Terminal görünümü dikey, Yeşil ekran"> <img src="ekranlar/35-yatay.png" width="420" alt="Terminal görünümü yatay, açık tema">

- Başlık "Terminal". Üstte seçime göre değişen örnek çıktı.
- **Yazı boyutu:** Küçük (10) · **Orta** (12) · Büyük (15). "Terminal bu boyutla açılır. İçindeyken iki parmakla yine büyütebilirsin."
- **Renkler:**

| Seçenek | Açıklama | Zemin | Yazı | Parlak siyah |
|---|---|---|---|---|
| **Uygulamayla aynı** | Açık ve koyu temayı izler | `bg/canvas` | `text/primary` | `text/tertiary` |
| Hep siyah | Açık temada da koyu kalır | `#000000` | `#F2F2F2` | `#A3A3A3` |
| Yeşil ekran | Eski monitörler gibi tek renk | `#001A08` | `#7DF29A`, parlak `#C4FFD2` | `#4FA868` |
| Kâğıt | Krem zemin, koyu yazı | `#F6EFDF` | `#3A3226` | `#6B5F4C` |

Hep siyah, 31'deki koyu renkleri kullanır. Kâğıt: kırmızı `#A3271B`, yeşil `#3F6212`, sarı `#7A4900`, mavi `#1F4E9E`, mor `#7A2F8A`, camgöbeği `#0A5E6B`.

## Ana ekran widget'ları
<img src="ekranlar/widget-ana-ekran.png" width="220" alt="Üç widget ana ekranda"> <img src="ekranlar/widget-ana-ekran-acik.png" width="220" alt="Üç widget ana ekranda, açık tema">

Durumlar: <img src="ekranlar/widget-durumlar.png" width="420" alt="Geniş sunucu widget'ı ve özel durumlar"> <img src="ekranlar/widget-durumlar-acik.png" width="420" alt="Geniş sunucu widget'ı ve özel durumlar, açık tema">

Android'in telefon ana ekranına eklenir; kilit ekranında sunulmaz.

| Widget | Boyut (hücre) | İçerik | Dokununca |
|---|---|---|---|
| **Uyarılar** | 4×1 | Bütün sunuculardaki `open` + `acknowledged` uyarı sayısı; en yeni uyarının başlığı, sunucusu ve saati. Yoksa "Açık uyarı yok" / "Bütün sunucular" | 11; tek uyarı varsa 24 |
| **Servisler** | 4×2, 1-2 serviste daha kısa | Bir sunucudan seçilen en çok 4 servis: ikon, ad, [durum etiketi](18-metinler.md#durum-etiketleri) | Servis → 9; başlık → 8; **Başlat** (aşağıda) |
| **Sunucu** | 2×2 veya 4×2 | Bir sunucunun durumu, CPU, RAM, disk. 2×2'de çubuk; 4×2'de kadran, çalışma süresi ve sıcaklık | 6 |

**Büyütülünce** içerik alanı doldurur, ortada boşluk kalmaz:
- **Servisler:** Kutular yüksekliği paylaşır. Her servise bir satır sığacak kadar uzunsa servisler alt alta tam genişlikte dizilir.
- **Sunucu:** Yaklaşık 3 hücre ve üstünde CPU, RAM, disk büyük satırlar olur; altında biliniyorsa ping ve güç yazar. Dar boyda ada yer açmak için saat, durumun yanına geçer. Çevrimdışıyken ping ve güç yazmaz.

<img src="ekranlar/widget-buyuk.png" width="420" alt="Büyütülmüş Servisler ve Sunucu widget'ları">

**Görünüm**
- Renkler telefonun koyu/açık temasını izler; uygulamadaki tema ve ana renk seçimi uygulanmaz. Yazı tipi telefonunkidir, uygulamanın yazı tipi widget'ta güvenilir çalışmaz. Yüzde renkleri uygulamadakiyle aynı eşiklerdedir.
- Ad sığmazsa sonu "…" olur. Dokunma alanları en az 48 dp'dir; ikon ve kadranların ekran okuyucu metni vardır.
- Yanda **son başarılı yenilemenin saati** ("14:27", bugün değilse "30 Ara") ve yenile düğmesi durur. "5 dk önce" yazılmaz: widget yenilenmedikçe donar ve yanlış olur.

**Veri**
- Android'in izin verdiği en sık aralık olan **15 dakikada bir** yenilenir; pil tasarrufunda gecikebilir. Ayrıca yenile düğmesi, Başlat ve uygulamanın yeni veri alması widget'ı günceller. Ekranda widget yoksa arka plan işi de yoktur.
- Yenilenemezse eski değerler eski saatiyle kalır. Sunucu `offline` ise değerler "-" olur, durum "Çevrimdışı" yazar.
- Yeni uç yoktur: `GET /servers`, `GET /servers/{id}/services`, `GET /alerts`, `POST /services/{id}/commands`, `GET /commands/{id}`.
- Son değerler cihazda uygulamanın özel alanında durur; çıkışta ve oturum kapanınca silinir. Log, komut geçmişi ve üye bilgisi tutulmaz.

**Oturum:** Backend yenileme anahtarını her kullanımda değiştirir ve eskisi yeniden gelirse oturumu kapatır ([06](06-kimlik-ve-yetki.md#kullanıcı-kimliği)). Bu yüzden:
- Uygulama ve widget aynı süreçte çalışır ve yenilemeyi **ortak tek kilitle** yapar. Kilidi alan önce saklanan anahtarı yeniden okur; başkası yenilemişse onu kullanır.
- Yeni anahtar, onunla istek gönderilmeden önce saklanır. Arka plan işi yenileme sürerken iptal edilmez.
- Uygulama açıkken arka plan işi kendi yenilemesini yapmaz, uygulamanınkini kullanır.

**Başlat**
- Yalnızca servis `stopped`, sunucu `online`, `service.start` izni var ve etkin komut yoksa görünür. Onay sormaz, uygulamayı açmaz.
- Dokununca satır "Başlatılıyor…" olur ve düğme kalkar. Sonuç en çok 60 sn izlenir, sonra servisler yenilenir. Çift dokunma tek komut üretir (`idempotency_key`).
- Başarısızsa satırda "Başlatılamadı" yazar, sonraki yenilemede gerçek durum döner. 403'te veri yenilenir ve düğme kaybolur.
- **Durdur ve Yeniden başlat widget'ta yoktur.** Telefonun kilidi açıkken onaysız ve yanlışlıkla dokunulabilir.

| Durum | Widget'ta | Dokununca |
|---|---|---|
| Oturum yok | **Giriş yap** · "Görmek için uygulamada giriş yap." | 1 |
| Sunucu silindi veya üyelik bitti | **Erişim yok** · "Bu sunucunun üyesi değilsin." | 4 |
| Sunucu eşleşme bekliyor | Durum etiketi, değerler "-" | 6 |
| Seçilen servis `missing` | Durum etiketi, düğme yok | 9 |
| Hiç yüklenmedi | "Yükleniyor…" | - |

**Ayar**

<img src="ekranlar/widget-ayar-dikey.png" width="220" alt="Servisler widget'ının ayarı"> <img src="ekranlar/widget-ayar-acik-dikey.png" width="220" alt="Servisler widget'ının ayarı, açık tema"> <img src="ekranlar/widget-ayar-sunucu-dikey.png" width="220" alt="Sunucu widget'ının ayarı">

- Servisler ve Sunucu eklenirken açılır; sonra widget'a uzun basınca eski seçimle yeniden açılır ve düğmede **Kaydet** yazar. Uyarılar'ın ayarı yoktur. Bir widget'tan birden çok eklenebilir.
- Başlık "Servisler widget'ı" veya "Sunucu widget'ı". **Sunucu** bölümünden biri seçilir; tek sunucu varsa seçili gelir.
- **Servisler** bölümü sunucu seçilince görünür: "3/4 seçili" ve 1-4 servis. Sunucuda en çok 4 servis varsa hepsi açık, fazlaysa hepsi kapalı gelir. 4'ten fazlaysa "En çok 4 servis seçebilirsin.", 4'ü dolunca "Başkasını seçmek için önce birini kapat." yazar ve kalan satırlar kapanır. `missing` servis listelenmez. Başka sunucu seçilince seçim baştan başlar.
- **Ekle** dikeyde altta sabit, yatayda sağ üsttedir; seçim tamamlanmadan kapalıdır. Seçim yapılmadan çıkılırsa widget eklenmez.
- Oturum yoksa "Giriş yap" · "Widget eklemek için önce uygulamada giriş yap.", sunucu yoksa "Henüz sunucu yok" · "Widget eklemek için önce uygulamada bir sunucu ekle."; ikisinde de **Uygulamayı aç**.
