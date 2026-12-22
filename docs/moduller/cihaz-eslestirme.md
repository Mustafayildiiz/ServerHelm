# Modül: Cihaz Eşleştirme

**Amaç:** Sunucudaki ajanı bir `servers` kaydına güvenle bağlamak.
**Gereksinimler:** FR-10, 11, 12, 13, 15 · **Tablolar:** `servers`, `agents`, `server_status_events` · **Ekranlar:** 5, 6
**Kapsam dışı:** bir sunucuya birden fazla ajan.

## Akış
QR'ı **ajan** gösterir, **mobil** tarar; ev sunucusunun ekranı veya kamerası olmayabilir.
1. Sahip mobilde sunucu kaydı oluşturur → `pending`.
2. Sunucuda `sudo serverhelm-agent pair` çalışır → `POST /agent/v1/pair/start` → kod (10 dk) ve `pairing_secret` döner; ikisi de hash'li saklanır (`agents` satırı, `server_id` NULL).
3. Ajan terminalde QR ve `K7F2-9QXM` biçiminde kodu gösterir ([çıktı metni](../18-metinler.md#ajan-terminali)).
4. Sahip QR'ı tarar veya kodu yazar → `POST /servers/{id}/pair` → `agents.server_id` ve `paired_at` yazılır, kod hash'i silinir.
5. Ajan `GET /agent/v1/pair/status` ile bekler; onaydan sonraki ilk istekte ajan anahtarı üretilir, hash'i saklanır, düz hâli **bir kez** döner.
6. `pair` anahtarı dosyaya yazar ve çıkar; çalışan `run` süreci dosyayı fark edip kendiliğinden bağlanır. İlk heartbeat ile durum `online` olur.

## İş kuralları
- Kod: 8 karakter, `23456789ABCDEFGHJKMNPQRSTUVWXYZ` alfabesinden (karışan karakterler yok). Tire ve küçük harf kabul edilir.
- QR içeriği: `serverhelm://pair?code=K7F29QXM`. Mobil başka içerikli QR'ı "Bu bir ServerHelm kodu değil" diyerek reddeder.
- Yanlış, süresi dolmuş veya kullanılmış kodun hepsi 404 `pairing_code_invalid` alır; ayrım sızdırılmaz.
- Etkin ajanı olan sunucuya eşleştirme 409 `server_already_paired`; önce ajan iptal edilir. İstisna: onaylanmış ama anahtarını hiç almamış ajan (`token_hash` NULL) iptal edilir ve yenisi onun yerine geçer.
- Anahtar teslimi tek seferliktir: `token_hash IS NULL` koşullu tek `UPDATE` ile yapılır. Yanıt ağda kaybolursa yeniden eşleştirilir.
- **İptal:** `revoked_at` yazılır, sunucu `pending` olur, çevrimiçiyse `offline` durum olayı yazılır, bekleyen komutlar `timeout` yapılır. `pending` sunucu için `agent_offline` uyarısı açılmaz. Yeniden eşleştirme yeni `agents` satırı açar; servisler, üyeler ve izinler korunur.
- **Silme:** Ajan anahtarı satırla birlikte silinir; ajan 401 `agent_revoked` alır ve bekleme durumuna geçer.

## Çevrimiçi/çevrimdışı
- Heartbeat 30 sn'de bir gelir. 90 sn heartbeat yoksa `offline`; ilk heartbeat'te `online`. Her değişim `server_status_events`'e yazılır.
- `last_seen_at`, `booted_at`, `os_info` ve `version` heartbeat ile güncellenir.

## Ajan davranışı
- Alt komutlar: `pair`, `run` (systemd bunu çalıştırır), `status`, `version`.
- `pair`, geçerli anahtar varken onay ister. Süre dolarsa hata metniyle ve 1 koduyla çıkar. Tüm metinler ve çıkış kodları: [18](../18-metinler.md#ajan-terminali).
- `run`, anahtar yoksa veya 401 `agent_revoked` alırsa **çıkmaz**: uyarı yazar, istek göndermeyi keser, anahtar dosyası oluşunca veya değişince yeniden bağlanır. Böylece servisi yeniden başlatmak (ve `os/exec`) gerekmez.
- `pair` root ile çalışır; anahtar dosyasını `0600` ile yazar ve sahibini `STATE_DIR`'in sahibi yapar.
- Ayarlar `/etc/serverhelm/agent.env` dosyasından ajan tarafından okunur. Öncelik: bayrak > ortam değişkeni > dosya.

## Testler
Tek kullanım · süre aşımı · yanlış `pairing_secret` · token'ın bir kez dönmesi (eşzamanlı iki istekte de) · iptal sonrası 401 ve yeniden eşleştirme · sahip olmayanın eşleştirememesi · hız sınırı.
