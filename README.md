# ServerHelm

Ev ve küçük ekip sunucularını mobilden izlemek ve **en az yetki prensibiyle** paylaşarak yönetmek için kumanda uygulaması.

- Sunucudaki ajan yalnızca dışarı bağlanır; port açmak gerekmez.
- Kullanıcıya shell verilmez; yalnızca izin verilen servisi başlatır, durdurur, yeniden başlatır veya logunu okur.
- Yetki sunucu bazlı rol ve servis bazlı izinle backend'de uygulanır.
- Yapılan ve reddedilen her eylem denetim kaydına düşer.

**Durum:** Tasarım ve belgeler tamam, geliştirme başlamadı.

## Projeyi bir yapay zekâ agent'ına yaptırmak
Bu depo, projeyi baştan sona geliştirmek için gereken **her şeyi** içerir: gereksinimler, API, şema, ekran görüntüleri, metinler ve 30 iş paketi. GitHub issue'larına veya Figma'ya erişim gerekmez.

1. Agent'a yalnızca `docs/` klasörünü değil **deponun tamamını** ver (`AGENTS.md` ve `design-system/` de gereklidir).
2. İlk mesaj olarak şunu gönder:

```text
Önce AGENTS.md, docs/README.md ve docs/isler/README.md dosyalarını oku.
Bağımlılıkları main'de tamamlanmış ilk iş paketini seç, hangisi olduğunu söyle ve
yalnızca o paketi yap. "Bitti ölçütü"ndeki her maddeyi çalıştırarak doğrula.
Belgelerde yanıtı olmayan bir karar gerekirse varsayım yapma, bana sor.
```

3. Paket bitince sonucu inceleyip birleştir, aynı mesajla sıradakine geç. Birden çok agent için kulvarlar: [docs/isler](docs/isler/README.md).

**İnsanın yapması gerekenler:** hesap açma ve anahtar üretme ([P-1](docs/isler/P-1-accounts.md)), gerçek telefonla denemeler, PR onayı.

## Depo
| Klasör | İçerik |
|---|---|
| `backend/` | Go API, PostgreSQL *(planlandı)* |
| `agent/` | Go sunucu ajanı ve simülatör *(planlandı)* |
| `mobile/` | Flutter Android uygulaması *(planlandı)* |
| `deploy/` | Docker Compose, ajan kurulumu *(planlandı)* |
| [`docs/`](docs/README.md) | Gereksinim, mimari, API, veritabanı, ekranlar, metinler, test |
| [`docs/isler/`](docs/isler/README.md) | 30 iş paketi, sırası ve bağımlılıkları |
| [`design-system/`](design-system/serverhelm/MASTER.md) | Tasarım sistemi |

- Tasarım: [ekranlar](docs/17-ekran-ayrintilari.md) · [Figma (isteğe bağlı)](https://www.figma.com/design/HO6KAaGIDyMeHg2buz5Tcj)
- Kurulum: [docs/12-kurulum-ve-yayin.md](docs/12-kurulum-ve-yayin.md)
- Katkı ve agent kuralları: [AGENTS.md](AGENTS.md)

Geliştirici: Mustafa Yıldız
