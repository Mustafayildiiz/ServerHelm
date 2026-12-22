# [M-4] Genel, sunucu listesi, ekleme ve detay

**Paket:** M-4 · **Kulvar:** Mobil · **Gereksinimler:** FR-10, FR-11, FR-12, FR-13, FR-14, FR-15, FR-80

**Bağımlı olduğu:** [M-3](M-3-auth-screens.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/m4-servers`

**GitHub kopyası (isteğe bağlı):** [#23](https://github.com/Mustafayildiiz/ServerHelm/issues/23)

## Amaç
Ekran 3-6'yı yapmak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [05 UI/UX](../05-ui-ux.md)
- [Modül: Cihaz Eşleştirme](../moduller/cihaz-eslestirme.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [17 Ekran Ayrıntıları](../17-ekran-ayrintilari.md)
- [18 Metinler](../18-metinler.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Genel: [ekran 3](../17-ekran-ayrintilari.md#3-genel) · Sunucu listesi: [ekran 4](../17-ekran-ayrintilari.md#4-sunucu-listesi) · Ekle/eşleştir: [ekran 5](../17-ekran-ayrintilari.md#5-sunucu-ekle--eşleştir) · Detay: [ekran 6](../17-ekran-ayrintilari.md#6-sunucu-detayı).
- [ ] Liste durumları: [boş](../ekranlar/durum-sunucular-bos.png) · [yükleniyor](../ekranlar/durum-sunucular-yukleniyor.png) · [hata](../ekranlar/durum-sunucular-hata.png).
- [ ] "+" menüsü: Sunucu ekle · Davet koduyla katıl (ekran 25'e gider).
- [ ] QR tarama + elle kod; kamera izni reddi; yabancı QR reddi; yarım kalan eşleştirmeye detaydan devam.
- [ ] Detay bağlantıları ve yönetim eylemleri yalnızca `capabilities`'e göre. Silmede sunucu adı yazılır.
- [ ] Çevrimdışı durumu ve kuyruktaki komutlar: [görünüm](../ekranlar/durum-ajan-cevrimdisi.png).

## Kapsam dışı
- Metrik ve servis ekranları (M-5).

## Bitti ölçütü
- [ ] Dört rol için görünürlük widget testleri.
- [ ] Boş/yükleniyor/hata durumları her ekranda.
- [ ] QR tarama gerçek cihazda denendi; denenemediyse PR'da açıkça belirtildi.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
