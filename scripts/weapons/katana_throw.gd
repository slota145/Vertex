class_name KatanaThrow
extends Node3D
## Rzucona katana (perk Rzut kataną): wirując leci prosto do `max_range` albo do ściany, potem wraca
## do dłoni gracza (przez przeszkody, jak bumerang). Po drodze tnie każdą część wroga raz na odcinek lotu;
## obrażenia i efekty liczy `MeleeWeapon.throw_hit()`.

signal caught()

enum Phase { OUT, BACK }

const WORLD_MASK: int = 1
const HIT_MASK: int = 8
const HIT_RADIUS: float = 0.6
const SPIN_SPEED: float = 28.0
const CATCH_DISTANCE: float = 1.2
## Bezpiecznik: ostrze, które nie dogoni gracza, wraca samo.
const MAX_BACK_TIME: float = 3.0
const WHIRL_INTERVAL: float = 0.16

var phase: Phase = Phase.OUT

var _weapon: MeleeWeapon
var _exclude: Array[RID] = []
var _origin: Vector3 = Vector3.ZERO
var _direction: Vector3 = Vector3.FORWARD
var _range: float = 16.0
var _speed: float = 32.0
var _return_speed: float = 40.0
var _back_time: float = 0.0
var _whirl: float = 0.0
## Części trafione na bieżącym odcinku lotu (tam albo z powrotem).
var _hit: Array[EnemyPart] = []
var _spinner: Node3D


func setup(weapon: MeleeWeapon, origin: Vector3, direction: Vector3, max_range: float, speed: float,
		return_speed: float, exclude: Array[RID]) -> void:
	_weapon = weapon
	_origin = origin
	_direction = direction.normalized()
	_range = max_range
	_speed = speed
	_return_speed = return_speed
	_exclude = exclude
	_build_visual()
	global_position = origin
	# Płaszczyzna wirowania prostopadła do „góry” lotu: ostrze kręci się poziomo jak śmigło.
	var up: Vector3 = Vector3.UP if absf(_direction.dot(Vector3.UP)) < 0.95 else Vector3.BACK
	look_at(origin + _direction, up)


## Ponowne R: ostrze zawraca od razu.
func recall() -> void:
	if phase == Phase.OUT:
		_turn_back()


func is_returning() -> bool:
	return phase == Phase.BACK


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_weapon):
		queue_free()
		return
	var from: Vector3 = global_position
	if phase == Phase.OUT:
		var step: Vector3 = _direction * _speed * delta
		var query := PhysicsRayQueryParameters3D.create(from, from + step, WORLD_MASK, _exclude)
		var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			var normal: Vector3 = hit["normal"] as Vector3
			global_position = (hit["position"] as Vector3) + normal * 0.3
			Fx.sparks(hit["position"] as Vector3, normal, MeleeWeapon.COLOR_SPARK, 18, 8.0, 0.04, 0.3)
			Fx.play_sound_3d(Fx.KATANA_BLOCK, global_position, -4.0, 0.1)
			_turn_back()
		else:
			global_position += step
			if global_position.distance_to(_origin) >= _range:
				_turn_back()
	else:
		_back_time += delta
		var to_hand: Vector3 = _weapon.get_catch_point() - global_position
		var dist: float = to_hand.length()
		if dist < CATCH_DISTANCE or _back_time > MAX_BACK_TIME:
			_catch()
			return
		global_position += to_hand / dist * minf(_return_speed * delta, dist)
	_sweep((global_position - from).normalized() if global_position != from else _direction)
	_spinner.rotate_y(SPIN_SPEED * delta)
	_whirl -= delta
	if _whirl <= 0.0:
		_whirl = WHIRL_INTERVAL
		Fx.play_sound_3d(Fx.KATANA_SWING, global_position, -10.0, 0.15)


func _turn_back() -> void:
	phase = Phase.BACK
	_hit.clear()


func _catch() -> void:
	caught.emit()
	queue_free()


## Kula wokół ostrza: każda nowa część wroga dostaje cięcie.
func _sweep(direction: Vector3) -> void:
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = HIT_RADIUS
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, global_position)
	query.collision_mask = HIT_MASK
	query.collide_with_areas = true
	query.collide_with_bodies = false
	for result: Dictionary in get_world_3d().direct_space_state.intersect_shape(query, 16):
		var part := result["collider"] as EnemyPart
		if part == null or part.destroyed or _hit.has(part):
			continue
		var enemy: Enemy = part.get_enemy()
		if enemy == null or not enemy.is_alive():
			continue
		_hit.append(part)
		_weapon.throw_hit(part, part.global_position, direction)


func _build_visual() -> void:
	_spinner = Node3D.new()
	add_child(_spinner)
	# Miecz leży w płaszczyźnie wirowania (oś X), środek obrotu w połowie długości.
	var sword := Node3D.new()
	sword.rotation = Vector3(0.0, 0.0, PI * 0.5)
	sword.position = Vector3.ZERO
	_spinner.add_child(sword)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = MeleeWeapon.COLOR_STEEL
	steel.metallic = 0.9
	steel.roughness = 0.25
	var dark := StandardMaterial3D.new()
	dark.albedo_color = MeleeWeapon.COLOR_DARK
	var edge := StandardMaterial3D.new()
	edge.albedo_color = MeleeWeapon.COLOR_EDGE
	edge.emission_enabled = true
	edge.emission = MeleeWeapon.COLOR_EDGE
	edge.emission_energy_multiplier = 3.0
	var shift: float = -0.45
	_box(sword, Vector3(0.034, 0.26, 0.04), Vector3(0, -0.05 + shift, 0), dark)
	_box(sword, Vector3(0.1, 0.016, 0.075), Vector3(0, 0.09 + shift, 0), dark)
	_box(sword, Vector3(0.012, 0.92, 0.042), Vector3(0, 0.56 + shift, 0), steel)
	_box(sword, Vector3(0.014, 0.9, 0.007), Vector3(0, 0.56 + shift, -0.022), edge)
	# Rozmyty dysk wirowania.
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 0.62
	disc_mesh.bottom_radius = 0.62
	disc_mesh.height = 0.01
	disc_mesh.radial_segments = 24
	var disc_material := StandardMaterial3D.new()
	disc_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	disc_material.albedo_color = Color(1.0, 0.6, 0.25, 0.18)
	disc_mesh.material = disc_material
	var disc := MeshInstance3D.new()
	disc.mesh = disc_mesh
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)


func _box(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	parent.add_child(node)
