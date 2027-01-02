# 14 - İzlenebilirlik

Gereksinim → modül → uç → tablo → ekran → iş paketi. [İş paketleri](isler/README.md) bu tablodan bölünür; her paket ilgili FR kimliğini yazar. Testler modül belgesinin "Testler" bölümündedir.

| FR | Modül | Uçlar | Tablolar | Ekran | Paket |
|---|---|---|---|---|---|
| FR-01 | hesap-ve-kimlik | `auth/register` | users, user_tokens | 2 | B-3, M-3 |
| FR-02 | hesap-ve-kimlik | `auth/login`, `refresh`, `logout` | refresh_tokens | 1, 17 | B-3, M-2, M-3, M-7 |
| FR-03 | hesap-ve-kimlik | `GET/PATCH me` | users | 17 | B-3, M-7 |
| FR-04 | uyarilar-ve-bildirimler | `me/notification-preferences` | notification_preferences | 17 | B-9, M-7 |
| FR-05 | hesap-ve-kimlik | `auth/verify-email`, `resend-verification`, `me/email` | user_tokens | 22, 23 | B-3, M-3 |
| FR-06 | hesap-ve-kimlik | `auth/forgot-password`, `reset-password` | user_tokens, refresh_tokens | 18-21 | B-3, B-6, M-3 |
| FR-07 | hesap-ve-kimlik | `me/password` | users, refresh_tokens | 17 | B-3, M-7 |
| FR-08 | hesap-ve-kimlik | - | - | 27 | M-15 |
| FR-09 | hesap-ve-kimlik | - | - | 2, 17, 28, 29, 30 | M-15 |
| FR-90 | hesap-ve-kimlik | `POST me/delete` | users, refresh_tokens, user_tokens, device_tokens, notifications, notification_preferences, server_members, invite_links, audit_logs | 17, 22 | B-13, M-16 |
| FR-10 | cihaz-eslestirme | `POST servers`, `pair/start` | servers, agents | 5 | B-4, B-5, A-1, M-4 |
| FR-11 | cihaz-eslestirme | `servers/{id}/pair`, `pair/status` | agents | 5 | B-5, A-1, M-4 |
| FR-12 | cihaz-eslestirme | `heartbeat` | servers, server_status_events | 3, 4, 6 | B-5, A-1, M-4 |
| FR-13 | cihaz-eslestirme | `DELETE servers/{id}` | servers | 6 | B-4, M-4 |
| FR-14 | cihaz-eslestirme | `PATCH servers/{id}` | servers | 6 | B-4, M-4 |
| FR-15 | cihaz-eslestirme | `agent/revoke`, `servers/{id}/pair` | agents | 5, 6 | B-5, A-1, M-4 |
| FR-20 | telemetri | `agent/v1/metrics` | metric_samples | - | B-8, A-2 |
| FR-21 | telemetri | `servers/{id}/metrics` | metric_samples, metric_rollups | 3, 6, 7 | B-8, M-5, M-13 |
| FR-22 | telemetri | - (arka plan işi) | metric_rollups | - | B-8 |
| FR-23 | raporlar | `servers/{id}/reports` | server_status_events, commands, alerts, audit_logs | 15 | B-10, M-8 |
| FR-24 | telemetri | `agent/v1/metrics` | metric_samples | - | A-2, B-8 |
| FR-25 | telemetri | `agent/v1/heartbeat`, `servers`, `servers/{id}` | servers, metric_samples | 3, 6 | B-15, A-10, M-20 |
| FR-30 | telemetri | `PUT agent/v1/services`, `servers/{id}/services` | services, service_events | 3, 8 | B-7, A-3, M-5, M-13 |
| FR-31 | komut-kuyrugu | `services/{id}/commands` | commands | 3, 9 | B-7, A-4, M-5, M-13 |
| FR-32 | komut-kuyrugu | `commands/poll`, `ack`, `result`, `GET commands/{id}` | commands, command_results | 3, 6, 9 | B-7, A-4, M-5, M-13 |
| FR-33 | komut-kuyrugu | `services/{id}/commands` | commands | 9 | B-7, A-4 |
| FR-34 | komut-kuyrugu | `services/{id}/logs` | commands, command_results | 9 | B-7, A-4, M-5 |
| FR-36 | komut-kuyrugu | `servers/{id}/commands` | commands | 3, 9 | B-7, M-5, M-13 |
| FR-37 | komut-kuyrugu | `services/{id}/commands`, `services/{id}/logs`, `GET commands/{id}` | commands, command_results | 26 | M-10 |
| FR-38 | telemetri | `PUT agent/v1/services`, `servers/{id}/services`, `services/{id}/commands` | services.group_name | 8 | B-11, A-8, M-11 |
| FR-39 | [20](20-terminal.md) | `servers/{id}/terminal`, `terminal/{session_id}/stream` | agents, member_permissions, audit_logs | 6, 13, 31 | B-14, A-9, M-17 |
| FR-40 | rol-yonetimi | `members`, `members/{user_id}/permissions` | server_members, member_permissions | 12, 13 | B-6, M-6, B-12, M-12 |
| FR-41 | rol-yonetimi | `members/{user_id}/permissions` | member_permissions, service_permissions | 13 | B-6, M-6, B-12, M-12 |
| FR-42 | rol-yonetimi | `POST invites` | invite_links | 14 | B-6, M-6 |
| FR-43 | 06 | tüm uçlar | member_permissions, service_permissions | - | B-4, B-12 |
| FR-44 | rol-yonetimi | `PUT members/{user_id}/permissions` | member_permissions, service_permissions, audit_logs | 13 | B-6, M-6, B-12, M-12 |
| FR-45 | rol-yonetimi | `GET/DELETE invites` | invite_links | 14 | B-6, M-6 |
| FR-46 | rol-yonetimi | `invites/preview`, `invites/accept`, `/davet/{kod}` | invite_links, server_members | 25 | B-6, M-6 |
| FR-47 | rol-yonetimi | `DELETE members` | server_members, invite_links | 12 | B-6, M-6 |
| FR-50 | uyarilar-ve-bildirimler | `alert-rules` | alert_rules | 10 | B-4 (varsayılanlar), B-9, M-7 |
| FR-51 | uyarilar-ve-bildirimler | `POST devices`, FCM | alerts, notifications, device_tokens | - | B-9, M-7 |
| FR-52 | uyarilar-ve-bildirimler | `alerts/{id}/ack`, `resolve` | alerts | 11, 24 | B-9, M-7 |
| FR-53 | uyarilar-ve-bildirimler | `notifications` | notifications | 11 | B-9, M-7 |
| FR-54 | uyarilar-ve-bildirimler | - (motor kuralı) | services, commands | - | B-7, B-9 |
| FR-55 | uyarilar-ve-bildirimler | `GET alerts/{id}` | alerts | 24 | B-9, M-7 |
| FR-56 | - ([12](12-kurulum-ve-yayin.md#yeni-sürüm-bildirimi)) | FCM konusu `app-updates` | - | 3 | M-14 |
| FR-57 | - ([12](12-kurulum-ve-yayin.md#yeni-sürüm-bildirimi)) | GitHub `releases/latest` | - | 3, 17 | M-14 |
| FR-58 | uyarilar-ve-bildirimler, komut-kuyrugu | `GET servers`, `servers/{id}/services`, `GET alerts`, `services/{id}/commands`, `GET commands/{id}` | - | widget'lar | M-18 |
| FR-59 | - (yalnızca telefonda) | - | - | 3, 4, 17, 31 - 35 | M-21 |
| FR-60 | denetim-kaydi | tüm değiştirici uçlar | audit_logs | 16 | B-4 ve sonrası |
| FR-61 | denetim-kaydi | `servers/{id}/audit-logs` | audit_logs | 16 | B-10, M-8 |
| FR-62 | denetim-kaydi | `services/{id}/commands`, `logs` | audit_logs | 16 | B-7, M-8 |
| FR-63 | denetim-kaydi | - (arka plan işi) | audit_logs | - | B-13 |
| FR-80 | - | `servers`, `services`, `audit-logs` sorguları | - | 4, 8, 16 | B-4, B-7, B-10, M-4, M-5, M-8 |

V2: FR-35, FR-70, FR-71 (iş paketi yoktur).

## E-1 sonucu (2026-12-26)
Gerçek backend, WSL2'de gerçek ajan ve Android emülatörüyle denendi.

| FR | Sonuç |
|---|---|
| FR-01 - FR-07, FR-10, FR-12 - FR-15 | çalışıyor |
| FR-11 | çalışıyor (kod elle); emülatörde QR okutma denenemedi, [E-1 açık kalanlar](isler/E-1-acik-kalanlar.md) |
| FR-20, FR-21, FR-23, FR-24, FR-30 - FR-34, FR-36 | çalışıyor |
| FR-22 | birim/entegrasyon testi ve `7d` yanıtı; saatlik özetin uzun süreli davranışı izlenmedi |
| FR-40 - FR-47 | çalışıyor; davet bağlantısının uygulamayı açması [açık](isler/E-1-acik-kalanlar.md) |
| FR-50, FR-52 - FR-55 | çalışıyor |
| FR-51 | uyarı ve gönderim kaydı çalışıyor (`PUSH_MODE=log`); gerçek FCM [açık](isler/E-1-acik-kalanlar.md) |
| FR-60 - FR-62, FR-80 | çalışıyor |

## Fonksiyonel olmayan gereksinimler
| NFR | Uygulayan | Doğrulama |
|---|---|---|
| NFR-01 | B-5 (uyandırma), B-7, A-4 | B-7 testi, E-1'de ölçüm |
| NFR-02 | A-3, B-7, B-9 | E-1'de ölçüm |
| NFR-03 | A-1 (`http` yalnızca localhost), M-2 (debug), E-2 | E-2 yayın kontrolü |
| NFR-04 | B-2, B-3, B-5, B-6, A-1, T-2 (gitleaks) | log testleri, CI |
| NFR-05 | M-1 (`State/Feedback`), M-3 - M-8 | widget testleri |
| NFR-06 | T-1 (minSdk), M-1, M-9 (tema seçimi), M-3 - M-8 | widget testleri, ekran görüntüleri |
| NFR-07 | M-1, M-9 | widget testi |
| NFR-08 | B-2, B-5 | - (tasarım sınırı) |
| NFR-09 | B-2, B-3, M-1 - M-8; metinler [18](18-metinler.md) | metin testleri |
