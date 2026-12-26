# [M-10] Konsol

**Paket:** M-10 · **Kulvar:** Mobil · **Gereksinimler:** FR-37 (dayandığı: FR-31, FR-32, FR-33, FR-34)

**Bağımlı olduğu:** [E-1](E-1-integration.md)

**Sıra:** E-1'den **sonra**, E-2'den **önce** yapılır. Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/m10-console`

**GitHub kopyası (isteğe bağlı):** [#79](https://github.com/Mustafayildiiz/ServerHelm/issues/79)

## Amaç
Ekran 26'yı yapmak: izinli servis komutlarının yazılarak veya öneriye dokunularak verildiği, sonucun ve logun aynı yerde aktığı konsol. Bu bir terminal **değildir**; sunucuda kabuk açmaz, yeni bir eylem getirmez.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [17 Ekran Ayrıntıları](../17-ekran-ayrintilari.md#26-konsol): ekran 26, ayrıca 6 ve 9
- [05 UI/UX](../05-ui-ux.md)
- [Bileşen ölçüleri](../../design-system/serverhelm/BILESENLER.md) (`Chip/Command`, `Console/Panel`, `Console/Entry`)
- [Modül: Komut Kuyruğu](../moduller/komut-kuyrugu.md)
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [18 Metinler](../18-metinler.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] Komut satırı ayrıştırıcısı: arayüzden bağımsız, saf Dart. Boşluklu, büyük harfli ve Türkçe karakterli servis adları; aynı adı taşıyan iki servis.
- [ ] Öneriler: izin ve servis durumuna göre komut, sonra servis.
- [ ] Çıktı listesi, `help`, `status`, `clear`; log ve komut sonucu aynı kaydın içinde güncellenir.
- [ ] Komut gönderme ve izleme ekran 9'daki kodla **ortaktır**; ikinci bir komut akışı yazılmaz.
- [ ] Panelde onay; izinsiz komutun 403 akışı.
- [ ] Ekran 6'ya "Konsol" satırı, `/servers/:id/console` rotası.
- [ ] Dikey, yatay, klavye açık ve kapalı düzen.
- [ ] Bileşen galerisine `Chip/Command`, `Console/Panel` ve `Console/Entry`.

## Kapsam dışı
- Backend ve ajan değişikliği, yeni uç, yeni izin, yeni eylem.
- Kabuk, dosya işlemi, oyunun kendi komutları (duyuru, oyuncu atma).
- Çıktının cihazda saklanması veya dışa aktarılması.

## Bitti ölçütü
- [ ] Ayrıştırıcı testleri: bilinmeyen komut, eksik servis, bilinmeyen servis, boşluklu ad, aynı ad, `RESTART` ve `lıst` gibi harf durumları.
- [ ] Dört rolde öneriler doğru; izleyici yalnızca `status`, `help` ve `clear` görür (test).
- [ ] İzni olmayan komut elle yazılınca istek gider, 403 metni çıkar ve servisler yenilenir (test).
- [ ] Onay verilmeden durdurma veya yeniden başlatma isteği gitmez (test).
- [ ] Çevrimdışı sunucu, başarısız komut, zaman aşımı, boş log ve bağlantı hatası test edildi.
- [ ] 200 satırlık log akarken ve klavye oynarken yalnızca görünen satırlar kurulur (test).
- [ ] 1.3 yazı ölçeğinde, dikey ve yatayda, klavye açıkken taşma yok (test).
- [ ] Gerçek backend ve ajanla **dört rolde** elle denendi (E-1 bu ekranı kapsamaz). Yapılamadıysa PR'da "denenmedi" yazılır.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
