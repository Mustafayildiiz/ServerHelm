# 05 - UI/UX Rehberi

- **Ekran görüntüleri, metinler ve ayrıntılı davranış:** [17 - Ekran Ayrıntıları](17-ekran-ayrintilari.md). Figma'ya erişim **gerekmez**.
- **Figma (isteğe bağlı):** [ServerHelm - Mobil UI](https://www.figma.com/design/HO6KAaGIDyMeHg2buz5Tcj)
- **Tasarım sistemi** (renk, yazı, boşluk, cam, ikon): [`design-system/serverhelm/MASTER.md`](../design-system/serverhelm/MASTER.md). Bileşen ölçüleri: [`BILESENLER.md`](../design-system/serverhelm/BILESENLER.md).
- Figma ile bu dosya çelişirse **bu dosya geçerlidir** ([bilinçli sapmalar](#figmadan-bilinçli-sapmalar)).

## İlkeler
- Ana değer: **hızlı durum + hızlı karar**. Bildirimden bulguya tek dokunuş.
- Kullanıcı yetkisi olmayan eylemi **görmez**; görünürlük yalnızca `capabilities`'ten gelir. Asıl koruma backend'dedir.
- Tehlikeli eylem onay diyaloğu ister: durdur, yeniden başlat, üyeyi çıkar, sunucuyu sil, ajan anahtarını iptal et, daveti iptal et, kuralı sil. Hesap silme onay yerine parola ister. Konsolda (26) aynı soru diyalog yerine alt panelde sorulur.
- Tek elle kullanım, dikey ve yatay yön, metin ölçeği 1.0-1.3. Temel çerçeve 360×800.
- Görünüm kullanıcınındır: tema (Sistem, Açık, Koyu), koyu tema zemini, ana renk, cam efekti ve animasyonlar Ayarlar'dan değişir ([ekran 17](17-ekran-ayrintilari.md#17-ayarlar-ve-profil)); Genel ekranı, sunucu sırası ve terminal de düzenlenir (32 - 35). Renkler yalnızca token'dan gelir.
- Cam efekti **yalnızca menüdedir**; diğer her şey opaktır. "Cam efekti" kapalıyken menü de opak olur.
- Durum rengi tek başına anlam taşımaz: renk + ikon + metin. Kartta ve uyarı satırında metnin yerini duruma özgü ikon tutar; ekran okuyucu durumu okur ([MASTER §2](../design-system/serverhelm/MASTER.md#durumun-anlatımı)).
- Akıcılık bir özelliktir: hareketler yalnızca konum ve opaklık değiştirir, ekranda en çok bir bulanıklık katmanı bulunur ([MASTER §7](../design-system/serverhelm/MASTER.md#7-hareket)).
- Arayüz Türkçe. Kullanıcıya "sen" diye hitap edilir. Emoji, neon, gradyan ve süs illüstrasyonu yoktur.

## Navigasyon
Alt menü, cam bir haptır: **Genel · Sunucular · Uyarılar · Ayarlar**. Seçili sekme genişleyip adını açar, diğer üçü yalnızca ikondur; arkasındaki cam mercek yeni sekmeye damla gibi uzayarak kayar. Yatayda aynı menü soldadır ve aşağı doğru açılır. Kimlik ekranlarında (1, 2, 18-23) ve tanıtımda (27) menü yoktur. Konsolda (26) dikeyde menü gizlidir, çünkü komut alanı alttadır; yatayda yan menü durur.

Yatayda sayfanın başlığı, ana aracı (arama, dönem veya ana düğme) ve üst bar düğmeleri tek, sabit bir satırdadır; `+` da buradadır.

**Açılış yönlendirmesi:** oturum yok ve tanıtım hiç görülmedi → Tanıtım · oturum yok → Giriş · e-posta doğrulanmamış → E-posta doğrulama · aksi → Genel. Davet linki oturumsuz açılırsa kod saklanır; giriş/kayıt/doğrulama bitince davet ekranı açılır.

## Ekranlar (35)
`:id` sunucu, `:sid` servis, `:uid` kullanıcı kimliğidir. Figma sütunu: dikey / yatay düğüm kimliği. Düğüm bağlantısı: `https://www.figma.com/design/HO6KAaGIDyMeHg2buz5Tcj?node-id=9-2` (`:` yerine `-`).

| # | Ekran | Rota | Görebilen | Figma | Uçlar |
|---|---|---|---|---|---|
| 1 | Giriş | `/login` | - | 9:2 / 9:23 | `auth/login` |
| 2 | Kayıt | `/register` | - | 9:46 / 9:73 | `auth/register` |
| 3 | Genel | `/home` | herkes | 9:101 / 9:266 | `GET servers`, `GET alerts?status=open,acknowledged`; görünen sunucu için `GET servers/{id}/services`, `metrics?range=24h`, `commands` |
| 4 | Sunucu listesi | `/servers` | herkes | 10:613 / 10:742 | `GET servers` |
| 5 | Sunucu ekle / eşleştir | `/servers/add`, `/servers/:id/pair` | herkes / `server.manage` | 10:867 / 10:916 | `POST servers`, `POST servers/:id/pair` |
| 6 | Sunucu detayı | `/servers/:id` | üye | 10:965 / 10:1107 | `GET/PATCH/DELETE servers/:id`, `agent/revoke`, `GET servers/:id/commands` |
| 7 | Metrik grafikleri | `/servers/:id/metrics` | üye | 10:1249 / 10:1408 | `GET servers/:id/metrics` |
| 8 | Servis listesi | `/servers/:id/services` | üye | 10:1547 / 10:1679 | `GET servers/:id/services` |
| 9 | Servis detayı | `/services/:sid` | üye | 10:1790 / 10:1876 | `GET services/:sid`, `commands`, `logs`, `GET commands/:id` |
| 10 | Uyarı kuralları | `/alert-rules` | `alert.manage` olan sunucu varsa | 11:896 / 11:965 | `alert-rules` |
| 11 | Uyarılar / Bildirimler | `/alerts` | herkes | 11:1034 / 11:1118 | `GET alerts`, `ack`, `resolve`, `notifications` |
| 12 | Üyeler | `/servers/:id/members` | `member.manage` | 11:1202 / 11:1293 | `members` |
| 13 | Üye yetkileri | `/servers/:id/members/:uid/permissions` | `member.manage` | 11:1390 / 11:1481 | `GET/PUT members/:uid/permissions`, `DELETE members/:uid` |
| 14 | Davet oluştur | `/servers/:id/invite` | `member.manage` | 12:1141 / 12:1201 | `invites` |
| 15 | Raporlar | `/servers/:id/reports` | `report.view` | 12:1268 / 12:1350 | `reports` |
| 16 | Denetim kaydı | `/servers/:id/audit` | `audit.read` | 12:1434 / 12:1543 | `audit-logs` |
| 17 | Ayarlar ve profil | `/settings` | herkes | 12:1653 / 12:1738 | `me`, `me/password`, `me/delete`, `me/notification-preferences`, `auth/logout` |
| 18 | Parolamı unuttum | `/forgot-password` | - | 24:1395 / 24:1417 | `auth/forgot-password` |
| 19 | Sıfırlama bağlantısı gönderildi | `/forgot-password/sent` | - | 24:1441 / 24:1464 | `auth/forgot-password` |
| 20 | Yeni parola belirle | `/reset-password` | - | 24:1489 / 24:1527 | `auth/reset-password` |
| 21 | Parola güncellendi | `/reset-password/done` | - | 24:1567 / 24:1579 | - |
| 22 | E-posta doğrulama | `/verify-email` | doğrulanmamış | 24:1593 / 24:1625 | `auth/verify-email`, `auth/resend-verification`, `PATCH me/email`, `me/delete` |
| 23 | E-posta doğrulandı | `/verify-email/done` | - | 24:1659 / 24:1671 | - |
| 24 | Uyarı detayı | `/alerts/:id` | üye | 13:880 / yok | `GET alerts/:id`, `ack`, `resolve`, `metrics` |
| 25 | Daveti kabul et | `/invite` | doğrulanmış | yok | `invites/preview`, `invites/accept` |
| 26 | Konsol | `/servers/:id/console` | üye | 84:1910 / 85:1782 | `GET servers/:id`, `GET servers/:id/services`, `POST services/:sid/commands`, `POST services/:sid/logs`, `GET commands/:id` |
| 27 | Tanıtım | `/welcome` | - | yok | - |
| 28 | Yardım ve destek | `/help` | herkes, oturumsuz da | yok | - |
| 29 | Hakkında | `/about` | herkes, oturumsuz da | yok | - |
| 30 | Gizlilik politikası / Kullanım şartları | `/legal/privacy`, `/legal/terms` | herkes, oturumsuz da | yok | - |
| 31 | Terminal | `/servers/:id/terminal` | `terminal.open` | yok | `GET servers/:id`, `POST servers/:id/terminal`, `GET terminal/:session_id/stream` (WebSocket) |
| 32 | Genel ekranı ayarı | `/settings/home` | herkes | yok | `GET servers` |
| 33 | Sabit servisler | `/settings/home/services/:id` | `service.view` | yok | `GET servers/:id/services` |
| 34 | Sunucu sırası ve simgeler | `/settings/servers` | herkes | yok | `GET servers` |
| 35 | Terminal görünümü | `/settings/terminal` | herkes | yok | - |

Derin bağlantılar: `https://<alan-adı>/davet/{kod}` → 25, `https://<alan-adı>/sifirla/{token}` → 20.

### Ekran notları
Özet kurallar; ayrıntı ve metinler [17](17-ekran-ayrintilari.md)'dedir.
- **3, 4, 6:** `server.manage` varsa sunucu kartındaki kalem düğmesi "Sunucuyu düzenle" alt sayfasını bulunulan ekranın üstünde açar.
- **4:** "+" menüsü iki seçenek sunar: **Sunucu ekle** ve **Davet koduyla katıl** (ekran 25). Filtreler `health` alanıdır.
- **5:** Önce ad ve açıklama girilir (`POST servers`), sonra QR taranır ya da kod yazılır. Akış yarıda kalırsa sunucu "Eşleşme bekliyor" olarak listede kalır ve detayından sürdürülür. Kamera izni reddedilirse elle kod alanı kullanılır.
- **6:** Bağlantılar `capabilities`'e göre görünür. Sahip eylemleri alt sayfadadır: düzenle, ajan anahtarını iptal et, sil. Silmek için sunucu adı yazılır. Çevrimdışıyken `status=queued` komutlar listelenir.
- **9:** Eylem düğmeleri = `capabilities` ∩ servis durumu. `active_command` varken düğmeler kapalıdır ve durum gösterilir. Log elle istenir. Komut geçmişi yalnızca `command.history` ile görünür.
- **10:** Kurallar, `alert.manage` izni olan sunuculara göre gruplanır. Ekle/düzenle alt sayfadadır.
- **11:** Üstte iki bölüm: **Uyarılar** (Açık, Onaylanan, Çözülen) ve **Bildirimler** (okunmamış sayısı). Onayla/Çöz yalnızca `can_ack` ile görünür.
- **12:** Üyeye dokununca yetkileri açılır (13); `can_edit = false` ise nedeni söylenir.
- **13:** Ön ayar seçilir, her yetki ayrıca değiştirilir, hepsi tek seferde kaydedilir. Kişinin veremeyeceği yetkiler kilitli görünür.
- **14:** Oluşan link ve kod yalnızca bir kez gösterilir (kopyala / paylaş). Altta etkin davetler ve iptal vardır.
- **17:** Alt sayfalar: profili düzenle (ad), parolayı değiştir, hesabı sil, bildirim tercihleri (genel + sunucu bazlı: tür seçimi, sessiz saat). Görünüm ve kişiselleştirme ayarları yalnızca cihazda saklanır.
- **20:** Oturum açıkken link gelirse de çalışır; başarıda yerel oturum silinir.
- **25:** Kod alanı → önizleme (sunucu adı, rol, davet eden) → **Katıl**. `already_member` ise "Zaten üyesin" ve sunucuya git düğmesi.
- **26:** Yalnızca ekran 9'daki eylemler; kabuk değildir. Öneriler `capabilities` ∩ servis durumu. Servis adları sunucunun listesinden gelir, hiçbir oyuna özel komut yoktur.
- **31:** Gerçek kabuktur ve 26'dan ayrıdır. Her açılışta parola istenir, hiçbir şey cihaza yazılmaz, ekran görüntüsü alınamaz. Kurallar: [20](20-terminal.md).
- **32 - 35:** Ayarlar > Kişiselleştirme. Yalnızca telefonda saklanır, hiçbir şey sunucuya yazılmaz.

## Durumlar
Görüntüleri [17](17-ekran-ayrintilari.md) ve [18](18-metinler.md)'de; aşağıdakiler Figma düğüm kimlikleridir.

| Durum | Figma |
|---|---|
| Sunucu listesi boş / yükleniyor / hata | 13:3 · 13:63 · 13:119 |
| Servis listesi boş / yükleniyor / hata | 13:170 · 13:214 · 13:267 |
| Servis detayı: sahip / izinli operatör / izleyici | 13:314 · 13:402 · 13:463 |
| Yetkisiz eylem (403) | 13:513 |
| Onay: servisi durdur / üyeyi çıkar / cam efekti kapalı | 13:579 · 13:645 · 13:724 |
| Genel: üçten fazla sunucu / cam efekti kapalı | 53:4517 · 53:4568 |
| Ayarlar: ana renk Turkuaz / Mor (açık) · kaydırılmış | 53:4612 · 53:4645 · 49:2361 |
| Sunucuyu düzenle, açık tema | 53:4738 |
| Konsol: durdurma onayı / izinli operatör | 85:3485 · 85:3551 |
| Üye yetkileri: değişiklik / servis seçimi / sınırlı yönetici / onun servis seçimi | 90:3564 · 90:3683 · 90:3770 · 90:3893 |
| Üye yetkileri, açık tema: dikey / yatay | 88:3866 · 89:3987 |
| Konsol, açık tema: dikey / yatay | 84:2009 · 85:1884 |
| Açık tema, dikey: 1 / 3 / 9 / 17 | 9:407 · 9:451 · 10:1963 · 49:2310 |
| Açık tema, yatay: 1 / 3 / 9 / 17 | 9:428 · 9:586 · 10:2048 · 53:3420 |
| Ajan çevrimdışı, kuyrukta komut | 13:790 |
| Push bildirimi | 13:869 |
| Doğrulama kodu hatalı / sıfırlama bağlantısı geçersiz | 24:1686 · 24:1721 |
| Terminal: bekliyor / eşleşti / süre doldu | 27:5 · 27:33 · 27:47 |
| E-posta: parola sıfırlama / doğrulama kodu | 27:59 · 27:76 |

Diğer ekranların yükleniyor, boş ve hata durumları aynı `State/Feedback` bileşeniyle yapılır. **403 alan ekran** hata mesajını gösterir ve kaynağı yeniden yükler; böylece kaybolan yetkinin düğmesi de kalkar. **404 alan ekran** "Bu sunucuya artık erişimin yok" der ve listeye döner.

## Yenileme
| Ekran | Ne zaman yenilenir |
|---|---|
| Tüm veri ekranları (26 ve açık terminal hariç) | Açılışta, uygulama öne gelince, aşağı çekince |
| 3, 4, 6, 8, 11 | Ayrıca görünürken 30 sn'de bir |
| 3, Son 24 saat grafiği | Ekranla birlikte değil, görünürken 5 dakikada bir (veri aralığı kadar) |
| 3 ve 17, yeni sürüm | Açılışta ve öne gelince, en çok günde bir kez; yeni sürüm bildirimi gelince hemen |
| 7 | Ayrıca 1 saat aralığında 30 sn'de bir |
| 9 | Kendiliğinden **yenilenmez**; yalnızca etkin komut varken komut 2 sn'de bir sorulur, komut bitince ve 403'te servis yeniden yüklenir |
| 24 | Push ile açılınca ve onayla/çöz sonrası |
| 31 | Terminal kapalı veya bağlı değilken 10 sn'de bir; kullanılabilir olunca parola sayfası açılır |
| 26 | Servis listesi: açılışta, uygulama öne gelince, `status` ile, komut bitince ve 403'te. Etkin komut veya log varken 2 sn'de bir sorulur. Aşağı çekince yenileme yoktur |

Arka planda sorgu yapılmaz. Zamanlı yenileme hata verirse eldeki veri korunur, tam ekran hata gösterilmez.

## Bileşen eşlemesi
Figma bileşen adı Flutter widget adının temelidir (`Card/Server` → `ServerCard`).

`Badge/Status` · `Button` · `Button/Icon` · `Chip/Filter` · `Chip/Command` · `Chip/Action` · `Switch` · `Meter` · `Gauge` · `Segment` · `Swatch` · `Field/Text` · `Field/Code` · `Bar/Search` · `Bar/Save` · `Chart/Line` · `Card/Metric` · `Card/Server` · `Card/Carousel` · `Card/Stat` · `Row/Service` · `Row/ServiceCompact` · `Row/Command` · `Row/Alert` · `Row/Member` · `Row/Audit` · `Row/Setting` · `Row/Toggle` · `Row/Theme` · `Row/Accent` · `State/Feedback` · `Console/Panel` · `Console/Entry` · `Glass/TabBar` · `Glass/NavRail` · `Glass/TopBar` · `Glass/FAB` · `Glass/Snackbar` · `Glass/Dialog` · `Glass/ContextMenu` · `Glass/Sheet`

## Figma'dan bilinçli sapmalar
| Figma | Uygulama | Neden |
|---|---|---|
| Ekran 3'te kartların altında yalnızca uyarı listesi | Uyarı satırı, Servisler, Son 24 saat, Son işlemler | K-85, K-86; Figma güncellenmedi, görseller uygulamanın bileşenleriyle üretildi |
| "12 gündür çalışıyor" | "12 gün çalışıyor" | Biçim [18](18-metinler.md#biçimler)'de; ek uyumu gerekmez |
| Bileşen görselindeki diyalogda "bağlı oyuncuların bağlantısı kesilir" | "Bu servisi kullananların bağlantısı kesilir." | Oyuncu sayısı V2 |
| Davet ve sıfırlama adresi `serverhelm.app/…` | Yapılandırılan alan adı, kod `XXXX-XXXX-XXXX` | Örnek adresti |
| Uyarı kuralları listesinde "servis düştü" yok | Listede var | FR-50 |
| "Kural tetiklenince yetkili üyelere…" | "…sunucu üyelerine, tercihlerine göre…" | FR-51 |
| Çalışan serviste Başlat düğmesi görünür | Yalnızca duruma uygun düğmeler | Anlamsız komut önlenir |
| Durum ekranlarında "Rol: …" hapı | Yok | Yalnızca anlatım içindi |
| Sunucu listesinde filtre düğmesi (dikey ve yatay) | Yok | Çipler yeterli |
| Bileşen görsellerinde "siz" | Hep "sen" | Dil kuralı |
| Ekran 25, 27-30 ve ekran 24'ün yatay hâli yok | Mevcut bileşenlerle kurulur | Figma'da çizilmedi; 27-30'un görselleri uygulamadan üretildi |

## Demo senaryosu
Hazırlık: sahip gerçek telefonda, operatör Google Play'li emülatörde. Operatörün `minecraft` için başlat/durdur izni var, `jellyfin` için durdur izni var.

1. Operatör `minecraft` servisini başlatır → başarılı.
2. Operatörün `jellyfin` ekranı açıkken sahip, Üye yetkileri ekranında Durdur için `jellyfin`'i kapatıp kaydeder. Operatör **Durdur**'a basar → backend **403** döner, net hata görünür, düğme kaybolur.
3. Sunucuda `docker stop minecraft` çalıştırılır → sahibe push gelir, dokununca uyarı detayı açılır.
4. Sahip uyarıyı onaylar, servisi uygulamadan başlatır → uyarı kendiliğinden çözülür.
5. Denetim kaydında başarılı ve **reddedilen** eylemler görünür.
