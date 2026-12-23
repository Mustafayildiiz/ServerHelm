# ServerHelm mobil

Flutter uygulaması. Kurallar: [08 - Kodlama Standartları](../docs/08-kodlama-standartlari.md) · Tasarım: [MASTER](../design-system/serverhelm/MASTER.md), [BILESENLER](../design-system/serverhelm/BILESENLER.md)

## Komutlar
```sh
flutter pub get
flutter run                                                    # debug derleme
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter test tool/screenshots.dart                             # build/screenshots/ altına PNG yazar
```

## Tema ve bileşenler
- Renk, yazı, boşluk, yarıçap ve hareket yalnızca `lib/core/theme` içinden gelir. `lib/screens` ve `lib/widgets` içinde ham renk yazılırsa `test/core/raw_values_test.dart` kırılır.
- Bileşenler `lib/widgets/widgets.dart` ile içe aktarılır. Hepsi **Bileşen galerisi** ekranındadır; ekran yalnızca debug derlemede açılır.
- Yeni ekranın yerleşimi: `AppShell` > `AppPage` > `AppPageColumns`.

## Gömülü dosyalar
| Dosya | Kaynak | Lisans |
|---|---|---|
| `assets/fonts/inter` | [Inter 4.1](https://github.com/rsms/inter/releases/tag/v4.1) | OFL 1.1 |
| `assets/fonts/jetbrains_mono` | [JetBrains Mono 2.304](https://github.com/JetBrains/JetBrainsMono/releases/tag/v2.304) | OFL 1.1 |
| Uygulama ve bildirim ikonu | [Phosphor](https://github.com/phosphor-icons/core) `hard-drives` | MIT |

Lisans metinleri `assets/licenses` altındadır ve uygulamanın lisans sayfasında görünür.
