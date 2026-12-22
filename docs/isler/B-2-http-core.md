# [B-2] Ortak HTTP katmanı

**Paket:** B-2 · **Kulvar:** Backend · **Gereksinimler:** NFR-04, NFR-09

**Bağımlı olduğu:** [T-2](T-2-ci.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/b2-http-core`

**GitHub kopyası (isteğe bağlı):** [#5](https://github.com/Mustafayildiiz/ServerHelm/issues/5)

## Amaç
Tüm uçların kullanacağı hata, sayfalama, hız sınırı ve log altyapısını kurmak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [06 Kimlik ve Yetki](../06-kimlik-ve-yetki.md)
- [18 Metinler](../18-metinler.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] 11'deki hata biçimi, `request_id` ve 18'deki Türkçe mesajlar. Domain hatası → HTTP kodu çevirisi tek yerde.
- [ ] İstek çözümleme ve doğrulama (422 `fields`), 1 MB gövde sınırı, panic yakalama.
- [ ] İmleçli sayfalama yardımcısı (`limit`, `cursor`, `next_cursor`).
- [ ] Bellekte hız sınırlayıcı; 429 + `Retry-After`. İstemci IP'si yalnızca `TRUST_CF_HEADERS=true` iken `CF-Connecting-IP`'den okunur.
- [ ] `slog` JSON erişim logu: yol ham hâliyle değil rota kalıbıyla; `Authorization` ve gövde loglanmaz.
- [ ] `Clock` arayüzü ve testte ilerletilebilen sahtesi.
- [ ] Arka plan işi çalıştırıcısı (aralık, düzgün kapanma, panic'te sürecin düşmemesi).

## Kapsam dışı
- Kimlik ve yetki (B-3, B-4).

## Bitti ölçütü
- [ ] Her hata türü için sözleşmeye uygun yanıt testi.
- [ ] Logda token veya ham `/sifirla/…` yolu bulunmadığını gösteren test.
- [ ] Hız sınırlayıcı `Clock` ile, `sleep` kullanmadan test edildi.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`backend/`, `deploy/docker-compose*.yml`, `.env.example`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
