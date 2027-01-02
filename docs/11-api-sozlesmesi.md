# 11 - API Sözleşmesi

Backend, ajan ve mobil **bu dosyaya göre** paralel geliştirilir. Değişiklik gerekiyorsa önce bu dosya ayrı bir PR ile değişir.

## Genel kurallar
- Kullanıcı API'si `/api/v1`, ajan API'si `/agent/v1`. Gövde JSON, alanlar `snake_case`.
- Kimlik: `Authorization: Bearer <token>`.
- Zaman: RFC 3339, UTC (`2026-01-31T14:32:00Z`). Kimlik: UUID. Yüzde: 0-100 sayı.
- Bilinmeyen değer `null` döner; alan atlanmaz. Boş liste `[]`.
- İstek gövdesi en çok 1 MB. Bilinmeyen alan yok sayılır.
- Gövdesiz başarı: 204.

### Hata biçimi
```json
{
  "error": {
    "code": "validation_failed",
    "message": "Bazı alanlar geçersiz.",
    "fields": { "password": "Parola en az 10 karakter olmalı." }
  },
  "request_id": "0f8c…"
}
```
`message` kullanıcıya gösterilebilir Türkçe metindir (her kodun metni: [18](18-metinler.md#api-hata-mesajları)); `fields` yalnızca 422'de bulunur. Mobil karar verirken `code` alanına bakar.

| HTTP | `code` değerleri |
|---|---|
| 400 | `bad_request` (bozuk JSON, geçersiz UUID) |
| 401 | `unauthorized`, `token_expired`, `invalid_credentials`, `refresh_invalid`, `account_disabled`, `agent_revoked` |
| 403 | `forbidden`, `email_not_verified`, `role_ceiling`, `permission_ceiling` |
| 404 | `not_found`, `pairing_code_invalid`, `invite_not_found` |
| 409 | `email_taken`, `email_already_verified`, `server_already_paired`, `already_member`, `owner_protected`, `not_operator`, `command_in_progress`, `service_missing`, `idempotency_conflict`, `command_finished`, `alert_already_resolved`, `terminal_disabled`, `terminal_offline`, `terminal_limit`, `owned_servers_exist` |
| 410 | `code_expired`, `reset_link_invalid`, `invite_expired`, `invite_revoked`, `invite_exhausted` |
| 422 | `validation_failed`, `code_incorrect` |
| 429 | `rate_limited` (+ `Retry-After` başlığı, saniye) |
| 500 | `internal` |

**Mobilin 401 davranışı:** yalnızca `token_expired` yenileme başlatır. `unauthorized`, `refresh_invalid` ve `account_disabled` yerel oturumu kapatıp girişe döner. `invalid_credentials` oturumu etkilemez; formda gösterilir.

### Sayfalama
`?limit=` (varsayılan 50, en çok 100) ve `?cursor=`. Yanıt: `{ "items": [...], "next_cursor": "…" | null }`. Sıra: yeniden eskiye. Sayfalama yalnızca **(S)** işaretli uçlarda vardır; diğer listeler `{ "items": [...] }` döner.

---

## Nesneler

### User
```json
{ "id": "uuid", "email": "a@b.c", "display_name": "Mustafa", "email_verified": true, "created_at": "…" }
```

### Server
```json
{
  "id": "uuid", "name": "Ev Sunucusu", "description": "Salondaki mini PC",
  "status": "online", "health": "ok",
  "last_seen_at": "…", "booted_at": "…", "os_info": "Ubuntu 24.04", "agent_version": "0.1.0", "agent_paired": true,
  "my_role": "owner", "capabilities": ["server.view", "server.manage"], "assignable_roles": ["admin", "operator", "viewer"],
  "open_alert_count": 0, "service_count": 6, "member_count": 4,
  "latest_metrics": { "ts": "…", "cpu_pct": 34.0, "mem_pct": 61.2, "disk_pct": 72.0, "temp_c": 54.0 },
  "created_at": "…"
}
```
- `status`: `pending | online | offline`
- `health`: `pending` (eşleşmemiş veya eşleşen ajanın ilk heartbeat'i gelmemiş) · `offline` · `warning` (çevrimiçi ve çözülmemiş uyarı var) · `ok`
- `agent_paired`: sunucunun anahtarını almış, iptal edilmemiş bir ajanı var. `health = pending` iken `true` ise eşleştirme tamamdır, ajanın ilk heartbeat'i beklenir; `POST /servers/{id}/pair` 409 `server_already_paired` verir. `false` ise sunucu eşleştirilebilir.
- `my_role`: kullanıcının ön ayarı; yalnızca etiket içindir, yetki kararı `capabilities`'tedir.
- `capabilities`: kullanıcının bu sunucunun **genelindeki** yetkileri. Yalnızca seçilen servislerde geçerli yetkiler burada değil, `Service.capabilities` içindedir.
- `assignable_roles`: isteği yapanın [yetki verme sınırına](06-kimlik-ve-yetki.md#yetki-verme-sınırı) göre seçebileceği ön ayarlar; `member.manage` yoksa `[]`. Davet ekranı rol çiplerini buradan çizer.
- `open_alert_count`: `open` + `acknowledged` uyarılar. `service_count`: `missing` olanlar hariç.
- `latest_metrics`: son bilinen örnek; sunucu çevrimdışıyken de döner, hiç örnek yoksa `null`.
- "12 gün çalışıyor" metni `booted_at`'ten hesaplanır.
- Yukarıdaki alanlara ek olarak `system`: `ServerSystem`; hiçbir değeri yoksa `null`. B-15'ten önceki backend bu alanı göndermez, mobil bunu `null` sayar.
- `terminal`: `disabled` (sunucuda açılmamış) · `offline` (program bağlı değil) · `ready`. `terminal.open` yetkisi olmayana `null`.

**ServerSystem**
```json
{
  "ping_ms": 42,
  "power": { "on_battery": false, "battery_pct": 100, "battery_health_pct": 73 },
  "mem_used_bytes": 4509715661, "mem_total_bytes": 14495514624,
  "disk_used_bytes": 24696061952, "disk_total_bytes": 500363689984,
  "net_rx_bps": 9600000, "net_tx_bps": 2400000,
  "reboot_required": false
}
```
- Son bilinen değerlerdir; sunucu çevrimdışıyken de döner. Her alan tek başına `null` olabilir: okunamadı veya ajan eski.
- `power`: pili olmayan makinede `null`. `battery_health_pct` ayrıca `null` olabilir.
- `net_*`: son örnekten, **bit/sn** (`Sample` ile aynı). Diğerleri son heartbeat'ten.

### Service
```json
{
  "id": "uuid", "server_id": "uuid", "name": "minecraft", "kind": "game_server",
  "image": "itzg/minecraft-server", "mem_limit_bytes": 2147483648, "group_name": "oyun",
  "status": "running", "last_seen_at": "…",
  "capabilities": ["service.start", "service.stop", "logs.read"],
  "active_command": { "id": "uuid", "action": "restart", "status": "acked" }
}
```
- `status`: `running | stopped | restarting | unhealthy | missing`
- `group_name`: Compose proje adı veya `null`. Toplu işlem için ayrı uç yoktur; mobil her servise ayrı komut gönderir.
- `capabilities`: `service.start`, `service.stop`, `service.restart`, `logs.read` alt kümesi. Yalnızca **yetkiyi** gösterir; mobil bunu durumla birleştirir (durmuş serviste yalnızca Başlat, çalışanda Durdur ve Yeniden başlat; tam tablo: [17](17-ekran-ayrintilari.md#9-servis-detayı)).
- `active_command`: bitmemiş başlat/durdur/yeniden başlat komutu veya `null`.

### Command
```json
{
  "id": "uuid", "server_id": "uuid", "service_id": "uuid", "service_name": "minecraft",
  "action": "start", "args": {}, "status": "succeeded",
  "requested_by": { "id": "uuid", "display_name": "Emre" },
  "created_at": "…", "sent_at": "…", "acked_at": "…", "finished_at": "…", "expires_at": "…",
  "result": { "success": true, "message": null, "output": null }
}
```
`result`, sonuç yoksa `null`. `output` yalnızca `logs_tail` komutunda ve bakan kişinin o serviste **o anda** `logs.read` izni varsa doludur; 24 saat sonra silinir.

### Member
```json
{ "user_id": "uuid", "display_name": "Emre Tiryaki", "email": "…", "role": "operator", "customized": true, "permitted_service_count": 2, "can_edit": true, "joined_at": "…" }
```
- `role`: üyenin ön ayarı. `customized`: yetkileri ön ayarın içeriğinden farklı; sahipte `false`.
- `can_edit`: isteği yapan, yetki verme sınırına göre bu üyeyi düzenleyebilir ve çıkarabilir mi.
- `permitted_service_count`: üyenin en az bir servis yetkisi olan servis sayısı. Eski uygulama sürümü içindir.

### PermissionGrant
```json
{ "code": "service.stop", "scope": "services", "service_ids": ["uuid"] }
```
- `scope`: `none` (kapalı) · `services` (yalnızca `service_ids`) · `all` (tüm servisler, sonradan eklenenler dahil). `services` yalnızca `service.start`, `service.stop`, `service.restart` ve `logs.read` için geçerlidir; diğer kodlarda `all` açık demektir.
- `service_ids`: `scope = services` değilse `[]`.

### MemberPermissions
```json
{
  "member": { "user_id": "uuid", "display_name": "Emre Tiryaki", "email": "…", "role": "operator", "customized": true, "permitted_service_count": 2, "can_edit": true, "joined_at": "…" },
  "grants": [ { "code": "service.start", "scope": "all", "service_ids": [] } ],
  "grantable": [ { "code": "service.start", "scope": "services", "service_ids": ["uuid"] } ],
  "presets": [ { "role": "operator", "assignable": true, "permissions": ["service.start", "alert.ack"] } ],
  "services": [ { "id": "uuid", "name": "minecraft" } ]
}
```
- `member`: [Member](#member). `grants`: üyenin yetkileri. `grantable`: **isteği yapanın** bu üyeye verebileceği en geniş yetkiler. İkisi de [ayarlanabilir on kodu](06-kimlik-ve-yetki.md#yetki-kodları) her zaman aynı sırayla içerir: `service.start`, `service.stop`, `service.restart`, `logs.read`, `alert.ack`, `alert.manage`, `command.history`, `report.view`, `audit.read`, `member.manage`. `can_edit = false` ise `grantable`'ın hepsi `none`'dır.
- `presets`: `admin`, `operator`, `viewer`. `permissions`: ön ayarın açtığı kodlar (kapsamı `all`), listede olmayan kapalıdır. `assignable`: isteği yapan bu ön ayarı seçebilir mi.
- `services`: sunucudaki tüm servisler, ada göre sıralı.
- Ek olarak `terminal`: `{ "allowed": false, "can_change": true }`, üyenin `terminal.open` yetkisi. `can_change` yalnızca sahipte `true`'dur. `grants` ve `grantable` içinde yer almaz: eski uygulama sürümleri bilmedikleri kodu okuyamaz ve geri gönderemez.
- Mobil kilitli satırları yalnızca `grantable` ve `presets`'ten çizer, kendisi kural hesaplamaz.

### ServicePermission
```json
{ "service_id": "uuid", "service_name": "minecraft", "can_start": true, "can_stop": true, "can_restart": false, "can_logs": true }
```
Eski uygulama sürümü içindir ([uçlar](#üye-ve-davet-uçları)).

### Invite
```json
{ "id": "uuid", "role": "operator", "expires_at": "…", "max_uses": 3, "used_count": 1, "created_by": { "id": "uuid", "display_name": "…" }, "created_at": "…" }
```

### AlertRule
```json
{ "id": "uuid", "server_id": "uuid", "service_id": null, "metric": "cpu", "operator": "gt", "threshold": 90, "duration_s": 300, "severity": "warning", "enabled": true }
```

### Alert
```json
{
  "id": "uuid", "server_id": "uuid", "server_name": "Ev Sunucusu",
  "service_id": null, "service_name": null, "rule_id": "uuid",
  "metric": "cpu", "severity": "warning", "threshold": 90, "value": 92,
  "title": "CPU %92", "status": "open", "opened_at": "…",
  "acknowledged_by": null, "acknowledged_at": null, "resolved_by": null, "resolved_at": null,
  "can_ack": true
}
```
`acknowledged_by` / `resolved_by`: `{id, display_name}` veya `null`. `resolved` durumda `resolved_by = null` ise sistem çözmüştür.

### Notification
```json
{ "id": "uuid", "alert_id": "uuid", "title": "…", "body": "…", "read_at": null, "created_at": "…" }
```

### NotificationPreference
```json
{ "push_enabled": true, "alert_kinds": ["cpu","mem","disk","temp","agent_offline","service_down"], "quiet_start": "23:00", "quiet_end": "07:00", "timezone": "Europe/Istanbul" }
```

### AuditLog
```json
{
  "id": "uuid", "actor": { "id": "uuid", "display_name": "Emre" },
  "action": "command.denied", "result": "denied",
  "target_type": "service", "target_id": "uuid",
  "metadata": { "service_name": "jellyfin", "action": "stop" }, "created_at": "…"
}
```
`metadata` anahtarları: [Denetim Kaydı](moduller/denetim-kaydi.md#eylem-kodları). `actor = null` ise eylemi sistem veya ajan yapmıştır. `ip` yanıtta dönmez.

---

## Kimlik uçları (token gerektirmez)
| Uç | Gövde | Yanıt |
|---|---|---|
| `POST /auth/register` | `{display_name, email, password}` | 201 `AuthResponse` · 409 `email_taken` |
| `POST /auth/login` | `{email, password, device_label?}` | 200 `AuthResponse` · 401 `invalid_credentials` |
| `POST /auth/refresh` | `{refresh_token}` | 200 `AuthResponse` · 401 `refresh_invalid` |
| `POST /auth/logout` | `{refresh_token, fcm_token?}` | 204 (token geçersiz olsa da) |
| `POST /auth/forgot-password` | `{email}` | 202, her durumda |
| `POST /auth/reset-password` | `{token, password}` | 204; tüm oturumlar kapanır, cihaz token'ları silinir · 410 `reset_link_invalid` |

`AuthResponse` = `{ "access_token", "access_expires_in": 900, "refresh_token", "user": User }`

## Hesap uçları
**D** = e-postası doğrulanmamış kullanıcı da çağırabilir.

| Uç | Gövde | Yanıt |
|---|---|---|
| `POST /auth/verify-email` **D** | `{code}` | 200 `User` · 422 `code_incorrect` · 410 `code_expired` (süre veya 5 deneme) |
| `POST /auth/resend-verification` **D** | - | 202 · 409 `email_already_verified` · 429 |
| `GET /me` **D** | - | 200 `User` |
| `PATCH /me` | `{display_name}` | 200 `User` |
| `PATCH /me/email` **D** | `{email}` | 200 `User`, yeni kod gönderilir · 409 `email_already_verified` / `email_taken` |
| `POST /me/password` | `{current_password, new_password}` | 204; diğer oturumlar kapanır · 401 `invalid_credentials` |
| `POST /me/delete` **D** | `{password}` | 204; hesap [silinir](06-kimlik-ve-yetki.md#hesap-silme), tüm oturumlar ve cihaz token'ları gider · 401 `invalid_credentials` · 409 `owned_servers_exist` · 429 |
| `GET /me/notification-preferences` | - | 200 `{general: NotificationPreference, servers: [{server_id, server_name, ...NotificationPreference}]}` |
| `PUT /me/notification-preferences` | `NotificationPreference` | 200 (genel tercih) |
| `PUT /me/notification-preferences/servers/{server_id}` | `NotificationPreference` | 200 |
| `DELETE /me/notification-preferences/servers/{server_id}` | - | 204; genel tercihe döner |
| `POST /devices` | `{fcm_token, platform: "android"}` | 204; token başka kullanıcıdaysa bu kullanıcıya geçer |

## Sunucu uçları
| Uç | İzin | Gövde / sorgu | Yanıt |
|---|---|---|---|
| `GET /servers` | üyelik | `q` (ad), `health` | 200 `{items: Server[]}` |
| `POST /servers` | doğrulanmış kullanıcı | `{name, description?}` | 201 `Server` (`pending`) |
| `GET /servers/{id}` | `server.view` | - | 200 `Server` |
| `PATCH /servers/{id}` | `server.manage` | `{name?, description?}` | 200 `Server` |
| `DELETE /servers/{id}` | `server.manage` | - | 204 |
| `POST /servers/{id}/pair` | `server.manage` | `{code}` | 200 `Server` · 404 `pairing_code_invalid` · 409 `server_already_paired` |
| `POST /servers/{id}/agent/revoke` | `server.manage` | - | 200 `Server` (`pending`) |
| `POST /servers/{id}/terminal` | `terminal.open` | `{password}` | 201 `{session_id, expires_at}` · 401 `invalid_credentials` · 409 `terminal_disabled`, `terminal_offline`, `terminal_limit` · 429 |
| `GET /terminal/{session_id}/stream` | oturumu açan | WebSocket | 101 · 404 `not_found` (başkasının veya bitmiş oturum) |
| `GET /servers/{id}/metrics` | `server.view` | `range=1h\|24h\|7d` | 200 `Metrics` |
| `GET /servers/{id}/reports` | `report.view` | `days=7\|30\|90` | 200 `Report` |

`pairing_code_invalid`; yanlış, süresi dolmuş ve kullanılmış kodda aynıdır.

**Metrics**
```json
{ "range": "24h", "bucket_seconds": 300,
  "points": [ { "ts": "…", "cpu_avg": 30, "cpu_max": 92, "mem_avg": 60, "mem_max": 64, "disk_max": 72, "temp_max": 54 } ] }
```
| `range` | Kaynak | Aralık |
|---|---|---|
| `1h` | ham | 30 sn |
| `24h` | ham | 300 sn |
| `7d` | `metric_rollups` + içinde bulunulan saatin ham verisi | 3600 sn |

Verisi olmayan aralık döndürülmez; mobil, iki nokta arası `bucket_seconds × 2`'den uzunsa çizgiyi keser.

**Report**
```json
{
  "days": 30, "from": "…", "to": "…",
  "uptime_pct": 99.8, "offline_seconds": 4320,
  "commands": { "total": 42, "succeeded": 38, "failed": 1, "denied": 3 },
  "alerts": { "opened": 7, "resolved": 6 },
  "daily_commands": [ { "date": "2026-01-31", "count": 4 } ]
}
```
Hesap: [Raporlar](moduller/raporlar.md).

## Servis ve komut uçları
| Uç | İzin | Gövde / sorgu | Yanıt |
|---|---|---|---|
| `GET /servers/{id}/services` | `service.view` | `q` (ad), `status`, `kind` | 200 `{items: Service[]}` |
| `GET /services/{id}` | `service.view` | - | 200 `Service` |
| `POST /services/{id}/commands` | `service.<action>` | `{action: start\|stop\|restart, idempotency_key}` | 202 `Command` · 409 `command_in_progress` / `service_missing` |
| `POST /services/{id}/logs` | `logs.read` | `{lines?: 1-500 (vars. 200), idempotency_key}` | 202 `Command` |
| `GET /commands/{id}` | hâlâ üye **ve** (komutu veren veya `command.history`) | - | 200 `Command` · aksi 404 |
| `GET /servers/{id}/commands` **(S)** | `server.view` | `service_id`, `status` (virgülle çoklu), `from`, `to` | `command.history` yoksa yalnızca kendi komutları |

- `idempotency_key`: mobilin her dokunuşta ürettiği UUID; yeniden denemede aynısı gönderilir. Aynı anahtar + aynı gövde → 200 ve mevcut komut. Aynı anahtar + farklı gövde → 409 `idempotency_conflict`.
- Mobil, komut son duruma gelene kadar `GET /commands/{id}`'yi 2 sn'de bir sorar.
- Ajan çevrimdışıyken de 202 döner; mobil "5 dakika içinde bağlanmazsa iptal olur" uyarısını gösterir.

## Üye ve davet uçları
| Uç | İzin | Gövde | Yanıt |
|---|---|---|---|
| `GET /servers/{id}/members` | `member.manage` | - | 200 `{items: Member[]}` |
| `GET /servers/{id}/members/{user_id}/permissions` | `member.manage` | - | 200 `MemberPermissions` · 409 `owner_protected` |
| `PUT /servers/{id}/members/{user_id}/permissions` | `member.manage` | `{role, grants: PermissionGrant[], terminal?: bool}` | 200 `MemberPermissions`, tüm küme değişir · 403 `role_ceiling`, `permission_ceiling` · 409 `owner_protected` |
| `PATCH /servers/{id}/members/{user_id}` | `member.manage` | `{role}` | 200 `Member`; yetkiler yeni ön ayarın içeriği olur, rol aynıysa hiçbir şey değişmez · 403 `role_ceiling` · 409 `owner_protected` |
| `DELETE /servers/{id}/members/{user_id}` | `member.manage` | - | 204 · 403 `role_ceiling` · 409 `owner_protected` |
| `GET /servers/{id}/members/{user_id}/service-permissions` (eski) | `member.manage` | - | 200 `{items: ServicePermission[]}`, sunucudaki **tüm** servisler; "tüm servisler" kapsamı her serviste `true` görünür |
| `PUT /servers/{id}/members/{user_id}/service-permissions` (eski) | `member.manage` | `{items: [{service_id, can_start, can_stop, can_restart, can_logs}]}` | 200; dört servis yetkisinin kapsamı `services` olur ve tüm küme değişir, listede olmayan servis izinsiz kalır; diğer yetkiler aynı kalır · 403 `role_ceiling`, `permission_ceiling` · 409 `not_operator` |
| `GET /servers/{id}/invites` | `member.manage` | - | 200 `{items: Invite[]}`, yalnızca kullanılabilir davetler |
| `POST /servers/{id}/invites` | `member.manage` | `{role, expires_in_days: 1\|7\|30, max_uses: 1-50}` | 201 `Invite` + `code`, `url` (yalnızca bu yanıtta) · 403 `role_ceiling` |
| `DELETE /servers/{id}/invites/{invite_id}` | `member.manage` | - | 204 |
| `POST /invites/preview` | doğrulanmış kullanıcı | `{code}` | 200 `{server_name, role, invited_by, expires_at, already_member}` |
| `POST /invites/accept` | doğrulanmış kullanıcı | `{code}` | 200 `Server` · 409 `already_member` |

**Yetki kaydı (`PUT …/permissions`):**
- `terminal` yoksa `terminal.open` değişmez; ön ayar değişince veya `member.manage` kapanınca kapanır. `member.manage` yokken `true` → 422 `validation_failed`; sahip olmayan açarsa 403 `permission_ceiling`.
- `grants`'ta olmayan kod `none` sayılır. `scope = services` ve boş `service_ids` de `none`'dır.
- 422 `validation_failed` (`fields.grants`): bilinmeyen veya ayarlanamayan kod, yinelenen kod, servis yetkisi olmayan kodda `services`, bu sunucuda olmayan servis. `role` yalnızca `admin`, `operator`, `viewer` olabilir.
- `role_ceiling`: bu üye üzerinde işlem yapılamaz veya bu ön ayar seçilemez. `permission_ceiling`: `grants` isteği yapanın `grantable`'ını aşıyor.
- `role` değişmeden de yetki kaydedilebilir; bu, ön ayar seçmek sayılmaz ve `assignable` aranmaz. Hiçbir şey değişmiyorsa 200 döner, denetim kaydı yazılmaz.

**Eski uçlar**, kurulu eski uygulama sürümü çalışmaya devam etsin diye durur. M-12'yi içeren sürüm yayına çıktıktan sonra `service-permissions` uçları, `ServicePermission`, `permitted_service_count` ve `not_operator` ayrı bir PR ile kaldırılır.

Davet hataları: 404 `invite_not_found`; 410 `invite_expired`, `invite_revoked`, `invite_exhausted`. Kod gövdede taşınır, böylece erişim loguna düşmez. Kod biçimi `XXXX-XXXX-XXXX`; tire ve küçük harf kabul edilir.

## Uyarı ve bildirim uçları
| Uç | İzin | Gövde / sorgu | Yanıt |
|---|---|---|---|
| `GET /servers/{id}/alert-rules` | `alert.manage` | - | 200 `{items: AlertRule[]}` |
| `POST /servers/{id}/alert-rules` | `alert.manage` | `AlertRule` (`id`, `server_id` hariç) | 201 `AlertRule` |
| `PATCH /alert-rules/{id}` | `alert.manage` | `{threshold?, operator?, duration_s?, severity?, enabled?}` | 200 `AlertRule` |
| `DELETE /alert-rules/{id}` | `alert.manage` | - | 204; bağlı etkin uyarılar çözülür |
| `GET /alerts` **(S)** | üyelik | `status` (virgülle çoklu), `server_id` | üye olunan sunucuların uyarıları |
| `GET /alerts/{id}` | `server.view` | - | 200 `Alert` |
| `POST /alerts/{id}/ack` | `alert.ack` | - | 200 `Alert` · 409 `alert_already_resolved` |
| `POST /alerts/{id}/resolve` | `alert.ack` | - | 200 `Alert` · 409 `alert_already_resolved` |
| `GET /notifications` **(S)** | kendi | - | `{items, next_cursor, unread_count}` |
| `POST /notifications/{id}/read` | kendi | - | 204 |
| `POST /notifications/read-all` | kendi | - | 204 |

**FCM iletisi:** `notification: {title, body}` ([metin](18-metinler.md#bildirim-ve-uyarı-metinleri)), `data: {type: "alert", alert_id, server_id}`, `android.notification.channel_id: "alerts"`. Dokununca `/alerts/{alert_id}` açılır.

**Yeni sürüm iletisi:** backend göndermez; `release-apk` iş akışı `app-updates` konusuna gönderir ([12](12-kurulum-ve-yayin.md#yeni-sürüm-bildirimi)). `notification: {title, body}` ([metin](18-metinler.md#yeni-sürüm)), `data: {type: "app_update", version}`, `android.notification.channel_id: "updates"`. İletide adres **bulunmaz**; uygulama yalnızca kendi içindeki sabit indirme adresini açar.

## Denetim ucu
| Uç | İzin | Sorgu |
|---|---|---|
| `GET /servers/{id}/audit-logs` **(S)** | `audit.read` | `q` (kullanıcı adı veya hedef adı), `result`, `action`, `user_id`, `from`, `to` |

## Genel (kimliksiz) yollar
| Yol | Yanıt |
|---|---|
| `GET /healthz` | 200 `{"status":"ok"}`; veritabanına ulaşılamazsa 503 |
| `GET /.well-known/assetlinks.json` | Android App Links doğrulaması |
| `GET /davet/{kod}` | HTML: "Uygulamada aç" + elle girilecek kod ([metin](18-metinler.md#web-sayfaları)) |
| `GET /sifirla/{token}` | HTML: "Uygulamada aç", parola formu yok ([metin](18-metinler.md#web-sayfaları)). `Referrer-Policy: no-referrer` |

---

## Ajan API'si — `/agent/v1`
| Uç | Kimlik | Gövde | Yanıt |
|---|---|---|---|
| `POST /pair/start` | yok | `{version, os_info}` | 201 `{code: "K7F2-9QXM", pairing_secret, expires_at}` |
| `GET /pair/status` | `Bearer <pairing_secret>` | - | 25 sn'ye kadar bekler; aşağıya bakın |
| `POST /heartbeat` | ajan | `{version, os_info, booted_at, system?: HostSystem\|null}` | 200 `{server_time}` |
| `POST /metrics` | ajan | `{samples: Sample[]}` (en çok 120) | 200 `{accepted, dropped}` |
| `PUT /services` | ajan | `{services: AgentService[]}` (**tam liste**) | 204 |
| `GET /commands/poll` | ajan | - | 25 sn'ye kadar bekler; 200 `{commands: AgentCommand[]}` (boş olabilir) |
| `POST /commands/{id}/ack` | ajan | - | 204 · 409 `command_finished` |
| `POST /commands/{id}/result` | ajan | `{outcome: succeeded\|failed\|rejected, message?, output?}` | 204 · 409 `command_finished` |
| `POST /terminal/enable` | ajan | - | 201 `{terminal_token: "shtrm_…"}`; eski anahtar geçersiz olur |
| `POST /terminal/disable` | ajan | - | 204; açık oturumlar kapanır |
| `GET /terminal/poll` | terminal | - | 25 sn'ye kadar bekler; 200 `{sessions: [{id}]}` |
| `GET /terminal/{session_id}/stream` | terminal | WebSocket | 101 · 404 |

Terminal mesajları ve sınırları: [20](20-terminal.md#bağlantı).

**`pair/status` yanıtı**
```json
{ "status": "pending" }
{ "status": "approved", "agent_token": "shagt_…", "server_name": "Ev Sunucusu" }
{ "status": "expired" }
```
`agent_token` yalnızca **bir kez** döner. Sonraki istek 401 alır.

**HostSystem**: `{ping_ms|null, power: {on_battery, battery_pct, battery_health_pct|null}|null, mem_used_bytes|null, mem_total_bytes|null, disk_used_bytes|null, disk_total_bytes|null, reboot_required|null}`. Geçersiz değer heartbeat'i reddettirmez, yalnızca o alan `null` saklanır ([kurallar](moduller/telemetri.md#sistem-bilgisi)).

**Sample**: `{ts, cpu_pct, mem_pct, disk_pct, temp_c|null, net_rx_bps, net_tx_bps}`

**AgentService**: `{external_ref, name, kind, image, mem_limit_bytes|null, group_name?|null, status: running|stopped|restarting|unhealthy}`

**AgentCommand**: `{id, action: start|stop|restart|logs_tail, external_ref, args: {"lines": 200}, expires_at}`

- `shagt_` ile başlayan ama tanınmayan **veya** iptal edilmiş anahtar 401 `agent_revoked` alır (sunucusu silinen ajan da böyle anlar); başka biçimdeki token 401 `unauthorized`. `agent_revoked` alan ajan istek göndermeyi keser, yeniden eşleştirme gerektiğini yazar ve yeni anahtarı bekler; süreç kapanmaz.
- Ajan komutu yalnızca `ack` 204 dönerse yürütür. Zaten `acked` olan komuta aynı ajanın tekrar `ack` göndermesi de 204 döner (yanıtı kaybolan istek güvenle yinelenir).
- Ağ hatası ve 5xx'te ajan 1 sn'den başlayıp 60 sn'ye çıkan, rastgele sapmalı bekleme ile yeniden dener.
- Ajan yalnızca kendi sunucusuna ait komutu onaylayabilir; başka komut 404.
