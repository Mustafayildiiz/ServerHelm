# 08 - Kodlama Standartları

## Genel
- Önce belge, sonra kod. Belge değiştirme kuralı: [AGENTS.md](../AGENTS.md#paralel-çalışma-kuralları) (04, 06, 11 ve 18 yalnızca ayrı PR ile değişir).
- Kod, dosya, tablo ve yorumlar İngilizce; kullanıcıya görünen metinler Türkçe.
- Conventional Commits: `feat(backend): …`, `fix(mobile): …`, `docs: …`.
- Sırlar ortam değişkeninden okunur. Gerçek alan adı, e-posta ve anahtar repoya yazılmaz.
- Yeni bağımlılık yalnızca gerekliyse eklenir ve PR'da gerekçelendirilir.

## Go (backend ve ajan)
- `handler → service → repository`. Handler'da iş kuralı ve rol kontrolü yok; yetki yalnızca service katmanında `Authorizer` ile.
- Hatalar `fmt.Errorf("…: %w", err)` ile sarılır. Domain hataları tiplidir ve HTTP koduna **tek yerde** çevrilir.
- I/O yapan her fonksiyonun ilk parametresi `context.Context`; dış çağrılarda zaman aşımı zorunlu.
- SQL yalnızca sqlc sorgularında. String birleştirerek SQL yok.
- Zaman `Clock` arayüzünden okunur (testte ilerletilebilsin); doğrudan `time.Now()` yalnızca onun içinde.
- Log: `log/slog`, JSON. Yol ham hâliyle değil rota kalıbıyla loglanır. Parola, token, kod, `Authorization` başlığı ve log çıktısı loglanmaz.
- Arka plan işleri `context` iptaliyle düzgün kapanır.
- Ajan: `os/exec` yasak ([terminal](20-terminal.md#servis) programı hariç). Docker erişimi arayüz arkasında (testte sahte istemci).
- Biçim ve denetim: `gofmt`, `go vet`, `golangci-lint`.

## Flutter
- Klasörler: `lib/core/ models/ services/ repositories/ providers/ screens/ widgets/`.
- State: Riverpod; ekran başına bir notifier. Widget içinde ağ çağrısı yok.
- Ağ tek yerde: dio + interceptor (token ekleme, yalnızca 401 `token_expired`'da tek seferlik ortak yenileme, hata → tipli `ApiException`).
- Her repository'nin arayüzü, gerçek ve sahte (`USE_FAKE_API`) uygulaması vardır.
- Her veri ekranı Yükleniyor/Hata/Boş durumunu ortak widget ile gösterir.
- Yetki görünürlüğü yalnızca `capabilities` ve `can_*` alanlarından gelir; rol adına göre `if` yazılmaz.
- Renk, yazı, boşluk ve yarıçap `core/theme` token'larından gelir; ekranda ham hex veya rastgele sayı yok.
- Metinler `lib/core/strings.dart` içinde toplanır.
- Dokunma alanı ≥ 48 dp; ikon düğmelerde `Semantics` etiketi.
- `flutter analyze` uyarısız, `dart format` uygulanmış.

## Birleştirme ölçütü (her PR)
1. İlgili testler yazıldı ve CI yeşil.
2. Değiştirici uç ekleniyorsa yetki testi ve denetim kaydı var.
3. Belgeyle çelişki yok.
4. Yalnızca paketin kapsamındaki dosyalar değişti.
