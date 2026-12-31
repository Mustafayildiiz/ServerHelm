# ServerHelm Belgeleri

Bu klasör projenin **ana kaynağıdır**. Obsidian notları buradan eşitlenir.

| No | Belge | Ne zaman okunur |
|---|---|---|
| 01 | [Genel Bakış](01-genel-bakis.md) | İlk kez; kapsam ve V2 sınırı |
| 02 | [Gereksinimler](02-gereksinimler.md) | FR/NFR kimlikleri |
| 03 | [Teknik Mimari](03-mimari.md) | Depo yapısı, durum makinesi, varsayılan değerler |
| 04 | [Veritabanı](04-veritabani.md) | Şema, silme ve saklama kuralları |
| 05 | [UI/UX](05-ui-ux.md) | Ekran listesi, rotalar, demo |
| 06 | [Kimlik ve Yetki](06-kimlik-ve-yetki.md) | Yetki modeli, ön ayarlar, yetki verme sınırı, hız sınırları |
| 07 | [Riskler](07-riskler.md) | |
| 08 | [Kodlama Standartları](08-kodlama-standartlari.md) | Her kod işinde |
| 09 | [Test Stratejisi](09-test-stratejisi.md) | Her kod işinde |
| 10 | [Yol Haritası](10-yol-haritasi.md) | İş paketleri ve bağımlılıklar |
| 11 | [API Sözleşmesi](11-api-sozlesmesi.md) | Uç yazan veya çağıran her iş |
| 12 | [Kurulum ve Yayın](12-kurulum-ve-yayin.md) | Ortam değişkenleri, çalıştırma, yayın |
| 13 | [Karar Kaydı](13-karar-kaydi.md) | "Neden böyle?" |
| 14 | [İzlenebilirlik](14-izlenebilirlik.md) | FR → uç → tablo → ekran → paket |
| 15 | [Prompt Kayıt Defteri](15-prompt-kayit-defteri.md) | PR birleşince |
| 16 | Demo Kılavuzu | E-3 paketinde yazılır |
| 17 | [Ekran Ayrıntıları](17-ekran-ayrintilari.md) | Mobil işlerde; görüntü, metin ve davranış |
| 18 | [Metinler](18-metinler.md) | Kullanıcıya görünen metin üreten her iş |
| 19 | [Yasal Metinler](19-yasal-metinler.md) | Yeni veri, saklama süresi veya dış hizmet ekleyen her iş |
| 20 | [Terminal](20-terminal.md) | Terminal işlerinde (B-14, A-9, M-17); sözleşmesi de buradadır |
| - | [**İş Paketleri**](isler/README.md) | Ne yapılacağını seçerken; görev tanımları |

Tasarım değerleri: [MASTER](../design-system/serverhelm/MASTER.md) · [Bileşen ölçüleri](../design-system/serverhelm/BILESENLER.md)

## Modüller
[Hesap ve Kimlik](moduller/hesap-ve-kimlik.md) · [Cihaz Eşleştirme](moduller/cihaz-eslestirme.md) · [Telemetri](moduller/telemetri.md) · [Komut Kuyruğu](moduller/komut-kuyrugu.md) · [Rol Yönetimi](moduller/rol-yonetimi.md) · [Uyarılar ve Bildirimler](moduller/uyarilar-ve-bildirimler.md) · [Denetim Kaydı](moduller/denetim-kaydi.md) · [Raporlar](moduller/raporlar.md) · [AI Özeti (V2)](moduller/ai-ozeti.md)

## Çelişki olursa
Uç ve alan adlarında **11**, şemada **04**, yetkide **06**, davranışta **modül belgesi**, ekran davranışı ve metinlerinde **17** ve **18**, rotalarda **05**, renk ve ölçüde **design-system** geçerlidir. Görüntüler yalnızca yerleşimi gösterir. Düzeltme yolu: [AGENTS.md](../AGENTS.md#paralel-çalışma-kuralları).
