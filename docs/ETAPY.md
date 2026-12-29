# Etapy

## 1. Aplikacja podstawowa
Zakładki, ekran startowy z wyborem kart, profil i cele, baza ćwiczeń, własne ćwiczenia, zapis treningu z poprzednim wynikiem
i licznikiem przerw, historia, rekordy, wykresy, mapa mięśni dla treningu i tygodnia, suplementy z przypomnieniami,
kopia danych i eksport CSV. Ręczny zapis posiłków i pomiarów jest już teraz, bo ekran startowy go potrzebuje.

## 2. Apple Health
Zgoda tylko na odczyt, import ostatniego roku, a potem samych zmian. Trening z Apple Watch nagrany w czasie treningu FORGE
jest z nim łączony, a powtórki tej samej aktywności z kilku aplikacji są ukrywane. Wykresy tętna i aktywności, karta aktywności
na ekranie startowym, masa ciała i talia z Apple Zdrowia. Wartość wpisana ręcznie ma pierwszeństwo.

## 3. Dieta
Wyszukiwanie i odczyt produktów z Open Food Facts, skaner kodów, poprawianie i zapis produktów na telefonie, historia z wykresami
kalorii, białka i makro. Braki i błędne wartości z bazy są oznaczane i trzeba je uzupełnić przed zapisem. Dodatkowo: angielskie
i potoczne nazwy ćwiczeń oraz podpowiedź mięśni dla własnych ćwiczeń.

## 4. Analityka i Apple Watch
Zalecenia po treningu (białko, sen, następny trening), każde z danymi, z których wynika.
Zdjęcia sylwetki z porównaniem, skład ciała z wpisanych pomiarów, analiza objętości i proporcji, statystyki treningu, obracany model
3D mięśni. Osobna aplikacja na zegarek: czas, tętno, kalorie i odhaczanie serii.

## Po etapie 4
Liczba treningów na partię w tygodniu. Animacje wszystkich wbudowanych ćwiczeń z podświetlonymi mięśniami.

## 0.4.2: stabilizacja
Przegląd całego kodu, naprawione błędy, zaszyfrowana kopia ze zdjęciami i trzecia wersja bazy. Zawiera wszystko z 0.5.0.
Szczegóły: `FORGE_0.4.2_AUDIT.md`, `FORGE_0.4.2_CHANGELOG.md`, `FORGE_DEVICE_TEST_CHECKLIST.md`.

## 0.5.0 (kompilacja 7): Apple Trening i fundamenty agenta
Łączenie treningu z aplikacji Trening z seriami z FORGE, asystent oparty na regułach, czwarta wersja bazy, poprawki B1–B17 z audytu.
Szczegóły i stan testów: `FORGE_IMPLEMENTATION_REPORT.md`.

## Czego nie da się sprawdzić bez iPhone'a
- wyświetlenie powiadomienia o suplemencie i o końcu przerwy
- wibracje
- wygodę mapy mięśni pod palcem
- prawdziwe dane z Apple Watch (rozpoznanie zegarka sprawdzają testy na danych zastępczych)
- działanie Apple Zdrowia po podpisaniu darmowym kontem Apple
- skanowanie kodu aparatem (symulator nie ma aparatu, więc testy wpisują kod ręcznie)
- czujniki i zapis treningu na prawdziwym Apple Watch oraz rozmowę zegarka z telefonem (testy sprawdzają logikę i wygląd ekranów)
- zrobienie zdjęcia sylwetki aparatem
- instalację aplikacji na zegarku darmowym kontem Apple, dlatego zwykły plik do instalacji jest bez niej

Instalacja na własnym iPhonie wymaga podpisu Apple.
