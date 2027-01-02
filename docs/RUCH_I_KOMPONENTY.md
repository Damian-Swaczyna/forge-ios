# Ruch, stany i wspólne elementy FORGE

Jedno źródło: `Forge/DesignSystem`. Ekrany używają nazw stąd i nie wpisują własnych czasów, kolorów ani zaokrągleń.

## Ruch (`MotionTokens.swift`)

| Nazwa | Kiedy | Charakter |
|---|---|---|
| `press`, `release` | palec na przycisku | 0,09 s w dół, sprężyste 0,28 s z powrotem |
| `change` | coś wybrane, otwarte, dodane, usunięte | sprężyste, krótkie |
| `slide` | znacznik zakładki jedzie do następnej | 0,3 s |
| `complete` | zaliczona seria: duży przycisk staje się haczykiem | 0,38 s |
| `move` | karta zmienia miejsce, otwiera się następne ćwiczenie | gładkie 0,5 s |
| `arrive` | odczytany kod kreskowy | lekka sprężyna |
| `fade`, `fadeSlowly`, `leave` | sama przezroczystość | 0,15 s, 0,3 s, 0,09 s |
| `number` | cyfry przewijają się do nowej wartości | gładkie |
| `fill`, `refill` | pierścień przy pierwszym pokazaniu i przy zmianie | 0,9 s i 0,8 s |
| `chart` | wykres przechodzi na inny okres | 0,55 s |
| `muscles` | kolory mapy mięśni | 0,35 s |
| `stand`, `turn`, `draw`, `record` | czas efektów rysowanych klatka po klatce | sekundy |

Zasady:
- Przy „Ogranicz ruch” każda nazwa, która przesuwa elementy, zamienia się w krótkie przenikanie. Robi to `Motion`, a nie ekran.
- Zwykła czynność nigdy nie świeci mocniej niż rekord lub cel.
- Animacja zmienia wygląd, nigdy wartość. Oś wykresu stoi, gdy rosną słupki.
- Efekt działa raz (`OneShot`) i potem nic nie rysuje.

## Efekty i przełączniki (`LightEffects`)

| Właściwość | Ustawienie |
|---|---|
| `isOn`, `isFull` | siła: wyłączone, delikatne, pełne |
| `growsCards` | animacje przejść |
| `scansMuscles` | skan mięśni |
| `celebrates` | efekty osiągnięć |
| `Haptics.isOn` | wibracje |
| `playsExercises` | ruch modelu ćwiczeń |

## Wibracje

| Zdarzenie | Odczucie |
|---|---|
| zaliczona seria | jedno stuknięcie (`impact`) |
| koniec przerwy | dwa stuknięcia (`Haptics.restEnd`) |
| rekord | długie, mocne (`Haptics.record`) |
| cel tygodnia lub białka | trzy stuknięcia (`Haptics.goal`) |
| zapisany posiłek, zakończony trening | `success` |
| kod nieznany lub błąd sieci | `warning` |
| seria bez wyniku | `error` |

Zwykłe przyciski nie wibrują.

## Stany (`ControlState`)

`idle, selected, active, completed, disabled, loading, success, warning, error`. Każdy ma tekst, tło, obwódkę i czasem symbol. Wciśnięcie dodają style przycisków. Kolor nigdy nie jest jedyną informacją.

## Karty (`CardKind`)

`standard`, `main` (jedna na ekran), `achievement`, `active(część)`, `warning`. Cienie i światło krawędzi są w `CardStyle`.

## Przejścia

- `GrowingLink`: karta rośnie w ekran.
- `growSource` i `grown`: to samo dla arkusza i treningu. Trening wyrasta z karty na Starcie (`today`), z planu (`plan`) albo z paska (`bar`). `AppRouter.openWorkout(from:)` zapisuje skąd.

## Scena 3D

| Plik | Rola |
|---|---|
| `StageLook` | światło, materiały, cień |
| `MuscleScene` | figura, kamera, kolory mięśni. Model i siatki są wczytane raz dla całej aplikacji |
| `ExerciseFigure` | ćwiczenie: poza, sprzęt, czas |
| `EquipmentRig` | części maszyn, stos, talerze, hantle |
| `StandingUp` (ForgeCore) | droga z ćwiczenia do pozycji stojącej bez rozciągania kości |
| `LoadLook` (ForgeCore) | ile talerzy pokazać dla ciężaru |
| `FigureStudio` | nieruchome zdjęcia figury na Start |

Ruch i sprzęt powstają w `tools/anatomy`. Nowe ćwiczenie: poza w `poses_upper.py` lub `poses_lower.py`, sprzęt z `kit.py`, `gear.py`, `machines*.py`, pomiar `check.py`, podgląd `view.py`, zapis `build_model.py`.

Scena rysuje się tylko wtedy, gdy jest na ekranie i coś się rusza.
