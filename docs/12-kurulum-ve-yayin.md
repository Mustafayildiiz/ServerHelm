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
| `--battery 64` | Fişi çekilmiş, %64 şarjlı bir laptop gibi davranır; verilmezse pil yoktur |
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
- **Operatörün yetkileri** (özelleştirilmiş): `minecraft` başlat + durdur + log · `jellyfin` durdur · `nextcloud` yok · uyarı onayla ve çöz. Diğer üyeler ön ayarlarının içeriğiyle gelir.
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
- Bilgisayarın uyku modu kapatılır; Docker açılışta başlar.
- Ağ QUIC (UDP) bağlantısını engelliyorsa `.env.production` içine `TUNNEL_TRANSPORT_PROTOCOL=http2` yazılır.
- Sunucu internetini telefonun erişim noktasından alıyorsa bant **2,4 GHz** seçilir. 5 GHz'te telefon Türkiye'de sunucuya kapalı bir kanal (ör. 149) seçebilir; Linux 60 sn sonra bağlantıyı keser, 5 sn sonra yeniden bağlanır (günlükte `reason=3 locally_generated=1`, sitede `502` / `1033`).
- İmzalı APK: `mobile/android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`; repoya girmez) varsa sürüm derlemesi bu anahtarla, yoksa hata ayıklama anahtarıyla imzalanır.
- **Yedek:** `docker compose --env-file .env.production -f deploy/docker-compose.yml exec -T postgres pg_dump -U serverhelm -Fc serverhelm > yedek.dump`. PowerShell 5.1 yönlendirmesi ikili dosyayı bozduğu için bu komut Git Bash'te çalıştırılır.
- **Geri yükleme** (boş veritabanına): önce `... exec -T postgres createdb -U serverhelm geri`, sonra `... exec -T postgres pg_restore -U serverhelm -d geri < yedek.dump`.
- **Yedek ve silinen hesaplar:** eski yedek, sonradan silinmiş hesapları geri getirir. Geri yüklemeden önce o anki veritabanından kimlikleri alınır (`SELECT actor_user_id FROM audit_logs WHERE action = 'account.deleted'`), geri yüklemeden sonra her biri için backend'in `delete-account {kimlik}` komutu çalıştırılır. Elle alınan yedekler gereğinden uzun tutulmaz.

### Linux sunucuda yayın
Sunucuda Docker Engine ve Compose kurulu olmalıdır. İmaj geliştirme bilgisayarında derlenip taşınır; sunucu kaynak kodu derlemez.

```bash
# Geliştirme bilgisayarı (Git Bash, deponun kökü)
docker build -t serverhelm-backend backend
docker save serverhelm-backend | gzip > imaj.tar.gz
```

Sunucuya `imaj.tar.gz`, `.env.production`, `deploy/docker-compose.yml` ve `deploy/secrets/fcm.json` aynı klasör düzeniyle (`.env.production` kökte) kopyalanır:

```bash
gunzip -c imaj.tar.gz | sudo docker load
sudo docker compose --env-file .env.production -f deploy/docker-compose.yml up -d --no-build --wait
```

`.env.production` yalnızca `root` tarafından okunur (`0600`). Aynı makinedeki ajan `--url http://localhost:8081` ile kurulabilir.

### Otomatik güncelleme
`main`'e birleşen her backend değişikliği testlerden geçince `ghcr.io/<sahip>/serverhelm-backend` imajı olarak yayımlanır. Sunucu 5 dakikada bir bakar; yeni imaj varsa veritabanını `/opt/serverhelm/backups` altına yedekler ve backend'i yeniler; son 5 yedek tutulur. Yeni imaj sağlıklı açılmazsa öncekine döner ve o imajı bir daha denemez.

- GitHub'da paket bir kez **Public** yapılır (depo → Packages → paket → Package settings → Change visibility).
- Kurulum: deponun `deploy/` klasörü sunucuya kopyalanır, sonra `sudo bash deploy/install-updater.sh ghcr.io/<sahip>/serverhelm-backend:latest`.
- Günlük: `journalctl -u serverhelm-update`. Kapatma: `sudo systemctl disable --now serverhelm-update.timer`.
- Güncellenen yalnızca backend'dir; compose dosyası, ajan ve mobil uygulama ayrıca kurulur.
- Yeni migration içeren bir sürümden sonra eski imaj açılamaz; geri dönmek için güncellemeden önceki yedek geri yüklenir.
- İmaj adındaki sahip adı küçük harfle yazılır (Docker büyük harf kabul etmez).

### APK yayını
İmzalı APK her birleştirmede değil, birkaç iş bitince **elle** yayınlanır (K-111): `mobile/pubspec.yaml`'daki sürüm numarası yükseltilip birleştirilir, sonra `release-apk` iş akışı başlatılır (`gh workflow run release-apk` veya Actions → release-apk → Run workflow). APK GitHub release'e eklenir. Telefonda release sayfasından indirilir ya da depo adresi Obtainium'a eklenip güncellemeler oradan kurulur. APK herkese açıktır ve alan adını içerir (K-78).

Gizli değerler bir kez girilir (depo → Settings → Secrets and variables → Actions): `API_BASE_URL`, `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`, `GOOGLE_SERVICES_BASE64` (iki dosya base64 metni olarak). Biri eksikse iş akışı APK yayınlamadan geçer. Elle çalıştırma: `gh workflow run release-apk`.

- **Yapı numarası** iş akışının sıra numarasından üretilir; **sürüm numarası** `mobile/pubspec.yaml`'dadır (`1.1.0`). Elle derlenen APK'nın numarası daha küçüktür; yayınlanmış sürümün üstüne kurulmaz.

**Destek adresi:** `SUPPORT_EMAIL` gizli değeri derlemeye `--dart-define=SUPPORT_EMAIL=…` ile verilir ve uygulamada herkese görünür; kişisel adres yerine ayrı bir adres önerilir. Yasal metinler bu adresi içerdiği için M-15'ten sonra bu değer olmadan APK yayınlanmaz.

#### Yeni sürüm bildirimi
Kullanıcıya duyurulacak bir yayında `mobile/pubspec.yaml` ve `appVersion` birlikte yükseltilir (K-87). Release adı `ServerHelm {sürüm} ({yapı})` olur; etiket `app-{yapı}` ve dosya adı `ServerHelm.apk` değişmez.

1. İş akışı, yeni release'i oluşturmadan önce son release'in adındaki sürümü okur.
2. Release yayınlandıktan **sonra**, sürüm yükselmişse FCM'in `app-updates` konusuna [iletiyi](11-api-sozlesmesi.md#uyarı-ve-bildirim-uçları) gönderir. Eski biçimdeki adda sürüm yoktur; o yayında bildirim gitmez.
3. Gönderim başarısız olursa yayın geçerli kalır, iş akışı uyarı yazar. Gizli değer yoksa adım atlanır.

Uygulama tarafı:
- Oturum açık ve push varken `app-updates` konusuna abone olur. Çıkışta önce abonelik bitirilir, sonra cihaz token'ı silinir.
- Açılışta ve öne gelince, **en çok günde bir kez** `https://api.github.com/repos/Mustafayildiiz/ServerHelm/releases/latest` adresinden release adını okur; bildirim gelince hemen bakar. Sonuç cihazda saklanır. Hata olursa sessiz kalır.
- Yalnızca sürüm numarası karşılaştırılır, yapı numarası değil. Ad çözümlenemezse yeni sürüm yok sayılır.
- İndirme adresi sabittir: `https://github.com/Mustafayildiiz/ServerHelm/releases/latest/download/ServerHelm.apk`. Tarayıcıda açılır; uygulama APK'yı kendisi indirmez ve kurmaz.

**Proje sahibi bir kez yapar:** Google Cloud'da yalnızca "Firebase Cloud Messaging API Admin" rolü olan **ayrı** bir servis hesabı açıp JSON anahtarını `FCM_SENDER_JSON` adıyla GitHub gizli değerlerine ekler. Backend'in `fcm.json` anahtarı kullanılmaz; biri sızarsa diğeri etkilenmez.

- Bu özelliği içeren ilk sürüm elle kurulur; daha eski sürümler bildirim alamaz.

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
Gereken: systemd ile çalışan amd64 veya arm64 Linux. Docker zorunlu değildir; yoksa metrikler gönderilir, servisler görünmez.

**1. Derle (Windows, PowerShell).** Sunucunun işlemcisi `uname -m` ile görülür: `x86_64` → amd64, `aarch64` → arm64.
```powershell
cd agent
$env:CGO_ENABLED = "0"; $env:GOOS = "linux"
$env:GOARCH = "amd64"; go build -trimpath -ldflags "-s -w -X main.version=1.0.0" -o bin/serverhelm-agent-linux-amd64 ./cmd/agent
go build -trimpath -ldflags "-s -w -X main.version=1.0.0" -o bin/serverhelm-terminal-linux-amd64 ./cmd/terminal
$env:GOARCH = "arm64"; go build -trimpath -ldflags "-s -w -X main.version=1.0.0" -o bin/serverhelm-agent-linux-arm64 ./cmd/agent
go build -trimpath -ldflags "-s -w -X main.version=1.0.0" -o bin/serverhelm-terminal-linux-arm64 ./cmd/terminal
Remove-Item Env:CGO_ENABLED, Env:GOOS, Env:GOARCH
cd ..
```
**2. Kopyala.** Dört dosya sunucuda aynı klasörde durur; dosya adları değiştirilmez.
```powershell
scp deploy/agent/install.sh deploy/agent/serverhelm-agent.service agent/bin/serverhelm-agent-linux-amd64 agent/bin/serverhelm-terminal-linux-amd64 kullanici@sunucu:
```
**3. Kur ve eşleştir (sunucuda).**
```bash
sudo bash install.sh --url https://<alan-adı>
sudo serverhelm-agent pair
sudo systemctl status serverhelm-agent
```

| İş | Komut |
|---|---|
| Güncelleme | Yeni dosyaları kopyala, `sudo bash install.sh`. Anahtar ve `agent.env` korunur |
| Backend adresini değiştirme | `sudo bash install.sh --url <yeni adres>`. `agent.env` içinde yalnızca `SERVERHELM_URL` değişir. Yeni adres başka bir backend ise yeniden eşleştirilir |
| Başka ayar değiştirme | `/etc/serverhelm/agent.env` düzenlenir, `sudo systemctl restart serverhelm-agent` |
| `STATE_DIR` değiştirme | `agent.env` düzenlenir, `sudo bash install.sh`. Anahtar taşınmaz; yeniden eşleştirilir. Eski klasör ve içindeki anahtar elle silinir |
| Docker sonradan kuruldu | `sudo bash install.sh` (ajanı `docker` grubuna ekler) |
| Loglar | `sudo journalctl -u serverhelm-agent` |
| Kaldırma | `sudo bash install.sh --uninstall`, sonra mobilde ajan anahtarını iptal et |

- **Betiğin oluşturdukları:** `/usr/local/bin/serverhelm-agent` · `serverhelm` sistem kullanıcısı (varsa `docker` grubunda) · `/etc/serverhelm/agent.env` (`root:serverhelm`, `0640`) · `STATE_DIR` (`serverhelm`, `0700`) · `/etc/systemd/system/serverhelm-agent.service`. Servis açılışta başlar.
- **Kaldırma** bunların hepsini, anahtarla birlikte siler; `STATE_DIR` olarak yalnızca `agent.env` içindeki klasörü bilir. Betiğin oluşturmadığı dosyaları içeren klasör, `docker` grubu, `systemctl edit` ile eklenen ayarlar ve günlük (journal) kayıtları kalır.
- Betik önce bütün koşulları denetler (root, systemd, işlemci, `--url`, `STATE_DIR`); biri eksikse hiçbir şeyi değiştirmeden 1 ile, seçenek hatasında 2 ile çıkar. `STATE_DIR` boş veya ajana ait bir klasör olmalıdır.
- Durdurma ve yeniden başlatma, süren bir komut varsa onun bitmesini bekler (yaklaşık 65 sn; systemd sınırı 90 sn).
- Servis yalnızca `STATE_DIR`'e yazabilir. `/home` salt okunurdur, bu yüzden `DISK_PATH` orada olabilir; ancak `serverhelm` kullanıcısının giremediği bir klasörün **içi** ölçülemez.
- **Betiğin testi** (derlemeden sonra, Git Bash'te, deponun kökünde): `MSYS_NO_PATHCONV=1 docker run --rm -v "$(pwd -W):/repo:ro" ubuntu:24.04 bash /repo/deploy/agent/install_test.sh`

**Terminali açma (isteğe bağlı).** `install.sh` terminal programını kopyalar ama açmaz. Ne yaptığı ve riskleri: [20](20-terminal.md).
```bash
sudo serverhelm-agent terminal enable              # sudo'yu çalıştıran kullanıcıyla; başka biri için --user AD
serverhelm-agent terminal status
sudo serverhelm-agent terminal disable
```
- `enable`, seçilen kullanıcı `sudo`'yu parolasız kullanabiliyorsa veya `docker`, `lxd`, `incus-admin` gruplarından birindeyse uyarır ve onay ister. Onay sorulamayan yerde `--yes` gerekir.
- Açıkken `/etc/systemd/system/serverhelm-terminal.service` ve `/var/lib/serverhelm-terminal` oluşur; `disable` ve `--uninstall` ikisini de siler. Loglar: `sudo journalctl -u serverhelm-terminal` (yazılanlar loga girmez).
- Güncelleme açık terminali korur ve yeniden başlatır; o anki oturumlar kapanır, `tmux` içindeki işler sürer. Ajan yeniden eşleştirilirse terminal de yeniden açılır.
- `agent.env` içinde adres `SERVERHELM_URL=…` biçiminde olmalıdır; systemd, ajanın kabul ettiği `export SERVERHELM_URL=…` satırını okumaz.
- `/etc/passwd` içinde olmayan (LDAP gibi) kullanıcılar seçilemez.
- Sunucu olmadan denemek için simülatör: `go run ./cmd/agent-sim --terminal`; kabuk yerine yazılanı geri yazar.

**WSL2'de geliştirme**
- systemd: `/etc/wsl.conf` içine `[boot]` altında `systemd=true`.
- Windows'ta çalışan yerel backend'e erişim: `%UserProfile%\.wslconfig` içine `[wsl2]` altında `networkingMode=mirrored`. Varsayılan ağ modunda Ubuntu içindeki `localhost` Windows'u göstermez.
- İki ayar da `wsl --shutdown` sonrası geçerli olur. Yerel ajan `--url http://localhost:8080` ile kurulur.

Yönetilecek konteyner iki yoldan biriyle paylaşılır.

**Çalışan bir konteyner için tek komut** (yeniden oluşturmaz, kesinti yoktur):
```bash
sudo serverhelm-agent list              # konteyner adları ve durumları
sudo serverhelm-agent add jellyfin      # telefonda en geç 1 dakikada görünür
sudo serverhelm-agent remove jellyfin
```
Liste `/etc/serverhelm/services` dosyasındadır (satır başına bir konteyner adı).

**Compose etiketiyle** (görünen ad ve tür de verilebilir):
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
