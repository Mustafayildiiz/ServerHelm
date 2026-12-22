# Modül: Komut Kuyruğu

**Amaç:** Mobilden verilen servis eylemlerini güvenli ve en fazla bir kez çalışacak biçimde ajana iletmek.
**Gereksinimler:** FR-31, 32, 33, 34, 36, 62 · **Tablolar:** `commands`, `command_results` · **Ekranlar:** 6, 9
Durum makinesi: [03](../03-mimari.md#komut-durum-makinesi).

## Akış
1. Mobil `POST /services/{id}/commands` gönderir (`action`, `idempotency_key`).
2. Backend yetkiyi denetler, komutu `queued` yazar, `command.created` denetim kaydı ekler ve bekleyen ajan isteğini uyandırır.
3. Ajan `commands/poll` ile en eskiden başlayarak en çok 10 komut alır → `sent`.
4. Ajan süreyi, eylemi ve konteyner etiketini **yürütmeden hemen önce** denetler. Uygunsa `ack` → `acked`; değilse `result` ile `rejected`.
5. Ajan **yalnızca `ack` 204 dönerse** işlemi yapar ve sonucu bildirir → `succeeded` / `failed`. Backend `command.finished` denetim kaydı yazar.
   - `ack` 409/404 alırsa komut bırakılır. Ağ hatasında komutun süresi dolana kadar yeniden denenir.
   - Sonuç gönderimi ağ hatasında 120 sn boyunca yeniden denenir; 409 alırsa bırakılır.
6. Mobil `GET /commands/{id}` ile izler.

## İş kuralları
- Eylemler: `start`, `stop`, `restart`, `logs_tail`. Durdurma ve yeniden başlatmada Docker'a 10 sn kapanma süresi verilir.
- Serviste bitmemiş başlat/durdur/yeniden başlat varken yenisi 409 `command_in_progress` alır. `logs_tail` bu kurala girmez.
- **Tekrar koruması:** aynı `(kullanıcı, idempotency_key)` mevcut komutu döndürür. Ajan işlediği son 1000 `command_id`'yi bellekte tutar ve tekrarını yürütmez. Backend teslim edilmiş komutu yeniden göndermez.
- Zaten istenen durumda olan serviste komut başarılı sayılır (Docker "not modified").
- Ajan komutları **sırayla** yürütür.
- Çevrimdışı sunucuya komut verilebilir; 5 dk içinde ajan bağlanmazsa `timeout`.
- `logs_tail` çıktısı: stdout + stderr, en çok 500 satır ve 64 KB (sondan korunur), geçersiz UTF-8 temizlenir. 24 saat sonra silinir. Logda sır olabileceği için `logs.read` ayrı bir izindir; çıktı backend loglarına yazılmaz.
- Yetkisiz istek komut satırı **oluşturmaz**; üye ise `command.denied` denetim kaydı yazılır ve 403 döner, üye değilse yalnızca 404.
- `stop` komutu `acked` olunca `services.stop_expected = true`; `start`/`restart` komutu `acked` olunca veya servis çalışmayan bir durumdan `running`'e **geçince** `false` yapılır (kapanırken gelen `running` senkronu bayrağı bozmaz). `stop` komutu `failed` olursa `false` yapılır.

## Testler
Tüm geçerli ve geçersiz durum geçişleri · idempotency (aynı/farklı gövde) · eşzamanlı iki komut · `queued`, `sent`, `acked` zaman aşımı · geç gelen sonuç 409 · `ack` başarısızsa yürütmeme · operatör izin matrisi · izleyici 403 ve denetim kaydı · başka sunucunun ajanı komutu onaylayamaz · etiketi kaldırılmış konteyner `rejected` · log boyut sınırı.
