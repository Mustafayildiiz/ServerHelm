# [B-7] Servis senkronu, komut kuyruğu ve log

**Paket:** B-7 · **Kulvar:** Backend · **Gereksinimler:** FR-30, FR-31, FR-32, FR-33, FR-34, FR-36, FR-54 (bayrak), FR-62, FR-80

**Bağımlı olduğu:** [B-5](B-5-pairing.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/b7-commands`

**GitHub kopyası (isteğe bağlı):** [#13](https://github.com/Mustafayildiiz/ServerHelm/issues/13)

## Amaç
Projenin kalbi: servis listesini ve güvenli komut hattını kurmak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [Modül: Komut Kuyruğu](../moduller/komut-kuyrugu.md)
- [Modül: Telemetri](../moduller/telemetri.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [03 Mimari](../03-mimari.md)
- [Modül: Denetim Kaydı](../moduller/denetim-kaydi.md)
- [06 Kimlik ve Yetki](../06-kimlik-ve-yetki.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] `PUT /agent/v1/services`: tam liste farkı, `service_events`, `missing` ve geri dönüş.
- [ ] `GET /servers/{id}/services` (filtreler), `GET /services/{id}`; servis `capabilities` ve `active_command`.
- [ ] `POST /services/{id}/commands`, `POST /services/{id}/logs`, `GET /commands/{id}`, `GET /servers/{id}/commands`.
- [ ] Ajan uçları: `commands/poll` (uyandırmalı long-poll), `ack` (aynı ajandan tekrarı 204), `result`.
- [ ] 03'teki durum makinesi; geçişler koşullu `UPDATE` ile. Süre işi: `queued`/`sent` için `expires_at`, `acked` için 120 sn.
- [ ] Idempotency ve servis başına tek etkin yaşam döngüsü komutu.
- [ ] `stop_expected` bayrağı komut modülündeki kurallarla.
- [ ] Denetim: `command.created`, `command.finished`, `command.denied`.

## Kapsam dışı
- "Servis düştü" uyarısı (B-9), log çıktısının 24 saatte silinmesi (B-8).

## Bitti ölçütü
- [ ] Komut modülündeki backend testlerinin tamamı otomatik.
- [ ] İzinsiz operatör 403 alıyor, komut satırı oluşmuyor, `command.denied` kaydı var.
- [ ] Bekleyen `poll` isteği yeni komutu 3 sn içinde alıyor.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`backend/`, `deploy/docker-compose*.yml`, `.env.example`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
