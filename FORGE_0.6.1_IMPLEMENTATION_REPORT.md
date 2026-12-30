# FORGE 0.6.1: bezpieczeństwo danych i analiza siły

## 1. Stan początkowy (etap 0, 2026-12-30)

- Gałąź `claude/project-thread-fe0j4d`, commit `b6c43b5`, bez niezatwierdzonych zmian. Na tej samej gałęzi powstaje 0.6.1.
- Wersja 0.6.0, build 8. Wszystkie zmiany 0.6.0 są w repozytorium.
- Testy `ForgeCore` na Linuksie: 138 z 138 przechodzi.
- Kompilacja 0.6.0 na iOS i watchOS (symulator, Xcode 26.6, commit `a695474`): przechodzi.
- Testy aplikacji 0.6.0: 74 z 74 przechodzi, do tego rysowanie ćwiczeń. Test ekranowy `testFoodLookup`, który nie przechodził w 0.5.0, przechodzi.
- Test ekranowy `testPlan` zatrzymał się na błędzie w samym teście: szukał napisu „Serie: 3", a to etykieta przełącznika ilości. Ekran był poprawny. Test poprawiony, warunek bez zmian.

Problemy z audytu sprawdzone w kodzie:

| Problem | Stan w `b6c43b5` |
|---|---|
| Kopia tylko ręczna, przypomnienie dopiero po 30 dniach i tylko na Starcie | nadal jest |
| Brak Face ID i zasłony w przełączniku aplikacji | nadal jest |
| Brak cofania usuniętej serii i wpisu posiłku | nadal jest |
| Nieodhaczone serie znikają przy końcu treningu | nadal jest |
| Postęp liczony tylko z serii do 12 powtórzeń | nadal jest |
| Skok ciężaru zgadywany, bez ustawienia dla maszyny | nadal jest |
| „Zmiana siły" mieszała różne maszyny | poprawione w `b6c43b5` |

## 2. Wdrożone funkcje

| Funkcja | Gdzie w kodzie |
|---|---|
| Przypomnienie o kopii: domyślnie co tydzień, do wyboru co 2 tygodnie lub co 30 dni, do wyłączenia | `BackupFrequency`, `BackupReminder.isDue`, `BackupReminder.nextNotice` (ForgeCore), `NotificationService.syncBackup`, `NotificationSettingsView`, `BackupReminderCard` |
| Przejście z powiadomienia i z karty prosto do tworzenia kopii | `AppRouter.isMakingBackup`, `NotificationPresenter.userNotificationCenter(_:didReceive:)` |
| Sprawdzenie zapisanego pliku i informacja o wyniku | `BackupService.isSame(_:as:)`, `BackupCheck`, `CreateBackupView.finish`, `DataView` |
| Zapis do Plików i iCloud Drive albo systemowe udostępnianie | `CreateBackupView`, `ShareSheet` |
| Blokada Face ID, Touch ID lub kodem | `AppLock`, `SystemOwnerCheck`, `LockSettingsView` |
| Zasłona w przełączniku aplikacji | `PrivacyCover`, `LockWindow` |
| Cofnięcie usuniętej serii i wpisu posiłku przez 15 sekund | `WorkoutStore.deleteWithUndo`, `undoDelete`, `NutritionStore.delete`, `restore(_:)`, `UndoBar` |
| Pytanie o wpisane, a nieodhaczone serie | `WorkoutSessionView`, `WorkoutStore.unticked`, `finish(keepingUnticked:)` |
| Analiza serii powyżej 12 powtórzeń | `StrengthAnalytics.repsAtWeights`, `compare`, `lastChange`, `suggestedMetric`, `StrengthTrend`, `TrainingStatistics.repGains`, `StrengthProgressCard` |
| Skok ciężaru dla maszyny | `WeightSteps`, `Coach.nextStep(machineStep:)`, `WorkoutStore.setWeightStep`, menu ćwiczenia w `ExerciseCard` |

## 3. Naprawione błędy

- „Zmiana siły" łączyła wyniki różnych maszyn (`TrainingStatistics.gains`).
- Pełna synchronizacja z Apple Zdrowiem mogła usunąć z FORGE kopie treningów innych aplikacji, gdy po cofnięciu zgody iOS oddawał tylko treningi nagrane przez FORGE. Teraz brak treningu liczy się jako usunięcie tylko dla źródeł, które są w odpowiedzi (`HealthSync.store`).
- Treningu, w którym wszystko było wpisane, a nic nie odhaczone, nie dało się zakończyć. Teraz można zachować wpisane serie.
- Lżejszy ciężar liczony po przerwie mógł być mniejszy od skoku i przez to nie do ustawienia. Teraz schodzi się od ciężaru, który był naprawdę użyty (`Coach.lighter`).

## 4. Baza danych i migracja

Schemat bazy się nie zmienił (nadal `ForgeSchemaV5`), więc 0.6.1 nie potrzebuje migracji. Skoki ciężaru, częstotliwość przypomnień i blokada są w ustawieniach (`AppSettings.Values`). Starsze ustawienia dostają dla nich wartości domyślne. Skoki ciężaru trafiają do kopii. Blokada, zasłona i data ostatniej kopii zostają na danym telefonie i kopia ich nie przenosi.

Przejście ze starszych wersji bazy (1, 3, 4 i plik zapisany przez 0.5.0) sprawdzają istniejące testy.

## 5. Kopie zapasowe

- Szyfrowanie bez zmian: AES-256-GCM, klucz z hasła przez PBKDF2 (600 000 powtórzeń). FORGE nie zapisuje hasła.
- Kopię zawsze robi się ręcznie, bo wymaga hasła. FORGE niczego nie wysyła sam.
- Zaraz po zaszyfrowaniu FORGE otwiera plik i sprawdza, czy da się go przywrócić. Po zapisaniu porównuje skrót SHA-256 pliku w wybranym miejscu z przygotowaną kopią. Jeśli się różnią, kopia się nie liczy.
- Trzy wyniki: „sprawdzona", „nie udało się sprawdzić" (miejsce nie pozwala odczytać pliku) i „udostępniona, bez sprawdzenia" (iOS nie mówi, dokąd plik trafił).
- Powiadomienie jest jedno, o 18:00, pod stałym identyfikatorem. Termin zależy od ostatniej kopii, a nie od otwierania aplikacji. Zignorowane wraca dopiero po kolejnym okresie.

## 6. Blokada i zasłona

- Tożsamość sprawdza iOS (`LAPolicy.deviceOwnerAuthentication`), więc gdy Face ID nie działa, zostaje kod iPhone'a. FORGE dostaje tylko odpowiedź i nie zapisuje danych biometrycznych.
- Po uruchomieniu blokada pyta zawsze. Po powrocie od razu, po minucie, 5 minutach, 15 minutach lub godzinie.
- Włączenie i wyłączenie też wymaga potwierdzenia. Bez kodu w iPhonie blokady nie da się włączyć. Gdy kod zostanie usunięty później, blokada się wyłącza, żeby nie odciąć od danych.
- Zasłona leży w osobnym oknie nad arkuszami i nad treningiem. Jest domyślnie włączona i można ją wyłączyć.
- Blokada zasłania tylko ekran. Licznik przerwy, powiadomienia, zegarek i Apple Zdrowie działają poza widokami.
- Ograniczenie: ekran awarii bazy danych (`DatabaseErrorView`) pojawia się przed blokadą.

## 7. Cofanie

Cofnąć można ostatnio usuniętą serię i ostatnio usunięty wpis, przez 15 sekund. Wraca ten sam identyfikator, miejsce, czas i wszystkie wartości, a drugie cofnięcie nic nie robi. Gdy z wpisem zniknął cały posiłek, wraca razem z nim. Statystyki i rekordy są zawsze liczone od nowa z zapisanych treningów.

## 8. Siła

- Szacowany 1RM (Epley) nadal tylko do 12 powtórzeń.
- „Powtórzenia przy ciężarze" to rzeczywiste wyniki przy jednym ciężarze na jednej maszynie. Wykres wybiera tę miarę sam, gdy szacunek obejmuje mniej niż połowę treningów. Pod szacunkiem widać, ile treningów pomija.
- Ostatnie dwa treningi porównuje najcięższa seria: 40 kg × 15 → 40 kg × 17 to poprawa. Więcej kilogramów przy mniejszej liczbie powtórzeń dostaje „nie da się wprost porównać".
- Asystent ocenia trend z tych powtórzeń, gdy nie ma dość szacunków. Potrzebuje 6 treningów, w których dany ciężar był najcięższy.
- Inna maszyna, wariant lub sposób wykonania nigdy nie wchodzi do porównania. Za mało danych daje komunikat, a nie wynik.

## 9. Maszyny

Skok ustawia się w menu ćwiczenia w trakcie treningu, osobno dla każdej maszyny, z listy albo własną wartość. Można go zmienić i usunąć. Używają go podpowiedź kolejnego ciężaru, przyciski plus i minus, zegarek i asystent. Zapisane ciężary się nie zmieniają. Bez ustawienia FORGE używa skoku widocznego w historii, a potem zwykłego. Gdy ciężar nie pasuje do zwykłego skoku (na przykład 48,4 kg), podpowiedź mówi, żeby wziąć najbliższy ciężar maszyny.

## 10. Apple Zdrowie

Sprawdzone w kodzie i na symulatorze, bez przebudowy (`HealthSync`, `HealthMatcher`):

- Treningi z Apple Zdrowia zachowują prawdziwe daty rozpoczęcia i końca.
- Powtórzony odczyt nic nie dodaje. Trening Apple łączy się z zapisem FORGE, a czas i serie wpisane w FORGE się nie zmieniają.
- Bez zgody i bez Apple Zdrowia historia, podpowiedzi i asystent działają dalej.
- Znaleziony i naprawiony błąd z cofniętą zgodą opisuje punkt 3.

## 11. Wyniki testów i kompilacji

| Sprawdzenie | Wynik |
|---|---|
| Kompilacja iOS (symulator i Release bez podpisu, Xcode 26.6; symulator także w Xcode 26.3) | przechodzi |
| Kompilacja watchOS (razem z aplikacją iOS) | przechodzi |
| Testy `ForgeCore` (Linux) | 157 z 157 |
| Testy aplikacji (`ForgeTests`, symulator) | 98 z 98 oraz `testEveryExerciseIsDrawn` |
| Testy ekranów (`ForgeUITests`, symulator) | 13 z 13 |

Testy ekranów szły w kilku przebiegach (commity od `196d3d6`), bo GitHub często nie miał wolnego Maca. Każdy test przeszedł co najmniej raz na kodzie 0.6.1. Kod aplikacji po `8c9fc89`, z którego są pliki instalacyjne, już się nie zmienił. Później zmieniały się tylko testy, raport i lista kontrolna.

Pełny przebieg `9432bbc` (wszystkie testy naraz): testy aplikacji 98 z 98, testy ekranów 11 z 13. `testBackup` i `testAppleHealth` nie doczekały się okien, które rysuje sam iOS: okno zapisu w Plikach było puste, a okno zgody Apple Zdrowia nie pojawiło się w 30 sekund. Oba testy przeszły wcześniej na tym samym kodzie i pół godziny później na gałęzi 0.7.0 (`5707b88`), która ma ten sam kod kopii i Apple Zdrowia. Najbardziej prawdopodobna przyczyna to przeciążony Mac. Testy czekają teraz na te okna do 60 sekund. Ta ostatnia zmiana nie była jeszcze uruchomiona.

Zmiany w testach i ich powody:

- `testPlan` szukał napisu „Serie: 3", a to etykieta przełącznika ilości.
- `testAppLock` szukał wiersza listy, zanim lista go utworzyła. Teraz najpierw przewija.
- `testLogWorkoutAndRelaunch` czeka do 30 zamiast 5 sekund na wynik wyszukiwania, bo obciążony Mac wolno wpisuje tekst.
- Wpisywanie tekstu w testach ekranów czeka teraz na klawiaturę.
- `aFreshDatabaseOnDiskGetsEverythingBack` (nowy) zakładał, że kopia zawiera masę ciała z Apple Zdrowia. Kopie celowo jej nie zawierają. Test mówi to teraz wprost.

Żaden istniejący test nie został usunięty.

Dynamic Island: `iOSShowsAndRemovesTheCountdown` potwierdza, że iOS w symulatorze przyjmuje i usuwa licznik. Na zrzutach z `testPlan` widać go zwiniętego (1:04) i rozwiniętego (0:25, następna seria). Za pierwszym razem pojawia się dopiero po kilku sekundach, bo iOS musi uruchomić widżet. Ekranu blokady symulator nie sprawdził.

## 12. Nierozwiązane problemy

- Przyczyna odmowy Apple Zdrowia na iPhonie w wersji 0.4.2 nie jest potwierdzona.
- Kopia nie zawiera danych pobranych z Apple Zdrowia, także masy ciała. Wracają po ponownym połączeniu. Do tego czasu ćwiczenia z masą ciała liczą się z najbliższej wagi wpisanej ręcznie.
- Kopia nie powstaje sama, bo wymaga hasła, którego FORGE nie zapisuje.
- Ekran awarii bazy (`DatabaseErrorView`) nie jest za blokadą.
- Rekordy, historia ćwiczenia i dzień planu nie zapisują maszyny. Wymaga to nowej wersji bazy.
- Odznaczenie serii nie zatrzymuje licznika przerwy.

## 13. Do sprawdzenia na iPhonie i Apple Watch

Wszystko poniżej jest **NIEZWERYFIKOWANE** na urządzeniu. Kroki są w `FORGE_TESTY_NA_TELEFONIE.md`, punkty 13 i 14.

- Prawdziwe Face ID, kod iPhone'a i anulowanie. W symulatorze odpowiada `TestOwner`.
- Zasłona w przełączniku aplikacji.
- Licznik przerwy na ekranie blokady i w Dynamic Island na telefonie.
- Zapis kopii w iCloud Drive i powiadomienie o kopii.
- Apple Zdrowie: zgoda, odmowa, dopasowanie do nagrań z zegarka.
- Aplikacja na Apple Watch: łączność, odhaczanie serii, skok ciężaru.
