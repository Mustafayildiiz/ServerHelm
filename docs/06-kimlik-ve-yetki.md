# 06 - Kimlik Doğrulama ve Yetkilendirme

## Kullanıcı kimliği
- **Parola:** 10-128 karakter, argon2id. Düz metin olarak saklanmaz ve loglanmaz.
- **Access token:** JWT (HS256), 15 dk. Alanlar: `sub` (kullanıcı), `fam` (oturum ailesi), `iat`, `exp`.
- **Refresh token:** 32 bayt rastgele, 30 gün, her yenilemede değişir. İptal edilmiş token tekrar gelirse aynı `family_id`'li tüm token'lar iptal edilir.
- Mobilde token'lar `flutter_secure_storage` içinde durur. Eşzamanlı 401'lerde **tek** yenileme isteği yapılır; aksi hâlde oturum kendi kendini iptal eder.
- Her istekte kullanıcı kaydı okunur: `disabled` → 401 `account_disabled`.

### E-posta doğrulama
1. Kayıt sonrası oturum açılır, `email_verified = false` olur ve 6 haneli kod gönderilir.
2. Doğrulanmamış kullanıcı yalnızca `/auth/*`, `GET /me`, `PATCH /me/email`, `POST /me/delete` uçlarını kullanır; diğerleri 403 `email_not_verified` döner.
3. Kod 15 dk geçerlidir, en fazla 5 denemeden sonra geçersiz olur. Yeni kod eskisini geçersiz kılar; istekler arası 60 sn.

### Parola sıfırlama
1. `POST /auth/forgot-password` hesap olsa da olmasa da **202** döner; yanıt süresi ve metni aynıdır (e-posta arka planda gönderilir).
2. E-postadaki `https://<alan-adı>/sifirla/{token}` bağlantısı uygulamayı açar (Android App Link). Uygulama açılmazsa backend'in basit sayfası "Bağlantıyı telefonunuzda açın" der; web'de parola formu yoktur.
3. Token 30 dk geçerli ve tek kullanımlıktır. Başarıda **tüm** oturumlar kapanır ve kullanıcının cihaz token'ları silinir; kullanıcı yeniden giriş yapar. Doğrulanmamış e-posta da bu yolla doğrulanmış sayılır.

### Hesap silme
1. Kullanıcı parolasını yeniden girer (`POST /me/delete`). Açık kalmış bir oturum veya çalınmış token tek başına yetmez. Yanlış parola 401 `invalid_credentials`.
2. Sahibi olduğu sunucu varsa 409 `owned_servers_exist`: önce sunucularını siler. Sunucu silinince diğer üyeler de erişimini kaybeder; bu karar her sunucu için ayrı ve adı yazılarak verilir.
3. Hesap **hemen** ve geri alınamaz biçimde silinir; bekleme süresi yoktur. Verilere ne olduğu: [04](04-veritabani.md#hesap-silme).
4. Bütün oturumlar ve cihaz token'ları silinir. Elde kalan access token bir sonraki istekte 401 `account_disabled`, refresh token 401 `refresh_invalid` alır.
5. Silinen adresle giriş, hiç var olmamış hesap gibi `invalid_credentials` alır; parola sıfırlama 202 döner ve e-posta göndermez.
6. Kuyruktaki komutları, çıkarılan üyeninkiler gibi en çok 5 dakika daha çalışabilir (K-28).

## Ajan kimliği
- Eşleşme sonrası uzun ömürlü ajan anahtarı (`shagt_` + 32 bayt) verilir; veritabanında yalnızca hash durur.
- Ajan anahtarı yalnızca `/agent/v1`, kullanıcı token'ı yalnızca `/api/v1` için geçerlidir; ters kullanım 401 alır.
- Terminal programının ayrı anahtarı vardır (`shtrm_` + 32 bayt): yalnızca `/agent/v1/terminal/poll` ve akışta geçerlidir, ajan anahtarı orada 401 alır.
- İptal edilen veya silinen sunucuya ait anahtar 401 `agent_revoked` alır.

## Yetkilendirme modeli
1. **Sahip** her yetkiye sahiptir; yetkileri değiştirilemez.
2. **Her üye** sunucuyu, metrikleri, servisleri ve uyarıları görür (`server.view`, `service.view`). Bu ikisi üyelikten gelir, kapatılamaz.
3. Diğer yetkiler **üyeye** yazılıdır: sunucu geneli `member_permissions`, yalnızca seçilen servisler `service_permissions`.
4. **Rol bir ön ayardır:** üye katılırken veya ön ayar seçilirken hangi yetkilerin açılacağını belirler. Yetki kararında rol adına bakılmaz.

Yetkileri ön ayarının içeriğinden farklı olan üye "özelleştirilmiş" sayılır (`customized`).

Tek karar noktası:
```go
// nil → izin var; ErrNotFound → üye değil (404); ErrForbidden → üye ama izinsiz (403)
Authorizer.Can(ctx, userID, serverID, permission, serviceID *uuid.UUID) error
```
| Durum | Sonuç |
|---|---|
| Kaynak yok veya kullanıcı üye değil | `ErrNotFound` → 404 (varlık sızdırılmaz) |
| Sahip, ya da `server.view` / `service.view` | izin |
| Yetki `member_permissions`'ta var | izin (servis yetkilerinde: tüm servisler) |
| Servis yetkisi ve o servisin `service_permissions` bayrağı açık | izin |
| Diğer | `ErrForbidden` → 403 |

`capabilities` alanları ve yetki verme sınırı aynı `Authorizer` ile üretilir; ayrı bir kural kümesi yazılmaz.

## Yetki kodları
"Ayarlanabilir" kodlar üye bazında açılıp kapatılır. "Servis" işaretlilerde üç kapsam vardır: kapalı, seçilen servisler, tüm servisler.

| Kod | Kapsadığı | Ayarlanabilir |
|---|---|---|
| `server.view` | Sunucu, metrik, uyarı görme | hayır, her üyede açık |
| `server.manage` | Düzenle, sil, eşleştir, ajan iptal | hayır, yalnızca sahip |
| `service.view` | Servis listesi ve durumu | hayır, her üyede açık |
| `service.start` | Başlat | servis |
| `service.stop` | Durdur | servis |
| `service.restart` | Yeniden başlat | servis |
| `logs.read` | Log isteme | servis |
| `command.history` | Tüm komut geçmişi | evet |
| `member.manage` | Üye, yetki, davet | evet, yalnızca sahip verir |
| `terminal.open` | Sunucuda [terminal](20-terminal.md) açma | evet, yalnızca sahip verir ve yalnızca `member.manage` ile birlikte |
| `alert.manage` | Uyarı kuralları | evet |
| `alert.ack` | Uyarı onayla / çöz | evet |
| `report.view` | Raporlar | evet |
| `audit.read` | Denetim kaydı | evet |
| `backup.run`, `ai.summary` (V2) | Yedek çalıştırma, AI özeti | hayır; V2'ye kadar yalnızca sahip |

`command.history` yetkisi olmayan kullanıcı yalnızca **kendi** verdiği komutları ve yalnızca üyeliği sürdükçe okuyabilir.

**Terminal:** hiçbir ön ayarda yoktur; Yönetici seçilince de kapalıdır. `member.manage` kapanınca, ön ayar değişince veya üye çıkarılınca `terminal.open` da kapanır. Terminal ayrıntılı yetkilerin üstündedir: sunucuda terminali olan kişi, uygulamada kapalı olan bir işi oradan yapabilir.

## Rol × izin matrisi
Ön ayarların içeriği. Sahip dışındaki sütunlar başlangıç değeridir; üyenin gerçek yetkisi bundan farklı olabilir.

| İzin kodu | Sahip | Yönetici | Operatör | İzleyici |
|---|---|---|---|---|
| `server.view` | ✅ | ✅ | ✅ | ✅ |
| `server.manage` | ✅ | ❌ | ❌ | ❌ |
| `service.view` | ✅ | ✅ | ✅ | ✅ |
| `service.start` | ✅ | ✅ | ✅ | ❌ |
| `service.stop` | ✅ | ✅ | ✅ | ❌ |
| `service.restart` | ✅ | ✅ | ✅ | ❌ |
| `logs.read` | ✅ | ✅ | ✅ | ❌ |
| `command.history` | ✅ | ✅ | ❌ | ❌ |
| `member.manage` | ✅ | ✅ (sınırlı) | ❌ | ❌ |
| `terminal.open` | ✅ | ❌ | ❌ | ❌ |
| `alert.manage` | ✅ | ✅ | ❌ | ❌ |
| `alert.ack` | ✅ | ✅ | ✅ | ❌ |
| `report.view` | ✅ | ✅ | ❌ | ❌ |
| `audit.read` | ✅ | ✅ | ❌ | ❌ |
| `backup.run`, `ai.summary` (V2) | ✅ | ❌ | ❌ | ❌ |

Servis yetkilerinde ✅ "tüm servisler" demektir.

## Yetki verme sınırı
Kural: **kimse kendinde olmayan yetkiyi veremez.** "Verebildikleri", kişinin kendi yetkileridir; `member.manage` bunun dışındadır, onu yalnızca sahip verir. Kapsam da sayılır: yalnızca `minecraft`'ı durdurabilen biri, başkasına yalnızca `minecraft` için durdurma verebilir, "tüm servisler"i veremez.

| İşlem | Koşul (sahip dışındaki kişi için) |
|---|---|
| Üyenin yetkisini değiştirmek veya üyeyi çıkarmak | Kendisinde `member.manage` var; hedef kendisi veya sahip değil; hedefte `member.manage` yok; hedefin **bütün** yetkileri verebildiklerinin içinde |
| Başka bir ön ayar seçmek, o ön ayarla davet etmek | Ön ayarın bütün içeriği verebildiklerinin içinde. `member.manage` içerdiği için Yönetici'yi yalnızca sahip seçebilir |
| Tek tek yetki vermek | Kaydedilen kümenin tamamı verebildiklerinin içinde |

- Sahip, kendisi dışında herkes üzerinde işlem yapabilir. `owner` rolü davetle veya değişiklikle verilemez. **Kimse kendi yetkisini değiştiremez.**
- Koşullar, değişikliği yazan transaction'ın içinde ve üyenin o anki yetkileriyle denetlenir.
- Bir üyenin yetkisi azalınca, artık seçemeyeceği ön ayarı taşıyan **etkin davetleri iptal edilir**; `member.manage`'ı kapanınca veya üye çıkarılınca hepsi. Daha önce başkalarına verdiği yetkiler kalır.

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
| Hesap silme | kullanıcı başına 5 hatalı parola/15 dk |
| `pair/start` | IP başına 10/saat |
| Kod onaylama (`/servers/{id}/pair`) | kullanıcı başına 10/dk |
| Davet önizleme ve kabul | kullanıcı başına 10/dk |
| Terminal açma | kullanıcı başına 5 hatalı parola/15 dk ve 20 açılış/saat |
| Diğer `/api/v1` uçları | kullanıcı başına 300/dk |

## Güvenlik kontrol listesi
- [ ] Her `/api/v1` ucu bir yetki testiyle kapsanıyor
- [ ] Başka sunucunun kimliğiyle erişim 404 (IDOR)
- [ ] Ajan kodunda `os/exec` yok; izinsiz eylem ve paylaşılmayan konteyner reddediliyor
- [ ] Repoda sır yok (`gitleaks` CI'da çalışıyor)
- [ ] Loglarda parola, token, kod, FCM anahtarı yok; `/sifirla/{token}` ve `/davet/{kod}` yolları ham hâliyle loglanmıyor
- [ ] Kodlar tek kullanımlık ve süreli
- [ ] PostgreSQL ve backend portu dış ağa kapalı
