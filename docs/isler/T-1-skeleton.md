# [T-1] Depo iskeleti ve yerel geliştirme ortamı

**Paket:** T-1 · **Kulvar:** Temel · **Gereksinimler:** -

**Bağımlı olduğu:** yok, hemen başlanabilir

**Dal:** `feat/t1-skeleton`

**GitHub kopyası (isteğe bağlı):** [#1](https://github.com/Mustafayildiiz/ServerHelm/issues/1)

## Amaç
Üç kulvarın üzerinde çalışacağı derlenen, boş iskeleti kurmak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [03 Mimari](../03-mimari.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [12 Kurulum ve Yayın](../12-kurulum-ve-yayin.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Klasör yapısını [03 - Depo yapısı](../03-mimari.md#depo-yapısı)'na göre oluştur. `backend` ve `agent` ayrı Go modülleridir (`github.com/Mustafayildiiz/ServerHelm/backend`, `…/agent`); `go.work` yok.
- [ ] `.gitattributes`: `* text=auto eol=lf`. Depo Windows'ta geliştiriliyor; CRLF, ajanın kurulum betiğini Linux'ta bozar.
- [ ] `.gitignore`: `.env`, `.env.production`, `google-services.json`, `deploy/secrets/`, `key.properties`, imza anahtarları, `*.dump`, derleme çıktıları.
- [ ] `.env.example`: 12'deki backend ve compose değişkenlerinin tamamı, gerçek değer olmadan.
- [ ] `deploy/docker-compose.dev.yml` (`name: serverhelm-dev`): PostgreSQL + Mailpit, portlar yalnızca `127.0.0.1`.
- [ ] Backend: `serve` alt komutu, `internal/config` (geliştirmede `.env` dosyasını yukarı doğru arar), `GET /healthz` (veritabanı yoksa 503), düzgün kapanma.
- [ ] Ajan: `version` alt komutu olan, linux/amd64 ve linux/arm64 için derlenen boş uygulama.
- [ ] Mobil: `com.serverhelm.app` paket adlı, minSdk 29, yalnızca Android hedefli boş Flutter uygulaması; 08'deki `lib/` klasörleri.

## Kapsam dışı
- Migration, iş kuralı, CI, yayın compose'u (E-2).

## Bitti ölçütü
- [ ] `go build ./...` iki modülde, `flutter build apk --debug` mobilde hatasız.
- [ ] Geliştirme compose'u ayakta iken `/healthz` 200, PostgreSQL durdurulunca 503.
- [ ] 12'deki yerel geliştirme adımları Windows PowerShell'de bu paketin kapsadığı kadarıyla çalışıyor.
- [ ] PR açıklamasında çalıştırılan komutlar ve sonuçları var.

## Dosya sınırı
Kök dosyalar, `.github/` ve ilk iskelet. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
