# Modül: Telemetri ve Servis Senkronu

**Amaç:** Ajandan metrik ve servis durumu toplamak, grafiğe sunmak.
**Gereksinimler:** FR-20, 21, 22, 24, 30 · **Tablolar:** `metric_samples`, `metric_rollups`, `services`, `service_events` · **Ekranlar:** 3, 6, 7, 8

## Metrikler
- Ajan 30 sn'de bir örnek alır: CPU, RAM, disk (`DISK_PATH`, varsayılan `/`), sıcaklık, ağ alma/gönderme hızı.
- Sıcaklık sensörü yoksa (WSL2 ve sanal makinelerde olağan) `temp_c = null`; mobil sıcaklık kartını göstermez.
- **Sıcaklık seçimi:** birden çok sensör varsa işlemci sensörlerinin en yükseği; işlemci sensörü tanınmıyorsa bütün sensörlerin en yükseği. 0 ve altı ile 120 °C üstü okunmamış sayılır (boş anakart girişleri 127 °C bildirir).
- **Ağ:** fiziksel arayüzlerin toplamı; köprü, tünel ve konteyner arayüzleri aynı trafiği yeniden saydığı için katılmaz. Fiziksel arayüz yoksa (konteyner, LXC) `lo`, `docker*`, `br-*` ve `veth*` dışındakiler toplanır. Sayacı sıfırlanan veya yeni görünen arayüz o örnekte 0 sayılır.
- CPU ve ağ iki ölçüm ister; ilk örnek bağlantıdan 30 sn sonra gider. CPU, RAM, disk veya ağdan biri okunamazsa örnek alınmaz (yalnızca `temp_c` boş olabilir) ve ajan bunu bir kez loglar.
- **Doğrulama (backend, örnek başına):** yüzde 0-100 dışındaysa atılır; `ts` 1 saatten eskiyse atılır; `ts` 60 sn'den fazla ilerideyse `received_at` kullanılır. Atılanlar `dropped` sayısına girer, istek yine 200 döner.
- `(server_id, ts)` tekrarı sessizce yok sayılır (`ON CONFLICT DO NOTHING`).

## Tampon
Bağlantı yokken örnekler bellekte tutulur: en fazla 120 örnek (1 saat). Dolunca en eskisi atılır. Bağlantı gelince eskiden yeniye toplu gönderilir. Ajan yeniden başlarsa tampon kaybolur. Geç gelen veri geçmişe dönük uyarı açmaz. Yanıtı kaybolan istek aynı `ts` değerleriyle yinelenir. Backend isteği bütün olarak reddederse (400, 413, 422) o örnekler atılır; diğer hatalarda tamponda kalır. Tampon oturuma aittir: yeni anahtar başka bir sunucunun olabileceği için eski örnekler onunla gönderilmez.

## Özet ve grafik
- Özet işi son 3 saatin `metric_rollups` satırlarını yeniden hesaplar; geç gelen veri böylece özete girer.
- Grafik aralıkları ve kaynakları: [11 - Metrics](../11-api-sozlesmesi.md#sunucu-uçları). Grafik verisi her zaman backend'de seyreltilir.

## Servis senkronu
- Ajan yalnızca paylaşılan konteynerleri bildirir: aşağıdaki etiketi taşıyanlar ve adı `/etc/serverhelm/services` dosyasında olanlar (`add`). Dosya her listede yeniden okunur; dosya yoksa liste boştur, okunamıyorsa hiçbir liste gönderilmez. Etiketler:

| Etiket | Zorunlu | Anlamı |
|---|---|---|
| `serverhelm.enable=true` | `add` kullanılmıyorsa | ServerHelm'de görünür ve yönetilebilir |
| `serverhelm.name` | hayır | Görünen ad; yoksa konteyner adı |
| `serverhelm.kind=game_server` | hayır | Tür; yoksa `container` |

- Servisin `group_name` alanı `com.docker.compose.project` etiketinden gelir; etiket yoksa gönderilmez.
- `PUT /agent/v1/services` her zaman **tam listedir**: açılışta, her Docker olayında (Docker events akışı; 1 sn içinde gelen olaylar birleştirilir) ve 60 sn'de bir gönderilir. Tek istisna: `docker compose up` bir konteyneri yenilerken oluşturduğu, henüz başlamamış ve geçici adlı (`<12 hex>_<ad>`) konteyner asıl adını alana kadar listeye girmez; yoksa her yenileme kalıcı bir "Kaldırılmış" servis bırakırdı.
- Backend listeyi karşılaştırır: yeni servis eklenir, değişen durum `service_events`'e yazılır, listede olmayan servis `missing` yapılır. `missing` servis silinmez; konteyner geri gelirse izinleriyle birlikte döner. Listede "Kaldırılmış" görünür, komut alamaz (409 `service_missing`).
- **Docker'a ulaşılamazsa** ajan liste göndermez (boş liste de göndermez), artan beklemeyle yeniden dener; heartbeat ve metrik sürer. Servisler son bilinen durumda kalır. Bu sırada gelen komut yürütülmeden `rejected` olur ve mesajı "Docker'a ulaşılamıyor"dur. Boş liste yalnızca Docker yanıt verdiğinde ve paylaşılan konteyner olmadığında gönderilir.

| Docker durumu | `services.status` |
|---|---|
| running (sağlık: yok, starting, healthy) | `running` |
| running (sağlık: unhealthy) | `unhealthy` |
| restarting | `restarting` |
| created, exited, paused, dead | `stopped` |

## Yetki
Yazma yalnızca ajan anahtarı ile ve yalnızca kendi sunucusuna. Okuma tüm üyelere açıktır.

## Testler
Aynı örneğin iki kez gönderilmesi · eski/ileri `ts` · özet doğruluğu ve geç veri · 7 günlük temizlik · tampon sınırı · etiketsiz konteynerin bildirilmemesi · `missing` ve geri dönüş · Docker durum eşlemesi · Docker kapalıyken liste gönderilmemesi.
