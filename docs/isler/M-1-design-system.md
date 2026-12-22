# [M-1] Tema ve ortak bileşenler

**Paket:** M-1 · **Kulvar:** Mobil · **Gereksinimler:** NFR-06, NFR-07

**Bağımlı olduğu:** [T-2](T-2-ci.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/m1-design-system`

**GitHub kopyası (isteğe bağlı):** [#7](https://github.com/Mustafayildiiz/ServerHelm/issues/7)

## Amaç
Tüm ekranların kullanacağı görsel temeli kurmak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [Tasarım sistemi](../../design-system/serverhelm/MASTER.md)
- [05 UI/UX](../05-ui-ux.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [Bileşen ölçüleri](../../design-system/serverhelm/BILESENLER.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] MASTER §1-§7 token'ları: koyu/açık renk, yazı stilleri, boşluk, yarıçap, hareket. Inter ve JetBrains Mono uygulamaya gömülür (çalışırken indirilmez).
- [ ] Phosphor ikonları.
- [ ] 05 - Bileşen eşlemesi'ndeki tüm bileşenler; ölçüler [BILESENLER](../../design-system/serverhelm/BILESENLER.md)'de, bilgi kutusu, log kutusu ve alt sayfa dahil.
- [ ] Uygulama ikonu ve tek renk bildirim ikonu (MASTER §5).
- [ ] Cam katmanı ve opak "düşük efekt" karşılığı; sistem tercihi ve kullanıcı ayarı ile seçilir.
- [ ] `State/Feedback`: yükleniyor, boş, hata (yeniden dene).
- [ ] Uyarlanabilir iskelet: dikeyde alt menü, yatayda sol ray.
- [ ] Yalnızca debug derlemede açılan bileşen galerisi ekranı.

## Kapsam dışı
- Ekranlar, ağ katmanı.

## Bitti ölçütü
- [ ] Galeri koyu/açık, dikey/yatay ve 1.3 metin ölçeğinde taşma vermiyor (widget testi + ekran görüntüleri PR'da).
- [ ] Ekran kodunda ham hex yok; dokunma alanları ≥ 48 dp.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
