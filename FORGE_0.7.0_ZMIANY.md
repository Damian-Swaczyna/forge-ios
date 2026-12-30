# FORGE 0.7.0: efekty świetlne

Wersja 0.7.0, kompilacja 10. Baza danych bez zmian (wersja 5). Kolory, karty i układ bez zmian. **NIEZWERYFIKOWANE** na prawdziwym iPhonie.

- **Seria:** iskry i światło w wierszu, a każda odhaczona seria dorysowuje świetlną ramkę karty. Ostatnia ją zamyka.
- **Przerwa:** ostatnie 5 sekund ładuje ramkę wokół licznika, na zero karta rozbłyska.
- **Mapa po treningu:** światło schodzi po ciele i zapala trenowane mięśnie. Tylko w podsumowaniu, nie w historii.
- **Nowe rekordy:** cyfry przewijają się od starego wyniku do nowego, gdy karta pojawi się na ekranie.
- **Cel tygodnia:** po treningu, który domyka cel, gdy wrócisz na Start.
- **Wykresy liniowe:** światło rysuje linię przy pierwszym pokazaniu.
- **Dieta:** paski i liczby dochodzą do nowych wartości, a osiągnięty cel białka strzela iskrami.
- **Wyłącznik:** Profil → Aplikacja → Efekty świetlne. „Ogranicz ruch" w iPhonie też je wyłącza. Wtedy aplikacja działa jak w 0.6.1.

Start treningu został bez efektu, na życzenie. Efekty nie przyjmują dotyku i nie zmieniają danych. Kod: `Forge/DesignSystem/LightEffects.swift`, obliczenia: `LightMath.swift` w ForgeCore.
