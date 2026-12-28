# [M-12] Üyeler ve üye yetkileri ekranları

**Paket:** M-12 · **Kulvar:** Mobil · **Gereksinimler:** FR-40, FR-41, FR-42, FR-44

**Bağımlı olduğu:** [B-12](B-12-member-permissions.md), [M-11](M-11-service-groups.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/m12-member-permissions`

**GitHub kopyası (isteğe bağlı):** [#92](https://github.com/Mustafayildiiz/ServerHelm/issues/92)

**Birleştirme:** Sözleşme testleri [11](../11-api-sozlesmesi.md)'i backend ve mobille iki yönde karşılaştırır. Bu yüzden yetki belgeleri, B-12 ve M-12 ayrı PR'larda hazırlanır ama **art arda** birleştirilir; M-12, B-12'nin dalından başlayabilir. Backend `main`'den kendiliğinden güncellendiği için yeni APK aynı gün kurulur.

## Amaç
Ekran 12'yi sadeleştirmek ve ekran 13'ü ön ayar ile tek tek yetkilerin birlikte ayarlandığı ekrana çevirmek.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [17 Ekran Ayrıntıları](../17-ekran-ayrintilari.md#13-üye-yetkileri): ekran 12, 13, 14, 25 ve onay tablosu
- [05 UI/UX](../05-ui-ux.md)
- [Bileşen ölçüleri](../../design-system/serverhelm/BILESENLER.md) (`Bar/Save`, `Chip/Action`, `Row/Member`, `Row/Toggle` Locked)
- [06 Yetki verme sınırı](../06-kimlik-ve-yetki.md#yetki-verme-sınırı)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md) (`MemberPermissions`)
- [18 Metinler](../18-metinler.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Modeller, repository ve sahte API; `assets/fake/` 11 ile aynı biçimde. Eski servis izni kodu silinir; `Row/Permission` uyarı kuralları ekranında kalır.
- [ ] Ekran 12: özet, ön ayar hapı, ekran 13'e geçiş, düzenlenemeyen üyede neden.
- [ ] Ekran 13: ön ayar, on yetki, servis seçimi alt sayfası, kilitli satırlar, `Bar/Save`, kaydetmeden çıkış, üyeyi çıkarma. Dikey ve yatay.
- [ ] Kilitler yalnızca `grantable` ve `presets`'ten; mobilde yetki kuralı yazılmaz.
- [ ] Ekran 14 ve 25'in değişen metinleri, denetim cümlesi `member.permissions_changed`.
- [ ] Bileşen galerisine `Bar/Save`, `Chip/Action` ve kilitli `Row/Toggle`.

## Kapsam dışı
- Backend değişikliği.
- Kendi ön ayarını kaydetme, davette ince ayar.

## Bitti ölçütü
- [ ] Ön ayar seçme, özelleştirme, ön ayara dönme, değişiklik sayısı, Vazgeç ve kaydetmeden çıkış test edildi.
- [ ] Servis seçimi: üç kapsam, hiç servis seçmeme, servisi olmayan sunucu (test).
- [ ] Sınırlı yönetici: kilitli yetki, kilitli servis, seçilemeyen "Tümü" ve ön ayar (test).
- [ ] 403, bağlantı hatası ve kayıt sırasında çift dokunma test edildi.
- [ ] 1.3 yazı ölçeğinde, dikey ve yatayda taşma yok (test).
- [ ] Gerçek backend ile dört rolde elle denendi. Yapılamadıysa PR'da "denenmedi" yazılır.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
