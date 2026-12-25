# [M-7] Uyarılar, bildirimler, ayarlar ve FCM

**Paket:** M-7 · **Kulvar:** Mobil · **Gereksinimler:** FR-02 (çıkış), FR-03, FR-04, FR-07, FR-50, FR-51, FR-52, FR-53, FR-55

**Bağımlı olduğu:** [M-9](M-9-new-look.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/m7-alerts-settings`

**GitHub kopyası (isteğe bağlı):** [#26](https://github.com/Mustafayildiiz/ServerHelm/issues/26)

## Amaç
Ekran 10, 11, 17 ve 24'ü yapmak, push almayı bağlamak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [05 UI/UX](../05-ui-ux.md)
- [Modül: Uyarılar](../moduller/uyarilar-ve-bildirimler.md)
- [Modül: Hesap ve Kimlik](../moduller/hesap-ve-kimlik.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [12 Kurulum ve Yayın](../12-kurulum-ve-yayin.md)
- [17 Ekran Ayrıntıları](../17-ekran-ayrintilari.md)
- [18 Metinler](../18-metinler.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Uyarılar/Bildirimler: [ekran 11](../17-ekran-ayrintilari.md#11-uyarılar--bildirimler) · Uyarı detayı: [ekran 24](../17-ekran-ayrintilari.md#24-uyarı-detayı) · Kurallar: [ekran 10](../17-ekran-ayrintilari.md#10-uyarı-kuralları) · Ayarlar: [ekran 17](../17-ekran-ayrintilari.md#17-ayarlar-ve-profil).
- [ ] Onayla/Çöz yalnızca `can_ack` ile. Kural ekle/düzenle/sil alt sayfası, aralık doğrulamaları.
- [ ] Ayarlar: profil satırı, Bildirimler ve Hesap bölümleri; Görünüm bölümü [M-9](M-9-new-look.md)'da yapıldı, değişmez. Ad düzenleme, parola değiştirme, bildirim tercihleri (genel + sunucu bazlı, tür, sessiz saat), çıkış (`fcm_token` gönderilir).
- [ ] FCM: izin isteme (Android 13+), token kaydı ve yenilenmesi, kapalı/arka plan/açık durumda bildirim, dokununca `/alerts/:id`: [görünüm](../ekranlar/durum-push.png).
- [ ] `google-services.json` yoksa Gradle eklentisi uygulanmaz ve push sessizce devre dışı kalır; CI böyle geçer.

## Kapsam dışı
- Bildirim sesi/kategori ayarı.

## Bitti ölçütü
- [ ] `google-services.json` olmadan derleme ve testler geçiyor.
- [ ] İzleyicide Onayla/Çöz görünmüyor (test).
- [ ] Push gerçek cihazda denendi; P-1 tamamlanmadıysa PR'da açıkça belirtildi.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
