# 18 - Metinler

Kullanıcıya görünen, birden çok pakette geçen metinlerin **tek kaynağı**. Ekrana özgü etiketler: [17](17-ekran-ayrintilari.md). `{…}` değişkendir. Kullanıcıya "sen" diye hitap edilir; emoji kullanılmaz.

## Biçimler
| Değer | Biçim | Örnek |
|---|---|---|
| Yüzde (CPU, RAM, disk) | `%` + tam sayı | `%34` |
| Çalışma süresi yüzdesi | `%` + 1 ondalık, virgüllü | `%99,8` |
| Sıcaklık | tam sayı + ` °C` | `54 °C` |
| Bellek limiti | GB, gerekirse 1 ondalık; limitsizse yazılmaz | `2 GB RAM` |
| Ping | tam sayı + ` ms`; 1'in altı `1 ms` | `42 ms` |
| Ağ hızı | MB/sn (bit/sn ÷ 8.000.000), 1 ondalık, virgüllü | `1,2 MB/sn` |
| RAM ve disk miktarı | `{kullanılan} / {toplam} {birim}`; birim toplama göre GB, 1000 GB ve üstünde TB (1 GB = 1024³ bayt, 1 TB = 1024 GB). 100'ün altında gerekirse 1 ondalık, üstünde tam sayı | `4,2 / 13,5 GB` |
| Süre (rapor) | 60 dk altı `dk`, 48 sa altı `sa` (1 ondalık), sonrası `gün` | `1,2 sa` |
| Çalışma süresi (kart) | `{n} dk / sa / gün çalışıyor` | `12 gün çalışıyor` |
| Geçen zaman | 1 dk altı `şimdi` · `4 dk önce` · `3 sa önce` · `dün` · `12 Ara` · başka yıl `12 Ara 2025` | |
| Saat | 24 saat, cihazın saat dilimi | `14:32` |
| Geri sayım | `dd:ss` | `00:42` |

## Durum etiketleri
| Alan | Değer → etiket (rozet türü, ikon) |
|---|---|
| `Server.health` | `ok` → Çevrimiçi (success, `check-circle`) · `warning` → Uyarı (warning, `warning`) · `offline` → Çevrimdışı (neutral, `wifi-slash`) · `pending` → Eşleşme bekliyor (neutral, `clock-counter-clockwise`) |
| `Service.status` | `running` → Çalışıyor (success, `check-circle`) · `stopped` → Durdu (neutral, `stop`) · `restarting` → Yeniden başlıyor (warning, `arrow-clockwise`) · `unhealthy` → Sağlıksız (warning, `warning`) · `missing` → Kaldırılmış (neutral, `x-circle`) |
| `Command.status` | `queued` → Kuyrukta · `sent` → Ajana iletildi · `acked` → Yürütülüyor · `succeeded` → Tamamlandı · `failed` → Başarısız · `rejected` → Ajan reddetti · `timeout` → Zaman aşımı |
| `Command.action` | `start` → Başlat · `stop` → Durdur · `restart` → Yeniden başlat · `logs_tail` → Log |
| Rol | `owner` → Sahip · `admin` → Yönetici · `operator` → Operatör · `viewer` → İzleyici |
| Uyarı önemi | `warning` → Uyarı · `critical` → Hata; çözülmüşse → Çözüldü |
| Uyarı türü | `cpu` → CPU · `mem` → RAM · `disk` → Disk · `temp` → Sıcaklık · `agent_offline` → Ajan çevrimdışı · `service_down` → Servis durdu |
| Denetim sonucu | `success` → Başarılı · `denied` → Reddedildi (403) · `failed` → Başarısız |
| `Service.kind` | `container` → Konteyner · `game_server` → Oyun sunucusu |

## API hata mesajları
Backend `error.message` alanında bunları döndürür. Mobil genellikle bunu gösterir; ekrana özgü metin [17](17-ekran-ayrintilari.md)'de varsa o kullanılır.

| `code` | Mesaj |
|---|---|
| `bad_request` | İstek anlaşılamadı. |
| `unauthorized` | Oturum bulunamadı. Yeniden giriş yap. |
| `token_expired` | Oturumun süresi doldu. |
| `invalid_credentials` | E-posta veya parola hatalı. (`POST /me/password` için: Mevcut parola hatalı. `POST /me/delete` için: Parola hatalı.) |
| `refresh_invalid` | Oturumun sona erdi. Yeniden giriş yap. |
| `account_disabled` | Bu hesap devre dışı bırakılmış. |
| `agent_revoked` | Ajan anahtarı geçersiz. Sunucuyu yeniden eşleştir. |
| `forbidden` | Bu eylem için yetkin yok. |
| `email_not_verified` | Devam etmek için e-postanı doğrula. |
| `role_ceiling` | Bu üye veya rol için işlem yapma yetkin yok. |
| `permission_ceiling` | Kendinde olmayan bir yetkiyi veremezsin. |
| `not_found` | Kayıt bulunamadı. |
| `pairing_code_invalid` | Kod geçersiz veya süresi dolmuş. Terminalde yeni kod al. |
| `invite_not_found` | Davet bulunamadı. Kodu kontrol et. |
| `email_taken` | Bu e-posta adresi kullanılıyor. |
| `email_already_verified` | E-posta adresin zaten doğrulanmış. |
| `server_already_paired` | Bu sunucunun etkin bir ajanı var. Önce ajan anahtarını iptal et. |
| `already_member` | Bu sunucunun zaten üyesisin. |
| `owner_protected` | Sunucu sahibi çıkarılamaz ve yetkileri değiştirilemez. |
| `not_operator` | Servis izinleri yalnızca operatörler için ayarlanır. |
| `command_in_progress` | Bu serviste süren bir komut var. Bitmesini bekle. |
| `service_missing` | Bu servis sunucudan kaldırılmış. |
| `idempotency_conflict` | İstek tekrarı uyuşmuyor. Yeniden dene. |
| `command_finished` | Komut zaten sonuçlanmış. |
| `alert_already_resolved` | Bu uyarı zaten çözülmüş. |
| `invalid_credentials` (terminal açarken) | Parola hatalı. |
| `terminal_disabled` | Bu sunucuda terminal açılmamış. |
| `terminal_offline` | Sunucudaki terminal programı bağlı değil. |
| `terminal_limit` | Bu sunucuda en çok 3 terminal açık olabilir. |
| `owned_servers_exist` | Hesabını silmeden önce sahibi olduğun sunucuları sil. |
| `code_expired` | Kodun süresi doldu. Yeni kod iste. |
| `reset_link_invalid` | Bu sıfırlama bağlantısı artık geçerli değil. |
| `invite_expired` | Davetin süresi dolmuş. |
| `invite_revoked` | Bu davet iptal edilmiş. |
| `invite_exhausted` | Davetin kullanım hakkı dolmuş. |
| `validation_failed` | Bazı alanlar geçersiz. |
| `code_incorrect` | Kod hatalı. Kontrol edip tekrar dene. |
| `rate_limited` | Çok fazla deneme yaptın. Biraz sonra yeniden dene. |
| `internal` | Beklenmeyen bir hata oluştu. Biraz sonra yeniden dene. |

**Mobilin kendi ürettikleri:** bağlantı yok veya zaman aşımı → "Bağlantı kurulamadı. İnternetini kontrol edip tekrar dene." · çözümlenemeyen yanıt → `internal` metni · 404 alan ekran → "Bu sunucuya artık erişimin yok."

### Alan doğrulama (`fields`)
| Alan | Kural | Mesaj |
|---|---|---|
| `display_name` | 1-80 | Ad 1-80 karakter olmalı. |
| `email` | biçim, en çok 254 | Geçerli bir e-posta adresi gir. |
| `password`, `new_password` | 10-128 | Parola en az 10 karakter olmalı. (128 üstü: Parola en çok 128 karakter olabilir.) |
| `name` (sunucu) | 1-60 | Sunucu adı 1-60 karakter olmalı. |
| `description` | ≤ 200 | Açıklama en çok 200 karakter olabilir. |
| `max_uses` | 1-50 | Kullanım sayısı 1-50 arasında olmalı. |
| `expires_in_days` | 1, 7, 30 | Süre 1, 7 veya 30 gün olmalı. |
| `threshold` | yüzde 1-100, sıcaklık 1-120 | Eşik {min}-{max} arasında olmalı. |
| `duration_s` | [türe göre](moduller/uyarilar-ve-bildirimler.md#koşullar) | Süre {min}-{max} saniye arasında olmalı. Mobil formu sınırları alanın birimiyle yazar: Süre 1-60 dakika arasında olmalı. (Ajan çevrimdışı: 1,5-60 dakika; Servis durdu: 10-3600 saniye.) |
| `lines` | 1-500 | Satır sayısı 1-500 arasında olmalı. |
| `grants` | [yetki kaydı](11-api-sozlesmesi.md#üye-ve-davet-uçları) | Yetki listesi geçersiz. |
| `quiet_start`, `quiet_end` | ikisi birlikte, farklı | Sessiz saatin başlangıcı ve bitişi birlikte girilmeli. (İkisi aynıysa: Başlangıç ve bitiş saati aynı olamaz.) |
| diğer | - | Geçersiz değer. |

Metin alanları doğrulamadan önce baştaki ve sondaki boşluktan arındırılır (parola hariç).

## Bildirim ve uyarı metinleri
`{süre}`: 60 sn altı "{n} saniyedir", değilse "{n} dakikadır". Aynı metin `notifications` satırına ve push'a yazılır.

| Tür | Başlık (`alerts.title`) | Gövde |
|---|---|---|
| `cpu` | `CPU %{değer}` | `{sunucu} · son {süre} %{eşik} üzerinde` |
| `mem` | `RAM %{değer}` | aynı |
| `disk` | `Disk %{değer}` | aynı |
| `temp` | `Sıcaklık {değer} °C` | `{sunucu} · son {süre} {eşik} °C üzerinde` |
| `agent_offline` | `Ajan çevrimdışı` | `{sunucu} · {süre} yanıt vermiyor` |
| `service_down` | `{servis} durdu` | `{sunucu} · beklenmedik şekilde durdu` |

`operator = lt` ise "üzerinde" yerine "altında" yazılır. Değer, koşulu sağlayan son örnektir ve tam sayıya yuvarlanır. Android bildirim kanalı: kimlik `alerts`, ad "Uyarılar", önem yüksek.

### Yeni sürüm
| Yer | Metin |
|---|---|
| Push başlığı | Yeni sürüm hazır |
| Push gövdesi | ServerHelm {sürüm} yüklenebilir. |
| Genel, satır başlığı | Yeni sürüm: {sürüm} |
| Genel, satır alt metni | İndirmek için dokun |
| Ayarlar, satır | Yeni sürüm · {sürüm} |
| İndirme açılamadı (snackbar) | İndirme sayfası açılamadı. |

Android bildirim kanalı: kimlik `updates`, ad "Uygulama güncellemeleri", önem düşük (sessiz).

## Denetim cümleleri
Mobil, `AuditLog`'u bu tabloya göre cümleye çevirir. `{aktör}`: `actor.display_name`; `null` ise "Sistem". Diğer değişkenler [`metadata` anahtarlarıdır](moduller/denetim-kaydi.md#eylem-kodları). Adlara ek getirilmez (Türkçe ek uyumu hatası olmasın diye).

| `action` | Cümle |
|---|---|
| `server.created` | {aktör}, sunucuyu ekledi: {name} |
| `server.updated` | {aktör}, sunucu bilgilerini güncelledi |
| `server.deleted` | {aktör}, sunucuyu sildi: {name} |
| `agent.paired` | {aktör}, ajanı eşleştirdi |
| `agent.revoked` | {aktör}, ajan anahtarını iptal etti |
| `command.created` | {aktör}, {service_name} için {Eylem} komutunu verdi |
| `command.finished` (success) | {aktör}, {service_name} servisini başlattı / durdurdu / yeniden başlattı · log: {aktör}, {service_name} logunu okudu |
| `command.finished` (failed) | {service_name} için {Eylem} komutu tamamlanamadı: {durum etiketi} |
| `command.denied` | {aktör}, {service_name} servisini başlatmayı / durdurmayı / yeniden başlatmayı denedi · log: {aktör}, {service_name} logunu okumayı denedi |
| `member.joined` | {member_name} sunucuya katıldı ({Rol}) |
| `member.removed` | {aktör}, üyeyi çıkardı: {member_name} |
| `member.account_deleted` | Bir üye hesabını sildi ({Rol}) |
| `member.role_changed` | {aktör}, rol değiştirdi: {member_name}, {Eski rol} → {Yeni rol} |
| `member.permissions_changed` | {aktör}, yetkileri değiştirdi: {member_name} |
| `service_permission.updated` (eski kayıtlar) | {aktör}, servis iznini değiştirdi: {member_name}, {service_name} |
| `invite.created` | {aktör}, davet bağlantısı oluşturdu ({Rol}) |
| `invite.revoked` | {aktör}, daveti iptal etti ({Rol}) |
| `alert_rule.created` | {aktör}, uyarı kuralı ekledi: {Tür} |
| `alert_rule.updated` | {aktör}, uyarı kuralını değiştirdi: {Tür} |
| `alert_rule.deleted` | {aktör}, uyarı kuralını sildi: {Tür} |
| `alert.acknowledged` | {aktör}, uyarıyı onayladı: {title} |
| `alert.resolved` | {aktör}, uyarıyı çözdü: {title} |
| `terminal.enabled` / `terminal.disabled` | Terminal sunucuda açıldı / kapatıldı |
| `terminal.opened` | {aktör}, terminale bağlandı |
| `terminal.closed` | {aktör}, terminal oturumunu bitirdi ({süre}) |
| `terminal.denied` | {aktör}, terminal açmayı denedi: {yetkisi yok / parola hatalı} |
| `account.password_changed`, `account.password_reset`, `account.deleted` | Arayüzde gösterilmez (`server_id = NULL`) |
| bilinmeyen kod | {aktör}, bir işlem yaptı |

## E-postalar
Açık tema, tek sütun 600 px, zemin `#F2F2F7`, kart `#FFFFFF` (r 24, iç boşluk 32, öğe arası 20). Yazı `Inter, Arial, sans-serif`. Görsel eklenmez; marka metin olarak yazılır. HTML ile birlikte düz metin sürümü gönderilir. Görünüm: [doğrulama](ekranlar/eposta-dogrulama-kodu.png) · [sıfırlama](ekranlar/eposta-parola-sifirlama.png).

**Doğrulama kodu**
- Konu: `ServerHelm doğrulama kodun` (kod konuya yazılmaz; kilit ekranında görünmesin)
- Başlık: E-postanı doğrula
- Gövde: ServerHelm hesabını oluşturmayı tamamlamak için uygulamadaki kod alanına aşağıdaki 6 haneli kodu gir. Kod 15 dakika geçerlidir.
- Kod kutusu (`#EBEBF0`, r 16, 32 px kalın): `482 915` (üçerli yazılır; kopyalanınca boşluk sorun olmaz, uygulama boşluğu atar)
- Not: Bu kodu kimseyle paylaşma.
- Not: Bu hesabı sen oluşturmadıysan e-postayı yok sayabilirsin.
- Alt bilgi: ServerHelm · Sunucularını mobilden izle, yetkiyle paylaş.

**Parola sıfırlama**
- Konu: `ServerHelm parolanı sıfırla`
- Başlık: Parolanı sıfırla
- Gövde: Hesabın için parola sıfırlama isteği aldık. Yeni parola belirlemek için aşağıdaki düğmeyi telefonunda kullan. Bağlantı 30 dakika geçerlidir ve yalnızca bir kez kullanılabilir.
- Düğme (`#0B5FD1`, beyaz yazı, tam yuvarlak): Parolayı sıfırla → `{PUBLIC_BASE_URL}/sifirla/{token}`
- Not: Düğme çalışmıyorsa bu bağlantıyı telefonunda aç: + bağlantı kutusu
- Not: Bu isteği sen yapmadıysan e-postayı yok sayabilirsin; parolan değişmez.
- Alt bilgi: aynı

## Web sayfaları
Tek dosyalık HTML; dış kaynak, betik ve çerez yok. `noindex`, `Referrer-Policy: no-referrer`, `Cache-Control: no-store`. Telefon genişliğinde ortalı tek kart; renkler e-postayla aynı, koyu tema `prefers-color-scheme` ile. Sayfa kodun geçerli olup olmadığını **denetlemez ve söylemez**.

| Sayfa | İçerik |
|---|---|
| `/davet/{kod}` | Başlık: "ServerHelm daveti" · "Bir sunucuya davet edildin. Daveti uygulamada açıp onayla." · düğme "Uygulamada aç" (`intent://{alan-adı}/davet/{kod}#Intent;scheme=https;package={ANDROID_PACKAGE};end`) · "Açılmazsa uygulamada Sunucular > + > Davet koduyla katıl'ı seç ve bu kodu gir:" + kod (Mono, seçilebilir) |
| `/sifirla/{token}` | Başlık: "Parolanı sıfırla" · "Bu bağlantı ServerHelm uygulamasında açılır. Bağlantıyı uygulamanın kurulu olduğu telefonda aç." · düğme "Uygulamada aç" (aynı biçimde `intent://`). Parola formu yoktur |

**Davet paylaşım metni:** `{sunucu} sunucusuna davet edildin. ServerHelm'de aç: {url}` + yeni satır + `Açılmazsa uygulamada bu kodu gir: {kod}`

## Ajan terminali
`pair` çıktısı. Renkler: başarı yeşil, hata kırmızı, kod mavi; çıktı terminal değilse renk ve QR yazılmaz. Görünüm: [bekliyor](ekranlar/terminal-bekliyor.png) · [eşleşti](ekranlar/terminal-eslesti.png) · [süre doldu](ekranlar/terminal-sure-doldu.png).

```text
Eşleştirme kodu isteniyor...
Kod hazır. Mobilde Sunucu ekle > Kamerayı aç'a dokun.

<QR: serverhelm://pair?code=K7F29QXM>

Kod:         K7F2-9QXM
Geçerlilik:  10 dakika, tek kullanımlık

Bekleniyor... İptal için Ctrl+C
```

| Durum | Metin | Çıkış kodu |
|---|---|---|
| Eşleşti | `✓ Eşleştirildi: {sunucu}` + boş satır + `Ajan servisi birkaç saniye içinde bağlanır.` + `Durumu görmek için:` + `  sudo systemctl status serverhelm-agent` | 0 |
| Süre doldu | `✗ Kodun süresi doldu: 10 dakika içinde eşleştirilmedi.` + boş satır + `Yeni kod için komutu tekrar çalıştır:` + `  sudo serverhelm-agent pair` | 1 |
| Geçerli anahtar var | `Bu ajan zaten eşleştirilmiş. Yeniden eşleştirilsin mi? [e/H]` (`--force` sormaz) | hayır: 0 |
| Backend'e ulaşılamadı | `✗ Sunucuya ulaşılamadı: {SERVERHELM_URL}` | 1 |
| Kod isteği reddedildi (4xx, ör. 429) | `✗ ` + API hatasının `message` metni | 1 |
| Onaylandı ama anahtar ulaşmadı | `✗ Eşleştirme onaylandı ama anahtar alınamadı.` + boş satır + `Mobilde ajan anahtarını iptal et, sonra komutu tekrar çalıştır:` + `  sudo serverhelm-agent pair` | 1 |
| Ayar eksik | `✗ SERVERHELM_URL tanımlı değil. /etc/serverhelm/agent.env dosyasını kontrol et.` | 2 |
| Adres geçersiz | `✗ SERVERHELM_URL geçersiz. Adres https:// ile başlamalı; http:// yalnızca localhost için kabul edilir.` | 2 |
| Ayar dosyası okunamadı | `✗ /etc/serverhelm/agent.env okunamadı. Komutu sudo ile çalıştır.` | 2 |
| Yazma izni yok | `✗ Anahtar yazılamadı: {STATE_DIR}. Komutu sudo ile çalıştır.` | 1 |
| Ctrl+C | `İptal edildi.` | 130 |

`list`, `add`, `remove` (sudo ile çalışır):

| Durum | Metin | Çıkış kodu |
|---|---|---|
| `list` | `AD`, `DURUM`, `TELEFONDA` sütunları. `TELEFONDA`: `evet (etiket)` · `evet (add)` · `hayır` | 0 |
| `list`, konteyner yok | `Konteyner yok.` | 0 |
| `add` başarılı | `✓ {ad} eklendi. Telefonda en geç 1 dakika içinde görünür.` | 0 |
| `add`, zaten ekli | `{ad} zaten ekli.` | 0 |
| `add`, etiketli | `{ad} etiketli olduğu için zaten görünüyor.` | 0 |
| Konteyner yok | `✗ Konteyner bulunamadı: {ad}. Adları görmek için: sudo serverhelm-agent list` | 1 |
| `remove` başarılı | `✓ {ad} listeden çıkarıldı.` | 0 |
| `remove`, çıkarıldı ama etiketli | `✓ {ad} listeden çıkarıldı. Etiketi olduğu için görünmeye devam eder.` | 0 |
| `remove`, etiketli ve listede değil | `✗ {ad} etiketle paylaşılmış. Kaldırmak için serverhelm.enable etiketini sil.` | 1 |
| `remove`, listede yok | `✗ {ad} listede yok.` | 1 |
| Docker'a ulaşılamadı | `✗ Docker'a ulaşılamıyor. Komutu sudo ile çalıştır.` | 1 |
| Liste okunamadı | `✗ Liste okunamadı: {yol}` | 1 |
| Liste yazılamadı | `✗ Liste yazılamadı: {yol}. Komutu sudo ile çalıştır.` | 1 |

`status` çıktısı: `Sürüm`, `Sunucu adresi`, `Eşleşme` (var / yok), `Docker` (erişilebilir / ulaşılamıyor), `Görünen konteyner` sayısı. Anahtarı hiçbir biçimde yazmaz. Backend yalnızca `GET /healthz` ile denetlenir; heartbeat **gönderilmez** (duran ajanı çevrimiçi gösterirdi). Anahtar varsa ve `/healthz` 200 ise 0, değilse 1 ile çıkar. Anahtar dosyası okunamazsa `✗ Anahtar okunamadı: {STATE_DIR}. Komutu sudo ile çalıştır.` yazar ve 1 ile çıkar.

`run`, eşleştirme durumu **değiştiğinde** tek bir uyarı satırı yazar (her denemede değil): `Ajan eşleştirilmemiş. Bekleniyor: sudo serverhelm-agent pair`.

Komut sonucu mesajları (`message`): `Docker'a ulaşılamıyor` · `Konteyner bulunamadı` · `Konteyner artık ServerHelm'de paylaşılmıyor` · `Komutun süresi geçmiş` · `İzin verilmeyen eylem` · Docker hatasında Docker'ın iletisi (en çok 200 karakter).
