# FORGE 0.5.0: raport z wdrożenia

Stan na 30 grudnia 2026. Baza: FORGE 0.4.2, commit `3fd0bb8`. Gałąź: `claude/project-thread-fe0j4d`. Wersja 0.5.0, kompilacja 7.

## 1. Stan w skrócie

Kod wszystkich etapów jest napisany, a wszystkie testy automatyczne przeszły oprócz jednego testu ekranu, którego poprawka nie została ponownie uruchomiona. **Nic z wersji 0.5.0 nie było jeszcze sprawdzone na prawdziwym iPhonie ani Apple Watch.**

Oznaczenia w całym raporcie:

| Znak | Znaczenie |
|---|---|
| ✅ | Sprawdzone testem automatycznym, który przeszedł |
| 🟡 | Kod się kompiluje, ale tego miejsca nie sprawdza żaden test |
| ⛔ | **NIEZWERYFIKOWANE**: potrzebny prawdziwy iPhone lub Apple Watch |

| Sprawdzenie | Wynik | Commit |
|---|---|---|
| Testy obliczeń (`ForgeCore`, Linux) | ✅ 123 z 123 | `4d9edde` |
| Kompilacja iOS (symulator, Xcode 26.6) | ✅ bez błędów | `4d9edde` |
| Kompilacja watchOS (symulator, w tym samym przebiegu) | ✅ bez błędów | `4d9edde` |
| Kompilacja na prawdziwe urządzenia, pliki `.ipa` | ✅ bez błędów, niepodpisane | `4d9edde` |
| Testy jednostkowe i integracyjne aplikacji | ✅ 67 z 67 oraz test rysowania wszystkich ćwiczeń | `4d9edde` |
| Testy ekranów (klikanie w symulatorze) | 🟡 9 z 10, dziesiąty (`testFoodLookup`) poprawiony, ale nie uruchomiony ponownie | `4ee518e` |
| Prawdziwy iPhone i Apple Watch | ⛔ | |

Pełny przebieg na `4ee518e` znalazł jeden prawdziwy błąd: przycisk „Dodaj” w oknie ilości produktu wypadł poza ekran. Jest poprawiony w `4d9edde` (`AmountView`). Po tej poprawce ponownie przeszły testy jednostkowe, a testów ekranów `testFoodLookup` i `testScreensWithSampleData` GitHub nie uruchomił, bo trzy razy nie przydzielił komputera Mac. Przejdą razem z wersją 0.6.0.

## 2. Apple Trening

### Wybrany model
**Rozwiązanie hybrydowe, domyślnie z Apple Trening.** Zegarek nagrywa trening siłowy w aplikacji Trening, FORGE na iPhonie zapisuje serie, a po zakończeniu obu łączy je w jeden trening. W Profil → Apple Zdrowie → „Nagrywanie treningu” można wybrać nagrywanie przez FORGE na zegarku (`WorkoutRecording` w `AppSettings.swift`).

### Czego Apple nie pozwala
| Ograniczenie | Skutek w FORGE |
|---|---|
| Zegarek prowadzi jedną sesję treningową. Druga kończy pierwszą ([HKHealthStore.start](https://developer.apple.com/documentation/healthkit/hkhealthstore/start(_:))) | Przy wyborze Apple Trening zegarek proponuje „Serie”, a „Nagraj w FORGE” ostrzega i pyta o potwierdzenie |
| Nie znalazłem w dokumentacji sposobu, żeby odczytać lub sterować trwającą sesją innej aplikacji | „Wykryto aktywny trening” to **wniosek** z częstych pomiarów tętna, a ekran mówi to wprost |
| iOS nie zdradza, że odmówiono odczytu ([Protecting user privacy](https://developer.apple.com/documentation/healthkit/protecting-user-privacy)) | Pusta odpowiedź niczego nie usuwa i nie jest nazywana odmową |
| Dane z zegarka trafiają na iPhone'a z opóźnieniem bez gwarantowanego czasu | Przy tętnie widać godzinę pomiaru, a tętno starsze niż 5 minut znika |
| WorkoutKit planuje treningi w aplikacji Trening, a cele kroków to czas, dystans lub krok otwarty ([WWDC23](https://developer.apple.com/videos/play/wwdc2023/10016/)) | Nie nadaje się do ciężaru, serii i powtórzeń, więc go nie użyłem |
| Kopiowanie ekranu treningu z zegarka działa tylko dla własnej sesji aplikacji ([Multidevice workout](https://developer.apple.com/documentation/healthkit/building-a-multidevice-workout-app)) | Nie pomaga przy nagrywaniu w Apple Trening |
| Odczyt w tle wymaga dodatkowego uprawnienia w podpisie | Nie dodałem go, bo mógłby utrudnić podpis darmowym kontem. FORGE czyta dane, gdy jest otwarte |

### Co widać w czasie treningu ⛔
`AppleWorkoutCard` w `HealthWorkoutViews.swift` pokazuje stan, tętno, kalorie aktywne i czas zapisanego nagrania. Odświeża się co 20 sekund. Czas trwającego nagrania Apple nie jest dostępny, więc FORGE go nie zgaduje: pokazuje własny czas treningu, a czas nagrania po jego zapisaniu.
Stany opisuje `AppleWorkoutStatus`. Reguła wykrywania to `AppleLiveData.isRecording`: co najmniej 6 pomiarów z zegarka w 2 minuty, a po zakończeniu nagrania 4 minuty przerwy. Regułę sprawdzają testy ✅, a test ekranu potwierdza stan „Nie wykryto aktywnego treningu Apple” ✅. To, jak gęste dane naprawdę dochodzą z zegarka, jest ⛔.

### Łączenie i ochrona przed duplikatami ✅
`HealthMatcher.match` używa identyfikatora z Apple Zdrowia, rodzaju aktywności, czasu i źródła:
- Nagranie pasuje, gdy pokrywa co najmniej połowę krótszego z obu treningów i jest treningiem, który może być siłowy.
- Nagranie zatrzymane i wznowione zachowuje wszystkie części. `HealthTotals` sumuje tylko części, które się nie pokrywają. Wcześniej druga część znikała.
- Nagrania, które się pokrywają, nie sumują się.
- Jedno nagranie trafia najwyżej do jednego treningu.
- Ponowna synchronizacja niczego nie powiela, a połączony trening jest w historii raz.
- Niejasne nagrania dostają oznaczenie „Sprawdź połączenie z FORGE”.
- Ręczne łączenie: `RecordingPicker`, `LinkCard`, `HealthSync.link`, `separate`, `forgetChoice`. Ręczny wybór przetrwa każdą synchronizację.

### Zegarek ⛔
Zostały wszystkie dotychczasowe funkcje. Doszły postęp z iPhone'a, liczba serii i czas treningu (`PhoneProgress`, nowe pola `WatchState`). Gdy inny trening przerwie nagrywanie FORGE, zapisywana jest część do tego momentu (`WorkoutRecorder.fail`).

## 3. Naprawione błędy z audytu

| Błąd | Poprawka | Stan |
|---|---|---|
| B1 powiadomienie o przerwie | Pytanie o zgodę przy pierwszej przerwie, `NotificationPresenter` | Reguła ✅, samo powiadomienie ⛔ |
| B2 kopia i odzyskiwanie | `BackupReminderCard`, `DatabaseRescue`, `DatabaseErrorView` | Kopia i powrót ✅, ekrany 🟡 |
| B3 pchanie i ciągnięcie | `MovementPattern`, `VolumeAnalysis`: jedna seria liczy się raz | ✅ |
| B4 fałszywe rekordy z masą ciała | `StrengthAnalytics.records` | ✅ |
| B5 mięśnie w dawnych treningach | `WorkoutExercise.musclesRaw`, `SeedService.fillMuscles` | ✅ |
| B6 ciężar po długiej przerwie | `Coach.nextStep(daysSince:)` | ✅ |
| B7 niepełny tydzień | Ocena z pełnych okresów w `WeeklyMusclesView` i `TrainingAnalyst` | ✅ |
| B8 rady o jedzeniu rano | `Coach.expectedShare` | ✅ |
| B9 eksport CSV | `BackupService.csv(locale:)`: średnik, przecinek dziesiętny, nowe kolumny | ✅ |
| B10 nieznana masa ciała | `SessionTotals.setsWithoutLoad` i komunikat w treningu | ✅ |
| B11 data i dawne treningi | `WorkoutStore.addPast`, `move`, `setDuration` | ✅ |
| B12 nieodhaczone serie w edycji | `WorkoutEditSheet` pyta, zanim cokolwiek usunie | Reguła ✅, ekran 🟡 |
| B13 błąd Zdrowia jako „brak danych” | `HealthProblem`, komunikat z kodem błędu | ✅ |
| B14 edycja wpisów, usuwanie produktu | `NutritionStore.change`, `delete`, `restore` z cofnięciem | Cofanie ✅, edycja 🟡 |
| B15 pora posiłku | `MealSuggestion.name` | ✅ |
| B16 archiwum | Przywracanie ćwiczeń i suplementów na ich listach | 🟡 |
| B17 kalorie a makro | Kontrola uwzględnia błonnik i mówi, skąd różnica | ✅ |
| B18 Apple Zdrowie na iPhonie | **Nierozwiązane.** Błąd pokazuje teraz kod, który wskaże przyczynę | ⛔ |

## 4. Agent

Działa na telefonie, bez internetu i bez modelu językowego. Kod reguł jest w `Packages/ForgeCore/Sources/ForgeCore/Agent`.

- **Wspólny format ✅** `Insight` z `Evidence`, osobno `confidence`, kompletność danych, `missing` i `limitations`. Dotychczasowe zalecenia (`Coach.advice`) też go zwracają. Używają go karta po treningu, ekran startowy, raporty, analiza ćwiczenia i odpowiedzi.
- **Pochodzenie danych ✅** `DataSource` przechodzi przez obliczenia. Średnia masa ciała z choćby jednym pomiarem z Apple Zdrowia jest cała oznaczona jako zależna od Zdrowia. Tak samo siła w ćwiczeniu z masą ciała.
- **Moduły ✅** `TrainingAnalyst`, `DietAnalyst`, `BodyAnalyst`, `RecoveryAnalyst`. Stagnacja wymaga sześciu porównywalnych treningów na tej samej maszynie. Dieta wymaga siedmiu pełnych dni z ostatnich czternastu.
- **Koordynator ✅** `AgentReport` układa wnioski według priorytetu, pokazuje najwyżej trzy i ujawnia sprzeczności (`InsightConflict`).
- **Siedem pytań i pytanie własne ✅** `AgentAnswers`. Na pytania spoza zakresu FORGE odpowiada, że nie umie, a pytań o ból nie diagnozuje.
- **Jedna wskazówka tygodniowo ✅** `TipPolicy`: powtórka najwcześniej po 14 dniach, odrzucona milczy 30 dni, niska pewność nie jest pokazywana, w czasie treningu nic.
- **Preferencje i decyzje** `AgentPreferences` i `InsightDecision` są osobno. Można je przeglądać, zmieniać i usuwać w `AgentPreferencesView` ✅.
- **Przygotowanie pod model językowy ✅** `PrivacyFilter`, `LanguageRequest`, `LanguageProvider`, `ChangeProposal`. Filtr nie przepuszcza niczego zależnego od Apple Zdrowia i domyślnie nie pozwala wysłać nic. Aplikacja jeszcze z tego nie korzysta i żaden model nie jest podłączony.

Agent tylko czyta ✅. Test `theAgentReadsTheDatabaseAndChangesNothing` porównuje treningi przed analizą i po niej.

Ekrany: `AssistantView`, `AgentReportView` i `TipCard` w `Forge/Features/Agent`, dane dostarcza `AgentStore`.

## 5. Siłownia, mapa mięśni i dieta

| Obszar | Zmiana | Stan |
|---|---|---|
| Trening | Ekran nie gaśnie, można wyłączyć | 🟡 ⛔ |
| Trening | Przyciski ciężaru, rozgrzewki i RPE pod bieżącą serią (`QuickBar`) | ✅ |
| Trening | Przerwa zapamiętana dla ćwiczenia, widoczna na dolnym pasku | Pamięć ✅, pasek 🟡 |
| Trening | Nazwa maszyny lub wariantu, wyniki porównywane osobno | ✅ |
| Mapa | Tryby „Tydzień”, „Dni od pracy”, „4 tygodnie”, legenda i opis, co jest szacunkiem | ✅ |
| Dieta | Kilka produktów bez zamykania okna, porcje, edycja szybkich wpisów | 🟡 |
| Dieta | Kopiowanie posiłku i dnia z cofnięciem | ✅ |
| Dieta | Propozycja kolejnego posiłku: tylko ogólna rada o białku, bez konkretnych dań | ✅ |

## 6. Baza danych i kopie

- **Schemat w wersji 4** (`ForgeSchemaV4` w `Schema.swift`). Dochodzą tylko nowe kolumny z wartością domyślną: `WorkoutExercise.musclesRaw`, `variant`, `FoodProduct.serving`, `servingName`.
- Modele wersji 1–3 są zamrożone w `FrozenTraining`, `FrozenNutrition` i `FrozenNutrition3`.
- ✅ Test otwiera bazę zapisaną prawdziwym kodem wcześniejszej wersji i bazę w wersji 3. Baza w wersji 3 powstaje w teście, bo pliku z prawdziwego 0.4.2 nie mamy.
- ✅ Przed pierwszą zmianą bazy powstaje jej kopia na iPhonie, trzymana 30 dni. Jeśli jej zrobienie się nie uda, FORGE nie rusza bazy.
- Dawne treningi dostają mięśnie według przypisania z dnia aktualizacji, bo wcześniejsze nie były zapisywane.
- Szyfrowanie kopii i zapis zdjęć bez zmian. Nowe pola są opcjonalne, więc starsze kopie nadal się otwierają.
- Decyzje oparte na danych ze Zdrowia nie trafiają do kopii i znikają po odłączeniu Zdrowia ✅.

## 7. Czego nie wdrożyłem

| Element | Powód |
|---|---|
| Sterowanie aplikacją Trening i odczyt jej trwającej sesji | Nie ma na to oficjalnego sposobu |
| Kalorie całkowite w podsumowaniu treningu | FORGE nadal pokazuje tylko kalorie aktywne. Do zrobienia później |
| Realizacja planu treningowego | FORGE nie ma planów. Porównuje liczbę treningów z celem tygodniowym |
| Wskazówki agenta jako powiadomienia | Pojawiają się tylko na ekranie startowym, więc nie mogą przeszkadzać |
| Licznik przerwy na ekranie blokady i w Smart Stack | Wymaga osobnego rozszerzenia aplikacji |
| Zewnętrzny model językowy | Zgodnie z poleceniem |

## 8. Znane problemy i ryzyka

1. Zrzuty ekranu zegarka pochodzą z symulatora z przykładowymi danymi. Czujników i rozmowy zegarka z iPhone'em symulator nie sprawdza.
2. Apple Zdrowie było odrzucone na prawdziwym iPhonie w 0.4.2. Dopóki to trwa, łączenie z Apple Trening nie zadziała, a reszta FORGE tak.
3. Jeśli iOS zamknie FORGE w trakcie dopisywania dawnego treningu, w historii może zostać pusty wpis. Da się go usunąć.
4. Po zmianie liczenia część dawnych rekordów w ćwiczeniach z masą ciała zniknie. To były rekordy z samego przytycia.

## 9. Co sprawdzić na urządzeniach ⛔

Pełna lista jest w `FORGE_TESTY_NA_TELEFONIE.md`. Najważniejsze:
1. Aktualizacja z 0.4.2 na 0.5.0 bez utraty danych. Przed nią zrób zaszyfrowaną kopię.
2. Połączenie z Apple Zdrowiem i kod błędu, jeśli się nie uda.
3. Trening w Apple Trening i w FORGE jednocześnie, a potem jeden wpis w historii.
4. Powiadomienie i wibracja na koniec przerwy przy zablokowanym iPhonie.

## 10. Następny etap

1. Zainstalować 0.5.0 i ustalić przyczynę odmowy Apple Zdrowia, bo bez niego nie działa łączenie z Apple Trening.
2. Przejść listę testów na iPhonie i zegarku, najlepiej na prawdziwym treningu.
3. Dopiero potem: plany treningowe i licznik przerwy na ekranie blokady.
