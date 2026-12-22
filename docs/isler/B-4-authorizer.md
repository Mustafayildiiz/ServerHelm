# [B-4] Authorizer, denetim yazıcısı ve sunucu yönetimi

**Paket:** B-4 · **Kulvar:** Backend · **Gereksinimler:** FR-10, FR-13, FR-14, FR-43, FR-50 (varsayılan kurallar), FR-60, FR-80

**Bağımlı olduğu:** [B-3](B-3-auth.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/b4-authorizer`

**GitHub kopyası (isteğe bağlı):** [#10](https://github.com/Mustafayildiiz/ServerHelm/issues/10)

## Amaç
Tek yetki noktasını ve sunucu uçlarını kurmak. Sonraki tüm backend işleri buna dayanır.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [06 Kimlik ve Yetki](../06-kimlik-ve-yetki.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [Modül: Denetim Kaydı](../moduller/denetim-kaydi.md)
- [Modül: Uyarılar](../moduller/uyarilar-ve-bildirimler.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] `Authorizer.Can(ctx, userID, serverID, permission, serviceID)` 06'daki imza ve sonuç tablosuyla.
- [ ] `capabilities` üretimi aynı `Authorizer` ile (sunucu ve servis düzeyi).
- [ ] Denetim yazıcısı: iş ile aynı transaction'da; `denied` kaydı kendi transaction'ında.
- [ ] `GET/POST /servers`, `GET/PATCH/DELETE /servers/{id}`; `q` ve `health` filtreleri; `Server` nesnesinin tüm alanları.
- [ ] Sunucu oluşturma transaction'ı: `servers` + `owner` üyeliği + 6 varsayılan uyarı kuralı.
- [ ] Rota taraması testi: kayıtlı her `/api/v1` rotası beklenen izin listesinde olmak zorunda; tokensız her rota 401.

## Kapsam dışı
- Eşleştirme (B-5), üyeler (B-6), denetim listeleme (B-10).

## Bitti ölçütü
- [ ] Rol × izin matrisinin her hücresi tablo testinde.
- [ ] Üye olmayan 404, izinsiz üye 403.
- [ ] İzin listesine eklenmemiş yeni bir rota testi düşürüyor.
- [ ] Sunucu silinince denetim kaydı `server_id = NULL` ile kalıyor.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`backend/`, `deploy/docker-compose*.yml`, `.env.example`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
