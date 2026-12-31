# Modül: Hesap ve Kimlik

**Amaç:** Kayıt, giriş, oturum, e-posta doğrulama, parola işlemleri, hesap silme.
**Gereksinimler:** FR-01, 02, 03, 05 - 09, 90 · **Tablolar:** `users`, `refresh_tokens`, `user_tokens` · **Ekranlar:** 1, 2, 17-23
**Uçlar:** [11 - Kimlik ve hesap uçları](../11-api-sozlesmesi.md#kimlik-uçları-token-gerektirmez) · Süreler ve hız sınırları: [06](../06-kimlik-ve-yetki.md)

## İş kuralları
- E-posta küçük harfe çevrilip kırpılarak saklanır.
- Kayıtta kullanıcı oluşturma ile doğrulama kodu üretimi aynı transaction'dadır; e-posta commit'ten **sonra** gönderilir. Gönderim başarısız olsa da kayıt geçerlidir, kullanıcı yeniden kod ister.
- `invalid_credentials` yanıtı "hesap yok" ile "parola yanlış" durumunu ayırmaz; hesap yokken de sahte argon2id karşılaştırması yapılır.
- Refresh: gelen token iptal edilir, aynı `family_id` ile yenisi yazılır. İptal edilmiş token gelirse aile iptal edilir ve 401 `refresh_invalid` döner.
- Çıkış yalnızca o oturum ailesini iptal eder; `fcm_token` verilmişse ve bu kullanıcıya aitse silinir.
- Parola değiştirme, `fam` dışındaki aileleri iptal eder. Parola sıfırlama tüm aileleri iptal eder ve kullanıcının cihaz token'larını siler; oturumu kapanan telefona bildirim gitmez.
- Doğrulama kodunda her yanlış deneme `attempts`'i artırır; 5. yanlıştan sonra kod geçersizdir (410).
- Hesap silme: kurallar [06](../06-kimlik-ve-yetki.md#hesap-silme), verilerin sonucu [04](../04-veritabani.md#hesap-silme). Parola ve sahip olunan sunucular, değişikliği yazan transaction'ın içinde yeniden denetlenir.

## E-posta
- İki şablon vardır: doğrulama kodu ve parola sıfırlama. Konu, metin ve görünüm: [18](../18-metinler.md#e-postalar). HTML + düz metin; backend'e gömülür (`embed`).
- SMTP üzerinden gönderilir; geliştirmede Mailpit yakalar. Zaman aşımı 10 sn, 3 deneme. Kod ve bağlantı loglanmaz.

## Testler
Refresh rotasyonu ve yeniden kullanımda aile iptali · 5 yanlış kod · süresi dolmuş/kullanılmış sıfırlama bağlantısı · olmayan e-postada 202 · doğrulanmamış kullanıcıya 403 `email_not_verified` · `disabled` kullanıcıya 401 · parola değişince diğer oturumların kapanması · parola sıfırlanınca cihaz token'larının silinmesi · hesap silme: yanlış parola, deneme sınırı, sahip olunan sunucu (409), doğrulanmamış kullanıcı, her tabloda kalan veri, diğer telefonun oturumu, aynı adresle yeniden kayıt, silme sırasında eşzamanlı sunucu ekleme ve davet kabulü.
