# [A-7] Tek komutla servis paylaşma

**Paket:** A-7 · **Kulvar:** Ajan · **Gereksinimler:** FR-30

**Bağımlı olduğu:** [A-6](A-6-agent-install.md)

**Dal:** `feat/a7-agent-add`

## Amaç
Çalışan bir konteyneri yeniden oluşturmadan tek komutla mobilde göstermek (K-76).

## Önce oku
- [AGENTS.md](../../AGENTS.md)
- [Modül: Telemetri](../moduller/telemetri.md#servis-senkronu)
- [18 Metinler](../18-metinler.md#ajan-terminali)

## Yapılacaklar
- [ ] `list`, `add <ad>`, `remove <ad>` komutları; liste `/etc/serverhelm/services`.
- [ ] Servis senkronu, olay akışı ve komut yürütme listeyi etiketle birlikte dikkate alır.
- [ ] `install.sh --uninstall` listeyi siler.

## Kapsam dışı
- Backend ve mobil değişikliği.
- Docker dışındaki servisler.

## Bitti ölçütü
- [ ] Listedeki etiketsiz konteynerin durması 60 sn beklemeden bildirilir (test).
- [ ] Paylaşılmayan konteyner incelenmez, bildirilmez, komutu reddedilir (test).
- [ ] `remove` sonrası komut, ajan yeniden başlatılmadan reddedilir (test).
- [ ] Liste okunamıyorsa servis listesi gönderilmez (test).
- [ ] Gerçek sunucuda etiketsiz bir konteynerle denendi.
