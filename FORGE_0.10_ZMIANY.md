# FORGE 0.10: Apple Zdrowie, wybór treningu i codzienne skróty

Zawiera wszystko z 0.9. Baza danych się nie zmieniła (V6). Zestawy posiłków i lżejszy tydzień są w ustawieniach, więc trafiają też do kopii.

## Nowe funkcje

- **Wybór treningu:** na Treningu i na Starcie są wszystkie dni planu, a nie tylko następny. Jedno dotknięcie pokazuje inny dzień, drugie go zaczyna. Ostatnia propozycja, „Zaległe mięśnie”, to ćwiczenia na partie z najmniejszą pracą w ostatnich 7 dniach, także bez planu. Bez planu albo z jednym dniem jest przycisk do gotowych planów.
- **Widżet** na ekran główny (mały i średni) i na ekran blokady: następny trening i tydzień. Dotknięcie otwiera Trening. Nie ma w nim wagi, jedzenia ani danych o zdrowiu. Gdy FORGE ma blokadę, widżet nie pokazuje ćwiczeń.
- **Zestawy posiłków:** zakładka przy posiłku zapisuje go jako „Moje śniadanie”. Potem jedno dotknięcie w Diecie dodaje całość, a „Cofnij” ją usuwa.
- **Lżejszy tydzień:** FORGE proponuje go, gdy od 6 tygodni nie było przerwy, a co najmniej połowa ocenionych ćwiczeń (minimum 2) nie rośnie. Przez 7 dni te same ciężary i połowa serii. Plan się nie zmienia.
- **Podsumowanie miesiąca** w Postępach: co urosło, co stoi i jedna rzecz do poprawy.

## Spokojniejszy wygląd

- **Start:** wskazówka tygodnia to jedna linia, rozwija się dotknięciem.
- **Trening:** dzisiejszy trening na górze, pod nim cztery małe przyciski w jednym rzędzie i historia.
- **Postępy:** najpierw zdanie o tym, co się zmieniło. Okres wykresów jest w prawym górnym rogu.
- **Dieta:** makroskładniki raz. Z celami są trzy paski, bez celów jeden pasek z proporcjami.

## Apple Zdrowie przez Skróty

Darmowe konto Apple może podpisać FORGE bez dostępu do Zdrowia. Aplikacja Skróty ma własny dostęp, więc może przynieść dane za FORGE.

- **Co przychodzi:** kroki, kalorie aktywne i spoczynkowe, marsz i bieg, rower, tętno spoczynkowe (14 dni), masa ciała i tkanka tłuszczowa (30 dni), sen (4 dni).
- **Czego nie ma:** treningów nagranych zegarkiem ani tętna w trakcie treningu. Skróty ich nie udostępniają.
- **Gdzie:** Profil, Apple Zdrowie. Raz „Dodaj skrót FORGE Zdrowie”, potem „Pobierz dane przez Skróty”. Na Starcie w karcie „Aktywność” jest „Pobierz nowe dane”.
- **Bez dubli:** nowe pobranie zastępuje te same dni. Masa ciała wpisana ręcznie zawsze wygrywa. Liczby, których FORGE nie rozumie, są pomijane i policzone na ekranie.
- **Prywatność:** nic nie wychodzi poza iPhone'a. FORGE przyjmuje dane tylko z linku z jednorazowym kodem, który sam wysłał do skrótu.
- **Odłączenie** usuwa wszystko, co przyszło ze Zdrowia.

Skrót powstaje w `tools/skrot/build.py`, a podpisuje go praca `skrot` na Macu.

**NIEZWERYFIKOWANE** na prawdziwym iPhonie: sam skrót (symulator go nie sprawdza), nazwy danych i jednostki w polskim iOS, fazy snu. Także widżet: Sideloadly z darmowym kontem może nie dać mu wspólnego miejsca na dane. Wtedy widżet tylko otwiera FORGE.
