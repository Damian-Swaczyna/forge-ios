# FORGE 0.13: ruch, biomechanika i sprzęt 3D w 115 ćwiczeniach

Stan: wersja 0.13.0 (19), 2 stycznia 2027. Sprawdzone pomiarami i w symulatorze iPhone'a. Na prawdziwym iPhonie jeszcze nie.

## W skrócie

- Wszystkie 115 ćwiczeń ma nowy ruch i nowy sprzęt. Żadne nie zostało usunięte ani przemianowane.
- Dłonie trzymają uchwyty: największa odległość od uchwytu w całym ruchu to 1,7 mm. Wcześniej było do 11,8 cm.
- Żaden sztywny element nie zmienia długości. Wcześniej rozciągał się w 17 ćwiczeniach.
- 43 ćwiczenia mają działający stos ciężarów, który podnosi się razem z ruchem. Wcześniej nie miało go żadne.
- Ciężar na rysunku bierze się z Twojego treningu.

## 1. Wyniki audytu

Pełny audyt: `FORGE_0.13_EXERCISE_3D_AUDIT.md`. Przed zmianami było 48 ćwiczeń P0 (ruch lub mechanika niemożliwe), 50 P1 i 17 P2. Chest press był wzorem i został przez Ciebie zatwierdzony przed resztą.

## 2. Poprawione ćwiczenia

Wszystkie 115. Tabela na końcu pokazuje dla każdego, co było nie tak, skąd bierze się ciężar i co wyszło w pomiarze po poprawce.

Dwa ćwiczenia miały zły sprzęt i teraz mają właściwy: „Prostowanie rąk nad głową” jest na wyciągu, a „Uginanie nadgarstków” z hantlami.

## 3. Mechanika maszyn

- Maszyna składa się ze sztywnych części. Każda obraca się na swojej osi albo jedzie po prowadnicy. Nic nie jest skalowane.
- Najpierw rusza się maszyna, a dłoń podąża za uchwytem. Wcześniej było odwrotnie i dlatego ramiona się rozciągały.
- Linka biegnie przez bloczki do stosu. Stos podnosi się o tyle, o ile linka się skraca.
- Suwnice, hack przysiad i suwnica Smitha mają wózki na prowadnicach. Rozpiętki na maszynie mają pionową oś obrotu.
- Maszyny są typowe dla danego ćwiczenia, a nie skopiowane z konkretnej marki.

## 4. Szkielet i anatomia

- Palce mają własne stawy, a kciuk jest osobny, więc dłoń zamyka się na uchwycie.
- Skręt przedramienia rozkłada się na więcej odcinków, więc skóra nie wygląda na wyżętą.
- Łokieć, bark i nadgarstek są ustawiane pod dane ćwiczenie. Stopy stoją na podłodze lub na płycie.
- Ruch między pozycjami jest gładką krzywą, a nie odcinkami prostymi.
- Mięśnie świecą mocniej w fazie pracy. To pokaz, a nie pomiar aktywacji.

## 5. Ciężar z treningu

- W czasie treningu model pokazuje serię, którą masz teraz zrobić. Poza treningiem pokazuje ostatni trening, z takim podpisem.
- Stos: szpilka zmienia miejsce, a płyty nad nią jadą razem. Sztanga i maszyny na talerze dostają talerze w prawdziwych rozmiarach, z Twojego zestawu siłowni. Hantle rosną z ciężarem.
- Bez zapisanego ciężaru model nie pokazuje żadnej liczby.
- Pod sceną jest napis, że obciążenie i podświetlenie są poglądowe. Liczba płyt nie mówi, jaka siła działa na uchwyt.
- Dane, historia i progresja są tylko odczytywane. Nic w nich nie zmieniłem.

## 6. Rendering

- Materiały zależne od światła: stal, lakier, guma, tapicerka, skóra mięśni.
- Jedno miękkie światło główne, światło krawędzi, jeden cień i cień przy stopach.
- „Ruch” i „Mięśnie” to jedna scena: postać wstaje od maszyny, sprzęt znika, mięśnie zapalają się po kolei.
- Widok z przodu, z boku i z tyłu, obracanie palcem i dotknięcie mięśnia z opisem jego roli.
- Napis z ciężarem stoi nad figurą, więc sprzęt go nie zasłania.

## 7. Nowe i zmienione pliki 3D

| Plik | Co zawiera | Rozmiar |
|---|---|---|
| `Equipment.bin` (nowy) | części maszyn, sztangi, ławki, wyciągi | 10,7 MB |
| `Motions.bin` (zmieniony) | ruch 115 ćwiczeń z ruchem części i stosu | 1,1 MB |
| `Anatomy3D.bin` (zmieniony) | figura z nowymi dłońmi | 0,8 MB |

Modele powstają z kodu w `tools/anatomy`. Nie użyłem cudzych modeli ani zewnętrznych bibliotek. W aplikacji rysuje je `EquipmentRig.swift`, a reguły ciężaru są osobno w `LoadDisplay.swift`.

## 8. Sprawdzenie zakresu ruchu

Każde ćwiczenie zmierzyłem w 9 pozycjach od początku do końca, w tym przy 0, 25, 50, 75 i 100%.

| Pomiar | Przed | Po |
|---|---|---|
| Największa odległość dłoni od uchwytu | 11,8 cm | 1,7 mm |
| Ćwiczenia ze sprzętem zmieniającym długość | 17 | 0 |
| Ćwiczenia z nadgarstkiem zgiętym ponad 35° | 31 | 6 |
| Największy skok ruchu między pozycjami | 47° | 35° |
| Ćwiczenia ze stosem, który się podnosi | 0 | 43 |

- Sześć zgiętych nadgarstków: w pompkach dłoń leży na podłodze (83°), a w pozostałych pięciu jest to 36–43°.
- Ciało dotyka sprzętu tam, gdzie powinno: miękkie wałki i poduszki, sztanga przy podudziu w martwym ciągu, opaska na kostce. Jedna drobna niedokładność została w wejściach na skrzynię: stopa wchodzi w nią na 8 mm.

To sprawdza geometrię. Nie sprawdza nacisku na stawy ani prawdziwej pracy mięśni i nie zastępuje oceny trenera.

## 9. Testy

Wszystko w symulatorze iPhone'a 17 Pro.

| Co | Wynik |
|---|---|
| Logika ruchu, maszyn, stosu i talerzy (testy obliczeń) | przeszły |
| Testy aplikacji, w tym wczytanie i narysowanie wszystkich 115 ćwiczeń | 152 z 152 |
| Test ekranu z siedmioma kluczowymi ćwiczeniami | przeszedł |
| Test ekranu: stos dla 20, 50 i 80 kg, obracanie, przejście Ruch → Mięśnie | przeszedł |

- Każde ćwiczenie obejrzałem na obrazach z aplikacji w trzech pozycjach: początek, połowa i koniec. Są w folderze `po-zmianach`.
- Pozycje 25% i 75% sprawdziłem pomiarem. Chest press obejrzałem w aplikacji we wszystkich pięciu pozycjach.
- Nagranie siedmiu ćwiczeń (`kluczowe-cwiczenia.mp4`) pochodzi z działającej aplikacji.


## 10. Wydajność

- Model i siatki są wczytywane raz i używane ponownie. Powtarzalne części maszyn mają wspólną geometrię.
- Scena zatrzymuje się, gdy schodzi z ekranu, gdy ruch jest wstrzymany i gdy aplikacja jest w tle.
- Przygotowanie sceny nie blokuje ekranu. Do czasu gotowości widać mały znak wczytywania.
- **W symulatorze pierwsze ćwiczenie po starcie aplikacji pojawiało się po około 7 sekundach**, a kolejne od razu lub po 1–3 sekundach. Symulator liczy grafikę inaczej niż telefon, więc to nic nie mówi o iPhonie. Trzeba to sprawdzić u Ciebie.
- Płynności, baterii i nagrzewania na iPhonie 12 **nie zmierzyłem**.


## 11. Co wymaga dalszej pracy

- **Kettlebell, orbitrek, ergometry i schody** nie pokazują ciężaru z treningu. Kettlebell ma jeden rozmiar.
- **Wejścia na skrzynię:** stopa 8 mm w skrzyni.
- **Wiosłowanie półsztangą, kółko do brzucha i schody:** nadgarstek 41–43°. Wygląda dopuszczalnie, ale może być prostszy.
- **Mięśnie nie napinają się kształtem.** Zmienia się tylko ich podświetlenie.
- **Maszyny w Twojej siłowni** mogą mieć inne uchwyty i osie.
- **Cardio bez animacji** (bieżnia, rowery, bieg, skakanka, marsz, pływanie) nadal jej nie ma. Nie było go w tym zleceniu.

## 12. Do sprawdzenia na iPhonie 12

1. Czy ruch jest płynny w pierwszych 10 sekundach i po kilku minutach.
2. Czy telefon się nie nagrzewa przy długim oglądaniu modelu.
3. Jak długo otwiera się pierwsze ćwiczenie po włączeniu aplikacji.
4. Czy obracanie palcem i dotykanie mięśni działa pewnie.
5. Czy maszyny, których używasz, wyglądają znajomo. Jeśli któraś się różni, wyślij zdjęcie.

## Tabela 115 ćwiczeń

„Stos” to droga stosu w całym ruchu. „Łokieć” to najmniejszy i największy kąt, a 180° oznacza prostą rękę.

| Ćwiczenie | Był priorytet | Co było nie tak | Ciężar z treningu | Stos | Dłoń od uchwytu | Nadgarstek | Łokieć | Uwagi |
|---|---|---|---|---|---|---|---|---|
| Wyciskanie na maszynie | P0 | nadgarstek zgięty o 42°; łokcie na wysokości barków i za oparciem; pręt zmienia długość 67→89 cm; brak ramy, stosu i linki; ramię biegnie przy twarzy | stos | 20 cm | 0,0 mm | 12° | 52–166° | w normie |
| Wyciskanie sztangi leżąc | P1 | dłoń odstaje od chwytu o 3 cm; brak stojaka | talerze | – | 0,0 mm | 23° | 43–153° | w normie |
| Wyciskanie sztangi na skosie | P0 | dłoń odstaje od chwytu o 12 cm; brak stojaka | talerze | – | 0,0 mm | 27° | 43–133° | w normie |
| Wyciskanie hantli leżąc | P2 | ogólna jakość | hantle | – | 0,0 mm | 7° | 49–143° | w normie |
| Wyciskanie hantli na skosie | P0 | dłoń odstaje od chwytu o 10 cm | hantle | – | 0,0 mm | 7° | 49–125° | w normie |
| Rozpiętki na maszynie | P0 | pręt zmienia długość 71→85 cm; brak kolumny obrotu: w prawdziwej maszynie ramiona kręcą się wokół pionowej osi | stos | 22 cm | 0,0 mm | 5° | 141–142° | w normie |
| Rozpiętki na wyciągu | P1 | linka wychodzi z pustego miejsca | stos | 30 cm | 0,0 mm | 9° | 100–110° | w normie |
| Pompki | P0 | stopa 7 cm pod podłogą | bez ciężaru | – | 0,0 mm | 83° | 57–139° | dłoń oparta o podłogę, nadgarstek zgięty jak w prawdziwej pompce |
| Dipy na poręczach | P1 | nadgarstek zgięty o 38° | bez ciężaru | – | 0,0 mm | 31° | 57–124° | w normie |
| Dipy ze wspomaganiem | P1 | nadgarstek zgięty o 44°; platforma bez prowadzenia i stosu | stos | 21 cm | 0,0 mm | 34° | 58–124° | w normie |
| Wyciskanie na maszynie na skosie | P0 | dłoń odstaje od chwytu o 10 cm; nadgarstek zgięty o 37°; pręt zmienia długość 64→71 cm; głowa wchodzi w sprzęt na 2 cm; tułów wchodzi w sprzęt na 2 cm; brak ramy i stosu; ramię przy twarzy | stos | 16 cm | 0,0 mm | 27° | 33–127° | w normie |
| Wyciskanie na maszynie w dół | P0 | nadgarstek zgięty o 45°; pręt zmienia długość 64→95 cm; brak ramy i stosu; ramię nad klatką | stos | 17 cm | 0,0 mm | 23° | 47–134° | w normie |
| Wyciskanie sztangi głową w dół | P1 | dłoń odstaje od chwytu o 3 cm; stopy bez zaczepu; tułów wchodzi w sprzęt na 3 cm; udo wchodzi w sprzęt na 2 cm; brak stojaka i wałków na nogi | talerze | – | 0,0 mm | 25° | 48–151° | w normie |
| Wyciskanie leżąc na suwnicy Smitha | P0 | dłoń odstaje od chwytu o 3 cm; gryf bez wózków na prowadnicach | talerze | – | 0,0 mm | 23° | 41–151° | w normie |
| Rozpiętki z hantlami | P1 | dłoń odstaje od chwytu o 2 cm | hantle | – | 0,0 mm | 5° | 130–149° | w normie |
| Przenoszenie hantla za głowę | P1 | dłoń odstaje od chwytu o 2 cm; nadgarstek zgięty o 46°; przedramię wchodzi w sprzęt na 3 cm | hantle | – | 0,0 mm | 24° | 101–142° | w normie |
| Rozpiętki na wyciągu od dołu | P0 | dłoń odstaje od chwytu o 10 cm; nadgarstek zgięty o 60°; linka wychodzi z pustego miejsca | stos | 34 cm | 0,0 mm | 9° | 78–144° | w normie |
| Ściąganie drążka do klatki | P0 | dłoń odstaje od chwytu o 6 cm; linka wychodzi z pustego miejsca | stos | 40 cm | 0,0 mm | 27° | 75–124° | w normie |
| Ściąganie wąskim uchwytem | P0 | dłoń odstaje od chwytu o 3 cm; przedramię wykręcone poza zakres (136°); linka wychodzi z pustego miejsca | stos | 39 cm | 0,0 mm | 28° | 92–129° | w normie |
| Ściąganie na maszynie, ręce niezależnie | P0 | dłoń odstaje od chwytu o 1 cm; pręt zmienia długość 50→81 cm; brak talerzy i niezależnych ramion | talerze | – | 0,0 mm | 33° | 55–124° | w normie |
| Wiosłowanie siedząc na wyciągu | P0 | pręt zmienia długość 11→12 cm | stos | 25 cm | 0,0 mm | 24° | 59–149° | w normie |
| Wiosłowanie jednorącz na wyciągu | P1 | ogólna jakość | stos | 27 cm | 0,0 mm | 7° | 49–142° | w normie |
| Ściąganie prostymi rękami | P1 | ogólna jakość | stos | 36 cm | 0,0 mm | 29° | 71–145° | w normie |
| Wiosłowanie sztangą | P2 | ogólna jakość | talerze | – | 0,0 mm | 12° | 61–153° | w normie |
| Wiosłowanie hantlem | P1 | nadgarstek zgięty o 44°; tułów skręcony względem ławki; udo wchodzi w sprzęt na 3 cm; podudzie wchodzi w sprzęt na 3 cm | hantle | – | 0,0 mm | 7° | 58–113° | w normie |
| Podciąganie nachwytem | P1 | dłoń odstaje od chwytu o 3 cm | bez ciężaru | – | 0,0 mm | 26° | 56–152° | w normie |
| Podciąganie ze wspomaganiem | P1 | dłoń odstaje od chwytu o 3 cm; platforma bez prowadzenia i stosu | stos | 29 cm | 0,0 mm | 27° | 56–152° | w normie |
| Podciąganie podchwytem | P1 | dłoń odstaje od chwytu o 2 cm | bez ciężaru | – | 0,0 mm | 12° | 51–141° | w normie |
| Face pull | P0 | pręt zmienia długość 14→28 cm; lina rozciąga się z ruchem | stos | 22 cm | 0,0 mm | 31° | 50–142° | w normie |
| Wyprosty tułowia | P0 | tułów wchodzi w sprzęt na 4 cm; udo wchodzi w sprzęt na 4 cm | bez ciężaru | – | 0,0 mm | 7° | 47–58° | w normie |
| Martwy ciąg | P0 | dłoń odstaje od chwytu o 8 cm | talerze | – | 0,0 mm | 5° | 145–145° | sztanga dotyka podudzia, jak w prawdziwym boju |
| Wiosłowanie na maszynie | P0 | dłoń odstaje od chwytu o 8 cm; pręt zmienia długość 55→82 cm; ramię zwisa z belki nad głową, brak stosu | stos | 20 cm | 0,0 mm | 25° | 38–130° | w normie |
| Pullover na maszynie | P0 | pręt zmienia długość 66→74 cm; brak koła i stosu | stos | 31 cm | 0,0 mm | 14° | 95–119° | w normie |
| Wiosłowanie półsztangą | P0 | nadgarstek zgięty o 52°; pręt zmienia długość 192→194 cm | talerze | – | 0,0 mm | 41° | 53–141° | nadgarstek 41° |
| Wiosłowanie hantlami na ławce skośnej | P0 | stopa 6 cm pod podłogą; udo wchodzi w sprzęt na 3 cm | hantle | – | 0,0 mm | 7° | 59–126° | w normie |
| Prostowanie grzbietu na maszynie | P1 | nadgarstek zgięty o 47°; wałek za plecami w powietrzu | stos | 25 cm | 0,0 mm | 34° | 128–160° | w normie |
| Wyciskanie sztangi nad głowę | P2 | ogólna jakość | talerze | – | 0,0 mm | 30° | 35–115° | w normie |
| Wyciskanie na barki na maszynie | P0 | pręt zmienia długość 36→55 cm; oś ramion wypada za głową na wysokości oczu, brak stosu | stos | 20 cm | 0,0 mm | 30° | 30–106° | w normie |
| Wyciskanie hantli nad głowę | P1 | nadgarstek zgięty o 38° | hantle | – | 0,0 mm | 9° | 43–113° | w normie |
| Wznosy bokiem | P2 | ogólna jakość | hantle | – | 0,0 mm | 7° | 128–156° | w normie |
| Wznosy bokiem na wyciągu | P1 | wolna ręka w powietrzu | stos | 41 cm | 0,0 mm | 7° | 105–148° | w normie |
| Odwrotne rozpiętki | P2 | ogólna jakość | hantle | – | 0,0 mm | 7° | 114–127° | w normie |
| Odwrotne rozpiętki na maszynie | P0 | pręt zmienia długość 51→90 cm; ta sama wada co w rozpiętkach: brak pionowej osi obrotu | stos | 32 cm | 0,0 mm | 0° | 141–142° | w normie |
| Szrugsy | P2 | ogólna jakość | hantle | – | 0,0 mm | 24° | 136–154° | w normie |
| Wyciskanie nad głowę na suwnicy Smitha | P1 | gryf bez wózków na prowadnicach | talerze | – | 0,0 mm | 23° | 45–120° | w normie |
| Wyciskanie Arnolda | P2 | ogólna jakość | hantle | – | 0,0 mm | 9° | 68–117° | w normie |
| Wznosy przodem | P0 | dłoń odstaje od chwytu o 11 cm | hantle | – | 0,0 mm | 5° | 148–159° | w normie |
| Wznosy bokiem na maszynie | P0 | opór na dłoniach; pręt zmienia długość 64→70 cm; w prawdziwej maszynie poduszki leżą na przedramionach | stos | 25 cm | 0,0 mm | 3° | 74–74° | w normie |
| Odwrotne rozpiętki na wyciągu | P1 | dłoń odstaje od chwytu o 3 cm; linki wychodzą z pustego miejsca | stos | 35 cm | 0,0 mm | 7° | 124–136° | w normie |
| Szrugsy ze sztangą | P2 | ogólna jakość | talerze | – | 0,0 mm | 5° | 138–157° | w normie |
| Podciąganie sztangi wzdłuż tułowia | P0 | nadgarstek zgięty o 78°; skok ruchu 47° między klatkami | talerze | – | 0,0 mm | 36° | 52–153° | w normie |
| Rotacja zewnętrzna na wyciągu | P1 | wolna ręka w powietrzu | stos | 24 cm | 0,0 mm | 9° | 86–105° | w normie |
| Uginanie ze sztangą | P2 | ogólna jakość | talerze | – | 0,0 mm | 4° | 59–158° | w normie |
| Uginanie z hantlami | P1 | udo wchodzi w sprzęt na 3 cm | hantle | – | 0,0 mm | 7° | 58–159° | w normie |
| Uginanie młotkowe | P1 | nadgarstek zgięty o 36° | hantle | – | 0,0 mm | 7° | 52–153° | w normie |
| Uginanie na wyciągu | P1 | ogólna jakość | stos | 21 cm | 0,0 mm | 3° | 59–160° | w normie |
| Uginanie nachwytem | P1 | przedramię na końcu zakresu skrętu | talerze | – | 0,0 mm | 5° | 49–149° | w normie |
| Uginanie młotkowe z liną | P0 | pręt zmienia długość 15→18 cm; lina nie ma końcówek w dłoniach | stos | 21 cm | 0,0 mm | 19° | 51–148° | w normie |
| Uginanie na maszynie | P1 | drążek wisi w powietrzu, bez ramienia | stos | 41 cm | 0,0 mm | 10° | 46–168° | w normie |
| Prostowanie rąk na maszynie | P1 | dłoń odstaje od chwytu o 2 cm; przedramię na końcu zakresu skrętu; drążek wisi w powietrzu, bez ramienia | stos | 36 cm | 0,0 mm | 8° | 48–155° | w normie |
| Uginanie na modlitewniku | P2 | ogólna jakość | talerze | – | 0,0 mm | 9° | 48–168° | w normie |
| Prostowanie rąk na wyciągu | P1 | przedramię na końcu zakresu skrętu | stos | 18 cm | 0,0 mm | 4° | 62–134° | w normie |
| Wyciskanie na triceps na maszynie | P0 | nadgarstek zgięty o 75°; bark za bardzo z tyłu na starcie; pręt zmienia długość 37→49 cm; uchwyt zawieszony na pręcie za plecami | stos | 17 cm | 0,0 mm | 9° | 91–127° | w normie |
| Prostowanie rąk nad głową | P1 | przedramię na końcu zakresu skrętu; zły sprzęt: ćwiczenie jest na wyciągu, a rysowany jest hantel | stos | 30 cm | 0,0 mm | 21° | 37–150° | w normie |
| Wyciskanie francuskie | P1 | przedramię na końcu zakresu skrętu; nadgarstek zgięty o 37°; skok ruchu 36° między klatkami | talerze | – | 0,8 mm | 1° | 61–170° | w normie |
| Uginanie nadgarstków | P1 | nadgarstek zgięty o 42°; zły sprzęt: ćwiczenie jest z hantlami, a rysowana jest sztanga | hantle | – | 0,0 mm | 35° | 88–132° | w normie |
| Uginanie z hantlami na skosie | P2 | ogólna jakość | hantle | – | 0,0 mm | 7° | 60–126° | w normie |
| Uginanie w podporze o udo | P1 | przedramię wykręcone poza zakres (50°); nadgarstek zgięty o 52°; dłoń wolnej ręki w powietrzu | hantle | – | 0,0 mm | 9° | 43–126° | w normie |
| Prostowanie rąk z hantlem nad głową | P1 | przedramię na końcu zakresu skrętu | hantle | – | 0,0 mm | 24° | 51–113° | przedramię blisko końca skrętu |
| Prostowanie rąk w opadzie | P0 | dłoń odstaje od chwytu o 5 cm; przedramię na końcu zakresu skrętu; nadgarstek zgięty o 37°; ręce cofnięte ponad plecy; tułów wchodzi w sprzęt na 3 cm; udo wchodzi w sprzęt na 3 cm | hantle | – | 0,0 mm | 9° | 77–135° | w normie |
| Wyciskanie wąskim chwytem | P2 | brak stojaka | talerze | – | 0,0 mm | 16° | 35–145° | w normie |
| Pompki tyłem na ławce | P2 | ogólna jakość | bez ciężaru | – | 0,0 mm | 3° | 76–133° | w normie |
| Przysiad ze sztangą | P2 | ogólna jakość | talerze | – | 0,0 mm | 30° | 57–60° | w normie |
| Przysiad ze sztangą z przodu | P1 | nadgarstek zgięty o 40° | talerze | – | 0,0 mm | 13° | 66–68° | sztanga leży na barkach |
| Przysiad na suwnicy Smitha | P1 | gryf bez wózków na prowadnicach | talerze | – | 0,0 mm | 31° | 59–61° | w normie |
| Przysiad goblet | P1 | nadgarstek zgięty o 41° | hantle | – | 0,0 mm | 33° | 59–61° | w normie |
| Wypychanie nogami na suwnicy | P0 | dłoń odstaje od chwytu o 4 cm; nadgarstek zgięty o 51°; głowa wchodzi w sprzęt na 3 cm; tułów wchodzi w sprzęt na 3 cm; ramię wchodzi w sprzęt na 2 cm; stopa wchodzi w sprzęt na 2 cm; brak wózka, talerzy i blokad | talerze | – | 0,0 mm | 32° | 106–106° | w normie |
| Wspięcia na palce na suwnicy | P0 | dłoń odstaje od chwytu o 4 cm; nadgarstek zgięty o 51°; ruch stopy prawie niewidoczny; głowa wchodzi w sprzęt na 3 cm; tułów wchodzi w sprzęt na 3 cm; ramię wchodzi w sprzęt na 2 cm; stopa wchodzi w sprzęt na 2 cm; brak wózka i talerzy | talerze | – | 0,0 mm | 32° | 106–106° | w normie |
| Hack przysiad | P0 | przedramię wykręcone poza zakres (117°); nadgarstek zgięty o 39°; dłonie w powietrzu, nie na uchwytach; stopa wchodzi w sprzęt na 2 cm; ramię wchodzi w sprzęt na 2 cm; przedramię wchodzi w sprzęt na 2 cm; wózek bez rolek, brak talerzy | talerze | – | 0,0 mm | 35° | 43–43° | w normie |
| Wypychanie nogami siedząc | P1 | nadgarstek zgięty o 39°; stopa wchodzi w sprzęt na 2 cm; płyta bez prowadnic, brak stosu | stos | 28 cm | 0,0 mm | 37° | 152–152° | w normie |
| Prostowanie nóg na maszynie | P1 | dłoń odstaje od chwytu o 2 cm; wałek wisi w powietrzu, bez ramienia | stos | 34 cm | 0,0 mm | 31° | 152–152° | w normie |
| Uginanie nóg na maszynie | P1 | dłoń odstaje od chwytu o 2 cm; wałek wisi w powietrzu, bez ramienia | stos | 38 cm | 0,0 mm | 31° | 152–152° | w normie |
| Uginanie nóg leżąc | P1 | nadgarstek zgięty o 37°; tułów wchodzi w sprzęt na 3 cm; udo wchodzi w sprzęt na 2 cm; wałek wisi w powietrzu, bez ramienia | stos | 39 cm | 0,0 mm | 32° | 58–58° | w normie |
| Rumuński martwy ciąg | P0 | dłoń odstaje od chwytu o 5 cm | talerze | – | 0,0 mm | 4° | 145–145° | w normie |
| Rumuński martwy ciąg z hantlami | P0 | dłoń odstaje od chwytu o 4 cm | hantle | – | 0,0 mm | 1° | 145–145° | w normie |
| Martwy ciąg sumo | P0 | dłoń odstaje od chwytu o 3 cm | talerze | – | 0,0 mm | 4° | 152–152° | w normie |
| Hip thrust | P1 | tułów wchodzi w sprzęt na 3 cm | talerze | – | 0,0 mm | 6° | 127–128° | miękka osłona gryfu ugina się na biodrach |
| Hip thrust na maszynie | P0 | tułów wchodzi w sprzęt na 4 cm; udo wchodzi w sprzęt na 5 cm; wałek na biodrach bez ramienia | talerze | – | 0,0 mm | 10° | 123–124° | miękki wałek ugina się na biodrach |
| Wykroki | P0 | stopa 6 cm pod podłogą | hantle | – | 0,0 mm | 7° | 145–145° | w normie |
| Przysiad bułgarski | P1 | stopa wchodzi w sprzęt na 2 cm | hantle | – | 0,0 mm | 7° | 145–145° | w normie |
| Wejścia na skrzynię | P0 | stopa przechodzi przez skrzynię; stopa wchodzi w sprzęt na 15 cm; podudzie wchodzi w sprzęt na 8 cm | hantle | – | 0,0 mm | 7° | 145–146° | cała stopa stoi na skrzyni |
| Swing z kettlebell | P0 | dłoń odstaje od chwytu o 3 cm; nadgarstek zgięty o 72°; łokcie zginają się w połowie ruchu; udo wchodzi w sprzęt na 2 cm; kettlebell to puszka na patyku | bez ciężaru | – | 1,7 mm | 18° | 170–170° | w normie |
| Przywodzenie nóg na maszynie | P1 | dłoń odstaje od chwytu o 2 cm; udo wchodzi w sprzęt na 2 cm; poduszki bez ramion i osi | stos | 19 cm | 0,0 mm | 22° | 166–166° | w normie |
| Odwodzenie nóg na maszynie | P1 | dłoń odstaje od chwytu o 2 cm; podudzie wchodzi w sprzęt na 2 cm; udo wchodzi w sprzęt na 2 cm; poduszki bez ramion i osi | stos | 18 cm | 0,0 mm | 22° | 166–166° | w normie |
| Wypychanie nogi w tył na maszynie | P1 | płyta pod stopą w powietrzu | stos | 26 cm | 0,0 mm | 28° | 50–50° | w normie |
| Odwodzenie nogi w tył na wyciągu | P0 | podudzie wchodzi w sprzęt na 4 cm; stopa wchodzi w sprzęt na 3 cm | stos | 36 cm | 0,0 mm | 13° | 95–95° | opaska obejmuje kostkę |
| Wspięcia na palce stojąc | P1 | dłonie nad barkami bez uchwytów; tułów wchodzi w sprzęt na 2 cm; stopa wchodzi w sprzęt na 4 cm; poduszki barkowe w powietrzu | stos | 6 cm | 0,0 mm | 15° | 30–30° | w normie |
| Wspięcia na palce siedząc | P0 | stopa wchodzi w sprzęt na 4 cm; wałek na udach bez ramienia | talerze | – | 0,0 mm | 22° | 129–132° | miękka poduszka ugina się na udach |
| Unoszenie palców stóp | P2 | ogólna jakość | bez ciężaru | – | 0,0 mm | 19° | 151–151° | w normie |
| Brzuszki | P2 | ogólna jakość | bez ciężaru | – | 0,0 mm | 4° | 34–34° | w normie |
| Brzuszki na wyciągu | P0 | nadgarstek zgięty o 44°; stopa 11 cm pod podłogą; głowa wchodzi w sprzęt na 4 cm | stos | 25 cm | 0,0 mm | 35° | 24–25° | w normie |
| Unoszenie nóg w zwisie | P0 | dłoń odstaje od chwytu o 3 cm | bez ciężaru | – | 0,0 mm | 8° | 139–161° | w normie |
| Russian twist | P0 | dłoń odstaje od chwytu o 5 cm; ruch rąk bez skrętu miednicy; udo wchodzi w sprzęt na 2 cm | bez ciężaru | – | 0,0 mm | 13° | 98–118° | w normie |
| Deska | P0 | stopa 7 cm pod podłogą | bez ciężaru | – | 0,0 mm | 24° | 87–90° | w normie |
| Deska bokiem | P1 | stopa 4 cm pod podłogą | bez ciężaru | – | 0,0 mm | 12° | 87–100° | w normie |
| Brzuszki na maszynie | P0 | przedramię wykręcone poza zakres (45°); nadgarstek zgięty o 63°; dłonie przy głowie, nie na uchwytach; pręt zmienia długość 39→80 cm; brak poduszek i stosu | stos | 24 cm | 0,0 mm | 23° | 45–57° | w normie |
| Unoszenie nóg w podporze | P2 | dłonie otwarte, bez uchwytów | bez ciężaru | – | 0,0 mm | 5° | 94–102° | w normie |
| Unoszenie nóg leżąc | P1 | stopa 4 cm pod podłogą | bez ciężaru | – | 0,0 mm | 31° | 102–102° | w normie |
| Kółko do brzucha | P0 | stopa 11 cm pod podłogą | bez ciężaru | – | 0,0 mm | 43° | 97–151° | nadgarstek 43° |
| Skręty tułowia na maszynie | P1 | drążek bez osi obrotu | stos | 30 cm | 0,0 mm | 34° | 60–60° | w normie |
| Skręty tułowia na wyciągu | P0 | dłoń odstaje od chwytu o 11 cm; nadgarstek zgięty o 56°; łokcie bardzo blisko tułowia | stos | 37 cm | 0,0 mm | 26° | 105–150° | w normie |
| Orbitrek | P0 | pręt zmienia długość 100→102 cm; drążki zmieniają długość, brak korby i koła | bez ciężaru | – | 0,0 mm | 33° | 88–137° | w normie |
| Ergometr wioślarski | P1 | przedramię na końcu zakresu skrętu; stopa wchodzi w sprzęt na 2 cm; siodełko bez prowadzenia | bez ciężaru | – | 0,0 mm | 28° | 93–103° | w normie |
| Schody | P1 | nadgarstek zgięty o 57°; stopnie wiszą w powietrzu | bez ciężaru | – | 0,0 mm | 41° | 102–102° | nadgarstek 41°, dłonie tylko oparte o poręcze |
| Ergometr narciarski | P1 | ogólna jakość | bez ciężaru | – | 0,0 mm | 19° | 103–115° | w normie |
