# [P-1] Proje sahibinin hazırlıkları: WSL, Firebase, Cloudflare Tunnel, e-posta

**Paket:** P-1 · **Kulvar:** Proje sahibi · **Gereksinimler:** -

**Bağımlı olduğu:** yok, hemen başlanabilir

**GitHub kopyası (isteğe bağlı):** [#2](https://github.com/Mustafayildiiz/ServerHelm/issues/2)

## Amaç
Agent'ların yapamayacağı kurulumları ve ücretsiz hesapları tamamlamak. **Bu iş proje sahibine aittir; agent'a verilmez.** İlk madde (WSL) A-2 ve A-6'dan önce, kalanı E-2'den önce gerekir; Firebase, M-7'nin gerçek cihaz denemesinde de kullanılır.

## Önce oku
- [12 Kurulum ve Yayın](../12-kurulum-ve-yayin.md)

## Yapılacaklar
- [ ] WSL2 Ubuntu: `wsl --install -d Ubuntu`, ardından Docker Desktop → Settings → Resources → WSL integration → Ubuntu açık. systemd ve ağ ayarı: 12 - WSL2'de geliştirme.
- [ ] Firebase projesi ve `com.serverhelm.app` Android uygulaması; `google-services.json` → `mobile/android/app/`.
- [ ] Firebase servis hesabı anahtarı → `deploy/secrets/fcm.json`.
- [ ] SMTP sağlayan ücretsiz e-posta servisi; alt alan adı doğrulaması.
- [ ] Cloudflare Tunnel; tek düzeyli yeni alt alan adı → `http://backend:8080`; mevcut DNS kayıtlarına dokunulmaz.
- [ ] Android yayın imza anahtarı ve SHA-256 parmak izi.
- [ ] Değerleri `.env.production` içine yaz.

## Kapsam dışı
- Issue'ya veya repoya anahtar, token, gerçek alan adı **yazma**; depo herkese açık.

## Bitti ölçütü
- [ ] Ubuntu içinde `docker ps` çalışıyor.
- [ ] Yukarıdaki dosyalar yerelde var ve `git status` hiçbirini göstermiyor.
