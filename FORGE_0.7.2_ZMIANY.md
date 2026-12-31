# FORGE 0.7.2: serce, stoper i cardio ze zrzutu ekranu

Zawiera wszystko z 0.7.1. Baza danych się nie zmieniła (dalej V6), historia zostaje bez zmian.

## Co nowego
- **Kafelek Cardio na Starcie.** Prawdziwe serce, w stylu postaci: szare, a limonka podnosi się z każdą minutą cardio. Lekko bije. Bicie i napełnianie wyłącza przełącznik „Efekty świetlne” albo systemowe Ograniczanie ruchu. Kafelek można przesunąć lub ukryć w „Dostosuj ekran”.
- **Cel minut na tydzień.** Na początek 90, do zmiany od 10 do 600 na ekranie cardio. Liczą się odhaczone serie cardio z treningów w FORGE, od poniedziałku.
- **Ekran cardio.** Duże serce, minuty, dystans i dni tygodnia. Stąd zaczyna się cardio jednym dotknięciem.
- **Stoper.** Pierścień zamyka się przy celu. Liczy dalej po zamknięciu FORGE i jest na ekranie blokady. Pauza i zakończenie treningu zapisują czas w serii. Na końcu wpisuje się dystans.
- **Dodaj z Apple Treningów.** FORGE czyta liczby ze zrzutu podsumowania treningu, na telefonie. Wszystko można poprawić przed zapisem. Obraz nie jest zapisywany ani wysyłany. Tętno i kalorie trafiają do notatki treningu. FORGE ostrzega, gdy podobny trening już jest.

## Co działa inaczej
- Trening z samym cardio nie liczy się do tygodniowego celu treningów siłowych, serii tygodni ani oceny trzymania się planu. W historii i statystykach dalej jest treningiem.

## Czego nie wiadomo
- Dlaczego w 0.4.2 dodane ćwiczenia pojawiały się z opóźnieniem. W symulatorze nie udało się tego odtworzyć. Od 0.7.2 ekran treningu odświeża się po każdym zapisie. **NIEZWERYFIKOWANE** na iPhonie.
- **NIEZWERYFIKOWANE** na iPhonie: odczyt prawdziwego zrzutu z aplikacji Apple (testy używają narysowanego podsumowania), stoper na ekranie blokady, płynność i zużycie baterii przez bijące serce.
- Treningi, które Apple Zdrowie samo przysłało do FORGE, nie napełniają serca.

## Źródło
Serce: BodyParts3D, © The Database Center for Life Science, CC BY 4.0, siatki przygotowane przez Human Atlas i Dagno (`@dagno/anatomy-model`), zmienione. Skrypt: `tools/anatomy/heart.py`.
