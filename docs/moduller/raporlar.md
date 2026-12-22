# Modül: Raporlar

**Amaç:** Sunucunun 7, 30 veya 90 günlük özetini vermek.
**Gereksinim:** FR-23 · **Kaynak tablolar:** `server_status_events`, `commands`, `alerts`, `audit_logs` (yeni tablo yok) · **Ekran:** 15

## Hesap
Dönem: `to = şimdi`, `from = to - days`. Gün sınırları `Europe/Istanbul` saatine göredir.

| Alan | Hesap |
|---|---|
| `offline_seconds` | Dönem içinde `offline` geçen toplam süre. Dönem başındaki durum, `from`'dan önceki son olaydan alınır |
| `uptime_pct` | `100 × (ölçülen süre − offline_seconds) / ölçülen süre`, 1 ondalık. Ölçülen süre, sunucunun **ilk** `online` olayından başlar. Hiç olay yoksa `null` |
| `commands.total` | Dönemde oluşturulan başlat/durdur/yeniden başlat komutları (`logs_tail` hariç) |
| `commands.succeeded` / `failed` | `succeeded` / (`failed`, `rejected`, `timeout`) |
| `commands.denied` | `command.denied` denetim kayıtları (`logs_tail` hariç); `total`'a dahil **değildir** |
| `alerts.opened` / `resolved` | Dönemde açılan uyarılar / bunlardan çözülmüş olanlar |
| `daily_commands` | Her gün için komut sayısı; komutsuz günler 0 ile döner |

**Bilinen sınır:** Backend kapalıyken durum olayı yazılamaz; bu süre son bilinen durumla sayılır.

## Testler
Dönem başında çevrimdışı olan sunucu · döneme yayılan tek kesinti · yeni eklenmiş sunucu · hiç eşleşmemiş sunucu (`null`) · gün sınırı saat dilimi · operatöre 403.
