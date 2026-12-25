# [M-6] Üyeler, servis izinleri ve davet

**Paket:** M-6 · **Kulvar:** Mobil · **Gereksinimler:** FR-40, FR-41, FR-42, FR-44, FR-45, FR-46, FR-47

**Bağımlı olduğu:** [M-9](M-9-new-look.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/m6-sharing`

**GitHub kopyası (isteğe bağlı):** [#25](https://github.com/Mustafayildiiz/ServerHelm/issues/25)

## Amaç
Ekran 12, 13, 14 ve 25'i yapmak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [05 UI/UX](../05-ui-ux.md)
- [Modül: Rol Yönetimi](../moduller/rol-yonetimi.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [17 Ekran Ayrıntıları](../17-ekran-ayrintilari.md)
- [18 Metinler](../18-metinler.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Üyeler: [ekran 12](../17-ekran-ayrintilari.md#12-üyeler-ve-roller) · çıkarma onayı: [görünüm](../ekranlar/durum-onay-uye-cikar.png). `can_edit = false` üye açılmaz.
- [ ] Servis izinleri: [ekran 13](../17-ekran-ayrintilari.md#13-servis-izinleri). Tek Kaydet; kaydedilmemiş değişiklikle çıkışta uyarı.
- [ ] Davet oluştur: [ekran 14](../17-ekran-ayrintilari.md#14-davet-oluştur). Kod ve link bir kez gösterilir; kopyala/paylaş; altta etkin davetler ve iptal.
- [ ] Daveti kabul et ([ekran 25](../17-ekran-ayrintilari.md#25-daveti-kabul-et-çizilmedi), çizimi yok, 17'deki tarifle): kod → önizleme → Katıl. Derin bağlantıyla kod dolu gelir. Tüm 404/409/410 durumları.
- [ ] Oturumsuz gelen davet, giriş/kayıt/doğrulama sonrası sürer.

## Kapsam dışı
- Sahiplik devri, sunucudan kendi isteğiyle ayrılma.

## Bitti ölçütü
- [ ] Yönetici ve sahip için seçilebilen roller farklı (test).
- [ ] Davet linki → kayıt → doğrulama → katılma akışı sahte API ile baştan sona.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
