# [M-15] Tanıtım, yardım, hakkında ve yasal sayfalar

**Paket:** M-15 · **Kulvar:** Mobil (ve `release-apk` iş akışı) · **Gereksinimler:** FR-08, FR-09

**Bağımlı olduğu:** [M-14](M-14-app-update.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama. `SUPPORT_EMAIL` gizli değeri tanımlanmadan birleştirme; proje sahibine sor.

**Dal:** `feat/m15-info-pages`

## Amaç
İlk kez yükleyen kullanıcıya uygulamayı tanıtmak; gizlilik, şartlar, yardım ve destek bilgisini uygulamada bulundurmak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [17 Ekran 27-30](../17-ekran-ayrintilari.md#27-tanıtım-çizilmedi), [ekran 2](../17-ekran-ayrintilari.md#2-kayıt) ve [ekran 17](../17-ekran-ayrintilari.md#17-ayarlar-ve-profil)
- [19 Yasal Metinler](../19-yasal-metinler.md)
- [05 Açılış yönlendirmesi](../05-ui-ux.md#navigasyon)
- [12 APK yayını](../12-kurulum-ve-yayin.md#apk-yayını)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Ekran 27, 28, 29, 30 ve rotaları; oturumsuz da açılırlar.
- [ ] Kayıtta kabul cümlesi ve bağlantılar; Ayarlar'da Bilgi bölümü.
- [ ] Yasal metinler asset olarak; [19](../19-yasal-metinler.md) ile aynı oldukları testle denetlenir.
- [ ] `SUPPORT_EMAIL` derleme değeri ve iş akışındaki denetimi.
- [ ] Önce ekran görüntüleri üretilir, proje sahibi onaylar, `docs/ekranlar`'a eklenir.

## Kapsam dışı
- Uygulamadan hesap silme ([M-16](M-16-account-deletion.md)), kabul kaydı, web sayfaları, canlı destek.

## Bitti ölçütü
- [ ] İlk açılış, ikinci açılış, açık oturum, davet ve sıfırlama bağlantısı: tanıtım yalnızca ilkinde görünür (test).
- [ ] Kayıtta yazılanlar yasal sayfadan dönünce durur (test).
- [ ] Destek e-postasına sunucu adı, kullanıcı kimliği veya token eklenmez (test).
- [ ] Destek adresi yokken satır görünmez (test).
- [ ] 1.3 yazı ölçeğinde, dikey ve yatayda taşma yok (test).
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/`, `.github/workflows/release-apk.yml` ve `docs/ekranlar/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
