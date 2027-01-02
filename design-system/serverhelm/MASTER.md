# ServerHelm - Tasarım Sistemi (MASTER)

**Durum: ONAYLANDI** (revizyon 4, 2026-12-25; bkz. [STATUS.md](STATUS.md))
> Bu dosyadaki değerler Figma değişkenleriyle eşleştirilmiştir ve **bağlayıcıdır**. Bileşen ölçüleri: [`BILESENLER.md`](BILESENLER.md). Ekranlar: [`docs/05-ui-ux.md`](../../docs/05-ui-ux.md) ve [`docs/17-ekran-ayrintilari.md`](../../docs/17-ekran-ayrintilari.md). Eski kararların kaydı: [`GECMIS.md`](GECMIS.md) ve `skill-output.md` (uygulama için okunması gerekmez).

Platform: Android 10+, Flutter, 360x800 dikey / 800x360 yatay. Arayüz dili Türkçe.

## 1. Stil yönü
Kaptan köşkü: her sunucunun kendi kartı vardır; durumu ikondan, yükü üç kadrandan (CPU, RAM, Disk) okunur, ayrıntı altındadır. Sakin, dar ve okunaklı başlıklar, yuvarlak köşeli opak kartlar, nötr bir ana renk. Doygun renk yalnızca durum anlatır.
- **Cam tek yerdedir: menü** (dikeyde alt bar, yatayda ray). Aynı anda ekranda en çok **bir** bulanıklık katmanı olur; "Cam efekti" kapalıyken hiç olmaz.
- Kart, liste, grafik, log, form, üst bar düğmeleri, FAB, bağlam menüsü, snackbar, alt sayfa ve diyalog **opaktır**.
- Neon, parıltı, gradyan, süs illüstrasyonu ve emoji yoktur. Koyu tema siyah ve nötr gridir, mavi ton taşımaz. Saf beyaz zemin kullanılmaz.

## 2. Renk (iki mod, tek token seti)
Tüm bileşen ve ekranlar değişkene bağlanır, ham hex yok. Kontrast oranları betikle hesaplandı.

| Token | Koyu | Açık | Kullanım |
|---|---|---|---|
| bg/canvas | #000000 | #E6EBEF | Ekran zemini |
| bg/surface | #1C1C1E | #F5F8FA | Kart, liste, grafik, form |
| bg/raised | #2C2C2E | #DCE4E9 | İç içe yüzey, girdi zemini, ikincil düğme, gösterge yolu |
| border/separator | #38383A | #D2DBE1 | Yalnızca satır ayracı (kartlarda kenarlık yok) |
| text/primary | #F2F2F2 | #14202B | Başlık, gövde |
| text/secondary | #B2B2B2 | #465561 | Yardımcı metin |
| text/tertiary | #A3A3A3 | #4F5E6A | İpucu, eksen, ok işareti (cam üstünde kullanılmaz) |
| accent/default, accent/subtle, accent/bar | ana renkten | ana renkten | Aşağıdaki tablo |
| accent/on | #000000 | #F5F8FA | Ana renk ve hata dolgusu üstündeki metin |
| status/success | #4CD07D | #146843 | Çevrimiçi, başarılı |
| status/warning | #FFB340 | #855000 | Uyarı |
| status/error | #FF7A70 | #B0251D | Hata, tehlikeli eylem, kritik uyarı |
| status/neutral | #B2B2B2 | #465561 | Çevrimdışı, bilinmiyor, beklemede |

Yardımcı token'lar (koyu / açık): `status/*-bg` durum renginin %16 / %12'si · `overlay/scrim` #000000 %60 / #14202B %40 · `chart/grid` beyaz %8 / #14202B %10 · `control/thumb` #1C1C1E / #F5F8FA.

### Koyu gri zemin (kullanıcı seçer)
Ayarlar > Görünüm > Koyu tema zemini: **Siyah** (yukarıdaki sütun) veya Koyu gri. Koyu gride yalnızca şunlar değişir: `bg/canvas` #171717 · `bg/surface` #252525 · `bg/raised` #363636 · `border/separator` #444444 · `text/tertiary` #ABABAB. Android'in ilk karesi ve widget'lar siyah kalır.

### Ana renk (kullanıcı seçer)
Ayarlar > Görünüm'den değişir. **Varsayılan Grafit.** Ana renk; birincil düğme, odak çizgisi, açık anahtar, gösterge ve grafik çizgisi, bağlantı ve seçili sekmede kullanılır. Durum renkleri ana renkten etkilenmez; bu yüzden yeşil, turuncu ve kırmızı seçenek yoktur.

| Ana renk | `accent/default` koyu | `accent/bar` koyu | `accent/default` açık | `accent/bar` açık |
|---|---|---|---|---|
| **Grafit** (varsayılan) | #DADADA | #F2F2F2 | #33424E | #14202B |
| Mavi | #6EA8FF | #A9CCFF | #1F49C6 | #1F49C6 |
| Turkuaz | #4FC3D0 | #A2E4EB | #0A5E6B | #0A5E6B |
| Mor | #B7A2FF | #D6CAFF | #5B3BC2 | #5B3BC2 |
| Limon | #C9E265 | #E2F2A6 | #4A5C00 | #4A5C00 |
| Pembe | #FF9AD5 | #FFC9E8 | #9C1F74 | #9C1F74 |
| Kum | #D9C2A0 | #EFE0C8 | #6A5535 | #6A5535 |

`accent/subtle` = `accent/default` rengi, koyuda %12, açıkta %8. `accent/bar` yalnızca menüdeki seçili sekmenin ikonu ve adıdır. Grafit'te bağlantılar metin rengine yakındır; bu yüzden bağlantı her zaman kalın (Footnote Strong veya Button) yazılır, renge güvenilmez.

### Kontrast
| Ölçülen | Koyu | Açık |
|---|---|---|
| Metin / `bg/canvas` (primary · secondary · tertiary) | 18.8 · 9.9 · 8.3 | 13.8 · 6.4 · 5.6 |
| Metin / `bg/surface` | 15.2 · 8.0 · 6.7 | 15.5 · 7.2 · 6.3 |
| Metin / `bg/raised` | 12.4 · 6.6 · 5.5 | 12.8 · 6.0 · 5.2 |
| Durum rengi / `bg/surface` (en düşük) | 6.7 | 6.3 |
| Durum rengi / kendi rozet zemini (en düşük) | 5.2 | 5.2 |
| Ana renk / en zor zemin (en düşük: Mavi koyu, Kum açık) | 5.8 | 5.5 |
| Ana renk düğmesinin yazısı (en düşük) | 8.7 | 6.6 |
| Seçili sekme, cam menü üstünde (en düşük) | 4.9 | 5.3 |

Koyu gri zeminde: metin / `bg/raised` 10.8 · 5.7 · 5.3, durum rengi / kendi rozet zemini 4.6, ana renk / en zor zemin 5.0.

Hepsi ≥ 4.5.

### Durumun anlatımı
Durum hiçbir yerde yalnızca renkle verilmez. Rozette **renk + ikon + metin** vardır. `Card/Server` ve `Row/Alert`'te yer kazanmak için metin yerine durumun **kendi ikonu** kullanılır (şekilleri farklıdır: onay, üçgen, çarpı, kesik wifi, saat); bu ikonların ekran okuyucu metni [18](../../docs/18-metinler.md#durum-etiketleri)'deki durum etiketidir ve zorunludur. Kadranda düzey rengin yanında sayıyla da yazar.

## 3. Yazı tipi
**Barlow Semi Condensed** (başlık, ad, değer) + **Barlow** (gövde, düğme) + **JetBrains Mono** (log, kod, imaj adı). Üçü de OFL 1.1; uygulamaya **gömülür**, çalışırken indirilmez.
- Dar başlık yazısı uzun Türkçe sunucu ve servis adlarını 360 dp'ye sığdırır; levha yazısından gelen biçimi kadranlarla uyumludur.
- Gereken dosyalar: `Barlow-Regular` (400), `Barlow-Medium` (500), `Barlow-SemiBold` (600), `BarlowSemiCondensed-SemiBold` (600). Kaynak: [google/fonts](https://github.com/google/fonts/tree/main/ofl/barlow). Türkçe harflerin hepsi vardır; `→` ve `✓` **yoktur** (`→` sistem yazısına düşer, `✓` yerine ikon kullanılır).
- Rakamlar varsayılan olarak eşit genişlikte **değildir**. Değişen sayılarda (kadran, gösterge, grafik değeri, geri sayım, saat) `FontFeature.tabularFigures()` açılır; yoksa her yenilemede yazı oynar.

| Stil | Aile | Boyut/Satır | Ağırlık | Kullanım |
|---|---|---|---|---|
| Large Title | Semi Condensed | 36/40 | 600 | Sayfa başlığı, `Card/Stat` değeri |
| Gauge | Semi Condensed | 28/32 | 600 | Kadran değeri |
| Title | Semi Condensed | 24/28 | 600 | Alt sayfa ve diyalog başlığı, grafik kartının değeri, yatayda kök ekranın başlığı |
| Section | Semi Condensed | 20/24 | 600 | Bölüm başlığı, yatayda detay ekranının başlığı. Cümle düzeninde yazılır, büyük harfe çevrilmez |
| Headline | Semi Condensed | 19/24 | 600 | Kart başlığı, dikeyde detay ekranının başlığı |
| Body Strong | Semi Condensed | 18/24 | 600 | Satır adı, avatar harfleri |
| Tab | Semi Condensed | 16/20 | 600 | Seçili sekmenin adı (dikey menü) |
| Body | Barlow | 16/24 | 400 | Gövde |
| Button | Barlow | 16/24 | 600 | Düğme etiketi |
| Callout | Barlow | 15/22 | 400 | İkincil gövde |
| Footnote | Barlow | 14/20 | 400 | Alt metin, zaman damgası |
| Footnote Strong | Barlow | 14/20 | 600 | Rozet, çip, segment, alan etiketi |
| Caption | Barlow | 12/16 | 500 | Yalnızca grafik ekseni ve ray etiketi |
| Mono | JetBrains Mono | 14/20 | 400 | Log, kod, imaj adı |

Harf aralığı her stilde 0. Gövde en az 14. Metin ölçeği 1.0-1.3 desteklenir.

## 4. Boşluk ve yarıçap
- Boşluk (4/8 pt): 4, 8, 12, 16, 20, 24, 32, 40, 48. Ekran kenar boşluğu 16, kart iç boşluğu 16, öğeler arası 8/12/16.
- Dokunma alanı ≥ 48x48 dp.
- **Dikey:** cam alt menü 328 × 66 (kenarlardan ve alttan 16). Üst bar 56; tam genişlikte şerit değildir, düğmeler içeriğin üstünde durur. FAB 56.
- **Yatay:** cam ray solda 72 × 272, kenardan 12, dikey ortalı. İçerik 96'dan başlar. 56 yüksekliğindeki **başlık satırı** sabittir: geri, başlık, sayfanın aracı (arama, dönem segmenti veya ana düğme) ve üst bar düğmeleri tek satırdadır. İçerik iki sütundur (ara 16). FAB yoktur; `+` başlık satırındadır.
- Yarıçap ölçeği: **r8** (iskelet satırı, segment bölümü) · **r12** (düğme, metin girdisi, arama, kod hanesi, segment, menü satırı) · **r14** (kart, liste grubu, bilgi ve log kutusu, snackbar, bağlam menüsü, marka karosu) · **r24** (alt sayfa üstü, diyalog, QR vizörü, ikon karosu) · **full** (menü, ray, ikon düğme, çip, rozet, FAB, anahtar, avatar, gösterge, sayfa noktası). Başka değer yok.
- Kart, düğme, çip, arama ve form alanında **kenarlık yok**; ayrım dolgu farkıyla. Kenarlık yalnızca odak (`accent/default`, 2 px) ve hata (`status/error`, 2 px) durumundadır.
- Seçili çip nötrdür: zemin `text/primary`, yazı `bg/canvas`, solda onay ikonu. Avatar nötr (`bg/raised`), ad ve soyadın baş harfleri.

## 5. İkon seti
**Phosphor Icons** (MIT), Regular ağırlık; seçili sekmede Fill. 24 dp. Emoji yok, SF Symbols kullanılmaz (lisans).
Çekirdek: house, hard-drives, bell, gear, play, stop, arrow-clockwise, check-circle, warning, x-circle, wifi-slash, qr-code, magnifying-glass, funnel, users, shield-check, clock-counter-clockwise, scroll, chart-line, file-text, plus, trash, pencil-simple, caret-right. Konsolda ayrıca terminal-window, eraser, arrow-up.

**Uygulama ikonu:** Phosphor `hard-drives` (Regular), `#409CFF`, zemin `#1C1C1E`; seçilen ana renge göre **değişmez**. Android uyarlanabilir ikonda ön plan 108 dp tuvalde 48 dp. Giriş ekranındaki marka karosu 64×64, r14, `bg/surface`, ikon 32 `accent/default`. Bildirim küçük ikonu aynı simgenin tek renk (beyaz) hâlidir.

**E-posta ve web sayfaları** bu revizyonla değişmez; kendi renkleri [18](../../docs/18-metinler.md#e-postalar)'dedir.

## 6. Cam tarifi
Yalnızca `Glass/TabBar` ve `Glass/NavRail`. Arka plan bulanıklığı + yarı saydam dolgu + 1 px kenar + üstte parlak, altta hafif iç gölge + **tek** yumuşak dış gölge.

| Katman | Koyu | Açık |
|---|---|---|
| Bulanıklık (Figma "radius") | 30 | 30 |
| `glass/bar/fill` | #363638 %56 | #F0F5F8 %62 |
| `glass/edge` (1 px kenar) | beyaz %20 | #FAFCFD %95 |
| `glass/highlight` (iç gölge 0 1 1) | beyaz %34 | #FAFCFD |
| Alt iç gölge (0 -2 3) | hafif | hafif |
| Dış çizgi (1 px, yayılma) | yok | #14202B %7 |
| Dış gölge (0 8 24) | siyah %50 | #14202B %20 |
| `glass/active` / `glass/active-edge` (seçili sekmenin merceği) | beyaz %15 / %26 | #14202B %9 / %10 |

Flutter `ImageFilter.blur` sigma ister: sigma = 30 / 2 ile başlanır, cihazda gözle ayarlanır.

**Opak karşılık:** dolgu #242426 / #F5F8FA, kenar #38383A / #D2DBE1 (1 px), mercek #404042 / #DCE4E9, aynı dış gölge, bulanıklık yok. Kullanıldığı yerler:
- "Cam efekti" kapalıyken menü.
- Menünün üstünü alt sayfa, diyalog veya bağlam menüsü örttüğünde menü (altta kalan bulanıklık her karede yeniden hesaplanmasın diye).
- Her zaman: üst bar düğmeleri, FAB, snackbar, bağlam menüsü.

Alt sayfa ve diyalog dolgusu `bg/surface` değerindedir. Gölgeleri: alt sayfa 0 -8 32 (siyah %40 / #14202B %14), diyalog 0 16 40 (siyah %45 / #14202B %18).

Cam üstünde yalnızca `accent/bar` (seçili) ve `text/secondary` (diğer) kullanılır; **`text/tertiary` yasak**.

## 7. Hareket
| Hareket | Süre ve eğri |
|---|---|
| Menü merceği | Gittiği yöndeki kenar 240 ms, arkadaki kenar 500 ms; `cubic-bezier(.32, .72, 0, 1)`. Böylece mercek damla gibi uzayıp toplanır |
| Sekmenin genişlemesi ve adının açılması | 420 ms, aynı eğri; ad ayrıca 200 ms'de belirir |
| Seçim hapı (`Segment`) | Yeni seçeneğe kayar: öndeki kenar 240 ms, arkadaki 440 ms, aynı eğri. Yazının rengi hapın altında kalan kısma göre değişir. Hap parmakla da çekilir ve bırakınca en yakın bölüme oturur |
| Filtre çipi, kart noktaları | Dolgu, tik ve genişlik yerinde 200 ms'de değişir, ease-out. Çipler arasında hap kaymaz |
| Basma | Özel denetimler %92'ye, `Button` %98'e küçülür: 100 ms basış, 180 ms bırakış, ease-out |
| `Meter`, `Gauge` | Yeni değere eskisinden 500 ms'de gider. İlk değer anında çizilir, ekran açılırken sıfırdan dolmaz |
| Alt sayfa | Yalnızca aşağıdan yukarı kayar: açılış 340 ms aynı eğri, kapanış 220 ms ease-in. Büyüme, solma ve bulanıklık yok; scrim'in opaklığı değişir |
| Sunucu kartları (ekran 3) | Parmağı izler, bırakınca yay hareketiyle en yakın karta oturur |
| Açılış ekranı | 820 ms: ışıklar 80 ve 230. ms'de yanmaya başlar, ad 320-620 ms arasında belirir. Ardından 240 ms'de solar. Ekran hazırsa kalanı atlanır |
| Diyalog, bağlam menüsü, snackbar | 200 ms giriş, 150 ms çıkış, ease-out; opaklık ve en çok %4 ölçek |

- Bulanıklık değeri hiçbir zaman canlandırılmaz.
- Kullanıcı canlandırma bitmeden başka sekmeye veya bölüme dokunursa mercek ya da hap bulunduğu yerden yeni hedefe döner.
- Tema ve ana renk değişince palet anında değişir; hareket yalnızca yeni paletin renklerini karıştırır.
- Liste girişleri, sayılar ve ekran içerikleri canlandırılmaz: hareket kullanıcının yaptığını veya değişen değeri gösterir, süs değildir. Tek istisna açılış ekranıdır (K-106).
- "Animasyonlar" kapalıyken **veya** telefonda "animasyonları kaldır" açıkken yukarıdakilerin hepsi anında olur. Yükleniyor göstergesi döner. Bu iki ayar camı etkilemez; cam yalnızca "Cam efekti" ayarına bağlıdır.
