# [M-14] Yeni sürüm bildirimi

**Paket:** M-14 · **Kulvar:** Mobil (ve `release-apk` iş akışı) · **Gereksinimler:** FR-56, FR-57

**Bağımlı olduğu:** [M-13](M-13-home-sections.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/m14-app-update`

## Amaç
Yeni bir sürüm yayınlanınca kullanıcının bunu bildirimle ve uygulama içinde görüp yükleyebilmesi.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [12 Yeni sürüm bildirimi](../12-kurulum-ve-yayin.md#yeni-sürüm-bildirimi)
- [11 Yeni sürüm iletisi](../11-api-sozlesmesi.md#uyarı-ve-bildirim-uçları)
- [17 Ekran 3](../17-ekran-ayrintilari.md#3-genel) ve [ekran 17](../17-ekran-ayrintilari.md#17-ayarlar-ve-profil)
- [18 Yeni sürüm metinleri](../18-metinler.md#yeni-sürüm)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] `release-apk.yml`: release adı, sürüm karşılaştırması, `FCM_SENDER_JSON` ile konuya gönderim. Anahtar ve erişim belirteci günlüğe yazılmaz.
- [ ] `updates` bildirim kanalı; `app-updates` aboneliği token işleriyle aynı sırada.
- [ ] Push çözümleme `app_update` türünü tanır; uyarı iletisinin davranışı değişmez.
- [ ] Sürüm denetimi: günde bir istek, saklanan sonuç, sessiz hata. GitHub isteğine oturum başlığı **eklenmez**.
- [ ] Genel ve Ayarlar satırları; sabit adresi tarayıcıda açma.
- [ ] Sürüm numarası 1.1.0 yapılır.

## Kapsam dışı
- APK'yı uygulamanın indirmesi veya kurması (`REQUEST_INSTALL_PACKAGES`), zorunlu güncelleme, sürüm notları.
- Backend değişikliği.

## Bitti ölçütü
- [ ] Sürüm karşılaştırması: `1.10.0` > `1.9.0`, eşit, düşük, çözümlenemeyen ad (test).
- [ ] Aynı gün ikinci açılışta istek gitmez; bildirim gelince gider; hata ekranda görünmez (test).
- [ ] İletideki beklenmeyen alanlar açılan adresi değiştiremez (test).
- [ ] Çıkışta abonelik kalmaz (test).
- [ ] Aynı sürümle yapılan ikinci yayında bildirim gitmez (iş akışı betiği testi).
- [ ] 1.3 yazı ölçeğinde, dikey ve yatayda taşma yok (test).
- [ ] Gerçek telefonda denendi; denenemediyse PR'da yazıldı.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/` ve `.github/workflows/release-apk.yml`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
