# [B-8] Metrik alma, özet, grafik ve temizlik işi

**Paket:** B-8 · **Kulvar:** Backend · **Gereksinimler:** FR-20, FR-21, FR-22, FR-24

**Bağımlı olduğu:** [B-5](B-5-pairing.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/b8-telemetry`

**GitHub kopyası (isteğe bağlı):** [#14](https://github.com/Mustafayildiiz/ServerHelm/issues/14)

## Amaç
Metrikleri saklamak, özetlemek ve grafiğe sunmak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [Modül: Telemetri](../moduller/telemetri.md)
- [04 Veritabanı](../04-veritabani.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] `POST /agent/v1/metrics`: örnek bazlı doğrulama, `accepted`/`dropped`, tekrarların yok sayılması.
- [ ] Saatlik özet işi: son 3 saati yeniden hesaplar.
- [ ] `GET /servers/{id}/metrics` (`1h`, `24h`, `7d`), backend'de seyreltme.
- [ ] `Server.latest_metrics` alanını doldur.
- [ ] Temizlik işi: 04 - Saklama süreleri tablosunun **tamamı** (log çıktısı, token'lar, eşleşmemiş ajanlar, bildirimler dahil), parçalı silme ile.

## Kapsam dışı
- Metrik uyarıları (B-9).

## Bitti ölçütü
- [ ] Telemetri modülündeki backend testlerinin tamamı otomatik.
- [ ] Geç gelen veri özete giriyor.
- [ ] Temizlik işi her satır türü için `Clock` ile test edildi; süresi dolmayan veri silinmiyor.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`backend/`, `deploy/docker-compose*.yml`, `.env.example`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
