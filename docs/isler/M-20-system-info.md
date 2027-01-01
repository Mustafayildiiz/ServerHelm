# [M-20] Ping, pil ve Sistem bölümü

**Paket:** M-20 · **Kulvar:** Mobil · **Gereksinimler:** FR-25

**Bağımlı olduğu:** [B-15](B-15-system-info.md), [M-19](M-19-opening.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/m20-system-info`

## Amaç
Genel kartında ping ve pil uyarısını, sunucu detayında Sistem bölümünü göstermek.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [17 Genel](../17-ekran-ayrintilari.md#3-genel) ve [17 Sunucu detayı](../17-ekran-ayrintilari.md#6-sunucu-detayı)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md) (`ServerSystem`, `HostSystem`)
- [18 Biçimler](../18-metinler.md#biçimler)
- [BILESENLER](../../design-system/serverhelm/BILESENLER.md) (`Card/System`)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] `ServerSystem` modeli ve sahte veriler: laptop, pilde, pilsiz. `contract_test.dart` `Server` örneğine `system` olarak 11'deki `ServerSystem` örneğini ekler (bildirim tercihlerindeki gibi).
- [ ] Genel kartının bilgi satırı.
- [ ] Kutular ve Sistem bölümü; dikey, yatay, büyük yazı.
- [ ] Gizlilik metni, "Sunucuların" maddesi: "ağ değerleri"nden sonra "ping süresi, güç ve pil durumu, yeniden başlatma gereği". `docs/19` ile `mobile/assets/legal/privacy.txt` birlikte değişir, "Son güncelleme" yenilenir.
- [ ] `docs/ekranlar` gerçek ekranlarla yenilenir, 17'deki çizimler kaldırılır.

## Kapsam dışı
- Fan, grafik, sunucuyu yeniden başlatma, pile geçince bildirim.
- Ana ekran widget'ları.

## Bitti ölçütü
- [ ] `system` yokken veya `null` iken ekranlar bugünkü gibi (test).
- [ ] `null` alanın hücresi yok; pilsiz sunucuda Sıcaklık ikinci sırada (test).
- [ ] Çevrimdışıyken Sistem, kutular, Ping ve pil görünmez (test).
- [ ] 320 genişlikte iki kat yazıyla taşma yok (test).
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/`, `docs/17`, `docs/19`, `docs/ekranlar/`. Dışına çıkma; gerekiyorsa sor.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
