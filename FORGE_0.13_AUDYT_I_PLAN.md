# FORGE 0.13: audyt wersji 0.12 i plan zmian

Stan na 2 stycznia 2027. Audyt powstał z czytania kodu. Kod aplikacji nie został jeszcze zmieniony. Wydajności na iPhonie 12 nie zmierzono, więc uwagi o szybkości mówią, co program robi, a nie ile to trwa.

## Co jest dobre i zostaje

- Kolory, odstępy, zaokrąglenia i kroje pisma mają jedno źródło (`Theme.swift`). Ekrany używają nazw.
- Efekty świetlne działają raz i nic nie rysują między uruchomieniami. Animacja ćwiczenia zatrzymuje się, gdy ekran znika.
- Są trzy poziomy efektów, cztery przełączniki i obsługa „Ogranicz ruch”.
- Model ma około 39 tys. punktów i 62 tys. trójkątów oraz zapisane przyciemnienie zagłębień. To lekki model.

## Co hamuje wrażenie jakości

| Obszar | Stan w 0.12 | Zmiana w 0.13 |
|---|---|---|
| Ruch | Ponad 60 animacji z czasami wpisanymi w ekranach, głównie `.snappy` | Jeden zestaw: dotknięcie, zmiana stanu, przejście, liczba, osiągnięcie |
| Stany | Przycisk, kafel i wiersz opisują stany osobno | Wspólne stany: spoczynek, wciśnięty, wybrany, aktywny, zrobiony, wyłączony, wczytywanie, błąd |
| Materiał 3D | Prosty model światła, mięsień świeci płaskim kolorem | Materiał zależny od światła, ciemniejsza limonka w zagłębieniach, widoczne włókna |
| Światło 3D | Cztery światła bez cienia, postać nie stoi na podłodze | Miękkie światło główne, światło konturowe, jeden cień i cień pod stopami |
| Ruch modelu | 9 zapisanych póz łączonych prostymi odcinkami | Te same pozy łączone gładką krzywą |
| Ruch / Mięśnie | Dwa osobne widoki: scena 3D i płaskie rysunki | Jedna scena. Postać wstaje, sprzęt znika, mięśnie zapalają się stopniowo |
| Przejścia | Karta rośnie, ale model w nowym ekranie powstaje od nowa | Ten sam model przechodzi z karty do ekranu |
| Wykres | Nowy okres rysuje wykres od początku | Linia i oś przechodzą z okresu w okres |

## Problem w architekturze i najmniejsza zmiana

Dziś każdy ekran ćwiczenia i mapa 3D budują własną scenę, materiały i siatki. Dlatego model nie może płynnie przejść z karty do ekranu.

Propozycja: jeden wspólny „magazyn modelu”, który trzyma wczytane siatki i gotową scenę, a ekrany ją wypożyczają. Na ekranie działa wtedy najwyżej jeden żywy model. Dane, trening, dieta i baza zostają bez zmian. Zmiana dotyczy `MuscleModelView.swift`, `ExerciseAnimation.swift` i nowego pliku magazynu.

Drugie ograniczenie: działający trening jest osobnym oknem nad zakładkami. Model może przejść między nimi tylko przez krótką warstwę pośrednią. Jeśli na iPhonie będzie to szarpać, zostanie zwykłe przejście karty.

## Co pokazują filmy

1. **Start i wejście w trening**: główna karta z modelem, przejście z możliwością cofnięcia w połowie.
2. **Trening**: zmiana ciężaru, zaliczona seria wypełnia mięsień, pierścień przerwy z następną serią, przejście do kolejnej maszyny.
3. **Ćwiczenie 3D**: Ruch i Mięśnie w jednej scenie.
4. **Podsumowanie**: partia po partii, porównanie, rekord, a cel tygodnia dopiero po nim.
5. **Postępy**: zmiana okresu i zbliżenie do wybranego mięśnia.
6. **Dieta i ustawienia efektów**.

Filmy to makiety zrobione poza aplikacją z prawdziwego modelu i ruchów FORGE. Liczby i nazwy są przykładowe. Filmy pokazują cel. Wygląd na iPhonie może się nieco różnić.

## Skąd biorą się podświetlenia

- Mięśnie główne i pomocnicze: z przypisania mięśni do ćwiczeń, które już jest w FORGE.
- Wypełnianie mięśnia w treningu: zaliczone serie podzielone przez zaplanowane. To postęp ćwiczenia, a nie pomiar pracy mięśnia.
- Intensywność w tygodniu: liczba serii względem celu. To przybliżenie, a nie pomiar.

## Kolejność prac po akceptacji

1. Zestaw ruchu, stany i przełączniki efektów.
2. Nowe światło i materiały 3D, wspólny model, jedna scena Ruch / Mięśnie.
3. Przejścia między ekranami.
4. Trening, przerwa i podsumowanie.
5. Start i wykresy.
6. Dieta, Profil, Skaner.
7. Testy, porównania, raport i plik instalacyjny.

## Zabezpieczenia

- Efekt, który spowalnia trening, wypada. Cień i światło konturowe będzie można wyłączyć w kodzie osobno.
- „Ogranicz ruch”: bez lotów modelu, tylko zmiana stanu.
- Bez zmian: baza, historia, progresja, dieta, Apple Health, zegarek, istniejące funkcje i animacje ćwiczeń.
- Płynności, nagrzewania i baterii nie da się potwierdzić bez Twojego iPhone'a 12.
