# Modül: Uyarılar ve Bildirimler

**Amaç:** Eşik aşımı, ajan kopması ve beklenmeyen servis durmasında üyelere haber vermek.
**Gereksinimler:** FR-04, 50 - 55 · **Tablolar:** `alert_rules`, `alerts`, `notifications`, `notification_preferences`, `device_tokens` · **Ekranlar:** 3, 10, 11, 17, 24

## Varsayılan kurallar
Sunucu oluşturulurken eklenir; düzenlenebilir ve silinebilir.

| Tür | Koşul | Süre | Önem | Açık |
|---|---|---|---|---|
| `cpu` | > %90 | 5 dk | uyarı | evet |
| `mem` | > %85 | 5 dk | uyarı | evet |
| `disk` | > %90 | 5 dk | kritik | evet |
| `temp` | > 75 °C | 5 dk | uyarı | hayır |
| `agent_offline` | heartbeat yok | 2 dk | kritik | evet |
| `service_down` | tüm servisler | 10 sn | kritik | evet |

Arayüzde `warning` = "Uyarı", `critical` = "Hata".

## Koşullar
Motor 10 sn'de bir çalışır.

| Tür | İhlal | Düzelme |
|---|---|---|
| Metrik | Son `duration_s` içindeki tüm örnekler eşiği aşıyor **ve** beklenen örneğin (30 sn'de bir) en az %80'i gelmiş | Son 2 örnek eşiğin altında |
| `agent_offline` | Son heartbeat `duration_s`'den eski (en az 90) ve sunucu `pending` değil | Heartbeat geldi |
| `service_down` | Servis `stopped` veya `missing`; `stop_expected = false`; serviste `sent`/`acked` durumda `start`/`stop`/`restart` komutu yok; durum `duration_s` boyunca sürüyor | Servis `running` veya `unhealthy` |

- Sunucu çevrimdışıyken metrik ve `service_down` kuralları **değerlendirilmez** (ne açılır ne çözülür); yalnızca `agent_offline` çalışır.
- Süre: metrik 60-3600 sn, `agent_offline` 90-3600 sn, `service_down` 10-3600 sn. Eşik: yüzde 1-100, sıcaklık 1-120. Aksi 422.
- Daha önce hiç `running` görülmemiş servis (kapalı hâlde eklenmiş) uyarı üretmez.

## Uyarı yaşam döngüsü
`open → acknowledged → resolved` veya `open → resolved`
- Aynı kural ve servis için koşul sürerken ikinci uyarı açılmaz (`condition_cleared_at IS NULL` benzersiz indeksi).
- Koşul düzelince `condition_cleared_at` yazılır ve uyarı çözülmemişse sistem tarafından çözülür.
- Kullanıcı koşul sürerken **Çöz** derse uyarı çözülür ama `condition_cleared_at` boş kalır; koşul bir kez düzelmeden yeni uyarı açılmaz.
- Kural silinir veya kapatılırsa bağlı etkin uyarılar çözülür ve `condition_cleared_at` yazılır.
- `value` ve `threshold` açılış anındaki değerdir.

**Başlıklar** (`title`) ve bildirim gövdeleri: [18](../18-metinler.md#bildirim-ve-uyarı-metinleri). Ör. `CPU %92`, `minecraft durdu`.

## Bildirim ve push
1. Uyarı açılınca sunucunun **tüm üyeleri** için `notifications` satırı yazılır (aynı transaction). Onaylama ve çözülmede bildirim gitmez.
2. Tercih: sunucuya özel satır varsa **tamamen** o geçerlidir, yoksa genel satır, o da yoksa "hepsi açık".
3. Tür tercihte kapalıysa satır **oluşturulmaz**. Push kapalıysa veya sessiz saatteyse satır oluşur, `push_status = skipped` olur. Sessiz saat gece yarısını aşabilir ve kritik uyarıları da kapsar.
4. Gönderici `pending` satırları kullanıcının tüm cihazlarına yollar; en az biri başarılıysa `sent`. Hata olursa artan beklemeyle 3 deneme, sonra `failed`. 1 saatten eski `pending` satır gönderilmez, `skipped` olur.
5. FCM "kayıtlı değil" derse `device_tokens` satırı silinir. Parola sıfırlanınca kullanıcının bütün `device_tokens` satırları silinir; telefon yeniden girişte tekrar kaydolur. Cihaz yoksa `skipped`.
6. Uygulama açıkken gelen push, uygulama içi snackbar olarak gösterilir.

`PUSH_MODE=log` iken FCM'e gidilmez, ileti loga yazılır (geliştirme ve CI).

## Testler
Süre dolmadan açılmama · %80 örnek koşulu · tekilleştirme · elle çözülen uyarının hemen yeniden açılmaması · uygulamadan durdurma uyarı üretmez, `docker stop` üretir · yeniden başlatma uyarı üretmez · uygulamadan durdurulan serviste başarısız `start` uyarı üretmez · `timeout` olan `stop`'tan sonra çalışmaya devam eden servisin çökmesi uyarı üretir · çevrimdışıyken `service_down` donması · sessiz saat (gece yarısı aşan) · ölü token temizliği · izleyici onaylayamaz (403) · yeniden başlatma sonrası 90 sn bekleme.
