class_name EnergyShield
extends Node
## Tarcza energetyczna gracza (jak energy shield): pula punktów przed zdrowiem.
## Dopóki ma ładunek, przejmuje `absorb_fraction` każdego trafienia; po `recharge_delay` s
## bez trafień odnawia się z prędkością `recharge_rate`. Statystyki = `ShieldData` z nałożonymi modułami
## rodzaju `KIND` (zakładka TARCZA w warsztacie).

signal hit(absorbed: float)
signal broken
signal recharged

const KIND: StringName = &"shield"
## Górna granica pochłaniania, żeby moduły nie dały pełnej nieśmiertelności.
const MAX_ABSORB: float = 0.95

@export var base_data: ShieldData = preload("res://resources/items/energy_shield.tres")

var data: ShieldData
var shield: float = 0.0
var _since_hit: float = 0.0
var _recharging: bool = false


func _ready() -> void:
	data = base_data
	shield = data.capacity


func _physics_process(delta: float) -> void:
	if shield >= data.capacity:
		return
	_since_hit += delta
	if _since_hit < data.recharge_delay:
		return
	if not _recharging:
		_recharging = true
		Fx.play_sound(Fx.SHIELD_RECHARGE, -8.0, 0.0)
	shield = minf(data.capacity, shield + data.recharge_rate * delta)
	if shield >= data.capacity:
		_recharging = false
		recharged.emit()


func get_ratio() -> float:
	return shield / data.capacity if data.capacity > 0.0 else 0.0


func get_absorb_fraction() -> float:
	return clampf(data.absorb_fraction, 0.0, MAX_ABSORB)


func is_recharging() -> bool:
	return _recharging


## Przyjmuje trafienie: zwraca obrażenia, które przechodzą na zdrowie.
func absorb(amount: float) -> float:
	_since_hit = 0.0
	_recharging = false
	if amount <= 0.0 or shield <= 0.0:
		return amount
	var absorbed: float = minf(amount * get_absorb_fraction(), shield)
	shield -= absorbed
	hit.emit(absorbed)
	if shield <= 0.0:
		shield = 0.0
		Fx.play_sound(Fx.SHIELD_BREAK, -2.0, 0.05)
		broken.emit()
	else:
		Fx.play_sound(Fx.SHIELD_HIT, -6.0, 0.1)
	return amount - absorbed


## Przelicza statystyki z zamontowanych modułów; zachowuje procent naładowania.
func apply_mods(mods: Array[ModItem]) -> void:
	var ratio: float = get_ratio() if data != null else 1.0
	data = ModGenerator.apply_mods(base_data, mods) as ShieldData
	shield = data.capacity * ratio


## Doładowanie tarczy (np. Egzekucja kataną).
func restore(amount: float) -> void:
	if amount <= 0.0 or shield >= data.capacity:
		return
	shield = minf(data.capacity, shield + amount)
	if shield >= data.capacity:
		_recharging = false
		recharged.emit()


## Pełna tarcza (odrodzenie).
func reset() -> void:
	shield = data.capacity
	_since_hit = 0.0
	_recharging = false
