# FORGE 0.13: dopracowany wygląd i ruch

Stan: wersja 0.13.0 (19), 2 stycznia 2027. Sprawdzone w symulatorze iPhone'a. Na prawdziwym iPhonie jeszcze nie.

Ćwiczenia 3D mają osobny raport: `FORGE_0.13_EXERCISE_3D_IMPLEMENTATION_REPORT.md`.

## 1. Stan początkowy

- Ponad 60 animacji miało czasy wpisane w ekranach. Podobne rzeczy ruszały się różnie.
- „Ruch” i „Mięśnie” były dwoma osobnymi widokami.
- Każdy ekran z modelem budował go od zera.
- Trening otwierał się jako zwykłe okno, bez związku z kartą, którą dotykasz.

Pełny audyt: `FORGE_0.13_AUDYT_I_PLAN.md` w folderze `wyglad-0.13`.

## 2. Zmienione ekrany

| Ekran | Co się zmieniło |
|---|---|
| Start | Prawdziwa figura 3D na karcie treningu i mięśni. Trening wyrasta z karty i wraca do niej. |
| Trening | Miniatura mięśni wypełnia się z każdą zaliczoną serią. Cyfry przewijają się do nowej wartości. Pasek przerwy pokazuje następną serię. |
| Ćwiczenie | Jedna scena dla ruchu i mięśni, widok z trzech stron, ciężar z Twojego treningu, opis mięśnia po dotknięciu. |
| Podsumowanie | Mięśnie zapalają się partia po partii, sumy rosną razem z nimi. Rekord jest przed celem tygodnia. |
| Mapa mięśni 3D | Po wybraniu mięśnia model sam się do niego obraca i zbliża. |
| Postępy | Zmiana okresu bez rysowania od zera. Pod palcem widać też poprzednią wartość. |
| Dieta i skaner | Wibracja po zapisaniu posiłku i przy nieznanym kodzie, spokojniejsze przejścia. |
| Profil | Nowy przełącznik „Efekty osiągnięć”. |

Nie ma nowych zakładek i nic nie zniknęło.

## 3. Design System

- Wspólny zestaw ruchu i wspólne stany: spoczynek, wybrany, aktywny, zrobiony, wyłączony, wczytywanie, sukces, ostrzeżenie, błąd.
- Kolory, kroje i układ zostały z 0.12. Przy „Zwiększ kontrast” szare teksty i krawędzie są mocniejsze.
- Opis zasad: `docs/RUCH_I_KOMPONENTY.md`.

## 4. Techniki animacji

- Sprężyny i krzywe systemowe SwiftUI, nazwane według zadania.
- Liczby i wykresy zmieniają się płynnie, ale zapisana wartość jest od razu prawdziwa. Oś wykresu stoi.
- Efekt świetlny działa raz i potem nic nie rysuje.
- Przy „Ogranicz ruch” przesunięcia zamieniają się w krótkie przenikanie.

## 5. Renderowanie 3D

- Materiały zależne od światła, jeden cień, cień przy stopach, światło krawędzi.
- Model i siatki wczytują się raz dla całej aplikacji. Na Starcie są nieruchome zdjęcia modelu, a nie działająca scena.
- Scena przygotowuje się poza głównym wątkiem i rysuje tylko wtedy, gdy jest widoczna i coś się rusza.

## 6. Przejścia

- Karta na Starcie, w planie lub pasek treningu rośnie w ekran treningu.
- Miniatura mięśni w treningu rośnie w szczegóły ćwiczenia.
- „Ruch” przechodzi w „Mięśnie” bez cięcia: postać wstaje, sprzęt znika.
- Przy rozpoczęciu treningu nadal nie ma efektu świetlnego, zgodnie z Twoją wcześniejszą decyzją.

## 7. Wibracje

Seria: jedno stuknięcie. Koniec przerwy: dwa. Cel: trzy. Rekord: długie. Zapisany posiłek: sukces. Nieznany kod: ostrzeżenie. Zwykłe przyciski nie wibrują. Wszystko wyłącza się w Profilu.

## 8. Testy

Wszystko w symulatorze iPhone'a 17 Pro, na Macach GitHuba.

| Co | Wynik |
|---|---|
| Logika (obliczenia, historia, dieta, ruch) | wszystkie przeszły |
| Testy aplikacji | 152 z 152 |
| Testy ekranów | 29 z 29 |
| Testy z włączonym „Ogranicz ruch” | trening i podsumowanie przeszły; efekty świetlne i ćwiczenie 3D czekają na wolne Maci GitHuba |
| Budowa pliku na iPhone'a | udana, 3 pliki |

- Testy ekranów przeszły w kilku turach, bo GitHub nie miał dość wolnych Maców. Między turami doszły dwie małe poprawki napisów: pasek przerwy i ciężar nad figurą bez „× 0”.
- Jeden test za pierwszym razem nie przeszedł, bo symulator nie uruchomił aplikacji na czas. W powtórce przeszedł bez zmian w kodzie.
- Jasny motyw z dużym tekstem ma własny test i przeszedł.
- Nie uruchamiałem testu prawdziwego Skrótu do Apple Zdrowia. Zależy od arkusza udostępniania Apple i jest niestabilny w symulatorze.


## 9. Wydajność

- Model i siatki są wczytywane raz i używane ponownie. Powtarzalne części maszyn mają wspólną geometrię.
- Scena zatrzymuje się, gdy schodzi z ekranu, gdy ruch jest wstrzymany i gdy aplikacja jest w tle.
- Przygotowanie sceny nie blokuje ekranu. Do czasu gotowości widać mały znak wczytywania.
- **W symulatorze pierwsze ćwiczenie po starcie aplikacji pojawiało się po około 7 sekundach**, a kolejne od razu lub po 1–3 sekundach. Symulator liczy grafikę inaczej niż telefon, więc to nic nie mówi o iPhonie. Trzeba to sprawdzić u Ciebie.
- Płynności, baterii i nagrzewania na iPhonie 12 **nie zmierzyłem**.


## 10. Znane ograniczenia

- Model nie przelatuje z karty na ekran jako jeden obiekt. Rośnie karta, a scena pojawia się w środku. Dwa żywe modele naraz obciążałyby iPhone'a 12.
- Podświetlenie mięśni pokazuje ich rolę i liczbę serii. Nie jest pomiarem.
- VoiceOver ma opisy, ale nikt nie przeszedł z nim całej aplikacji.
- Nie dodałem zewnętrznych bibliotek. Skills użyte przy wyglądzie: `dataviz` i przewodnik projektowy artefaktów Claude.

## 11. Do sprawdzenia na iPhonie 12

1. Płynność treningu przy zaliczaniu serii i przewijaniu.
2. Płynność i temperatura przy dłuższym oglądaniu ćwiczenia 3D.
3. Siła wibracji. W symulatorze ich nie ma.
4. Skaner kodów z prawdziwym opakowaniem.
5. VoiceOver i największy tekst.
6. Ekran blokady i pasek przerwy w czasie treningu.

## 12. Pliki

Bez zmian zostały: baza danych, modele danych, obliczenia treningowe i żywieniowe, progresja, Apple Health i zegarek.

**Nowe**

- `FORGE_0.13_AUDYT_I_PLAN.md`
- `FORGE_0.13_EXERCISE_3D_AUDIT.md`
- `FORGE_0.13_EXERCISE_3D_IMPLEMENTATION_REPORT.md`
- `FORGE_0.13_PREMIUM_VISUAL_EXPERIENCE_REPORT.md`
- `Forge/DesignSystem/MotionTokens.swift`
- `Forge/Features/Muscles/FigurePortrait.swift`
- `Forge/Features/Muscles/StageLook.swift`
- `Forge/Features/Training/EquipmentRig.swift`
- `Forge/Resources/Equipment.bin`
- `Packages/ForgeCore/Sources/ForgeCore/Anatomy/EquipmentModels.swift`
- `Packages/ForgeCore/Sources/ForgeCore/Anatomy/LoadDisplay.swift`
- `Packages/ForgeCore/Sources/ForgeCore/Anatomy/StandingUp.swift`
- `Packages/ForgeCore/Tests/ForgeCoreTests/EquipmentTests.swift`
- `Packages/ForgeCore/Tests/ForgeCoreTests/StandingUpTests.swift`
- `docs/RUCH_I_KOMPONENTY.md`
- `tools/anatomy/check.py`
- `tools/anatomy/equipment.py`
- `tools/anatomy/gear.py`
- `tools/anatomy/hand.py`
- `tools/anatomy/kit.py`
- `tools/anatomy/machines.py`
- `tools/anatomy/machines_lower.py`
- `tools/anatomy/mesh.py`
- `tools/anatomy/parts.py`
- `tools/anatomy/poses_lower.py`
- `tools/anatomy/poses_upper.py`
- `tools/anatomy/view.py`

**Zmienione**

- `.github/workflows/ios.yml`
- `Forge.xcodeproj/project.pbxproj`
- `Forge/App/RootView.swift`
- `Forge/App/UITestSupport.swift`
- `Forge/DesignSystem/Components.swift`
- `Forge/DesignSystem/Gauges.swift`
- `Forge/DesignSystem/LightEffects.swift`
- `Forge/DesignSystem/Motion.swift`
- `Forge/DesignSystem/Theme.swift`
- `Forge/DesignSystem/TrendChart.swift`
- `Forge/Features/Agent/AssistantView.swift`
- `Forge/Features/Agent/InsightViews.swift`
- `Forge/Features/Cardio/CardioImportView.swift`
- `Forge/Features/Cardio/CardioViews.swift`
- `Forge/Features/Cardio/HeartFigure.swift`
- `Forge/Features/Home/HomeView.swift`
- `Forge/Features/Muscles/MuscleFigure.swift`
- `Forge/Features/Muscles/MuscleModelView.swift`
- `Forge/Features/Muscles/WeeklyMusclesView.swift`
- `Forge/Features/Nutrition/BarcodeView.swift`
- `Forge/Features/Nutrition/NutritionProgress.swift`
- `Forge/Features/Nutrition/NutritionView.swift`
- `Forge/Features/Nutrition/ScannerFrame.swift`
- `Forge/Features/Profile/EffectSettingsView.swift`
- `Forge/Features/Progress/MonthSummaryView.swift`
- `Forge/Features/Progress/ProgressScreen.swift`
- `Forge/Features/Progress/TrainingStatisticsView.swift`
- `Forge/Features/Progress/VolumeAnalysisView.swift`
- `Forge/Features/Supplements/SupplementsView.swift`
- `Forge/Features/Training/AdjustWorkoutViews.swift`
- `Forge/Features/Training/ExerciseAnimation.swift`
- `Forge/Features/Training/ExerciseDetailView.swift`
- `Forge/Features/Training/PlanView.swift`
- `Forge/Features/Training/StallView.swift`
- `Forge/Features/Training/TrainingView.swift`
- `Forge/Features/Training/WorkoutDetailView.swift`
- `Forge/Features/Training/WorkoutSessionView.swift`
- `Forge/Resources/Anatomy3D.bin`
- `Forge/Resources/Motions.bin`
- `Forge/Services/AppSettings.swift`
- `ForgeTests/AnimationTests.swift`
- `ForgeTests/LookTests.swift`
- `ForgeUITests/ForgeUITests.swift`
- `Packages/ForgeCore/Sources/ForgeCore/Anatomy/ExerciseMotions.swift`
- `Packages/ForgeCore/Tests/ForgeCoreTests/ExerciseMotionsTests.swift`
- `docs/ARCHITEKTURA.md`
- `tools/anatomy/build_model.py`
- `tools/anatomy/motions.py`
- `tools/anatomy/preview.py`
- `tools/anatomy/rig.py`
- `tools/anatomy/solver.py`
