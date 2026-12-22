# ServerHelm - Tasarım Sistemi (MASTER)

**Durum: ONAYLANDI** (Figma'ya uygulandı, bkz. STATUS.md)
Kaynak: ui-ux-pro-max çıktısı (`skill-output.md`) + "Görsel yön" ve "Yasak" kuralları. Çelişkide bu dosya geçer; `skill-output.md` ham ve büyük ölçüde reddedilmiş çıktıdır.
> Bu dosyadaki değerler Figma değişkenleriyle eşleştirilmiştir ve **bağlayıcıdır**. Bileşen ölçüleri: [`BILESENLER.md`](BILESENLER.md). Ekranlar: [`docs/05-ui-ux.md`](../../docs/05-ui-ux.md) ve [`docs/17-ekran-ayrintilari.md`](../../docs/17-ekran-ayrintilari.md). Eski kararların kaydı: [`GECMIS.md`](GECMIS.md) (uygulama için okunması gerekmez).

Platform: Android 10+, Flutter, 360x800 dikey / 800x360 yatay. Arayüz dili Türkçe.

## 1. Stil yönü
Modern iOS, sakin ve profesyonel araç hissi. Geniş boşluk, büyük başlıklar, yuvarlak köşeler, tek vurgu rengi.
- İçerik (kart, liste, grafik, log, form) **opak**. Cam yalnızca yüzen katmanlarda: alt menü / navigasyon rayı, üst bar, bottom sheet, onay diyaloğu, bağlam menüsü, yüzen eylem butonu.
- Ekranda aynı anda en fazla 3 cam katman (üst bar kontrolleri tek katman sayılır) (Flutter'da `BackdropFilter` pahalı).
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
- Gerekçe: SF Pro yalnızca Apple platformlarına lisanslı, kullanılmaz. Inter, SF'e en yakın ekran odaklı nötr grotesk; Türkçe karakterleri (ğ ş ı İ ç ö ü) tam destekler, tablo rakamları var, Flutter'da uygulamaya **gömülü** kullanılır (çalışırken indirilmez). Skill'in önerdiği Playfair/Karla (restoran) ve Fira Code başlık eşleşmesi ürüne uymadığı için alınmadı.

| Stil | Boyut/Satır | Ağırlık | Not |
|---|---|---|---|
| Large Title | 32/40 | 700 | Sayfa başlığı (iOS büyük başlık) |
| Title | 22/28 | 600 | Bölüm başlığı |
| Headline | 17/24 | 600 | Kart başlığı, satır adı |
| Body | 16/24 | 400 | Gövde |
| Body Strong | 16/24 | 600 | Satır başlığı, avatar harfleri |
| Button | 16/24 | 600 | Düğme etiketi |
| Callout | 15/22 | 400 | İkincil gövde |
| Footnote | 14/20 | 400 | Zaman damgası, yardımcı metin |
| Footnote Strong | 14/20 | 600 | Rozet, çip, segment, alan etiketi, bölüm başlığı (BÜYÜK HARF) |
| Caption | 12/16 | 500 | Yalnızca grafik ekseni ve alt menü / ray etiketi |
| Mono | 14/20 | 400 | Log, ID, kod |
Gövde en az 14. Metin ölçekleme 1.0-1.3 desteklenir (auto layout).

## 4. Boşluk ve yarıçap
- Boşluk (4/8 pt): 4, 8, 12, 16, 20, 24, 32, 40, 48. Ekran kenar boşluğu 16 (yatayda 24). Kart iç boşluğu 16. Öğeler arası 8/12/16.
- Dokunma alanı >= 48x48 dp. Alt menü 60 yüksek (328 geniş, tam yuvarlak); yatay nav rayı 80 × 254, dikey ortalı; üst bar 56; FAB 56.
- **Üst bar** tam genişlikte şerit değildir: şeffaf alan üzerinde yüzen cam kontroller. Kök ekranda sağda arama + bildirim kapsülü, büyük başlık içeriktedir; detay ekranında solda geri, ortada başlık, sağda (varsa) daha-fazla dairesi.
- **Yatay:** nav rayı solda 12 dp boşlukla, dikey ortalı; içerik iki sütun.
- Yarıçap ölçeği: **r8** (iskelet satırı) · **r12** (metin girdisi, kod hanesi, kart içi not, menü satırı) · **r16** (kart, liste grubu, snackbar, bağlam menüsü) · **r24** (sheet üstü, diyalog, nav rayı) · **full** (düğme, ikon düğme, arama, segment, çip, rozet, tab bar, FAB, anahtar, avatar). Başka değer yok.
- Kart, düğme, çip, arama ve form alanında **kenarlık yok**; ayrım dolgu farkıyla (`bg/surface`, `bg/raised`). Kenarlık yalnızca odak (accent, 2 px) ve hata (error, 2 px) durumunda.
- Seçili çip nötrdür: zemin `text/primary`, yazı `bg/canvas`, solda onay ikonu. Avatar nötr gri (`bg/raised`), ad ve soyadın baş harfleri.

## 5. İkon seti
**Phosphor Icons** (MIT, `phosphor_flutter`), Regular ağırlık; seçili durumda Fill. 24 dp, çizgi kalınlığı tutarlı. Emoji yok. SF Symbols kullanılmaz (lisans). Figma'da resmi Phosphor SVG'leri vektör olarak kullanılır.
Çekirdek: house, hard-drives, bell, gear, play, stop, arrow-clockwise, check-circle, warning, x-circle, wifi-slash, qr-code, magnifying-glass, funnel, users, shield-check, clock-counter-clockwise, scroll, chart-line, file-text, plus, trash, pencil-simple, caret-right.

**Uygulama ikonu:** Phosphor `hard-drives` (Regular), `#409CFF`, zemin `#1C1C1E`. Android uyarlanabilir ikonda ön plan 108 dp tuvalde 48 dp. Giriş ekranındaki marka karosu 64×64, r16, `bg/surface` (e-postada 48×48, r12, `#EBEBF0`). Bildirim küçük ikonu aynı simgenin tek renk (beyaz) hâlidir.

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
Kontrast bu dolguyla ölçüldü. Cam altına büyük doygun renkli alan getirilmez.

**Düşük efekt varyantı** (bulanıklık yok, opak): Bar koyu #1C1C1E / açık #FFFFFF; Sheet koyu #1C1C1E / açık #FFFFFF; Dialog koyu #2C2C2E / açık #FFFFFF. Kenar: koyu #38383A, açık #D8D8DC, 1 px; dış gölge aynı. Ne zaman: sistemin "animasyonları kaldır" tercihi veya kullanıcının "Saydamlığı azalt" ayarı.

Kontrast kuralı: cam üstünde yalnızca text/primary, text/secondary, accent ve durum renkleri; **text/tertiary yasak**. Aktif sekme: ikon (Fill) ve etiket `accent/default`, arkasında `glass/active` kapsülü ve `glass/active-edge` kenarı; pasif sekme `text/secondary`.

## 7. Hareket
150-250 ms, ease-out; çıkış girişten kısa. Cam katmanda yalnızca opaklık/ölçek, bulanıklık animasyonu yok. `reduce motion` saygı gösterilir.
