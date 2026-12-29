# Plan wdrożenia: Apple Trening, agent, stabilizacja

Baza: 0.4.2, commit 3fd0bb8. Gałąź: `claude/project-thread-fe0j4d`. Wersja docelowa: 0.5.0 (kompilacja 7).
Zasady: jedna aplikacja, jedna baza, bez zewnętrznych bibliotek, bez płatnego AI, dotychczasowy wygląd.

| Etap | Zakres | Sprawdzenie |
|---|---|---|
| 0 | Stan kodu, gałąź, plan | testy rdzenia przed zmianami: 72/72 |
| 1 | B1–B17, schemat V4 (mięśnie zapisane w treningu), kopia przed migracją, ekran ratunkowy | testy rdzenia i testy aplikacji w symulatorze |
| 2 | Apple Trening: części nagrania, ręczne łączenie, moduł na ekranie treningu, ostrzeżenie na zegarku | testy dopasowania; żywe dane tylko na urządzeniu |
| 3 | `Insight`, `Evidence`, pochodzenie danych, filtr prywatności; przeniesienie `Coach` | testy zachowania sprzed zmiany |
| 4 | Moduły Trening, Dieta, Ciało, Regeneracja, koordynator | testy jednostkowe każdego modułu |
| 5 | Siedem pytań, pytanie własne, preferencje, historia decyzji | testy odpowiedzi i limitów |
| 6 | Siłownia, mapa mięśni, dieta, raport tygodnia i miesiąca | testy UI |
| 7 | Pełne kompilacje, testy, `FORGE_IMPLEMENTATION_REPORT.md` | CI |

Kolejność w etapie: najpierw reguła i test w `ForgeCore`, potem ekran. Każdy zapisany etap się kompiluje.
Schemat bazy: zmieniane modele dostają zamrożone kopie dla wersji V1–V3, a V4 tylko dodaje kolumny z wartością domyślną.
Limity Apple i to, czego nie da się zrobić, opisuje raport.
