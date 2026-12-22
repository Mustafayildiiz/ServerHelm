# ServerHelm

Ev ve küçük ekip sunucularını mobilden izlemek ve **en az yetki prensibiyle** paylaşarak yönetmek için kumanda uygulaması.

- Sunucudaki ajan yalnızca dışarı bağlanır; port açmak gerekmez.
- Kullanıcıya shell verilmez; yalnızca izin verilen servisi başlatır, durdurur, yeniden başlatır veya logunu okur.
- Yetki sunucu bazlı rol ve servis bazlı izinle backend'de uygulanır.
- Yapılan ve reddedilen her eylem denetim kaydına düşer.

**Durum:** Tasarım ve belgeler tamam, geliştirme başlamadı.

| Klasör | İçerik |
|---|---|
| `backend/` | Go API, PostgreSQL *(planlandı)* |
| `agent/` | Go sunucu ajanı ve simülatör *(planlandı)* |
| `mobile/` | Flutter Android uygulaması *(planlandı)* |
| `deploy/` | Docker Compose, ajan kurulumu *(planlandı)* |
| [`docs/`](docs/README.md) | Gereksinim, mimari, API, veritabanı, test |
| [`design-system/`](design-system/serverhelm/MASTER.md) | Tasarım sistemi |

- Tasarım: [Figma - ServerHelm Mobil UI](https://www.figma.com/design/HO6KAaGIDyMeHg2buz5Tcj)
- Kurulum: [docs/12-kurulum-ve-yayin.md](docs/12-kurulum-ve-yayin.md)
- Katkı ve agent kuralları: [AGENTS.md](AGENTS.md)

Geliştirici: Mustafa Yıldız
