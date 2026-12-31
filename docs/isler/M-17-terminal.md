# [M-17] Terminal ekranı ve yetkisi

**Paket:** M-17 · **Kulvar:** Mobil · **Gereksinimler:** FR-39

**Bağımlı olduğu:** [A-9](A-9-terminal.md), [M-15](M-15-info-pages.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/m17-terminal`

## Amaç
Yetkili kişinin telefondan SSH'taki gibi çalışan bir terminal açması; sahibin bu yetkiyi yöneticiye verip alabilmesi.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [20 Terminal](../20-terminal.md) (tamamı)
- [17 Ekran 6](../17-ekran-ayrintilari.md#6-sunucu-detayı), [13](../17-ekran-ayrintilari.md#13-üye-yetkileri), [26](../17-ekran-ayrintilari.md#26-konsol)
- [Bileşen ölçüleri](../../design-system/serverhelm/BILESENLER.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] **Önce tasarım:** parola sayfası, terminal (dikey, yatay, klavye açık), kapalı ve bitmiş durum, 13'teki satır. Proje sahibi onaylamadan kod yazılmaz.
- [ ] Terminal öykünücüsü paketi: bakımı, lisansı ve ekran okuyucu desteği PR'da yazılır; uygun paket yoksa sor.
- [ ] Ekran 31, ekran 6'daki satır, ekran 13'teki yetki ve onayı, Yardım'daki soru.
- [ ] `docs/19` ve uygulamadaki gizlilik metnine terminal maddesi, "Son güncelleme" tarihiyle.
- [ ] 05 ve 17'ye ekran 31; görseller `docs/ekranlar`'a.
- [ ] Sahte API: geri yazan terminal.
- [ ] `docs/11`'deki "(M-17)" işaretleri ve testteki istisnası kaldırılır.

## Kapsam dışı
- Birden çok sekme, dosya aktarma, kayıtlı komutlar, biyometrik giriş.

## Bitti ölçütü
- [ ] Yetkisi olmayan ne satırı ne ekranı görür; yönetici yetkiyi kendisi açamaz (test).
- [ ] Parola ve çıktı cihaza yazılmaz, ekrandan çıkınca bellekten silinir (test).
- [ ] Her `reason` metni, arka planda 2 dk sonra kapanma (test).
- [ ] Türkçe klavyeyle yazma, Ctrl+C, oklar, yapıştırma ve `sudo` gerçek telefonda denendi.
- [ ] Terminal dışındaki parçalarda 1.3 yazı ölçeğinde, dikey ve yatayda taşma yok (test).
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/`, `docs/05`, `docs/17`, `docs/19`, `docs/11`'deki işaretler, `docs/ekranlar/`. Dışına çıkma; gerekiyorsa sor.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
