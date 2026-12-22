# [B-3] Kimlik: kayıt, giriş, e-posta doğrulama, parola

**Paket:** B-3 · **Kulvar:** Backend · **Gereksinimler:** FR-01, FR-02, FR-03, FR-05, FR-06, FR-07

**Bağımlı olduğu:** [B-1](B-1-schema.md), [B-2](B-2-http-core.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/b3-auth`

**GitHub kopyası (isteğe bağlı):** [#9](https://github.com/Mustafayildiiz/ServerHelm/issues/9)

## Amaç
Kullanıcı hesabı ve oturum uçlarını tamamlamak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [Modül: Hesap ve Kimlik](../moduller/hesap-ve-kimlik.md)
- [06 Kimlik ve Yetki](../06-kimlik-ve-yetki.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [12 Kurulum ve Yayın](../12-kurulum-ve-yayin.md)
- [18 Metinler](../18-metinler.md)
- [Modül: Denetim Kaydı](../moduller/denetim-kaydi.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] 11 - Kimlik uçları'nın tamamı ve Hesap uçları'ndan `verify-email`, `resend-verification`, `GET/PATCH /me`, `PATCH /me/email`, `POST /me/password`.
- [ ] JWT access token (`sub`, `fam`) ve dönen refresh token; yeniden kullanımda aile iptali.
- [ ] Kimlik middleware'i: token, kullanıcı durumu, `email_not_verified` denetimi.
- [ ] SMTP gönderici (arayüz arkasında; 10 sn zaman aşımı, 3 deneme) ve iki şablon: [e-posta metinleri](../18-metinler.md#e-postalar).
- [ ] E-posta commit'ten sonra gönderilir; gönderim hatası kaydı bozmaz.
- [ ] 06'daki kimlik hız sınırları.
- [ ] Parola değiştirme ve sıfırlama denetim kaydına yazılır (`account.*`).

## Kapsam dışı
- `/sifirla/{token}` HTML sayfası (B-6), `POST /devices` ve bildirim tercihleri (B-9).

## Bitti ölçütü
- [ ] Hesap modülündeki "Testler" bölümünün tamamı otomatik.
- [ ] Mailpit'te iki e-posta da görüntüleniyor.
- [ ] `forgot-password`, var olan ve olmayan hesapta aynı yanıtı veriyor.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`backend/`, `deploy/docker-compose*.yml`, `.env.example`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
