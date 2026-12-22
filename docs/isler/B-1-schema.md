# [B-1] Veritabanı şeması, roller ve geliştirme seed'i

**Paket:** B-1 · **Kulvar:** Backend · **Gereksinimler:** FR-43 (matris verisi)

**Bağımlı olduğu:** [T-2](T-2-ci.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/b1-schema`

**GitHub kopyası (isteğe bağlı):** [#4](https://github.com/Mustafayildiiz/ServerHelm/issues/4)

## Amaç
28 tabloyu, sabit rol/izin verisini ve sqlc altyapısını kurmak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [04 Veritabanı](../04-veritabani.md)
- [06 Kimlik ve Yetki](../06-kimlik-ve-yetki.md)
- [12 Kurulum ve Yayın](../12-kurulum-ve-yayin.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] 04'teki 28 tablo için ileri/geri migration. Ad biçimi `YYYYMMDDHHMMSS_aciklama`. V2 tabloları da dahil.
- [ ] Tüm `CHECK`, `UNIQUE` (kısmi ve `NULLS NOT DISTINCT` olanlar), indeks ve silme kuralları 04'teki gibi.
- [ ] Sabit UUID'li roller, 15 izin kodu ve 06'daki matris migration ile yüklenir. Operatörün "servis" yazan hücreleri `role_permissions`'a **eklenmez**.
- [ ] `server migrate up|down` ve `server seed` alt komutları. `serve`, yalnızca `APP_ENV=production` iken bekleyen migration'ları kendisi uygular.
- [ ] `seed`: 12'deki dört örnek kullanıcı (e-postası doğrulanmış), bir sunucu, üyelikler, servisler, operatör izinleri; içerik 12 - Örnek veri tablosundaki gibi. `APP_ENV=production` iken hata verir. Tekrar çalıştırılınca kayıt çoğaltmaz.
- [ ] argon2id yardımcı paketi (B-3 de kullanacak).
- [ ] `sqlc.yaml`, ilk sorgular ve transaction yardımcısı. `sqlc` ve `golang-migrate`, `go.mod` içinde `tool` olarak tanımlanır.
- [ ] Entegrasyon testleri için geçici şema yardımcısı (09).

## Kapsam dışı
- HTTP uçları.

## Bitti ölçütü
- [ ] Boş veritabanında tam ileri, tam geri, tekrar ileri hatasız (otomatik test).
- [ ] Yüklenen matris 06'daki tabloyla birebir aynı (otomatik test).
- [ ] Tek sahip, tek etkin komut ve uyarı tekilleştirme indekslerinin ihlali engellediği testle gösterildi.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`backend/`, `deploy/docker-compose*.yml`, `.env.example`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
