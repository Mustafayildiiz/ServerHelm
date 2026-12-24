# 12 - Kurulum ve Yayın

> Belgeler tasarımı tanımlar. Bu dosyadaki dosya ve komutlar, ilgili iş paketi ([10](10-yol-haritasi.md)) tamamlanınca çalışır.
> Gerçek alan adı repoya yazılmaz; belgelerde `<alan-adı>` geçer, değer `.env` ve `.env.production` içindedir.

## Gerekenler
| Araç | Kullanım | Not |
|---|---|---|
| Go 1.27+ | backend, ajan | |
| Flutter (stable) + Android SDK | mobil | Emülatör **Google Play** imajlı olmalı (FCM için) |
| Docker Desktop | PostgreSQL, Mailpit, yayın | |
| WSL2 + Ubuntu | ajanı Linux'ta çalıştırma | `wsl --install -d Ubuntu`; Docker Desktop → WSL integration açılır |
| cloudflared | yalnızca yayın | Compose içinde konteyner olarak da çalışır |

`sqlc` ve `golang-migrate` ayrıca kurulmaz: `backend/go.mod` içinde `tool` olarak tanımlanır ve `go tool sqlc generate` ile çağrılır. Makefile yoktur; komutlar Windows'ta da doğrudan çalışır.

## Ortam değişkenleri
Kök dizindeki `.env` (repoya girmez); şablonu `.env.example`. Yayın ayrı dosya kullanır: `.env.production` (o da repoya girmez).

- `APP_ENV=production` değilken backend, çalışma dizininden yukarı doğru ilk `.env` dosyasını kendisi yükler; tanımlı ortam değişkeni dosyadakini ezer.
- **Geliştirme ve yayın veritabanı ayrıdır.** Compose dosyalarının üst düzey `name:` alanı farklıdır (`serverhelm-dev`, `serverhelm`); böylece konteyner ve volume paylaşılmaz. Yayın compose'u `APP_ENV=production` değerini ve `postgres` sunuculu `DATABASE_URL`'i kendisi verir, PostgreSQL için ana makinede port açmaz.

| Değişken | Zorunlu | Örnek / varsayılan | Açıklama |
|---|---|---|---|
| `APP_ENV` | hayır | `development` | `development` \| `production` |
| `HTTP_ADDR` | hayır | `:8080` | |
| `DATABASE_URL` | evet | `postgres://serverhelm:…@localhost:5432/serverhelm` | |
| `POSTGRES_PASSWORD` | evet | - | Compose için |
| `PUBLIC_BASE_URL` | evet | `https://<alan-adı>` | Davet ve sıfırlama bağlantıları |
| `JWT_SECRET` | evet | en az 32 bayt rastgele | |
| `TOKEN_PEPPER` | evet | en az 32 bayt rastgele | Değişirse açık kodlar geçersiz olur |
| `SMTP_HOST`, `SMTP_PORT` | evet | `localhost`, `1025` | Geliştirmede Mailpit |
| `SMTP_USERNAME`, `SMTP_PASSWORD` | hayır | - | |
| `SMTP_FROM` | evet | `ServerHelm <no-reply@…>` | |
| `PUSH_MODE` | hayır | `log` | `log` \| `fcm` |
| `FCM_CREDENTIALS_FILE` | `fcm` ise | `/run/secrets/fcm.json` | Firebase servis hesabı |
| `ANDROID_PACKAGE` | hayır | `com.serverhelm.app` | `assetlinks.json` için |
| `ANDROID_CERT_SHA256` | yayında | - | İmza parmak izi (virgülle çoklu) |
| `TRUST_CF_HEADERS` | hayır | `false` | Yalnızca tünel arkasında `true` |
| `TUNNEL_TOKEN` | yayında | - | Cloudflare Tunnel |
| `OFFLINE_AFTER`, `COMMAND_TTL`, `COMMAND_EXEC_TIMEOUT`, `ACCESS_TOKEN_TTL`, `REFRESH_TOKEN_TTL` | hayır | [03](03-mimari.md#varsayılan-değerler) | Go süre biçimi: `90s` |

`production` modunda zorunlu değişken eksikse veya `JWT_SECRET`/`TOKEN_PEPPER` 32 bayttan kısaysa backend açılmaz.

**Ajan** (`/etc/serverhelm/agent.env`): `SERVERHELM_URL` (zorunlu), `STATE_DIR` (`/var/lib/serverhelm`), `DISK_PATH` (`/`), `DOCKER_HOST` (`unix:///var/run/docker.sock`). `http://` adresi yalnızca `localhost` için kabul edilir.

**Mobil:** `--dart-define=API_BASE_URL=…` ve App Link alan adı için `mobile/android/local.properties` içinde `serverhelm.linkHost=…`.

## Yerel geliştirme
```powershell
docker compose -f deploy/docker-compose.dev.yml up -d   # postgres + mailpit
cd backend
go run ./cmd/server migrate up
go run ./cmd/server seed                                 # örnek kullanıcı ve sunucu
go run ./cmd/server serve                                # http://localhost:8080
```
- Gelen e-postalar: Mailpit arayüzü `http://localhost:8025`.
- Örnek veri aşağıdadır; ortak parola `backend/internal/seed` içinde sabittir ve yalnızca geliştirmede geçerlidir.
- Emülatörden backend adresi `http://10.0.2.2:8080`. HTTP yalnızca debug derlemede açıktır.
- Ajan olmadan çalışmak için: [simülatör](#simülatör).

### Simülatör
```powershell
cd agent
go run ./cmd/agent-sim --url http://localhost:8080
```
Gerçek sunucu ve Docker olmadan ajan gibi davranır; Windows'ta da çalışır. Kod gösterip eşleşir, sahte metrik ve servis gönderir, komutlara yanıt verir. Başlatma ve durdurma 2 sn, yeniden başlatma 4 sn sürer; servis durumu değişir ve liste yeniden gönderilir. Anahtar iptal edilirse yeni kod gösterir.

| Seçenek | Anlamı |
|---|---|
| `--url` | Backend adresi. Varsayılan `http://localhost:8080` |
| `--cpu 95` | CPU'yu bu yüzdede sabit tutar (0-100); eşik uyarısını denemek için. Verilmezse bütün metrikler varsayılan uyarı eşiklerinin altında dalgalanır |
| `--fail-rate 0.3` | Komutların bu oranı `failed` döner (0-1; `1` hepsi) ve servis değişmez |
| `--offline-after 2m` | Bağlandıktan bu süre sonra çevrimdışı olur: istek göndermeyi keser ve kapanır. Yeniden başlatılınca aynı anahtarla bağlanır |
| `--state-dir` | Anahtarın klasörü. Varsayılan Windows'ta `%AppData%\serverhelm`, Linux'ta `~/.config/serverhelm` |

- **Servisi dışarıdan durmuş göstermek** (`service_down` uyarısı): simülatörün terminaline `stop minecraft` yazıp Enter'a bas. Backend bunu komut olmadan, yalnızca servis listesinden öğrenir; gerçek sunucudaki `docker stop minecraft` ile aynıdır. `start minecraft` geri başlatır.
- Anahtar, `--state-dir` klasörünün içindeki `agent-sim` klasöründe durur. Gerçek ajanın klasörü verilse bile onun anahtarı okunmaz ve değiştirilmez. `STATE_DIR` ve `agent.env` kullanılmaz. İki sunucu için iki simülatör, ayrı `--state-dir` ile çalıştırılır.
- Servis durumları bellektedir; simülatör yeniden başlayınca [örnek verideki](#örnek-veri) hâline döner.

### Örnek veri
`seed`, simülatörün varsayılanları ve `mobile/assets/fake/` **aynı adları** kullanır.

| Kullanıcı | Ad | Rol |
|---|---|---|
| `sahip@serverhelm.test` | Mustafa Yıldız | sahip |
| `yonetici@serverhelm.test` | Levent Yıldız | yönetici |
| `operator@serverhelm.test` | Emre Tiryaki | operatör |
| `izleyici@serverhelm.test` | Akif Güneş | izleyici |

- **Sunucu:** "Ev Sunucusu" ("Salondaki mini PC"), `pending`; simülatör veya gerçek ajanla eşleştirilir. Varsayılan 6 uyarı kuralı vardır.
- **Servisler** (`external_ref` = ad): `minecraft` (`game_server`, `itzg/minecraft-server`, 2 GB), `jellyfin` (`container`, `jellyfin/jellyfin`, limitsiz), `nextcloud` (`container`, `nextcloud`, 1 GB). `seed` hepsini `stopped` yazar; simülatör `minecraft` ve `jellyfin`'i çalışır bildirir.
- **Operatör izinleri:** `minecraft` başlat + durdur + log · `jellyfin` durdur · `nextcloud` yok.
- `assets/fake/` ek olarak uyarı sunucusu "Atölye Mini PC" (`warning`) ve çevrimdışı "Atölye NAS" (`offline`) içerir; böylece her durum görülebilir.

### Backend beklemeden mobil geliştirme
`--dart-define=USE_FAKE_API=true` ile repository'ler `mobile/assets/fake/` altındaki örnek JSON'ları kullanır. Örnekler [11](11-api-sozlesmesi.md) ile birebir aynı biçimdedir.

## Dış hesaplar
Bu hesapları **proje sahibi** açar; agent'lar hesap açmaz ve anahtar üretmez.

### Firebase (ücretsiz)
1. Firebase'de proje oluştur, `com.serverhelm.app` paketiyle Android uygulaması ekle.
2. `google-services.json` → `mobile/android/app/` (repoya **girmez**).
3. Servis hesabı anahtarı üret → `deploy/secrets/fcm.json` (repoya **girmez**), `PUSH_MODE=fcm`.

`google-services.json` yoksa uygulama yine derlenir; push devre dışı kalır (CI ve agent'lar böyle çalışır).

### E-posta (ücretsiz katman)
SMTP destekleyen herhangi bir sağlayıcı kullanılabilir (ör. Resend, Brevo); güncel ücretsiz kotayı sağlayıcının sayfasından kontrol et. Gönderici olarak kök alan adı değil **alt alan adı** doğrulanır, böylece mevcut e-posta kayıtlarına dokunulmaz. Hesap açılana kadar yayında da Mailpit kullanılabilir.

### Cloudflare Tunnel (ücretsiz)
1. Zero Trust panelinde tünel oluştur, anahtarı `.env.production` içine `TUNNEL_TOKEN` olarak yaz.
2. Public hostname: `<alan-adı>` → `http://backend:8080`. Mevcut alan adının **tek düzeyli** yeni bir alt alan adı seçilir (`uygulama.alan.tld`); ücretsiz sertifika daha derin adları kapsamaz.
3. Yalnızca **yeni** DNS kaydı eklenir; mevcut kayıtlar ve bölge geneli güvenlik ayarları değiştirilmez.
4. Bölgede bot koruması açıksa ajan ve mobil istekleri JSON yerine HTML doğrulama sayfası alabilir. Bu durumda yalnızca bu alt alan adı için istisna tanımlanır.

## Yayın
```powershell
docker compose --env-file .env.production -f deploy/docker-compose.yml up -d --build
```
- Backend açılışta bekleyen migration'ları uygular.
- Backend portu ana makinede yalnızca `127.0.0.1:8081`'e açılır (yerel sağlık denetimi için; 8080 geliştirmede kullanılır). PostgreSQL hiç açılmaz. Geliştirme compose'unun portları da yalnızca `127.0.0.1`'dedir.
- `seed` yayında çalıştırılmaz; komut `APP_ENV=production` iken hata verir.
- Bilgisayarın uyku modu kapatılır; Docker Desktop oturum açılışında başlar.
- **Yedek:** `docker compose --env-file .env.production -f deploy/docker-compose.yml exec -T postgres pg_dump -U serverhelm -Fc serverhelm > yedek.dump`. PowerShell 5.1 yönlendirmesi ikili dosyayı bozduğu için bu komut Git Bash'te çalıştırılır.

**Yayın kontrolü**
- [ ] `TRUST_CF_HEADERS=true` (aksi hâlde hız sınırında herkes tek IP sayılır)
- [ ] Yayın veritabanında örnek kullanıcı yok
- [ ] `https://<alan-adı>/healthz` 200
- [ ] `https://<alan-adı>/.well-known/assetlinks.json` doğru parmak izini veriyor
- [ ] Davet linki telefonda uygulamayı açıyor
- [ ] Ajan tünel üzerinden 10 dk kopmadan poll ediyor
- [ ] Gerçek telefona push geliyor
- [ ] Doğrulama e-postası gerçek kutuya ulaşıyor

## Ajan kurulumu (izlenen sunucu)
```bash
sudo ./install.sh --url https://<alan-adı>
sudo serverhelm-agent pair
sudo systemctl status serverhelm-agent
```
**WSL2'de geliştirme**
- systemd: `/etc/wsl.conf` içine `[boot]` altında `systemd=true`.
- Windows'ta çalışan yerel backend'e erişim: `%UserProfile%\.wslconfig` içine `[wsl2]` altında `networkingMode=mirrored`. Varsayılan ağ modunda Ubuntu içindeki `localhost` Windows'u göstermez.
- İki ayar da `wsl --shutdown` sonrası geçerli olur. Yerel ajan `--url http://localhost:8080` ile kurulur.

Yönetilecek konteynere etiket eklenir:
```yaml
services:
  minecraft:
    image: itzg/minecraft-server
    labels:
      serverhelm.enable: "true"
      serverhelm.kind: "game_server"
```
Etiket, konteyner yeniden oluşturulunca geçerli olur (`docker compose up -d`).

## Android derlemesi
`flutter build apk --release --dart-define=API_BASE_URL=https://<alan-adı>`. İmza anahtarı ve `key.properties` repoya girmez. App Link'in çalışması için bu anahtarın SHA-256 parmak izi `ANDROID_CERT_SHA256`'da olmalıdır.
