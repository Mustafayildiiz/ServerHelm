# [B-15] Sistem bilgisini alma ve sunma

**Paket:** B-15 · **Kulvar:** Backend · **Gereksinimler:** FR-25

**Bağımlı olduğu:** [B-8](B-8-telemetry.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/b15-system-info`

## Amaç
Ajanın gönderdiği sistem bilgisinin son değerini saklamak ve sunucu yanıtında vermek.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [Telemetri: Sistem bilgisi](../moduller/telemetri.md#sistem-bilgisi)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md) (`ServerSystem`, `HostSystem`)
- [04 Veritabanı](../04-veritabani.md#altyapı)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Migration: `servers.system_info`.
- [ ] Heartbeat'te isteğe bağlı `system`; alan başına doğrulama.
- [ ] `Server.system`: `system_info` ile son örneğin ağ hızı; liste ve tekil yanıtta.

## Kapsam dışı
- Geçmiş, grafik, uyarı kuralı ve bildirim.

## Bitti ölçütü
- [ ] `system` göndermeyen ajan çalışmaya devam eder ve eski değer silinir (test).
- [ ] Geçersiz alan yalnızca kendisini düşürür, sunucu çevrimiçi kalır (test).
- [ ] Üye olmayan 404 alır (test).
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`backend/`. Dışına çıkma; gerekiyorsa sor.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
