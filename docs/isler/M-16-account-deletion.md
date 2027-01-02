# [M-16] Uygulamadan hesap silme

**Paket:** M-16 · **Kulvar:** Mobil · **Gereksinimler:** FR-90

**Bağımlı olduğu:** [B-13](B-13-account-deletion.md), [M-15](M-15-info-pages.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/m16-account-deletion`

**Birleştirme:** Sözleşme testleri [11](../11-api-sozlesmesi.md), [18](../18-metinler.md) ve denetim tablosunu kodla karşılaştırır, uygulama da [19](../19-yasal-metinler.md)'u içinde taşır. Bu yüzden hesap silme belgeleri, B-13 ve M-16 ayrı PR'larda hazırlanır ama M-15'ten sonra **art arda** birleştirilir (K-97). İki paket de belge dalından (`docs/account-deletion`) başlar.

## Amaç
Kullanıcının hesabını Ayarlar'dan, e-postasını doğrulamamış kullanıcının ise doğrulama ekranından silebilmesi.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [17 Ekran 17](../17-ekran-ayrintilari.md#17-ayarlar-ve-profil) ("Hesabı sil" alt sayfası), [ekran 22](../17-ekran-ayrintilari.md#22-e-posta-doğrulama) ve [ekran 28](../17-ekran-ayrintilari.md#28-yardım-ve-destek-çizilmedi)
- [06 Hesap silme](../06-kimlik-ve-yetki.md#hesap-silme)
- [11 Hesap uçları](../11-api-sozlesmesi.md#hesap-uçları)
- [18 Metinler](../18-metinler.md) ve [19 Yasal Metinler](../19-yasal-metinler.md)
- [Bileşen ölçüleri](../../design-system/serverhelm/BILESENLER.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Repository, sahte API ve `errors.json`: `POST /me/delete`, `owned_servers_exist`.
- [ ] "Hesabı sil" alt sayfası; ekran 17'deki satır ve ekran 22'deki bağlantı aynı sayfayı açar.
- [ ] Başarıda çıkıştaki yerel temizlik; FCM token'ı silinir, `app-updates` aboneliği kalmaz.
- [ ] Denetim cümlesi `member.account_deleted`.
- [ ] Yasal metin asset'leri ve ekran 28'deki soru 17 ve 19 ile eşitlenir. 19'daki "Son güncelleme" tarihleri birleştirme gününe getirilir.
- [ ] Önce ekran görüntüleri üretilir, proje sahibi onaylar, `docs/ekranlar`'a eklenir.

## Kapsam dışı
- Backend değişikliği, sunucuları bu sayfadan silme, web sayfası.

## Bitti ölçütü
- [ ] Yanlış parola, sahip olunan sunucu, 429, bağlantı hatası ve çift dokunma (test).
- [ ] Başarıda giriş ekranı açılır, geri tuşu hesaba dönmez, token ve FCM kaydı kalmaz, görünüm ayarları kalır (test).
- [ ] Yanıtı kaybolan silmenin yeniden denenmesi oturumu kapatır (test).
- [ ] Doğrulanmamış kullanıcı ekran 22'den silebilir (test).
- [ ] Parola ekrandan çıkınca bellekte ve loglarda kalmaz.
- [ ] 1.3 yazı ölçeğinde, dikey ve yatayda, klavye açıkken taşma yok (test).
- [ ] Gerçek backend ile denendi. Yapılamadıysa PR'da "denenmedi" yazılır.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/`, `docs/ekranlar/` ve `docs/19-yasal-metinler.md`'deki tarihler. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
