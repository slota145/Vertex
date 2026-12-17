class_name EnemyPart
extends Area3D
## Strefa trafienia jednej części maszyny (warstwa `hitbox`).
## Trzyma własny pancerz części; obrażenia przekazuje do właściciela (`Enemy`).
## Wizualnie część to węzeł `visual`, który przy zniszczeniu odpada jako fizyczny złom.

## Nazwa części, np. head, arm_r, rotor_0.
var part_name: StringName = &""
## Mnożnik obrażeń przy trafieniu w tę część.
var damage_mult: float = 1.0
var is_crit_zone: bool = false
## Wytrzymałość części; < 0 = nie da się jej odstrzelić.
var part_health: float = -1.0
var destroyed: bool = false
## Węzeł z meshami tej części (odpada przy zniszczeniu).
var visual: Node3D
## Rozmiar bryły kolizji (dla złomu po odpadnięciu).
var box_size: Vector3 = Vector3.ONE
## Materiał części, rozbłyskujący na biało przy trafieniu.
var flash_material: StandardMaterial3D

var _enemy: Enemy
var _flash_tween: Tween


func setup(enemy: Enemy, part: StringName, size: Vector3, mult: float, crit: bool, health: float) -> void:
	_enemy = enemy
	part_name = part
	box_size = size
	damage_mult = mult
	is_crit_zone = crit
	part_health = health
	collision_layer = 8
	collision_mask = 0
	monitoring = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	add_child(shape)


func get_enemy() -> Enemy:
	return _enemy


## Wołane przez broń. Zwraca opis trafienia dla HUD-u i efektów.
## `part_mult` zwiększa tylko obrażenia pancerza części (ostrza łatwiej odcinają kończyny).
## `force_crit` = trafienie liczone jak krytyk (np. kontra po paradzie), choć część nie jest strefą krytyczną.
func apply_hit(damage: float, position: Vector3, normal: Vector3, direction: Vector3, force: float,
		part_mult: float = 1.0, force_crit: bool = false) -> HitResult:
	var result := HitResult.new()
	result.position = position
	if destroyed or _enemy == null or not _enemy.is_alive():
		return result
	result.damage = damage * damage_mult
	result.is_crit = is_crit_zone or force_crit
	flash()
	if part_health > 0.0:
		part_health -= result.damage * part_mult
		if part_health <= 0.0:
			result.part_destroyed = true
	_enemy.on_part_hit(self, result, normal, direction * force)
	return result


func flash() -> void:
	if flash_material == null:
		return
	if _flash_tween != null:
		_flash_tween.kill()
	flash_material.emission = Color(1.0, 0.95, 0.85)
	flash_material.emission_energy_multiplier = 2.5
	_flash_tween = create_tween()
	_flash_tween.tween_property(flash_material, "emission_energy_multiplier", 0.0, 0.12)


## Odrywa część od maszyny: wyłącza strefę trafień, a jej wizualizacja staje się złomem.
func detach(impulse: Vector3) -> void:
	if destroyed:
		return
	destroyed = true
	set_deferred("collision_layer", 0)
	if visual != null:
		Fx.debris(visual, box_size, impulse)
		visual = null
