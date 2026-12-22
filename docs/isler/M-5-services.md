# [M-5] Metrik grafikleri, servis listesi ve servis detayı

**Paket:** M-5 · **Kulvar:** Mobil · **Gereksinimler:** FR-21, FR-30, FR-31, FR-32, FR-34, FR-36, FR-80

**Bağımlı olduğu:** [M-4](M-4-servers.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/m5-services`

**GitHub kopyası (isteğe bağlı):** [#24](https://github.com/Mustafayildiiz/ServerHelm/issues/24)

## Amaç
Ekran 7-9'u yapmak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [05 UI/UX](../05-ui-ux.md)
- [Modül: Komut Kuyruğu](../moduller/komut-kuyrugu.md)
- [Modül: Telemetri](../moduller/telemetri.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [17 Ekran Ayrıntıları](../17-ekran-ayrintilari.md)
- [18 Metinler](../18-metinler.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Metrikler: [ekran 7](../17-ekran-ayrintilari.md#7-metrik-grafikleri) (1 sa / 24 sa / 7 gün; veri boşluğunda çizgi kesilir; sıcaklık yoksa kart gizlenir).
- [ ] Servis listesi: [ekran 8](../17-ekran-ayrintilari.md#8-servis-listesi) · durumlar: [boş](../ekranlar/durum-servisler-bos.png) · [yükleniyor](../ekranlar/durum-servisler-yukleniyor.png) · [hata](../ekranlar/durum-servisler-hata.png).
- [ ] Servis detayı: [ekran 9](../17-ekran-ayrintilari.md#9-servis-detayı) · rol görünümleri: [sahip](../ekranlar/durum-servis-sahip.png) · [operatör](../ekranlar/durum-servis-operator.png) · [izleyici](../ekranlar/durum-servis-izleyici.png).
- [ ] Eylem düğmeleri = `capabilities` ∩ servis durumu; onay diyaloğu: [görünüm](../ekranlar/durum-onay-durdur.png).
- [ ] Komut: her dokunuşta yeni `idempotency_key`, 2 sn'de bir durum sorgusu, son durumda yenileme.
- [ ] 403: net mesaj, servis yeniden yüklenir, düğme kaybolur: [görünüm](../ekranlar/durum-yetkisiz-403.png). **Ekran 9 kendiliğinden yenilenmez** (demo adım 2 buna dayanır).
- [ ] Log isteği ve gösterimi (JetBrains Mono); komut geçmişi yalnızca `command.history` ile.

## Kapsam dışı
- Oyuncu sayısı.

## Bitti ölçütü
- [ ] Üç rol görünümü ve 403 akışı widget testinde.
- [ ] `queued`, `timeout`, `rejected`, `failed` durumlarının her biri anlaşılır metinle gösteriliyor.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
