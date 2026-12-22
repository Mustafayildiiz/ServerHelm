# [A-3] Docker servis senkronu

**Paket:** A-3 · **Kulvar:** Ajan · **Gereksinimler:** FR-30

**Bağımlı olduğu:** [A-1](A-1-agent-core.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/a3-agent-docker`

**GitHub kopyası (isteğe bağlı):** [#18](https://github.com/Mustafayildiiz/ServerHelm/issues/18)

## Amaç
Yalnızca etiketli konteynerleri backend'e bildirmek.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [Modül: Telemetri](../moduller/telemetri.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [03 Mimari](../03-mimari.md)
- [18 Metinler](../18-metinler.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Resmî Docker Go istemcisi, dar bir arayüz arkasında; testte sahtesi.
- [ ] `serverhelm.enable=true` süzgeci; `serverhelm.name`, `serverhelm.kind` etiketleri; imaj ve bellek limiti (limitsizse `null`).
- [ ] Docker durumu → servis durumu eşlemesi (telemetri tablosu).
- [ ] Tam liste gönderimi: açılışta, Docker olayında (1 sn birleştirme), 60 sn'de bir.
- [ ] Docker'a ulaşılamazsa liste **gönderilmez** (boş liste de), yeniden denenir.
- [ ] `status` çıktısına `Docker` ve `Etiketli konteyner` satırlarını ekle (18 - Ajan terminali).

## Kapsam dışı
- Komut yürütme.

## Bitti ölçütü
- [ ] Etiketsiz konteyner hiçbir istekte görünmüyor.
- [ ] `docker stop` sonrası güncel liste 3 sn içinde gönderiliyor.
- [ ] Docker kapatılıp açılınca akış kendiliğinden toparlanıyor.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`agent/`, `deploy/agent/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
