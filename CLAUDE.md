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
tools/validate.sh                 # import + parsowanie WSZYSTKICH skryptów (tools/check_scripts.tscn) + rozruch 60 klatek; MUSI przejść przed commitem
tools/run_tests.sh                # testy-sceny tests/test_*.tscn (headless); MUSZĄ przejść przed commitem
godot --headless --import         # sam import zasobów (generuje .godot/ i *.import)
godot --headless --quit-after 60  # szybki rozruch bez okna
godot -- --mobile                 # odpal na PC w trybie mobilnym (Platform.is_mobile = true, mysz udaje dotyk)

# Zrzuty ekranu bez edytora (software rendering, wolne, ale działa w kontenerze):
xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --resolution 1920x1080 \
    res://tools/capture/screenshot.tscn -- --out=/katalog [--mobile] [--quick | --pause-menu]   # --pause-menu: menu pauzy, panel DEV, znacznik w HUD
# Broń w dłoni (biodro, seria, celowanie, zaczep zamka, przeładowanie; --quick = tylko biodro i celowanie):
xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --resolution 1920x1080 --fixed-fps 60 \
    res://tools/capture/viewmodel.tscn -- --out=/katalog [--quick]

# Tekstury: surowe obrazy z Gemini (docs/concepts/textures/) -> assets/textures/ (numpy + Pillow):
python3 tools/textures/process_textures.py [tiles|trims|decals|fx|icons|sky]   # potem godot --headless --import
# Szybkie zrzuty samego miasta i nieba (bez scen z perkami): screenshot.tscn -- --out=/katalog --quick
# Zrzuty otoczenia do porównań z konceptami (Forward+ = Vulkan; w kontenerze programowy lavapipe:
# apt-get install -y mesa-vulkan-drivers; ~25 s; bez HUD-u, wrogowie zatrzymani):
VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json xvfb-run -a -s "-screen 0 1280x720x24" godot \
    --rendering-driver vulkan --resolution 1280x720 res://tools/capture/environment.tscn -- --out=/katalog \
    [--views=base_hall,base_mezz,base_gate,base_outside,roof,roof_sun,room,tunnel,street,canyon,alley,yard,overview,overview_sun,plan,plan_base,outpost,outpost_roof,containers,world,viaduct,bazaar,train,deck,junction,slums,upper,upper_aerial,upper_plan,lift]
#   + --rendering-method mobile (przed res://) = podgląd renderera telefonu
#   street = chodnik alei, canyon = jezdnia z góry (20 m), alley/yard = zaułek/podwórko w kwartale,
#   plan/plan_base = mapa z góry / kwartał bazy (rzut prostokątny, bez mgły);
#   outpost/outpost_roof = posterunek najbliżej bazy z lotu i z dachu, containers = zbliżenia jego skrzynek;
#   world = cała mapa z góry, viaduct = skrzyżowanie toru z odnogą S + obwodnica, bazaar = pod obwodnicą,
#   train = pociąg, deck = jezdnia obwodnicy, junction = narożnik z odnogą po przekątnej;
#   slums = alejka pod płytą (+ slums_high, slums_market pod dziurą, upper_hole), upper = ulica na płycie
#   (+ upper_street), upper_aerial (+ _sun), upper_plan = płyta z góry, lift = szyb windy z ziemi i z płyty;
#   każdy kadr czeka 14 klatek (mgła wolumetryczna się ustala)

# Modele broni (Blender 4.0+; odrys profili wymaga numpy + opencv-python-headless):
python3 tools/blender/trace_ar7.py                    # profile części AR-7 z konceptu E5b -> tools/blender/ar7_profiles.json
xvfb-run -a blender -b -P tools/blender/build_ar7.py -- [--render katalog]   # -> assets/models/weapons/rifle_ar7.glb (+ podglądy EEVEE)
xvfb-run -a blender -b -P tools/blender/build_arms.py -- [--render katalog]  # -> assets/models/characters/fpp_arms.glb (ręce FPP)
python3 tools/blender/trace_sg12.py && xvfb-run -a blender -b -P tools/blender/build_sg12.py -- [--render katalog]  # strzelba SG-12 (E12/E12b)
xvfb-run -a blender -b -P tools/blender/build_katana.py -- [--render katalog]  # -> assets/models/weapons/katana.glb
python3 tools/blender/trace_p4.py && xvfb-run -a blender -b -P tools/blender/build_p4.py -- [--render katalog]  # pistolet P-4 (E13)
python3 tools/blender/trace_long_guns.py   # profile DM-5/SR-9 (E14/E15), potem build_dm5.py / build_sr9.py (wspólne long_gun_kit.py)
python3 tools/blender/trace_br4.py && xvfb-run -a blender -b -P tools/blender/build_br4.py -- [--render katalog]  # BR-4 (E16/E16b, kolimator)
# Wrogowie (wspólne kończyny tools/blender/limb_kit.py) -> assets/models/enemies/<nazwa>.glb:
xvfb-run -a blender -b -P tools/blender/build_{guard,hound,drone,turret,mech,transmitter}.py -- [--render katalog]
# Skrzynki z łupem (11 rodzajów, J15) -> assets/models/props/loot_containers.glb:
xvfb-run -a blender -b -P tools/blender/build_containers.py -- [--render katalog]
# Szybkie zrzuty rąk z karabinem (prosta scena, ~12 s; biodro, celowanie, zbliżenia chwytów):
xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 60 \
    res://tools/capture/hands.tscn -- --out=/katalog [--reload | --fire | --shotgun [--quick]]   # --reload: klatki obu przeładowań, --fire: seria (łuski), --shotgun: strzelba
# Katana, pistolet, BR-4/DM-5/SR-9 w dłoniach (podgląd bez rozgrywki):
#   katana.tscn -- --out=/katalog [--quick] [--no-side];  pistol.tscn -- --out=/katalog [--quick|--ortho]
#   long_guns.tscn -- --gun=dm5|sr9|br4 --out=/katalog [--quick|--reload]   (br4: też br4_ads_center.png = środek kadru z kropką)
# Jeden wróg na pustej scenie (przód, bok, tył, 3/4, z góry; --damage = zrzut po każdej odstrzelonej części):
xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 60 \
    res://tools/capture/enemy.tscn -- --enemy=guard|hound|drone|turret|mech|transmitter --out=/katalog [--damage]
# Pozy i stany w ruchu (z graczem, działa AI): strażnik/pies, osobno mech/nadajnik/rdzeń danych (katalog musi istnieć):
xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 60 \
    res://tools/capture/enemy_poses.tscn -- --enemy=guard|hound --out=/katalog [--frames]   # enemy_poses_mech.tscn [--enemy=mech|transmitter]
#   drone_turret_states.tscn -- --enemy=drone|turret --out=/katalog   (dron: kamikaze, upadek z dymem; wieżyczka: pochylenie, laser, odrzut)

# Eksport (szablony 4.7.2 muszą być zainstalowane)
godot --headless --export-debug "Windows" build/windows/Vertex.exe
godot --headless --export-debug "Linux"   build/linux/Vertex.x86_64
godot --headless --export-debug "Android" build/android/Vertex.apk   # wymaga Android SDK w Editor Settings
```

CI (`.github/workflows/build.yml`) na każdym pushu: walidacja, testy, build Windows, Linux i **debug APK**.
APK pobiera się z GitHub → Actions → run → Artifacts → `Vertex-android-apk`.
APK jest podpisany stałym kluczem debug (`tools/android/debug.keystore`, hasło `android`),
więc nowe wersje instalują się jako aktualizacja. **Nigdy nie używać go do wydań.**

## Struktura

```
scenes/       .tscn — main/, levels/, player/, weapons/, enemies/, loot/, ui/
scripts/      .gd   — autoload/, core/, levels/, player/, weapons/, enemies/, loot/, contracts/, shop/, resistance/, skills/, ui/
resources/    .tres — dane: weapons/, loot/ (katalog modułów), loot_tables/, contracts/, shop/, resistance/, skills/, items/, enemies/
assets/       surowe assety: models/, textures/, materials/, shaders/, audio/{sfx,music}/, fonts/, vfx/
addons/       pluginy Godota
tests/        testy-sceny: test_*.tscn + test_*.gd, kończą się „TESTS PASSED” i get_tree().quit(kod)
              (test_movement — ruch i linki, test_mantle — krawędzie, bieg po ścianie i sterowanie w locie, test_combat — walka, test_loot — łup i warsztat (ulepszanie, przekucie, rozbiórka), test_shotgun — strzelba, naboje i jej moduły, test_katana — parada i cięcie w locie, test_rope — wahadło, sufit przy kucaniu, linie prędkości, test_drone — dron, test_contracts — zlecenia, test_shop — handlarz i amunicja, test_city — kładki, schody, brama bazy, dachy L/T/U i ścięte narożniki, tunele i pomieszczenia, węzły: schody między skrzydłami i drzwi do wieży, kwartały (aleje, zaułki, podwórka, budynki poza jezdnią) i krawężnik bez skoku, test_patrol — sieć patrolowa, strefa bez wrogów, strażnik na kładkach i schodach, walka zza osłony, strażnicy we wnętrzach i wejście drzwiami, test_enemies — wieżyczka, czworonóg i ciężki mech, test_shield — tarcza energetyczna i jej moduły, test_resistance — ruch oporu: wpływy, przepustki, kryjówka, zbieracz, informatorzy, test_skills — XP, poziomy, drzewko, reset i perki broni i walki wręcz, test_gun_perks — przebicie wrogów i cienkich osłon, rykoszet, odsłonięte słabe punkty, test_melee_perks — ładowany cios, egzekucja, łańcuch, test_psi_perks — telekineza, wabik, bariera kinetyczna, test_mobility_perks — proca, podwójne linki, parkour, uderzenie z powietrza, test_dead_eye_throw — martwe oko i rzut kataną, test_psi_tier3 — czarna dziura, przejęcie maszyny, chodzenie po ścianie, test_mobility_tier3 — jetpack, hak w wroga: przyciąganie, abordaż, jazda na dronie, test_ultimate — wybór i pasek ultimate, spowolnienie czasu, znakowanie celów, tysiąc cięć, meteor, test_psi — sloty zdolności, psi-energia, psi-pchnięcie, skok antygrawitacyjny, zakrzywienie światła, dłuższe linki, dash gazem, wślizg, test_viewmodel — model karabinu: cykl zamka, zaczep zamka, pokrywa, pasek amunicji, ręce, przeładowania, łuski; model strzelby: pompka, ładowanie po naboju, test_katana_model — katana w dłoniach: cięcie, ślad, blok, rzut/złapanie, test_pistol_model — P-4: zamek, zaczep, przeładowanie, chwyt, test_long_guns_model — BR-4/DM-5/SR-9: suwadło i zaczep, zamek SR-9 w 4 krokach, przeładowania, luneta, kolimator BR-4 (kropka na środku przy celowaniu), test_arsenal — bronie od startu, slot 4 = pistolet, zakup BR-4/DM-5/SR-9, zestaw broni, zapas ∞ pistoletu, amunicja DM-5/SR-9, zamek SR-9 blokuje strzał, półautomat, luneta, moduły nowych broni, zapis, test_outposts — posterunki: rozmieszczenie, załoga bez odradzania, alarm i posiłki dronów, zdobycie, odbicie; skrzynki: trzymanie F, sejf na przepustkę, zamek CAPTURE, test_world — dzielnice J1, obwodnica i odnogi bez dziur, tor nad odnogą, makiety i mur, bazar, pociąg: zawracanie, jazda na dachu, linka o wagon, nazwa dzielnicy na HUD, test_upper_city — Górne Miasto nad slumsami: płyta nad całą dzielnicą, ulice na wysokości płyty, dziury z barierką, kładki, odnoga pod płytą bez przeszkód, budy, winda na płytę, HUD wg wysokości, strażnicy, drony i skrzynki, test_dev_menu — menu pauzy pod Esc (nie przy oknie bazy), kody trybu deweloperskiego, zasoby i moduły do schowka, odblokowania, zabicie wrogów w pobliżu, tempo gry, reset flag)
              Testy na starcie: `Inventory.autosave = false` + `Inventory.reset()` (nie ruszają zapisu gracza).
docs/         GDD.md, art_prompts.md, concepts/ (ma .gdignore, Godot tego nie importuje)
tools/        validate.sh, run_tests.sh, capture/ (zrzuty ekranu: miasto, broń w dłoni), audio/ (synteza SFX), blender/ (modele broni ze skryptów), textures/ (obróbka tekstur), klucz debug Androida
build/        wyniki eksportu (gitignored)
```

Scena i jej główny skrypt mają tę samą nazwę: `scenes/player/player.tscn` ↔ `scripts/player/player.gd`.

**Testy:** skrypty z `--script` nie widzą autoloadów (`Platform`, `EventBus`), dlatego testy są scenami
uruchamianymi przez `tools/run_tests.sh`. Input w testach symuluj przez `Input.action_press/release`.

## Aktualny stan: ruch (etap 1), walka: karabin, strzelba, pistolet, BR-4, DM-5, SR-9, katana i tarcza energetyczna (etap 2), pętla łupu (etap 3), dron, zlecenia, handlarz i ruch oporu (etap 4), drzewko rozwoju (etap 1: perki wszystkich 4 ścieżek, psi-energia i aktywne zdolności; próg II wszystkich ścieżek; próg III wszystkich ścieżek; ultimate), menu pauzy z trybem deweloperskim, mapa świata z wiaduktami i pociągiem (makiety dzielnic), slumsy z Górnym Miastem (płyta, wieże, windy)

- Scena startowa: `scenes/levels/graybox_city.tscn`. Miasto generuje `scripts/levels/graybox_city.gd` z ziarna.
  **Kwartały** (mapa I6f): `StreetPlan` (`scripts/levels/street_plan.gd`, `GrayboxCity.get_street_plan()`, ziarno
  `random_seed + 1212`, planowany przed blokami): każda przerwa między sąsiednimi komórkami siatki 7×7 (i obwodnica)
  to odcinek (oś `X`/`Z`, linia, indeks wzdłuż linii) typu `Gap.ROAD` (aleja 20 m / ulica 14 m, z chodnikami),
  `ALLEY` (zaułek 4–6 m) albo `YARD` (podwórko 9–12,5 m). Aleje dzielą miasto na kwartały 2–3 × 2–3 komórki,
  w kwartałach o boku 3 czasem ulica albo ślepa uliczka (`street_chance`), podwórka z `yard_chance`; boki komórki
  bazy nie dostają ulic ani podwórek. `cell_rect(komórka)` = miejsce na budynek (od jezdni do linii zabudowy za
  chodnikiem, w zaułek do jego brzegu), `slab_rect` = płyta kwartału, `carriageways()` = jezdnie, `crossing()` =
  wlot skrzyżowania. Obrys bloku: `_footprint` (`cell_rect` cofnięty losowo o 0..`FOOTPRINT_INSET` wg rodzaju
  przerwy; para komórek = suma wzdłuż scalenia, część wspólna w poprzek), baza = kwadrat `block_size` w swoim
  miejscu (`_base_footprint`; `_base_center()` = środek jej bryły), **scalenia tylko przez zaułek**. Krok siatki
  zostaje `block_size + street_width` (42 m, `_cell_center`, `_block_at`), szerokości przerw są z planu.
  Ziemia = `RoadKit` (`scripts/levels/road_kit.gd`, `GrayboxCity._roads`): asfalt pod całym miastem, na nim
  płyty kwartałów na wysokości `RoadKit.CURB` (10 cm; jedna kolizja na komórkę, krawężnik przechodzi się bez skoku)
  z betonem zaułków i podwórek, chodnikami i krawężnikami od strony jezdni; oznakowanie jezdni (aleje: podwójna
  żółta ciągła i przerywane pasy, ulice: przerywana oś; linie krawędzi, zebry i linie zatrzymania na wlotach),
  studzienki, kratki ściekowe i latarnie co `LAMP_STEP` (słup z kolizją, `RoadKit.props` = ich obrysy).
  Budynki to `CityBlock` (`scripts/levels/city_block.gd`): bryła `mass` (czasem scalona z 2 komórek = duży dach),
  niższe skrzydła `wings` (`BuildingWing`, `scripts/levels/building_wing.gd`: `box`, `tower_edge`, `parent` = skrzydło
  pod piętrem/„tierem”, `gaps`, `holes`), przerwy w attykach i puste poziomy `floors`
  (`InteriorFloor`: ROOM albo TUNNEL, drzwi jako Vector3(krawędź, środek, szerokość), balkony).
  **Kształty brył** (koncept F6, `_shape_block`, ziarno `random_seed + 404`): `CityBlock.chamfers` = pionowo ścięte
  narożniki (obrys `footprint()`, ściany wnętrz `wall_range()`), `notches` = wycięcia w koronie (dach z góry L/T/U),
  czyli tarasy na wysokości `crown_floor` (3–6 m niżej) ze schodami z korony (`notch_stairs`). Koronę budują
  `crown_pieces()` (graniastosłupy `CityMeshBuilder.add_prism`), attykę `crown_outline()` + `RooftopKit.parapet_outline()`.
  **Węzły (huby)** (`_plan_hub`, ziarno `random_seed + 505`, `hub_chance`, `hub_tower_rise`, `hub_tier_chance`):
  w pierścieniach średniego poziomu komórka staje się wieżą (`mass`, +26–50 m) z 2–4 skrzydłami na różnych
  wysokościach i piętrami-tierami na skrzydłach. Sąsiednie warstwy różniące się o 2,4–6 m łączą schody
  (`CityBlock.wing_stairs`: {top, inward, rise, upper, lower}), z dachów skrzydeł drzwi prowadzą do wieży
  (pomieszczenia/tunele na wylot). Dachy bloku adresuje id: `CityBlock.MASS` (-1) albo indeks skrzydła
  (`roof_box(id)`, `roof_area(id)`, `add_gap(id, gap)`); zewnętrzne lica: `faces(edge)` / `face_at(edge, lateral)`.
  Skrzydło od strony ulicy zwykle dostaje wysokość pod dach sąsiada (`hub_wing_match_chance`, ziarno `+ 606`),
  a para z węzłem ma szansę na kładkę `hub_walkway_chance` (do 2 kładek z różnych skrzydeł).
  `wing_blocks_door()` i `blind_edges(level)` pilnują, żeby drzwi i okna nie wychodziły w skrzydło.
  `RoofArea.walk` = prostokąt na pewno pod nogami (bez wycięć i ścięć); `get_roofs()` zwraca właśnie te prostokąty.
  Wysokości komórek planuje `_plan_heights` (sąsiad zwykle ±6 m). Wokół bazy `mid_rings` pierścieni dachów
  „średniego poziomu”, połączonych kładkami. **Kładki są zawsze poziome**: różnicę do `stair_max_rise` (6 m)
  pokonują schody na niższym dachu (`RooftopKit.stairs()`, nachylenie `STAIR_SLOPE`, niewidzialna rampa kolizji),
  większą — drzwi w wyższej bryle. `walkways`: słowniki {from, to, start, end, kind „roof”/„door”, style,
  from_box, to_box, from_y, to_y, from_run, to_run}
  (końce kładek w planowaniu niosą `roof_id`) (`*_y` = poziom końca, `*_run` = długość schodów, 0 = brak);
  „door” = do drzwi wyższej bryły, wyjście z tunelu albo mostek drzwi–drzwi. Style `RooftopKit.Style`:
  TRUSS, CORRIDOR, PIPES, SUSPENSION, BOOM.
  Miejsce na dachu rezerwuje `RoofArea` (`scripts/levels/roof_area.gd`, `CityBlock.roof_area(id)`): środek wolny
  dla celów zleceń, lądowania kładek i schody najpierw, potem `RoofModules` (`scripts/levels/roof_modules.gd`:
  nadbudówka, taras, billboard, chłodnie, anteny, szklarnia, rusztowanie, lądowisko), na końcu rekwizyty w narożnikach.
  **Baza oporu jest ukryta w budynku** (`BaseKit`, `scripts/levels/base_kit.gd`, koncepty G1–G3): hala 9 m
  na poziomie `start_height` z bramą na krawędzi `_gate_edge`, do której prowadzi kładka z dachu komórki przed bramą.
  `BaseKit` podaje `spawn_point`, `hall_center/size` (strefa `ExtractionPoint` z `show_pad = false`) i miejsce handlarza.
  `get_base_roof_point()` = dach budynku bazy (testy linek). Drabiny są tylko ozdobą (bez kolizji).
  Wystrój hali wg G1/G2/A6: beton `base_concrete`/`base_floor`, okna z ramami, zabite płytą albo deskami, zasłony,
  kontener handlarza (`add_atlas_box` z `base/container`), warsztat z podnośnikiem i wyłączonym strażnikiem
  (`add_model` z `robot_armor`, człony pochyla `_bend`),
  tablica zleceń, graffiti, banery, piktogramy, linie i taśmy na podłodze, zacieki, lampy z ciepłymi `OmniLight3D`.
  **Wystrój nie zużywa losowań** (`_dressing`, wybór przez `CityStyle.spot_hash(pozycja)`): `BaseKit` dzieli
  `RooftopKit.rng`, więc zmiana liczby losowań przesuwa cały późniejszy układ (sieć patrolowa 5030 punktów / 46 łączy
  przy domyślnym ziarnie = szybki test, że nic się nie przesunęło).
  Wnętrza buduje `InteriorKit` (`scripts/levels/interior_kit.gd`): pełne odcinki bryły, pomieszczenia z oknami,
  rdzeniem i zasłonami, tunele ze skrzyniami, balkony, portale drzwi z cyjanowym paskiem.
  Klocki dachów wg konceptów A3/D1/F2 w `RooftopKit` (`scripts/levels/rooftop_kit.gd`): kładki, schody, attyka
  z przerwami na kładki, rekwizyty, wystające belki, kable, dźwigi. Rekwizyty i wnętrza mają osobne ziarna
  (`random_seed + 202` / `+ 303`). Bez losowań (hash pozycji): `weather_parapet()` (zacieki na zewnątrz attyki,
  graffiti od środka), `landing_marks()` (taśma i linie przy lądowaniu kładki), plakaty przy wyjściach i nadbudówkach.
  `get_roofs()` = dachy brył i skrzydeł poza bazą (strażnicy, zlecenia, drony).
  **Cała statyczna geometria idzie przez `CityMeshBuilder`** (`add_box`/`add_cylinder`/`add_beam`/`add_prism`/`add_collision_box`, na końcu `build()`):
  scalone siatki na materiał i kawałek mapy (90 m) + jedno `StaticBody3D` z kształtami na kawałek (budżet telefonu).
  Z UV (bez kolizji): `add_quad(środek, prawo, góra, rozmiar, mat, uv)` (przód = prawo × góra; naklejki odsunięte
  o `CityStyle.DECAL`), `add_polygon` (podłogi/sufity wnętrz), `add_atlas_box` (skrzynie, kontenery: komórka atlasu
  na każdej ścianie), `add_model(węzeł, xform, {prefiks materiału: zamiennik}, [pomijane węzły])` = siatki .glb.
  Nie dodawaj geometrii miasta jako osobnych węzłów.
  **Lica i ulice** (bez kolizji poza budami, bez losowań: `CityStyle.spot_mix(pozycja)` = `spot_hash` z wymieszanymi
  bitami, do wyborów `% n` na regularnej siatce miasta; `GrayboxCity._dress_streets()` po `_build_roofs()`):
  `FacadeKit` (`scripts/levels/facade_kit.gd`): `corporate_neon(block, focus)` = cyjanowe listwy `neon_cyan` na
  narożnikach i pas pod koroną wież korporacji (`CityStyle.is_corporate(mat)`, A1) + emblemat `corp_emblem` na co
  trzeciej wieży ≥ 60 m (lico zwrócone do bazy); `street_crossing(a, b, krawędź, walkways)` = wiązki kabli, czasem
  rura i girlandy żarówek nad ulicą między sąsiednimi blokami (omijają kładki: `_hits_walkway`);
  `facade_pipes(block)` = rura z kolankiem na dach (omija drzwi i przerwy w attyce).
  `StreetKit` (`scripts/levels/street_kit.gd`, koncept A5): `dress_block(block, obrysy innych bloków, graffiti)`
  dzieli ściany bryły i przybudówek na ziemi na miejsca co `SLOT` (4,6 m) na płycie kwartału (`ground`) i stawia
  budy z blachy (`shacks`, kolizja, czasem piętrowe z drabinką, okna `window_warm`, girlandy `bulb`), stragany
  z plandekami (`awnings`), beczki z ogniem (`fire`), skrzynie, plamy, graffiti. Wariant (`SHACK_DEPTH`/
  `STALL_DEPTH`/`FIRE_DEPTH` od ściany) musi się zmieścić przed jezdnią i latarnią (`soft_blockers`) i zostawić
  przejście `PASSAGE` do innego budynku albo wystroju naprzeciwko (`_placed`), inaczej mniejszy (buda → stragan →
  beczka → puste); nad zaułkami (`FacadeKit.ALLEY_GAP`) girlandy żarówek częściej. Ciepłe
  `OmniLight3D` (bez cieni, `distance_fade`, do `LIGHTS_PER_FACE` na lico + każdy ogień) w węźle `StreetLights`
  tylko w Forward+.
- **Mapa świata (J1)** = `WorldPlan` (`scripts/levels/world_plan.gd`, `GrayboxCity.get_world_plan()`, czyste dane):
  mapa ±`HALF` (500 m), północ = −Z. Dzielnice `districts` ({id, rects}; `district_at(pos)`, `district_name(id)`,
  `GrayboxCity.get_district_at`): pustostany (środek), corporate N, neon NW/W, industrial E, port SE/S, slums SW
  (nad slumsami od `UPPER_DECK` − 3 m: &"upper" = Górne Miasto; `SLUMS_NORTH`).
  Obwodnica `ring_inner()`/`ring_outer()` = `ring_line` (oś ulicy obwodowej) + `RING_INSET`…+`RING_WIDTH`, wierzch
  `ROAD_DECK` 11 m; `spurs` = odnogi {name, start, dir, elevated, ramp} (`spur_points`, `spur_height`, zjazd
  `RAMP_SLOPE`); tor `rail_points()` (wierzch `RAIL_DECK` 19 m, `RAIL_Z`, łuk `RAIL_RADIUS`, `RAIL_X`),
  `near_rail`/`near_spur`. Geometria: `ViaductKit` (`scripts/levels/viaduct_kit.gd`, bez losowań, przez
  `CityMeshBuilder`): `build_road()` (płyty, pasy, bariery z przerwami na odnogi, latarnie, rury, filary
  `ring_piers` w połowie komórek, trójkąty łączące odnogi po przekątnej z narożnikiem), `build_rail()`
  (płyta, podsypka z kolizją, szyny, podkłady, chodnik z kraty po prawej stronie jazdy na zachód, barierki
  z kolizją, słupy trakcji, filary betonowe i co trzeci stalowy), `track_points()` (oś toru, `TRACK_OFFSET`,
  `RAIL_TOP`), `dress_bazaar(street)` (wołane w `_dress_streets`: `StreetKit.dress_spot/festoon/light`),
  `footprints` = obrysy filarów i odnóg. Makiety dzielnic = `DistrictKit` (`scripts/levels/district_kit.gd`,
  ziarno `random_seed + 1515`, `LOTS` na dzielnicę (bez slumsów), `placed`, omija pas `OPEN_BAND` wokół obwodnicy,
  odnogi, tor i filary) + mur na brzegu mapy. Ziemia (`RoadKit.build`) ma bok `2 · HALF`.
  **Pociąg** = `Train` (`scripts/levels/train.gd`, `GrayboxCity.train`, `_spawn_train()` po `_builder.build`):
  wagony `AnimatableBody3D` (`sync_to_physics`, warstwa world, grupa `Train.MOVING_GROUP`) po osi toru,
  `position_on_track` = czoło, `direction`, `speed` (hamuje przed końcem, `dwell_time`, zawraca), `place_cars()`,
  `point_at(s)`. Gracz na dachu jedzie z nim (prędkość platformy). `GrappleHook` zaczepia się o ciało z
  `MOVING_GROUP` w jego układzie (`target_body`, `anchor_body`).
  HUD: nazwa dzielnicy po wejściu do innej (`_update_district`, co `DISTRICT_CHECK`).
- **Górne Miasto nad slumsami (J2–J4)**: plan = `UpperCityPlan` (`scripts/levels/upper_city_plan.gd`, czyste dane,
  `GrayboxCity.get_upper_city()`, ziarno `random_seed + 1616`, `_build_upper_city()` po `_build_world()`): płyta
  z wierzchem `WorldPlan.UPPER_DECK` (36 m, `THICKNESS`), linie siatki `x_lines`/`z_lines` co `CELL` (48 m) od
  krawędzi od strony toru i obwodnicy; `cells` ({cell, rect, kind `Kind.TOWER/PLAZA/HOLE`, hole = otwór
  `HOLE_INSET` od linii, tower = {rect, cell_rect, height, shape `Shape.BLOCK/CROSS/STEPPED`, setback}}),
  `segments` (odcinki linii: {a, b, normal, before, after}; obie komórki = ulica na płycie, jedna = krawędź),
  `pillars` (skrzyżowania linii, przy krawędzi cofnięte), `lifts` ({foot, top, exit, cell, edge}: 2 przy krawędzi
  od obwodnicy, `HOLE_LIFTS` w dziurach), `bridges` (kładki między wieżami {a, b, width}). Wzdłuż odnóg
  (`SPUR_CLEAR`) bez wież i filarów. Pomocnicze: `cell_index_at`, `on_slab`, `bounds`, `slab_rects()` (L = 2
  prostokąty), `tower_parts(tower)` (&"base" pod płytą, &"podium", &"shaft", &"top"), `rects_at(tower, y)`.
  Geometria (przez `CityMeshBuilder`, bez losowań: `CityStyle.spot_mix`): `UpperCityKit`
  (`scripts/levels/upper_city_kit.gd`, `get_upper_kit()`): płyta (kolizja do wierzchu, kostka `upper_paving`,
  jezdnie, krawężniki bez skoku), ulice (pasy, zebry, latarnie, rury), krawędzie (balustrada `_balustrade` z
  przerwami na windy, neon, ławki), dziury z barierką, dźwigary i filary z głowicami, wieże (podstawa APARTMENT
  z klimatyzatorami i balkonami, podest ze sklepami `shop_glass`/`shop_lights`, szklane piętra CORPORATE z neonem,
  korona: lądowisko/ogród/anteny), place (`_park`/`_square`: drzewa `_tree`, donice `planter`, fontanna,
  kiosk, ławki), kładki, szyby wind; `spots` = miejsca na skrzynki (−Z = przód), `plazas`, `inner_rect`
  (komórka bez jezdni), `block_rect`. Slumsy = `SlumKit` (`scripts/levels/slum_kit.gd`, `get_slum_kit()`):
  alejki `LANE` pod liniami siatki, rzędy miejsc (`StreetKit.dress_spot`: buda, stragan, ogień; `_stack` =
  piętrowe budy) przodem do alejek, w placach grzbiety plecami do siebie, pod dziurami targ; omija filary,
  wyjścia wind, odnogę i `footprints` wiaduktów; `dressed`, `empty_spots`, światła do `MAX_LIGHTS`.
  Węzły świateł „UpperLights”/„SlumLights” tylko w Forward+. Cień pod płytą: `_add_slum_shade()` =
  `ReflectionProbe` na prostokąt płyty (`AMBIENT_COLOR`, `interior`) + w Forward+ `FogVolume` „SlumFog”.
  **Windy** = `Lift` (`scripts/levels/lift.gd`, `GrayboxCity.lifts`, `_spawn_lifts()` po `_builder.build`):
  `AnimatableBody3D` jak wagon (grupy `Lift.GROUP`, `Train.MOVING_GROUP`), lokalne −Z = wyjście (`get_exit()`),
  `bottom`/`top`, `direction`, `dwell_time`, `is_at_top()`/`is_at_bottom()`. Wrogowie i łup:
  `_setup_upper_city(network)` na końcu `_setup_patrols` (po wydruku odcisku sieci Pustostanów; ziarno
  `random_seed + 1717`): wyspy sieci na placach (`inner_rect`), strażnicy `upper_guard_count` z `patrol_zone` =
  plac, drony `upper_drone_count` nad placami i dziurami; skrzynki `_place_upper_containers()` (ziarno
  `random_seed + 1818`, `UPPER_CONTAINERS` na `spots`, `SLUM_CONTAINERS` na `SlumKit.empty_spots`;
  `_add_container`/`_pick_container` biorą opcjonalne rng).
- **Tekstury** (`assets/textures/`, z `tools/textures/process_textures.py`; surowe w `docs/concepts/textures/`,
  kody promptów I1–I12): `city/`, `interior/`, `base/` = kafle 1024 px bez szwów + `_n` (normal mapa) + `_em`
  (maski okien fasad), `decals/`, `fx/` (atlasy RGBA), `sky/` (panorama 2:1), `icons/skills/<id skilla>.png`
  i `icons/items/<id>.png` (sloty `slot_<slot>`, „medkit”, „scrap”…). Dostęp: `GameTextures` (`scripts/core/game_textures.gd`):
  `skill_icon(id)`, `item_icon(id)`, `get_texture(path)`, `apply_tile(mat, "city/concrete", metry_na_kafel)` =
  albedo + normal mapa, triplanarnie w świecie (ciała bez UV). Importy: kafle VRAM + mipmapy, `_n` jako
  normal mapa, ikony bez kompresji z mipmapami. Niebo: `PanoramaSkyMaterial` z `sky/panorama_golden.jpg`,
  słońce (`DirectionalLight3D`) ustawione na słońce z panoramy.
  **Materiały miasta są w jednym miejscu**: `CityStyle` (`scripts/levels/city_style.gd`, `GrayboxCity._style`,
  kity dostają go w konstruktorze): fasady `facades[Facade.OFFICE/APARTMENT/CORPORATE]` (`facade_for(block, rng)`,
  ziarno `random_seed + 1111`), `base_facade`, `shell`, `interior`, `tunnel`, `concrete`, `base_concrete`,
  `base_floor`, `steel`, `metal`, `grating`…, materiały z UV (`trim`, `floor_paint`, `banner`, `graffiti`, `grime`,
  `pictograms`, `posters`, `billboards`, `crates`) i stałe komórek atlasów (`GRAFFITI_*`, `GRIME_*`, `PICTO_*`,
  `CRATE_*`, pasy `TRIM_*` + `trim_uv()`, `atlas_cell()`), poziom ulicy (`shacks`, `awnings`, `window_warm`, `bulb`,
  `fire`), ziemia (`asphalt` = I1d bez namalowanej linii: `remove_lane_line` w `process_textures.py tiles`,
  `sidewalk`, `yard`, `curb`, oznakowanie `paint_white`/`paint_yellow` z `decals/road_paint.png`, `street_lamp`), `neon_cyan`, `corp_emblem` (`decals/corp_emblem.png` = piktogram 12 z I7c, `process_textures.py decals`),
  `robot_armor` (strażnik na podnośniku w warsztacie bazy). Bryły bez UV mają shader
  `assets/shaders/world_surface.gdshader` (`GameTextures.world_material(ściany, kafel, góra, …)` + `set_tints`):
  zestaw tekstur wg normalnej w świecie (ściany / góra / spód), okna fasad świecą z maski `_em` (`lit_chance`,
  `emission_energy`, hash komórki), szum makro, brud od dołu (`grime_min`/`grime_height`), pionowe zacieki
  (`streaks`), `ambient_occlusion`; `side_mesh_uv` = UV z siatki (okładziny wnętrz).
  Światło i mgła: `GrayboxCity._create_environment()` (ACES, otoczenie z nieba + chłodny kolor, mgła odległości
  z perspektywą powietrzną). **Bez mgły wysokości**: w Godocie zależy tylko od wysokości piksela, więc zalewała też
  broń gracza na ulicy. Tylko w Forward+ (`RenderingServer.get_current_rendering_method() == "forward_plus"`):
  SSAO i mgła wolumetryczna (`_add_volumetric_fog`: smugi słońca `light_volumetric_fog_energy`, A3) z `FogVolume`
  „StreetFog” nad całym miastem (shader `assets/shaders/city_fog.gdshader`: kłęby z `NoiseTexture3D` niesione
  wiatrem, gęstsze nisko, zanikają do `top_height`). Na telefonie (renderer mobile) nie ma ani jednego, ani drugiego.
  Emisja a ACES: jasne nasycone kolory bieleją, więc neony mają słabszą emisję (`neon_cyan` 1,5 zamiast 3).
- `Player` (`scripts/player/player.gd`): CharacterBody3D, origin w stopach, wszystkie parametry ruchu jako `@export`.
- `GrappleHook` (`scripts/player/grapple_hook.gd`): jedna linka. Stany IDLE → FLYING → ATTACHED → RETRACTING.
  Gracz woła `tick()`, `apply_forces()` i `get_correction()` w swojej pętli fizyki (kolejność ma znaczenie).
  Linka celuje pod kątem `aim_angle_deg` od środka ekranu, a HUD rzutuje ten kierunek na ekran.
  **Wahadło**: `crouch` z zaczepioną linką w powietrzu → `Player.is_pendulum()`, `GrappleHook.held` (bez zwijania
  i przyciągania w `apply_forces`, tylko więzy długości). Kucanie: `Player.is_crouching()`, wstawanie tylko gdy
  `_blocked_above()` (`test_move` w górę) nie trafia w strop. Linie prędkości: `HUD._draw_speed_lines()`
  (`get_speed_lines_strength()`, progi `SPEED_LINES_MIN/MAX`).
- Wejście na krawędź (mantle, w `Player`): automatyczne, gdy wisimy na lince blisko kotwicy pod gzymsem
  (`mantle_hook_reach`), albo w powietrzu przy ścianie z „do przodu” (`mantle_reach`). Sonda sprawdza punkt
  0,95 m za licem ściany (za attyką), potem 0,6 m (wąskie belki). Na czas animacji
  gracz jest przesuwany wprost (bez fizyki), linki są puszczane.
- Bieg po ścianie (`Player._update_wall_run`): zaczepiona linka z kotwicą wyżej, ściana przed graczem, „do przodu”.
  Prędkość ustawiana wprost, bez grawitacji; linka skracana `GrappleHook.snap_rope()` zamiast `apply_forces()`.
  Skok = odbicie od ściany. Sterowanie w szybkim locie: `air_steer_rate` (skręt toru), `air_brake`.
- Gaz z zaczepioną linką = lot po prostej (`Player._update_zip`, `zip_speed`/`zip_accel`): bez grawitacji,
  linki tylko `snap_rope()`. Gaz bez linki = zwykły ciąg w kierunku patrzenia (`_update_boost`).
- HUD (`scripts/ui/hud.gd`) i dotyk (`scripts/ui/touch_controls.gd`) rysują się w `_draw()`, bez tekstur.
  Dotyk obraca kamerę przez `Player.add_look_input()`; reszta to akcje inputu.
- Bronie dziedziczą po `Weapon` (`scripts/weapons/weapon.gd`) i wiszą pod kamerą (`%Rifle`, `%Katana`, `%Shotgun`,
  `%Pistol`, `%Battle`, `%Dmr`, `%Sniper`; `Player.get_all_weapons()` = wszystkie: moduły i sygnały trafień). **Noszone są 4**:
  `get_weapons()` = [główna 1, katana, główna 2, pistolet] (klawisze 1–4, kółko przełącza wszystkie), główne z
  `Inventory.loadout` (`Player.get_primary(slot)`; domyślnie AR-7 + SG-12, więc indeksy 0–2 jak dawniej).
  Zmiana zestawu (`Inventory.loadout_changed`) podmienia aktywną broń na tę z tego samego slotu.
  Aktywna jest jedna (`Player.current_weapon`); tylko ona dostaje `tick()` w fizyce. HUD bierze broń palną
  z `Player.get_firearm()` (przy katanie: główna 1).
  Wirtualne: `get_fov_mult`, `get_sensitivity_mult`, `get_move_speed_mult`, `filter_damage` (blok).
- **Model karabinu w dłoni** = `RifleViewmodel` (`scripts/weapons/rifle_viewmodel.gd`, `HitscanWeapon.get_viewmodel()`):
  instancja `assets/models/weapons/rifle_ar7.glb` (prawdziwa skala, budowany skryptem `tools/blender/build_ar7.py`;
  węzły `bolt`, `dust_cover`, `magazine` + `mag_round`/`mag_indicator`, `trigger`, `selector`, `core`, znaczniki
  `muzzle`, `ejector`, `sight_eye`; w Godocie przód = -Z, zamek jedzie do tyłu w +Z). `HitscanWeapon._fire()` woła
  `on_fired(odstęp strzałów, ostatni nabój)`, `_update_viewmodel` co klatkę `animate(delta, pasek, spust, postęp
  przeładowania)`: cykl zamka, zaczep zamka po ostatnim naboju (`bolt_locked`, zwalnia go przeładowanie albo naboje),
  pokrywa okna wyrzutowego otwiera się przy pierwszym strzale, spust, nagrzewanie rdzenia, pasek na magazynku
  (czerwony ≤ 25%). Łuski karabinu: `RifleViewmodel.eject_casing(_view_space)` (lecą w przestrzeni broni,
  `CASING_*`, `clear_casings()` przy chowaniu); `Fx.casing` (cząstka w świecie) zostaje dla strzelby.
  **Przeładowanie** = `RifleReload` (`scripts/weapons/rifle_reload.gd`, ścieżki kluczy w postępie 0..1):
  TACTICAL (`reload_time`) i EMPTY (`reload_time × WeaponData.reload_empty_mult`, gdy magazynek pusty albo
  zamek na zaczepie; `HitscanWeapon.is_empty_reload()`, `get_reload_duration()`). Klucze lewej dłoni
  [czas, źródło &"handguard"/&"pouch"/&"mag"/&"knob", poza, przesunięcie, obrót°] (chwyty `MAG_HAND_L`,
  `KNOB_L`, `POUCH_L` w `RifleViewmodel`), stan magazynka (gun/hand/hidden; w dłoni ustawia go `drive_arms()`
  z rozwiązanego nadgarstka), przechył broni (`position`/`rotation` węzła modelu), narzucone położenie zamka
  i zdarzenia z dźwiękami (`mag_out`, `drop` = kopia magazynka jako `RigidBody3D` w grupie `dropped_magazine`,
  `mag_new` = pasek pokazuje nowy magazynek, `mag_in`, `bolt_pull`, `bolt_release`). Kadr ustawia `player.tscn` (węzeł Rifle):
  `hip_position`, `hip_rotation_deg`, `ads_position` (y = −`sight_eye.y`), `model_scale = 1`, `viewmodel_fov`
  (osobny FOV broni: węzeł `_view_space` ze skalą x/y = tan(fov kamery/2) / tan(vm/2)).
  Wspólna baza modeli broni = `WeaponViewmodel` (`scripts/weapons/weapon_viewmodel.gd`). **Strzelba** =
  `ShotgunViewmodel` (`assets/models/weapons/shotgun_sg12.glb`, `HitscanWeapon.get_shotgun_viewmodel()`): cykl pompki,
  `action_open`, ładowanie po naboju `ShotgunReload` (pozy palców `&"shell"`, `&"thumb_push"` w `FppArms`), kadr w węźle Shotgun.
  **Pistolet P-4** (`kind = &"pistol"`, `pistol_p4.tres`, `HitscanWeapon.get_pistol_viewmodel()`) = `PistolViewmodel`
  (`pistol_p4.glb`, `slide_locked`, chwyty `grip_r`/`support_l`) + `PistolReload` (TACTICAL/EMPTY; `_pistol_kind()`
  przelicza `_reload_kind`); `WeaponData.unlimited_reserve` = zapas bez limitu (`has_unlimited_reserve()`,
  `reserve_ammo` zwraca `UNLIMITED_RESERVE`, HUD „/ ∞”). **DM-5** (`&"dmr"`, `dmr_dm5.tres`, amunicja &"rifle") =
  `DmrViewmodel`, **SR-9** (`&"sniper"`, `sniper_sr9.tres`, amunicja &"sniper") = `SniperViewmodel` (zamek w 4 krokach,
  klapki lunety) na bazie `LongGunViewmodel` z kluczami `ReloadTrack` (`HitscanWeapon.get_long_gun_viewmodel()`):
  łuski wyrzuca model sam, `is_busy()` blokuje strzał (zamek SR-9 w ruchu, DM-5 na zaczepie), rodzaj przeładowania
  z `wants_empty_reload()`, odrzut modelu `get_kick()`/`get_kick_recovery()`, `_ads_blend` (`get_ads_blend()`) →
  `ads_amount`, FOV broni `viewmodel_fov` → `ads_viewmodel_fov` przy celowaniu, powiększenie `get_fov_mult()` =
  `get_ads_fov_mult()` modelu, przy celowaniu kołysanie/bujanie × (1 − `_ads_blend`). `HitscanWeapon.is_scoped()`:
  model i ręce ukryte, HUD bez celownika. **BR-4** (`&"battle"`, `battle_br4.tres`, amunicja &"rifle", 20 naboi,
  półautomat) = `BattleViewmodel` (`battle_br4.glb`, na bazie `DmrViewmodel`: haczyki `_model_path()`, `_bolt_travel()`,
  `_model_frames()`, `_model_tracks()`, `_on_model_ready()`…; rączka zamka `charging_handle`, kolimator `optic_lens` +
  `red_dot`, `sight_eye` = środek okienka): bez lunety (`_model_eyepiece_radius()` = 0 → `LongGunViewmodel` nie robi
  widoku lunety, `is_scoped()` zawsze false), celowanie przez kolimator z `get_ads_fov_mult()` 0,8. `WeaponData.automatic = false` = półautomat (zbocze spustu
  `_fire_was_pressed`, jak w katanie), `crit_mult` = premia za strefę krytyczną (`_crit_mult`). Kadr P-4/BR-4/DM-5/SR-9
  w węzłach `player.tscn` (wartości z modeli). `PistolPreview`/`ViewmodelPreview` zostają do zrzutów i testów modeli.
- **Ręce FPP** = `FppArms` (`scripts/weapons/fpp_arms.gd`, `HitscanWeapon.get_arms()`, dziecko `_view_space`):
  sztywne człony z `assets/models/characters/fpp_arms.glb` (skrypt `tools/blender/build_arms.py`: rękaw B1,
  rękawica E8; węzły `upper_s`, `fore_s`, `hand_s`, palce `{thumb,index,middle,ring,pinky}_{1..3}_s`, s = r/l,
  lewa strona = lustro prawej). `solve(prawy, lewy, delta)` = analityczne IK ramienia (barki `SHOULDER_*`,
  łokcie wg `POLE_*`, bark idzie za ręką poza zasięgiem), nadgarstek: -Z = palce, +Y = grzbiet. Palce: pozy
  `POSES` (zgięcie 3 członów + odwiedzenie), `set_pose(strona, poza)` z płynnym przejściem. Chwyty na broni:
  `RifleViewmodel.get_hand_anchor()` (`GRIP_R`, `HANDGUARD_L` = [środek dłoni, palce, grzbiet] →
  `FppArms.wrist_from_palm`), `drive_arms()` co klatkę po ustawieniu modelu.
- `HitscanWeapon` (karabin, dane `WeaponData` w `resources/weapons/rifle_ar7.tres`) woła `Player.apply_recoil()`
  i `add_trauma()`. Promień strzału: maska `world | hitbox`, `collide_with_areas = true`.
  Ta sama klasa to **strzelba** (`kind = &"shotgun"`, `resources/weapons/shotgun_sg12.tres`): `WeaponData.pellets`
  promieni w stożku rozrzutu, obrażenia × `get_falloff_mult(dystans)`, `reload_per_round` (po jednym naboju,
  strzał przerywa), `air_knockback` (strzał w powietrzu odpycha gracza do tyłu), `ammo_type` (&"rifle"/&"shells")
  wybiera zapas w `Inventory`. Liczby obrażeń śrutu sumuje `Fx.begin_number_batch()`/`end_number_batch()`.
- `MeleeWeapon` (katana, dane `MeleeData` w `resources/weapons/katana.tres`): kombinacja 3 cięć,
  trafienie kulą przed kamerą w część wroga najbliższą celownikowi, doskok (`Player.apply_lunge()`),
  premia za prędkość, blok pod `aim`. Pozy ostrza opisane wektorami (dłoń, kierunek ostrza, krawędź).
  **Parada**: podniesienie bloku otwiera okno `parry_window` (odnowienie `parry_cooldown`, `is_parrying()`);
  `Player.take_damage(amount, from, source)` → `Weapon.filter_damage(amount, from, source)` — trafienie ze
  źródłem (`Enemy._shoot`, ugryzienie psa) w oknie = 0 obrażeń, sygnał `parried`, `Enemy.parry_reflects()`
  (strzał wraca: `_reflect_shot`) i `Enemy.on_parried(stagger)` (pies: odrzut + RECOVER). Bez źródła (wybuchy) nie da się.
  Model w dłoni = `KatanaViewmodel` (`scripts/weapons/katana_viewmodel.gd`, `katana.glb`, ręce `FppArms` na rękojeści,
  `_view_space` z `viewmodel_fov`): pozy [chwyt, ostrze, krawędź], klucze `SLASH_KEYS`/`AIR_KEYS`/`RIPOSTE_KEYS`, blok =
  lewa dłoń na grzbiecie, `on_thrown`/`on_caught`; `MeleeWeapon` ustawia `vm.mode`, woła `animate()` i `drive_arms()`.
  Ślad = wstęga `blade_base`→`blade_tip`; `SLASHES` trzyma już tylko kierunki cięć. `KatanaThrow` używa tego samego glb.
  **Cięcie w locie**: `can_air_slash()` (w powietrzu, linka albo `air_slash_min_speed`) → `_start_air_slash()`,
  co klatkę `_air_sweep()` (kula `air_slash_radius` wokół gracza, każdy wróg raz, `_air_hit`).
- Wrogowie dziedziczą po `Enemy` (`scripts/enemies/enemy.gd`, CharacterBody3D w grupie `enemies`): części
  `EnemyPart` (Area3D na warstwie `hitbox`), zdrowie, wzrok, ostrzeżenie okiem + seria, eksplozja przy śmierci
  (`EventBus.enemy_killed`), odradzanie, własna `loot_table`. Podklasy budują ciało w `_build_body()` (`_add_part`,
  `_add_mesh`) i nadpisują haczyki `_part_kills`, `_on_part_broken`, `_on_died`, `_on_respawn`, `_can_fire`,
  `get_aim_point`, `_on_calm`. **Modele z Blendera**: `_load_model(ścieżka .glb)` + `_attach_model_node(model, nazwa,
  część, ciemny)` (węzeł modelu nazwany jak część trafia do `part.visual`; siatki w układzie wroga: metry, stopy = 0,
  w Blenderze przód = +Y, co w Godocie daje -Z; materiały `body*`/`dark*`/`glow*` → materiał części / ciemny / oko),
  `_model_point` = pusty obiekt jako punkt (np. lufa); instancję modelu po przeniesieniu węzłów zwolnić (`free()`). Modele wszystkich wrogów, rakiety mecha i rdzenia danych
  są z Blendera (`tools/blender/build_*.py`); kończyny animuje analityczne IK `EnemyLimbIK` (`scripts/enemies/enemy_limb_ik.gd`). Wzrok: `sight_range` (wykrycie), `track_range` (zaalarmowany), `forget_time`;
  `_player_safe()` (gracz w bazie albo martwy) → `_calm()`, więc baza jest bezpieczną strefą. Broń woła `EnemyPart.apply_hit()` → `HitResult`; odpadające części → `Fx.debris()`.
  - `GuardEnemy` (`scenes/enemies/guard.tscn`): głowa = krytyk (odstrzelenie zabija), prawe ramię = broń.
    Stany `State`: PATROL (chodzi po sieci do losowych punktów w `patrol_radius`, także kładkami i schodami) →
    po wykryciu MOVE_TO_COVER → HIDE (za niską osłoną kuca, `crouch_depth`) → PEEK (wstaje albo wychodzi na
    sąsiedni punkt z widokiem, seria) → HIDE…; bez osłony EXPOSED. Bez sieci: stary ruch w `patrol_bounds`.
  - `PatrolNetwork` (`scripts/enemies/patrol_network.gd`): siatka punktów co 2,5 m na dachach dla wrogów
    (fizyka: podłoga, miejsce na kapsułę, wolne przejście `cast_motion`), łącza po kładkach dach–dach i schodach
    (`add_link`), `AStar3D`, osłony w 8 kierunkach (LOW = zasłania na 0,9 m, HIGH = też na 1,55 m), rezerwacja
    osłon (`claim`). Buduje ją `GrayboxCity._setup_patrols()` po 2 klatkach fizyki (`patrol_network_ready`) i
    daje strażnikom (`GuardEnemy.set_network`); strażnicy ze zleceń biorą ją z miasta (grupa `city`).
  - `TurretEnemy` (`scenes/enemies/turret.tscn`, `turret_loot.tres`): stoi w narożniku dachu, głowica (`_head`,
    `_barrel_pivot`) obraca się z `yaw_speed`/`pitch_speed`, seria tylko w stożku `fire_cone_deg` wzdłuż lufy
    (`Enemy._shot_direction()`), laser podczas ostrzeżenia. Części: tarcza z przodu (chroni sensor od frontu),
    lufa = broń, sensor na grzbiecie = krytyk. Spawn `GrayboxCity._spawn_turrets()` (`turret_count`, ziarno `+ 707`).
  - `HoundEnemy` (`scenes/enemies/hound.tscn`, `hound_loot.tres`): czworonóg bez broni, `State` PATROL → CHASE
    (ścieżka do punktu sieci pod graczem co `repath_time`) / WAIT (gracz poza siecią) → WINDUP → LEAP (ugryzienie
    `bite_damage`) → RECOVER; alarmuje stado (`Enemy.alert()`), nogi spowalniają (`LEG_SPEED`, bez 2 nóg nie skacze),
    głowa = krytyk, spadnięcie z dachu = śmierć. Stada spawnuje `_spawn_hounds()` po zbudowaniu sieci (`hound_packs`,
    ziarno `+ 808`). Ruch po sieci (strażnik i pies) prowadzi `PathFollower` (`scripts/enemies/path_follower.gd`).
    Wieżyczki i psy stoją co najmniej `enemy_safe_radius + heavy_enemy_margin` od bazy.
  - `MechEnemy` (`scenes/enemies/mech.tscn`, `mech_loot.tres`, `LootTable.min_rarity` = „rare”): ciężki mech
    pilnujący jednego dużego dachu (`arena`, `set_network(network, roof)`; ścieżki tylko po punktach tego dachu).
    `State` PATROL → COMBAT (obrót korpusu `turn_speed`, karabin w stożku `gun_cone_deg`, gdy gracz zniknie —
    podchodzi po dachu) → STOMP (gracz bliżej niż `stomp_trigger_range`: przysiad, fala, odrzut). Rakiety:
    odliczanie → ładowanie z kręgami na ziemi (`_markers`, śledzą gracza do 65% ładowania) → salwa `MechRocket`
    (`scripts/enemies/mech_rocket.gd`: lot po łuku Béziera, wybuch obszarowy, usuwa swój krąg). Części: płyty
    `plate_front/l/r` (×0,3, zasłaniają rdzeń), `core` (krytyk, zabija), `vent` z tyłu (krytyk ×2, nie do
    zniszczenia), `sensor` (→ `blind`), `arm_r` (karabin), `pod` (→ bez rakiet; podczas ładowania wybucha i rani
    mecha), `leg_l/r` (→ `crippled`, klęka), `arm_l` i `pelvis` (×0,5, nie do zniszczenia); strefy rąk i nóg idą za animacją. Spawn `_spawn_mechs()` po sieci (`mech_count`, `mech_min_roof`,
    `mech_spacing`, ziarno `+ 1010`). HUD: pasek zdrowia walczącego mecha (`_draw_boss_bar`).
  - **Strażnicy we wnętrzach**: sieć ma też podłogi pięter `floors` (ROOM i TUNNEL; parapet okna = osłona LOW),
    łącza przez każde drzwi (poza balkonowymi) i po wszystkich kładkach (także „door”).
    `_spawn_interior_guards()` (`interior_guard_count`, ziarno `+ 909`) stawia strażników w pomieszczeniach
    z wyjściem drzwiami; `GuardEnemy.patrol_zone` (AABB) ogranicza patrol do piętra, walka może wyprowadzić na zewnątrz.
  - **Strefa bez wrogów**: `GrayboxCity.enemy_safe_radius` (55 m od środka bazy, `in_safe_zone()`) + dach przed
    bramą — bez spawnu strażników, punktów sieci i celów zleceń (`_enemy_areas()`).
  - **Posterunki (dzielnica „Pustostany”, koncept J14)**: `GrayboxCity._plan_outposts()` (ziarno `random_seed + 1313`,
    `outpost_count` 4, `outpost_spacing`, `outpost_min/max_distance` od bazy; dachy brył bez bazy, bramy i węzłów,
    ≤ `walkway_max_roof`, `OutpostKit.fits`; pierwszeństwo dachy z kładkami) przed `_build_roofs`, który na takim dachu
    zamiast modułów i rekwizytów woła `OutpostKit.build(area, do_bazy, rng)` (`scripts/levels/outpost_kit.gd`: układ
    lokalny, −z = przód do bazy; wieża strażnicza z reflektorem, maszt łączności, 2 moduły `outpost_panel` z
    cyjanową listwą i emblematem, lądowisko dronów, otwarty kontener `outpost_container`, zapory i worki `sandbag`
    jako niskie osłony, maszty z reflektorami; wszystko rezerwuje `RoofArea`). Plan = miejsca wieżyczek, dronów,
    skrzynek i świateł. Węzeł `Outpost` (`scripts/enemies/outpost.gd`, grupa `outpost`, liczby `OutpostData` w
    `resources/enemies/outpost.tres`) powstaje w `_setup_patrols` (`_spawn_outposts`, po sieci): `spawn_garrison`
    (wieżyczki z planu, strażnicy na punktach sieci dachu z `patrol_zone` = dach, dron nad lądowiskiem, czasem psy;
    wszyscy `respawn_time = 0`), stany CALM → ALARM (dowolny członek `is_alert` → `alert()` całej załogi, wygasa po
    `calm_time`) → CAPTURED (wszyscy martwi: XP, wpływy, kredyty, `unlock()` skrzynek; po `recapture_time`, gdy gracz
    dalej niż `recapture_min_distance`: `Enemy.revive()` i `reset()` skrzynek). Alarm wzywa posiłki: najbliższy
    niezdobyty posterunek w `reinforce_range` → `send_reinforcements` (drony z `DroneEnemy.patrol_home` = nad
    alarmującym, szybki przelot `TRANSIT_DISTANCE`). Sygnały `EventBus.outpost_alarmed/reinforced/captured/recaptured`;
    HUD: znaczniki w `marker_range` (`_draw_outposts`), komunikaty, nazwa dzielnicy `GrayboxCity.district_name` na
    starcie (`_draw_district`). `_enemy_areas(max_top, with_outposts = false)`: dachy posterunków są w sieci, ale nie
    dla strażników poza nimi, mechów, wieżyczek ani celów zleceń; psy omijają je (`_near_outpost`). Między
    posterunkami jest spokojniej: `guard_count` 4 (rozstaw `guard_spacing`), `interior_guard_count` 4,
    `turret_count` 0, `hound_packs` 2, `drone_count` 3.
  - **Skrzynki z łupem (J15)**: `ContainerData` (`scripts/loot/container_data.gd`, `resources/containers/*.tres`:
    model, zamek `Lock` NONE/KEYCARD/HACK/CAPTURE, `open_time`, `loot_table` (`resources/loot_tables/container_*.tres`),
    kredyty, szanse na apteczkę/kanister, `refill_time`, oś i kąty wieka, `size`, `mount_height` = na ścianie, tył
    w z = 0) + `LootContainer` (`scripts/loot/loot_container.gd`, StaticBody3D na warstwach world|interactable, grupa
    `loot_container`): model z `assets/models/props/loot_containers.glb` (`tools/blender/build_containers.py`;
    węzły `<model>_body/_lid/_lid2/_loot`, siatki wczytywane raz), `find_target(tree)` = skrzynka przed graczem
    (jedna na klatkę fizyki), trzymanie `interact` przez `open_time` → `_open()` (łup przez `LootDropper.find()`
    przed skrzynią, kredyty i `Inventory.add_consumables`, przepustka `Inventory.spend_keycard()`, włamanie HACK
    alarmuje wrogów w `alert_radius`), sygnał `EventBus.container_opened`. Rozmieszczenie (ziarno `+ 1414`):
    `_place_roof_containers` (`roof_containers`, `RoofArea`), `_place_street_containers` (`StreetKit.empty_spots`),
    `_place_interior_containers` (pokoje z sieci, bez kryjówek), na posterunkach miejsca z planu
    (`OUTPOST_CONTAINERS`: skrzynie, sejf na przepustkę, sejf ścienny, apteczka, skrzynia i szafa korporacji z
    zamkiem CAPTURE). `ContractManager` nie przyjmuje sygnału na F, gdy celujemy w skrzynkę; HUD
    `_draw_container_prompt` (podpowiedź, pierścień postępu), dotyk: przycisk OTWÓRZ.
  - `DroneEnemy` (`scenes/enemies/drone.tscn`): `MOTION_MODE_FLOATING`, tryby PATROL → COMBAT (krąży nad graczem
    i strzela) → KAMIKAZE (po utracie działka) / CRASHING (po utracie wirnika; wybucha przy uderzeniu).
    Sensor = krytyk. Brzęczenie wirników to zapętlony `drone_hum.wav` (`loop_mode` w `.import`).
- `Fx` (`scripts/core/fx.gd`): statyczne efekty jednorazowe (dźwięk, smugi, iskry, dziury, łuski, liczby obrażeń,
  hitstop). **Tempo czasu ustawia tylko `Fx`**: `set_slow_motion(scale)`/`get_slow_motion()` (bazowe spowolnienie,
  dźwięk `AudioServer.playback_speed_scale`), `hitstop()` wraca do niego, a nie do 1. Dźwięki generuje `tools/audio/synth_sfx.py` (numpy) do `assets/audio/sfx/`.
- `HealthComponent` (`scripts/core/health_component.gd`): zdrowie z regeneracją; gracz ma `%Health`.
- `EnergyShield` (`scripts/player/energy_shield.gd`, tworzona w `Player._ready`, `Player.shield`): pula przed
  zdrowiem. `Player.take_damage`: blok broni → `shield.absorb()` (część `absorb_fraction`, max 95%) → reszta
  w zdrowie; `Player.damaged` niesie już tylko obrażenia zdrowia. Odnowa po `recharge_delay` z `recharge_rate`.
  Dane `ShieldData` (`resources/items/energy_shield.tres`); moduły rodzaju `EnergyShield.KIND` (&"shield",
  sloty emitter/capacitor/regulator, cechy `shield_*`) nakłada `shield.apply_mods()` jak przy broni.
  Sygnały `hit`/`broken`/`recharged` (HUD: pasek, błysk). Testy, które sprawdzają obrażenia gracza, liczą
  zdrowie + tarczę.
- Łup (`scripts/loot/`): dane w `resources/loot/loot_catalog.tres` (`LootCatalog`: sloty broni, `AffixData`,
  `RarityData`) i `resources/loot_tables/` (`guard_loot.tres`, `drone_loot.tres`). `ModGenerator` (czysty kod) losuje `ModItem`
  i nakłada cechy na kopię `WeaponData`/`MeleeData` (procenty mnożą wskazane właściwości).
  `Weapon.apply_mods()` przelicza broń, gdy `Inventory.equipped_changed`.
  `LootDropper` (węzeł w poziomie) słucha `EventBus.enemy_killed` i rzuca `LootPickup` (RigidBody3D, warstwa `loot`).
  `ExtractionPoint` (Area3D, warstwa `trigger`, grupa `extraction`) = hala bazy oporu: dostarcza łup;
  `get_marker_position()` = znacznik „BAZA” na HUD (przy napisie). Napis „BAZA OPORU” ukrytej bazy wisi na plandece
  nad bramą (`label_facing` = na stałe przodem na zewnątrz, jednostronny: z hali go nie widać). Śmierć: `Inventory.lose_carried()` emituje `carried_dropped`,
  `LootDropper` stawia `LootCache` (`scripts/loot/loot_cache.gd`, grupa `loot_cache`, najwyżej jedna) w
  `Player.get_safe_position()` (ostatnia pozycja na podłodze); podejście → `Inventory.recover()`.
  Upadek poniżej `Player.fall_death_y` = śmierć (`HealthComponent.kill()`), nie teleport.
  Warsztat `scenes/ui/workshop.tscn` (zwykłe kontrolki, pauzuje grę, `PROCESS_MODE_ALWAYS`): wybór modułu
  (slot albo schowek) → panel z porównaniem (`_compare_lines`) i akcjami za złom.
  **Złom = sprzęt (warsztat), kredyty = ludzie i usługi (handlarz, ruch oporu).** Ceny warsztatu: `CraftingData`
  (`resources/loot/crafting.tres`). `ModItem.level` (+1…+5, `get_value(entry)` = wartość × `get_level_mult`;
  zawsze używaj jej zamiast `entry["value"]`), `reforges`, `invested_scrap` (zapisywane). Logika w `Inventory`:
  `upgrade_mod`, `reforge_mod(mod, index)` (`ModGenerator.reforge`, pula bez cech, które moduł ma),
  `dismantle_mod` (tylko schowek); sygnał `mod_crafted`. `ModGenerator.affix_totals()` = suma cech modułów.
- Zlecenia (`scripts/contracts/`): typy to `ContractTypeData` w `resources/contracts/` (elite, sabotage, data, race).
  `ContractGenerator` (czysty kod) losuje `Contract` (dach-cel, nagroda: moduł o z góry wylosowanej rzadkości
  + złom + kredyty, trasa wyścigu). `ContractManager` (węzeł poziomu „Contracts”, grupa `contracts`): tablica
  3 ofert (zakładka ZLECENIA w warsztacie), sygnały w mieście co 60–120 s (`interact` poza bazą przyjmuje),
  jedno aktywne zlecenie, spawny celów (`TransmitterEnemy`, `DataCore`, `RaceCheckpoint`, elita przez
  `Enemy.make_elite()`), nagroda do niesionego łupu, porażka przy `EventBus.player_died`. Zdarzenia przez
  `EventBus.contract_*`. HUD rysuje status i znacznik celu (`_draw_world_marker`).
- Kredyty: `Inventory.carried_credits` / `stash_credits` (jak złom: przepadają po śmierci, zapis `stash_credits`).
- Handlarz (`scripts/shop/`): dane `ShopData` + `ShopUpgradeData` + `ShopWeaponData` w `resources/shop/shop.tres`
  (ceny, limity, ulepszenia, bronie na stałe: BR-4 150 kr, DM-5 250 kr, SR-9 450 kr).
  **Arsenał** w `Inventory`: `owned_weapons` (kupione, zapis „owned_weapons”; `owns_weapon(kind)` = poza ofertą
  handlarza zawsze true), `buy_weapon`, `loadout` (2 bronie główne z `PRIMARY_KINDS`, zapis „loadout”, stary zapis =
  `DEFAULT_LOADOUT`), `set_primary(slot, kind)` (tylko `in_base`, czyli baza albo kryjówka; zamiana miejscami; niekupioną broń
  `LoadoutPanel` kupuje od razu i wkłada do slotu kolumny),
  `loadout_block_reason`, sygnały `weapons_changed`/`loadout_changed`. `get_loot_kinds()` = rodzaje modułów do
  losowania (bez niekupionych broni) → ostatni argument `ModGenerator.roll(..., kinds)` w dropperze, ofercie
  i nagrodach zleceń. Zakładka ARSENAŁ = `LoadoutPanel` (`scripts/ui/loadout_panel.gd`; widoczna też w kryjówce).
  Cała logika handlu w `Inventory` (`buy_*`, `sell_*`, `use_medkit/use_gas_can`, `buy_upgrade`, `shop_offer`;
  każda transakcja → `Inventory.shop_changed` + autozapis). Płaci się tylko `stash_credits`.
  `Merchant` (StaticBody3D, grupa `merchant`, `Merchant.find_near()`) stoi przy kontenerze w hali bazy; okno bazy (`workshop.gd`,
  tytuł „BAZA OPORU”) ma zakładkę HANDLARZ = `ShopPanel` i otwiera się na niej przy handlarzu (`open_shop()`).
  Wspólny wygląd okien: `UiStyle` (`scripts/ui/ui_style.gd`).
  Stałe ulepszenia: `Inventory.get_stat_bonus(stat)` (`max_health`, `gas_max`, `ammo_cap`); gracz przelicza je
  w `Player._apply_upgrades()` na `shop_changed`.
- **Ruch oporu** (`scripts/resistance/`, dane `ResistanceData` + `ResistanceProjectData` w
  `resources/resistance/resistance.tres`). Stan i logika w `Inventory`: `influence` (`get_influence_level()`,
  `add_influence`, `get_delivery_influence`; źródła: `deliver()`, `EventBus.contract_completed`,
  `LootTable.influence` przy `enemy_killed`), `projects` (`get_project_level`, `buy_project`,
  `project_block_reason`), przepustki `carried_keycards`/`stash_keycards` (`add_keycards`, niesione jak złom:
  `carried_dropped`/`recover`/`LootCache.keycards`; `LootTable.keycard_chance`, `ContractTypeData.reward_keycards`,
  `LootPickup.keycards`), kryjówki `safehouses` (indeksy; `unlock_safehouse`, `safehouse_block_reason`),
  zbieracz `collector_job` (`dispatch_collector` przez `LootCache.send_collector()`, odliczanie w
  `Inventory._process`, `collector_returned`). Sygnały `influence_gained`, `resistance_changed`.
  `Safehouse` (`scripts/resistance/safehouse.gd`, Area3D, grupa `safehouse`, `find_all`/`find_current`):
  stawia je `GrayboxCity._place_safehouses()` w pomieszczeniach z `_network_rooms()` (bez losowania, coraz
  dalej od bazy, `safehouse_count`, `safehouse_spacing`; piętra bez strażników). Otwarta =
  `Inventory.set_in_base(true, true)` (`in_safehouse`): dostawa łupu, spokój wrogów, okno bazy w trybie
  `open_supplies()` (`ShopPanel.supplies_only`). `Player.get_respawn_transform()` = najbliższa otwarta
  kryjówka albo baza. Zakładka RUCH OPORU = `ResistancePanel` (`scripts/ui/resistance_panel.gd`).
  Sieć informatorów: `ContractManager.get_board_size()`, `_signal_mult()`, `rarity_bonus` w
  `ContractGenerator.make`, znaczniki mechów w HUD.
- **Drzewko rozwoju** (`scripts/skills/`, dane `SkillTreeData` + `SkillData` w `resources/skills/skill_tree.tres`):
  4 ścieżki (`SkillTreeData.PATHS`: &"gun", &"melee", &"psi", &"mobility"), progi `tier` 1–4 otwierane punktami
  wydanymi w ścieżce (`tier_requirements` 0/5/10/15), perk = poziomy 1–3 z `values` (znaczenie zna kod, który pyta
  `Inventory.get_skill_value(id)` / `get_skill_level(id)`). `SkillData.available = false` = „wkrótce” (widoczny,
  nie do kupienia). Stan w `Inventory`: `xp` (nie przepada), `skills` (id → poziom), `get_level()`
  (krzywa `xp_base · L^xp_exponent`), `get_skill_points()` (poziom − 1 − wydane), `skill_block_reason`/`buy_skill`,
  `respec()` za kredyty (`get_respec_price`); sygnały `xp_gained(amount, level_up)`, `skills_changed`; zapis „xp”, „skills”.
  XP: zabicie (`LootTable.xp`, bez tabeli `default_kill_xp`, elita × `elite_xp_mult`), zlecenie (`contract_xp`),
  dostawa (`mod_xp` wg rzadkości + złom / `scrap_per_xp`). Zakładka ROZWÓJ = `SkillPanel` (`scripts/ui/skill_panel.gd`,
  `workshop.open_skills()`); HUD: pasek XP na dole (`_draw_xp_bar`), toast awansu.
  Perki etapu 1: `gun_thrifty` (`HitscanWeapon._fire`: szansa bez zużycia naboju), `gun_quick_hand` (zabicie →
  `_quick_reload()`; wartość = ile ostatnich naboi bije × `QUICK_HAND_DAMAGE_MULT`), `gun_hunter_sense`
  (`HitscanWeapon.get_hunter_sense_range()`, HUD `_draw_hunter_sense`), `melee_long_lunge` (`_try_lunge`),
  `melee_steel_wall` (`filter_damage`: niższy mnożnik bloku, od poz. 2 szerszy łuk), `melee_riposte` (po paradzie
  `has_riposte()` przez `RIPOSTE_WINDOW`; cięcie bez zamachu, gdy nie ma doskoku, × wartość, `apply_hit(..., force_crit)`,
  sygnał `riposte_landed`).
  Próg II broni palnej: lot kuli to `HitscanWeapon._trace()` (jedna kula/śrucina, wszystkie efekty i ślad).
  `gun_piercing`: do `PIERCE_MAX` przebić części (RID części do `exclude`) albo osłony nie grubszej niż
  `PIERCE_WALL_THICKNESS` (`_wall_exit`: promień wstecz z głębi ściany), obrażenia × wartość perku na przebicie.
  `gun_ricochet`: raz na strzał (`_shot_ricochet_done`) `_ricochet()` od ściany w najbliższego widocznego wroga
  w zasięgu = wartość, × `RICOCHET_DAMAGE_MULT`. `gun_weak_points`: `EnemyPart.detach()` żywego wroga woła
  `_expose()` (strefa `EXPOSED_SCALE` z pomarańczową kulą, `exposed`), trafienie = krytyk × wartość prosto
  w zdrowie; `Enemy._die` zamyka wnętrza (`EnemyPart.seal()`).
  Próg II walki wręcz (`MeleeWeapon`): zbocze ognia wykrywa `_fire_was_pressed` (nie `just_pressed`: dotyk i testy
  wciskają poza klatką fizyki), kliknięcie trafia do bufora `_fire_queue`. kombinacja zawsze tylko z kliknięć
  (`_update_fire`); `melee_charged`: trzymanie po cięciu ładuje (`_charge_t`, `CHARGE_MIN`/`CHARGE_TIME`,
  `get_charge_ratio()`, poza `CHARGE_POSE`, ruch × `CHARGE_MOVE_MULT`, blok przerywa), puszczenie = `_release_charge()`
  (cięcie `CHARGED_SLASH` z doskokiem, × do wartości perku, `CHARGE_PART_MULT`, `apply_hit(..., min_mult = 1)` =
  płyty pancerza nie osłabiają). Każde trafienie katany idzie przez `_cut()`: `melee_execute` →
  `Enemy.can_be_executed(próg)` (rozbrojony albo zdrowie ≤ wartość; mech i nadajnik tylko zdrowie) = cięcie
  zabiera `get_health()`, `_on_executed` zwraca `EXECUTE_GAS` i `EXECUTE_SHIELD_FRACTION` tarczy
  (`EnergyShield.restore`), sygnał `executed`; HUD `_draw_execution_marks` (`get_execution_targets()`).
  `melee_chain`: zabicie → `_chain_left` (`CHAIN_WINDOW`, `has_chain()`), następny doskok w `_try_lunge` sięga do
  wartości perku w stożku `CHAIN_CONE_DEG` (cel spoza zwykłego zasięgu musi być widoczny), kamera obraca się do
  celu (`_turn_to_chain_target`). Cięcie z doskokiem trafia dopiero po dolocie (`Player.is_lunging()`).
  **Psionika**: `PsiAbilities` (`scripts/player/psi_abilities.gd`, tworzona w `Player._ready`, `Player.psi`):
  psi-energia (`energy`, odnowa po `regen_delay`, premia za `enemy_killed`), odnowienia, akcje `ability_1`/`ability_2`
  → `use_slot()` → `use(id)` (`get_block_reason`, sygnały `ability_used`/`ability_failed`). Liczby w `PsiData`
  (`resources/skills/psi.tres`), poziom perku = mnożnik/wartość. Sloty: `Inventory.ability_slots` (`get_ability`,
  `set_ability` z zamianą, nowa aktywna zdolność trafia do wolnego slotu; zapis „ability_slots”, reset je czyści).
  `psi_push` = fala w stożku → `Enemy.apply_push(impulse, stun, damage)`: wróg leci bez AI (`_update_knockback()`,
  wołane na początku `_physics_process` podklas), spadek > `KNOCKBACK_FALL_DEATH` = śmierć; `knockback_resist`
  (wieżyczka i nadajnik 1, mech 0,75). `psi_antigrav_jump` = prędkość w górę. `psi_light_bend` = `Enemy.get_sight_range()`.
  HUD: pasek psi i sloty (`_draw_psi`), dotyk: przyciski PSI 1/2, okno ROZWÓJ: przyciski slotów przy zdolności.
  Przyciski slotów: zbocze z `is_action_pressed` (`_prev_pressed`). **Trzymane zdolności** (`PsiAbilities.HELD`):
  `_active`/`_active_slot`, koszt na start + `*_drain`/s, koniec po puszczeniu, braku energii albo `*_max_time`
  → `release_active()` (efekt, odnowienie, sygnał `ability_released`); `reset()` przerywa bez efektu.
  Próg II: `psi_telekinesis` (`_find_tk_target`: najbliżej celownika w `tk_aim_cone_deg`, widoczny, odporność
  na odrzut ≤ `tk_max_resist`, inaczej „za ciężki”) → `Enemy.grab()`/`set_hold_point()`/`throw()`: trzymany wróg
  w `_update_knockback` dąży do punktu przed kamerą; rzucony ma maskę 1|4, uderzenie (`_check_throw_impact`,
  podłoga liczy się pionowo) rani o prędkość × `tk_impact_per_speed`, trafiony wróg dostaje `apply_push`.
  `psi_decoy` = `PsiDecoy` (`scripts/player/psi_decoy.gd`, grupa `psi_decoy`): `Enemy._update_sight` najpierw
  szuka wabika (`PsiDecoy.find_for`, `_decoy`), a podklasy celują/gonią przez `_target_pos()`/`_target_eye()`/
  `_target_velocity()` (obrażenia od wybuchów, tupnięcia i ugryzienia bez wabika dalej liczą gracza);
  `Enemy._shoot` sprawdza `PsiDecoy.segment_hit`, wybuchy `PsiDecoy.damage_near`. `psi_barrier`: półkula
  przy kamerze; `Enemy._shoot` → `PsiAbilities.catch_shot()` (przecięcie odcinka strzału ze sferą
  `barrier_radius` w łuku `barrier_arc_deg`) zawiesza pocisk jako kulkę, puszczenie odsyła je `_return_shot`
  (strzelec albo najbliższy wróg) × wartość perku.
  **Mobilność** (w `Player`, grupa eksportów „Skill moves”): `mob_long_rope` (`_apply_skills()`: `max_range` linek
  na `skills_changed`), `mob_gas_dash` (`_update_dash`: drugie wciśnięcie gazu w `dash_window` w powietrzu),
  `mob_slide` (`_update_slide`, `is_sliding()`: kucanie przy `slide_min_speed` albo lądowanie z kucaniem).
  Próg II: przyciski linek i kucanie w powietrzu = zbocza z `is_action_pressed` (`_hook_was_pressed`,
  `_crouch_was_pressed`). `mob_slingshot`: puszczenie zaczepionej linki, gdy `is_slingshot_ready()` (kąt od pionu
  ≥ `slingshot_min_angle_deg`, lot od kotwicy na zewnątrz, nie w dół) → `_slingshot()` (+ wartość m/s, wybicie,
  `slingshot_cooldown`, sygnał `slingshot_fired`; HUD napis „PROCA”). `mob_double_hooks`: `GrappleHook.instant_refire`
  i `flight_mult` (z `_apply_skills`); bez perku `fire()` przy wracającym haku zapamiętuje strzał (`is_fire_queued()`),
  który wylatuje po powrocie. Hak zawsze startuje z biodra. `mob_parkour` (`_update_parkour`, `_start_parkour`,
  `is_parkouring()`): bez linki, raz na lot (`_parkour_used`), promień w przód = bieg w górę (`parkour_up_speed`),
  promień w bok przy `parkour_side_min_speed` = bieg wzdłuż ściany; ustawia `_wall_running` (bez grawitacji), skok =
  odbicie. `mob_ground_pound` (`_update_ground_pound`, `is_pounding()`): zbocze kucania w locie bez linki, ziemia
  dalej niż `pound_min_height` → pikowanie `pound_dive_speed`; lądowanie → `_pound_impact()`: `Enemy.apply_push` w
  promieniu = wartość (|dy| < 2,5), obrażenia z wysokości (`pound_damage_per_m`, `pound_min/max_damage`), pierścień
  `_show_pound_ring`, sygnał `ground_pounded(height, hits)`.
  **Próg III**: `gun_dead_eye` (`Player._update_dead_eye`, `is_dead_eye()`, `get_dead_eye_strength()`, sygnał
  `dead_eye_changed`): trzymane `aim` z `HitscanWeapon` w locie (od poz. 2 na ziemi przez `DEAD_EYE_GROUND_TIME`
  na jedno celowanie) → `Fx.set_slow_motion(wartość)`, gaz `dead_eye_gas_drain` na sekundę rzeczywistą
  (delta fizyki jest już przeskalowana: realna = delta / `Engine.time_scale`), start od `dead_eye_min_gas`;
  śmierć, respawn i `_exit_tree` → `_reset_dead_eye()`. HUD `_draw_dead_eye` (winieta, napis).
  `melee_throw` (`MeleeWeapon`: zbocze `reload` → `_throw()`, `is_thrown()`, `can_throw()`, sygnały `thrown`/
  `throw_caught`): `KatanaThrow` (`scripts/weapons/katana_throw.gd`, w `Fx.container()`) leci `THROW_SPEED` do
  `THROW_RANGE[poziom]` albo ściany, wraca do `get_catch_point()` (bezpiecznik `MAX_BACK_TIME`), kula `HIT_RADIUS`
  tnie każdą część raz na odcinek → `throw_hit()` → `_cut()` (× wartość, części × `THROW_PART_MULT`). W locie
  katana nie tnie i nie blokuje; ponowne R = `recall()`. HUD: „[R] PRZYWOŁAJ OSTRZE”.
  Próg III psioniki: `psi_black_hole` = `PsiBlackHole` (`scripts/player/psi_black_hole.gd`, w `Fx.container()`,
  stawia `_place_black_hole`: promień pod celownikiem, `BLACK_HOLE_HEIGHT` nad podłogą): co klatkę
  `Enemy.apply_pull(pull, stun, damage)` (lot bez AI jak odrzut, ale wysokość upadku od miejsca złapania;
  pole znosi grawitację), co `bh_tick` obrażenia, po `bh_duration` `_collapse()` = `apply_push` na zewnątrz,
  sygnał `collapsed(hits)`. `psi_hijack`: `Enemy.can_be_hijacked()` (wieżyczka z lufą, dron w PATROL/COMBAT),
  `hijack(duration)` → `_update_sight` woła `_update_hijack` (cel `_ally_target` = najbliższy widoczny wróg co
  `HIJACK_RETARGET`; `_target_pos/_eye/_velocity` celują w niego), `_shoot` → `_shoot_ally()` (maska 1|8,
  części innych wrogów × `hijack_damage_mult`, gracza nigdy), koniec czasu → `_overload()` (wybuch, `_die`
  = łup i XP). `PsiAbilities.get_hijacked()`; HUD `_draw_psi_effects` (znacznik z czasem, krzyżyk na celu).
  `psi_gravity_walk`: buff `PsiAbilities.is_gravity_walk()` (`_gravity_left`) → `Player._update_wall_walk`
  (przed biegiem po ścianie; `is_wall_walking()`, `get_wall_walk_normal()`): „do przodu” przy ścianie przykleja,
  ruch = widok rzutowany na ścianę (`_wall_walk_forward`), narożniki (wewnętrzny promieniem w kierunku ruchu,
  zewnętrzny `_wall_walk_around_corner`), koniec ściany u góry wybija na dach, skok odbija, `_wall_running`
  = bez grawitacji, przechył kamery `wall_walk_tilt_deg`.
  Próg III mobilności: `mob_jetpack` (`Player._update_jetpack`, `is_jetpacking`: gaz w powietrzu bez linek =
  ciąg w górę `jetpack_lift` do `jetpack_max_rise` + WASD `jetpack_steer`, × wartość, gaz × `JETPACK_GAS_MULT`).
  Hak w wroga = `HookCombat` (`scripts/player/hook_combat.gd`, `Player.hook_combat`, `tick()` po `GrappleHook.tick`):
  `GrappleHook.enemy_filter` (= `can_hook`, `get_mode(enemy)`: BOARD / RIDE / PULL / HIT) → hak łapie część wroga
  (drugi promień maską `HITBOX_MASK`, `target_enemy`/`target_part`), leci za celem, zaczepiony trzyma ruchomą
  kotwicę (`anchor_enemy`, punkt w układzie wroga), sygnał `enemy_hooked`; śmierć wroga zrywa linkę.
  `mob_hook_pull`: trafienie haka (`apply_hit`), PULL = `Enemy.apply_pull` do gracza (`reel_locked`: linka nie
  ciągnie gracza), koniec = `apply_push(0, PULL_STUN)`; ciężki (`is_heavy`) = HIT. `mob_hook_board`:
  `Player.apply_lunge(..., max_time)` + `set_lunge_velocity` (goni cel) / `end_lunge()`, katana `board_strike()`
  → `_finish_board()` (cięcie najbliższej części × wartość). `mob_ride`: `Enemy.can_be_ridden()` (dron w
  PATROL/COMBAT, mech), `set_ridden()`/`is_ridden()` (bez `_update_weapon`; dron `_thrash`, mech `_shake_rider`),
  linka zrywa się po wartości perku (`ride_ended(enemy, snapped)`). HUD: etykieta trybu przy celowniku linki.
  **Ultimate (próg IV)** = `Ultimate` (`scripts/player/ultimate.gd`, `Player.ultimate`, `tick()` na samym początku
  `Player._physics_process`), liczby `UltimateData` (`resources/skills/ultimate.tres`), `SkillData.is_ultimate()`
  (tier 4). Stan w `Inventory`: `ultimate` (wybrany, `get_ultimate`/`set_ultimate`, pierwszy wykupiony wybiera się
  w `buy_skill`), `ultimate_charge` (`add_ultimate_charge`, `is_ultimate_ready`, `consume_ultimate`, sygnał
  `ultimate_charged(ready)`; zapis „ultimate”, „ultimate_charge”; respec czyści wybór, nie ładunek). Ładowanie:
  `EventBus.enemy_damaged` (z `HealthComponent.damaged` wroga) × `charge_per_damage` i `enemy_killed` ×
  `get_kill_xp` × `charge_per_kill_xp`, tylko poza ultimate. Akcja `ultimate` (V / pad View), `use()` →
  `get_block_reason`, sygnały `ultimate_used/failed/ended`. Fazy `Ultimate.Phase`. **Tempo świata w czasie
  ultimate ustawia tylko `Ultimate`** (`controls_time()`; `Player._update_dead_eye` wtedy czeka).
  `psi_time_slow`: `get_player_time_mult()` = 1/tempo → `Player` mnoży deltę fizyki i prędkość na czas
  `move_and_slide`, broń animacje (`Weapon.get_time_mult()`). `gun_mark_targets`: MARKING (`_part_under_crosshair`,
  zbocze ognia dodaje znacznik, `get_marks()`), FIRING → `HitscanWeapon.mark_shot()` co `mark_shot_interval`
  (znacznik martwego wroga → inny oznaczony), sygnał `marks_fired`. `melee_thousand_cuts`: CUTTING/RETURNING
  (`controls_player()`: `Player` bez ruchu i broni), `_stand_point` (`Player.fits_at`), `MeleeWeapon.ult_cut()`,
  powrót na start, sygnał `cuts_finished`. `mob_meteor`: METEOR_LAUNCH/AIM/DIVE przez `Player.apply_lunge`
  (zawis = doskok z zerową prędkością), pierścień celu, `_meteor_impact` (`apply_push`), sygnał `meteor_landed`.
  Cięcia i meteor: `is_invulnerable()` (`Player.take_damage`). `blocks_weapon()` = broń bez `tick`.
  HUD: `_draw_ultimate` (pasek/slot), `_draw_ultimate_effects`, `_draw_marks`; dotyk: przycisk ULT; ROZWÓJ:
  przycisk „WYBIERZ JAKO ULTIMATE”.
- **Menu pauzy** = `PauseMenu` (`scenes/ui/pause_menu.tscn`, `scripts/ui/pause_menu.gd`, węzeł `%PauseMenu` w `UI` miasta):
  akcja `pause` (Esc, na dotyku przycisk „II” u góry) otwiera je, pauzuje drzewo i zwalnia mysz (jak okno bazy,
  `PROCESS_MODE_ALWAYS`); Esc/WZNÓW zamyka i łapie mysz. Okna modalne są w grupie `PauseMenu.MODAL_GROUP`
  (właściwość `is_open`, `PauseMenu.is_modal_open(tree, except)`): przy otwartym oknie bazy Esc zamyka okno bazy,
  a menu się nie otwiera (`process_priority = -10`: menu sprawdza Esc przed warsztatem), a spod menu nie otwiera
  się okno bazy. Esc na stronie trybu deweloperskiego wraca do strony głównej. WYJDŹ DO PULPITU = zapis
  (gdy `Inventory.autosave`) + `quit()`. `Player` nie przełącza już myszy na Esc (kliknięcie w grę dalej ją łapie).
- **Tryb deweloperski** = `DevPanel` (`scripts/ui/dev_panel.gd`, strona menu pauzy; ukrywa go
  `DevCheats.DEV_MENU_ENABLED`). Flagi w `DevCheats` (`scripts/core/dev_cheats.gd`, statyczne, bez autoloadu i zapisu,
  `reset()` w `PauseMenu._ready`, czyli przy każdym starcie poziomu): `god_mode` (`Player.take_damage` nic nie robi,
  upadek pod `fall_death_y` = `teleport_to` bezpiecznej pozycji), `infinite_gas` (`Player._physics_process`),
  `infinite_psi` (`PsiAbilities.tick`), `enemies_blind` (`Enemy._player_safe`). Tempo gry: `Fx.set_game_speed()`
  (mnożnik na spowolnienie: `Engine.time_scale = slow_motion × game_speed`, Martwe oko i ultimate go nie kasują).
  Akcje idą przez sekcje „Dev / cheats”: `Inventory.dev_*` (kredyty, złom, przepustki **do schowka**, wpływy do
  następnego poziomu, `dev_add_levels` = XP na poziomy/punkty, amunicja, apteczki i kanistry, `dev_add_stash_mod(kind,
  slot, rarity_id)`, bronie, kryjówki, projekty, `dev_reset_progress`), `Player.restore_full/teleport_to/get_base_spawn`,
  `Enemy.kill_instantly()` (zwykłe obrażenia: łup i XP). HUD: znacznik „DEV · …” pod FPS, gdy `DevCheats.any_active()`.
- **Amunicja żyje w `Inventory.ammo`** (zapisywana, limit `get_ammo_cap()`, nie przepada po śmierci);
  naboje do strzelby w `Inventory.shells` (`get_shell_cap()`, `add_shells`, `buy_shell_*`, ulepszenie `shell_belt`);
  naboje do SR-9 w `Inventory.sniper_ammo` (`get_sniper_cap()`, `add_sniper_ammo`, `buy_sniper_*`, zapis „sniper_ammo”;
  z wrogów `LootTable.sniper_*` losowane na samym końcu `drop_at`, `LootPickup.sniper_rounds`);
  `get_reserve(ammo_type)`/`set_reserve`; `HitscanWeapon.reserve_ammo` to tylko właściwość-przelotka.
  Z wrogów: `LootTable.shell_*` (losowane po przepustce), `LootPickup.shells`. Paczki z wrogów: `LootTable.ammo_*`, losowane na końcu
  `LootDropper.drop_at` (żeby nie przesuwać wcześniejszych losowań), `LootPickup.ammo` (bez magnesu przy pełnym zapasie).
- **Id cech i rzadkości trafiają do zapisu** — nie zmieniaj ich, dodawaj nowe.

## Autoloady

| Nazwa      | Plik                              | Rola |
|------------|-----------------------------------|------|
| `EventBus` | `scripts/autoload/event_bus.gd`   | Globalne sygnały między systemami (kill, loot drop, pauza…) |
| `Platform` | `scripts/autoload/platform.gd`    | `Platform.is_mobile` — jedyne miejsce, gdzie sprawdzamy platformę |
| `Inventory`| `scripts/autoload/inventory.gd`   | Niesiony łup, schowek, zamontowane moduły; zapis `user://save.json` |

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
`fire`, `aim`, `reload`, `interact` (F), `grapple_left` (Q / LB), `grapple_right` (E / RB), `weapon_next/prev`, `weapon_slot_1..4` (1/3 = bronie główne z zestawu, 2 = katana, 4 = pistolet; pad: wiosło P1, poza tym krzyżak lewo/prawo), `inventory`, `pause` (Esc: menu pauzy albo zamknięcie okna bazy),
`use_medkit` (H / krzyżak góra), `use_gas_can` (G / krzyżak dół), `ability_1` (Z / prawa gałka),
`ability_2` (X / przycisk „share”/misc), `ultimate` (V / View-Back; `inventory` ma już tylko Tab/I).
Klawiatura+mysz i gamepad. Rozglądanie myszą obsługujemy w kodzie (`InputEventMouseMotion`).
`jump` w powietrzu = doładowanie gazem (w kierunku patrzenia, przyspiesza zwijanie linek).
Zawsze odwołuj się do akcji, nigdy do konkretnych klawiszy.

## Mobile (Android — tylko testy)

- **Telefon służy autorowi wyłącznie do szybkich testów** — nie projektuj mechanik pod wygodę dotyku
  i nie odrzucaj rozwiązań dlatego, że są niewygodne na telefonie (wystarczy, że da się je uruchomić).

- Renderer: PC `forward_plus`, mobile `mobile` (ustawione w `project.godot`). Kompresja ETC2/ASTC włączona.
- Sterowanie dotykowe (wirtualny joystick, przyciski strzału/skoku, swipe do celowania) jako
  **osobna warstwa UI** w `scenes/ui/`, pokazywana tylko gdy `Platform.is_mobile`.
  Generuje te same akcje inputu (`Input.action_press(...)`), więc logika gry nie wie o dotyku.
- Na telefonie limit 60 FPS. Pamiętaj o budżecie: shadery, cienie, liczba świateł, cząsteczki —
  nowe efekty sprawdzaj też na rendererze `mobile`.
- Testy na PC: `godot -- --mobile`.

## Workflow

1. Przed implementacją większej funkcji — sprawdź GDD i krótko przedstaw plan.
2. Po zmianach: `tools/validate.sh` i `tools/run_tests.sh` muszą zwrócić ✅.
3. Małe, opisowe commity po angielsku (`Add weapon spread system`).
4. Nie dodawaj zależności/addonów bez uzgodnienia.
5. Aktualizuj ten plik, gdy zmienia się architektura, konwencje lub komendy.
6. **Scalanie do `main` bez pytania** (zgoda użytkownika): gdy walidacja, testy i CI na gałęzi roboczej
   przejdą, scal zmiany do `main` (fast-forward, jeśli się da) i podaj użytkownikowi linki do buildów.
