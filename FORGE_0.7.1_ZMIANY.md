# FORGE 0.7.1: więcej ćwiczeń, cardio, dodawanie bez opóźnienia

Wersja 0.7.1, kompilacja 11. Baza danych w wersji 6. Kolory, karty i nawigacja bez zmian. **NIEZWERYFIKOWANE** na prawdziwym iPhonie.

## Opóźnienie przy dodawaniu ćwiczeń
Przyczyna **nie jest znaleziona**. Pierwsze wyjaśnienie (FORGE ustawiał drugą stronę powiązania, `item.workout`, a nie listę w treningu) obalił test na Macu: ekran dowiadywał się o zmianie od razu także wtedy. W symulatorze opóźnienia nie udało się odtworzyć. Zabezpieczenia: FORGE zmienia teraz listę, na którą patrzy ekran, a od 0.7.2 ekran treningu odświeża się też po każdym zapisie, niezależnie od SwiftData. Czy to pomaga na iPhonie, pokaże dopiero telefon. Zmianę listy zrobiono też przy seriach, dniach planu, wpisach jedzenia i suplementach. Pilnują tego testy `InstantChangeTests`.

Przy okazji: wyszukiwarka dzieli nazwy ćwiczeń na słowa raz, a nie przy każdej literze. Lista bierze mięśnie z katalogu, bez pytania bazy o każde ćwiczenie. Start aplikacji czyta mięśnie wszystkich ćwiczeń naraz.

## Ćwiczenia
Było 60, jest 125: 51 nowych siłowych (głównie maszyny, wyciągi, suwnica Smitha i hantle) i 14 rodzajów cardio. Każde nowe ćwiczenie siłowe ma opis, mięśnie, nazwy polskie i angielskie oraz animację. Cardio ma animację tam, gdzie ruch jest tam i z powrotem (orbitrek, wioślarz, schody, ergometr narciarski). „Seated triceps press” to „Wyciskanie na triceps na maszynie”, dostępne od 0.6.0.

## Cardio
Czas w minutach i dystans (nieobowiązkowy). Cardio nie liczy się do serii, objętości ani mięśni, więc nie zaburza analizy siłowej. Ma rekordy czasu i dystansu, działa w planie (w minutach), w kopii i w CSV (nowa ostatnia kolumna `dystans_m`). FORGE nie podpowiada progresji cardio. Na zegarku cardio się nie pokazuje, wpisuje się je na iPhonie.

## Baza danych
Wersja 6 dodaje jedną nieobowiązkową kolumnę: dystans serii. Bez niej nie da się zapisać kilometrów. Modele wersji 4 i 5 są zamrożone, a testy otwierają bazy wersji 3, 4 i 5 oraz plik z 0.5.0. Format kopii pozostał w wersji 2, a starsze kopie nadal się wczytują.
