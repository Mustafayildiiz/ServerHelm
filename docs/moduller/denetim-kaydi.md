# Modül: Denetim Kaydı

**Amaç:** Kim, ne zaman, neyi yaptı veya yapmayı denedi sorusunu yanıtlamak.
**Gereksinimler:** FR-60, 61, 62, 63 · **Tablo:** `audit_logs` · **Ekran:** 16

## Eylem kodları
| Kod | `result` | `target_type` | `metadata` |
|---|---|---|---|
| `server.created`, `server.deleted` | success | `server` | `name` |
| `server.updated` | success | `server` | `name`, `changes` |
| `agent.paired`, `agent.revoked` | success | `agent` | `name` (sunucu adı) |
| `command.created` | success | `service` | `service_name`, `action`, `command_id` |
| `command.finished` | success / failed | `service` | `service_name`, `action`, `command_id`, `status` (`rejected`, `timeout`, `failed` → failed) |
| `command.denied` | denied | `service` | `service_name`, `action` |
| `member.joined`, `member.removed` | success | `member` | `member_name`, `role` |
| `member.account_deleted` | success | `member` | `role` |
| `member.role_changed` | success | `member` | `member_name`, `old_role`, `new_role` |
| `member.permissions_changed` | success | `member` | `member_name`, `role`, `changes` |
| `service_permission.updated` (yeni kayıt yazılmaz) | success | `service` | `member_name`, `service_name`, `old`, `new` (dört `can_*` bayrağı) |
| `invite.created` | success | `invite` | `role`, `expires_at`, `max_uses` |
| `invite.revoked` | success | `invite` | `role`, `used_count`, `max_uses` |
| `alert_rule.created`, `alert_rule.deleted` | success | `alert_rule` | `metric` |
| `alert_rule.updated` | success | `alert_rule` | `metric`, `changes` |
| `alert.acknowledged`, `alert.resolved` | success | `alert` | `title` (yalnızca kullanıcı eylemi) |
| `terminal.enabled`, `terminal.disabled` | success | `agent` | `name` (sunucu adı); kişi yoktur, işlem sunucuda yapılmıştır |
| `terminal.opened` | success | `server` | `name`, `session_id` |
| `terminal.closed` | success | `server` | `name`, `session_id`, `reason`, `duration_s` |
| `terminal.denied` | denied | `server` | `name`, `reason` (`forbidden`, `password`) |
| `account.password_changed`, `account.password_reset`, `account.deleted` | success | - | boş; `server_id = NULL`, arayüzde gösterilmez |

- `changes`: `{"alan": {"old": …, "new": …}}`, yalnızca değişen alanlar. `member.permissions_changed`'da alan yetki kodudur, değer `"none"`, `"all"` veya servis adlarının listesidir. `action`: `start`, `stop`, `restart`, `logs_tail`. Roller İngilizce koduyla yazılır.
- `terminal.open` değişikliği `member.permissions_changed` içindedir. Backend çökerse o anki terminallerin `closed` kaydı yazılmaz.
- `member` hedefinde `target_id` kullanıcı kimliğidir. `target_id` silinmiş kaydı gösterebilir (yabancı anahtar değildir).
- `q` araması: kullanıcının görünen adı ile `name`, `service_name`, `member_name`, `title` anahtarlarında, büyük/küçük harf duyarsız.
- Ekran cümleleri: [18](../18-metinler.md#denetim-cümleleri).

## İş kuralları
- Kayıt, işin kendisiyle **aynı transaction**'dadır; kayıt yazılamazsa iş de yapılmaz. `command.denied` kendi transaction'ında yazılır.
- `command.finished` için `actor` komutu veren kişidir.
- `logs_tail` da komuttur, denetime girer.
- Parola, token, kod, log çıktısı `metadata`'ya **yazılmaz**. Adlar o anki hâliyle yazılır; sonradan değişse de kayıt bozulmaz. Tek istisna hesap silmedir.
- **Hesap silme:** kişinin adı ve IP adresi kayıtlardan çıkar ([04](../04-veritabani.md#hesap-silme)); kim olduğu dışında ne yapıldığı okunur kalır. Üyesi olduğu her sunucuya `member.account_deleted`, ayrıca bir kez `account.deleted` yazılır; ikisinde de IP yoktur.
- **Saklama:** kayıt 1 yıl, IP 90 gün ([04](../04-veritabani.md#saklama-süreleri)). En uzun rapor dönemi olan 90 gün bundan kısadır.
- Kayıtlar kullanıcı isteğiyle tek tek değiştirilemez ve silinemez. Sunucu silinirse kayıt `server_id = NULL` ile kalır.
- Arayüz filtreleri: Tümü · Başarılı (`success`) · Reddedilen (`denied`); arama kullanıcı ve hedef adında. Tarih ve kullanıcı filtresi alt sayfadadır. `failed` "Başarısız" rozetiyle Tümü altında görünür.
- Ekran, bir komutun `created` ve `finished` kayıtlarını **ayrı satır** gösterir.

## Testler
Her değiştirici ucun kayıt ürettiği · reddedilen komutun kaydı · `audit.read` yetkisi olmayana 403 · filtre ve sayfalama · metadata'da sır bulunmaması · 90 günden eski IP'nin, 1 yıldan eski kaydın silinmesi, `account.deleted` kaydının kalması.
