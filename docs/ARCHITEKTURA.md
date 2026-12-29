# Architektura

```
Packages/ForgeCore      czysty Swift, bez UI i bazy danych, testowany także na Linuksie
  Domain                mięśnie, typy ćwiczeń, jednostki, migawki treningów
  Catalog               wbudowane ćwiczenia z przypisanymi mięśniami
  Analytics             objętość, 1RM, rekordy, obciążenie mięśni, trendy, zapotrzebowanie
  Anatomy               położenie warstw rysunku i mapa dotyku
Forge
  App                   start aplikacji, zakładki
  Models                modele SwiftData i wersja schematu
  Services              jedyne miejsca, które zapisują dane i planują powiadomienia
  DesignSystem          kolory, odstępy, typografia, karty, przyciski, wykresy
  Features              ekrany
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
postać, a obok niej osobny obraz każdej z 20 partii i mapę dotyku. Aplikacja barwi warstwy niezależnie. Obracany model 3D
ważyłby dziesiątki megabajtów i wolniej się ładował, a na telefonie nie byłby czytelniejszy. W rysunku otwarto cienkie
powięzie, które w ciele zasłaniają prosty brzucha, prostownik grzbietu i mięśnie równoległoboczne.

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
Przypisane mięśnie są czytane na bieżąco, więc poprawka mapowania działa też wstecz.

**Apple Zdrowie jest osobnym źródłem.** `HealthKitReader` tylko czyta, `HealthSync` zapisuje kopię, a `HealthMatcher` w `ForgeCore`
łączy i odsiewa powtórki. Zaimportowany trening to osobny model `HealthWorkout` bez serii, więc nie trafia do rekordów ani mapy mięśni.
iOS nie zdradza, że użytkownik odmówił odczytu, dlatego pusta odpowiedź nigdy niczego nie usuwa. Tętno w czasie treningu jest
czytane na żądanie i nie jest zapisywane.

**Open Food Facts jest podpowiedzią, a nie źródłem prawdy.** Klient w `ForgeCore/Food` odczytuje różne postaci odpowiedzi, sprawdza
cyfrę kontrolną kodu i oznacza braki. Produkt zapisany na telefonie ma pierwszeństwo przed bazą, bo użytkownik mógł go poprawić.
Wysyłany jest tylko kod lub szukany tekst. Limity (około 15 odczytów i 10 wyszukiwań na minutę) są powodem, że szukanie rusza na żądanie.

**Rozpoznawanie ćwiczeń działa na telefonie.** `ExerciseFinder` porównuje słowa z polskimi, angielskimi i potocznymi nazwami.
Gdy kilka ćwiczeń pasuje tak samo dobrze i nie mają wspólnego głównego mięśnia, nie podpowiada nic.

**Schemat bazy ma wersję** (`ForgeSchemaV2`) i spełnia wymagania CloudKit, żeby synchronizację dało się dodać później.

## Uprawnienia i zależności

| Co | Kiedy | Etap |
|---|---|---|
| Powiadomienia | po włączeniu przypomnienia lub w ustawieniach powiadomień | 1 |
| HealthKit | odczyt tętna, kalorii, kroków, masy, treningów | 2 |
| Aparat i Open Food Facts | skaner kodów i wyszukiwanie produktów | 3 |
| Zdjęcia sylwetki | tylko lokalnie | 4 |
