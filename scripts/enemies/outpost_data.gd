class_name OutpostData
extends Resource
## Liczby posterunków wrogów (koncept J14): załoga, alarm i posiłki, nagroda za zdobycie, powrót załogi.
## Posterunek to jeden dach z wystrojem (`OutpostKit`) i załogą (`Outpost`); między posterunkami jest spokojniej.

@export_group("Garrison")
## Strażnicy na dachu posterunku (od, do).
@export var guards: Vector2i = Vector2i(3, 4)
@export var turrets: int = 2
## Drony wiszące nad lądowiskiem.
@export var drones: int = 1
## Szansa na stado psów na posterunku i jego liczebność.
@export_range(0.0, 1.0) var hound_chance: float = 0.5
@export var hound_pack_size: int = 2

@export_group("Alarm")
## Wróg posterunku zauważył gracza: cała załoga dostaje alarm. Bez kontaktu przez tyle sekund alarm gaśnie.
@export var calm_time: float = 20.0
## Najbliższy niezdobyty posterunek w tym zasięgu (m) wysyła drony z posiłkami.
@export var reinforce_range: float = 170.0
@export var reinforce_drones: int = 2
## Najwyżej raz na tyle sekund (na posterunek wzywający).
@export var reinforce_cooldown: float = 90.0

@export_group("Capture")
## Nagroda za zniszczenie całej załogi: XP, wpływy ruchu oporu i kredyty (do niesionego łupu).
@export var capture_xp: int = 150
@export var capture_influence: int = 25
@export var capture_credits: int = 60
## Po tylu sekundach od zdobycia załoga wraca (gdy gracza nie ma bliżej niż `recapture_min_distance`).
@export var recapture_time: float = 480.0
@export var recapture_min_distance: float = 120.0

@export_group("HUD")
## Znacznik posterunku na HUD do tej odległości (m).
@export var marker_range: float = 260.0
