# [B-13] Hesap silme

**Paket:** B-13 · **Kulvar:** Backend · **Gereksinimler:** FR-90, FR-63

**Bağımlı olduğu:** [B-12](B-12-member-permissions.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/b13-account-deletion`

**Birleştirme:** Sözleşme testleri [11](../11-api-sozlesmesi.md), [18](../18-metinler.md) ve denetim tablosunu kodla karşılaştırır, uygulama da [19](../19-yasal-metinler.md)'u içinde taşır. Bu yüzden hesap silme belgeleri, B-13 ve M-16 ayrı PR'larda hazırlanır ama M-15'ten sonra **art arda** birleştirilir (K-97). İki paket de belge dalından (`docs/account-deletion`) başlar.

## Amaç
Kullanıcının hesabını kendisinin silebilmesi: kişisel verisi gider, başkalarının sunucu geçmişi bozulmaz.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [06 Hesap silme](../06-kimlik-ve-yetki.md#hesap-silme) ve hız sınırları
- [04 Hesap silme](../04-veritabani.md#hesap-silme) ve [Saklama süreleri](../04-veritabani.md#saklama-süreleri)
- [11 Hesap uçları](../11-api-sozlesmesi.md#hesap-uçları)
- [Modül: Hesap ve Kimlik](../moduller/hesap-ve-kimlik.md)
- [Modül: Denetim Kaydı](../moduller/denetim-kaydi.md)
- [18 Metinler](../18-metinler.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] `POST /me/delete`, `owned_servers_exist` ve hatalı parola sınırı.
- [ ] 04'teki tablo, tek transaction'da. Migration gerekmez.
- [ ] Kilit sırası: önce kullanıcının üye olduğu sunucular (kimlik sırasıyla), sonra kullanıcı. Üyelikler ve parola kilitten sonra yeniden okunur. `lockServer`'daki "tek sunucu" notu buna göre güncellenir.
- [ ] Kullanıcıya satır ekleyen işlemler (sunucu ekleme, davet kabulü, cihaz kaydı, tercih yazma) kullanıcının hâlâ etkin olduğunu aynı transaction'da, kullanıcı kilidiyle denetler. Bugünkü `LockUser` yabancı anahtar eklemelerini durdurmaz.
- [ ] Denetim: `member.account_deleted` ve `account.deleted`.
- [ ] Temizlik işi: 90 günden eski `audit_logs.ip`, 1 yıldan eski `audit_logs` (`account.deleted` hariç).
- [ ] `delete-account {kimlik}` alt komutu: aynı kurallar, parolasız; yalnızca sunucuya erişimi olan işletici için ([12](../12-kurulum-ve-yayin.md)).

## Kapsam dışı
- Mobil ekran ([M-16](M-16-account-deletion.md)).
- Sahiplik devri, geri alma süresi, veri dışa aktarma, silme e-postası.
- Teknik günlüğün saklama süresi.

## Bitti ölçütü
- [ ] Hesap modülündeki hesap silme testlerinin tamamı otomatik.
- [ ] Silmeden sonra veritabanının hiçbir metin veya `jsonb` sütununda kişinin adı ve e-postası bulunmaz; başkasının sunucusunun komut, uyarı ve denetim listeleri açılır ve "Silinmiş kullanıcı" gösterir (test).
- [ ] Silinen hesap: eski access ve refresh token, giriş, parola sıfırlama isteği ve eski sıfırlama bağlantısı reddedilir (test).
- [ ] Silme ile eşzamanlı sunucu ekleme ve davet kabulünde sahipsiz sunucu veya üyelik kalmaz, kilitlenme olmaz (test).
- [ ] Parola loga ve denetim kaydına düşmez (test).
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`backend/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
