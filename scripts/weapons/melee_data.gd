class_name MeleeData
extends Resource
## Statystyki broni białej (katana, ostrza energetyczne).

@export var display_name: String = "KATANA"
@export var damage: float = 40.0
## Czas jednego cięcia (animacja), w sekundach.
@export var swing_time: float = 0.2
## Moment trafienia jako ułamek `swing_time`.
@export var hit_moment: float = 0.5
## Minimalny odstęp między cięciami.
@export var attack_interval: float = 0.34
## Ile czasu po cięciu kolejne cięcie liczy się jako dalsza część kombinacji.
@export var combo_window: float = 0.45
## Ostatnie cięcie kombinacji zadaje więcej.
@export var combo_finisher_mult: float = 1.5
@export var reach: float = 2.8
@export var arc_deg: float = 100.0
@export var impact_force: float = 7.0
## Mnożnik obrażeń pancerza części: ostrze odcina kończyny szybciej niż kule.
@export var part_damage_mult: float = 1.6

@export_group("Lunge")
## Doskok do wroga pod celownikiem, jeśli jest dalej niż zasięg ostrza, ale bliżej niż to.
@export var lunge_range: float = 8.0
@export var lunge_cone_deg: float = 25.0
@export var lunge_speed: float = 17.0

@export_group("Momentum")
## Premia do obrażeń za prędkość gracza: +X za każdy m/s, maks. `max_speed_bonus`.
@export var speed_bonus_per_ms: float = 0.04
@export var max_speed_bonus: float = 1.5

@export_group("Block")
@export var block_damage_mult: float = 0.2
@export var block_arc_deg: float = 130.0
@export var block_move_mult: float = 0.6

@export_group("Feel")
@export var hitstop: float = 0.06
@export var shake_on_hit: float = 0.3
