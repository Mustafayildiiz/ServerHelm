# [A-5] Ajan simülatörü

**Paket:** A-5 · **Kulvar:** Ajan · **Gereksinimler:** -

**Bağımlı olduğu:** [A-1](A-1-agent-core.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/a5-agent-sim`

**GitHub kopyası (isteğe bağlı):** [#20](https://github.com/Mustafayildiiz/ServerHelm/issues/20)

## Amaç
Gerçek sunucu olmadan geliştirme ve demo yapabilmek.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [12 Kurulum ve Yayın](../12-kurulum-ve-yayin.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] `cmd/agent-sim`: eşleşir, heartbeat, sahte metrik ve servis listesi (12 - Örnek veri) üretir, komutlara yanıt verir.
- [ ] Seçenekler: `--url`, `--fail-rate`, `--offline-after`, `--cpu`; anahtar için ayrı durum klasörü.
- [ ] Komut gelince servis durumu gerçekçi biçimde değişir (stop → `stopped`) ve liste yeniden gönderilir.
- [ ] Bir servisi dışarıdan durmuş gibi gösterme yolu (uyarı denemesi için); 12'ye ekle.
- [ ] Ajanın API istemcisini kullanır, kopyalamaz.

## Kapsam dışı
- Docker bağlantısı.

## Bitti ölçütü
- [ ] Windows'ta Docker olmadan çalışıyor.
- [ ] `httptest` sunucusuna karşı eşleşme → komut → sonuç turu otomatik test.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`agent/`, `deploy/agent/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
