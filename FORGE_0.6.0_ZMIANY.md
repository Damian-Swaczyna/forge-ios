# FORGE 0.6.0: zmiany

Wersja 0.6.0, kompilacja 8. Baza danych w wersji 5. Nic nie było jeszcze sprawdzone na prawdziwym iPhonie ani Apple Watch: **NIEZWERYFIKOWANE** na urządzeniu.

## Plany treningowe
- Trening → Plan treningowy: dni, które robisz po kolei, z ćwiczeniami, liczbą serii i zakresem powtórzeń.
- Dzień planu można utworzyć z minionego treningu, w jego menu.
- „Trening” podpowiada następny dzień. Trening poza planem niczego nie przesuwa.
- Trening pamięta plan z chwili startu, więc późniejsza zmiana planu nie zmienia ocen dawnych treningów.
- Podpowiedź ciężaru korzysta z zakresu z planu: większy ciężar dopiero, gdy każda seria osiągnie górną granicę.
- Asystent odpowiada na pytanie o następny trening według planu i ocenia, ile zaplanowanych serii robisz, od trzech treningów z planu w 28 dni.
- Bez planu aplikacja działa jak dotąd. Plan jest w zaszyfrowanej kopii.

## Licznik przerwy na ekranie blokady
- Odliczanie, następne ćwiczenie i seria, także w Dynamic Island. iOS odlicza sam, FORGE nie musi działać w tle.
- Pojawia się przy pierwszej przerwie i znika po zakończeniu treningu. Można je wyłączyć w Ustawieniach iPhone'a.
- To osobne rozszerzenie aplikacji. `FORGE-basic.ipa` go nie zawiera, na wypadek problemu z podpisem.

## Kalorie całkowite
- Obok aktywnych widać sumę aktywnych i spoczynkowych z Apple Zdrowia. Gdy choć jednej części brakuje, sumy nie ma.
- Po aktualizacji FORGE raz czyta ponownie treningi z ostatniego roku, żeby uzupełnić dawne wpisy.

## Baza danych
- Wersja 5 tylko dodaje: trzy tabele planu i jedną kolumnę w treningach z Apple Zdrowia. Przed aktualizacją FORGE robi kopię plików bazy.
