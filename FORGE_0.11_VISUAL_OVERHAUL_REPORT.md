# FORGE: raport z odświeżenia wyglądu

Wersja aplikacji: **0.12.0 (build 18)**. Zawiera wszystkie funkcje 0.11.0. Nazwa pliku raportu jest taka, jak w zleceniu.
Wszystko sprawdziłem w symulatorze iPhone'a. Na fizycznym telefonie nic jeszcze nie było uruchamiane, lista rzeczy do sprawdzenia jest w punkcie 11.

Zdjęcia przed i po: `1-zakladki.jpg`, `2-trening.jpg`, `3-szczegoly.jpg`, jasny motyw z dużym tekstem: `4-jasny-duzy-tekst.jpg`. Film z aplikacji: `FORGE-0.12-film.mp4`. Wszystko w folderze `wyglad-0.12`.

## 1. Tożsamość wizualna

FORGE wygląda jak **precyzyjny przyrząd pomiarowy**. Znakiem rozpoznawczym jest drobna podziałka. Jest na pierścieniach celów, w odliczaniu przerwy, na osi wykresów, na suwaku ruchu ćwiczenia, w ramce skanera i pod modelem 3D.

- Tło, grafit i limonka zostały. Karty mają teraz głębię: są jaśniejsze u góry i mają cienką jasną krawędź.
- Limonka oznacza główną czynność, postęp, stan i osiągnięcie. Zwykłe ikony i przyciski pomocnicze są neutralne.
- Światło pojawia się tylko wtedy, gdy coś się wydarzyło: seria, rekord, cel, zapis.

## 2. System wizualny

Nazwane kolory, odstępy, promienie i style tekstu są w jednym miejscu (`Forge/DesignSystem/Theme.swift`), a wspólne elementy obok.

Karty mają jedną bazę i pięć wariantów: zwykła, główna, osiągnięcie, aktywny trening, ostrzeżenie. Karty statystyczne, postępu i informacyjne z Twojej listy korzystają ze zwykłej i różnią się zawartością. Osobne odmiany robiłyby z tego niepotrzebny bałagan.

## 3. Kolory i typografia

| Rola | Ciemny motyw | Jasny motyw |
|---|---|---|
| Tło | #08090B | #F1F3F0 |
| Karta, góra i dół | #1B1E22, #131518 | #FFFFFF |
| Powierzchnia na karcie | #24282D | #E8EBE6 |
| Tekst główny, pomocniczy | #F4F6F1, #9BA2AA | #15170F, #565C52 |
| Akcent | #C6F135 | #B4DE2A, w tekście #4B6600 |
| Ostrzeżenie, błąd | #FFB547, #FF6B5E | #8A5200, #C2321F |
| Białko, węglowodany, tłuszcz | #C6F135, #4C9BE8, #E0843A | #86AB22, #4C9BE8, #E0843A |

Policzony kontrast w ciemnym motywie: tekst główny na karcie 15,4, pomocniczy 6,5, limonka 12,8, tekst na limonkowym przycisku 12,6, błąd 6,0. W jasnym motywie najniższa zmierzona para tekstu ma 5,6. Zalecane minimum to 4,5. Podpowiedzi w pustych polach są celowo słabsze i tego progu nie spełniają.

Litery systemowe iPhone'a, liczby szerokie i o stałej szerokości, więc nie skaczą. Style bazują na stylach systemowych i rosną razem z ustawieniem wielkości tekstu.

## 4. Zmiany w zakładkach

- **Start:** jedna główna karta treningu z sylwetką i przyciskiem, obok „+” do posiłku. Cardio i cel tygodnia w dwóch kafelkach.
- **Trening:** ten sam układ i przyciski, nowe karty. **W trakcie treningu** otwarte jest tylko bieżące ćwiczenie, a w nim jedna duża seria z przyciskami − i + oraz „Zalicz serię”. Zrobione serie zwijają się do jednej linii, inne ćwiczenia otwiera dotknięcie. U góry widać postęp całego treningu.
- **Podsumowanie:** mapa mięśni, cel tygodnia i nowe rekordy są wyżej niż reszta.
- **Ćwiczenie:** jedna scena z przełącznikiem „Ruch” i „Mięśnie”.
- **Postępy:** jeden rząd zakładek, na wykresie poprzedni okres linią przerywaną, kółka przy rekordach.
- **Dieta:** pierścień kalorii z podziałką, zaraz pod nim „Dodaj jedzenie”. „Kopiuj cały dzień” jest pod posiłkami.
- **Skaner:** podziałka na ramce, podpis na dole, latarka u góry.
- **Profil:** te same pozycje, jeden styl ikon, nowy ekran „Efekty świetlne”. Przyciski usuwania w formularzach są teraz czerwone.

Nawigacja, obliczenia, historia, dieta i baza danych są bez zmian. Doszły tylko ustawienia efektów.

## 5. Animacje

- **Seria:** przycisk zmienia się w znacznik, światło przechodzi przez wiersz, ramka karty dorysowuje się o kolejny odcinek, suma kilogramów dolicza się płynnie.
- **Ćwiczenie ukończone:** ramka się zamyka, a następne ćwiczenie otwiera się samo.
- **Przerwa:** znika podziałka, ostatnie sekundy pulsują, a na końcu krótki błysk i wibracja.
- **Rekord, cel tygodnia, cel kalorii:** pierścień się dopełnia, raz pojawiają się iskry.
- **Wykresy:** linia rysuje się od lewej, punkt na końcu zapala się ostatni.
- **Model 3D:** obrót palcem, powiększanie dwoma palcami i podwójnym dotknięciem, odtwarzanie i pauza, ręczne przewijanie ruchu suwakiem, płynne przejście między ruchem a mięśniami.
- **Po treningu:** skan sylwetki.
- **Kafelki** rosną w ekrany, które otwierają.

Przy rozpoczęciu treningu nie ma efektu, tak jak zdecydowałeś wcześniej.

**Ustawienia:** Profil → Aplikacja → Efekty świetlne. Trzy poziomy (wyłączone, delikatne, pełne) z podglądem oraz osobne przełączniki: przejścia, ruch modelu, wibracje, skan mięśni. Włączone w iPhonie „Ogranicz ruch” wyłącza światło i ruch niezależnie od tych ustawień.

## 6. Wspólne komponenty

Karta w pięciu wariantach, przycisk główny i dodatkowy, pierścień z podziałką, prosta podziałka, pasek z odcinkami, zakładki, wykres trendu, formularz w kolorach kart, znacznik serii, ramka światła, iskry, smuga światła. Te same elementy powtarzają się na wszystkich zakładkach.

## 7. Użyte Skills

- `dataviz`: zasady wykresów, kolory serii i kontrola odróżnialności przy zaburzeniach widzenia barw.
- Przewodnik projektowy artefaktów Claude: kierunek wizualny i hierarchia przy makietach.

Na koncie nie ma Skilla do SwiftUI, animacji iOS ani dostępności. Te części zrobiłem bez Skilla i nie udaję, że było inaczej.

## 8. Użyte narzędzia

Swift, SwiftUI, SceneKit, Swift Charts, Xcode na Macach GitHuba, testy XCTest i Swift Testing, symulator iPhone'a, Docker do testów logiki, ffmpeg i Python do zestawień zdjęć. Nie doszła żadna zewnętrzna biblioteka.

## 9. Wyniki testów

Wszystko w symulatorze, na Macach GitHuba.

| Co | Wynik |
|---|---|
| Logika (obliczenia, historia, dieta) | 295 z 295 |
| Testy aplikacji | 151 z 151, w tym 3 nowe dla wyglądu |
| Testy ekranów, pełny przebieg | 26 z 27 |
| Ostatni test, powtórka | przeszedł |
| Budowa wersji na iPhone'a | udana, 3 pliki |

- Pełny przebieg był na wersji sprzed trzech małych poprawek: kolor przycisków usuwania, nagłówek treningu i przycisk „Zakończ”. Po nich powtórzyłem testy aplikacji i testy ekranów, których dotyczą, a nie całość.
- Na ostatecznej wersji przeszły testy treningu, efektów, zapisu po ponownym uruchomieniu i bezpieczeństwa danych. Jeden z nich za pierwszym razem nie przeszedł, bo symulator stanął na kilka sekund i zgubił dotknięcie. W powtórce bez zmian w kodzie przeszedł.
- „Ogranicz ruch”: pięć testów ekranów z włączonym ustawieniem. Przeszły wszystkie poza jednym, który trafił na błąd opisany w punkcie 10.
- Nie uruchamiałem testu prawdziwego Skrótu do Apple Zdrowia, bo zależy od arkusza udostępniania Apple i w symulatorze jest niestabilny.
- Zrzuty wszystkich zakładek i ekranów szczegółowych obejrzałem i na ich podstawie poprawiłem wygląd. Film pokazuje prawdziwą aplikację.

## 10. Wydajność i błędy znalezione po drodze

- **Zawieszenie treningu.** Przy dwóch otwartych ćwiczeniach i chowaniu klawiatury ekran potrafił przestać odpowiadać. Błąd powstał w nowym układzie i nie ma go w 0.11. Naprawiony, a test, który go wykrył, przechodzi.
- **Zwinięte ćwiczenie nie otwierało się** po dotknięciu. Naprawione i objęte testem.
- **Suwak ruchu** odświeżał się przy każdej klatce i zapychał aplikację w symulatorze. Teraz odświeża się rzadziej, a animacja modelu jest taka sama.
- **Po zamianie ćwiczenia** nowe zostawało zwinięte. Naprawione.
- **Przycisk „Zakończ”** raz na wolnym Macu nie pokazał pytania o zakończenie. Przyczyny nie ustaliłem. Dodałem zabezpieczenie, dzięki któremu drugie dotknięcie pyta od nowa.
- Płynności w klatkach na sekundę, zużycia baterii i nagrzewania **nie zmierzyłem**. Symulator na wolnym Macu tego nie pokaże.

## 11. Do sprawdzenia na iPhonie 12

1. Czy trening jest płynny przy zaliczaniu serii i przewijaniu.
2. Model ćwiczenia: obrót, powiększanie, suwak. Czy telefon się nie grzeje.
3. Czy światło i wibracje na koniec przerwy pasują Ci na siłowni. Jeśli jest ich za dużo, wybierz „Delikatne”.
4. Skaner z prawdziwym aparatem i latarką.
5. Czytelność w jasnym pomieszczeniu i w jasnym motywie.
6. VoiceOver, jeśli go używasz. Etykiety są, ale nikt nie przeszedł z nim całej aplikacji.

## 12. Czego nie ukończono

- Pomiaru wydajności i próby na fizycznym telefonie.
- Pełnego przejścia z VoiceOver. Duży tekst sprawdziłem na Starcie, w Treningu i w trakcie treningu, nie na każdym ekranie.
- Małe rozmiary tekstu nie wszędzie mają nazwany styl FORGE. Część ekranów nadal używa bezpośrednio stylów systemowych, wygląda to spójnie.
- Aplikacja na zegarek i widżet nie były odświeżane.
