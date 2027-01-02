# [M-18] Ana ekran widget'ları

**Paket:** M-18 · **Kulvar:** Mobil · **Gereksinimler:** FR-58

**Bağımlı olduğu:** [M-15](M-15-info-pages.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama. M-16 ve M-17'den bağımsızdır.

**Dal:** `feat/m18-home-widgets`

## Amaç
Uygulamayı açmadan uyarıları, seçilen servisleri ve bir sunucunun durumunu görmek; durmuş servisi başlatmak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [17 Ana ekran widget'ları](../17-ekran-ayrintilari.md#ana-ekran-widgetları)
- [06 Kullanıcı kimliği](../06-kimlik-ve-yetki.md#kullanıcı-kimliği) ve `mobile/lib/services/session.dart`
- [11 API Sözleşmesi](../11-api-sozlesmesi.md)
- [18 Durum etiketleri](../18-metinler.md#durum-etiketleri)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] **Önce tasarım:** ayar ekranı. Proje sahibi onaylamadan kodlanmaz.
- [ ] Önce oturum kilidi ve testleri; widget'lar onun üstüne kurulur.
- [ ] Arka plan işi, yenile düğmesi, uygulamadan güncelleme, çıkışta temizlik.
- [ ] Üç widget, boyutları, açık/koyu tema, durumlar ve dokunma hedefleri.
- [ ] Başlat akışı.
- [ ] Ayar ekranı. `MainActivity` `singleTask`'tır ve ikinci bir uygulama örneği aynı yenileme anahtarını kullanır; ayar ekranı ortak kilidin dışında istek göndermez.
- [ ] Yeni paket eklenirse (widget, arka plan işi) bakımı ve lisansı PR'da yazılır; aynı iş az Kotlin koduyla oluyorsa paket eklenmez.
- [ ] `docs/19` ve uygulamadaki gizlilik metninde "Telefonunda kalanlar"a: "Ana ekrana widget eklersen gösterdiği son değerler de telefonunda durur; çıkış yapınca silinir." "Son güncelleme" tarihi yenilenir.

## Kapsam dışı
- Durdurma, yeniden başlatma, grafik, terminal; kilit ekranı, saat ve iOS widget'ları.
- Backend değişikliği ve widget'a özel anahtar (K-104).

## Bitti ölçütü
- [ ] Uygulama ile arka plan işi aynı anda yenilerse backend'e tek yenileme gider ve oturum açık kalır (test).
- [ ] Yenileme yanıtından sonra anahtar saklanmadan istek gitmez (test).
- [ ] Tablodaki her durum; izinsiz veya çevrimdışıyken Başlat görünmez; çift dokunma tek komut (test).
- [ ] Çıkışta widget verisi silinir ve "Giriş yap" görünür (test).
- [ ] Widget yokken arka plan işi çalışmaz (test).
- [ ] Gerçek telefonda: üç widget ekleme, boyut değiştirme, iki tema, yeniden başlatma sonrası; uygulama kapalıyken 24 saat sonra oturum hâlâ açık.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`mobile/`, `docs/17`, `docs/19`, `docs/ekranlar/`. Dışına çıkma; gerekiyorsa sor.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
