# Prompty do concept artów i referencji 3D (Gemini)

Prompty są po angielsku, bo generatory lepiej je rozumieją. Każdy zawiera **ten sam blok stylu**,
żeby obrazy były spójne. Wygenerowane obrazy zapisuj w `docs/concepts/<kategoria>/`.

## Wspólny blok stylu (doklejony do każdego promptu poniżej)

```
STYLE: stylized near-future neo-brutalist megacity, clean readable hard-surface shapes,
flat color blocking with minimal surface texture, mid-poly game art look, bold silhouettes,
heavy atmospheric fog and volumetric light shafts, glowing neon emissive accents,
muted concrete palette (cool grays, warm ochre) with two accent colors: cyan for the
corporate authority, orange for the resistance, cinematic lighting, high quality concept art
```

---

## A. Concept arty: klimat i świat

**A1 — Key art: panorama miasta**
```
Wide establishing shot of a vertical dystopian megacity at dusk, massive brutalist concrete
megablocks and slender corporate towers rising into dense fog, layered city levels: dark slums
at the bottom, busy streets with traffic, elevated walkways and bridges in the middle, pristine
glass-and-white corporate spires above the clouds glowing cyan, thick cables and pipes strung
between buildings, a tiny figure swinging between towers on two grappling lines trailing orange
light, sense of enormous vertical scale. [STYLE]
```

**A2 — Ulica (poziom gracza)**
```
Street-level view in a near-future dystopian city at night, wet asphalt reflecting neon signs,
brutalist concrete apartment blocks with stacked balconies and AC units, elevated highway above,
small food stalls with orange lanterns, civilians in simple futuristic clothing, autonomous cars,
a corporate patrol robot with cyan glowing sensor in the distance, propaganda screens on walls,
light rain and fog. [STYLE]
```

**A3 — Poziom środkowy: dachy i kładki (główne pole gry)**
```
Mid-level rooftops and skybridges of a vertical brutalist megacity, view from a rooftop edge,
many anchor points: steel beams, cables, antennas, billboards, cranes, water tanks, pipes,
deep gap down to the street far below, corporate towers above, strong sense of height and
open traversal routes, golden hour light through fog. [STYLE]
```

**A4 — Szczyty korporacji**
```
Top of a corporate megatower above the clouds, sterile white and glass architecture with cyan
light strips, landing pads, security drones patrolling, holographic corporate logo
(generic, abstract), cold clean atmosphere contrasting with the smog sea below. [STYLE]
```

**A5 — Undercity / slumsy**
```
Undercity beneath a megacity, built into the foundations and support pillars of giant
skyscrapers, makeshift shacks, scrap metal walkways, hanging cables and orange string lights,
steam and fog, graffiti symbols of a resistance movement, dim light from above. [STYLE]
```

**A6 — Baza ruchu oporu (wnętrze)**
```
Hidden resistance base inside an abandoned brutalist parking structure, workbenches with
disassembled robot parts, weapon upgrade station, a mission board with a city map, a garage
area with a half-stripped vehicle, orange work lights, cozy but gritty, a few resistance members.
[STYLE]
```

**A7 — Walka w powietrzu (moment rozgrywki)**
```
First-person view, mid-air while swinging on two grappling lines between buildings, both hands
visible with wrist-mounted grappling launchers firing orange-glowing cables, holding a compact
futuristic rifle, below: a squad of cyan-eyed combat robots on a skybridge, motion blur,
dynamic action, sense of speed. [STYLE]
```

## B. Postać gracza i sprzęt

**B1 — Bohater (concept)**
```
Character concept of a resistance fighter in a near-future dystopian city, practical urban
tactical outfit with layered fabric and light armor plates, harness carrying two wrist- and
hip-mounted grappling hook launchers with gas canisters, subtle neural implant at the temple
with faint glow (psionic power), orange accents, full body, three-quarter view. [STYLE]
```

**B2 — Wyrzutnia linki (concept urządzenia)**
```
Industrial design sheet of a wrist-mounted grappling hook launcher, compact mechanical device
with cable spool, motorized reel, gas thruster nozzle and a folding hook claw, several angles,
callouts of moving parts, orange and dark graphite color scheme. [STYLE]
```

**B3 — Broń (zestaw)**
```
Weapon design sheet for a near-future resistance arsenal: pistol, assault rifle, shotgun, heavy
weapon, and a melee blade, chunky readable shapes, modular attachment points visible
(barrel, core, sight, magazine slots), side views, consistent design language, orange accents.
[STYLE]
```

## C. Wrogowie (maszyny z modułów)

**C1 — Arkusz modularnych części**
```
Design sheet of a modular combat robot parts kit for a video game, all parts share one design
language: 3 torso cores, 3 types of legs (bipedal, quadruped digitigrade, hover thruster),
3 arm types, 3 sensor heads with cyan glowing eyes, shoulder weapon mounts, armor plates,
industrial white and graphite panels with visible seams and bolts, laid out on neutral gray
background, clear separation between parts. [STYLE]
```

**C2 — Archetypy przeciwników**
```
Lineup of corporate security robots built from the same modular parts kit: small flying drone,
four-legged hunter dog robot, humanoid security guard robot, heavy two-legged mech with
shoulder cannons, stationary turret, size comparison next to a human silhouette, cyan glowing
sensors, white and graphite armor. [STYLE]
```

**C3 — Boss**
```
Giant boss machine assembled from rare and oversized modular parts, spider-like multi-legged
siege robot climbing a brutalist tower, glowing cyan core exposed in the chest, detachable armor
plates and weapon arms, dramatic low angle, fog and searchlights. [STYLE]
```

## D. Pojazdy

**D1 — Zestaw pojazdów**
```
Vehicle design sheet for a near-future city: compact autonomous city car, delivery van,
motorbike, corporate armored patrol vehicle, simple boxy readable shapes, modular body panels,
side and three-quarter views. [STYLE]
```

## E. Modularny kit miasta (najważniejsze pod Blendera)

**E1 — Kit budynków**
```
Modular building kit sheet for a video game, brutalist concrete architecture pieces: wall
segments, window modules, balcony modules, corner pieces, roof edges, stairs, skybridge
segments, pipes, cables, AC units, billboards, all on a strict grid, orthographic front views,
flat colors, neutral gray background. [STYLE]
```

**E2 — Trim sheet / paleta materiałów**
```
Game art trim sheet texture, horizontal strips of: concrete panel seams, metal grating,
industrial warning stripes orange, cyan light strip, painted metal panels, rubber, glass,
flat stylized texture with minimal noise, square format. [STYLE]
```

---

## F. Referencje do modelowania 3D (ortho/turnaround)

Do tych **nie dodawaj** bloku stylu. Te obrazy mają służyć jako tło do modelowania w Blenderze.
Generuj po jednym obiekcie.

**Szablon:**
```
Orthographic turnaround reference sheet of [OBIEKT], exactly three views aligned in a row:
front view, side view, back view, same scale and height in every view, no perspective
distortion, neutral flat even lighting, no shadows, plain light gray background, clean
silhouette, simple flat colors, game asset modeling reference, no text
```

Przykładowe `[OBIEKT]`:
- `a humanoid security robot standing in A-pose, built from simple hard-surface panels with cyan sensor eye`
- `a four-legged robotic hunter dog with digitigrade legs`
- `a small hovering security drone with two thrusters`
- `a resistance fighter character standing in A-pose, tactical urban outfit, wrist grappling launchers`
- `a compact futuristic assault rifle` (wtedy: `side view, top view, front view`)
- `a compact boxy autonomous city car` (wtedy: `front, side, back, top view`)

**Wskazówki:**
- Gdy widoki wychodzą niespójne, generuj **front i side osobno**, z tym samym opisem i dopiskiem
  `same design as previous image`.
- Postacie i roboty proś w **A-pose**, bo łatwiej je potem riggować.
- Im prostszy opis kształtów („simple panels, clean shapes”), tym łatwiej odtworzyć model w Blenderze.
