class_name UltimateData
extends Resource
## Ultimate (próg IV drzewka): wspólny pasek ładowany walką i liczby czterech ultów.
## Jedna instancja: `resources/skills/ultimate.tres`. Poziom perku daje wartość z `SkillData.values`.

@export_group("Charge")
## Pełny pasek.
@export var charge_max: float = 100.0
## Ładunek za punkt obrażeń zadanych maszynom.
@export var charge_per_damage: float = 0.04
## Ładunek za zniszczoną maszynę = XP za nią × to.
@export var charge_per_kill_xp: float = 0.4

@export_group("Time slow")
## Spowolnienie czasu (psionika): tempo świata (gracz porusza się normalnie). Czas działania z perku.
@export var time_slow_scale: float = 0.3
## Płynne wejście i wyjście (s czasu rzeczywistego).
@export var time_slow_blend: float = 0.25

@export_group("Target marking")
## Znakowanie celów (broń palna): tempo świata, czas na znakowanie (s rzeczywiste), mnożnik obrażeń strzału.
## Liczba znaczników z perku.
@export var mark_time_scale: float = 0.05
@export var mark_time: float = 5.0
@export var mark_damage_mult: float = 4.0
## Zasięg znakowania (m) i odstęp strzałów serii (s rzeczywiste).
@export var mark_range: float = 80.0
@export var mark_shot_interval: float = 0.05

@export_group("Thousand cuts")
## Tysiąc cięć (walka wręcz): zasięg szukania celów, obrażenia cięcia × obrażenia katany,
## czas jednego przeskoku (s). Liczba celów z perku.
@export var cuts_range: float = 22.0
@export var cuts_damage_mult: float = 4.0
@export var cuts_step_time: float = 0.16
## Odległość, w której gracz staje przy celu.
@export var cuts_stand_off: float = 1.8

@export_group("Meteor")
## Meteor (mobilność): wybicie w górę, celowanie w spowolnionym czasie, pikowanie, fala przy uderzeniu.
## Obrażenia w środku fali z perku.
@export var meteor_launch_speed: float = 32.0
@export var meteor_launch_time: float = 0.6
@export var meteor_aim_time: float = 3.0
@export var meteor_aim_scale: float = 0.25
@export var meteor_range: float = 90.0
@export var meteor_dive_speed: float = 65.0
@export var meteor_radius: float = 10.0
@export var meteor_force: float = 18.0
@export var meteor_lift: float = 9.0
@export var meteor_stun: float = 1.6
