# 20 - Terminal

**Durum:** kodlandı. Gerçek sunucu ve telefon denemesi bekliyor. Paketler: [B-14](isler/B-14-terminal.md) → [A-9](isler/A-9-terminal.md) → [M-17](isler/M-17-terminal.md).
**Gereksinim:** FR-39 · **Kararlar:** [K-98 - K-102](13-karar-kaydi.md)

Sunucuda gerçek bir kabuk açar: `sudo`, `nano`, `htop` ve parola soran programlar SSH'taki gibi çalışır. [Konsol (26)](17-ekran-ayrintilari.md#26-konsol) değişmez; terminal yetkisi olmayan üyeler onu kullanır.

> Sözleşme satırları 04, 06, 11, 18, 19 ve denetim tablosuna da taşındı; çelişirse oradaki geçerlidir. Ekranın yerleşimi [17](17-ekran-ayrintilari.md#31-terminal)'dedir.

## Kurallar
1. **Sunucuda açılmadan çalışmaz.** Sunucuya root erişimi olan kişi `sudo serverhelm-agent terminal enable` çalıştırır. Uygulamadan veya backend'den açılamaz.
2. **Ajan değişmez.** `serverhelm-agent` keyfi komut çalıştırmaz, `os/exec` yasağı ve systemd kısıtları kalır. Kabuğu ayrı bir program açar: `serverhelm-terminal`.
3. **Root olarak çalışmaz.** Servis, seçilen Linux kullanıcısının kimliğiyle çalışır. `sudo` o kullanıcının Linux parolasını sorar.
4. **Yetki yalnızca sahipten gelir.** `terminal.open` sahipte hep açıktır; üyeye yalnızca sahip verir ve yalnızca `member.manage` yetkisi olan üyeye (yönetici).
5. **Her açılışta ServerHelm parolası istenir.** Açık kalmış uygulama veya çalınmış token yetmez.
6. **İçerik hiçbir yerde saklanmaz.** Yazılan ve görünen metin veritabanına, loga, denetim kaydına veya telefona yazılmaz; `sudo` parolası da bu akıştan geçer.

## Riskler
| Risk | Önlem | Kalan |
|---|---|---|
| Telefon çalınır | Uygulama kilidinden ayrı olarak ServerHelm parolası, `sudo` için Linux parolası | İkisini de bilen kişi root olur |
| Yönetici yetkisini kötüye kullanır | Yetkiyi yalnızca sahip verir, açılış ve kapanış denetime yazılır | Linux parolasını da bilen yöneticiye **sınır konamaz**: dosya silebilir, ServerHelm'i kaldırabilir, kendine kalıcı erişim açabilir. Yetkisi sonradan kapatılsa da açtığı erişim kalır |
| Terminali olan iki kişi aynı Linux kullanıcısını kullanır | Yetkiyi yalnızca sahip verir | Biri, kullanıcının `~/.bashrc` gibi dosyalarını değiştirip diğerinin yazacağı `sudo` parolasını ele geçirebilir. Terminal verilen kişi, parola söylenmese de root olabilecek biri sayılmalıdır |
| Backend ele geçirilir | Terminal her sunucuda ayrıca açılır, root parolası backend'de durmaz | Saldırgan, terminali açık sunuculara seçilen kullanıcıyla ulaşır ve akıştan geçen `sudo` parolasını görebilir. Akış uçtan uca şifreli değildir |
| Seçilen kullanıcı parolasız root olabilir | `enable`, parolasız `sudo` kuralını ve `docker`, `lxd`, `incus-admin` grubu üyeliğini bulursa uyarır, ayrıca onay ister | Onaylanırsa `sudo` parolası koruma sağlamaz: `docker` grubundaki kullanıcı konteyner üzerinden root olabilir |

## Sunucu tarafı (ajan kulvarı)
### Komutlar
| Komut | Ne yapar |
|---|---|
| `sudo serverhelm-agent terminal enable [--user AD]` | Kullanıcıyı denetler, uyarıları gösterir, onay alır; anahtar ister, servisi kurup başlatır |
| `sudo serverhelm-agent terminal disable` | Servisi durdurup siler, anahtarı iptal eder. Backend'e ulaşılamasa da yerelde kapanır |
| `serverhelm-agent terminal status` | Açık mı, hangi kullanıcıyla |

- `--user` yoksa `SUDO_USER` kullanılır. O da yoksa veya `root` ise hata verir. `root` (uid 0), var olmayan kullanıcı ve girişe kapalı kabuk (`nologin`, `false`) reddedilir.
- Ajan eşleştirilmemişse açılmaz. Zaten açıksa `enable` anahtarı yeniler ve kullanıcıyı değiştirir.
- Onay etkileşimlidir; terminal dışında çalıştırılırsa `--yes` gerekir.
- `install.sh` iki programı da kopyalar, terminali **açmaz**. Güncelleme açık olanı korur ve yeniden başlatır; `--uninstall` onu da siler.

`serverhelm-agent` dış program başlatamadığı için `enable` ve `disable`, servis işini systemd'nin D-Bus arabirimiyle yapar.

### Servis
`/etc/systemd/system/serverhelm-terminal.service`, `User=` seçilen kullanıcıdır. Anahtar `StateDirectory=serverhelm-terminal` içinde, o kullanıcıya ait `0600` dosyadadır. `NoNewPrivileges` **kullanılamaz** (`sudo` çalışmaz); ajanınkinde kalır.

- Kabuk, kullanıcının `passwd` kaydındaki programdır; giriş kabuğu olarak, ev klasöründe, `TERM=xterm-256color` ile ve gerçek bir PTY'de açılır. PTY'de `iutf8` açıktır; yoksa silme tuşu Türkçe harfin yarısını silerdi. Ortam değişkenlerine anahtar ve servis ayarı geçmez.
- Oturum bitince kabuğun bütün süreç grubu kapatılır (önce `SIGHUP`, 5 sn sonra `SIGKILL`). `sudo` ile root olan süreçler `SIGKILL` almaz; `SIGHUP`'ı PTY kapanınca çekirdekten alırlar.
- Süreç başlatma yalnızca `agent/cmd/terminal` ve `agent/internal/shell` içinde serbesttir. Politika testi başka yerde, ayrıca `cmd/agent` bağımlılıklarında bulursa düşer.

## Bağlantı
```
Mobil ══ WSS ══► Backend ◄══ WSS ══ serverhelm-terminal ── PTY ── kabuk
```
Sunucuda yine port açılmaz: program dışarı bağlanır. WebSocket yalnızca terminal akışında kullanılır; komut ve telemetri long-polling ile kalır.

1. Mobil `POST /servers/{id}/terminal` ile parolayı gönderir. Backend yetkiyi, parolayı ve sınırları denetler, oturumu bellekte açar.
2. Bekleyen `terminal/poll` isteği uyanır, program oturumun akışına bağlanır.
3. Mobil aynı oturumun akışına bağlanır. İki taraf da 30 sn içinde bağlanmazsa oturum `not_connected` ile biter.
4. Backend iki akışı birbirine aktarır.

**Mesajlar:** ikili mesaj ham terminal baytıdır, iki yönde de. Metin mesajı JSON'dur:

| Mesaj | Yön | Anlamı |
|---|---|---|
| `{"type":"resize","cols":80,"rows":24}` | mobil → sunucu | Ekran boyutu; ilk mesaj budur. 2-500 arası |
| `{"type":"ready"}` | sunucu → mobil | Kabuk açıldı |
| `{"type":"closed","reason":"…"}` | backend → iki taraf | Son mesaj, ardından akış kapanır |

`reason`: `exit` (kabuk bitti) · `closed_by_user` · `idle` · `max_duration` · `access_revoked` · `server_offline` · `connection_lost` · `not_connected` · `replaced` · `server_error`.

| Sınır | Değer |
|---|---|
| Boşta kalma (kullanıcı hiçbir şey yazmazsa) | 10 dk |
| En uzun oturum | 4 saat |
| Kullanıcı başına sunucuda oturum | 1; yenisi eskisini `replaced` ile kapatır |
| Sunucu başına oturum | 3 |
| Mesaj boyutu | 64 KB |
| Yavaş alıcı için ara bellek | yön başına 256 KB; dolunca karşı taraf bekletilir, veri atılmaz |
| Ping | 30 sn; 60 sn yanıt yoksa `connection_lost` |

- **Yetki oturum boyunca denetlenir:** en geç 10 sn'de bir üyelik, `terminal.open`, hesap durumu, oturum ailesi ve ajanın iptali yeniden okunur; biri düşerse `access_revoked`. Access token'ın süresinin dolması açık oturumu kapatmaz.
- Bağlantı koparsa oturum biter ve kabuk kapanır; yeniden bağlanma yoktur. Uzun iş için `tmux` gibi bir araç kullanılır.
- Backend yeniden başlarsa bütün oturumlar kapanır.

## Backend sözleşmesi
### Yetki (06'ya taşınır)
| Kod | Kapsadığı | Ayarlanabilir |
|---|---|---|
| `terminal.open` | Sunucuda terminal açma | evet, yalnızca sahip verir ve yalnızca `member.manage` ile birlikte |

- Hiçbir ön ayarda yoktur; Yönetici seçilince de kapalıdır. Matris: Sahip ✅, diğerleri ❌.
- `member.manage` kapanınca, ön ayar değişince veya üye çıkarılınca `terminal.open` da kapanır.
- Terminal, ayrıntılı yetkilerin üstündedir: sunucuda terminali olan kişi, uygulamada kapalı olan bir işi oradan yapabilir.
- **Hız sınırı:** kullanıcı başına 5 hatalı parola/15 dk ve 20 açılış/saat.

### Nesneler (11'e taşınır)
- `Server.capabilities`, yetkisi olana `terminal.open` içerir.
- `Server.terminal`: `disabled` (sunucuda açılmamış) · `offline` (program bağlı değil) · `ready`. Yetkisi olmayana `null`.
- `MemberPermissions.terminal`: `{ "allowed": false, "can_change": true }`. `can_change` yalnızca sahipte `true`'dur. **`grants` ve `grantable` on kodla kalır**: eski uygulama sürümleri bilmedikleri kodu okuyamaz ve geri gönderemez.
- `PUT …/permissions` gövdesinde isteğe bağlı `terminal: bool`. Alan yoksa değer değişmez. `member.manage` yokken `true` → 422 `validation_failed`; sahip olmayan değiştirirse 403 `permission_ceiling`.

### Uçlar (11'e taşınır)
| Uç | İzin | Gövde | Yanıt |
|---|---|---|---|
| `POST /servers/{id}/terminal` | `terminal.open` | `{password}` | 201 `{session_id, expires_at}` · 401 `invalid_credentials` · 409 `terminal_disabled`, `terminal_offline`, `terminal_limit` · 429 |
| `GET /terminal/{session_id}/stream` | oturumu açan | WebSocket | 101 · 404 `not_found` (başkasının veya bitmiş oturum) |

| Uç | Kimlik | Gövde | Yanıt |
|---|---|---|---|
| `POST /terminal/enable` | ajan | - | 201 `{terminal_token: "shtrm_…"}`; eski anahtar geçersiz olur |
| `POST /terminal/disable` | ajan | - | 204; açık oturumlar kapanır |
| `GET /terminal/poll` | terminal | - | 25 sn'ye kadar bekler; 200 `{sessions: [{id}]}` |
| `GET /terminal/{session_id}/stream` | terminal | WebSocket | 101 · 404 |

- `shtrm_` anahtarı yalnızca son iki uçta geçerlidir; ajan anahtarı orada, terminal anahtarı diğer uçlarda 401 alır. Sunucu silinince, ajan iptal edilince veya yeniden eşleştirilince geçersiz olur; terminal sunucuda yeniden açılır.
- Mobil akışta da `Authorization` başlığı kullanılır; token adrese yazılmaz.
- Program son 90 sn içinde `poll` yapmadıysa `offline` sayılır.

### Şema (04'e taşınır)
`agents`: `terminal_token_hash?` (SHA-256, benzersiz) · `terminal_enabled_at?` · `terminal_last_seen_at?`. `permissions`'a `terminal.open`. Yeni tablo yoktur: açık oturum bellekte, geçmişi denetim kaydındadır.

### Denetim (denetim tablosuna taşınır)
| Kod | `result` | `target_type` | `metadata` |
|---|---|---|---|
| `terminal.enabled`, `terminal.disabled` | success | `agent` | `name` (sunucu adı) |
| `terminal.opened` | success | `server` | `name`, `session_id` |
| `terminal.closed` | success | `server` | `name`, `session_id`, `reason`, `duration_s` |
| `terminal.denied` | denied | `server` | `name`, `reason` (`forbidden`, `password`) |

- `enabled` ve `disabled` kayıtlarında kişi yoktur; işlem sunucuda yapılmıştır.
- Yetki değişikliği `member.permissions_changed` içinde `terminal.open` anahtarıyla yazılır.
- Backend çökerse o anki oturumların `closed` kaydı yazılmaz; `opened` tek başına kalır.

### Metinler (18'e taşınır)
| Kod | Metin |
|---|---|
| `invalid_credentials` (bu uçta) | Parola hatalı. |
| `terminal_disabled` | Bu sunucuda terminal açılmamış. |
| `terminal_offline` | Sunucudaki terminal programı bağlı değil. |
| `terminal_limit` | Bu sunucuda en çok 3 terminal açık olabilir. |

| Denetim | Cümle |
|---|---|
| `terminal.enabled` / `terminal.disabled` | Terminal sunucuda açıldı / kapatıldı |
| `terminal.opened` | {aktör}, terminale bağlandı |
| `terminal.closed` | {aktör}, terminal oturumunu bitirdi ({süre}) |
| `terminal.denied` | {aktör}, terminal açmayı denedi: {yetkisi yok / parola hatalı} |

## Mobil
Aşağıdakiler davranıştır; yerleşim ve metinler [17](17-ekran-ayrintilari.md#31-terminal)'dedir.

### 31. Terminal, `/servers/:id/terminal`
- **Giriş:** ekran 6'da Konsol'un altında "Terminal" satırı; yalnızca `terminal.open` varsa. Değer: `ready` "Tam erişim" · `offline` "Bağlı değil" · `disabled` "Kapalı".
- **`disabled`:** ne işe yaradığı, riskin tek cümlesi ve kopyalanabilir komut: `sudo serverhelm-agent terminal enable`. Uygulamada açma düğmesi yoktur.
- **Parola sayfası:** "Terminali aç" · "{sunucu} üzerinde tam erişim açılır. Devam etmek için ServerHelm parolanı yaz." · Parola · **Bağlan**. Parola saklanmaz; biyometrik kısayol yoktur.
- **Terminal:** tam ekran, alt menü yok. Üst bar: geri (kapatır) · sunucu adı · Yapıştır. Seçim varken Kopyala. Altta tuşlar: Esc, Tab, Ctrl (sonraki tuşa kadar basılı kalır), Ctrl+C, oklar, `/`, `-`, `|`, `~`. Yazı boyutu iki parmakla değişir. Klavyede öneri, düzeltme ve öğrenme kapalıdır.
- **Renk:** arka plan ve yazı temadan; 16 ANSI rengi açık ve koyu temada okunur kontrastta.
- **Çıkış:** geri tuşu "Terminal kapatılsın mı?" · "Çalışan işlem durur." diye sorar.
- **Arka plan:** 2 dk açık kalır, sonra kapanır. Bu sürede "Terminal açık" · "2 dakika içinde dönmezsen kapanır." bildirimi durur (uygulama bildirimleri kapalıysa görünmez, bağlantı yine korunur); Android yoksa interneti birkaç saniyede keser. Son uygulamalar görüntüsünde içerik gizlenir ve ekran görüntüsü alınamaz.
- **Bitince:** son çıktı yerinde kalır, altında neden ve **Yeniden bağlan** (parola yine istenir). Ekrandan çıkınca bellekten silinir; geçmiş en çok 5.000 satırdır.

| `reason` | Metin |
|---|---|
| `exit`, `closed_by_user` | Oturum kapandı. |
| `idle` | 10 dakika işlem yapılmadığı için kapandı. |
| `max_duration` | 4 saatlik süre doldu. |
| `access_revoked` | Terminal yetkin kaldırıldı. |
| `server_offline`, `not_connected` | Sunucuya ulaşılamadı. |
| `connection_lost` | Bağlantı koptu. |
| `replaced` | Terminal başka bir yerde açıldı. |
| `server_error` | Terminal açılamadı. |

### 13. Üye yetkileri
"Üyeler" grubunda, "Üyeleri yönet"in altında **Terminal** ("Sunucuda her komutu çalıştırabilir"). `member.manage` kapalıyken kapalı ve soluktur. `can_change = false` ise kilitli, "Yalnızca sahip verebilir". Açarken onay: "{ad} için terminal açılsın mı?" · "Sunucuda her komutu çalıştırabilir ve Linux parolanı ele geçirip tam yönetici olabilir. Yalnızca tam güvendiğin kişiye aç. Yetkiyi sonra kapatman, o sırada açtığı erişimi geri almaz." · Vazgeç / Aç (Danger). Kayıt yine **Kaydet** ile yapılır.

### 28 ve 30
- Yardım'a soru: "Terminali nasıl açarım?" · "Sunucunda `sudo serverhelm-agent terminal enable` komutunu çalıştır. Sonra sunucu sayfasında Terminal'e dokun ve ServerHelm parolanı yaz."
- Gizlilik politikasına (19) madde: "Terminal: yazdıkların ve ekranda görünenler ServerHelm sunucusundan geçer ama saklanmaz. Yalnızca kimin ne zaman bağlandığı kaydedilir."

## Testler
- **Yetki:** sahip, yetkili ve yetkisiz yönetici, operatör, izleyici, üye olmayan (404); yetkiyi yönetici veremez; `member.manage`'sız verilemez; `member.manage` kapanınca düşer.
- **Kimlik:** yanlış parola ve sınırı; başkasının oturumuna bağlanma 404; ajan ve terminal anahtarlarının ters kullanımı 401.
- **Akış:** bayt bozulmadan iki yön, bozuk UTF-8 dahil; `resize`; yavaş alıcıda veri kaybı yok; her `reason`; yetki kaldırılınca en geç 10 sn'de kapanma.
- **Sızıntı:** akıştan geçen örnek parola loglarda, veritabanında ve denetim kaydında yok.
- **Ajan:** `serverhelm-agent` süreç başlatamaz (politika testi); `root` kullanıcı reddi; oturum bitince kabuk ve çocukları kapanır; kabuğun ortamında anahtar yok.
- **Gerçek sunucu:** `sudo` parola sorar, `nano` ve `htop` çizilir, Türkçe karakterler doğrudur, Cloudflare Tunnel üzerinden 30 dk açık kalır.

## Kapsam dışı
Dosya aktarma, oturum kaydı ve izleme, birden çok sekme, kopan oturuma dönme, root olarak açma, uçtan uca şifreleme, WebSocket'in başka işlerde kullanılması.
