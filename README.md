# Vertex

3D FPS looter shooter w **Godot 4.7.2**. PC + testowy build na Androida.

## Start

1. Zainstaluj [Godot 4.7.2](https://godotengine.org/download) (wersja standardowa, nie .NET) i Git LFS (`git lfs install`).
2. Sklonuj repo i otwórz `project.godot` w Godocie.
3. F5 — uruchomienie.

## Sterowanie (prototyp)

| Akcja | PC | Pad | Telefon |
|---|---|---|---|
| Ruch | WASD | lewa gałka | joystick po lewej (pełne wychylenie = sprint) |
| Rozglądanie | mysz | prawa gałka | przeciąganie po prawej stronie (także na przyciskach L/R/SKOK) |
| Lewa / prawa linka (trzymaj) | Q / E | LB / RB | L / R |
| Skok, w powietrzu gaz | Spacja | A | SKOK/GAZ |
| Sprint / kucanie | Shift / Ctrl | LS / B | — / KUC |
| Strzał | LPM | RT | OGIEŃ (przeciąganie też celuje) |
| Celowanie (ADS) | PPM | LT | CEL |
| Przeładowanie | R | X | PRZEŁ. |
| Okno bazy: warsztat, zlecenia, handlarz (w bazie oporu) | F | Y | BAZA |
| Apteczka / kanister gazu | H / G | krzyżak góra / dół | APT. / GAZ+ |
| Zmiana broni (karabin / katana) | 1 / 2, kółko myszy | krzyżak | BROŃ |
| Katana: cięcie (trzymaj = kombinacja) / blok | LPM / PPM | RT / LT | OGIEŃ / CEL |
| Uwolnij mysz | Esc | | |

Linka leci tam, gdzie wskazuje jej celownik (pomarańczowy = jest punkt zaczepienia w zasięgu).
Trzymasz przycisk i linka się zwija. Puszczasz i hak wraca. Zaczepienie z boku daje wahadło.
Linka zaczepiona wyżej na ścianie + „do przodu” przy tej ścianie = bieg pionowo w górę (skok odbija od ściany).
W szybkim locie WASD skręca tor lotu, a „do tyłu” hamuje.
Gaz (skok w powietrzu) z zaczepioną linką ciągnie po prostej prosto do kotwicy (wersja testowa).
Baza oporu to bezpieczna strefa: maszyny nie strzelają do gracza na płycie bazy.

## Zlecenia

- **Tablica w bazie:** warsztat [F] → zakładka ZLECENIA. Trzy oferty, jedno aktywne zlecenie naraz.
- **Sygnały w mieście:** co jakiś czas poza bazą pojawia się sygnał. [F] (na telefonie PRZYJMIJ) go przyjmuje.
- **Rodzaje:** polowanie na elitę (złota maszyna), sabotaż nadajnika, odzysk danych (dowieź rdzeń do bazy,
  polują drony), wyścig na linkach (pierścienie w limicie czasu).
- **Nagroda:** moduł, złom i kredyty. Trafia do niesionego łupu, więc trzeba ją dowieźć do bazy. Śmierć = zlecenie przepada.

## Handlarz

- Stoi na dachu bazy. [F] przy nim otwiera okno bazy od razu na zakładce HANDLARZ (z dala od niego: warsztat).
- **Kupujesz za kredyty:** amunicję (paczka +30 albo uzupełnienie do pełna), apteczki (+50 HP, [H])
  i kanistry gazu (pełny zbiornik, [G]), po 3 sztuki, stałe ulepszenia (pancerz, zbiornik gazu, ładownice)
  i moduły (4 w ofercie, nowa dostawa po każdym dostarczeniu łupu).
- **Sprzedajesz:** złom (2 kr za sztukę) i moduły ze schowka.
- **Amunicja jest ograniczona i zapisywana** (limit 360, ładownice go podnoszą). Wrogowie mają 40% szansy
  zrzucić paczkę 15–30 naboi. Paczka sama leci do gracza i nie przepada po śmierci.

## Wrogowie

- **Strażnik** na dachach: głowa to krytyk, odstrzelone prawe ramię rozbraja.
- **Dron** między budynkami: krąży nad tobą i strzela z góry. Sensor (oko z przodu) to krytyk.
  Odstrzel wirnik, a dron spadnie. Odstrzel działko, a dron zanurkuje na ciebie jako kamikaze (słychać pisk).

## Buildy

Każdy push buduje Windows, Linux i Android APK w GitHub Actions
(**Actions → wybrany run → Artifacts**).

### Instalacja APK na telefonie
1. Pobierz artefakt `Vertex-android-apk` (zip) i wypakuj `Vertex.apk`.
2. Na telefonie zezwól na instalację z nieznanych źródeł dla przeglądarki / menedżera plików.
3. Otwórz `Vertex.apk` → Zainstaluj. Kolejne wersje instalują się jako aktualizacja.

Alternatywnie przez kabel: `adb install -r Vertex.apk`
albo bezpośrednio z edytora (One-Click Deploy — ikona Androida w prawym górnym rogu),
po ustawieniu Android SDK w *Editor → Editor Settings → Export → Android*.

Dokumentacja dla deweloperów/AI: [`CLAUDE.md`](CLAUDE.md). Design: [`docs/GDD.md`](docs/GDD.md).
