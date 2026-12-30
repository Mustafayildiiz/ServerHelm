# [M-13] Genel ekranında sunucu bölümleri

**Paket:** M-13 · **Kulvar:** Mobil · **Gereksinimler:** FR-21, FR-30, FR-31, FR-32, FR-36

**Bağımlı olduğu:** [M-12](M-12-member-permissions.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/m13-home-sections`

## Amaç
Genel ekranında, açık uyarı olmadığında kartın altında kalan boşluğu görünen sunucunun servisleri, son 24 saati ve son işlemleriyle doldurmak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [17 Ekran 3](../17-ekran-ayrintilari.md#3-genel), [ekran 9](../17-ekran-ayrintilari.md#9-servis-detayı) (düğme ve komut kuralları) ve onay tablosu
- [05 Yenileme](../05-ui-ux.md#yenileme)
- [Bileşen ölçüleri](../../design-system/serverhelm/BILESENLER.md) (`Row/ServiceCompact`, `Row/Command`, `Card/Metric` Overview, `Card/Server` Overview)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] `Card/Carousel` hangi kartta durduğunu ekrana bildirir; bölümler o sunucuya geçer.
- [ ] Uyarı satırı, çevrimdışı kutusu, Servisler, Son 24 saat ve Son işlemler; dikey ve yatay.
- [ ] Karttan servis sayısı ve çevrimdışı notu kalkar. Ekran 4 ve 6'daki kart değişmez.
- [ ] Servis düğmeleri ekran 8 ve 9'un komut kodunu kullanır; ikinci bir komut akışı yazılmaz.
- [ ] Yeni bileşenler galeriye eklenir.

## Kapsam dışı
- Backend değişikliği ve yeni uç.
- Genel ekranında durdurma, log ve toplu başlatma.
- Bölümleri gizleme veya sıralama ayarı.

## Bitti ölçütü
- [ ] Kart kaydırınca bölümler doğru sunucuyu gösterir; hızlı kaydırmada aradaki sunucular için istek gitmez; sunucu silinince kalan karta geçer (test).
- [ ] Uyarı yok, bir uyarı, birden çok uyarı; ikon en yüksek önemi gösterir (test).
- [ ] Çevrimdışı, eşleşme bekleyen, servisi olmayan ve hiç komutu olmayan sunucu (test).
- [ ] `service.view`, `audit.read`, `command.history` ve servis eylem yetkisi olmayan üye (test).
- [ ] Başlat, onaylı yeniden başlat, etkin komut, 403 ve bağlantı hatası (test).
- [ ] Bir bölüm yüklenemezse diğerleri görünür kalır (test).
- [ ] 1.3 yazı ölçeğinde, dikey ve yatayda taşma yok (test).
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
