# [B-10] Denetim kaydı listeleme ve raporlar

**Paket:** B-10 · **Kulvar:** Backend · **Gereksinimler:** FR-23, FR-61, FR-80

**Bağımlı olduğu:** [B-6](B-6-members.md), [B-7](B-7-commands.md), [B-9](B-9-alerts.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/b10-reports`

**GitHub kopyası (isteğe bağlı):** [#16](https://github.com/Mustafayildiiz/ServerHelm/issues/16)

## Amaç
Denetim ekranı ve rapor ekranının uçlarını tamamlamak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [Modül: Denetim Kaydı](../moduller/denetim-kaydi.md)
- [Modül: Raporlar](../moduller/raporlar.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] `GET /servers/{id}/audit-logs`: tüm filtreler ve sayfalama; `ip` dönmez.
- [ ] `GET /servers/{id}/reports`: rapor modülündeki hesap tablosu.
- [ ] Tüm değiştirici uçların denetim kaydı ürettiğini tarayan test; eksik varsa ekle.
- [ ] Rota izin listesi ile 11'i karşılaştır; eksik uç kalmadığını doğrula.

## Kapsam dışı
- PDF/CSV dışa aktarma.

## Bitti ölçütü
- [ ] Rapor ve denetim modüllerindeki testlerin tamamı otomatik.
- [ ] 11'deki `/api/v1` ve `/agent/v1` uçlarının tamamı uygulanmış; liste PR açıklamasında.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`backend/`, `deploy/docker-compose*.yml`, `.env.example`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
