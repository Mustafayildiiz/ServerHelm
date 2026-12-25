# [E-1] Uçtan uca birleştirme

**Paket:** E-1 · **Kulvar:** Birleştirme · **Gereksinimler:** Tüm v1 FR'leri

**Bağımlı olduğu:** [B-10](B-10-reports.md), [A-5](A-5-agent-sim.md), [A-6](A-6-agent-install.md), [M-5](M-5-services.md), [M-6](M-6-sharing.md), [M-7](M-7-alerts-settings.md), [M-8](M-8-reports-audit.md), [M-9](M-9-new-look.md)

**Dal:** `feat/e1-integration`

**GitHub kopyası (isteğe bağlı):** [#28](https://github.com/Mustafayildiiz/ServerHelm/issues/28)

## Amaç
Gerçek backend, ajan ve mobili birlikte çalıştırıp sözleşme sapmalarını düzeltmek.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [05 UI/UX](../05-ui-ux.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)
- [12 Kurulum ve Yayın](../12-kurulum-ve-yayin.md)
- [17 Ekran Ayrıntıları](../17-ekran-ayrintilari.md)
- [14 İzlenebilirlik](../14-izlenebilirlik.md)
- [06 Kimlik ve Yetki](../06-kimlik-ve-yetki.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)

## Yapılacaklar
- [ ] Yerelde backend + WSL2'de gerçek ajan + mobil (emülatör) ile tüm akışları dene.
- [ ] 05'teki 25 ekranı dört rolle gez; bulunan sapmaları düzelt. Sözleşme değişecekse önce ayrı belge PR'ı.
- [ ] Backend yanıtlarını `mobile/assets/fake/` örnekleriyle karşılaştır, farkları gider.
- [ ] Kesinti denemeleri: backend yeniden başlatma, ajan durdurma, Docker kapatma, uçak modu.
- [ ] 06 - Güvenlik kontrol listesi'ni tek tek işaretle.

## Kapsam dışı
- Yeni özellik.

## Bitti ölçütü
- [ ] 14'teki her v1 FR için "çalışıyor" işareti veya yazılmış bir hata kaydı (issue ya da `docs/isler/` altında yeni dosya).
- [ ] Güvenlik kontrol listesi tamam.
- [ ] NFR-01 ve NFR-02 süreleri ölçülüp PR'a yazıldı.

## Dosya sınırı
Tüm klasörler (bu aşamada başka agent çalışmaz).

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
