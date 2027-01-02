# 02 - Gereksinimler

Öncelik: **M** = mutlaka (v1), **S** = olmalı (v1), **V2** = ilk sürümde yapılmaz.
Her gereksinimin uç, tablo, ekran ve test karşılığı [14 - İzlenebilirlik](14-izlenebilirlik.md) dosyasındadır.

## Hesap ve kimlik
| ID | Gereksinim | Ö |
|---|---|---|
| FR-01 | Kullanıcı ad, e-posta ve parola (en az 10 karakter) ile kayıt olur | M |
| FR-02 | Giriş, çıkış ve oturum yenileme yapılır | M |
| FR-03 | Kullanıcı profilini görür, görünen adını günceller; e-posta salt okunurdur | S |
| FR-04 | Kullanıcı bildirim tercihlerini (açık/kapalı, uyarı türü, sessiz saat) genel veya sunucu bazlı ayarlar | M |
| FR-05 | E-posta 6 haneli kodla doğrulanır; doğrulanmamış kullanıcı sunucu işlevlerini kullanamaz, e-postasını düzeltip yeni kod isteyebilir | M |
| FR-06 | Parola, e-postaya gelen tek kullanımlık bağlantıyla sıfırlanır; tüm oturumlar kapanır | M |
| FR-07 | Kullanıcı mevcut parolasını vererek parolasını değiştirir; diğer oturumlar kapanır | S |
| FR-08 | Uygulama ilk açıldığında ne işe yaradığını anlatan, atlanabilen üç sayfalık tanıtım gösterilir | S |
| FR-09 | Gizlilik politikası, kullanım şartları, yardım, destek ve hakkında sayfaları uygulamadan açılır; ilk ikisi kayıttan önce de okunur | M |
| FR-90 | Kullanıcı parolasını vererek hesabını uygulamadan siler; kişisel verileri silinir veya anonimleştirilir, tüm oturumları kapanır. Sahibi olduğu sunucuları önce siler | M |

## Sunucu ve eşleştirme
| ID | Gereksinim | Ö |
|---|---|---|
| FR-10 | Kullanıcı sunucu kaydı oluşturur; ajan terminalde eşleştirme QR'ı ve kodu gösterir | M |
| FR-11 | Sahip mobilde QR'ı tarar veya kodu girer, ajan eşleşir; kod tek kullanımlık ve 10 dk geçerlidir | M |
| FR-12 | Sunucu durumu (çevrimiçi/çevrimdışı) heartbeat ile belirlenir | M |
| FR-13 | Sahip sunucuyu siler; ajan anahtarı geçersiz olur | S |
| FR-14 | Sahip sunucu adını ve açıklamasını düzenler | M |
| FR-15 | Sahip ajan anahtarını iptal eder ve sunucuyu yeniden eşleştirir | M |

## Telemetri
| ID | Gereksinim | Ö |
|---|---|---|
| FR-20 | Ajan CPU, RAM, disk, sıcaklık ve ağ metriklerini 30 sn'de bir gönderir | M |
| FR-21 | Mobil son değerleri ve 1 saat / 24 saat / 7 gün grafiklerini gösterir | M |
| FR-22 | Ham metrik saatlik özete çevrilir; ham veri 7 gün, özet 1 yıl saklanır | S |
| FR-23 | Sunucu raporu (7/30/90 gün): çalışma süresi %, çevrimdışı süre, komut sayısı, reddedilen komut, açılan/çözülen uyarı, günlük komut grafiği | M |
| FR-24 | İnternet kesintisinde ajan en fazla son 1 saatlik metriği tamponlar ve bağlantı gelince gönderir | S |
| FR-25 | Sunucunun ping süresi, güç ve pil durumu, ağ hızı, RAM ve disk miktarı ve yeniden başlatma gereği gösterilir; okunamayan değer gösterilmez | S |

## Servisler ve komutlar
| ID | Gereksinim | Ö |
|---|---|---|
| FR-30 | Ajan yalnızca sunucu sahibinin paylaştığı konteynerleri (`serverhelm.enable=true` etiketli veya `add` ile eklenmiş) bildirir; servis listesi buna göre güncellenir | M |
| FR-31 | Yetkili kullanıcı servise başlat/durdur/yeniden başlat komutu verir | M |
| FR-32 | Komut kuyruğa girer, ajan alır, sonucu bildirir; durumu mobilde izlenir | M |
| FR-33 | Aynı istek ikinci kez komut üretmez; aynı komut iki kez yürütülmez | M |
| FR-34 | Yetkili kullanıcı servis logunun son satırlarını görür | S |
| FR-36 | Komut geçmişi yönetici ve sahibe gösterilir | S |
| FR-37 | Kullanıcı, izinli olduğu servis komutlarını ve logu konsol ekranında yazarak veya öneriye dokunarak kullanır; konsol FR-31 ve FR-34 dışında bir eylem sunmaz | S |
| FR-38 | Servisler Compose projesine göre gruplu gösterilir; kullanıcı gruptaki izinli ve durmuş servisleri tek düğmeyle sırayla başlatır | S |
| FR-39 | Sahip ve sahibin izin verdiği yönetici, sunucuda ayrıca açılmış olmak koşuluyla uygulamadan gerçek bir terminal açar; `sudo` Linux parolasını sorar. İçerik saklanmaz, açılış ve kapanış denetlenir ([20](20-terminal.md)) | S |
| FR-35 | Oyun sunucusu için oyuncu sayısı gösterilir | V2 |

## Rol ve yetki
| ID | Gereksinim | Ö |
|---|---|---|
| FR-40 | Üyeye sunucu bazlı rol (ön ayar) atanır ve değiştirilir ([yetki verme sınırına](06-kimlik-ve-yetki.md#yetki-verme-sınırı) uygun) | M |
| FR-41 | Her yetki üye bazında açılıp kapatılır; başlat, durdur, yeniden başlat ve log yetkisi tüm servisler veya seçilen servisler için verilir | M |
| FR-42 | Davet oluşturulur: süreli, kullanım sınırlı, bir ön ayar taşır | M |
| FR-43 | Tüm yetki kontrolleri backend'de yapılır | M |
| FR-44 | Üyenin yetkileri ekrandan topluca kaydedilir; değişiklik denetim kaydına yazılır | M |
| FR-45 | Etkin davetler listelenir ve iptal edilir | S |
| FR-46 | Davet, linkle veya elle girilen kodla açılır; kullanıcı sunucuyu ve rolü görüp onaylar | M |
| FR-47 | Üye sunucudan çıkarılır; izinleri ve oluşturduğu etkin davetler geçersiz olur | M |

## Uyarılar ve bildirimler
| ID | Gereksinim | Ö |
|---|---|---|
| FR-50 | Metrik eşiği, "ajan çevrimdışı" ve "servis düştü" için uyarı kuralı tanımlanır; yeni sunucuda varsayılan kurallar hazır gelir | M |
| FR-51 | Uyarı açılınca sunucu üyelerine tercihlerine göre push gider | M |
| FR-52 | Yetkisi olan üye uyarıyı onaylar veya çözer; koşul düzelince uyarı kendiliğinden çözülür | S |
| FR-53 | Kullanıcı bildirimlerini listeler ve okundu işaretler | S |
| FR-54 | Uygulamadan bilerek durdurulan servis "servis düştü" uyarısı üretmez | M |
| FR-55 | Push'a dokununca ilgili uyarının detayı açılır | M |
| FR-56 | Sürüm numarası yükselen bir APK yayınlanınca oturumu açık telefonlara bildirim gider; dokununca indirme başlar | S |
| FR-57 | Uygulama yeni sürümü kendisi de denetler ve Genel ile Ayarlar'da gösterir | S |
| FR-58 | Telefonun ana ekranına uyarı, servis ve sunucu widget'ı eklenir; izinli kullanıcı durmuş servisi widget'tan başlatır ([17](17-ekran-ayrintilari.md#ana-ekran-widgetları)) | S |
| FR-59 | Kullanıcı arayüzü telefonunda düzenler: renkler, Genel ekranının kartı ve bölümleri, sabit servisler, sunucu sırası ve simgesi, terminal görünümü ([17](17-ekran-ayrintilari.md#32-genel-ekranı-ayarı)) | S |

## Denetim
| ID | Gereksinim | Ö |
|---|---|---|
| FR-60 | Komut, üye, rol, izin, davet, kural, uyarı ve sunucu ayarı değişiklikleri denetim kaydına yazılır | M |
| FR-61 | Sahip ve yönetici denetim kaydını filtreleyerek görür | S |
| FR-62 | Yetkisizlikten reddedilen (403) komut denemeleri denetim kaydına yazılır | M |
| FR-63 | Denetim kaydı 1 yıl, içindeki IP adresi 90 gün saklanır | S |

## AI
| ID | Gereksinim | Ö |
|---|---|---|
| FR-70 | Olay/log özeti üretilir; AI komut çalıştırmaz | V2 |
| FR-71 | Her AI çağrısı kaydedilir; loglardaki sırlar maskelenir | V2 |

## Arama ve filtreleme
| ID | Gereksinim | Ö |
|---|---|---|
| FR-80 | Sunucu, servis ve denetim listeleri aranır ve filtrelenir (alanlar: [11](11-api-sozlesmesi.md)) | M |

## Fonksiyonel olmayan gereksinimler
| ID | Gereksinim |
|---|---|
| NFR-01 | Ajan çevrimiçiyken komut ajana 3 sn içinde ulaşır (long-poll) |
| NFR-02 | Beklenmeyen konteyner durması 30 sn içinde push üretir (FCM gecikmesi hariç) |
| NFR-03 | Ağ üzerindeki tüm üretim trafiği HTTPS'tir; yalnızca yerel geliştirmede HTTP kullanılır |
| NFR-04 | Parola, token ve kodlar yalnızca hash olarak saklanır; loglarda ve repoda bulunmaz |
| NFR-05 | Her veri ekranında Yükleniyor / Hata (yeniden dene) / Boş durumu vardır |
| NFR-06 | Android 10+; dikey ve yatay; metin ölçeği 1.0-1.3; koyu ve açık tema (telefonun ayarını izler veya uygulamadan seçilir) |
| NFR-07 | Metin kontrastı ≥ 4.5:1, dokunma alanı ≥ 48 dp |
| NFR-08 | Backend tek örnek (single instance) çalışır; yatay ölçekleme hedeflenmez |
| NFR-09 | Arayüz, e-posta ve API hata mesajları Türkçedir; kod, tablo ve alan adları İngilizcedir |
