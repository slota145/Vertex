class_name EnemyPart
extends Area3D
## Strefa trafienia jednej części maszyny (warstwa `hitbox`).
## Trzyma własny pancerz części; obrażenia przekazuje do właściciela (`Enemy`).
## Wizualnie część to węzeł `visual`, który przy zniszczeniu odpada jako fizyczny złom.
## Z perkiem Analiza słabych punktów (`gun_weak_points`) odstrzelona część odsłania żarzące się wnętrze:
## mniejsza strefa zostaje, a trafienia w nią liczą się jak krytyk (× wartość perku, prosto w zdrowie).

const COLOR_EXPOSED := Color(1.0, 0.45, 0.1)
## Odsłonięte wnętrze jest mniejsze od części (nie zasłania tego, co za nią).
const EXPOSED_SCALE: float = 0.6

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
## Odsłonięte wnętrze po odstrzeleniu (słaby punkt).
var exposed: bool = false

var _enemy: Enemy
var _flash_tween: Tween
var _box: BoxShape3D
var _glow: MeshInstance3D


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
	_box = box
	add_child(shape)


func get_enemy() -> Enemy:
	return _enemy


## Wołane przez broń. Zwraca opis trafienia dla HUD-u i efektów.
## `part_mult` zwiększa tylko obrażenia pancerza części (ostrza łatwiej odcinają kończyny).
## `force_crit` = trafienie liczone jak krytyk (np. kontra po paradzie), choć część nie jest strefą krytyczną.
## `min_mult` = dolna granica mnożnika części (ładowany cios przebija płyty pancerza).
func apply_hit(damage: float, position: Vector3, normal: Vector3, direction: Vector3, force: float,
		part_mult: float = 1.0, force_crit: bool = false, min_mult: float = 0.0) -> HitResult:
	var result := HitResult.new()
	result.position = position
	if _enemy == null or not _enemy.is_alive():
		return result
	if destroyed:
		if not exposed:
			return result
		# Słaby punkt: krytyk prosto w zdrowie, bez pancerza części.
		result.damage = damage * maxf(1.0, Inventory.get_skill_value(&"gun_weak_points"))
		result.is_crit = true
		_enemy.on_part_hit(self, result, normal, direction * force)
		return result
	result.damage = damage * maxf(damage_mult, min_mult)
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
	if Inventory.get_skill_level(&"gun_weak_points") > 0 and _enemy != null and _enemy.is_alive():
		_expose.call_deferred()
	else:
		set_deferred("collision_layer", 0)
	if visual != null:
		Fx.debris(visual, box_size, impulse)
		visual = null


## Zamyka odsłonięte wnętrze (śmierć maszyny).
func seal() -> void:
	exposed = false
	set_deferred("collision_layer", 0)
	if _glow != null:
		_glow.queue_free()
		_glow = null


func _expose() -> void:
	if _enemy == null or not _enemy.is_alive():
		set_deferred("collision_layer", 0)
		return
	exposed = true
	_box.size = box_size * EXPOSED_SCALE
	var sphere := SphereMesh.new()
	sphere.radius = minf(box_size.x, minf(box_size.y, box_size.z)) * EXPOSED_SCALE * 0.5
	sphere.height = sphere.radius * 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	var material := StandardMaterial3D.new()
	material.albedo_color = COLOR_EXPOSED
	material.emission_enabled = true
	material.emission = COLOR_EXPOSED
	material.emission_energy_multiplier = 1.2
	_glow = MeshInstance3D.new()
	_glow.mesh = sphere
	_glow.material_override = material
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glow)
