# [B-14] Terminal: yetki, oturum ve akış

**Paket:** B-14 · **Kulvar:** Backend · **Gereksinimler:** FR-39

**Bağımlı olduğu:** [B-12](B-12-member-permissions.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/b14-terminal`

## Amaç
Sahibin ve sahibin izin verdiği yöneticinin, parolasını vererek sunucusundaki terminal programına canlı bağlanabilmesi.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [20 Terminal](../20-terminal.md) (tamamı)
- [06 Kimlik ve Yetki](../06-kimlik-ve-yetki.md)
- [03 Teknik Mimari](../03-mimari.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Migration: `agents` sütunları ve `terminal.open` yetkisi.
- [ ] Yetki kuralları; `Server.terminal`, `MemberPermissions.terminal` ve `PUT …/permissions` içinde isteğe bağlı `terminal`.
- [ ] Terminal anahtarı, `poll`, oturum açma ve iki akış; sınırlar, zaman aşımları ve oturum sırasında yetki denetimi.
- [ ] HTTP sunucusunun okuma/yazma süreleri uzun akışı kesmez; diğer uçlarda değişmez.
- [ ] Denetim kayıtları ve metinler.
- [ ] [20](../20-terminal.md)'nin "taşınır" bölümlerinden 04, 06, 11, 18 ve denetim tablosuna ait olanlar bu PR'da taşınır. Mobil sözleşme testi `docs/11`'deki her kullanıcı ucunu mobilde arar; ekran henüz olmadığı için iki uç "(M-17)" diye işaretlenir ve `mobile/test/repositories/api_repositories_test.dart` bu işareti "(eski)" gibi atlar. İşareti M-17 kaldırır.

## Kapsam dışı
- Terminal programı ([A-9](A-9-terminal.md)) ve ekran ([M-17](M-17-terminal.md)).
- Oturum kaydı, yeniden bağlanma, uçtan uca şifreleme.

## Bitti ölçütü
- [ ] [20 Testler](../20-terminal.md#testler): Yetki, Kimlik, Akış ve Sızıntı maddeleri otomatik.
- [ ] Yetkisi olmayan yanıtta `terminal` `null`; `grants` ve `grantable` on kodla kalır (test).
- [ ] `terminal` alanı olmayan eski istek yetkiyi değiştirmez (test).
- [ ] Süreç kapanırken açık oturumlar beklenmeden kapanır (test).
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`backend/`, yukarıda sayılan belgeler ve adı verilen tek mobil test. Dışına çıkma; gerekiyorsa sor.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
