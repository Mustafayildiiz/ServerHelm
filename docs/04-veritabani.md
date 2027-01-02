# 04 - Veritabanı Tasarımı

**29 tablo.** Aksi yazılmadıkça: kimlik `id uuid PK DEFAULT gen_random_uuid()`, zamanlar `timestamptz` (UTC), `created_at NOT NULL DEFAULT now()`, sütunlar `NOT NULL`. `?` = NULL olabilir. Enum'lar `text` + `CHECK` ile tutulur.

| Grup | Tablolar |
|---|---|
| Kimlik | `users`, `refresh_tokens`, `user_tokens` |
| Yetki | `roles`, `permissions`, `role_permissions`, `server_members`, `member_permissions`, `service_permissions`, `invite_links` |
| Altyapı | `servers`, `server_status_events`, `agents`, `services`, `service_events` |
| Telemetri | `metric_samples`, `metric_rollups` |
| Uyarı | `alert_rules`, `alerts`, `notifications`, `notification_preferences`, `device_tokens` |
| İşlem | `commands`, `command_results` |
| Sistem | `audit_logs` |
| V2 (yalnızca tablo) | `schedules`, `backups`, `backup_runs`, `ai_requests` |

## Kimlik
**users**: id · email UNIQUE (küçük harfe çevrilmiş, `CHECK (email = lower(email))`) · password_hash · display_name (1-80) · status (`active|disabled`) · email_verified_at? · created_at · last_login_at?

**refresh_tokens**: id · user_id FK→users · family_id uuid · token_hash UNIQUE · device_label? · expires_at · revoked_at? · created_at
- Aynı girişten türeyen token'lar aynı `family_id`'yi taşır. İptal edilmiş token tekrar gelirse aile komple iptal edilir.
- İndeks: `(user_id)`, `(family_id)`

**user_tokens**: id · user_id FK→users · purpose (`email_verify|password_reset`) · token_hash · attempts int DEFAULT 0 · expires_at · used_at? · created_at
- Yeni token üretilince aynı amaçlı kullanılmamış eskiler `used_at` ile geçersiz kılınır.
- İndeks: `(user_id, purpose)`, `(token_hash)`

## Yetki
**roles**: id (sabit UUID, aşağıda) · name UNIQUE (`owner|admin|operator|viewer`) · description
**permissions**: id · code UNIQUE · description
**role_permissions**: role_id FK · permission_id FK · PK(role_id, permission_id)
- Yalnızca **ön ayarın içeriğidir**; sahip dışındaki üyenin yetkisi buradan okunmaz.

Rol kimlikleri seed'de sabittir: `owner` = `00000000-0000-0000-0000-000000000001`, `admin` = `…0002`, `operator` = `…0003`, `viewer` = `…0004`. İzin kodları ve matris: [06](06-kimlik-ve-yetki.md#rol--izin-matrisi).

**server_members**: id · server_id FK→servers · user_id FK→users · role_id FK→roles · invited_by? FK→users · created_at · UNIQUE(server_id, user_id)
- Tek sahip: `UNIQUE (server_id) WHERE role_id = '00000000-0000-0000-0000-000000000001'`

**member_permissions**: server_member_id FK→server_members · permission_id FK→permissions · PK(server_member_id, permission_id)
- Üyenin sunucu genelindeki yetkileri. `service.start`, `service.stop`, `service.restart` ve `logs.read` için satır "**tüm servisler**" demektir; sonradan eklenen servisler de dahildir.
- Yalnızca [ayarlanabilir kodlar](06-kimlik-ve-yetki.md#yetki-kodları) yazılır. Sahibin satırı yoktur.

**service_permissions**: id · server_member_id FK→server_members · service_id FK→services · can_start · can_stop · can_restart · can_logs (hepsi boolean DEFAULT false) · UNIQUE(server_member_id, service_id)
- "Seçilen servisler" kapsamıdır ve her üyede geçerlidir. Bir yetki `member_permissions`'ta varsa bütün servislerdeki bayrağı `false`'tur; dört bayrağı da `false` olan satır tutulmaz.

**invite_links**: id · server_id FK→servers · role_id FK→roles · code_hash UNIQUE · expires_at · max_uses int (1-50) · used_count int DEFAULT 0 · created_by FK→users · revoked_at? · created_at · `CHECK (used_count <= max_uses)`

## Altyapı
**servers**: id · name (1-60) · description? (en çok 200) · owner_id FK→users (yalnızca bilgi; yetki `server_members`'tan okunur) · status (`pending|online|offline`) · last_seen_at? · booted_at? · os_info? · system_info? jsonb · created_at
- `system_info`: heartbeat'teki son [`HostSystem`](11-api-sozlesmesi.md#ajan-apisi--agentv1) değeri. Her heartbeat'te bütünüyle değişir, geçmişi tutulmaz; heartbeat bu alanı taşımıyorsa (eski ajan) NULL olur.

**server_status_events**: id · server_id FK→servers · status (`online|offline`) · occurred_at
- Çalışma süresi raporunun kaynağıdır; yalnızca durum **değişince** yazılır. `offline` için `occurred_at` = son heartbeat zamanı.
- İndeks: `(server_id, occurred_at)`

**agents**: id · server_id? FK→servers (onaya kadar NULL) · token_hash? UNIQUE · pairing_code_hash? · pairing_secret_hash · pairing_expires_at · paired_at? · version? · last_heartbeat_at? · revoked_at? · created_at · terminal_token_hash? UNIQUE (SHA-256) · terminal_enabled_at? · terminal_last_seen_at?
- `terminal_*`: [terminal programının](20-terminal.md) anahtarı ve son `poll` zamanı. Açık oturum bellekte, geçmişi denetim kaydındadır; tablosu yoktur.
- `UNIQUE (server_id) WHERE revoked_at IS NULL`
- `UNIQUE (pairing_code_hash) WHERE pairing_code_hash IS NOT NULL`; kod kullanılınca NULL yapılır.

**services**: id · server_id FK→servers · external_ref (**konteyner adı**) · name · kind (`container|game_server`) · image · mem_limit_bytes? bigint · group_name? · status (`running|stopped|restarting|unhealthy|missing`) · stop_expected boolean DEFAULT false · last_seen_at · created_at · UNIQUE(server_id, external_ref)
- `group_name` konteynerin Compose proje adıdır (yoksa NULL); yalnızca mobilde gruplamak içindir, yetkiye etkisi yoktur.
- `external_ref` konteyner kimliği değil adıdır; konteyner yeniden oluşturulunca izinler korunur.
- `stop_expected`: servis uygulamadan bilerek durduruldu ([Uyarılar](moduller/uyarilar-ve-bildirimler.md)).

**service_events**: id · service_id FK→services · from_status? · to_status · occurred_at
- İndeks: `(service_id, occurred_at DESC)`

## Telemetri
**metric_samples**: server_id FK→servers · ts (ajan zamanı) · received_at · cpu_pct real · mem_pct real · disk_pct real · temp_c? real · net_rx_bps bigint · net_tx_bps bigint · **PK(server_id, ts)**
- Partition yoktur: 7 günlük saklamada sunucu başına yaklaşık 20.000 satır tutulur.

**metric_rollups** (saatlik): server_id FK→servers · bucket_start · sample_count int · cpu_avg · cpu_max · mem_avg · mem_max · disk_max · temp_max? · **PK(server_id, bucket_start)**

## Uyarı
**alert_rules**: id · server_id FK→servers · service_id? FK→services (yalnızca `service_down`; NULL = tüm servisler) · metric (`cpu|mem|disk|temp|agent_offline|service_down`) · operator? (`gt|lt`) · threshold? real · duration_s int · severity (`warning|critical`) · enabled · created_by? FK→users · created_at
- `CHECK`: `cpu|mem|disk|temp` için operator ve threshold dolu; diğerlerinde NULL.

**alerts**: id · rule_id? FK→alert_rules · server_id FK→servers · service_id? FK→services · metric · severity · threshold? · value? · title · status (`open|acknowledged|resolved`) · opened_at · acknowledged_by? FK→users · acknowledged_at? · resolved_by? FK→users (NULL = sistem) · resolved_at? · condition_cleared_at?
- Tekilleştirme: `UNIQUE NULLS NOT DISTINCT (rule_id, service_id) WHERE condition_cleared_at IS NULL AND rule_id IS NOT NULL`
- İndeks: `(server_id, status, opened_at DESC)`

**notifications**: id · user_id FK→users · alert_id? FK→alerts · title · body · read_at? · push_status (`pending|sent|failed|skipped`) · push_attempts int DEFAULT 0 · created_at
- İndeks: `(user_id, created_at DESC)`, `(created_at) WHERE push_status = 'pending'`

**notification_preferences**: id · user_id FK→users · server_id? FK→servers (NULL = genel) · push_enabled · alert_kinds text[] · quiet_start? time · quiet_end? time · timezone DEFAULT `'Europe/Istanbul'` · `UNIQUE NULLS NOT DISTINCT (user_id, server_id)`
- `quiet_start` ve `quiet_end` ya ikisi dolu ya ikisi boştur.

**device_tokens**: id · user_id FK→users · fcm_token UNIQUE · platform (`android`) · last_used_at · created_at

## İşlem
**commands**: id · server_id FK→servers · service_id FK→services · requested_by FK→users · action (`start|stop|restart|logs_tail`) · args jsonb DEFAULT `'{}'` · status (`queued|sent|acked|succeeded|failed|rejected|timeout`) · idempotency_key uuid · created_at · sent_at? · acked_at? · finished_at? · expires_at
- `UNIQUE (requested_by, idempotency_key)`
- Servis başına tek etkin yaşam döngüsü komutu: `UNIQUE (service_id) WHERE status IN ('queued','sent','acked') AND action <> 'logs_tail'`
- İndeks: `(server_id, status, created_at)`, `(service_id, created_at DESC)`

**command_results**: id · command_id FK→commands UNIQUE · success · message? · output? text (yalnızca `logs_tail`, en çok 64 KB) · finished_at

## Sistem
**audit_logs**: id · actor_user_id? FK→users · server_id? FK→servers · action · result (`success|denied|failed`) · target_type? · target_id? uuid · ip? inet · metadata jsonb DEFAULT `'{}'` · created_at
- İndeks: `(server_id, created_at DESC)`, `(server_id, actor_user_id, created_at DESC)`
- Eylem kodları: [Denetim Kaydı](moduller/denetim-kaydi.md)

## V2 tabloları
**schedules**: id · server_id FK · service_id FK · action · cron_expr · enabled · created_by FK→users · next_run_at?
**backups**: id · server_id FK · name · source_path · target · retention_days
**backup_runs**: id · backup_id FK · status · started_at · finished_at? · size_bytes? · message?
**ai_requests**: id · user_id FK · server_id FK · purpose · prompt_redacted · response_text? · model · tokens_in · tokens_out · latency_ms · created_at

## Silme kuralları
| Silinen | Sonuç |
|---|---|
| `servers` | CASCADE: `agents`, `services`, `server_members`, `invite_links`, `server_status_events`, `metric_*`, `alert_rules`, `alerts`, `commands`, `notification_preferences` (o sunucuya ait), V2 tabloları. **SET NULL:** `audit_logs.server_id` (ad `metadata`'da kalır) |
| `services` | CASCADE: `service_events`, `service_permissions`, `commands`, `alert_rules`, `alerts`. Uygulama servis silmez; yalnızca sunucuyla birlikte silinir |
| `commands` | CASCADE: `command_results` |
| `server_members` | CASCADE: `member_permissions`, `service_permissions` |
| `alert_rules` | SET NULL: `alerts.rule_id` (geçmiş uyarı kalır) |
| `alerts` | SET NULL: `notifications.alert_id` |
| `users` | Satır silinmez (RESTRICT), [anonimleştirilir](#hesap-silme) |

### Hesap silme
Komut, uyarı ve denetim kayıtları kullanıcıya bağlıdır ve **başkalarının** sunucularının geçmişidir. Bu yüzden satır kalır, kişiyi tanıtan bilgi gider. Hepsi tek transaction'dadır; şema değişmez.

| Veri | Sonuç |
|---|---|
| `users` | `status = disabled` · `display_name` = `Silinmiş kullanıcı` · `email` = `{id}@deleted.invalid` · `password_hash` = rastgele bir değerin geçerli hash'i · `email_verified_at` ve `last_login_at` NULL |
| `refresh_tokens`, `user_tokens`, `device_tokens`, `notifications`, `notification_preferences` | Kullanıcının tüm satırları silinir |
| `server_members` | Silinir (yetkileri CASCADE ile) |
| `invite_links` | Oluşturduğu etkin davetler iptal edilir |
| `commands`, `alerts`, `alert_rules` | Kalır; kullanıcı "Silinmiş kullanıcı" görünür |
| `audit_logs`, kişinin yaptığı işlemler | Sunucusu duran kayıtlar `ip` NULL yapılarak kalır. `server_id`'si NULL olanlar (silinmiş sunucular, parola işlemleri) silinir |
| `audit_logs`, `metadata.member_name` | Hedefi bu kişi olan kayıtlarda (`target_type = 'member'`, `target_id`) `Silinmiş kullanıcı` olur. Eski `service_permission.updated` kayıtları üyenin kimliğini taşımaz; adı kişinin o anki adıyla aynı olanların hepsinde değiştirilir |

- Kişinin sahibi olduğu sunucu varsa silme yapılmaz ([06](06-kimlik-ve-yetki.md#hesap-silme)).
- Eski adres boşa çıkar; aynı adresle açılan yeni hesabın eskisiyle bağı yoktur.

## Bütünlük kuralları
1. Sahipliğin tek kaynağı `server_members`'tır. Sunucu, `owner` üyeliği ve varsayılan uyarı kuralları **aynı transaction**'da oluşturulur.
2. Üye eklenirken ön ayarının içeriği `member_permissions`'a **kopyalanır**. Yetki kaydı `role_id`, `member_permissions` ve `service_permissions`'ı aynı transaction'da değiştirir.
3. Davet kabulünde satır kilitlenir (`SELECT … FOR UPDATE`); `used_count` artışı ve üyelik aynı transaction'dadır.
4. Hash yöntemi: 32 bayt rastgele token'lar **SHA-256**; kısa kodlar (doğrulama, eşleştirme, davet) `TOKEN_PEPPER` ile **HMAC-SHA256**; parola **argon2id**.

## Saklama süreleri
| Veri | Süre |
|---|---|
| `metric_samples` | 7 gün |
| `metric_rollups`, `server_status_events` | 1 yıl (her sunucunun en yeni durum olayı korunur) |
| `command_results.output` | 24 saat sonra NULL yapılır (loglarda sır olabilir) |
| `user_tokens`, süresi dolmuş `refresh_tokens` | Bitişten 7 gün sonra silinir |
| Eşleşmemiş `agents` satırı (`server_id` NULL) | `pairing_expires_at`'ten 1 saat sonra silinir |
| `notifications` | 90 gün |
| `audit_logs.ip` | 90 gün sonra NULL yapılır; hesap silinince hemen |
| `audit_logs` | 1 yıl. `account.deleted` kayıtları süresizdir: silmenin kanıtıdır, ad, e-posta ve IP içermez |
| `commands`, `alerts` | Süresiz (sunucu silinince silinir) |

## Migration kuralları
- golang-migrate; her sürümün `up` ve `down` dosyası vardır. Ad: `YYYYMMDDHHMMSS_aciklama` (paralel çalışmada numara çakışmasın diye).
- Birleşmiş migration değiştirilmez; yeni migration eklenir.
- **Yetki geçişi (B-12), sıra önemlidir:**
  1. Operatör olmayan üyelerin `service_permissions` satırları silinir; bugüne kadar etkisizdiler, yeni kuralla etkin olurlardı.
  2. Her üyenin **eski** rol içeriğindeki ayarlanabilir kodlar `member_permissions`'a kopyalanır.
  3. Ancak bundan sonra operatör ön ayarına `service.start`, `service.stop`, `service.restart` ve `logs.read` eklenir. Ters sırada bütün operatörler her servise yetki kazanırdı.
  4. Etkin operatör davetleri iptal edilir; "servis izni olmadan başlar" sözüyle oluşturulmuşlardı.
- Roller, izinler ve matris migration ile yüklenir. Örnek kullanıcılar yalnızca `go run ./cmd/server seed` ile eklenir ve bu komut `APP_ENV=production` iken çalışmaz.
- `NULLS NOT DISTINCT` PostgreSQL 15+ ister; imaj sürümü buna göre seçilir.
