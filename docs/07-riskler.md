# 07 - Risk Kaydı

Olasılık / Etki: D = düşük, O = orta, Y = yüksek.

| # | Risk | O | E | Önlem |
|---|---|---|---|---|
| R1 | Backend evdeki bir laptopta çalışıyor: kapanma, internet kesintisi tüm sistemi durdurur | Y | Y | Uyku kapalı; açılışta 90 sn bekleme; compose VPS'e taşınabilir; demo için önceden kayıt |
| R2 | Ajan ↔ backend iletişimi: kopma, çift komut | O | Y | Long-poll, idempotency, en fazla bir kez teslim, durum makinesi testleri |
| R3 | RBAC hatası / IDOR | O | Y | Tek `Authorizer`, matris testi, 404 politikası |
| R4 | Sır sızıntısı (depo herkese açık) | O | Y | `.gitignore`, `.env.example`, CI'da gitleaks, yalnızca hash saklama |
| R5 | Kapsam şişmesi (26 ekran, 29 tablo) | Y | O | V2 sınırı net; ortak bileşenler önce |
| R6 | Docker soketi root'a denk yetki verir | O | Y | Sabit eylem listesi, etiket denetimi, `os/exec` yasağı, belgede açıkça belirtme |
| R7 | FCM / App Link kurulumu yalnızca gerçek cihazda sorun çıkarır | O | O | Erken cihaz denemesi (iş paketi P-1); elle kod ve uygulama içi bildirim yedeği |
| R8 | Cloudflare bölge ayarları ajan isteklerini engeller | D | Y | Yayın kontrol listesi; yalnızca alt alan adına istisna |
| R9 | Paralel agent'lar aynı dosyayı değiştirir veya sözleşmeden sapar | Y | O | Dosya sahipliği ve sözleşme kuralı ([AGENTS.md](../AGENTS.md)), küçük issue, CI |
| R10 | AI üretimli kodda yetki denetimi atlanır | Y | Y | Her uç için yetki testi, elle inceleme |
| R11 | E-postalar spam'e düşer veya kota dolar | O | O | Alt alan adı doğrulaması, yeniden gönderme sınırı, Mailpit yedeği |
| R12 | Demo sırasında ağ/servis kesintisi | O | Y | Ajan simülatörü, önceden kayıt |
| R13 | Emülatörde cam efekti ve push davranışı telefondan farklı | O | D | "Cam efekti" ayarı kapatılabilir; Google Play imajı |
| R14 | Terminal, hesabı ve Linux parolasını ele geçirene sunucunun tamamını verir | D | Y | Sunucuda ayrıca açılır, root değildir, her açılışta parola; yetkiyi yalnızca sahip verir. Kalan risk: [20](20-terminal.md#riskler) |
| R15 | Widget'ın arka planda oturum yenilemesi yarıda kesilir veya uygulamanınkiyle çakışır, kullanıcı oturumdan düşer | O | O | Ortak kilit, yenileme sürerken iptal yok, eşzamanlılık testi, 24 saatlik gerçek telefon denemesi; yedek çözüm K-104 |
