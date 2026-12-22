# Modül: AI Özeti (V2)

> **V1'de yapılmaz.** Yalnızca `ai_requests` tablosu ve `ai.summary` izin kodu vardır. Bu dosya ileride kullanılacak sınırları kaydeder.

**Amaç:** Log ve olaylardan sade dille özet ve olası neden listesi üretmek.
**Gereksinimler:** FR-70, 71

## Sınırlar
- AI komut çalıştırmaz; yalnızca öneri verir.
- Yalnızca verilen metne dayanır; bilgi yoksa "bilgi yok" der.
- LLM çağrısı yalnızca backend'den yapılır; API anahtarı mobilde bulunmaz.
- Loglardaki parola, token ve anahtarlar gönderilmeden önce maskelenir; metin uzunluğu sınırlanır.
- Uyarı akışı AI'dan bağımsızdır; AI hatası uyarıyı etkilemez.
