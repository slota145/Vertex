class_name ContainerData
extends Resource
## Rodzaj skrzynki z łupem (koncept J15): model, zamek, czas otwierania, łup i odnawianie.
## Model = węzły `<model>_body`, `<model>_lid` (i `<model>_lid2`, `<model>_loot`) w
## `assets/models/props/loot_containers.glb` (`tools/blender/build_containers.py`).

## NONE = otwiera się od razu, KEYCARD = zużywa przepustkę, HACK = długie włamanie (hałas alarmuje
## wrogów w `alert_radius`), CAPTURE = zamknięta, dopóki posterunek nie zostanie zdobyty.
enum Lock { NONE, KEYCARD, HACK, CAPTURE }

@export var id: StringName = &""
@export var title: String = ""
## Prefiks węzłów w modelu.
@export var model: StringName = &""
@export var lock: Lock = Lock.NONE
## Trzymanie „interact” tyle sekund otwiera skrzynkę.
@export var open_time: float = 0.6
@export var loot_table: LootTable
## Kredyty (od, do) prosto do niesionego łupu.
@export var credits: Vector2i = Vector2i.ZERO
@export_range(0.0, 1.0) var medkit_chance: float = 0.0
@export_range(0.0, 1.0) var gas_can_chance: float = 0.0
## Po tylu sekundach skrzynka znów jest pełna (gdy gracz jest daleko); 0 = jednorazowa.
@export var refill_time: float = 0.0
## Obrót wieka/drzwi przy otwieraniu: oś (lokalna) i kąt w stopniach; drugie skrzydło (szafka na broń).
@export var lid_axis: Vector3 = Vector3.RIGHT
@export var lid_angle: float = 105.0
@export var lid2_angle: float = 0.0
## Bryła kolizji (szerokość, wysokość, głębokość), od podłogi.
@export var size: Vector3 = Vector3(0.9, 0.5, 0.6)
## Zawieszona na ścianie (sejf ścienny, apteczka): kolizja od `mount_height`.
@export var mount_height: float = 0.0
## Włamanie alarmuje wrogów w tym promieniu (m).
@export var alert_radius: float = 0.0
## Kolor świecącego zamka/listwy na HUD.
@export var color: Color = Color(1.0, 0.6, 0.2)
