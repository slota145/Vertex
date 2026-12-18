class_name WeaponData
extends Resource
## Statystyki broni palnej (karabin, strzelba, pistolet, DM-5, SR-9, BR-4). Moduły modyfikują kopię tego zasobu.

@export var display_name: String = "AR-7"
@export var damage: float = 14.0
@export var fire_rate_rpm: float = 620.0
## false = półautomat: jeden strzał na wciśnięcie (odstęp nie krótszy niż 60 / `fire_rate_rpm`).
@export var automatic: bool = true
@export var magazine_size: int = 30
@export var reload_time: float = 1.5
## Przeładowanie z pustego magazynka (z dociągnięciem zamka) trwa `reload_time` × to.
@export var reload_empty_mult: float = 1.0
@export var max_range: float = 220.0
## Siła wybicia odstrzelonych części.
@export var impact_force: float = 4.0
## Rodzaj amunicji z `Inventory`: &"rifle" (naboje karabinowe), &"shells" (śrut) albo &"sniper" (SR-9).
@export var ammo_type: StringName = &"rifle"
## Zapas bez limitu (pistolet): liczy się tylko magazynek, broń nie bierze nic z `Inventory`.
@export var unlimited_reserve: bool = false
## Mnożnik obrażeń w strefę krytyczną (głowa, sensor, rdzeń) ponad mnożnik samej części.
@export var crit_mult: float = 1.0
## Śruciny na strzał (każda to osobny promień z `damage`).
@export var pellets: int = 1
## Przeładowanie po jednym naboju (`reload_time` = czas na nabój); strzał przerywa przeładowanie.
@export var reload_per_round: bool = false

@export_group("Falloff")
## Obrażenia pełne do `falloff_start` m, potem maleją do `falloff_min_mult` przy `falloff_end` (0 = bez spadku).
@export var falloff_start: float = 0.0
@export var falloff_end: float = 0.0
@export var falloff_min_mult: float = 1.0

@export_group("Movement")
## Strzał w powietrzu odpycha gracza do tyłu (m/s), np. do przedłużenia lotu albo hamowania.
@export var air_knockback: float = 0.0

@export_group("Spread")
@export var base_spread_deg: float = 0.3
@export var spread_per_shot_deg: float = 0.32
@export var max_spread_deg: float = 3.5
@export var spread_recovery_deg: float = 9.0
@export var ads_spread_mult: float = 0.35

@export_group("Recoil")
@export var recoil_pitch_deg: float = 0.85
@export var recoil_yaw_deg: float = 0.3
## Jaka część odrzutu sama wraca (reszta zostaje jako podbicie celownika).
@export var recoil_recovery: float = 0.7
@export var viewmodel_kick: float = 0.045
@export var ads_recoil_mult: float = 0.6

@export_group("Feel")
@export var shake_per_shot: float = 0.09
@export var ads_fov_mult: float = 0.72
## Mnożnik czułości rozglądania podczas celowania.
@export var ads_sensitivity_mult: float = 0.7


## Mnożnik obrażeń za odległość (spadek obrażeń śrutu).
func get_falloff_mult(distance: float) -> float:
	if falloff_end <= falloff_start or distance <= falloff_start:
		return 1.0
	var t: float = clampf((distance - falloff_start) / (falloff_end - falloff_start), 0.0, 1.0)
	return lerpf(1.0, falloff_min_mult, t)
