# [A-4] Komut yürütme

**Paket:** A-4 · **Kulvar:** Ajan · **Gereksinimler:** FR-31, FR-32, FR-33, FR-34

**Bağımlı olduğu:** [A-3](A-3-agent-docker.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/a4-agent-commands`

**GitHub kopyası (isteğe bağlı):** [#19](https://github.com/Mustafayildiiz/ServerHelm/issues/19)

## Amaç
İzinli dört eylemi güvenle yürütmek.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [Modül: Komut Kuyruğu](../moduller/komut-kuyrugu.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [03 Mimari](../03-mimari.md)
- [18 Metinler](../18-metinler.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] `commands/poll` döngüsü; komutlar sırayla yürütülür.
- [ ] Yürütmeden hemen önce süre, eylem ve etiket denetimi; uygun değilse `rejected`.
- [ ] Yalnızca `ack` 204 dönerse yürütme; `ack` ve `result` yeniden deneme kuralları komut modülündeki gibi.
- [ ] `start`, `stop`, `restart` (10 sn kapanma süresi); zaten istenen durumdaysa başarılı.
- [ ] `logs_tail`: en çok 500 satır ve 64 KB, sondan; TTY'li ve TTY'siz konteyner; geçersiz UTF-8 temizliği.
- [ ] Son 1000 `command_id` belleği.
- [ ] Süre hesabında sunucu saatiyle fark olabileceğini dikkate al: `heartbeat` yanıtındaki `server_time` ile düzelt.

## Kapsam dışı
- Yeni eylem türü.

## Bitti ölçütü
- [ ] Komut modülündeki ajan testlerinin tamamı otomatik.
- [ ] Etiketi kaldırılmış konteyner ve bilinmeyen eylem reddediliyor.
- [ ] `ack` başarısızken Docker'a hiçbir çağrı gitmiyor (sahte istemciyle kanıtlı).
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`agent/`, `deploy/agent/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
