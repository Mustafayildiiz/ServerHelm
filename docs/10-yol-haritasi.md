# 10 - Yol Haritası

Takvim yoktur; sıra **bağımlılıkla** belirlenir. Temel aşamadan sonra iş üç kulvarda, aynı anda 2-3 agent ile ilerler. Her paketin ayrıntılı görev tanımı: [docs/isler](isler/README.md).

## Kulvarlar
| Kulvar | Sahip olduğu klasörler |
|---|---|
| **T** Temel | Kök dosyalar, `.github/`, ilk iskelet (yalnızca Aşama 0) |
| **B** Backend | `backend/`, `deploy/docker-compose*.yml`, `.env.example` |
| **A** Ajan | `agent/`, `deploy/agent/` |
| **M** Mobil | `mobile/` |

Bir kulvarda aynı anda tek agent çalışır. Kulvarlar arası tek bağ [API sözleşmesidir](11-api-sozlesmesi.md).

## Aşama 0: Temel (sırayla, tek agent)
| Paket | İçerik | Bağımlı | Bitti ölçütü |
|---|---|---|---|
| T-1 | Depo iskeleti, `.gitignore`, `.env.example`, geliştirme compose'u, `/healthz`, boş ajan ve Flutter uygulaması | - | Üçü de derleniyor, `/healthz` 200 |
| T-2 | CI iş akışları ve gitleaks | T-1 | Dört iş yeşil |

## Aşama 1-3: Paralel kulvarlar
### Backend
| Paket | İçerik | Bağımlı | Belgeler |
|---|---|---|---|
| B-1 | 28 tablo migration'ı, roller/izinler, sqlc, geliştirme seed'i | T-2 | 04, 06 |
| B-2 | Ortak HTTP katmanı: hata biçimi, sayfalama, rate limit, loglama, `Clock` | T-2 | 08, 11 |
| B-3 | Kimlik: kayıt, giriş, yenileme, doğrulama, sıfırlama, profil, e-posta | B-1, B-2 | 06, hesap-ve-kimlik |
| B-4 | `Authorizer`, denetim yazıcısı, sunucu CRUD, rota taraması testi | B-3 | 06, denetim-kaydi |
| B-5 | Eşleştirme, heartbeat, offline tespiti | B-4 | cihaz-eslestirme |
| B-6 | Üyeler, servis izinleri, davetler, `/davet` ve `/sifirla` sayfaları, assetlinks | B-4 | rol-yonetimi |
| B-7 | Servis senkronu, komut kuyruğu, log | B-5 | telemetri, komut-kuyrugu |
| B-8 | Metrik alma, özet, grafik, temizlik işi | B-5 | telemetri |
| B-9 | Uyarı kuralları, motor, bildirim, FCM, tercihler | B-7, B-8 | uyarilar-ve-bildirimler |
| B-10 | Denetim listeleme, raporlar | B-6, B-7, B-9 | denetim-kaydi, raporlar |
| B-12 | Üye bazlı yetkiler: ön ayarlar, yetki kaydı, geçiş | B-11 | 06, rol-yonetimi |
| B-13 | Hesap silme, denetim kaydının saklama süresi | B-12 | 04, 06, hesap-ve-kimlik |
| B-14 | Terminal: yetki, oturum ve canlı akış | B-12 | 20 |
| B-15 | Sistem bilgisi: heartbeat alanı, saklama ve `Server.system` | B-8 | telemetri, 11 |

### Ajan
| Paket | İçerik | Bağımlı | Belgeler |
|---|---|---|---|
| A-1 | API istemcisi, bekleme/yeniden deneme, `pair` (QR), `run`, heartbeat | T-2 | cihaz-eslestirme, 11 |
| A-2 | Metrik toplama ve tampon | A-1 | telemetri |
| A-3 | Docker senkronu (etiket, olaylar, tam liste) | A-1 | telemetri |
| A-4 | Komut yürütme (start/stop/restart/logs_tail) | A-3 | komut-kuyrugu |
| A-5 | Simülatör | A-1 | 12 |
| A-6 | Kurulum betiği ve systemd | A-2, A-4 | 12 |
| A-9 | Terminal programı ve sunucuda açma | A-8, B-14 | 20 |
| A-10 | Ping, güç, miktar ve yeniden başlatma bilgisini toplama | A-8 | telemetri, 11 |

Ajan paketleri backend'i beklemez: testler `httptest` ile sözleşmeye göre yazılır.

### Mobil
| Paket | İçerik | Bağımlı | Ekranlar |
|---|---|---|---|
| M-1 | Tema token'ları, ortak bileşenler, cam/düşük efekt | T-2 | - |
| M-2 | Ağ katmanı, modeller, sahte API, yönlendirme, oturum | T-2 | - |
| M-3 | Kimlik ekranları | M-1, M-2 | 1, 2, 18-23 |
| M-4 | Genel, sunucu listesi, ekle/eşleştir, detay | M-3 | 3-6 |
| M-5 | Metrikler, servis listesi, servis detayı | M-4 | 7-9 |
| M-9 | Yeni görünüm (renk, yazı, kadran, cam hap menü), Görünüm ayarları, performans | M-5 | 1-9, 18-23; 17'nin Görünüm bölümü |
| M-6 | Üyeler, servis izinleri, davet oluştur, daveti kabul et | M-9 | 12-14, 25 |
| M-7 | Uyarılar, uyarı detayı, kurallar, bildirim tercihleri, FCM | M-9 | 10, 11, 17, 24 |
| M-8 | Raporlar, denetim kaydı | M-9 | 15, 16 |
| M-10 | Konsol | E-1 | 26 |
| M-12 | Üye bazlı yetkiler: üyeler ve üye yetkileri ekranları | B-12 | 12-14, 25 |
| M-13 | Genel ekranında servisler, son 24 saat ve son işlemler | M-12 | 3 |
| M-16 | Hesap silme | B-13, M-15 | 17, 22, 28, 30 |
| M-17 | Terminal | A-9, M-15 | 6, 13, 28, 31 |
| M-18 | Ana ekran widget'ları | M-15 | 17'nin widget bölümü |
| M-19 | Açılış ekranı | M-18 | 17'nin ortak kuralları |
| M-20 | Genel kartında ping ve pil, sunucu detayında Sistem bölümü | B-15, M-19 | 3, 6 |
| M-21 | Arayüzü kişiselleştirme | M-17, M-20 | 3, 4, 17, 31 - 35 |

M-9, M-6'dan **önce** yapılır; numarası sonradan eklendiği için büyüktür. M-10, E-1 ile E-2 arasında yapılır. Mobil paketleri `USE_FAKE_API` ile backend'i beklemeden biter.

## Aşama 4: Birleştirme
| Paket | İçerik | Bağımlı |
|---|---|---|
| P-1 | Proje sahibinin hazırlıkları: WSL Ubuntu (A-2'den önce), Firebase, tünel, SMTP. **Erken yapılabilir** | - |
| E-1 | Gerçek backend + ajan + mobil uçtan uca; sözleşme sapmalarının düzeltilmesi | B-10, A-5, A-6, M-5 - M-9 |
| E-2 | Yayın ve yayın kontrol listesi | E-1, M-10, P-1 |
| E-3 | Demo senaryosu provası | E-2 |

## Aşama 5: V2
Zamanlanmış görevler, yedek takibi, oyuncu sayısı, AI özeti. Bu aşama için iş paketi yoktur.
