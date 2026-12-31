# FORGE 0.10: Apple Zdrowie przez Skróty

Zawiera wszystko z 0.9. Baza danych się nie zmieniła (V6).

Darmowe konto Apple może podpisać FORGE bez dostępu do Zdrowia. Aplikacja Skróty ma własny dostęp, więc może przynieść dane za FORGE.

- **Co przychodzi:** kroki, kalorie aktywne i spoczynkowe, marsz i bieg, rower, tętno spoczynkowe (14 dni), masa ciała i tkanka tłuszczowa (30 dni), sen (4 dni).
- **Czego nie ma:** treningów nagranych zegarkiem ani tętna w trakcie treningu. Skróty ich nie udostępniają.
- **Gdzie:** Profil, Apple Zdrowie. Raz „Dodaj skrót FORGE Zdrowie”, potem „Pobierz dane przez Skróty”. Na Starcie w karcie „Aktywność” jest „Pobierz nowe dane”.
- **Bez dubli:** nowe pobranie zastępuje te same dni. Masa ciała wpisana ręcznie zawsze wygrywa. Liczby, których FORGE nie rozumie, są pomijane i policzone na ekranie.
- **Prywatność:** nic nie wychodzi poza iPhone'a. FORGE przyjmuje dane tylko z linku z jednorazowym kodem, który sam wysłał do skrótu.
- **Odłączenie** usuwa wszystko, co przyszło ze Zdrowia.

Skrót powstaje w `tools/skrot/build.py`, a podpisuje go praca `skrot` na Macu.

**NIEZWERYFIKOWANE** na prawdziwym iPhonie: sam skrót (symulator go nie sprawdza), nazwy danych i jednostki w polskim iOS, fazy snu.
