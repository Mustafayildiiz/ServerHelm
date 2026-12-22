# [B-5] Eşleştirme, heartbeat ve çevrimdışı tespiti

**Paket:** B-5 · **Kulvar:** Backend · **Gereksinimler:** FR-10, FR-11, FR-12, FR-15

**Bağımlı olduğu:** [B-4](B-4-authorizer.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/b5-pairing`

**GitHub kopyası (isteğe bağlı):** [#11](https://github.com/Mustafayildiiz/ServerHelm/issues/11)

## Amaç
Ajanı sunucuya güvenle bağlamak ve sunucu durumunu izlemek.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [Modül: Cihaz Eşleştirme](../moduller/cihaz-eslestirme.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [06 Kimlik ve Yetki](../06-kimlik-ve-yetki.md)
- [03 Mimari](../03-mimari.md)
- [Modül: Denetim Kaydı](../moduller/denetim-kaydi.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Ajan uçları: `pair/start`, `pair/status` (25 sn long-poll), `heartbeat`. Kullanıcı uçları: `servers/{id}/pair`, `agent/revoke`.
- [ ] Ajan kimlik middleware'i; `agent_revoked` / `unauthorized` ayrımı 11'deki gibi.
- [ ] Anahtar tek seferlik ve eşzamanlı isteklerde de bir kez döner.
- [ ] Long-poll uyandırma yardımcısı (bellekte; B-7 de kullanacak).
- [ ] Offline işi (10 sn), `server_status_events` yazımı, açılışta 90 sn bekleme.
- [ ] İptal: durum `pending`, bekleyen komutlar `timeout`, denetim kaydı.

## Kapsam dışı
- `agent_offline` uyarısı (B-9), metrik ve servis uçları.

## Bitti ölçütü
- [ ] Eşleştirme modülündeki backend testlerinin tamamı otomatik.
- [ ] Kullanıcı token'ı `/agent/v1`'de, ajan anahtarı `/api/v1`'de 401.
- [ ] Çevrimdışı olayının zamanı son heartbeat zamanı.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`backend/`, `deploy/docker-compose*.yml`, `.env.example`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
