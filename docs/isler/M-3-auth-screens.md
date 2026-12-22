# [M-3] Kimlik ekranları

**Paket:** M-3 · **Kulvar:** Mobil · **Gereksinimler:** FR-01, FR-02, FR-05, FR-06

**Bağımlı olduğu:** [M-1](M-1-design-system.md), [M-2](M-2-app-core.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/m3-auth-screens`

**GitHub kopyası (isteğe bağlı):** [#22](https://github.com/Mustafayildiiz/ServerHelm/issues/22)

## Amaç
Ekran 1, 2 ve 18-23'ü yapmak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [05 UI/UX](../05-ui-ux.md)
- [Modül: Hesap ve Kimlik](../moduller/hesap-ve-kimlik.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [17 Ekran Ayrıntıları](../17-ekran-ayrintilari.md)
- [18 Metinler](../18-metinler.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Giriş ve kayıt: [ekran 1](../17-ekran-ayrintilari.md#1-giriş) · [ekran 2](../17-ekran-ayrintilari.md#2-kayıt).
- [ ] Parolamı unuttum, bağlantı gönderildi, yeni parola, güncellendi: [ekran 18](../17-ekran-ayrintilari.md#18-parolamı-unuttum) · [ekran 19](../17-ekran-ayrintilari.md#19-sıfırlama-bağlantısı-gönderildi) · [ekran 20](../17-ekran-ayrintilari.md#20-yeni-parola-belirle) · [ekran 21](../17-ekran-ayrintilari.md#21-parola-güncellendi).
- [ ] E-posta doğrulama ve doğrulandı: [ekran 22](../17-ekran-ayrintilari.md#22-e-posta-doğrulama) · [ekran 23](../17-ekran-ayrintilari.md#23-e-posta-doğrulandı). Hatalı kod ve geçersiz bağlantı: [hatalı kod](../ekranlar/durum-kod-hatali.png) · [geçersiz bağlantı](../ekranlar/durum-baglanti-gecersiz.png).
- [ ] Dikey ve yatay yerleşim, metinler, hata ve boş durumlar 17'deki gibi.
- [ ] 60 sn geri sayım; 429'da `Retry-After` süresi.
- [ ] "E-posta adresini değiştir": ekran 22'de `PATCH /me/email`, ekran 19'da ekran 18'e dönüş.
- [ ] Kod alanı yapıştırmayı ve tek seferlik kod otomatik doldurmayı destekler; parola alanlarında otomatik doldurma ipuçları.

## Kapsam dışı
- Parola değiştirme (M-7).

## Bitti ölçütü
- [ ] Sahte API ile kayıt → doğrulama → Genel ve sıfırlama akışı baştan sona.
- [ ] Her `code` için doğru mesaj (widget testleri).
- [ ] Dikey/yatay ekran görüntüleri PR'da.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
