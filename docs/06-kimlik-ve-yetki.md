# 06 - Kimlik Doğrulama ve Yetkilendirme

## Kullanıcı kimliği
- **Parola:** 10-128 karakter, argon2id. Düz metin olarak saklanmaz ve loglanmaz.
- **Access token:** JWT (HS256), 15 dk. Alanlar: `sub` (kullanıcı), `fam` (oturum ailesi), `iat`, `exp`.
- **Refresh token:** 32 bayt rastgele, 30 gün, her yenilemede değişir. İptal edilmiş token tekrar gelirse aynı `family_id`'li tüm token'lar iptal edilir.
- Mobilde token'lar `flutter_secure_storage` içinde durur. Eşzamanlı 401'lerde **tek** yenileme isteği yapılır; aksi hâlde oturum kendi kendini iptal eder.
- Her istekte kullanıcı kaydı okunur: `disabled` → 401 `account_disabled`.

### E-posta doğrulama
1. Kayıt sonrası oturum açılır, `email_verified = false` olur ve 6 haneli kod gönderilir.
2. Doğrulanmamış kullanıcı yalnızca `/auth/*`, `GET /me`, `PATCH /me/email` uçlarını kullanır; diğerleri 403 `email_not_verified` döner.
3. Kod 15 dk geçerlidir, en fazla 5 denemeden sonra geçersiz olur. Yeni kod eskisini geçersiz kılar; istekler arası 60 sn.

### Parola sıfırlama
1. `POST /auth/forgot-password` hesap olsa da olmasa da **202** döner; yanıt süresi ve metni aynıdır (e-posta arka planda gönderilir).
2. E-postadaki `https://<alan-adı>/sifirla/{token}` bağlantısı uygulamayı açar (Android App Link). Uygulama açılmazsa backend'in basit sayfası "Bağlantıyı telefonunuzda açın" der; web'de parola formu yoktur.
3. Token 30 dk geçerli ve tek kullanımlıktır. Başarıda **tüm** oturumlar kapanır ve kullanıcının cihaz token'ları silinir; kullanıcı yeniden giriş yapar. Doğrulanmamış e-posta da bu yolla doğrulanmış sayılır.

## Ajan kimliği
- Eşleşme sonrası uzun ömürlü ajan anahtarı (`shagt_` + 32 bayt) verilir; veritabanında yalnızca hash durur.
- Ajan anahtarı yalnızca `/agent/v1`, kullanıcı token'ı yalnızca `/api/v1` için geçerlidir; ters kullanım 401 alır.
- İptal edilen veya silinen sunucuya ait anahtar 401 `agent_revoked` alır.

## Yetkilendirme modeli
1. **Rol** (`server_members.role_id`) → rolün izin kümesi (`role_permissions`).
2. **Servis izni** (`service_permissions`) → yalnızca **operatör** için; başlat/durdur/yeniden başlat/log hakkı **ekler**. Görme hakkı rolden gelir; operatör tüm servisleri görür.

Tek karar noktası:
```go
// nil → izin var; ErrNotFound → üye değil (404); ErrForbidden → üye ama izinsiz (403)
Authorizer.Can(ctx, userID, serverID, permission, serviceID *uuid.UUID) error
```
| Durum | Sonuç |
|---|---|
| Kaynak yok veya kullanıcı üye değil | `ErrNotFound` → 404 (varlık sızdırılmaz) |
| Rolün izni var | izin |
| Operatör + `service.start/stop/restart` veya `logs.read` | O servisin `service_permissions` bayrağı aranır |
| Diğer | `ErrForbidden` → 403 |

`capabilities` alanı aynı `Authorizer` ile üretilir; ayrı bir kural kümesi yazılmaz.

## Rol × izin matrisi
"servis" = yalnızca ilgili servis izni verildiyse.

| İzin kodu | Kapsadığı | Sahip | Yönetici | Operatör | İzleyici |
|---|---|---|---|---|---|
| `server.view` | Sunucu, metrik, uyarı görme | ✅ | ✅ | ✅ | ✅ |
| `server.manage` | Düzenle, sil, eşleştir, ajan iptal | ✅ | ❌ | ❌ | ❌ |
| `service.view` | Servis listesi ve durumu | ✅ | ✅ | ✅ | ✅ |
| `service.start` | Başlat | ✅ | ✅ | servis | ❌ |
| `service.stop` | Durdur | ✅ | ✅ | servis | ❌ |
| `service.restart` | Yeniden başlat | ✅ | ✅ | servis | ❌ |
| `logs.read` | Log isteme | ✅ | ✅ | servis | ❌ |
| `command.history` | Tüm komut geçmişi | ✅ | ✅ | ❌ | ❌ |
| `member.manage` | Üye, rol, servis izni, davet | ✅ | ✅ (sınırlı) | ❌ | ❌ |
| `alert.manage` | Uyarı kuralları | ✅ | ✅ | ❌ | ❌ |
| `alert.ack` | Uyarı onayla / çöz | ✅ | ✅ | ✅ | ❌ |
| `report.view` | Raporlar | ✅ | ✅ | ❌ | ❌ |
| `audit.read` | Denetim kaydı | ✅ | ✅ | ❌ | ❌ |
| `backup.run` (V2) | Yedek çalıştırma | ✅ | ✅ | ❌ | ❌ |
| `ai.summary` (V2) | AI özeti | ✅ | ✅ | ❌ | ❌ |

`command.history` izni olmayan kullanıcı yalnızca **kendi** verdiği komutları ve yalnızca üyeliği sürdükçe okuyabilir.

## Rol tavanı
| İşlemi yapan | Verebileceği rol | Üzerinde işlem yapabileceği üye |
|---|---|---|
| Sahip | yönetici, operatör, izleyici | kendisi dışında herkes |
| Yönetici | operatör, izleyici | operatör ve izleyiciler |

- `owner` rolü davetle veya rol değişikliğiyle verilemez. Kimse kendi rolünü değiştiremez.
- Tavan hem davet oluştururken hem rol değiştirirken uygulanır.
- Bir yöneticinin rolü düşerse veya üye çıkarılırsa **oluşturduğu etkin davetler iptal edilir**.

## İstek sırası
`TLS → rate limit → token doğrula → kullanıcı durumu / e-posta doğrulaması → Authorizer.Can → iş kuralı → veri + denetim kaydı (aynı transaction)`

## Hız sınırları
Aşımda 429 ve `Retry-After`. İstemci IP'si, yalnızca `TRUST_CF_HEADERS=true` iken `CF-Connecting-IP` başlığından okunur.

| Uç | Sınır |
|---|---|
| Giriş | IP başına 10/dk; e-posta başına 5 hatalı deneme/15 dk |
| Kayıt | IP başına 5/saat |
| Parola sıfırlama isteği | e-posta başına 3/saat, IP başına 10/saat |
| Doğrulama kodu gönderme | 1/60 sn ve 5/saat |
| `pair/start` | IP başına 10/saat |
| Kod onaylama (`/servers/{id}/pair`) | kullanıcı başına 10/dk |
| Davet önizleme ve kabul | kullanıcı başına 10/dk |
| Diğer `/api/v1` uçları | kullanıcı başına 300/dk |

## Güvenlik kontrol listesi
- [ ] Her `/api/v1` ucu bir yetki testiyle kapsanıyor
- [ ] Başka sunucunun kimliğiyle erişim 404 (IDOR)
- [ ] Ajan kodunda `os/exec` yok; izinsiz eylem ve paylaşılmayan konteyner reddediliyor
- [ ] Repoda sır yok (`gitleaks` CI'da çalışıyor)
- [ ] Loglarda parola, token, kod, FCM anahtarı yok; `/sifirla/{token}` ve `/davet/{kod}` yolları ham hâliyle loglanmıyor
- [ ] Kodlar tek kullanımlık ve süreli
- [ ] PostgreSQL ve backend portu dış ağa kapalı
