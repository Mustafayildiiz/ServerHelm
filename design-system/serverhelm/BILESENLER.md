# Bileşen Ölçüleri

Figma bileşenlerinden okunan değerler. Birim dp. `p` iç boşluk (üst/sağ/alt/sol), `g` öğeler arası boşluk, `r` yarıçap. Renk ve yazı adları [MASTER](MASTER.md)'daki token'lardır. Genişlikler 360 dp ekran içindir; bileşenler yatayda **esner**.

Görseller: [1](../../docs/ekranlar/bilesenler-1.png) · [2](../../docs/ekranlar/bilesenler-2.png) · [3](../../docs/ekranlar/bilesenler-3.png) · [4](../../docs/ekranlar/bilesenler-4.png) · [5](../../docs/ekranlar/bilesenler-5.png) · [6](../../docs/ekranlar/bilesenler-6.png) · [7](../../docs/ekranlar/bilesenler-7.png). Her görselde bileşenin adı üstünde yazar.

## Ekran düzeni
| Alan | Değer |
|---|---|
| İçerik sütunu (menülü ekran) | iç boşluk 72/16/96/16, öğeler arası **16**; durum çubuğu payı ayrıca eklenir |
| Kimlik ekranları | iç boşluk 96/16/32/16 (yalnız mesaj ekranlarında üst 120), öğeler arası 24; form içi 16. Mesaj ekranlarında düğmeler alta yaslı |
| Mesaj ekranı ikon karosu | 72×72, r 24, içinde 32'lik ikon; zemin `bg/raised`, `status/success-bg` veya `status/warning-bg` |
| QR vizörü | 280×240, r 24, `bg/raised`; köşe çizgileri `accent/default` |

## Temel
| Bileşen | Ölçü | İçerik ve renk |
|---|---|---|
| `Badge/Status` | y 28, p 4/12/4/8, g 4, r full | ikon 16 + Footnote Strong; zemin `status/*-bg`, yazı ve ikon `status/*` |
| `Button` | y 48, p 12/24, g 8, r full | Button yazısı. Primary: `accent/default` + `accent/on` · Secondary: `bg/raised` + `text/primary` (diyalog içinde zemin `bg/surface`) · Danger: `status/error` + `accent/on` · Disabled: `bg/raised` + `text/tertiary`. Meşgul durumda etiket yerine 20 dp dönen gösterge |
| `Button/Icon` | 48×48, r full | zemin `bg/raised`, ikon 24; Neutral `text/primary`, Danger `status/error` |
| `Chip/Filter` | y 40 (dokunma alanı 48), p 8/16, g 8, r full | Footnote Strong. Seçili değil: `bg/raised` + `text/secondary` · Seçili: `text/primary` zemin, `bg/canvas` yazı, solda `check` 16. Sığmazsa alt satıra geçer |
| `Switch` | 52×32, p 2, r full | Açık: zemin `accent/default`, 24'lük başlık `accent/on` · Kapalı: zemin `bg/raised`, 2 px `text/tertiary` kenar, başlık `text/tertiary` |
| `Meter` | y 8, r full, dolgu genişliği değerle orantılı (görsellerde sabittir) | zemin `bg/raised`; dolgu Normal `accent/default`, Warning `status/warning`, Error `status/error` |
| `Segment` | y 48, p 4, g 4, r full | zemin `bg/raised`; üç eşit bölüm y 40; seçili zemin `control/thumb` + `text/primary`, diğerleri `text/secondary`; Footnote Strong |
| `Field/Text` | etiket + girdi, g 8; girdi y 48, p 12/16, r 12 | etiket Footnote Strong `text/secondary`; girdi zemini `bg/raised`, değer Body `text/primary`, ipucu `text/tertiary`; Focus 2 px `accent/default`; Error 2 px `status/error` + altta `warning` 16 ikon ve Footnote `status/error` metin |
| `Field/Code` | hane 48×56, r 12, g 8 (sığmazsa hane daralır) | rakam Title; Focus ve Error kenarları `Field/Text` ile aynı |
| `Bar/Search` | y 48, g 8 | girdi r full, `bg/raised`, p 12/16, `magnifying-glass` 24; sağda (varsa) 48'lik `funnel` düğmesi |

## Kart ve satır
| Bileşen | Ölçü | İçerik ve renk |
|---|---|---|
| Liste grubu | r 16, zemin `bg/surface` | `Row/Member`, `Row/Permission`, `Row/Audit`, `Row/Setting` bunun içinde dizilir; satır arası 1 px `border/separator` |
| Bölüm başlığı | - | Footnote Strong, `text/secondary`, BÜYÜK HARF (Türkçe büyütme: i → İ) |
| `Card/Server` | p 16, g 16, r 16, `bg/surface` | Başlık: 40'lık daire (`bg/raised`) içinde `hard-drives` · ad (Headline) + alt metin (Footnote, `text/secondary`) · rozet. Altında CPU ve RAM göstergesi yan yana (g 16): etiket + değer satırı, 8'lik `Meter`. Çevrimdışıysa göstergeler yerine not kutusu: p 12, r 12, `status/neutral-bg`, `wifi-slash` |
| `Card/Metric` | p 16, g 12, r 16, `bg/surface` | Başlık: ikon 24 · ad (Footnote Strong, `text/secondary`) · değer (Title). Altında `Chart/Line` |
| `Card/Stat` | y 120, p 16, g 4, r 16, `bg/surface` | etiket Footnote · değer Large Title · alt metin Footnote |
| `Chart/Line` | çizim y 80 + eksen y 16, g 8 | 3 yatay çizgi `chart/grid`; veri 2 px `accent/default` (uyarı düzeyinde `status/warning`), dolgu ve nokta yok; eksende 4 etiket, Caption `text/tertiary` |
| `Row/Service` | p 16, g 12, r 16, `bg/surface` | ad (Headline) + rozet · imaj ve bellek (Mono, `text/secondary`) · sağa yaslı `Button/Icon`'lar, sıra: log `scroll`, başlat `play`, yeniden başlat `arrow-clockwise`, durdur `stop` (`status/error`), g 8. Düğme yoksa satır kaybolur |
| `Row/Alert` | p 16, g 12, r 16, `bg/surface` | 40'lık daire: Warning `warning` / Error `x-circle` / Resolved `check-circle`, kendi `*-bg` zemini · başlık Body Strong · alt metin Footnote · `caret-right` 20 |
| `Row/Member` | y 68, p 12/16, g 12 | 40'lık avatar (Body Strong) · ad (Body Strong) + e-posta (Footnote) · rol hapı (y 28, `bg/raised`; Sahip'te `shield-check` 16) |
| `Row/Permission` | y ≥ 56, p 8/16, g 12 | etiket Body · durum Footnote `text/secondary` · `Switch` |
| `Row/Audit` | p 12/16, g 12 | avatar 40 · cümle Body · alt satır: sunucu ve saat (Footnote) + sonuç rozeti |
| `Row/Setting` | y 56, p 0/16, g 12 | ikon 24 · etiket Body · değer Footnote `text/secondary` · `caret-right` 20 |
| `State/Feedback` | p 32, g 16, r 16, `bg/surface`, ortalı | Empty ve Error: 64'lük daire içinde ikon · Headline · Callout · (Error) Secondary düğme "Yeniden dene". Loading: 16 yüksekliğinde üç iskelet satırı (r 8) + "Yükleniyor…" |
| Bilgi kutusu (Banner) | p 16, g 12, r 16 | ikon 24 + Body Strong başlık + Callout metin (`text/secondary`); zemin bilgi `accent/subtle`, uyarı `status/warning-bg`, hata `status/error-bg` |
| Log kutusu | p 12, satır arası 4, r 16, `bg/raised` | Mono; satır rengi `text/secondary`; `WARN` içeren `status/warning`, `ERROR` içeren `status/error` |

## Yüzen katmanlar (cam)
Dolgu, bulanıklık ve gölge: [MASTER §6](MASTER.md#6-cam-tarifi).

| Bileşen | Ölçü | İçerik |
|---|---|---|
| `Glass/TabBar` | 328×60, p 4, r full; alttan ve yanlardan 16 | dört sekme y 50: ikon 24 + Caption. İçeriğin alt boşluğu en az 96 olmalı ki son öğe altında kalmasın |
| `Glass/NavRail` | 80×254, p 8, g 4, r 24 | sekme y 56 |
| `Glass/TopBar` | y 56, p 0/16 | Kök: sağda 98×50 kapsül içinde iki 48'lik eylem · Detay: 44'lük daireler (dokunma alanı 48), başlık Headline ortalı |
| `Glass/FAB` | 56×56, r full; sağdan 16, alt menünün 20 üstünde | `plus` 24, `accent/default` |
| `Glass/Snackbar` | y ≥ 50, p 12/16, g 12, r 16; alt menünün yaklaşık 40 üstünde | ikon 24 + Callout; 4 sn görünür |
| `Glass/Dialog` | g 312, p 24, g 16, r 24 | Title · Body `text/secondary` · iki eşit düğme (g 12): solda Vazgeç (Secondary), sağda eylem |
| `Glass/ContextMenu` | g 240, p 8, r 16 | satır y 48, p 0/12, g 12, r 12; tehlikeli eylem `status/error` |
| `Glass/Sheet` | tam genişlik, üst köşeler r 24, p 12/16/24, g 16 | üstte 36×5 tutamaç (`text/tertiary`) · Title · içerik · düğmeler alt alta (g 12). En çok ekranın %90'ı, içi kayar. Yatayda ortalı, en çok 520 genişlik. Arkası `overlay/scrim` |
