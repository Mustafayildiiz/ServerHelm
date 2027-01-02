# 13 - Karar Kaydı

Yeni karar sona eklenir. Karar değişirse satır silinmez, durumu "Yerini K-xx aldı" yapılır.
**Kaynak:** S = proje sahibi seçti · V = belgelerdeki boşluğu kapatmak için varsayılan olarak alındı, itiraz edilebilir.

## Ürün ve kapsam
| No | Karar | Neden | Kaynak |
|---|---|---|---|
| K-01 | Belgelerde takvim yok; iş sırası bağımlılıkla belirlenir | Süre planlaması belgelerin konusu değil | S |
| K-02 | Figma'daki 23 ekranın tamamı v1'de; e-posta doğrulama ve parola sıfırlama dahil | Tasarım hazır | S |
| K-03 | Uyarı detayı (24) ve Daveti kabul et (25) ekran listesine eklendi | Push ve davet akışı bunlarsız tamamlanmıyor | S (25), V (24) |
| K-04 | Zamanlanmış görev, yedek, oyuncu sayısı, AI özeti V2; tabloları v1 migration'ında | Önceki kapsam kararı korundu | S |
| K-05 | Arayüz tek dilli (Türkçe) | Hedef kullanıcı | S |

## Altyapı
| No | Karar | Neden | Kaynak |
|---|---|---|---|
| K-10 | Backend geliştiricinin bilgisayarında, Cloudflare Tunnel ile yayınlanır (önceki VPS kararının yerini aldı) | Altyapıya para harcanmayacak; uyuyan ücretsiz katmanlar long-poll'u bozar | S |
| K-11 | Mevcut bir alan adının alt alan adı kullanılır; gerçek ad repoya yazılmaz | Ücretsiz; depo herkese açık | S / V (gizleme) |
| K-12 | E-posta SMTP ile, sağlayıcıdan bağımsız; geliştirmede Mailpit | Sağlayıcı sonradan seçilebilir | V |
| K-13 | Makefile yok; Go komutları ve `go tool` | Geliştirme makinesi Windows | V |
| K-14 | Ajan yalnızca Linux'ta desteklenir (geliştirmede WSL2) | Hedef ev sunucusu Linux; systemd | S |
| K-15 | Ana kaynak repo `docs/`; Obsidian buradan eşitlenir | Agent'lar issue'dan doğrudan okuyabilsin | S |
| K-16 | Geliştirme ve yayın ayrı compose projesi ve veritabanı kullanır | Örnek kullanıcıların parolası herkese açık depoda | V |

## Ajan ve komutlar
| No | Karar | Neden | Kaynak |
|---|---|---|---|
| K-20 | Ajan yalnızca `serverhelm.enable=true` etiketli konteynerleri görür | Karar sunucu sahibinde kalır | S |
| K-21 | `external_ref` konteyner adıdır | Kimlik, yeniden oluşturmada değişir ve izinler kaybolurdu | V |
| K-22 | Servis senkronu tam listedir; ayrı `/events` ucu kaldırıldı | Tek yol, daha az tutarsızlık; olayları backend farktan üretir | V |
| K-23 | Komut en fazla bir kez teslim edilir, yeniden gönderilmez | "İki kez çalışma" riski, "çalışmama" riskinden kötü | V |
| K-24 | `acked` komut 120 sn'de sonuç gelmezse `timeout` | Ajan çökerse komut sonsuza dek asılı kalıyordu | V |
| K-25 | Servis başına tek etkin yaşam döngüsü komutu | Çakışan başlat/durdur | V |
| K-26 | `idempotency_key` kullanıcı bazında benzersiz | Başkasının anahtarıyla çakışma/bilgi sızması | V |
| K-27 | Log çıktısı 24 saat sonra silinir | Loglarda sır olabilir | V |
| K-28 | Çıkarılan üyenin önceden kuyruğa giren komutu çalışmaya devam eder (en çok 5 dk) | Verildiği anda yetkiliydi; ek iptal mantığı gerekmez | V |
| K-29 | Ajan yalnızca `ack` onaylanırsa yürütür | Backend `timeout` derken eylemin gerçekleşmesini önler | V |

## Yetki ve kimlik
| No | Karar | Neden | Kaynak |
|---|---|---|---|
| K-30 | Uyarı onaylama/çözme operatör ve üstü (`alert.ack`) | Ekran listesi ile matris çelişiyordu | S |
| K-31 | Davet hem link hem elle kod | Derin bağlantı açılmazsa yedek yol | S |
| K-32 | Eşleştirmede tüm geçersiz kodlar 404 | 410 ayrımı bilgi sızdırıyordu | V |
| K-33 | Davette 410 ayrımı var | Kod tahmin edilemez ve giriş ister; net mesaj daha yararlı | V |
| K-34 | Kısa kodlar pepper'lı HMAC ile saklanır | 6-8 haneli kodun düz hash'i kırılabilir | V |
| K-35 | Token zinciri `replaced_by` yerine `family_id` ile | Aile iptali tek sorgu | V |
| K-36 | Reddedilen komut denemesi denetime yazılır | Güvenlik modelinin kanıtı; Figma'da filtresi var | V |
| K-37 | Demo reddi, izin canlı geri alınarak gösterilir | Arayüz izinsiz düğmeyi zaten gizliyor | S |
| K-38 | Yeni izin kodları: `server.view`, `command.history`, `report.view`, `alert.ack` | Bu ekranların izni tanımsızdı | V |
| K-39 | Yöneticinin yetkisi düşünce davetleri iptal edilir | Eski yetkiyle üye eklenebilirdi | V |

## Uyarı ve veri
| No | Karar | Neden | Kaynak |
|---|---|---|---|
| K-40 | Uygulamadan durdurma "servis düştü" uyarısı üretmez | Beklenen durum | S |
| K-41 | Varsayılan kurallar sunucuyla birlikte oluşur | Kural yazmadan da uyarı gelsin; eşikler Figma'dan | V |
| K-42 | Bildirim tüm üyelere, tercihlerine göre gider | Tüm üyeler uyarıyı görebiliyor | V |
| K-43 | Elle çözülen uyarı, koşul düzelmeden yeniden açılmaz | Aksi hâlde 10 sn sonra geri gelirdi | V |
| K-44 | `server_status_events` tablosu eklendi | Çalışma süresi % için veri kaynağı yoktu | V |
| K-45 | `user_tokens` tablosu eklendi | E-posta doğrulama ve parola sıfırlama | S (kapsam) |
| K-46 | `metric_samples` partition'sız; günlük özet kaldırıldı | 7 günlük veri küçük; günlük özeti kullanan ekran yok | V |
| K-47 | Metrikler sunucu düzeyinde; konteyner başına metrik yok | Figma'daki "jellyfin: CPU" örnek metindi | V |
| K-48 | Sessiz saat kritik uyarıları da susturur; bildirim yine listede görünür | Tek, tahmin edilebilir kural | V |

## Belge ve arayüz
| No | Karar | Neden | Kaynak |
|---|---|---|---|
| K-49 | İş paketlerinin ana kaynağı `docs/isler/`; GitHub issue'ları aynı metnin kopyasıdır | Belgeler GitHub'a erişmeden de yetmeli | S |
| K-50 | Ekran görüntüleri, ölçüler ve metinler repoda tutulur; Figma'ya erişim gerekmez | Aynı neden | S |
| K-51 | Hata, bildirim, e-posta, web ve denetim metinleri tek dosyada ([18](18-metinler.md)) | Backend ve mobil aynı metni kullansın | V |
| K-52 | Atanabilir roller `Server.assignable_roles` ile backend'den gelir | Mobil rol adına göre karar vermiyor | V |
| K-53 | `latest_metrics` çevrimdışıyken son bilinen değerdir; `service_count` kaldırılmış servisi saymaz | Tanımsızdı | V |
| K-54 | Yalnızca `token_expired` oturum yenileme başlatır | Yanlış mevcut parola da 401 döner; oturumu kapatmamalı | V |
| K-55 | Doğrulama kodu e-posta konusuna yazılmaz | Kilit ekranında görünürdü | V |
| K-56 | Uygulama ikonu Phosphor `hard-drives` | Figma'da ikon çizilmedi; marka karosunda bu simge var | V |
| K-57 | Çizilmemiş yüzeyler (kural formu, tercihler, filtreler, etkin davetler, ekran 25) [17](17-ekran-ayrintilari.md)'de tarif edildi | Agent'lar varsayım yapmasın | V |

## Geliştirme sırasında alınanlar
| No | Karar | Neden | Kaynak |
|---|---|---|---|
| K-58 | Başarısız `start`/`restart`, `stop_expected` bayrağını değiştirmez | Uygulamadan durdurulan servis için yanlış "durdu" uyarısı gelirdi | S |
| K-59 | `timeout` olan `stop`'tan sonra servis çalışıyorsa `stop_expected` kalkar | Sonraki gerçek çökme uyarı üretmezdi | S |
| K-60 | Parola sıfırlanınca cihaz token'ları silinir | Oturumu kapanan telefona bildirim gitmeye devam ederdi | S |
| K-61 | Sunucudan çıkan üyenin o sunucuya ait bildirimleri silinir | Erişimi biten kişi eski uyarıları görmeye devam ederdi | V |
| K-62 | `Server.agent_paired` alanı eklenir | Eşleşmiş ama henüz bağlanmamış sunucu, eşleşmemiş gibi görünüyor ve yeniden eşleştirme 409 veriyordu | S |
| K-63 | Yeni görünüm: kadranlı "Köprüüstü" düzeni, Barlow yazı ailesi, yeni renkler ([MASTER](../design-system/serverhelm/MASTER.md)). Ekran 3'teki kadran kartının yerini K-70 aldı | Eski arayüz beğenilmedi; üç yön ve iki karışım denenip seçildi | S |
| K-64 | Menü cam hap: seçili sekme genişleyip adını açar, yatayda aynı menünün yan hâli kullanılır | İki yönde aynı hareket | S |
| K-65 | Tema, ana renk, cam efekti ve animasyonlar ayarlardan değişir; varsayılan ana renk Grafit. "Saydamlığı azalt" ayarının yerini "Cam efekti" alır | İstek | S |
| K-66 | Cam yalnızca menüdedir; alt sayfa ve diyalog opaktır ve alt sayfa yalnızca kayar | "Sunucuyu düzenle" açılırken takılıyordu; büyük bulanık yüzey her karede yeniden hesaplanıyordu | V |
| K-67 | "Animasyonları kaldır" telefon ayarı yalnızca hareketi kapatır, camı kapatmaz | İki ayrı ayar olunca eski tek "düşük efekt" anlamını yitirdi | V |
| K-68 | Ana renk seçenekleri yeşil, turuncu ve kırmızı içermez; uygulama ikonu, e-posta ve web sayfaları ana rengi izlemez | O renkler durum anlatır; ikon ve e-posta cihaz ayarını bilemez | V |
| K-69 | Yeni görünüm ve performans, M-6'dan önce ayrı bir pakettir (M-9) | Kalan ekranlar iki kez yapılmasın | S |
| K-70 | Genel ekranında sunucu başına bir işlemci kadranı yerine yana kayan kartlar vardır; her kart bir sunucunun CPU, RAM ve disk kadranlarını ve diğer bilgilerini gösterir. Alttaki sunucu listesi kalktı | İstek; liste aynı veriyi iki kez gösterirdi | S |
| K-71 | (Terminal için K-98 ile değişti; konsol aynen kalır) Terminal yerine yalnızca izinli servis komutlarını çalıştıran bir konsol eklenir (ekran 26, M-10). Kabuk açılmaz, backend ve ajan değişmez | İstek; tam terminal, telefonu ele geçirene sunucunun tamamını verirdi | S |
| K-72 | Konsolda öneriler izne göre süzülür, ama elle yazılan izinsiz komut backend'e gönderilir | Yetki kararı yalnızca backend'dedir; ret denetim kaydına da böyle düşer | V |
| K-73 | Konsol çıktısı yalnızca bellekte durur, ekrandan çıkınca silinir | Logda sır olabilir | V |
| K-74 | "Konsol" satırını sunucunun her üyesi görür | Komut izinleri servis bazlıdır, sunucu yanıtında yoktur; `status` herkese açıktır | V |
| K-75 | Yayın, geliştiricinin bilgisayarı yerine sürekli açık duran eski bir laptopta (Ubuntu Server, Docker) çalışır; K-10'un barındırma yeri değişti, Cloudflare Tunnel aynı | Ana bilgisayar kapanınca sistem durmasın; ek maliyet yok | S |
| K-76 | K-20 genişledi: etikete ek olarak sunucu sahibi `sudo serverhelm-agent add <ad>` ile konteyner paylaşabilir. Liste root'un yazdığı `/etc/serverhelm/services` dosyasındadır | Docker çalışan konteynere etiket eklemeye izin vermez; yeniden oluşturmak kesinti ve veri kaybı riski taşır. Karar yine sunucu sahibinde kalır | S |
| K-77 | Servisler Compose proje adına göre gruplanır; toplu başlatma mobilde sırayla tekil komut göndererek yapılır. Toplu durdurma yoktur | Elle gruplama gerekmez; yetki ve denetim servis başına kalır, yeni uç gerekmez. Toplu durdurma uygulamanın kendi altyapısını da kapatabilirdi | S |
| K-78 | İmzalı APK, `main`'deki mobil değişikliklerden GitHub release olarak herkese açık yayınlanır; telefondaki güncelleme kullanıcı onayıyla kurulur | Elle derleme ve dosya taşıma kalksın. Alan adı APK'nın içinde görünür; bu kabul edildi (depoda yine yazılmaz) | S |
| K-79 | Yetki rol bazlı değil **üye bazlıdır**; rol, yetkileri açan bir ön ayardır ve her yetki ayrıca değiştirilebilir. Servis yetkileri her üyede kapalı, seçilen servisler veya tüm servisler olabilir | İstek; tek bir yetki farkı için rolün tamamını değiştirmek gerekiyordu | S |
| K-80 | Kimse kendinde olmayan yetkiyi veremez ve kendi yetkisini değiştiremez. `member.manage`'ı yalnızca sahip verir, ona sahip üyeyi yalnızca sahip düzenler | Yöneticiler birbirini çıkarabilir veya yeni yönetici atayabilirdi | S |
| K-81 | Operatör ön ayarı bütün servislerde yetkiyle başlar. Mevcut operatörlerin yetkisi geçişte değişmez, "özelleştirilmiş" görünürler | Ön ayar tek başına işe yaramalı | S |
| K-82 | Geçişte etkin operatör davetleri iptal edilir | "Servis izni olmadan başlar" sözüyle oluşturulmuşlardı; yeni içerikle fazla yetki verirlerdi | V |
| K-83 | Eski servis izni uçları, M-12 yayına çıkana kadar çalışır | Backend `main`'den kendiliğinden güncellenir; telefondaki eski sürüm bozulmamalı | V |
| K-84 | Yetki kaydı tüm kümeyi tek istekte değiştirir, mobil verilebilecekleri backend'den alır (`grantable`) | Yarım kalan değişiklik olmaz; kural tek yerde kalır (K-52) | V |
| K-85 | Genel ekranında kartların altında, görünen sunucunun servisleri, son 24 saatlik CPU grafiği ve son üç işlemi gösterilir. Yeni uç yoktur; satırda yalnızca Başlat veya Yeniden başlat vardır | Uyarı yokken ekranın yarısından fazlası boştu; en sık yapılan iş tek dokunuşa iner. Durdurma kesinti yaptığı için ayrıntı ekranında kalır | S |
| K-86 | Genel ekranında uyarılar liste yerine kartların üstünde tek satırdır | Uyarılar bütün sunuculara, bölümler tek sunucuya aittir; arada dursalar hangi servisin hangi sunucuda olduğu karışırdı | S |
| K-87 | Yeni sürüm bildirimi yalnızca **sürüm numarası yükselince** gider; aynı numarayla yayınlanan ara APK'lar sessizdir | Her mobil değişiklik APK yayınlıyor, bir günde birkaç tane olabiliyor; her birinde bildirim gitse kullanıcı bildirimleri kapatır | S |
| K-88 | Bildirimi backend değil, APK'yı yayınlayan iş akışı bir FCM konusuna gönderir. Uygulama ayrıca GitHub'dan kendisi bakar | Yayını bilen yer orasıdır; backend'de yeni uç, tablo ve yoklama gerekmez. Bildirimi kapalı olan da yeni sürümü görür | S |
| K-89 | Yasal metinler, yardım ve tanıtım uygulamanın içindedir; yeni web sayfası veya uç yoktur | Bağlantı olmadan açılır, backend değişmez | S |
| K-90 | Kayıtta onay kutusu yerine düğmenin altında kabul cümlesi vardır; kabul ayrıca kaydedilmez | Ek adım ve tablo gerektirmez. Gizlilik metni bilgilendirmedir, rıza istenmez | V |
| K-91 | Destek adresi repoya yazılmaz, derlemede verilir | Depo herkese açıktır; adres değişince kod değişmez | V |
| K-92 | Hesap silinince `users` satırı silinmez, **anonimleştirilir**: ad, e-posta, parola, oturumlar, cihazlar ve bildirimler gider, geçmişte "Silinmiş kullanıcı" kalır | Komut ve denetim kayıtları başkalarının sunucularının geçmişidir. Satır silinse ya onlar da silinirdi ya da işlemi "Sistem" yapmış görünürdü | S |
| K-93 | Silinen hesap `disabled` durumunu kullanır, ayrı durum ve tablo değişikliği yoktur | Mevcut bütün denetimler bu durumu zaten reddediyor; yeni değer birinden kaçabilirdi | S |
| K-94 | Sahibi olduğu sunucu varken hesap silinmez; kullanıcı önce sunucularını siler | Sunucu silmek diğer üyeleri de etkiler. Her biri adı yazılarak ayrı onaylanır; sahiplik devri kapsam dışıdır | S |
| K-95 | Hesap silme parola ister, hemen uygulanır ve geri alınamaz; bekleme süresi ve onay e-postası yoktur | Açık kalmış telefon yetmemeli. Sunucular önceden silindiği için geri alma zaten işe yaramazdı | S |
| K-96 | Denetim kaydı herkes için 1 yıl, IP adresi 90 gün saklanır; hesap silinince IP'ler hemen silinir. `account.deleted` kaydı süresizdir | Süresiz kişisel veri tutmanın gerekçesi yok; IP hiçbir ekranda görünmez, yalnızca kötüye kullanım incelemesi içindir. Hesaba özel ayrı süre yerine tek kural daha basittir | S |
| K-97 | Hesap silme belgeleri, B-13 ve M-16 art arda, M-15'ten sonra birleştirilir | Sözleşme testleri belgeyi kodla karşılaştırır; gizlilik metni de uygulamada henüz olmayan bir özelliği söz vermemeli | V |
| K-98 | Sahip ve sahibin izin verdiği yönetici için gerçek terminal eklenir ([20](20-terminal.md)). K-71'in "kabuk açılmaz" kısmı kalktı | Proje sahibinin isteği; sunucular onundur ve kalan riski kabul etti | S |
| K-99 | Kabuğu ajan değil, sunucuda ayrıca açılan `serverhelm-terminal` açar; servis seçilen Linux kullanıcısıyla çalışır, `sudo` parola sorar | Ajanın kısıtları bozulmaz, root çalışan yeni süreç olmaz. Telefonu ve hesabı ele geçiren yine de root olamaz | S |
| K-100 | Terminal yetkisini yalnızca sahip verir, yalnızca `member.manage` olan üyeye; hiçbir ön ayarda yoktur | İstek "sahip ve izinli yönetici" idi; yetki kararında rol adına bakılmadığı için (06) yöneticinin ölçütü bu yetkidir | V |
| K-101 | Terminal akışı WebSocket'tir, kopunca oturum biter, içeriği saklanmaz | Tuş başına HTTP isteği yavaş olur; yeniden bağlanma ara bellek ister, içinde parola olabilir | V |
| K-102 | Terminalin sözleşmesi kod gelene kadar `docs/20`'dedir ve kodla aynı PR'da 04, 06, 11, 18 ve 19'a taşınır | Testler o belgeleri kodla karşılaştırır; erken yazılan satır `main`'i kırar | V |
| K-103 | Ana ekrana üç widget eklenir: Uyarılar, Servisler, Sunucu. Yalnızca **Başlat** vardır; durdurma ve yeniden başlatma yoktur | İstek. Widget onay soramaz ve kilidi açık telefonda herkes dokunabilir; başlatmanın zararı küçüktür | S |
| K-104 | Widget uygulamanın oturumunu kullanır, yenileme ortak tek kilitle yapılır; yeni uç ve ayrı anahtar yoktur | Backend değişmez, uzun ömürlü ikinci bir anahtar oluşmaz. Gerçek telefonda oturum düşerse yalnızca widget'a ait, dar yetkili bir anahtar yeniden değerlendirilir | V |
| K-105 | Widget'ta geçen süre değil yenileme saati yazar | Widget kendiliğinden yenilenmez; "5 dk önce" donup yanlış kalır | V |
| K-106 | Açılışta kısa, hareketli bir açılış ekranı vardır; süs amaçlı hareket yasağının tek istisnasıdır | İstek. Boş ekran yerine uygulamanın işareti görünür; ekran hazır olunca kesildiği için süre eklemez | S |
| K-107 | Ping, sunucudan ServerHelm adresine TCP bağlantısının kurulma süresidir; telefondan veya ICMP ile ölçülmez | Ajan yalnızca backend'e bağlanır, üçüncü bir adrese istek gitmez ve ek yetki gerekmez. Adres Cloudflare arkasındaysa en yakın Cloudflare noktasına olan süredir; sunucunun internet bağlantısını gösterir, oyuncunun gecikmesini değil | V |
| K-108 | Fan hızı gösterilmez, fan denetlenmez | Hedef laptop fan sensörü bildirmiyor. Denetim root yetkisi ister, yanlış ayar başında kimse yokken makineyi ısıtır; sıcaklık uyarısı zaten var | S |
| K-109 | Sistem bilgisi heartbeat ile gelir, yalnızca son değeri saklanır | Grafiği istenmedi; metrik tablosu ve özetler büyümez. Gerekirse sonradan örneğe eklenir | V |
| K-110 | Koyu tema siyah zemin ve nötr gri yüzeylerdir; mavi ton yoktur | İstek: mavimsi griler telefonda lacivert görünüyordu. Açık tema değişmez. Belgelerdeki eski ekran görselleri önceki tonla kalır | S |
| K-111 | APK her mobil birleştirmede değil, birkaç iş bitince elle başlatılan iş akışıyla yayınlanır; o sırada sürüm numarası da yükselir | İstek: her işten sonra yeni APK gerekmiyor. Toplu yayın tek kurulum ve tek bildirim demektir. K-78'in otomatik yayın kısmının yerine geçer | S |
| K-112 | Kişiselleştirme ayarları yalnızca telefonda saklanır, hesapla eşitlenmez | Backend ve diğer üyeler etkilenmez; sunucuyu düzenleme yetkisi olmayan üye de kendi sırasını ve simgesini seçer. Bedeli: telefon değişince yeniden seçilir | V |
| K-113 | Yeni ana renkler Limon, Pembe ve Kum'dur; yeşil, turuncu ve serbest renk seçici yoktur | Yeşil "çalışıyor", turuncu "uyarı" rengiyle karışır. Seçici okunmayan yazı üretebilir | S |
| K-114 | Genel'de bölümler gizlenebilir; uyarı satırı, çevrimdışı kutusu ve yeni sürüm satırı gizlenemez. Sağlıksız servis, sabit servislerin de önünde durur | Kişiselleştirme bir sorunu saklamamalı | V |
| K-115 | Koyu temaya Koyu gri zemin seçeneği eklendi; varsayılan siyahtır (K-110) | İstek. İki zemin de nötr gridir | S |
