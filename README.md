# ServerHelm

Ev ve küçük ekip sunucularını telefondan izlemek ve **en az yetki prensibiyle** paylaşarak yönetmek için kumanda uygulaması.

<img src="docs/ekranlar/03-dikey.png" width="200" alt="Genel ekranı"> <img src="docs/ekranlar/06-dikey.png" width="200" alt="Sunucu detayı"> <img src="docs/ekranlar/07-dikey.png" width="200" alt="Metrik grafikleri"> <img src="docs/ekranlar/31-dikey.png" width="200" alt="Terminal">

**[Android uygulamasını indir](https://github.com/Mustafayildiiz/ServerHelm/releases/latest/download/ServerHelm.apk)** · [Bütün sürümler](https://github.com/Mustafayildiiz/ServerHelm/releases)

## Neler yapar
- **İzleme:** CPU, RAM, disk, sıcaklık, ağ hızı, ping, güç ve pil durumu; geçmiş grafikleri ve raporlar.
- **Servisler:** Paylaşılan Docker konteynerlerini başlatma, durdurma, yeniden başlatma ve log okuma; Compose projesini tek dokunuşla başlatma.
- **Paylaşma:** Süreli davet bağlantısı veya koduyla üye ekleme; rol ön ayarları ve tek tek açılıp kapanan yetkiler.
- **Uyarılar:** Eşik kuralları, telefona bildirim, sessiz saatler.
- **Terminal:** Sahip ve izin verdiği yönetici için gerçek Linux terminali. Yalnızca sahibin sunucuda ayrıca açmasıyla çalışır.
- **Ana ekran widget'ları:** Sunucu, servisler ve uyarılar.
- **Hesap:** Uygulamadan hesap silme, yardım sayfası, gizlilik politikası ve kullanım şartları.

## Güvenlik modeli
- Sunucudaki ajan yalnızca dışarı bağlanır; port açmak gerekmez.
- Üyeye kabuk verilmez; yalnızca izin verilen işlemi yapar. Tek istisna [terminaldir](docs/20-terminal.md).
- Yetki kararı yalnızca backend'de verilir.
- Yapılan ve reddedilen her eylem denetim kaydına düşer.

## Başlarken
1. **Uygulama:** APK'yı telefonuna kur ve hesap aç.
2. **Sunucu:** [Ajanı kur](docs/12-kurulum-ve-yayin.md#ajan-kurulumu-izlenen-sunucu), ardından `sudo serverhelm-agent pair` ile çıkan QR kodu uygulamada okut.
3. **Servis:** `sudo serverhelm-agent add <konteyner>` ile göstermek istediğin konteyneri paylaş.

Kendi backend'ini çalıştırmak için: [yerel geliştirme](docs/12-kurulum-ve-yayin.md#yerel-geliştirme) · [yayın](docs/12-kurulum-ve-yayin.md#yayın)

**Durum:** Yayında, güncel sürüm 1.2.0. Yalnızca Android.

## Depo
| Klasör | İçerik |
|---|---|
| `backend/` | Go API, PostgreSQL |
| `agent/` | Go sunucu ajanı, terminal programı ve simülatör |
| [`mobile/`](mobile/README.md) | Flutter Android uygulaması |
| `deploy/` | Docker Compose, otomatik güncelleme ve ajan kurulumu |
| [`docs/`](docs/README.md) | Gereksinim, mimari, API, veritabanı, ekranlar, metinler, test |
| [`docs/isler/`](docs/isler/README.md) | İş paketleri, sırası ve bağımlılıkları |
| [`design-system/`](design-system/serverhelm/MASTER.md) | Tasarım sistemi |

- Tasarım: [ekranlar](docs/17-ekran-ayrintilari.md) · [Figma (isteğe bağlı, eski sürüm)](https://www.figma.com/design/HO6KAaGIDyMeHg2buz5Tcj)
- Katkı ve agent kuralları: [AGENTS.md](AGENTS.md)

Geliştirici: Mustafa Yıldız
