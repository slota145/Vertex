class_name Weapon
extends Node3D
## Wspólna baza broni trzymanej w rękach (pod kamerą gracza).
## Gracz trzyma kilka broni, ale aktywna jest jedna: tylko ona dostaje `tick()`.

signal hit_landed(result: HitResult)

## Prawy przycisk: celowanie (broń palna) albo blok (broń biała).
var is_aiming: bool = false

var _player: Player
var _camera: Camera3D


func setup(player: Player, camera: Camera3D) -> void:
	_player = player
	_camera = camera


## Wywoływane z pętli fizyki gracza, tylko dla aktywnej broni.
func tick(_delta: float) -> void:
	pass


## Mnożnik delty animacji broni: przy Spowolnieniu czasu (ultimate) broń żyje w tempie gracza.
func get_time_mult() -> float:
	return _player.ultimate.get_player_time_mult() if _player != null and _player.ultimate != null else 1.0


func equip() -> void:
	visible = true
	set_process(true)


func unequip() -> void:
	visible = false
	is_aiming = false
	set_process(false)


func get_display_name() -> String:
	return ""


## Rodzaj broni dla modułów (&"rifle", &"shotgun", &"pistol", &"dmr", &"sniper", &"battle", &"katana").
func get_kind() -> StringName:
	return &""


## Przelicza statystyki z bazowych danych i zamontowanych modułów.
func apply_mods(_mods: Array[ModItem]) -> void:
	pass


## Mnożnik FOV kamery (np. przy celowaniu).
func get_fov_mult() -> float:
	return 1.0


func get_sensitivity_mult() -> float:
	return 1.0


## Mnożnik prędkości chodzenia (np. podczas bloku).
func get_move_speed_mult() -> float:
	return 1.0


## Pozwala broni zmniejszyć obrażenia (blok). Zwraca obrażenia, które faktycznie dostaje gracz.
## `source` = kto zadał (wróg przy strzale albo ugryzieniu), null = wybuch, upadek itd.
func filter_damage(amount: float, _from: Vector3, _source: Node3D = null) -> float:
	return amount
