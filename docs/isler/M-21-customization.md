# [M-21] Arayüzü kişiselleştirme

**Paket:** M-21 · **Kulvar:** Mobil · **Gereksinimler:** FR-59

**Bağımlı olduğu:** [M-17](M-17-terminal.md), [M-20](M-20-system-info.md)

**Dal:** `feat/m21-customization`

## Amaç
Kullanıcının uygulamayı kendi sunucularına göre düzenlemesi. Hiçbir şey değiştirmeyen kullanıcı için uygulama aynı kalır.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [17](../17-ekran-ayrintilari.md): ekran 3, 4, 17, 31 ve 32 - 35
- [MASTER §2](../../design-system/serverhelm/MASTER.md#2-renk-iki-mod-tek-token-seti)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Koyu tema zemini (Siyah, Koyu gri) ve üç yeni ana renk (Limon, Pembe, Kum).
- [ ] Genel ekranı: kart görünümü, bölümlerin sırası ve görünürlüğü, sabit servisler.
- [ ] Sunucu sırası, sunucu simgesi ve rengi.
- [ ] Terminalin açılış yazı boyutu ve renkleri.
- [ ] Ekran görselleri `docs/ekranlar/` altına.

## Kapsam dışı
- Ayarların hesapla eşitlenmesi, serbest renk seçici, yazı tipi, arka plan resmi.
- Widget'ların görünümü.

## Bitti ölçütü
- [ ] Gizlenen bölüm için istek gönderilmez (test).
- [ ] Sıra değişince Genel'de görünen sunucu aynı kalır (test).
- [ ] Bozuk bir kayıt yalnızca kendi ayarını varsayılana döndürür (test).
- [ ] Sıralama ekran okuyucuyla da yapılır (test).
- [ ] Bütün renkler iki zeminde de ≥ 4.5 kontrast verir (test).
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/`, `docs/02`, `docs/05`, `docs/10`, `docs/13`, `docs/14`, `docs/17`, `docs/isler/`, `docs/ekranlar/`, `design-system/serverhelm/`.
