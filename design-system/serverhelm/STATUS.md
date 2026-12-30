# Figma Tasarım İşi - Durum Dosyası

Son güncelleme: 2026-12-25

Figma dosyası: https://www.figma.com/design/HO6KAaGIDyMeHg2buz5Tcj (ServerHelm - Mobil UI)

| # | Adım | Durum |
|---|---|---|
| 0 | Dokümanları oku (UI-UX Rehberi, Genel Bakış, Kimlik Doğrulama ve Yetkilendirme, Fonksiyonel Gereksinimler) | Bitti |
| 1 | ui-ux-pro-max ile tasarım sistemi (`MASTER.md`, ham çıktı `skill-output.md`) | Bitti, kullanıcı onayladı |
| 2 | Figma dosyası "ServerHelm - Mobil UI" + 6 sayfa | Bitti |
| 3 | Değişkenler (Koyu/Açık), cam efektleri, metin stilleri, 25+ bileşen ailesi, 50 ikon | Bitti |
| 4 | 17 ekran dikey + yatay (koyu), açık mod kopyaları: Giriş, Genel, Servis detayı | Bitti |
| 5 | Durumlar ve Roller sayfası (16 çerçeve) | Bitti |
| 6 | Yasak listesi kontrolü ve rapor | Bitti (otomatik denetim: 0 bağsız dolgu, 0 emoji, 0 gradyan, 0 Lorem) |

Notlar
- Belgelerin ana kaynağı repodaki [`docs/`](../../docs/README.md); ekran listesi ve bilinçli sapmalar [`docs/05-ui-ux.md`](../../docs/05-ui-ux.md) içindedir.
- Dosya `create_new_file` ile projectId 712765342 verilerek oluşturuldu; klasörde olduğunu Figma arayüzünden doğrulamak gerekir.
- Sınırlar: grafik çizgileri sade/ince; çip görsel 40 dp, dokunma alanı 48 dp; Caption 12 yalnızca grafik eksenlerinde.

Revizyon 2 (2026-12-15): cam stili güçlendirildi, nav bar etiketleri küçüldü, yatay ray ortalandı, kimlik akışı ekranları 18-23 eklendi (bkz. [GECMIS.md](GECMIS.md) §11). Bu ekranlar `docs/05-ui-ux.md` listesine işlendi.

Revizyon 3 (2026-12-15): "Ajan ve E-posta" sayfası eklendi (terminal eşleştirme çıktısı, iki e-posta şablonu).

Revizyon 4 (2026-12-25): yeni görünüm. Renkler, Barlow yazı ailesi, köşe yarıçapları ve bütün ekranlar (dikey, yatay, durumlar) yenilendi; `Gauge`, `Swatch`, `Row/Toggle`, `Row/Accent` bileşenleri ve "Ana renk" değişken koleksiyonu (Grafit, Turkuaz, Mor, Mavi) eklendi; cam yalnızca menüde kaldı. Önceki hâl Figma sürüm geçmişinde "Yeni görünümden önce" adıyla durur. "Ajan ve E-posta" sayfası değişmedi. Kararlar: [K-63 - K-69](../../docs/13-karar-kaydi.md).

Açık tasarım işi: ekran 3'ün yeni bölümleri ([K-85, K-86](../../docs/13-karar-kaydi.md)) Figma'ya işlenmedi, görselleri uygulamanın bileşenleriyle üretildi; ekran 25 (Daveti kabul et) ve ekran 24'ün yatayı Figma'da çizilmedi; mevcut bileşenlerle kurulacak.

Figma'ya erişim gerekmez: tüm ekranlar [`docs/ekranlar/`](../../docs/ekranlar/) altında görüntü, [`docs/17-ekran-ayrintilari.md`](../../docs/17-ekran-ayrintilari.md) içinde metin olarak durur.
