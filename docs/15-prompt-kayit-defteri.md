# 15 - Prompt Kayıt Defteri

Proje PDD (prompt odaklı geliştirme) ile yürütülür: **issue metni prompt'un kendisidir**. Her birleşen PR için bir satır eklenir.

| Issue / PR | Paket | FR | Araç / model | Çıktı özeti | İncelemede bulunanlar | Belgeye etkisi |
|---|---|---|---|---|---|---|
| #31 | - | - | Claude Code / Opus 5.6 | Depo belgeleri kendine yeterli hale getirildi: 30 iş paketi, ekran görüntüleri, metinler | yok | 05, 08-14, 17, 18, README, AGENTS, `isler/`, `moduller/`, design-system, `docs/ekranlar/` |
| #1 / #32 | T-1 | - | Antigravity / Gemini Neon | Derlenen depo iskeleti ve yerel geliştirme ortamı | Derleme çıktısı `agent/agent` yanlışlıkla commit edildi; #33 ile kaldırıldı | `mobile/README.md` |
| #33 | T-1 | - | Antigravity / Gemini Neon | Yanlışlıkla eklenen ajan ikili dosyası kaldırıldı, `.gitignore` güncellendi | yok | yok |
| #3 / #34 | T-2 | NFR-04 | Antigravity / Gemini Neon | CI iş akışları ve sır taraması | İlk CI koşusu farklı Flutter sürümü yüzünden uyarı verdi; sürüm 3.47.6'ya sabitlendi | yok |
| #4 / #35 | B-1 | FR-43 | Antigravity / Gemini Neon | Veritabanı şeması, rol matrisi, sqlc ve geliştirme seed'i | `repository/tx.go` paket yorumu aynı PR'da eklendi | yok |
| #5 / #36 | B-2 | NFR-04, NFR-09 | Antigravity / Gemini Neon | Ortak HTTP katmanı, hata eşlemesi, hız sınırlayıcı ve iş çalıştırıcısı | yok | yok |
| #9 / #37 | B-3 | FR-01, 02, 03, 05, 06, 07 | Claude Code / Opus 5.6 | Hesap, oturum, e-posta doğrulama ve parola uçları | yok | yok |
| #10 / #38 | B-4 | FR-10, 13, 14, 43, 50, 60, 80 | Claude Code / Opus 5.6 | Authorizer, denetim yazıcısı ve sunucu uçları | yok | yok |
| #6 / #39 | A-1 | FR-10, 11, 12, 15 | Claude Code / Opus 5.6 | Ajan çekirdeği: API istemcisi, eşleştirme, heartbeat | Ajan bazı geçerli anahtar biçimlerini reddediyordu, aynı PR'da düzeltildi; lint "adres" sözcüğünü hata saydı (#40); beş terminal metni belgede yoktu (#41) | yok |
| #40 | T-2 | - | Claude Code / Opus 5.6 | `misspell` denetimi "adres" sözcüğünü artık hata saymıyor | yok | yok |
| #41 | - | - | Claude Code / Opus 5.6 | Ajan terminalinin eksik beş hata metni belgeye eklendi | yok | 18 |
| #11 / #42 | B-5 | FR-10, 11, 12, 15 | Claude Code / Opus 5.6 | Eşleştirme, heartbeat, çevrimdışı tespiti ve anahtar iptali | yok | yok |
| #18 / #43 | A-3 | FR-30 | Claude Code / Opus 5.6 | Etiketli konteynerlerin servis senkronu | Compose geçici adı istisnası belgede yoktu; #44 ile yazıldı | yok |
| #44 | - | - | Claude Code / Opus 5.6 | Tam servis listesine Compose yenileme istisnası yazıldı | yok | `moduller/telemetri.md` |
| #12 / #45 | B-6 | FR-06, 40, 41, 42, 44, 45, 46, 47 | Claude Code / Opus 5.6 | Üyeler, servis izinleri, davetler ve bağlantı sayfaları | yok | yok |
| #7 / #46 | M-1 | NFR-05, 06, 07 | Claude Code / Opus 5.6 | Tema, ortak bileşenler ve uyarlanabilir iskelet | Büyük yazıda ad bölünmesi ve kart altı boşluk, yatayda klavyeyle alt sayfa taşması aynı PR'da; alan iç boşluğu #53'te, düşük kontrast #66'da düzeltildi | `mobile/README.md` |
| #19 / #47 | A-4 | FR-31, 32, 33, 34 | Claude Code / Opus 5.6 | Ajanda komut yürütme ve log okuma | Üç test CI'da kararsızdı; aynı PR'da düzeltildi | yok |
| #20 / #48 | A-5 | - | Claude Code / Opus 5.6 | Ajan simülatörü (`agent-sim`) | İki davranış testsizdi; testleri #50 ile eklendi | 12 |
| #13 / #49 | B-7 | FR-30, 31, 32, 33, 34, 36, 54, 62, 80 | Claude Code / Opus 5.6 | Servis senkronu, komut kuyruğu ve log | yok | yok |
| #50 | A-5 | - | Claude Code / Opus 5.6 | Simülatör testlerindeki iki boşluk kapatıldı | yok | yok |
| #8 / #51 | M-2 | FR-02, NFR-05 | Claude Code / Opus 5.6 | Ağ katmanı, modeller, sahte API, oturum ve rotalar | Yenileme hatasında sarmalanan hata ve son sunucu silinince sahte API davranışı aynı PR'da düzeltildi | `mobile/README.md` |
| #14 / #52 | B-8 | FR-20, 21, 22, 24 | Claude Code / Opus 5.6 | Metrik alma, saatlik özet, grafik ve temizlik işi | yok | yok |
| #22 / #53 | M-3 | FR-01, 02, 05, 06 | Claude Code / Opus 5.6 | Giriş, kayıt, parola sıfırlama ve e-posta doğrulama ekranları | Kayıtta yazılanlar parola kaydedilmeden siliniyordu, alan iç boşluğu tasarımdan farklıydı; aynı PR'da düzeltildi | `mobile/README.md` |
| #15 / #54 | B-9 | FR-04, 50, 51, 52, 53, 54, 55 | Claude Code / Opus 5.6 | Uyarı kuralları, uyarı motoru, bildirimler ve push | Sessiz saat metin olarak karşılaştırılıyordu, aynı PR'da düzeltildi; başarısız `start` yanlış uyarı açıyor, zaman aşımlı `stop` çökmeyi gizliyordu, parola sıfırlama cihaz token'larını silmiyordu (#55, #59) | yok |
| #55 | - | - | Claude Code / Opus 5.6 | Beklenen durdurma ve parola sıfırlama kuralları netleştirildi (K-58 - K-61) | yok | 06, 11, 13, `moduller/` (hesap, komut, rol, uyarı) |
| #56 | - | - | Claude Code / Opus 5.6 | README'den agent ile geliştirme bölümü kaldırıldı | yok | README |
| #57 | - | - | Claude Code / Opus 5.6 | Örnek verideki kişi adları değiştirildi | yok | 11, 12 |
| #16 / #58 | B-10 | FR-23, 61, 80 | Claude Code / Opus 5.6 | Denetim kaydı listesi, raporlar ve sözleşme tarama testleri | yok | yok |
| #59 | - | FR-06, 31, 54 | Claude Code / Opus 5.6 | K-58, K-59 ve K-60 backend'e uygulandı | Elle bozma denemesinde bir korumanın testi yoktu; aynı PR'da eklendi | yok |
| #23 / #60 | M-4 | FR-10, 11, 12, 13, 14, 15, 80 | Claude Code / Opus 5.6 | Genel, sunucu listesi, eşleştirme ve sunucu detayı ekranları | Terk edilen sayfa açık kalıyordu, klavye alanı örtüyordu, liste yenilenmiyordu, "multiple heroes" hatası vardı; aynı PR'da düzeltildi. Eşleşme durumu ve eksik metinler #61-#63'te giderildi | `mobile/README.md` |
| #61 | - | - | Claude Code / Opus 5.6 | `agent_paired` alanı ve eksik ekran metinleri belgeye eklendi (K-62) | Mobil sözleşme testi alan modele eklenene kadar başarısızdı; #62 ile geçti | 11, 13, 17, 18 |
| #62 | - | - | Claude Code / Opus 5.6 | Sunucu yanıtına `agent_paired` eklendi (backend, mobil, ajan) | yok | yok |
| #24 / #63 | M-5 | FR-21, 30, 31, 32, 34, 36, 80 | Claude Code / Opus 5.6 | Metrik grafikleri, servis listesi ve servis detayı | Servis adları bölünüyordu ve log komutu kaybolunca ekrandan çıkış hatalıydı; aynı PR'da düzeltildi | `mobile/README.md` |
| #65 | - | NFR-06, 07 | Claude Code / Opus 5.6 | Yeni görünüm, görünüm ayarları ve M-9 paketi belgelendi (K-63 - K-69) | yok | 02, 05, 07, 10, 13, 14, 17, README, `isler/`, design-system, `docs/ekranlar/` |
| #64 / #66 | M-9 | NFR-06, 07 | Claude Code / Opus 5.6 | Yeni görünüm, cam hap menü, görünüm ayarları ve akıcılık | Büyük yazıda segment etiketi tek satırda kalmıyordu; aynı PR'da düzeltildi | `mobile/README.md` |
| #25 / #67 | M-6 | FR-40, 41, 42, 44, 45, 46, 47 | Claude Code / Opus 5.6 | Üyeler, servis izinleri, davet oluşturma ve davete katılma ekranları | Kaydedilen değişiklik hemen görünmüyor, davet kodu geri dönüşte unutulmuyor, üye adresi taşıyordu; aynı PR'da düzeltildi | `mobile/README.md` |
| #26 / #68 | M-7 | FR-02, 03, 04, 07, 50, 51, 52, 53, 55 | Claude Code / Opus 5.6 | Uyarılar, bildirimler, ayarlar ve FCM push | Push kanalı adının UTF-8 hatası, değişen cihaz token'ının yeniden kaydı, alt sayfada grup görünürlüğü ve hataya kaydırma aynı PR'da düzeltildi; kaydetme metinleri ve sessiz saat mesajı #70, #71'de | `mobile/README.md` |
| #27 / #69 | M-8 | FR-23, 61, 62, 80 | Claude Code / Opus 5.6 | Raporlar ve denetim kaydı ekranları | yok | `mobile/README.md` |
| #70 | - | - | Claude Code / Opus 5.6 | Kaydedilen kural, tercih ve ad için metinler eklendi | yok | 17, 18 |
| #71 | - | FR-04, 50, 53 | Claude Code / Opus 5.6 | Kaydetme onayları ve sessiz saat mesajı uygulandı | yok | yok |
| #17 / #72 | A-2 | FR-20, 24 | Claude Code / Opus 5.6 | Ajanda metrik toplama, tampon ve gönderim | yok | `moduller/telemetri.md` |
| #21 / #73 | A-6 | - | Claude Code / Opus 5.6 | Ajan kurulum betiği ve systemd birimi | yok | 12 |
| #74 | - | FR-12, 14, 21, NFR-05, 06, 07 | Claude Code / Opus 5.6 | Genel ekranında yana kayan sunucu kartları (K-70) | Ekran görüntüleri eski kalmıştı; #75 ile yenilendi | 05, 13, 17, design-system, `mobile/README.md` |
| #75 | - | - | Claude Code / Opus 5.6 | Genel ekranı görüntüleri ve README proje durumu güncellendi | yok | README, design-system, `docs/ekranlar/` |

**Nasıl doldurulur:** Satırı PR'ı birleştiren kişi ekler (paralel PR'larda çakışma olmasın diye agent'lar bu dosyayı değiştirmez). "İncelemede bulunanlar" sütununa elle düzeltilen hata yazılır; yoksa "yok".

**#31-#75 geçmişi sonradan toplu dolduruldu.** Kaynak: PR açıklamaları, commit geçmişi ve yerel oturum kayıtları; #32-#36 için araç ve model proje sahibinin bildirimidir. GitHub'da inceleme yorumu olmadığı için "İncelemede bulunanlar" sütunu, PR ve commit metinlerinde kayıtlı hataları ve sonraki PR'larla yapılan düzeltmeleri gösterir.
