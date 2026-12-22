# Tasarım Sistemi - Geçmiş

> **Bağlayıcı değildir.** Kararların nasıl oluştuğunu kaydeder; buradaki bazı değerler sonradan değişti. Güncel değerler: [`MASTER.md`](MASTER.md) ve [`BILESENLER.md`](BILESENLER.md).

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
