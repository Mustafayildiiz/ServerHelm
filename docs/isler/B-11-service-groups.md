# [B-11] Servis grubu alanı

**Paket:** B-11 · **Kulvar:** Backend · **Gereksinimler:** FR-38

**Bağımlı olduğu:** [B-7](B-7-commands.md)

**Dal:** `feat/b11-service-groups`

## Önce oku
- [AGENTS.md](../../AGENTS.md)
- [17 Ekran 8](../17-ekran-ayrintilari.md#8-servis-listesi)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)

## Yapılacaklar
- [ ] Yeni migration: `services.group_name`.
- [ ] Senkron kaydeder, servis yanıtları döner.

## Bitti ölçütü
- [ ] Alan gelmeyen istek kabul edilir; grup değişince ve kalkınca güncellenir (test).
