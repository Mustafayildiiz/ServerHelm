# Agent Yönergesi

ServerHelm: ev sunucularını mobilden izleme ve yetki bazlı paylaşma uygulaması. Go backend + Go ajan + Flutter mobil, tek depo.

## İşe başlamadan
1. Issue'yu ve içindeki belge bağlantılarını oku. Belge dizini: [docs/README.md](docs/README.md).
2. Her kod işinde ayrıca [08 - Kodlama Standartları](docs/08-kodlama-standartlari.md) ve [09 - Test Stratejisi](docs/09-test-stratejisi.md) okunur.
3. Issue'nun bağımlı olduğu işler `main`'de değilse başlama, bildir.

## Paralel çalışma kuralları
- Her issue kendi dalında yapılır: `feat/<paket>-<kısa-ad>` (ör. `feat/b5-pairing`). `main`'e doğrudan commit yok.
- Yalnızca kendi kulvarının dosyalarına dokun. Başka kulvarda değişiklik gerekiyorsa yapma, issue'ya yaz.

| Kulvar | Dosyalar |
|---|---|
| **T** Temel | Kök dosyalar, `.github/`, ilk iskelet |
| **B** Backend | `backend/`, `deploy/docker-compose*.yml`, `.env.example` |
| **A** Ajan | `agent/`, `deploy/agent/` |
| **M** Mobil | `mobile/` |

- **Belge değişikliği:** [04 şema](docs/04-veritabani.md), [06 yetki](docs/06-kimlik-ve-yetki.md) ve [11 API](docs/11-api-sozlesmesi.md) ortak sözleşmedir; kod PR'ında değişmez. Eksik veya hatalıysa dur, öneriyi issue'ya yaz; onaylanırsa ayrı bir belge PR'ı ile değişir. Diğer belgelerde kendi işinle ilgili düzeltmeyi aynı PR'da yapabilirsin.
- `docs/15-prompt-kayit-defteri.md` dosyasını değiştirme.

## Değişmez kurallar
- Yetki kararı yalnızca backend'de, yalnızca `Authorizer` ile. Üye değilse 404, izinsizse 403.
- Ajan keyfi komut çalıştırmaz; `os/exec` yasak; yalnızca `serverhelm.enable=true` etiketli konteyner.
- Parola, token ve kodlar yalnızca hash'li saklanır; loga, denetim kaydına, repoya yazılmaz.
- Gerçek alan adı, anahtar, `.env`, `.env.production`, `google-services.json`, `fcm.json` commit edilmez.
- V2 özellikleri (zamanlanmış görev, yedek, oyuncu sayısı, AI) yapılmaz.
- Dış hesap açma, ücretli servis kullanma, DNS değiştirme.

## Belirsizlik
Belgelerde yanıt yoksa varsayımla ilerleme: soruyu issue'ya yaz ve bekle. Küçük bir uygulama ayrıntısıysa en basit seçeneği uygula ve PR'da belirt.

## Commit ve PR
- Conventional Commits, küçük ve tek amaçlı commit.
- **Hiçbir yapay zekâ aracı yazar, ortak yazar veya katkıcı olarak eklenmez.** Commit ve PR metninde `Co-Authored-By`, "Generated with …" veya oturum bağlantısı bulunmaz. Git kimliği değiştirilmez.
- PR açıklaması: ne değişti, hangi FR'ler, nasıl test edildi (komut ve sonuç), bilinen eksikler. `Closes #<no>` eklenir.
- Testi çalıştırmadan "tamamlandı" deme; çalıştıramadıysan nedenini yaz.
