# [A-9] Terminal programı ve sunucuda açma

**Paket:** A-9 · **Kulvar:** Ajan · **Gereksinimler:** FR-39

**Bağımlı olduğu:** [A-8](A-8-agent-groups.md), [B-14](B-14-terminal.md)

**Sıra:** Bu kulvarda başka açık iş veya PR varken başlama.

**Dal:** `feat/a9-terminal`

## Amaç
Sunucuya root erişimi olan kişinin tek komutla açıp kapattığı, seçilen Linux kullanıcısıyla kabuk açan ayrı program.

## Önce oku
- [AGENTS.md](../../AGENTS.md) (kurallar)
- [20 Terminal](../20-terminal.md) (tamamı)
- [03 Ajan dağıtımı](../03-mimari.md#ajan-dağıtımı)
- [12 Ajan kurulumu](../12-kurulum-ve-yayin.md#ajan-kurulumu-izlenen-sunucu)
- [18 Ajan terminali](../18-metinler.md#ajan-terminali)
- [08 Kodlama Standartları](../08-kodlama-standartlari.md)
- [09 Test Stratejisi](../09-test-stratejisi.md)

## Yapılacaklar
- [ ] `cmd/terminal`: `poll`, akış, PTY, yeniden boyutlandırma, süreç grubunu kapatma.
- [ ] `serverhelm-agent terminal enable | disable | status`; kullanıcı denetimi, parolasız `sudo` ve `docker` grubu uyarısı.
- [ ] Unit dosyası, `install.sh` ve betiğin testi: kurar ama açmaz, güncellemede korur, kaldırmada siler.
- [ ] Politika testi: süreç başlatma yalnızca iki klasörde; `cmd/agent` onlara bağımlı değil.
- [ ] `agent-sim`: kabuk açmayan, yazılanı geri yazan sahte terminal; geliştirme ve mobil deneme için.
- [ ] 12'ye derleme, açma ve kapatma adımları.

## Kapsam dışı
- `serverhelm-agent`'ın yetkilerini veya systemd kısıtlarını genişletmek.
- Root olarak kabuk, dosya aktarma, Linux dışı sistemler.

## Bitti ölçütü
- [ ] [20 Testler](../20-terminal.md#testler): Ajan maddeleri otomatik.
- [ ] Gerçek sunucuda: `sudo` parola sorar, `nano` ve `htop` çalışır, `disable` sonrası bağlanılamaz; tünel üzerinden 30 dk açık kalır.
- [ ] `systemctl show serverhelm-agent` kısıtları bu paketten önceki değerlerle aynı.
- [ ] CI yeşil; PR açıklamasında çalıştırılan test komutları ve sonuçları var.

## Dosya sınırı
`agent/`, `deploy/agent/`, `docs/12-kurulum-ve-yayin.md`. Dışına çıkma; gerekiyorsa sor.

Belgelerde yanıtı olmayan bir karar gerekiyorsa varsayımla ilerleme: GitHub issue'suna yaz; GitHub kullanılmıyorsa proje sahibine sor.
