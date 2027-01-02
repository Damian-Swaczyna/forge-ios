# Architektura

```
Packages/ForgeCore      czysty Swift, bez UI i bazy danych, testowany także na Linuksie
  Domain                mięśnie, typy ćwiczeń, jednostki, migawki treningów
  Catalog               wbudowane ćwiczenia z przypisanymi mięśniami
  Analytics             objętość, 1RM, rekordy, obciążenie mięśni, trendy, zapotrzebowanie
  Anatomy               położenie warstw rysunku, mapa dotyku, odczyt modelu 3D
  Coach                 zalecenia i cel na następny trening
  Agent                 wspólny format wniosków, cztery moduły, koordynator, odpowiedzi, filtr prywatności
  Health                łączenie nagrań Apple z treningami, wnioski o trwającym nagraniu
  Watch                 wiadomości między telefonem a zegarkiem
Forge
  App                   start aplikacji, zakładki
  Models                modele SwiftData i wersja schematu
  Services              jedyne miejsca, które zapisują dane i planują powiadomienia
  DesignSystem          kolory, odstępy, typografia, karty, przyciski, wykresy
  Features              ekrany
ForgeWatch                aplikacja na Apple Watch
ForgeTests, ForgeUITests
tools/anatomy           skrypty tworzące rysunek mięśni
```

## Przepływ danych

1. Ekran wywołuje usługę, na przykład `WorkoutStore`.
2. Usługa zapisuje modele SwiftData i tworzy z nich migawki `SessionRecord`.
3. `ForgeCore` liczy z migawek objętość, rekordy i obciążenie mięśni.
4. Wszystkie ekrany czytają te same migawki, więc liczby zawsze się zgadzają.

## Najważniejsze decyzje

**Mapa mięśni to warstwy 2D z prawdziwego modelu 3D.** Każdy mięsień jest osobną siatką z BodyParts3D. Skrypt renderuje
postać, a obok niej osobny obraz każdej z 20 partii i mapę dotyku. Aplikacja barwi warstwy niezależnie. W rysunku otwarto cienkie
powięzie, które w ciele zasłaniają prosty brzucha, prostownik grzbietu i mięśnie równoległoboczne.

**Obracany model 3D powstaje z tych samych siatek.** `render_anatomy.py --export` upraszcza je, usuwa trójkąty niewidoczne z zewnątrz
i liczy cieniowanie. `build_model.py` dodaje stawy i zapisuje `Anatomy3D.bin` (0,7 MB), a mięśnie parzyste zapisuje raz (aplikacja robi
odbicie). Czyta go `AnatomyModel` w `ForgeCore`, a rysuje SceneKit.

**Animacje ćwiczeń to ruch tej samej postaci, a nie filmy.** `rig.py` mówi, który staw porusza którym punktem siatki. `poses_upper.py`
i `poses_lower.py` opisują ruch i sprzęt każdego ze 115 ćwiczeń, a `solver.py` wylicza z tego ustawienie rąk i nóg. Maszyny są złożone
ze sztywnych części (`kit.py`, `machines*.py`), które tylko się obracają i przesuwają. `check.py` mierzy chwyt, stawy i wnikanie ciała w sprzęt,
`view.py` rysuje pozy bez Maca, a `build_model.py` zapisuje `Motions.bin` (13 póz na ćwiczenie) i `Equipment.bin` (166 części). Aplikacja czyta
tylko ćwiczenie, które pokazuje. Talerze i stos zależą od serii z treningu, ale to obraz, a nie pomiar sił. Własne ćwiczenia nie mają animacji.

**Ruch i wygląd mają jedno źródło.** Opis nazw, stanów, wibracji i przejść jest w [RUCH_I_KOMPONENTY.md](RUCH_I_KOMPONENTY.md).

**Zalecenia to jawne reguły, a nie model AI.** `Coach` porównuje białko, sen, przerwy i ostatnie serie z celami. Każde zalecenie pokazuje
swoje dane, a gdy ich brakuje, milczy. Skład ciała liczy się tylko z wpisanego pomiaru tkanki tłuszczowej, nigdy z samej masy.

**Reguły liczą, model językowy w przyszłości tłumaczy.** Moduły w `ForgeCore/Agent` dostają gotowy `AgentSnapshot` i zwracają `Insight` z danymi,
pewnością i brakami. `AgentStore` tylko czyta bazę. Każda liczba niesie źródło (`DataSource`), a `PrivacyFilter` jest jedyną drogą do przyszłego modelu
i nie przepuszcza niczego, co zależy od Apple Zdrowia.

**Domyślnie nagrywa Apple Trening.** Zegarek prowadzi jedną sesję, więc FORGE jej nie zaczyna bez potwierdzenia. Trwający trening Apple jest tylko
wnioskiem z gęstych pomiarów tętna. Ręczny wybór połączenia ma pierwszeństwo przed regułami `HealthMatcher`.

**Zegarek nagrywa, telefon prowadzi trening** (gdy wybrano nagrywanie w FORGE). `ForgeWatch` nagrywa sesję `HKWorkoutSession` i zapisuje ją w Apple Zdrowiu, skąd telefon ją
importuje i łączy z seriami. Telefon wysyła na zegarek następną serię, a zegarek odsyła identyfikator zrobionej serii, więc powtórzona
wiadomość niczego nie zmienia.

**Zdjęcia sylwetki** są zmniejszane, tracą metadane (także miejsce) i leżą tylko w bazie aplikacji. Trafiają do zaszyfrowanej kopii danych bez dalszej utraty jakości.

**Udział mięśni jest daną, a nie kodem UI.** `ExerciseMuscleMapping` łączy ćwiczenie z mięśniem, rolą i udziałem.
Seria liczy się dla mięśnia jako: waga roli × udział. Domyślnie główny 100%, pomocniczy 50%, do zmiany w ustawieniach.

**Porównywane są tylko zgodne wartości.** Rodzaj ćwiczenia (ciężar, masa ciała, wspomaganie, czas) wyznacza dozwolone miary.

**Zasady obliczeń**
- 1RM: wzór Epleya, tylko serie do 12 powtórzeń.
- Ćwiczenia z hantlami: wpisujesz ciężar jednego hantla, objętość liczy oba.
- Podciąganie i dipy: objętość używa masy ciała z dnia treningu. Bez pomiaru masy wynosi 0.
- Rozgrzewka nie wchodzi do objętości, rekordów ani mapy.
- Pierwszy trening ćwiczenia ustala punkt wyjścia i nie jest rekordem.
- Rekordy są przeliczane od nowa po każdym zapisie, edycji i usunięciu.

**Historia się nie zmienia.** Trening kopiuje nazwę i rodzaj ćwiczenia, a wpis w diecie kopiuje wartości odżywcze.
Trening kopiuje też mięśnie (`musclesRaw`), więc poprawka mapowania zmienia dawne treningi tylko na wyraźną prośbę.

**Apple Zdrowie jest osobnym źródłem.** `HealthKitReader` tylko czyta, `HealthSync` zapisuje kopię, a `HealthMatcher` w `ForgeCore`
łączy i odsiewa powtórki. Zaimportowany trening to osobny model `HealthWorkout` bez serii, więc nie trafia do rekordów ani mapy mięśni.
iOS nie zdradza, że użytkownik odmówił odczytu, dlatego pusta odpowiedź nigdy niczego nie usuwa. Tętno w czasie treningu jest
czytane na żądanie i nie jest zapisywane.

**Open Food Facts jest podpowiedzią, a nie źródłem prawdy.** Klient w `ForgeCore/Food` odczytuje różne postaci odpowiedzi, sprawdza
cyfrę kontrolną kodu i oznacza braki. Produkt zapisany na telefonie ma pierwszeństwo przed bazą, bo użytkownik mógł go poprawić.
Wysyłany jest tylko kod lub szukany tekst. Limity (około 15 odczytów i 10 wyszukiwań na minutę) są powodem, że szukanie rusza na żądanie.

**Rozpoznawanie ćwiczeń działa na telefonie.** `ExerciseFinder` porównuje słowa z polskimi, angielskimi i potocznymi nazwami.
Gdy kilka ćwiczeń pasuje tak samo dobrze i nie mają wspólnego głównego mięśnia, nie podpowiada nic.

**Kopia danych jest szyfrowana** (`Services/Backup`). Klucz powstaje z hasła przez PBKDF2-HMAC-SHA256 (600 000 powtórzeń, losowa sól),
a każda część pliku jest zamknięta AES-256-GCM z własnym losowym noncem. Przywracanie najpierw odszyfrowuje i sprawdza cały plik,
a potem robi jeden zapis w bazie. Nowe pole w `Backup` musi być opcjonalne, żeby dało się czytać starsze kopie.

**Dzień posiłku to liczba** (`DayKey`, na przykład 20261229), a nie chwila, więc podróż do innej strefy czasowej niczego nie przesuwa.

**Brak wartości odżywczej nie jest zerem.** `unknownRaw` wymienia składniki, których etykieta nie podaje, a sumy mówią, że są niepełne.

**Schemat bazy ma wersję** (`ForgeSchemaV4`, a kopie starych modeli są w `FrozenTraining`, `FrozenNutrition` i `FrozenNutrition3`) i spełnia wymagania CloudKit, żeby synchronizację dało się dodać później.

## Uprawnienia i zależności

| Co | Kiedy | Etap |
|---|---|---|
| Powiadomienia | po włączeniu przypomnienia, przy pierwszej przerwie lub w ustawieniach powiadomień | 1 |
| HealthKit | odczyt tętna, kalorii, kroków, masy, treningów | 2 |
| Aparat i Open Food Facts | skaner kodów i wyszukiwanie produktów | 3 |
| Zdjęcia sylwetki | tylko lokalnie | 4 |
