# [M-9] Yeni görünüm ve performans

**Paket:** M-9 · **Kulvar:** Mobil · **Gereksinimler:** NFR-06, NFR-07

**Bağımlı olduğu:** [M-5](M-5-services.md)

**Sıra:** M-6'dan **önce** yapılır. Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/m9-new-look`

**GitHub kopyası (isteğe bağlı):** [#64](https://github.com/Mustafayildiiz/ServerHelm/issues/64)

## Amaç
Var olan ekranları (1-9, 18-23) yeni görünüme geçirmek, menüyü hareketli cam hapa çevirmek, Görünüm ayarlarını eklemek ve takılmaları gidermek. Hiçbir işlev kaybolmaz.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [Tasarım sistemi](../../design-system/serverhelm/MASTER.md) (tamamı değişti)
- [Bileşen ölçüleri](../../design-system/serverhelm/BILESENLER.md) (tamamı değişti)
- [05 UI/UX](../05-ui-ux.md)
- [17 Ekran Ayrıntıları](../17-ekran-ayrintilari.md)
- [18 Metinler](../18-metinler.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
**Görünüm**
- [ ] MASTER §1-§7 token'ları: renkler, dört ana renk, yarıçaplar, gölgeler, hareket. Barlow (400, 500, 600) ve Barlow Semi Condensed (600) OFL metniyle gömülür, Inter kaldırılır. Değişen sayılarda eşit genişlikte rakam.
- [ ] BILESENLER'deki bütün ölçüler; yeni bileşenler: `Gauge`, `Swatch`, `Row/Toggle`, `Row/Theme`, `Row/Accent`, Danger quiet düğme, Compact grafik.
- [ ] `Glass/TabBar` ve `Glass/NavRail`: genişleyen sekme, damla gibi uzayan mercek, ekran okuyucu adları. Hızlı art arda dokunuşta takılmaz.
- [ ] Ekran 1-9 ve 18-23, dikey ve yatay; yatayda sabit başlık satırı. Ekran 3'te kadranlar; 3, 4 ve 6'da kalem düğmesi (`server.manage`) ve düzenleme alt sayfasının üç ekrandan da açılması.
- [ ] Bileşen galerisi yeni bileşenleri ve dört ana rengi gösterir.

**Ayarlar**
- [ ] [Ekran 17](../17-ekran-ayrintilari.md#17-ayarlar-ve-profil)'nin yalnızca **Görünüm** bölümü: Tema, Ana renk, Cam efekti, Animasyonlar. `shared_preferences` ile cihazda saklanır, ilk kareden önce okunur, hemen uygulanır.
- [ ] Durum çubuğu ikonları uygulamanın temasını izler.

**Performans**
- [ ] Ekranda en çok bir `BackdropFilter` (menü); "Cam efekti" kapalıyken ve menünün üstünü alt sayfa, diyalog veya bağlam menüsü örttüğünde sıfır. Alt sayfada, diyalogda ve üst barda hiç yok.
- [ ] Alt sayfa yalnızca konumunu canlandırır; içeriği canlandırma sırasında yeniden kurulmaz.
- [ ] Klavye açılıp kapanırken arkadaki sayfa yeniden kurulmaz; `viewInsets` yalnızca gerçekten yer değiştiren en küçük parçada okunur.
- [ ] Menü, kadran ve grafik kendi `RepaintBoundary`'sindedir. Grafik ve kadran ressamlarının `shouldRepaint`'i veriyi karşılaştırır.
- [ ] Log satırları ve uzun listeler görünür oldukça kurulur (`ListView.builder` veya sliver).
- [ ] Zamanlı yenilemede verisi değişmeyen kart ve satır yeniden kurulmaz (`select` veya küçük `Consumer`); sayfanın tamamı tek sağlayıcıyı izlemez.
- [ ] Sürekli kullanılan yerlerde `Opacity` ve `saveLayer` gerektiren kırpma yerine doğrudan renk ve şekil.

## Kapsam dışı
- Ekran 17'nin Profil, Bildirimler, Hesap ve Çıkış bölümleri (M-7); ekran 10-16, 24, 25 (M-6 - M-8). Bu ekranların ortak bileşenleri bu pakette hazır olur.
- E-posta ve web sayfaları, uygulama ikonu.
- Menüde uyarı sayısı rozeti.

## Bitti ölçütü
- [ ] Ekran 1-9, 18-23 ve Görünüm bölümü `docs/ekranlar/` görüntüleriyle karşılaştırıldı; koyu/açık, dikey/yatay ekran görüntüleri PR'da.
- [ ] Dört ana renk × iki temada kontrast ≥ 4.5 (test); 1.3 yazı ölçeğinde taşma yok (test).
- [ ] Ayarlar yeniden başlatınca korunuyor; bozuk veya tanınmayan değer varsayılana dönüyor (test).
- [ ] "Cam efekti" kapalı, alt sayfa açık ve normal durumda `BackdropFilter` sayısı doğrulandı (test).
- [ ] "Animasyonlar" kapalıyken ve telefonda "animasyonları kaldır" açıkken menü ve alt sayfa tek karede yerine geçiyor (test).
- [ ] Alt sayfa açılırken ve klavye oynarken arkadaki sayfanın `build` sayısı artmıyor; aynı veriyle yenilenen grafik yeniden çizilmiyor (test).
- [ ] Var olan testlerin hepsi geçiyor; bir işlevi denetleyen test silinmedi.
- [ ] Release derlemesi başarılı. **Gerçek telefonda hız ölçümü proje sahibinindir**; PR'da "ölçülmedi" diye yazılır, yapılmış gibi gösterilmez.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
