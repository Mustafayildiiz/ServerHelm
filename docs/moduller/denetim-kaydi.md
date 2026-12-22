# Modül: Denetim Kaydı

**Amaç:** Kim, ne zaman, neyi yaptı veya yapmayı denedi sorusunu yanıtlamak.
**Gereksinimler:** FR-60, 61, 62 · **Tablo:** `audit_logs` · **Ekran:** 16

## Eylem kodları
| Kod | `result` | `metadata` |
|---|---|---|
| `server.created`, `server.updated`, `server.deleted` | success | ad, değişen alanlar |
| `agent.paired`, `agent.revoked` | success | - |
| `command.created` | success | servis adı, eylem, komut kimliği |
| `command.finished` | success / failed | servis adı, eylem, son durum (`rejected`, `timeout`, `failed` → failed) |
| `command.denied` | denied | servis adı, eylem |
| `member.joined`, `member.removed` | success | üye adı, rol |
| `member.role_changed` | success | üye adı, eski/yeni rol |
| `service_permission.updated` | success | üye adı, servis adı, eski/yeni bayraklar |
| `invite.created`, `invite.revoked` | success | rol, süre, kullanım |
| `alert_rule.created`, `alert_rule.updated`, `alert_rule.deleted` | success | tür, değişen alanlar |
| `alert.acknowledged`, `alert.resolved` | success | başlık (yalnızca kullanıcı eylemi) |
| `account.password_changed`, `account.password_reset` | success | `server_id = NULL`; arayüzde gösterilmez |

## İş kuralları
- Kayıt, işin kendisiyle **aynı transaction**'dadır; kayıt yazılamazsa iş de yapılmaz. `command.denied` kendi transaction'ında yazılır.
- `command.finished` için `actor` komutu veren kişidir.
- `logs_tail` da komuttur, denetime girer.
- Parola, token, kod, log çıktısı `metadata`'ya **yazılmaz**. Adlar o anki hâliyle yazılır; sonradan değişse de kayıt bozulmaz.
- Kayıtlar API ile değiştirilemez ve silinemez. Sunucu silinirse kayıt `server_id = NULL` ile kalır.
- Arayüz filtreleri: Tümü · Başarılı (`success`) · Reddedilen (`denied`); arama kullanıcı ve hedef adında. Tarih ve kullanıcı filtresi alt sayfadadır. `failed` "Başarısız" rozetiyle Tümü altında görünür.
- Ekran, bir komutun `created` ve `finished` kayıtlarını **ayrı satır** gösterir.

## Testler
Her değiştirici ucun kayıt ürettiği · reddedilen komutun kaydı · operatör ve izleyiciye 403 · filtre ve sayfalama · metadata'da sır bulunmaması.
