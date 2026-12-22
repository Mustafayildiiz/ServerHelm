# [A-2] Metrik toplama ve tampon

**Paket:** A-2 · **Kulvar:** Ajan · **Gereksinimler:** FR-20, FR-24

**Bağımlı olduğu:** [A-1](A-1-agent-core.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/a2-agent-metrics`

**GitHub kopyası (isteğe bağlı):** [#17](https://github.com/Mustafayildiiz/ServerHelm/issues/17)

## Amaç
Sunucu metriklerini toplamak ve kesintide kaybetmemek.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [Modül: Telemetri](../moduller/telemetri.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] gopsutil ile CPU, RAM, disk (`DISK_PATH`), sıcaklık, ağ hızı; 30 sn'de bir.
- [ ] Sensör yoksa `temp_c = null`. Ağ hızı iki ölçüm farkından; sayaç sıfırlanınca negatif değer üretilmez.
- [ ] 120 örneklik bellek tamponu; dolunca en eski atılır; bağlantı gelince eskiden yeniye toplu gönderim.

## Kapsam dışı
- Konteyner başına metrik.

## Bitti ölçütü
- [ ] Tampon sınırı, sırası ve toplu gönderim testleri.
- [ ] WSL2'de gerçek değerler üretiyor; sıcaklık yoksa hata vermiyor.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`agent/`, `deploy/agent/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
