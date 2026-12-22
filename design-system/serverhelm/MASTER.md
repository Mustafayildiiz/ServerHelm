# ServerHelm - Tasarım Sistemi (MASTER)

**Durum: ONAYLANDI** (Figma'ya uygulandı, bkz. STATUS.md)
Kaynak: ui-ux-pro-max çıktısı (`skill-output.md`) + "Görsel yön" ve "Yasak" kuralları. Çelişkide kurallar geçer (bkz. "Skill çelişkileri").
> **Güncel değerler §1-§7'dedir** ve Figma değişkenleriyle eşleştirilmiştir. §8-§12 geçmiş ve gerekçe kaydıdır; çelişkide §1-§7 geçer. Ekran ve davranış kuralları: [`docs/05-ui-ux.md`](../../docs/05-ui-ux.md).

Platform: Android 10+, Flutter, 360x800 dikey / 800x360 yatay. Arayüz dili Türkçe.

## 1. Stil yönü
Modern iOS, sakin ve profesyonel araç hissi. Geniş boşluk, büyük başlıklar, yuvarlak köşeler, tek vurgu rengi.
- İçerik (kart, liste, grafik, log, form) **opak**. Cam yalnızca yüzen katmanlarda: alt menü / navigasyon rayı, üst bar, bottom sheet, onay diyaloğu, bağlam menüsü, yüzen eylem butonu.
- Ekranda aynı anda en fazla 2-3 cam katman (Flutter'da `BackdropFilter` pahalı).
- Skill stili: **Liquid Glass** (yalnızca sistem krom/navigasyon için uygun) kullanıldı; "Dark Mode OLED" stilinin neon/glow önerileri **reddedildi**.

## 2. Renk (iki mod, tek token seti)
Tüm bileşen ve ekranlar değişkene bağlanır, ham hex yok. Kontrast oranları betikle hesaplandı.

| Token | Koyu | Açık | Kullanım |
|---|---|---|---|
| bg/canvas | #000000 | #F2F2F7 | Ekran zemini (nötr siyah, iOS) |
| bg/surface | #1C1C1E | #FFFFFF | Kart, liste, grafik, form |
| bg/raised | #2C2C2E | #EBEBF0 | İç içe yüzey, seçili satır, girdi zemini |
| border/separator | #38383A | #D8D8DC | Yalnızca satır ayracı (kartlarda kenarlık yok) |
| text/primary | #FFFFFF | #000000 | Başlık, gövde |
| text/secondary | #AEAEB2 | #48484A | Yardımcı metin |
| text/tertiary | #98989D | #636366 | Zaman damgası, ipucu (cam üstünde kullanılmaz) |
| accent/default | #409CFF | #0B5FD1 | **Tek vurgu**: seçili sekme, birincil buton, bağlantı |
| accent/on | #000000 | #FFFFFF | Vurgu dolgusu üstündeki metin |
| status/success | #30D158 | #1B7A40 | Online, başarılı |
| status/warning | #FF9F0A | #8A5400 | Uyarı |
| status/error | #FF6961 | #C42B2B | Hata, tehlikeli eylem, kritik uyarı |
| status/neutral | #98989D | #636366 | Offline, bilinmiyor, beklemede |

Durum rozeti: renk + ikon + metin (renk tek başına anlam taşımaz). Durum zemini (`status/*-bg`) = durum renginin %16 (koyu) / %12 (açık) opaklığı; metin/ikon durum rengi.

Yardımcı token'lar (koyu / açık): `accent/subtle` vurgu %12 / %8 · `overlay/scrim` siyah %60 / %35 · `chart/grid` beyaz %8 / siyah %8 · `control/thumb` #636366 / #FFFFFF.

Kontrast (metin / surface): koyu 16.3 · 8.1 · 5.8 (primary/secondary/tertiary); açık 18.9 · 7.8 · 5.6. Vurgu: koyu 7.0, açık 5.9. Durum renkleri (surface üstünde): koyu 6.4-10.1, açık 5.4-6.3. Hepsi >= 4.5.

## 3. Yazı tipi
**Inter** (arayüz) + **JetBrains Mono** (log, ID, sayısal sütunlar). İki aile, ikisi de OFL.
- Gerekçe: SF Pro yalnızca Apple platformlarına lisanslı, kullanılmaz. Inter, SF'e en yakın ekran odaklı nötr grotesk; Türkçe karakterleri (ğ ş ı İ ç ö ü) tam destekler, tablo rakamları var, Flutter'da `google_fonts` ile veya pakete gömülü kullanılır. Skill'in önerdiği Playfair/Karla (restoran) ve Fira Code başlık eşleşmesi ürüne uymadığı için alınmadı.

| Stil | Boyut/Satır | Ağırlık | Not |
|---|---|---|---|
| Large Title | 32/40 | 700 | Sayfa başlığı (iOS büyük başlık) |
| Title | 22/28 | 600 | Bölüm başlığı |
| Headline | 17/24 | 600 | Kart başlığı, satır adı |
| Body | 16/24 | 400 | Gövde |
| Callout | 15/22 | 400 | İkincil gövde |
| Footnote | 14/20 | 400 | Zaman damgası, yardımcı metin |
| Caption | 12/16 | 500 | Yalnızca grafik ekseni ve rozet içi kısaltma |
| Mono | 14/20 | 400 | Log, ID, kod |
Gövde en az 14. Metin ölçekleme 1.0-1.3 desteklenir (auto layout).

## 4. Boşluk ve yarıçap
- Boşluk (4/8 pt): 4, 8, 12, 16, 20, 24, 32, 40, 48. Ekran kenar boşluğu 16 (yatayda 24). Kart iç boşluğu 16. Öğeler arası 8/12/16.
- Dokunma alanı >= 48x48 dp. Alt menü 60 yüksek (328 geniş, tam yuvarlak); yatay nav rayı 80 × 254, dikey ortalı; üst bar 56; FAB 56.
- Yarıçap ölçeği: **r8** (rozet köşesi, küçük öğe, sparkline) · **r12** (buton, girdi, segment) · **r16** (kart, liste grubu) · **r24** (sheet üstü, diyalog, yüzen bar) · **full** (rozet hapı, tab bar hapı, FAB, anahtar). Başka değer yok.

## 5. İkon seti
**Phosphor Icons** (MIT, `phosphor_flutter`), Regular ağırlık; seçili durumda Fill. 24 dp, çizgi kalınlığı tutarlı. Emoji yok. SF Symbols kullanılmaz (lisans). Figma'da resmi Phosphor SVG'leri vektör olarak kullanılır.
Çekirdek: house, hard-drives, bell, gear, play, stop, arrow-clockwise, check-circle, warning, x-circle, wifi-slash, qr-code, magnifying-glass, funnel, users, shield-check, clock-counter-clockwise, scroll, chart-line, file-text, plus, trash, pencil-simple, caret-right.

## 6. Cam tarifi
Arka plan bulanıklığı + yarı saydam dolgu + 1 px kenar (`glass/edge`) + üstte parlak, altta hafif iç gölge + **tek** yumuşak dış gölge. Başka gölge/glow yok.

| Bileşen | Bulanıklık | Dolgu koyu | Dolgu açık | Dış gölge (x y bulanıklık) | Gölge siyahı koyu / açık |
|---|---|---|---|---|---|
| Glass/Bar (alt menü, ray, üst bar kontrolleri, FAB, bağlam menüsü, snackbar) | 30 | #2C2C2E %66 | #FFFFFF %76 | 0 8 24 | %50 / %14 |
| Glass/Sheet | 36 | #1C1C1E %80 | #FFFFFF %85 | 0 -8 32 | %40 / %12 |
| Glass/Dialog | 40 | #2C2C2E %88 | #FFFFFF %90 | 0 16 40 | %45 / %16 |

| Ortak token | Koyu | Açık |
|---|---|---|
| `glass/edge` (1 px kenar) | beyaz %30 | beyaz %90 |
| `glass/highlight` (iç gölge 0 1 1) | beyaz %45 | beyaz %100 |
| `glass/hairline` (dış çizgi) | yok | siyah %6 |
| `glass/active` / `glass/active-edge` (seçili sekme) | beyaz %16 / %22 | siyah %7 / %6 |

Bulanıklık değerleri Figma'nın "radius" değeridir; Flutter `ImageFilter.blur` sigma ister. Başlangıç için sigma = değer / 2 alınır, cihazda gözle ayarlanır.
Kontrast bu dolguyla ölçüldü (§11). Cam altına büyük doygun renkli alan getirilmez.

**Düşük efekt varyantı** (bulanıklık yok, opak): Bar koyu #1C1C1E / açık #FFFFFF; Sheet koyu #1C1C1E / açık #FFFFFF; Dialog koyu #2C2C2E / açık #FFFFFF. Kenar: koyu #38383A, açık #D8D8DC, 1 px; dış gölge aynı. Ne zaman: sistemin "animasyonları kaldır" tercihi veya kullanıcının "Saydamlığı azalt" ayarı.

Kontrast kuralı: cam üstünde yalnızca text/primary, text/secondary, accent ve durum renkleri; **text/tertiary yasak**. Aktif sekme: ikon accent, etiket text/primary.

## 7. Hareket
150-250 ms, ease-out; çıkış girişten kısa. Cam katmanda yalnızca opaklık/ölçek, bulanıklık animasyonu yok. `reduce motion` saygı gösterilir.

## 8. Skill çelişkileri (kurallar geçer)
| Skill önerisi | Karar |
|---|---|
| Desen: Hero + Testimonials + CTA (landing) | Uygulama için anlamsız, **alınmadı** |
| Palet: lacivert + altın (#1E3A8A/#A16207) | **Alınmadı**; tek vurgu mavi + durum renkleri. Skill'in dashboard paleti (koyu + durum yeşili) yalnızca zemin tonları için ilham |
| Tipografi: Playfair Display SC / Karla (restoran) | **Alınmadı**; Inter + JetBrains Mono |
| "Dark Mode OLED": minimal glow, neon vurgu | **Reddedildi** (Yasak: glow, neon) |
| Smart Home/IoT: her yerde Glassmorphism | **Sınırlandı**: cam yalnızca yüzen katmanlarda |
| Dokunma alanı 44 | **48 dp** (daha katı) |
| Liquid Glass stili | **Alındı**, performans ve kontrast koşullarıyla |
| Flutter: durumları (loading/error) işle, go_router | Alındı (Loading/Error/Empty zorunlu) |

## 9. Örnek ekran taslağı: Genel (Dashboard), dikey 360x800, koyu
```
┌────────────────────────────────────┐
│ ░ Glass/Bar (üst bar) ░░░░░░░░░░░░ │  <- cam #1: durum çubuğu altı, başlık küçülür
│  Genel                    [bell 2] │
├────────────────────────────────────┤
│ Genel                              │  Large Title 32/40 (kaydırınca üst bara iner)
│                                    │
│ SUNUCU SAĞLIĞI            Title    │
│ ┌────────────────────────────────┐ │  opak kart (bg/surface, r16)
│ │ [check] 2 Çevrimiçi            │ │  durum satırları: ikon + sayı + metin
│ │ [warn]  1 Uyarı                │ │
│ │ [wifi-slash] 1 Çevrimdışı      │ │
│ └────────────────────────────────┘ │
│                                    │
│ AÇIK UYARILAR (2)       Tümü [>]   │
│ ┌────────────────────────────────┐ │
│ │ [warn] jellyfin  CPU %92       │ │  uyarı satırı: [Uyarı] rozeti + ad + zaman
│ │        Ev Sunucusu · 4 dk önce │ │  satır >= 48 dp, dokununca uyarı detayı
│ ├────────────────────────────────┤ │
│ │ [x-circle] Ajan çevrimdışı     │ │
│ │        Atölye NAS · 12 dk önce │ │
│ └────────────────────────────────┘ │
│                                    │
│ SUNUCULAR                          │
│ ┌────────────────────────────────┐ │
│ │ Ev Sunucusu     [check Çevrimiçi]│ │  sunucu kartı (opak)
│ │ CPU %34 ▕███░░░░▏ RAM %61 ▕█████░▏││  işlevsel mini çubuklar, süs değil
│ ├────────────────────────────────┤ │
│ │ Atölye NAS  [wifi-slash Çevrimdışı]│ │  nötr renk + ikon + metin
│ └────────────────────────────────┘ │
│                                    │
│  ╭──────────────────────────────╮  │
│  │ ░ Glass/Bar (yüzen tab bar) ░│  │  <- cam #2: hap, r-full, 60 dp, 4 hedef
│  │ [house] [hard-drives] [bell] [gear] │  aktif: ikon accent + etiket
│  │ Genel   Sunucular  Uyarılar Ayarlar │
│  ╰──────────────────────────────╯  │
└────────────────────────────────────┘
```
- Cam katman sayısı: 2 (üst bar + tab bar). Diğer her şey opak.
- Yatay (800x360): solda cam navigasyon rayı (aynı 4 hedef), orta sütun sağlık + uyarılar, sağ sütun sunucu listesi.
- Karşılama cümlesi, anlamsız metrik kartı, gradyan, glow, illüstrasyon yok. Her blok bir karara hizmet eder: "bir şey bozuk mu, hangisi, dokun".


## 10. Revizyon 1 (2026-12-15): nötr siyah/gri, daha sade iOS görünümü
- Koyu mod mavi tonlu zeminlerden nötr siyah/griye çevrildi (canvas #000000, surface #1C1C1E, raised #2C2C2E); açık mod iOS gruplu zemin değerlerine yaklaştırıldı. Vurgu ve durum renkleri iOS sistem renklerine yakın değerlere çekildi.
- Eklenen değişken: `control/thumb` (segment seçili thumb). `accent/subtle` alfası düşürüldü (koyu %12, açık %8).
- Kartlarda, düğmelerde, çiplerde, arama ve form alanlarında kenarlık kaldırıldı; ayrım dolgu farkıyla (surface / raised). Düğmeler, arama çubuğu ve segment kapsül biçimli.
- Üst bar: tam genişlikte cam şerit kaldırıldı; şeffaf alan üzerinde yüzen cam kontroller (kök ekranda arama + bildirim kapsülü, detayda geri ve daha-fazla daireleri, ortalı başlık). Büyük başlık içerikte kalır. Üst bar kontrolleri tek cam katmanı sayılır; ekran başına cam katman sayısı en fazla 3.
- Seçili çip nötr (text/primary dolgu), seçili sekme nötr kapsül + vurgu rengi etiket; avatarlar nötr gri.
- Yatay mod: nav rayı 80 dp genişliğinde, içeriğe göre yükseklikte, üst bar kontrolleriyle aynı hizada (y=8), solda 12 dp kenar boşluğu.
- Cam doluluğu (koyu): bar %90, sheet %90, dialog %96. Doygun vurgu/durum rengi zeminler üstünde metin >= 4.5:1; tek istisna: saf beyaz zemin (seçili çip) üstünde vurgu/durum rengi metin bar ve sheet camında 4.46:1, dialog camında 4.39:1 (text/primary ve secondary her durumda >= 5.6:1).

## 11. Revizyon 2 (2026-12-15): cam görünümü, nav bar, kimlik akışı
- Cam (Glass/Bar, Sheet, Dialog stilleri): arka plan bulanıklığı bar 30 / sheet 36 / dialog 40; üstte parlak iç kenar (INNER_SHADOW, `glass/highlight`) ve altta hafif iç gölge ile dışbükey derinlik; kenar çizgisi `glass/edge` koyuda %30 beyaz.
- Cam doluluğu: bar koyu #2C2C2E %66 / açık #FFFFFF %76; sheet koyu #1C1C1E %80 / açık %85; dialog koyu #2C2C2E %88 / açık %90. Bar camında metin kontrastı, doygun renkli içerik bulanık alanın en çok %25'ini kapladığında >= 5,0:1 (koyu) ve >= 5,2:1 (açık); %60'ı kapladığında vurgu rengi metin yaklaşık 3,3:1'e düşer. Bu yüzden listelerde doygun renkli büyük alanları (dolu vurgu butonu vb.) cam altına taşımayın; sorun olursa "Düşük efekt" varyantı kullanılır.
- Tab bar / nav rayı etiketleri `Text/Caption` (12/16 Medium) oldu; tab bar yüksekliği 60, nav rayı 80 x 254 ve yatay ekranda dikey ortalı.
- Yeni bileşen: `Field/Code` (State = Empty / Filled / Focus / Error), doğrulama kodu hanesi.
- Yeni ekranlar (dikey + yatay, koyu): 18 Parolamı unuttum, 19 Sıfırlama bağlantısı gönderildi, 20 Yeni parola belirle, 21 Parola güncellendi, 22 E-posta doğrulama (6 haneli kod), 23 E-posta doğrulandı. Durumlar ve Roller sayfasında: hatalı doğrulama kodu, süresi dolan sıfırlama bağlantısı. Giriş ekranına "Parolamı unuttum" bağlantısı eklendi.
- Parola sıfırlama e-posta bağlantısıyla, e-posta doğrulama 6 haneli kodla yapılır. Süre ve deneme sayıları: [`docs/06`](../../docs/06-kimlik-ve-yetki.md).
- Seçili sekme göstergesi (tab bar ve nav rayı): düz gri dolgu yerine yarı saydam cam mercek: dolgu `glass/active` (koyu %16 beyaz / açık %7 siyah), kenar `glass/active-edge`, üst iç parlaklık `Glass/Active` efekt stili; ikon ve etiket vurgu rengi.

## 12. Ajan ve E-posta sayfası (2026-12-15)
- Yeni Figma sayfası "Ajan ve E-posta": `serverhelm-agent pair` terminal çıktısı (eşleştirme bekleniyor + örnek QR, eşleştirildi, kod süresi doldu) ve iki e-posta şablonu (parola sıfırlama bağlantısı, 6 haneli doğrulama kodu; açık tema, 600 px).
- Terminal metinleri Eşleştirme modülü dokümanına dayanır (kod + QR, 10 dk, tek kullanım, systemd servisi). QR örnektir, taranamaz.
- E-posta SMTP ile gönderilir ([`docs/12`](../../docs/12-kurulum-ve-yayin.md)). Bağlantı adresi (serverhelm.app) örnektir.
