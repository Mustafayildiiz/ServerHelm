# 09 - Test Stratejisi

Modüle özgü senaryolar her [modül belgesinin](README.md#modüller) "Testler" bölümündedir. Burada katmanlar ve ortak kurallar vardır.

| Katman | Araç | Kapsam |
|---|---|---|
| Go birim | `go test` | Authorizer, durum makinesi, uyarı koşulları, doğrulama |
| Go entegrasyon | `go test` + gerçek PostgreSQL (`TEST_DATABASE_URL`) | HTTP uçları uçtan uca, transaction ve benzersizlik kuralları |
| Ajan | `go test` + sahte Docker istemcisi + `httptest` | Eşleştirme, komut yürütme, tampon, yeniden bağlanma |
| Mobil birim/widget | `flutter test` | Notifier'lar, ekran durumları, yetkiye göre görünürlük |
| Elle | gerçek telefon | QR, push, App Link, cam efekti, demo senaryosu |

## Kurallar
- Her entegrasyon testi kendi geçici şemasında çalışır; testler paralel koşabilir.
- Zaman `Clock` ile ilerletilir; testte `sleep` yoktur.
- FCM ve SMTP arayüz arkasında sahtedir; testler dış ağa çıkmaz.
- Hata düzeltmesi, hatayı yakalayan testle birlikte gelir.

## Zorunlu genel testler
1. **Yetki matrisi:** [06](06-kimlik-ve-yetki.md#rol--izin-matrisi)'daki her rol × izin hücresi tablo testidir. Ayrıca her ayarlanabilir kod, ön ayardan bağımsız olarak tek başına açık ve kapalı denenir; servis yetkilerinde üç kapsam da denenir.
2. **Rota taraması:** Kayıtlı her `/api/v1` rotası bir beklenen izin listesinde bulunmak zorundadır; listede olmayan yeni rota testi düşürür. Her rota tokensız çağrılınca 401 döner (kimlik uçları hariç).
3. **IDOR:** Üye olunmayan sunucunun her alt kaynağı 404 döner.
4. **Kimlik ayrımı:** Ajan anahtarı `/api/v1`'de, kullanıcı token'ı `/agent/v1`'de 401 alır.
5. **Migration:** Boş veritabanında tam ileri, tam geri, tekrar ileri.
6. **Sözleşme:** `mobile/assets/fake/` örnekleri mobil modellerle ayrıştırılır; backend entegrasyon testleri yanıt alanlarını [11](11-api-sozlesmesi.md) ile karşılaştırır.
7. **Ajan güvenliği:** `agent/` içinde `os/exec` içe aktarımı varsa test düşer ([terminal](20-terminal.md#servis) programının iki klasörü hariç).

## Ekran turu
`mobile/integration_test/screens_test.dart`, 05'teki ekranları dört rolle açar. CI'da çalışmaz; çalışan backend, örnek veri ve eşleşmiş ajan ister. `mobile/` içinde:

```powershell
flutter test integration_test/screens_test.dart -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:8080 --dart-define=SEED_PASSWORD=<örnek veri parolası>
```

## CI (GitHub Actions)
| İş | Adımlar |
|---|---|
| `backend` | `go vet`, `golangci-lint`, sqlc çıktısı güncel mi, `go test -race ./...` (PostgreSQL servisi ile) |
| `agent` | `go vet`, `golangci-lint`, `go test -race ./...`, linux/amd64 ve linux/arm64 derleme |
| `mobile` | `dart format --set-exit-if-changed`, `flutter analyze`, `flutter test` |
| `secrets` | `gitleaks` |

İlk üç iş yalnızca kendi klasörü veya kendi iş akışı dosyası değişince çalışır; `secrets` her zaman çalışır.

GitHub kullanılmıyorsa aynı adımlar yerelde çalıştırılır ve çıktıları işin özetine yazılır.

## Elle test
[05 - Demo senaryosu](05-ui-ux.md#demo-senaryosu) ve [12 - Yayın kontrolü](12-kurulum-ve-yayin.md#yayın) her sürümde uygulanır.
