# [E-2] Yayın

**Paket:** E-2 · **Kulvar:** Birleştirme · **Gereksinimler:** NFR-03

**Bağımlı olduğu:** [E-1](E-1-integration.md), [M-10](M-10-console.md), [P-1](P-1-accounts.md)

**Dal:** `feat/e2-release`

**GitHub kopyası (isteğe bağlı):** [#29](https://github.com/Mustafayildiiz/ServerHelm/issues/29)

## Amaç
Sistemi Cloudflare Tunnel arkasında yayına almak. Agent dosyaları hazırlar; hesap, anahtar ve DNS adımlarını proje sahibi yapar.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [12 Kurulum ve Yayın](../12-kurulum-ve-yayin.md)
- [03 Mimari](../03-mimari.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] `backend/Dockerfile` (çok aşamalı, root olmayan kullanıcı).
- [ ] `deploy/docker-compose.yml` (`name: serverhelm`): PostgreSQL (portsuz) + backend (`127.0.0.1:8081`) + cloudflared; `APP_ENV=production`, sağlık denetimi, yeniden başlatma, `fcm.json` salt okunur.
- [ ] İmzalı APK derlemesi.
- [ ] 12 - Yayın kontrolü listesini uygula.
- [ ] Yedek alma ve boş veritabanına **geri yükleme** denemesi; adımı 12'ye ekle.

## Kapsam dışı
- VPS, otomatik dağıtım.

## Bitti ölçütü
- [ ] Yayın kontrol listesinin tamamı işaretli.
- [ ] Geliştirme compose'u aynı anda çalışırken veriler karışmıyor.
- [ ] Mevcut alan adındaki diğer uygulama etkilenmedi.

## Dosya sınırı
Tüm klasörler (bu aşamada başka agent çalışmaz).

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
