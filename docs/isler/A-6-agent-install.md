# [A-6] Kurulum betiği ve systemd

**Paket:** A-6 · **Kulvar:** Ajan · **Gereksinimler:** -

**Bağımlı olduğu:** [A-2](A-2-agent-metrics.md), [A-4](A-4-agent-commands.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/a6-agent-install`

**GitHub kopyası (isteğe bağlı):** [#21](https://github.com/Mustafayildiiz/ServerHelm/issues/21)

## Amaç
Ajanı Linux sunucuya tek komutla kurmak.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [12 Kurulum ve Yayın](../12-kurulum-ve-yayin.md)
- [03 Mimari](../03-mimari.md)
- [Modül: Cihaz Eşleştirme](../moduller/cihaz-eslestirme.md)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] `deploy/agent/install.sh --url …`: binary, `serverhelm` kullanıcısı, `docker` grubu, `/etc/serverhelm/agent.env`, `STATE_DIR` (sahibi `serverhelm`, `0700`), unit dosyası. Tekrar çalıştırılınca güncelleme yapar, anahtarı silmez.
- [ ] `--uninstall` seçeneği.
- [ ] systemd unit: `Restart=always`, `NoNewPrivileges`, `ProtectSystem=strict`, `ProtectHome`, yalnızca `STATE_DIR` yazılabilir. `docker` grubu ve metrik okuma çalışmaya devam etmeli.
- [ ] Windows'ta linux/amd64 ve linux/arm64 derleme komutlarını 12'ye ekle.

## Kapsam dışı
- Paket deposu (deb/rpm), otomatik güncelleme.

## Bitti ölçütü
- [ ] Ubuntu'da (WSL2 systemd yeterli): kur → `pair` → `active (running)` → yeniden başlatma sonrası da çalışıyor. Komut çıktıları PR'da.
- [ ] `shellcheck` temiz. Betik LF satır sonlu.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`agent/`, `deploy/agent/`. Dışına çıkma; gerekiyorsa sor. İşinle ilgili belge düzeltmesi serbesttir, `docs/04`, `06`, `11` ve `18` hariç.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
