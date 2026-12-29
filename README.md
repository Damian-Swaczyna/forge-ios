# FORGE

Aplikacja treningowa na iPhone'a: dziennik siłowy, interaktywna mapa mięśni, postępy, dieta i suplementy.
SwiftUI, SwiftData, Swift Charts. iOS 18 lub nowszy. Bez zewnętrznych bibliotek, konta i śledzenia.

## Uruchomienie

- **Na Macu:** otwórz `Forge.xcodeproj` w Xcode 26 lub nowszym i uruchom schemat `Forge`.
- **Bez Maca:** GitHub Actions buduje i testuje aplikację w symulatorze. Build uruchamia commit z `[ios]` w opisie
  albo przycisk *Run workflow* w zakładce Actions. Zrzuty ekranu z testów trafiają na gałąź `ci-screenshots-0` do `-2`.
- **Testy samych obliczeń (także na Linuksie):** `swift test --package-path Packages/ForgeCore`

## Dokumentacja

- [Architektura i decyzje](docs/ARCHITEKTURA.md)
- [Etapy i ograniczenia](docs/ETAPY.md)
- [Raport z wdrożenia 0.5.0](FORGE_IMPLEMENTATION_REPORT.md): zmiany, wyniki testów, ograniczenia Apple
- [Audyt 0.4.2](FORGE_0.4.2_AUDIT.md), [lista zmian 0.4.2](FORGE_0.4.2_CHANGELOG.md), testy na telefonie i zegarku: [po polsku](FORGE_TESTY_NA_TELEFONIE.md), [po angielsku](FORGE_DEVICE_TEST_CHECKLIST.md)

## Testy

`ForgeTests` sprawdza bazę, kopie danych i usługi, `ForgeUITests` klika główne ekrany. `Fixtures` zawiera bazę i kopię zapisane prawdziwym kodem
wersji 0.5.0: testy pilnują, żeby nowa wersja otwierała je bez utraty danych. Nie zmieniaj tych plików.

## Licencje

Rysunek anatomiczny powstał z modeli BodyParts3D, © The Database Center for Life Science licensed under
CC Attribution 4.0 International. Skrypty, które go tworzą, są w `tools/anatomy`.

## Instalacja na iPhonie bez Maca

Commit z `[ipa]` w opisie buduje niepodpisany plik `FORGE.ipa` na gałęzi `ci-ipa`. Podpisuje go i wgrywa Sideloadly na Windowsie,
z darmowym kontem Apple. Taki podpis działa 7 dni, a odnowienie na tym samym koncie zachowuje dane.
