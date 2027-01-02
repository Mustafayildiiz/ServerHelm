# Bileşen Ölçüleri

Figma bileşenlerinden okunan değerler. Birim dp. `p` iç boşluk (üst/sağ/alt/sol), `g` öğeler arası boşluk, `r` yarıçap, `y` yükseklik, `g` genişlik (ölçü sütununun başında yazarsa). Renk ve yazı adları [MASTER](MASTER.md)'daki token'lardır. Genişlikler 360 dp ekran içindir; bileşenler yatayda **esner**.

Görseller: [1](../../docs/ekranlar/bilesenler-1.png) rozet, düğme, çip, anahtar, gösterge · [2](../../docs/ekranlar/bilesenler-2.png) segment, alt menü, ray · [3](../../docs/ekranlar/bilesenler-3.png) üst bar, FAB, snackbar, diyalog · [4](../../docs/ekranlar/bilesenler-4.png) bağlam menüsü, grafik, metrik kartı · [5](../../docs/ekranlar/bilesenler-5.png) sunucu kartı, servis ve uyarı satırı · [6](../../docs/ekranlar/bilesenler-6.png) üye, izin, form alanı, arama, durum · [7](../../docs/ekranlar/bilesenler-7.png) denetim ve ayar satırı, istatistik kartı, kod hanesi, kadran, kayan sunucu kartları, açıklamalı anahtar, renk seçimi, üst bar düğmeleri (yukarıdan aşağıya).

`Glass/` ile başlayan adlar eski sürümden kalmadır ve korunur; **cam olan yalnızca `Glass/TabBar` ve `Glass/NavRail`'dir**. İkisinin ve diğerlerinin "Low" çeşidi aynı opak görünümdür.

## Ekran düzeni
| Alan | Değer |
|---|---|
| Kök ekran, dikey (3, 4, 11, 17) | iç boşluk 8/16/96/16; Large Title üst bar düğmeleriyle aynı hizada; öğeler arası **16**. Durum çubuğu payı ayrıca eklenir |
| Detay ekranı, dikey | iç boşluk 72/16/96/16, öğeler arası **16** |
| Menülü ekran, yatay | içerik 96'dan başlar (12 + ray 72 + 12), iç boşluk 64/16/16/4 (süzgeç satırı olan 4, 8, 11, 16'da üst 60), öğeler arası 12; iki sütun, sütun arası 16 |
| Başlık satırı, yatay | y 56, p 0/16/0/4, g 12, zemin `bg/canvas`, kaydırınca yerinde kalır: geri 44 (detayda) · başlık · araç alanı (kalan genişlik) · eylem · üst bar düğmeleri. Genişlik ekrandan gelir, sabit değildir. Kök başlık Title, detay başlığı Section. Uzun başlık üç nokta ile kesilir; araç alanı en az 160 |
| Kimlik ekranları | iç boşluk 96/16/32/16 (yalnız mesaj ekranlarında üst 120), öğeler arası 24; form içi 16. 1 ve 2'de öğeler arası 16. Mesaj ekranlarında düğmeler alta yaslı. Yatayda iki sütun |
| Mesaj ekranı ikon karosu | 72×72, r24, içinde 32'lik ikon; zemin `bg/raised`, `status/success-bg` veya `status/warning-bg` |
| QR vizörü | 280×240, r24, `bg/raised`; köşe çizgileri 28, `accent/default` |

## Temel
| Bileşen | Ölçü | İçerik ve renk |
|---|---|---|
| `Badge/Status` | y 28, p 4/12/4/8, g 4, r full | ikon 16 + Footnote Strong; zemin `status/*-bg`, yazı ve ikon `status/*` |
| `Button` | y 48, p 12/24, g 8, **r12** | Button yazısı. Primary: `accent/default` + `accent/on` · Secondary: `bg/raised` + `text/primary` · **Danger quiet**: `bg/raised` + `status/error` yazı · Danger: `status/error` + `accent/on` · Disabled: `bg/raised` + `text/tertiary`. Dolu Danger **yalnızca onay diyaloğunda ve konsolun onay panelindedir**; sayfa ve alt sayfadaki tehlikeli düğmeler Danger quiet'tir. Meşgulken etiket yerine 20 dp dönen gösterge |
| `Button/Icon` | 48×48, r full | zemin `bg/raised`, ikon 24; Neutral `text/primary`, Danger `status/error` |
| `Chip/Filter` | y 40 (dokunma alanı 48), p 8/16, g 8, r full | Footnote Strong. Seçili değil: `bg/raised` + `text/secondary` · Seçili: `text/primary` zemin, `bg/canvas` yazı, solda `check` 16. Sığmazsa alt satıra geçer |
| `Chip/Command` | y 40 (dokunma alanı 48), p 0/16, r full | Konsol önerisi. Mono `text/primary`, zemin `bg/raised`; seçili hâli yoktur |
| `Chip/Action` | y 40 (dokunma alanı 48), p 0/16/0/12, g 8, r full | Satır içi ikincil eylem ("Ön ayara dön"). İkon 16 + Footnote Strong `text/primary`, zemin `bg/raised` |
| `Switch` | 52×32, p 2, r full | Açık: zemin `accent/default`, 24'lük başlık `accent/on` · Kapalı: zemin `bg/raised`, 2 px `text/tertiary` kenar, başlık `text/tertiary` |
| `Meter` | **y 4**, r full, dolgu genişliği değerle orantılı | yol `bg/raised`; dolgu Normal `accent/default`, Warning `status/warning`, Error `status/error`, çevrimdışı sunucuda düzeyden bağımsız `status/neutral` |
| `Gauge` | 76×86, dikey | `Meter`'ın halka hâli. Kadran 76×66: 6 kalınlığında, 270° yay (dış çap 76, altta 90° açıklık, uçları yuvarlak; yer darsa halka küçülür); yol `bg/raised`, yayın rengi `Meter` dolgusuyla aynı kurallarla. Ortada değer (Gauge, sığmazsa küçülür), altında ad (Footnote, `text/secondary`). Davranış: [17](../../docs/17-ekran-ayrintilari.md#3-genel) |
| `Segment` | y 48, p 4, g 4, **r full** | zemin `bg/raised`; eşit bölümler y 40, r full; kayan hap `control/thumb` + `text/primary`, diğerleri `text/secondary`; Footnote Strong |
| `Swatch` | 48×48 dokunma alanı, içinde 32'lik daire | Ana renk örneği. Seçili: 2 px `accent/default` halka + `check` 18. Ekran okuyucu: rengin adı ve seçili olup olmadığı |
| `Field/Text` | etiket + girdi, g 8; girdi y 48, p 12/16, r12 | etiket Footnote Strong `text/secondary`; girdi zemini `bg/raised`, değer Body `text/primary`, ipucu `text/tertiary`; Focus 2 px `accent/default`; Error 2 px `status/error` + altta `warning` 16 ikon ve Footnote `status/error` metin |
| `Field/Code` | hane 48×56, r12, g 8 (sığmazsa hane daralır) | rakam Title; Focus ve Error kenarları `Field/Text` ile aynı |
| `Bar/Search` | y 48, g 8 | girdi **r12**, `bg/raised`, p 12/16, `magnifying-glass` 24; sağda (varsa) 48'lik `funnel` düğmesi |
| `Bar/Save` | tam genişlik, p 12/16/16, g 12, üst köşeler r24, `bg/surface` | Dikeyde ekranın altına yaslı; yalnızca kaydedilmemiş değişiklik varken, aşağıdan kayarak gelir. "{n} değişiklik" (Footnote, `text/secondary`) · Vazgeç (Secondary) · Kaydet (Primary) |

## Kart ve satır
| Bileşen | Ölçü | İçerik ve renk |
|---|---|---|
| Liste grubu | r14, zemin `bg/surface` | `Row/*` satırları bunun içinde dizilir; satır arası 1 px `border/separator` |
| Bölüm başlığı | y ≥ 48 bağlantı varsa, g 8 | Section, `text/primary`, cümle düzeninde · (varsa) yanında ayrıntı (Footnote, `text/secondary`) · (varsa) sağ kenara yaslı bağlantı (Footnote Strong). Bağlantının dokunma alanı üstteki ve alttaki boşluğa katılır |
| `Card/Server` | p 16, g 16, r14, `bg/surface` | Başlık satırı: durum ikonu 24 (28×40 alanda, zemin yok, durum rengi) · ad (Headline) + alt metin (Footnote, `text/secondary`) · (izin varsa) 48'lik `pencil-simple` düğmesi. Altında eşit genişlikte göstergeler (g 16): etiket Footnote + değer Footnote Strong, 6 altında `Meter`. CPU, RAM ve Disk. Not varsa en altta Footnote `text/secondary`. **Overview** (ekran 3): g 12, göstergeler yerine üç `Gauge` (g 4), altında bilgi satırı (g 16; ad Footnote `text/secondary` + değer Footnote Strong, sığmazsa alt satıra geçer), çevrimdışı notu yoktur; kart içeriğinden yüksekse bu bölüm kalan yerin ortasındadır. Eşleşme bekleyende ortada 64'lük `bg/raised` daire içinde 32'lik ikon ve 12 altında not |
| `ServerMark` | 40'lık daire, zemin simge renginin %16'sı, simge 24 | Kullanıcının seçtiği simge; sunucu kartında sağ alt köşesinde durum ikonu. Genel kartının ("Overview") üç görünümü: Kadran (`Gauge`), Çubuk (etiket · `Meter` · değer, üç satır), Sayı (etiket üstte, değer 28) |
| `Card/Carousel` | kartlar arası 12, sıradaki kartın görünen ucu 24 | Yana kayan kart satırı, kartlar eşit yükseklikte. 12 altında ortalı noktalar: 6×6, `text/tertiary`; etkin olan 18×6, `accent/default`; r full, g 8, sığmazsa alt satıra geçer. "Animasyonlar" kapalıyken parmak kalkınca satır yerine anında oturur. Davranış: [17](../../docs/17-ekran-ayrintilari.md#3-genel) |
| `Card/Metric` | p 16, g 12, r14, `bg/surface` | Başlık: ikon 24 · ad (Footnote Strong, `text/secondary`) · değer (Title). Altında `Chart/Line`. **Compact** (yatay): y 128, p 12/16, g 8, çizim alanı 48. **Overview** (ekran 3): p 16, g 12, çizim alanı 48; başlıkta değer yerine "En yüksek %68" (Footnote Strong) · `caret-right` 20 |
| `Card/Stat` | y 120, p 16, g 4, r14, `bg/surface` | etiket Footnote · değer Large Title · alt metin Footnote |
| `Card/System` | p 16, satır arası 12, sütun arası 16, r14, `bg/surface` | İki sütun (yazı ölçeği 1,5 üstünde tek). Hücre: etiket Footnote `text/secondary` · değer Body Strong, eş genişlikli rakam; uyarıda değerin başında `warning` 16 `status/warning` |
| `Chart/Line` | çizim y 80 (Compact 48) + eksen y 16, g 8 (Compact 4) | 3 yatay çizgi `chart/grid`; veri 2 px `accent/default` (uyarı düzeyinde `status/warning`), dolgu ve nokta yok; eksende 4 etiket, Caption `text/tertiary` |
| `Row/Service` | p 16, g 12, r14, `bg/surface` | ad (Headline) + rozet · imaj ve bellek (Mono, `text/secondary`) · sağa yaslı `Button/Icon`'lar, sıra: log `scroll`, başlat `play`, yeniden başlat `arrow-clockwise`, durdur `stop` (`status/error`), g 8. Düğme yoksa satır kaybolur |
| `Row/ServiceCompact` | y ≥ 64, p 8/12/8/16, g 12 | Liste grubunda. Durum ikonu 24 (28×40 alanda, zemin yok, durum rengi) · ad (Body Strong) + durum etiketi (Footnote, `text/secondary`) · tek `Button/Icon` (`play` veya `arrow-clockwise`), yetki yoksa `caret-right` 20 |
| `Row/Command` | p 12/16, g 12 | Liste grubunda. Komut durumunun ikonu 24 (28×40 alanda, zemin yok) · "{servis} · {Eylem}" (Body Strong) + alt metin (Footnote, `text/secondary`) |
| `Row/Alert` | y 76, p 16, g 12, r14, `bg/surface` | ikon 24 (28×40 alanda, zemin yok): Warning `warning` / Error `x-circle` / Resolved `check-circle`, kendi durum rengi · başlık Body Strong · alt metin Footnote `text/secondary` · `caret-right` 20. Yatayda ekran 11'de "Onayla" ve "Çöz" aynı satırda, sağda (düğme 96, g 8, sağ boşluk 12) |
| `Row/Member` | y 68, p 12/16, g 12 | 40'lık avatar (Body Strong) · ad (Body Strong) + özet (Footnote) · ön ayar hapı (y 28, `bg/raised`; Sahip'te `shield-check` 16) · (düzenlenebiliyorsa) `caret-right` 20. Ekran 13'te zeminsiz, hapsız ve özet yerine e-postalı |
| `Row/Permission` | y ≥ 56, p 8/16, g 12 | etiket Body · durum Footnote `text/secondary` · `Switch` |
| `Row/Toggle` | y ≥ 56, p 12/16, g 12 | etiket Body + (varsa) açıklama Footnote `text/secondary` · `Switch`. Satırın tamamı anahtarı değiştirir. **Locked:** anahtar yerine `lock` 20 (`text/tertiary`), satır dokunulmaz |
| `Row/Theme` | p 12/16, g 8 | etiket Body · altında `Segment` |
| `Row/Segment` | p 12/16, g 8 | etiket Body + (varsa) açıklama Footnote `text/secondary` · altında `Segment` |
| `Row/Reorder` | tutamaç 52×≥48 | solda `dots-six-vertical` 24 (`text/tertiary`), ardından satırın kendisi. Yalnızca tutamaçtan sürüklenir; kalkan satır `bg/raised` |
| `Row/Accent` | p 12/16, g 8 | etiket Body · sağda seçili rengin adı (Footnote `text/secondary`) · altında yedi `Swatch`, sığmazsa alt satıra geçer |
| `Row/Audit` | p 12/16, g 12 | avatar 40 · cümle Body · alt satır: saat (Footnote) + sonuç rozeti |
| `Row/Setting` | y 56, p 0/16, g 12 | ikon 24 · etiket Body · değer Footnote `text/secondary` · `caret-right` 20 |
| `State/Feedback` | p 32, g 16, r14, `bg/surface`, ortalı | Empty ve Error: 64'lük daire içinde 32'lik ikon · Headline · Callout · (Error) Secondary düğme "Yeniden dene". Loading: 16 yüksekliğinde üç iskelet satırı (r8) + "Yükleniyor…" |
| Bilgi kutusu (Banner) | p 16, g 12, r14 | ikon 24 + Body Strong başlık + Callout metin (`text/secondary`), aralarında 4; zemin bilgi `accent/subtle`, uyarı `status/warning-bg`, hata `status/error-bg` |
| Log kutusu | p 12, satır arası 4, r14, `bg/raised` | Mono; satır rengi `text/secondary`; `WARN` içeren `status/warning`, `ERROR` içeren `status/error` |
| `Console/Entry` | g 4, kayıtlar arası 24 (başlığın dokunma alanına katılır, toplam en az 48) | Konsolda bir komut ve sonucu, zeminsiz. Başlık: "›" (`text/secondary`) · komut (Mono, `text/primary`) · saat (Footnote, `text/secondary`), g 8. Satır: (varsa) ikon 20 · (varsa) servis adı en az 100 genişlik, `text/primary` · metin; Mono, durum rengi veya `text/secondary`, g 8. Log satırının rengi log kutusuyla aynı |
| `Console/Panel` | p 12/16/16/16, g 12, `bg/surface`; dikeyde alta yaslı, üst köşeler r24; yatayda g 296, p 16, r14, ekran altına 16 | Öneriler (`Chip/Command`, g 8; dikeyde yana kayan tek satır, yatayda alt satıra geçer) · komut satırı, g 8: girdi (y 48, p 0/16, r12, `bg/raised`; "›" + Mono, ipucu `text/tertiary`) ve 48'lik yuvarlak gönder düğmesi (`arrow-up` 24, `accent/default` + `accent/on`). Onayda ikisinin yerine: başlık Section · metin Callout `text/secondary` · iki eşit düğme, g 12 (Vazgeç Secondary, eylem diyalogdaki gibi). Yatayda komut satırı ve düğmeler panelin altına yaslı |
| Davet sonuç kartı | p 16, g 12, r14, `bg/surface` | etiket Footnote Strong · bağlantı Mono · ayrıntı Footnote · düğmeler |

## Yüzen katmanlar
Dolgu, bulanıklık, gölge ve hareket: [MASTER §6](MASTER.md#6-cam-tarifi) ve [§7](MASTER.md#7-hareket).

| Bileşen | Ölçü | İçerik |
|---|---|---|
| `Glass/TabBar` (cam) | 328×66, p 4, kenar 1, r full; alttan ve yanlardan 16 | Seçili sekme 136×56: ikon 24 (Fill) + g 8 + ad (Tab), `accent/bar`, arkasında mercek. Diğer üç sekme kalan yeri eşit paylaşır (≈ 61×56): yalnızca ikon, `text/secondary`. Ad tek satırdır; büyük yazıda sığmazsa küçülür. İçeriğin alt boşluğu en az 96 |
| `Glass/NavRail` (cam) | 72×272, p 4, kenar 1, r full; soldan 12, dikey ortalı | Alt menünün yan hâli: seçili sekme 62×94 (ikon, g 4, ad Caption), diğerleri 62×56 yalnızca ikon |
| `Glass/TopBar` | y 56, p 0/16 | Kök: sağda 98×50 kapsül içinde iki 48'lik eylem · Detay: 44'lük daireler (dokunma alanı 48), başlık Headline ortalı. Yatayda düğmeler başlık satırına yerleşir |
| `Glass/FAB` | 56×56, r full; sağdan 16, alt menünün 20 üstünde | `plus` 24, `accent/default`. Yalnızca dikeyde; yatayda başlık satırında 48'lik `Button/Icon` |
| `Glass/Snackbar` | y ≥ 50, p 12/16, g 12, r14; alt menünün yaklaşık 40 üstünde | ikon 24 + Callout; 4 sn görünür |
| `Glass/Dialog` | genişlik 312, p 24, g 16, r24 | Title · Body `text/secondary` · iki eşit düğme (g 12): solda Vazgeç (Secondary), sağda eylem |
| `Glass/ContextMenu` | genişlik 240, p 8, r14 | satır y 48, p 0/12, g 12, r12; tehlikeli eylem `status/error` |
| `Glass/Sheet` | tam genişlik, üst köşeler r24, p 12/16/24, g 16 | üstte 36×5 tutamaç (`text/tertiary`) · Title · içerik · düğmeler alt alta (g 12). En çok ekranın %90'ı, içi kayar. Yatayda ortalı, en çok 520 genişlik, iki sütun: solda alanlar, sağda düğmeler. Arkası `overlay/scrim` |

Menüde ekran okuyucu dört sekmenin de adını, sırasını ve seçili olup olmadığını okur ("Sunucular, sekme 2/4, seçili").
