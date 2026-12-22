# [A-1] Ajan çekirdeği: API istemcisi, eşleştirme, heartbeat

**Paket:** A-1 · **Kulvar:** Ajan · **Gereksinimler:** FR-10, FR-11, FR-12, FR-15

**Bağımlı olduğu:** [T-2](T-2-ci.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/a1-agent-core`

**GitHub kopyası (isteğe bağlı):** [#6](https://github.com/Mustafayildiiz/ServerHelm/issues/6)

## Amaç
Ajanı backend'e bağlamak. Backend beklenmez; testler `httptest` ile 11'e göre yazılır.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [Modül: Cihaz Eşleştirme](../moduller/cihaz-eslestirme.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [03 Mimari](../03-mimari.md)
- [12 Kurulum ve Yayın](../12-kurulum-ve-yayin.md)
- [18 Metinler](../18-metinler.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Alt komutlar: `pair`, `run`, `status`, `version` (`status`'un Docker satırları A-3'te eklenir). Ayarlar 12 - Ajan bölümündeki değişkenlerden.
- [ ] Ajan `/etc/serverhelm/agent.env` dosyasını **kendisi** okur (`sudo serverhelm-agent pair` systemd ortamını görmez). Öncelik: bayrak > ortam değişkeni > dosya.
- [ ] API istemcisi ve tipleri `/agent/v1` uçlarının **tamamını** kapsar (metrik, servis, komut dahil); A-2 - A-5 yalnızca davranış ekler. Zaman aşımı, 1-60 sn rastgele sapmalı artan bekleme. `http://` yalnızca `localhost` için kabul edilir.
- [ ] `pair`: terminalde QR (`serverhelm://pair?code=…`) ve kod, `pair/status` long-poll, süre dolunca hata. Metinler: [ajan terminali](../18-metinler.md#ajan-terminali).
- [ ] Anahtar `STATE_DIR/agent.token` içine `0600` ile, geçici dosya + yeniden adlandırma ile yazılır. `pair` root ile çalıştığında dosyanın sahibi `STATE_DIR`'in sahibi yapılır; aksi hâlde servis okuyamaz.
- [ ] `run`: 30 sn heartbeat (`version`, `os_info`, `booted_at`).
- [ ] `run`, anahtar yoksa veya `agent_revoked` alırsa **çıkmaz**: uyarı yazar, istek göndermeyi keser ve bekler; anahtar dosyası oluşunca veya değişince kendiliğinden bağlanır. `pair` servisi yeniden başlatmaz.
- [ ] `agent/` içinde `os/exec` içe aktarımını yakalayan test.

## Kapsam dışı
- Metrik toplama (A-2), Docker (A-3), komut yürütme (A-4).

## Bitti ölçütü
- [ ] Eşleştirme → heartbeat → iptal → yeniden eşleştirme, süreç yeniden başlamadan `httptest` üzerinde geçiyor.
- [ ] Anahtar hiçbir logda görünmüyor.
- [ ] Backend kapanıp açılınca ajan kendiliğinden bağlanıyor.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`agent/`, `deploy/agent/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
