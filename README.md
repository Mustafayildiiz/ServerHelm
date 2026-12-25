# ServerHelm

Ev ve küçük ekip sunucularını mobilden izlemek ve **en az yetki prensibiyle** paylaşarak yönetmek için kumanda uygulaması.

- Sunucudaki ajan yalnızca dışarı bağlanır; port açmak gerekmez.
- Kullanıcıya shell verilmez; yalnızca izin verilen servisi başlatır, durdurur, yeniden başlatır veya logunu okur.
- Yetki sunucu bazlı rol ve servis bazlı izinle backend'de uygulanır.
- Yapılan ve reddedilen her eylem denetim kaydına düşer.

**Durum:** Geliştirme sürüyor. Backend tamamlandı; ajanda metrik toplama ve kurulum, mobilde yeni görünüm ile paylaşım, uyarı ve rapor ekranları sırada. Henüz yayımlanmadı.

## Depo
| Klasör | İçerik |
|---|---|
| `backend/` | Go API, PostgreSQL |
| `agent/` | Go sunucu ajanı ve simülatör |
| `mobile/` | Flutter Android uygulaması |
| `deploy/` | Docker Compose; ajan kurulumu *(planlandı)* |
| [`docs/`](docs/README.md) | Gereksinim, mimari, API, veritabanı, ekranlar, metinler, test |
| [`docs/isler/`](docs/isler/README.md) | 31 iş paketi, sırası ve bağımlılıkları |
| [`design-system/`](design-system/serverhelm/MASTER.md) | Tasarım sistemi |

- Tasarım: [ekranlar](docs/17-ekran-ayrintilari.md) · [Figma (isteğe bağlı)](https://www.figma.com/design/HO6KAaGIDyMeHg2buz5Tcj)
- Kurulum: [docs/12-kurulum-ve-yayin.md](docs/12-kurulum-ve-yayin.md)
- Katkı ve agent kuralları: [AGENTS.md](AGENTS.md)

Geliştirici: Mustafa Yıldız
