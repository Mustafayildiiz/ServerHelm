# [B-6] Üyeler, servis izinleri, davetler ve bağlantı sayfaları

**Paket:** B-6 · **Kulvar:** Backend · **Gereksinimler:** FR-06 (bağlantı sayfası), FR-40, FR-41, FR-42, FR-44, FR-45, FR-46, FR-47

**Bağımlı olduğu:** [B-4](B-4-authorizer.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/b6-members`

**GitHub kopyası (isteğe bağlı):** [#12](https://github.com/Mustafayildiiz/ServerHelm/issues/12)

## Amaç
Sunucu paylaşımını tamamlamak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [Modül: Rol Yönetimi](../moduller/rol-yonetimi.md)
- [06 Kimlik ve Yetki](../06-kimlik-ve-yetki.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [12 Kurulum ve Yayın](../12-kurulum-ve-yayin.md)
- [18 Metinler](../18-metinler.md)
- [Modül: Denetim Kaydı](../moduller/denetim-kaydi.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] 11 - Üye ve davet uçları'nın tamamı. Davet kodu yalnızca gövdede taşınır.
- [ ] Rol tavanı, sahip koruması, rol düşünce servis izinlerinin ve davetlerin iptali.
- [ ] Servis izinleri toplu `PUT`; denetime yalnızca değişen servisler yazılır.
- [ ] Davet kabulü satır kilidiyle; son kullanım hakkı için iki eşzamanlı kabulden biri başarısız olur.
- [ ] Üye çıkarma: üyelik, izinler, o sunucuya ait bildirim tercihi ve oluşturduğu davetler.
- [ ] HTML sayfaları `/davet/{kod}`, `/sifirla/{token}` (`Referrer-Policy: no-referrer`, dış kaynak yok) ve `/.well-known/assetlinks.json` (`ANDROID_PACKAGE`, `ANDROID_CERT_SHA256`).

## Kapsam dışı
- Mobil ekranlar.

## Bitti ölçütü
- [ ] Rol modülündeki "Testler" bölümünün tamamı otomatik.
- [ ] İzin değişikliği operatörün bir sonraki isteğinde geçerli.
- [ ] Sayfalar koddaki HTML karakterlerini kaçırıyor (XSS testi).
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`backend/`, `deploy/docker-compose*.yml`, `.env.example`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
