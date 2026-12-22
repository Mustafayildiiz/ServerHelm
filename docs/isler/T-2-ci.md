# [T-2] CI iş akışları ve sır taraması

**Paket:** T-2 · **Kulvar:** Temel · **Gereksinimler:** NFR-04

**Bağımlı olduğu:** [T-1](T-1-skeleton.md)

**Dal:** `feat/t2-ci`

**GitHub kopyası (isteğe bağlı):** [#3](https://github.com/Mustafayildiiz/ServerHelm/issues/3)

## Amaç
Her PR'ı otomatik denetleyen dört iş akışını kurmak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [09 Test Stratejisi](../09-test-stratejisi.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)

## Yapılacaklar
- [ ] 09 - CI tablosundaki `backend`, `agent`, `mobile`, `secrets` işlerini yaz; ilk üçü yalnızca kendi klasörü **veya kendi iş akışı dosyası** değişince, `secrets` her zaman çalışsın.
- [ ] `backend` işinde PostgreSQL 15+ servisi ve `TEST_DATABASE_URL` ver.
- [ ] sqlc güncellik adımı `backend/sqlc.yaml` yokken atlansın (dosyayı B-1 ekleyecek ve `.github/`'a dokunamayacak).
- [ ] `golangci-lint` ayarı ve gitleaks ayarı (`.gitleaks.toml`). `shagt_` ile başlayan ajan anahtarları için kural ekle.
- [ ] `google-services.json` olmadan mobil işin geçtiğini doğrula.
- [ ] İş akışlarına en az yetki ver (`permissions: contents: read`).

## Kapsam dışı
- Dağıtım, sürüm yayınlama, APK imzalama.

## Bitti ölçütü
- [ ] Bu PR'da dört iş de çalışıyor ve yeşil.
- [ ] Yalnızca `mobile/` değişen bir PR'da Go işleri çalışmıyor.
- [ ] Sahte bir `shagt_` anahtarı yerelde gitleaks tarafından yakalanıyor (repoya eklenmeden).
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
Kök dosyalar, `.github/` ve ilk iskelet. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
