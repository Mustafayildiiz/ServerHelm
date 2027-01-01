# [A-10] Sistem bilgisini toplama

**Paket:** A-10 · **Kulvar:** Ajan · **Gereksinimler:** FR-25

**Bağımlı olduğu:** [A-8](A-8-agent-groups.md). B-15'i beklemez: eski backend bilmediği alanı yok sayar

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/a10-system-info`

## Amaç
Ping, güç, pil, RAM ve disk miktarı ile yeniden başlatma gereğini okuyup heartbeat'e eklemek.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [Telemetri: Sistem bilgisi](../moduller/telemetri.md#sistem-bilgisi)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md) (`ServerSystem`, `HostSystem`)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Tablodaki her alan için okuyucu; testler sahte `/sys` ve `/run` klasörüyle.
- [ ] Ping ölçümü heartbeat döngüsünden ayrı.
- [ ] `agent-sim`: pilli ve pilsiz örnek sunucu.

## Kapsam dışı
- Fan, root yetkisi, `os/exec`, systemd kısıtlarını gevşetmek.
- Backend adresinden başka bir yere bağlanmak.

## Bitti ölçütü
- [ ] [Telemetri testleri](../moduller/telemetri.md#testler): sistem bilgisi maddeleri otomatik.
- [ ] Gerçek laptopta: fiş çekilince en geç 1 dakikada `on_battery = true`; pil sağlığı ve miktarlar sistemin gösterdiğiyle aynı.
- [ ] systemd kısıtları değişmedi.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`agent/`, `deploy/agent/`. Dışına çıkma; gerekiyorsa sor.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
