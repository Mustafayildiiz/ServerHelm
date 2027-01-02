# [M-19] Açılış ekranı

**Paket:** M-19 · **Kulvar:** Mobil · **Gereksinimler:** yok (K-106)

**Bağımlı olduğu:** [M-18](M-18-home-widgets.md)

**Dal:** `feat/m19-opening`

## Amaç
Uygulama açılırken boş ekran yerine, uygulamayı bekletmeyen kısa bir açılış göstermek.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [17 Ortak kurallar](../17-ekran-ayrintilari.md#ortak-kurallar), Açılış ekranı
- [MASTER §7](../../design-system/serverhelm/MASTER.md#7-hareket)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Açılış ekranı; telefonun ilk kareden önceki görüntüsü aynı işaretle başlar (Android 12 öncesi ve sonrası).
- [ ] Ekran görselleri `docs/ekranlar/` altına.

## Kapsam dışı
- Ses, yükleniyor göstergesi, uygulama ikonunun değişmesi.

## Bitti ölçütü
- [ ] Sunucular gelince veya alınamayınca hemen kapanır; yanıt gecikirse kendi süresinden uzun kalmaz (test).
- [ ] Animasyonlar kapalıyken görünmez (test).
- [ ] Emülatörde soğuk açılışta işaret yerinden oynamaz, titreme olmaz.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/`, `docs/10`, `docs/13`, `docs/17`, `docs/isler/`, `docs/ekranlar/`, `design-system/serverhelm/MASTER.md`.
