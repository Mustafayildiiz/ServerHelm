# [M-2] Ağ katmanı, modeller, sahte API ve yönlendirme

**Paket:** M-2 · **Kulvar:** Mobil · **Gereksinimler:** FR-02, NFR-05

**Bağımlı olduğu:** [T-2](T-2-ci.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/m2-app-core`

**GitHub kopyası (isteğe bağlı):** [#8](https://github.com/Mustafayildiiz/ServerHelm/issues/8)

## Amaç
Ekranların backend beklemeden geliştirilebileceği altyapıyı kurmak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [05 UI/UX](../05-ui-ux.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [12 Kurulum ve Yayın](../12-kurulum-ve-yayin.md)
- [18 Metinler](../18-metinler.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] 11'deki tüm nesneler için modeller ve tipli `ApiException` (`code` ile).
- [ ] dio istemcisi: token ekleme, 401 `token_expired`'da **tek seferlik ortak** yenileme (diğer 401'ler: 11 - Mobilin 401 davranışı), yenileme başarısızsa oturumu kapatma.
- [ ] Her alan için repository arayüzü + gerçek + sahte uygulama. `USE_FAKE_API=true` iken `assets/fake/` örnekleri (içerik: 12 - Örnek veri); sahte API komut durumlarını zamanla ilerletir.
- [ ] Oturum: `flutter_secure_storage`, açılış yönlendirmesi (05 - Navigasyon).
- [ ] 05'teki 25 rotanın tamamı (geçici boş sayfalarla) ve derin bağlantılar: `/davet/{kod}`, `/sifirla/{token}`. Alan adı `local.properties` → `serverhelm.linkHost`'tan.
- [ ] Oturumsuz gelen davet kodunu saklama.
- [ ] Yenileme yardımcısı (açılış, öne gelme, çekme, 30 sn) ve ortak 403/404 davranışı (05).
- [ ] HTTP'ye yalnızca debug derlemede izin.

## Kapsam dışı
- Ekran tasarımı.

## Bitti ölçütü
- [ ] Sahte JSON'ların tamamı modellerle ayrıştırılıyor (test).
- [ ] Eşzamanlı üç 401'de tek yenileme isteği gidiyor (test).
- [ ] `USE_FAKE_API=true` ile uygulama backend olmadan açılıyor.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
