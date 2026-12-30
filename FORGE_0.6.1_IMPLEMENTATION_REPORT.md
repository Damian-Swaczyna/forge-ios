# FORGE 0.6.1: bezpieczeństwo danych i analiza siły

## 1. Stan początkowy (etap 0, 2026-12-30)

- Gałąź `claude/project-thread-fe0j4d`, commit `b6c43b5`, bez niezatwierdzonych zmian. Na tej samej gałęzi powstaje 0.6.1.
- Wersja 0.6.0, build 8. Wszystkie zmiany 0.6.0 są w repozytorium.
- Testy `ForgeCore` na Linuksie: 138 z 138 przechodzi.
- Kompilacja iOS i watchOS wersji 0.6.0: jeszcze bez wyniku. Jedyny błąd z pierwszej próby (`NutritionProgress.swift`) jest poprawiony w `c9fbe44`, ale GitHub nie przydzielił potem Maca.

Problemy z audytu sprawdzone w kodzie:

| Problem | Stan w `b6c43b5` |
|---|---|
| Kopia tylko ręczna, przypomnienie dopiero po 30 dniach i tylko na Starcie | nadal jest |
| Brak Face ID i zasłony w przełączniku aplikacji | nadal jest |
| Brak cofania usuniętej serii i wpisu posiłku | nadal jest |
| Nieodhaczone serie znikają przy końcu treningu | nadal jest |
| Postęp liczony tylko z serii do 12 powtórzeń | nadal jest |
| Skok ciężaru zgadywany, bez ustawienia dla maszyny | nadal jest |
| „Zmiana siły" mieszała różne maszyny | poprawione w `b6c43b5` |
