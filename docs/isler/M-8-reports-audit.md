# [M-8] Raporlar ve denetim kaydı

**Paket:** M-8 · **Kulvar:** Mobil · **Gereksinimler:** FR-23, FR-61, FR-62, FR-80

**Bağımlı olduğu:** [M-9](M-9-new-look.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/m8-reports-audit`

**GitHub kopyası (isteğe bağlı):** [#27](https://github.com/Mustafayildiiz/ServerHelm/issues/27)

## Amaç
Ekran 15 ve 16'yı yapmak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [05 UI/UX](../05-ui-ux.md)
- [Modül: Raporlar](../moduller/raporlar.md)
- [Modül: Denetim Kaydı](../moduller/denetim-kaydi.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [17 Ekran Ayrıntıları](../17-ekran-ayrintilari.md)
- [18 Metinler](../18-metinler.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Raporlar: [ekran 15](../17-ekran-ayrintilari.md#15-raporlar) (7/30/90 gün, kartlar, günlük komut grafiği; `uptime_pct = null` iken "Henüz veri yok").
- [ ] Denetim kaydı: [ekran 16](../17-ekran-ayrintilari.md#16-denetim-kaydı) (Tümü/Başarılı/Reddedilen, arama, tarih ve kullanıcı filtresi, gün başlıkları, sonsuz kaydırma).
- [ ] Denetim eylem kodlarının tamamı için 18'deki Türkçe cümle; bilinmeyen kod uygulamayı bozmaz, genel metin gösterir.

## Kapsam dışı
- Dışa aktarma.

## Bitti ölçütü
- [ ] Her eylem kodu için metin testi.
- [ ] Boş/yükleniyor/hata ve sayfa sonu durumları test edildi.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
