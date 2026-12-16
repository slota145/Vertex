class_name HealthComponent
extends Node
## Zdrowie z opcjonalną regeneracją po czasie bez obrażeń.

signal damaged(amount: float, source_position: Vector3)
signal died

@export var max_health: float = 100.0
## Po ilu sekundach bez obrażeń zaczyna się regeneracja (0 = brak regeneracji).
@export var regen_delay: float = 0.0
@export var regen_rate: float = 0.0

var health: float = 0.0
var _since_damage: float = 0.0


func _ready() -> void:
	health = max_health


func _physics_process(delta: float) -> void:
	if regen_delay <= 0.0 or not is_alive() or health >= max_health:
		return
	_since_damage += delta
	if _since_damage >= regen_delay:
		health = minf(max_health, health + regen_rate * delta)


func is_alive() -> bool:
	return health > 0.0


func get_ratio() -> float:
	return health / max_health


func take_damage(amount: float, source_position: Vector3 = Vector3.ZERO) -> void:
	if not is_alive() or amount <= 0.0:
		return
	health = maxf(0.0, health - amount)
	_since_damage = 0.0
	damaged.emit(amount, source_position)
	if health <= 0.0:
		died.emit()


## Natychmiastowa śmierć (np. upadek pod miasto), bez sygnału `damaged`.
func kill() -> void:
	if not is_alive():
		return
	health = 0.0
	died.emit()


func heal(amount: float) -> void:
	if is_alive():
		health = minf(max_health, health + amount)


func reset() -> void:
	health = max_health
	_since_damage = 0.0
