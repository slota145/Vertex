# Vertex — CLAUDE.md

3D FPS **looter shooter** w **Godot 4.7.2** (GDScript). Platforma docelowa: **PC (Windows/Linux)**.
Android to **platforma testowa** (Samsung Galaxy S25 Ultra — mocny telefon, Vulkan, Adreno 830).

> Projekt jest na etapie startowym. Wizja gry, pętla rozgrywki i zakres są ustalane
> w `docs/GDD.md`. **Zanim zaczniesz implementować gameplay, przeczytaj GDD.**
> Jeśli GDD czegoś nie rozstrzyga — zapytaj, nie zgaduj.

Komunikacja z użytkownikiem: **po polsku**. Kod, nazwy plików, identyfikatory i commity: **po angielsku**.
Komentarze w kodzie i docstringi: po polsku lub angielsku, byle spójnie w obrębie pliku.

## Komendy

```bash
tools/validate.sh                 # import + parsowanie skryptów + rozruch 60 klatek; MUSI przejść przed commitem
godot --headless --import         # sam import zasobów (generuje .godot/ i *.import)
godot --headless --quit-after 60  # szybki rozruch bez okna
godot -- --mobile                 # odpal na PC w trybie mobilnym (Platform.is_mobile = true)

# Eksport (szablony 4.7.2 muszą być zainstalowane)
godot --headless --export-debug "Windows" build/windows/Vertex.exe
godot --headless --export-debug "Linux"   build/linux/Vertex.x86_64
godot --headless --export-debug "Android" build/android/Vertex.apk   # wymaga Android SDK w Editor Settings
```

CI (`.github/workflows/build.yml`) na każdym pushu: walidacja + build Windows, Linux i **debug APK**.
APK pobiera się z GitHub → Actions → run → Artifacts → `Vertex-android-apk`.
APK jest podpisany stałym kluczem debug (`tools/android/debug.keystore`, hasło `android`),
więc nowe wersje instalują się jako aktualizacja. **Nigdy nie używać go do wydań.**

## Struktura

```
scenes/       .tscn — main/, levels/, player/, weapons/, enemies/, loot/, ui/
scripts/      .gd   — autoload/, core/, player/, weapons/, enemies/, loot/, ui/
resources/    .tres — dane: weapons/, items/, loot_tables/, enemies/
assets/       surowe assety: models/, textures/, materials/, shaders/, audio/{sfx,music}/, fonts/, vfx/
addons/       pluginy Godota
tests/        testy (framework do ustalenia — np. GUT/gdUnit4)
docs/         GDD.md i inna dokumentacja designu
tools/        skrypty pomocnicze, klucz debug Androida
build/        wyniki eksportu (gitignored)
```

Scena i jej główny skrypt mają tę samą nazwę: `scenes/player/player.tscn` ↔ `scripts/player/player.gd`.

## Autoloady

| Nazwa      | Plik                              | Rola |
|------------|-----------------------------------|------|
| `EventBus` | `scripts/autoload/event_bus.gd`   | Globalne sygnały między systemami (kill, loot drop, pauza…) |
| `Platform` | `scripts/autoload/platform.gd`    | `Platform.is_mobile` — jedyne miejsce, gdzie sprawdzamy platformę |

Nowe autoloady dodawaj oszczędnie — tylko dla prawdziwie globalnych serwisów (save, ustawienia, audio).

## Konwencje GDScript

- **Statyczne typowanie wszędzie**: `var hp: int = 100`, `func shoot(dir: Vector3) -> void:`.
  Ostrzeżenia `untyped_declaration` / `unsafe_*` są włączone — nie ignoruj ich.
- Nazewnictwo (oficjalny style guide): pliki `snake_case.gd`, `class_name PascalCase`,
  funkcje/zmienne `snake_case`, stałe `UPPER_SNAKE`, sygnały w czasie przeszłym (`died`, `item_picked_up`),
  prywatne z `_` na początku.
- Kolejność w pliku: `class_name` → `extends` → docstring `##` → sygnały → enumy → stałe →
  `@export` → zmienne → `@onready` → `_ready`/`_process`… → metody publiczne → prywatne.
- Wcięcia tabami (Godot default).
- **Data-driven**: statystyki broni, przedmiotów, rzadkości, tabele lootu i przeciwników to
  `Resource` (`class_name WeaponData extends Resource` itd.) w `resources/`, nie stałe w kodzie.
  Generowanie losowych affixów/rolli → osobny, testowalny kod niezależny od scen.
- **Kompozycja zamiast dziedziczenia**: komponenty jako węzły (`HealthComponent`, `HitboxComponent`…).
- Komunikacja: "call down, signal up". Między niezależnymi systemami → `EventBus`.
- Nie używaj ścieżek typu `get_node("../../X")` — `@export var` albo `%UniqueName`.

## Pliki Godota — zasady

- **Commituj pliki `*.uid` i `*.import`** (Godot 4.4+ trzyma w nich UID zasobów). Nie commituj `.godot/`.
- `.tscn`/`.tres` są tekstowe — edytuj ręcznie tylko gdy to proste; przy złożonych scenach
  preferuj budowanie węzłów w kodzie lub prostą strukturę scen. Po ręcznej edycji zawsze `tools/validate.sh`.
- Binarne assety (png, glb, wav, ogg, ttf…) idą przez **Git LFS** (`.gitattributes`).
- `project.godot` i `export_presets.cfg` są w repo; sekrety eksportu (hasła release keystore)
  trafiają do `.godot/export_credentials.cfg` / zmiennych środowiskowych — nigdy do repo.

## Fizyka (Jolt) i warstwy kolizji

Silnik fizyki: **Jolt**. 60 ticków/s.

| Warstwa | Nazwa         | Przeznaczenie |
|---------|---------------|---------------|
| 1 | `world`        | geometria poziomu |
| 2 | `player`       | ciało gracza |
| 3 | `enemy`        | ciała przeciwników |
| 4 | `hitbox`       | strefy trafień (headshoty, weak pointy) |
| 5 | `projectile`   | pociski fizyczne |
| 6 | `loot`         | leżące przedmioty |
| 7 | `interactable` | skrzynie, drzwi, NPC |
| 8 | `trigger`      | strefy zdarzeń |

## Input (zdefiniowane w `project.godot`)

`move_forward/back/left/right`, `look_left/right/up/down` (gamepad), `jump`, `sprint`, `crouch`,
`fire`, `aim`, `reload`, `interact` (F), `grapple_left` (Q / LB), `grapple_right` (E / RB), `weapon_next/prev`, `weapon_slot_1..3`, `inventory`, `pause`.
Klawiatura+mysz i gamepad. Rozglądanie myszą obsługujemy w kodzie (`InputEventMouseMotion`).
Zawsze odwołuj się do akcji, nigdy do konkretnych klawiszy.

## Mobile (Android — tylko testy)

- Renderer: PC `forward_plus`, mobile `mobile` (ustawione w `project.godot`). Kompresja ETC2/ASTC włączona.
- Sterowanie dotykowe (wirtualny joystick, przyciski strzału/skoku, swipe do celowania) jako
  **osobna warstwa UI** w `scenes/ui/`, pokazywana tylko gdy `Platform.is_mobile`.
  Generuje te same akcje inputu (`Input.action_press(...)`), więc logika gry nie wie o dotyku.
- Na telefonie limit 60 FPS. Pamiętaj o budżecie: shadery, cienie, liczba świateł, cząsteczki —
  nowe efekty sprawdzaj też na rendererze `mobile`.
- Testy na PC: `godot -- --mobile`.

## Workflow

1. Przed implementacją większej funkcji — sprawdź GDD i krótko przedstaw plan.
2. Po zmianach: `tools/validate.sh` musi zwrócić ✅.
3. Małe, opisowe commity po angielsku (`Add weapon spread system`).
4. Nie dodawaj zależności/addonów bez uzgodnienia.
5. Aktualizuj ten plik, gdy zmienia się architektura, konwencje lub komendy.
