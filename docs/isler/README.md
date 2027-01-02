# İş Paketleri

Projenin tamamı bu 47 pakete bölünmüştür. **Ana kaynak bu klasördür**; GitHub issue'ları aynı metnin kopyasıdır, okunmaları gerekmez. Aşamalar ve gerekçe: [10 - Yol Haritası](../10-yol-haritasi.md).

## Nasıl ilerlenir
1. [AGENTS.md](../../AGENTS.md)'yi, sonra paketin dosyasını ve "Önce oku" listesini oku.
2. Paketin **bütün** bağımlılıkları `main`'de değilse başlama.
3. Yapılacaklar'ı uygula, Bitti ölçütü'nü tek tek doğrula.
4. Birleştirme commit'inin veya PR'ın başlığı paket kimliğini içerir: `feat(backend): … [B-5]`. Bir paketin bitip bitmediği böyle anlaşılır:

```bash
git log main --oneline --fixed-strings --grep "[B-5]"
```

**Tek agent ile sıra:** T-1 → T-2 → B-1 → B-2 → B-3 → B-4 → B-5 → B-6 → B-7 → B-8 → B-9 → B-10 → A-1 → A-2 → A-3 → A-4 → A-5 → A-6 → M-1 → M-2 → M-3 → M-4 → M-5 → M-9 → M-6 → M-7 → M-8 → E-1 → M-10 → E-2 → E-3

**2-3 agent ile:** T-1 ve T-2 bittikten sonra Backend, Ajan ve Mobil kulvarları aynı anda ilerler; bir kulvarda aynı anda tek agent çalışır.

**P-1 yalnızca insan tarafından yapılır** (hesap açma, anahtar üretme). Repoda iz bırakmaz; bittiğini proje sahibine sor. Ubuntu maddesi A-2'den, kalanı E-2'den önce gerekir. Diğer paketler P-1'i beklemeden kodlanabilir.

## Temel (sırayla)
| Paket | İş | Bağımlı |
|---|---|---|
| [T-1](T-1-skeleton.md) | Depo iskeleti ve yerel geliştirme ortamı | - |
| [T-2](T-2-ci.md) | CI iş akışları ve sır taraması | T-1 |

## Backend
| Paket | İş | Bağımlı |
|---|---|---|
| [B-1](B-1-schema.md) | Veritabanı şeması, roller ve geliştirme seed'i | T-2 |
| [B-2](B-2-http-core.md) | Ortak HTTP katmanı | T-2 |
| [B-3](B-3-auth.md) | Kimlik: kayıt, giriş, e-posta doğrulama, parola | B-1, B-2 |
| [B-4](B-4-authorizer.md) | Authorizer, denetim yazıcısı ve sunucu yönetimi | B-3 |
| [B-5](B-5-pairing.md) | Eşleştirme, heartbeat ve çevrimdışı tespiti | B-4 |
| [B-6](B-6-members.md) | Üyeler, servis izinleri, davetler ve bağlantı sayfaları | B-4 |
| [B-7](B-7-commands.md) | Servis senkronu, komut kuyruğu ve log | B-5 |
| [B-8](B-8-telemetry.md) | Metrik alma, özet, grafik ve temizlik işi | B-5 |
| [B-9](B-9-alerts.md) | Uyarı motoru, bildirimler ve push | B-7, B-8 |
| [B-10](B-10-reports.md) | Denetim kaydı listeleme ve raporlar | B-6, B-7, B-9 |
| [B-11](B-11-service-groups.md) | Servis grubu alanı | B-7 |
| [B-12](B-12-member-permissions.md) | Üye bazlı yetkiler | B-11 |
| [B-13](B-13-account-deletion.md) | Hesap silme ve denetim kaydının saklama süresi | B-12 |
| [B-14](B-14-terminal.md) | Terminal: yetki, oturum ve akış | B-12 |
| [B-15](B-15-system-info.md) | Sistem bilgisini alma ve sunma | B-8 |

## Ajan
| Paket | İş | Bağımlı |
|---|---|---|
| [A-1](A-1-agent-core.md) | Ajan çekirdeği: API istemcisi, eşleştirme, heartbeat | T-2 |
| [A-2](A-2-agent-metrics.md) | Metrik toplama ve tampon | A-1 |
| [A-3](A-3-agent-docker.md) | Docker servis senkronu | A-1 |
| [A-4](A-4-agent-commands.md) | Komut yürütme | A-3 |
| [A-5](A-5-agent-sim.md) | Ajan simülatörü | A-1 |
| [A-6](A-6-agent-install.md) | Kurulum betiği ve systemd | A-2, A-4 |
| [A-7](A-7-agent-add.md) | Tek komutla servis paylaşma | A-6 |
| [A-8](A-8-agent-groups.md) | Compose proje adını bildirme | A-7 |
| [A-9](A-9-terminal.md) | Terminal programı ve sunucuda açma | A-8, B-14 |
| [A-10](A-10-system-info.md) | Sistem bilgisini toplama | A-8 |

## Mobil
| Paket | İş | Bağımlı |
|---|---|---|
| [M-1](M-1-design-system.md) | Tema ve ortak bileşenler | T-2 |
| [M-2](M-2-app-core.md) | Ağ katmanı, modeller, sahte API ve yönlendirme | T-2 |
| [M-3](M-3-auth-screens.md) | Kimlik ekranları | M-1, M-2 |
| [M-4](M-4-servers.md) | Genel, sunucu listesi, ekleme ve detay | M-3 |
| [M-5](M-5-services.md) | Metrik grafikleri, servis listesi ve servis detayı | M-4 |
| [M-9](M-9-new-look.md) | Yeni görünüm ve performans (M-6'dan önce) | M-5 |
| [M-6](M-6-sharing.md) | Üyeler, servis izinleri ve davet | M-9 |
| [M-7](M-7-alerts-settings.md) | Uyarılar, bildirimler, ayarlar ve FCM | M-9 |
| [M-8](M-8-reports-audit.md) | Raporlar ve denetim kaydı | M-9 |
| [M-10](M-10-console.md) | Konsol (E-1'den sonra) | E-1 |
| [M-11](M-11-service-groups.md) | Gruplu servis listesi ve toplu başlatma | B-11 |
| [M-12](M-12-member-permissions.md) | Üyeler ve üye yetkileri ekranları | B-12, M-11 |
| [M-13](M-13-home-sections.md) | Genel ekranında sunucu bölümleri | M-12 |
| [M-14](M-14-app-update.md) | Yeni sürüm bildirimi | M-13 |
| [M-15](M-15-info-pages.md) | Tanıtım, yardım, hakkında ve yasal sayfalar | M-14 |
| [M-16](M-16-account-deletion.md) | Uygulamadan hesap silme | B-13, M-15 |
| [M-17](M-17-terminal.md) | Terminal ekranı ve yetkisi | A-9, M-15 |
| [M-18](M-18-home-widgets.md) | Ana ekran widget'ları | M-15 |
| [M-19](M-19-opening.md) | Açılış ekranı | M-18 |
| [M-20](M-20-system-info.md) | Ping, pil ve Sistem bölümü | B-15, M-19 |
| [M-21](M-21-customization.md) | Arayüzü kişiselleştirme | M-17, M-20 |

## Proje sahibi
| Paket | İş | Bağımlı |
|---|---|---|
| [P-1](P-1-accounts.md) | Proje sahibinin hazırlıkları: WSL, Firebase, Cloudflare Tunnel, e-posta | - |

## Birleştirme (sırayla)
| Paket | İş | Bağımlı |
|---|---|---|
| [E-1](E-1-integration.md) | Uçtan uca birleştirme | B-10, A-5, A-6, M-5, M-6, M-7, M-8, M-9 |
| [E-2](E-2-release.md) | Yayın | E-1, M-10, P-1 |
| [E-3](E-3-demo.md) | Demo senaryosu provası | E-2 |
