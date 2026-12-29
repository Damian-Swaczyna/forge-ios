# FORGE

Aplikacja treningowa na iPhone'a: dziennik siłowy, interaktywna mapa mięśni, postępy, dieta i suplementy.
SwiftUI, SwiftData, Swift Charts. iOS 18 lub nowszy. Bez zewnętrznych bibliotek, konta i śledzenia.

## Uruchomienie

- **Na Macu:** otwórz `Forge.xcodeproj` w Xcode 26 lub nowszym i uruchom schemat `Forge`.
- **Bez Maca:** GitHub Actions buduje i testuje aplikację w symulatorze. Build uruchamia commit z `[ios]` w opisie
  albo przycisk *Run workflow* w zakładce Actions. Zrzuty ekranu z testów trafiają na gałąź `ci-screenshots`.
- **Testy samych obliczeń (także na Linuksie):** `swift test --package-path Packages/ForgeCore`

## Dokumentacja

- [Architektura i decyzje](docs/ARCHITEKTURA.md)
- [Etapy i ograniczenia](docs/ETAPY.md)

## Licencje

Rysunek anatomiczny powstał z modeli BodyParts3D, © The Database Center for Life Science licensed under
CC Attribution 4.0 International. Skrypty, które go tworzą, są w `tools/anatomy`.
