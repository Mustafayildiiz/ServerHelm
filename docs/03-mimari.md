# 03 - Teknik Mimari

## Bileşenler
```
[Flutter mobil] ⇄ HTTPS/JSON ⇄ [Cloudflare Tunnel] ⇄ [Go backend] ⇄ [PostgreSQL]
                                      ⇑                   ↓
[Go ajan @ izlenen sunucu] ═ HTTPS (yalnızca dışarı) ═╝   FCM push · SMTP e-posta
        ↓
 Docker Engine (yerel soket)
```
| Bileşen | Sorumluluk |
|---|---|
| Mobil | Arayüz, oturum, QR tarama, push alma. İş kuralı ve yetki kararı **vermez** |
| Backend | Kimlik, yetki, komut kuyruğu, telemetri, uyarı motoru, push, e-posta, denetim |
| Ajan | Metrik toplama, paylaşılan konteynerleri bildirme, izinli komutları yürütme |
| PostgreSQL | Tek doğruluk kaynağı |

## Temel kararlar
1. **Ajan yalnızca dışarı bağlanır.** Backend ajandan veri çekemez; log da `logs_tail` komutu olarak kuyruktan istenir.
2. **HTTP long-polling** kullanılır. WebSocket yalnızca [terminal](20-terminal.md) akışındadır.
3. **Ajan keyfi shell çalıştırmaz.** Yalnızca `start`, `stop`, `restart`, `logs_tail`; yalnızca o anda paylaşılan (etiketli veya `add` ile eklenmiş) konteynerde. Terminal, sunucuda ayrıca açılan ayrı bir programdır ([20](20-terminal.md)).
4. **Yetki kararı yalnızca backend'dedir.** Mobilde buton gizlemek yalnızca kullanım kolaylığıdır.
5. Zamanlar **UTC** saklanır; ajan zamanı (`ts`) ile alınma zamanı (`received_at`) ayrıdır.
6. **Backend tek örnektir.** Bu yüzden rate limit ve long-poll uyandırması bellekte tutulur; Redis veya mesaj kuyruğu yoktur.
7. **API sözleşmesi sabittir** ([11](11-api-sozlesmesi.md)). Backend, ajan ve mobil buna göre paralel geliştirilir.

Kararların gerekçesi: [13 - Karar Kaydı](13-karar-kaydi.md).

## Depo yapısı
```
AGENTS.md  CLAUDE.md  README.md  .env.example  .gitignore  .gitleaks.toml
backend/                 Go modülü
  cmd/server/            giriş noktası; alt komutlar: serve, migrate, seed
  internal/config/       ortam değişkenleri
  internal/handler/      HTTP: çözümle, service çağır, yanıtla
  internal/service/      iş kuralı + yetki
  internal/repository/   sqlc çıktısı + transaction yardımcıları
  internal/authz/        Authorizer
  internal/worker/       arka plan işleri
  internal/mail/         SMTP + şablonlar
  internal/push/         FCM
  internal/web/          /davet, /sifirla, assetlinks.json
  migrations/  queries/  sqlc.yaml
agent/                   Go modülü (backend'den bağımsız)
  cmd/agent/             serverhelm-agent
  cmd/agent-sim/         ajan simülatörü
  internal/{api,pair,metrics,docker,command,buffer}/
mobile/                  Flutter uygulaması
deploy/
  docker-compose.yml     postgres + backend + cloudflared (proje adı: serverhelm)
  docker-compose.dev.yml postgres + mailpit (proje adı: serverhelm-dev)
  agent/                 install.sh, serverhelm-agent.service
docs/  design-system/  .github/workflows/
```
`backend` ve `agent` kod paylaşmaz; ortak nokta yalnızca API sözleşmesidir.

## Backend katmanları
`handler → service → repository → db`
- Handler'da iş kuralı ve rol kontrolü yoktur.
- Kaynak erişen her service metodu önce `Authorizer` çağırır ([06](06-kimlik-ve-yetki.md)).
- Bir isteğin veri değişikliği ile denetim kaydı **aynı transaction** içinde yazılır.

## Arka plan işleri
Hepsi backend süreci içinde çalışır.

| İş | Aralık | Görev |
|---|---|---|
| Offline tespiti | 10 sn | Son heartbeat 90 sn'den eskiyse sunucuyu `offline` yapar, `server_status_events` yazar |
| Komut süresi | 10 sn | Süresi dolan komutları `timeout` yapar |
| Uyarı motoru | 10 sn | Kuralları değerlendirir, uyarı açar/çözer |
| Push gönderici | sürekli | `notifications.push_status = pending` satırlarını gönderir |
| Saatlik özet | 5 dk | Son 3 saatin `metric_rollups` satırlarını yeniden hesaplar (upsert) |
| Temizlik | 1 saat | [04 - Saklama süreleri](04-veritabani.md#saklama-süreleri) |

Backend yeniden başlayınca offline tespiti ve uyarı motoru **90 sn bekler**; böylece backend kapalıyken gelmeyen heartbeat'ler toplu sahte uyarı üretmez.

## Komut durum makinesi
```
queued ──► sent ──► acked ──► succeeded
  │         │  └──► rejected   └─► failed
  └► timeout └► timeout        └─► timeout
```
| Durum | Anlamı |
|---|---|
| `queued` | Yetki kontrolünden geçti, ajanı bekliyor |
| `sent` | Ajan `commands/poll` ile teslim aldı |
| `acked` | Ajan yürütmeye başladığını bildirdi |
| `succeeded` / `failed` | Ajan sonucu bildirdi |
| `rejected` | Ajan yürütmedi: izinsiz eylem, konteyner yok, etiket kaldırılmış, Docker'a ulaşılamıyor veya süre geçmiş |
| `timeout` | `queued`/`sent` iken `expires_at` doldu **veya** `acked` sonrası 120 sn içinde sonuç gelmedi |

`succeeded`, `failed`, `rejected`, `timeout` **son durumdur**; sonradan gelen sonuç 409 alır. Teslim edilen komut yeniden gönderilmez (en fazla bir kez teslim). Ayrıntı: [Komut Kuyruğu](moduller/komut-kuyrugu.md).

## Varsayılan değerler
Parantez içindeki ortam değişkeniyle değiştirilir; değişkeni olmayanlar sabittir.

| Ayar | Değer |
|---|---|
| Heartbeat aralığı | 30 sn |
| Offline eşiği (`OFFLINE_AFTER`) | 90 sn |
| Metrik aralığı | 30 sn |
| Tam servis senkronu | 60 sn ve her Docker olayında |
| Long-poll beklemesi | 25 sn |
| Komut geçerliliği (`COMMAND_TTL`) | 5 dk |
| Komut yürütme sınırı (`COMMAND_EXEC_TIMEOUT`) | 120 sn |
| Access token (`ACCESS_TOKEN_TTL`) | 15 dk |
| Refresh token (`REFRESH_TOKEN_TTL`) | 30 gün |
| Eşleştirme kodu | 10 dk |
| E-posta doğrulama kodu | 15 dk, en fazla 5 deneme |
| Parola sıfırlama bağlantısı | 30 dk |
| Yeniden gönderme beklemesi | 60 sn |
| Davet | 7 gün (seçenek: 1, 7, 30 gün) |

## Barındırma
Backend, PostgreSQL ve `cloudflared` sürekli açık duran bir Linux laptopta Docker Compose ile çalışır (K-75); dışarıya **Cloudflare Tunnel** ile HTTPS olarak açılır. Yönlendiricide port açılmaz, PostgreSQL dışarı açılmaz. Adımlar: [12](12-kurulum-ve-yayin.md).

**Bilinen sınır:** Laptop kapalıyken veya interneti yokken sistem çalışmaz. Ajan ile backend aynı makinedeyse o makinenin çökmesi bildirilemez. Compose dosyası değişmeden bir VPS'e taşınabilir.

## Ajan dağıtımı
Tek Go binary + **systemd** servisi (Linux; geliştirmede WSL2). Konteyner olarak dağıtılmaz. Kurulum betiği binary'yi kopyalar, `serverhelm` sistem kullanıcısını oluşturup `docker` grubuna ekler ve unit dosyasını yazar. Anahtar `/var/lib/serverhelm/agent.token` içinde `0600` izniyle durur.

> `docker` grubu üyeliği pratikte root yetkisine denktir. Koruma, ajanın yalnızca sabit eylem listesini ve sunucu sahibinin paylaştığı konteynerleri kabul etmesinden gelir; bu yüzden ajan kodunda `exec` yasaktır. `serverhelm-terminal` ayrı bir programdır ve `docker` grubuna eklenmez; seçilen kullanıcının kendi yetkileriyle çalışır.
