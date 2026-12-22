# [B-9] Uyarı motoru, bildirimler ve push

**Paket:** B-9 · **Kulvar:** Backend · **Gereksinimler:** FR-04, FR-50, FR-51, FR-52, FR-53, FR-54, FR-55

**Bağımlı olduğu:** [B-7](B-7-commands.md), [B-8](B-8-telemetry.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/b9-alerts`

**GitHub kopyası (isteğe bağlı):** [#15](https://github.com/Mustafayildiiz/ServerHelm/issues/15)

## Amaç
Eşik, kopma ve beklenmeyen durmada üyelere haber vermek.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [Modül: Uyarılar](../moduller/uyarilar-ve-bildirimler.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [06 Kimlik ve Yetki](../06-kimlik-ve-yetki.md)
- [18 Metinler](../18-metinler.md)
- [Modül: Denetim Kaydı](../moduller/denetim-kaydi.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Uyarı kuralı uçları (aralık doğrulamaları, denetim kaydı) ve `alerts`, `ack`, `resolve` uçları.
- [ ] Uyarı motoru (10 sn): üç tür koşul, tekilleştirme, kendiliğinden ve elle çözülme, çevrimdışıyken dondurma.
- [ ] `notifications` uçları, bildirim tercihi uçları (genel + sunucu bazlı), `POST /devices`.
- [ ] Alıcı seçimi: tür, push açık/kapalı, gece yarısını aşan sessiz saat, saat dilimi.
- [ ] Push gönderici: FCM HTTP v1 arayüz arkasında, `PUSH_MODE=log`, yeniden deneme, ölü token temizliği.
- [ ] `Server.health` ve `open_alert_count` alanlarını gerçek uyarılara bağla.

## Kapsam dışı
- Çözülme/onay bildirimi, e-posta ile uyarı.

## Bitti ölçütü
- [ ] Uyarı modülündeki "Testler" bölümünün tamamı otomatik.
- [ ] Uygulamadan `stop` uyarı üretmiyor, dışarıdan durma üretiyor (entegrasyon testi).
- [ ] `PUSH_MODE=log` ile FCM hesabı olmadan tüm testler geçiyor.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`backend/`, `deploy/docker-compose*.yml`, `.env.example`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
