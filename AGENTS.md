# Agent Yönergesi

ServerHelm: ev sunucularını mobilden izleme ve yetki bazlı paylaşma uygulaması. Go backend + Go ajan + Flutter mobil, tek depo.

## İşe başlamadan
1. İş paketini [docs/isler/](docs/isler/README.md) altından seç; dosyasını ve "Önce oku" listesini oku. GitHub issue'su aynı metnin kopyasıdır. Belge dizini: [docs/README.md](docs/README.md).
2. Her kod işinde ayrıca [08 - Kodlama Standartları](docs/08-kodlama-standartlari.md) ve [09 - Test Stratejisi](docs/09-test-stratejisi.md) okunur.
3. Paketin bağımlı olduğu işler `main`'de değilse başlama, bildir. P-1 insan işidir ve repoda iz bırakmaz; bittiğini proje sahibine sor.
4. Figma'ya erişmen gerekmez: ekranlar [17](docs/17-ekran-ayrintilari.md), metinler [18](docs/18-metinler.md), ölçüler [BILESENLER](design-system/serverhelm/BILESENLER.md).

## Paralel çalışma kuralları
- Her paket kendi dalında yapılır: `feat/<paket>-<kısa-ad>` (ör. `feat/b5-pairing`). `main`'e doğrudan commit yok.
- Yalnızca kendi kulvarının dosyalarına dokun. Başka kulvarda değişiklik gerekiyorsa yapma, bildir (bkz. [Belirsizlik](#belirsizlik)).

| Kulvar | Dosyalar |
|---|---|
| **T** Temel | Kök dosyalar, `.github/`, ilk iskelet |
| **B** Backend | `backend/`, `deploy/docker-compose*.yml`, `.env.example` |
| **A** Ajan | `agent/`, `deploy/agent/` |
| **M** Mobil | `mobile/` |

- **Belge değişikliği:** [04 şema](docs/04-veritabani.md), [06 yetki](docs/06-kimlik-ve-yetki.md), [11 API](docs/11-api-sozlesmesi.md) ve [18 metinler](docs/18-metinler.md) ortak sözleşmedir; kod PR'ında değişmez. Eksik veya hatalıysa dur ve öneriyi bildir; onaylanırsa ayrı bir belge PR'ı ile değişir. Diğer belgelerde kendi işinle ilgili düzeltmeyi aynı PR'da yapabilirsin.
- `docs/15-prompt-kayit-defteri.md` dosyasını değiştirme.

## Değişmez kurallar
- Yetki kararı yalnızca backend'de, yalnızca `Authorizer` ile. Üye değilse 404, izinsizse 403.
- Ajan keyfi komut çalıştırmaz; `os/exec` yasak (tek istisna, sunucuda ayrıca açılan `serverhelm-terminal`: [20](docs/20-terminal.md)); yalnızca sunucu sahibinin paylaştığı konteyner (`serverhelm.enable=true` etiketli veya `serverhelm-agent add` ile eklenmiş).
- Parola, token ve kodlar yalnızca hash'li saklanır; loga, denetim kaydına, repoya yazılmaz.
- Gerçek alan adı, anahtar, `.env`, `.env.production`, `google-services.json`, `fcm.json` commit edilmez.
- V2 özellikleri (zamanlanmış görev, yedek, oyuncu sayısı, AI) yapılmaz.
- Dış hesap açma, ücretli servis kullanma, DNS değiştirme.

## Belirsizlik
Belgelerde yanıt yoksa varsayımla ilerleme: soruyu GitHub issue'suna yaz, GitHub kullanılmıyorsa proje sahibine sor ve yanıtı bekle. Küçük bir uygulama ayrıntısıysa en basit seçeneği uygula ve PR'da belirt.

## Commit ve PR
- Conventional Commits, küçük ve tek amaçlı commit.
- **Hiçbir yapay zekâ aracı yazar, ortak yazar veya katkıcı olarak eklenmez.** Commit ve PR metninde `Co-Authored-By`, "Generated with …" veya oturum bağlantısı bulunmaz. Git kimliği değiştirilmez.
- Başlık paket kimliğiyle biter: `feat(backend): add pairing [B-5]`. Paketin bittiği bununla anlaşılır.
- **GitHub kullanılmıyorsa** aynı kurallar yerel dal ve birleştirme commit'i için geçerlidir; PR açıklamasının içeriği birleştirme commit'ine yazılır, [CI adımları](docs/09-test-stratejisi.md#ci-github-actions) yerelde çalıştırılır, birleştirmeyi proje sahibi onaylar.
- PR açıklaması: ne değişti, hangi FR'ler, nasıl test edildi (komut ve sonuç), bilinen eksikler. GitHub'da `Closes #<no>` eklenir.
- Testi çalıştırmadan "tamamlandı" deme; çalıştıramadıysan nedenini yaz.
