# 01 - Proje Genel Bakış

## Tek cümle
ServerHelm, ev ve küçük ekip sunucularını mobilden izlemek ve **en az yetki prensibiyle** paylaşarak yönetmek için geliştirilen kumanda uygulamasıdır.

## Problem
Ev sunucusu (oyun sunucuları, kendi uygulamaları, medya) arkadaş ve aile ile paylaşılmak istenir. Mevcut mobil sunucu uygulamalarının önemli kısmı SSH bilgisiyle çalışır: uygulamaya erişen kişi sunucuya tam erişir. Ayrıca sunucuyu internete açmak ya da VPN kurmak gerekebilir.

## Çözüm
- Sunucuda çalışan **Go ajanı yalnızca dışarı doğru bağlanır**; port açmak gerekmez.
- Kullanıcıya shell verilmez. Yalnızca **izin verilmiş eylemler** yapılır: belirli bir servisi başlat, durdur, yeniden başlat, logunu oku.
- Ajan yalnızca sunucu sahibinin **paylaştığı** Docker konteynerlerini bildirir: `serverhelm.enable=true` etiketli ya da sunucuda `serverhelm-agent add` ile eklenmiş olanlar.
- Yetki **üye bazlıdır** ve backend'de uygulanır: rol bir ön ayardır, her yetki ayrıca açılıp kapatılır, servis yetkileri tek tek servis seçilerek de verilir.
- Yapılan ve **reddedilen** her eylem denetim kaydına düşer.
- Ajan eşleştirme **QR veya kodla**, üye ekleme **süreli davet linki veya kodla** yapılır.

## Rakiplerden farkı
Fark özelliklerde değil, **güvenlik ve paylaşım modelindedir**. İzleme, Docker başlat/durdur ve push bildirimi rakiplerde de vardır; fark olarak sunulmaz. "İlk" ya da "eşsiz" iddiasında bulunulmaz.

## Roller
| Rol | Kod | Kimdir |
|---|---|---|
| Sahip | `owner` | Sunucuyu ekleyen kişi. Sunucu başına tam bir tane |
| Yönetici | `admin` | Sahibin yetkilendirdiği yardımcı |
| Operatör | `operator` | Servisleri yöneten, uyarıları onaylayan kişi |
| İzleyici | `viewer` | Yalnızca durumu gören kişi |

Rol, üyeye verilecek yetkilerin **ön ayarıdır**; sahip dışındaki üyelerde yetkiler tek tek değiştirilebilir ([06](06-kimlik-ve-yetki.md#yetkilendirme-modeli)). Rol **sunucu bazlıdır**: aynı kişi bir sunucuda sahip, diğerinde izleyici olabilir. Kullanıcının genel bir rolü yoktur.

## Kapsam
### v1 (ilk sürüm)
Hesap (kayıt, giriş, e-posta doğrulama, parola sıfırlama), ajan ve eşleştirme, telemetri, servisler, komut kuyruğu, roller/izinler/davet, uyarılar ve push, raporlar, denetim kaydı. **26 mobil ekran** ([05](05-ui-ux.md)), **29 tablo** ([04](04-veritabani.md)).

### v2 (ilk sürümde yapılmaz)
Zamanlanmış görevler, yedek takibi, oyuncu sayısı, AI özeti. Tabloları v1 migration'ında yer alır; **uç, ekran ve iş mantığı yazılmaz**.

### Kapsam dışı
Keyfi shell/terminal (ekran 26'daki konsol yalnızca izinli servis komutlarını çalıştırır), dosya yöneticisi, iOS, web paneli, çoklu bulut sağlayıcı yönetimi, sahiplik devri, hesap silme, doğrulanmış e-postayı değiştirme, bir sunucuya birden fazla ajan.

## Teknoloji
| Katman | Seçim |
|---|---|
| Mobil | Flutter (Android 10+, API 29) · Riverpod · go_router · dio |
| Backend | Go · chi · pgx + sqlc · golang-migrate |
| Ajan | Go · Docker Engine API · gopsutil |
| Veri | PostgreSQL |
| Push | Firebase Cloud Messaging (FCM) |
| E-posta | SMTP (geliştirmede Mailpit) |
| Yayın | Docker Compose + Cloudflare Tunnel ([12](12-kurulum-ve-yayin.md)) |

## Başarı ölçütleri
- Ödev: en az 15 tablo (29), en az 15 ekran (26), çevrimiçi backend, kimlik doğrulama, backend'de yetkilendirme, çoklu rol, Android'de çalışma, PDD dokümantasyonu.
- Ürün: [05](05-ui-ux.md#demo-senaryosu) içindeki demo senaryosu baştan sona hatasız çalışır.
