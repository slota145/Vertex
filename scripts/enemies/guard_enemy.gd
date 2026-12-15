class_name GuardEnemy
extends CharacterBody3D
## Korporacyjny strażnik: maszyna z modułów (nogi, tułów, głowa, dwa ramiona).
## Głowa to punkt krytyczny (odstrzelenie = śmierć), prawe ramię trzyma broń
## (odstrzelenie = rozbrojenie). Strzela seriami po sygnale ostrzegawczym oka.
## Im szybciej leci gracz, tym gorzej trafia — mobilność jest obroną.
## Ciało budowane w kodzie (prototyp, do czasu modeli z Blendera).

signal died

enum State { IDLE, ALERT, DEAD }

const COLOR_BODY := Color(0.55, 0.57, 0.6)
const COLOR_DARK := Color(0.12, 0.13, 0.14)
const COLOR_CYAN := Color(0.2, 0.9, 1.0)

@export_group("Stats")
@export var max_health: float = 120.0
@export var head_health: float = 45.0
@export var arm_health: float = 38.0
@export var respawn_time: float = 15.0

@export_group("AI")
@export var sight_range: float = 65.0
## Czas reakcji po pierwszym zauważeniu gracza.
@export var reaction_time: float = 1.2
@export var move_speed: float = 2.6
@export var turn_speed: float = 6.0
@export var gravity: float = 22.0
## Obszar (XZ), w którym strażnik może się przemieszczać, np. dach budynku.
@export var patrol_bounds: AABB = AABB()

@export_group("Weapon")
@export var shot_damage: float = 5.0
@export var shots_per_burst: int = 3
@export var shot_interval: float = 0.11
@export var telegraph_time: float = 0.45
@export var burst_cooldown_min: float = 1.3
@export var burst_cooldown_max: float = 2.3
@export var base_spread_deg: float = 2.0
## Dodatkowy rozrzut za każdy m/s prędkości gracza.
@export var spread_per_speed_deg: float = 0.12

var state: State = State.IDLE
var is_armed: bool = true

var _health: HealthComponent
var _player: Player
var _rig: Node3D
var _parts: Dictionary = {}
var _eye_material: StandardMaterial3D
var _muzzle: Node3D
var _spawn_transform: Transform3D
var _fire_cooldown: float = 1.0
var _telegraph_left: float = 0.0
var _burst_left: int = 0
var _shot_timer: float = 0.0
var _strafe_dir: float = 1.0
var _strafe_timer: float = 0.0
var _sees_player: bool = false
var _sight_timer: float = 0.0


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.9
	shape.shape = capsule
	shape.position.y = 0.95
	add_child(shape)
	_health = HealthComponent.new()
	_health.max_health = max_health
	add_child(_health)
	_spawn_transform = global_transform
	_build_body()


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Player
		if _player == null:
			return
	_update_sight(delta)
	if state == State.ALERT:
		_face_player(delta)
		_update_strafe(delta)
		_update_weapon(delta)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0
	move_and_slide()


func is_alive() -> bool:
	return state != State.DEAD and _health.is_alive()


func get_health_ratio() -> float:
	return _health.get_ratio()


func get_part(part_name: StringName) -> EnemyPart:
	return _parts.get(part_name) as EnemyPart


## Wołane przez `EnemyPart.apply_hit`. Uzupełnia `result` o śmierć.
func on_part_hit(part: EnemyPart, result: HitResult, normal: Vector3, impulse: Vector3) -> void:
	state = State.ALERT
	Fx.damage_number(result.position, result.damage, result.is_crit)
	if result.part_destroyed:
		_break_part(part, normal, impulse)
		if part.part_name == &"head":
			result.killed = true
	if not result.killed:
		_health.take_damage(result.damage, result.position)
		result.killed = not _health.is_alive()
	if result.killed:
		_die(impulse)


func _update_sight(delta: float) -> void:
	_sight_timer -= delta
	if _sight_timer > 0.0:
		return
	_sight_timer = 0.15
	var eye: Vector3 = global_position + Vector3(0, 1.66, 0)
	var target: Vector3 = _player.camera.global_position
	_sees_player = false
	if eye.distance_to(target) <= sight_range:
		var query := PhysicsRayQueryParameters3D.create(eye, target, 1, [get_rid()])
		_sees_player = get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	if _sees_player and state == State.IDLE:
		state = State.ALERT
		_fire_cooldown = maxf(_fire_cooldown, reaction_time)


func _face_player(delta: float) -> void:
	var to_player: Vector3 = _player.global_position - global_position
	to_player.y = 0.0
	if to_player.length_squared() < 0.01:
		return
	var target_yaw: float = atan2(-to_player.x, -to_player.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))


func _update_strafe(delta: float) -> void:
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = randf_range(0.9, 2.4)
		_strafe_dir = float(randi() % 3 - 1)
	var move: Vector3 = global_basis.x * _strafe_dir * move_speed
	if patrol_bounds.size != Vector3.ZERO:
		var next: Vector3 = global_position + move * 0.5
		if not _inside_bounds(next):
			_strafe_dir = -_strafe_dir
			move = -move
		if not _inside_bounds(global_position):
			var center: Vector3 = patrol_bounds.get_center()
			move = Vector3(center.x - global_position.x, 0.0, center.z - global_position.z).normalized() * move_speed
	velocity.x = move.x
	velocity.z = move.z


func _inside_bounds(point: Vector3) -> bool:
	var min_p: Vector3 = patrol_bounds.position
	var max_p: Vector3 = patrol_bounds.end
	return point.x > min_p.x and point.x < max_p.x and point.z > min_p.z and point.z < max_p.z


func _update_weapon(delta: float) -> void:
	if not is_armed:
		_set_eye_glow(0.0)
		return
	if _burst_left > 0:
		_shot_timer -= delta
		if _shot_timer <= 0.0:
			_shoot()
			_burst_left -= 1
			_shot_timer = shot_interval
			if _burst_left == 0:
				_fire_cooldown = randf_range(burst_cooldown_min, burst_cooldown_max)
				_set_eye_glow(0.0)
		return
	if _telegraph_left > 0.0:
		_telegraph_left -= delta
		_set_eye_glow(1.0 - _telegraph_left / telegraph_time)
		if _telegraph_left <= 0.0:
			_burst_left = shots_per_burst
			_shot_timer = 0.0
		return
	_fire_cooldown -= delta
	if _fire_cooldown <= 0.0 and _sees_player:
		_telegraph_left = telegraph_time


func _shoot() -> void:
	var from: Vector3 = _muzzle.global_position
	var target: Vector3 = _player.global_position + Vector3(0, 1.1, 0)
	var spread: float = base_spread_deg + spread_per_speed_deg * _player.velocity.length()
	var dir: Vector3 = Fx.random_in_cone((target - from).normalized(), deg_to_rad(spread))
	var end: Vector3 = from + dir * 150.0
	var query := PhysicsRayQueryParameters3D.create(from, end, 1 | 2, [get_rid()])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		end = hit["position"] as Vector3
		var victim := hit["collider"] as Player
		if victim != null:
			victim.take_damage(shot_damage, from)
		else:
			Fx.sparks(end, hit["normal"] as Vector3, COLOR_CYAN, 6, 4.0, 0.035, 0.25)
	Fx.tracer(from, end, COLOR_CYAN, 0.025, 0.09)
	Fx.flash_light(from, COLOR_CYAN, 2.5, 5.0, 0.06)
	Fx.play_sound_3d(Fx.ENEMY_SHOT, from, -2.0, 0.06)


func _set_eye_glow(amount: float) -> void:
	_eye_material.emission_energy_multiplier = lerpf(2.0, 9.0, amount)
	_eye_material.emission = COLOR_CYAN.lerp(Color(1, 1, 1), amount * 0.6)


func _break_part(part: EnemyPart, normal: Vector3, impulse: Vector3) -> void:
	var fling: Vector3 = impulse + normal * 2.0 + Vector3.UP * 3.0
	Fx.sparks(part.global_position, normal, Color(1.0, 0.6, 0.2), 30, 9.0, 0.06, 0.5)
	Fx.play_sound_3d(Fx.PART_BREAK, part.global_position, 2.0, 0.08)
	part.detach(fling)
	if part.part_name == &"arm_r":
		is_armed = false
		_burst_left = 0
		_telegraph_left = 0.0


func _die(impulse: Vector3) -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	_burst_left = 0
	var center: Vector3 = global_position + Vector3(0, 1.1, 0)
	for part: EnemyPart in _parts.values():
		if part.destroyed:
			continue
		var outward: Vector3 = (part.global_position - center).normalized()
		part.detach(impulse * 0.6 + outward * randf_range(3.0, 6.0) + Vector3.UP * randf_range(2.0, 5.0))
	Fx.sparks(center, Vector3.UP, Color(1.0, 0.6, 0.2), 60, 12.0, 0.07, 0.7)
	Fx.sparks(center, Vector3.UP, COLOR_CYAN, 30, 8.0, 0.05, 0.5)
	Fx.flash_light(center, Color(1.0, 0.6, 0.3), 8.0, 12.0, 0.25)
	Fx.play_sound_3d(Fx.KILL_BOOM, center, 4.0, 0.06, 200.0)
	collision_layer = 0
	velocity = Vector3.ZERO
	died.emit()
	EventBus.enemy_killed.emit(self, _player)
	if respawn_time > 0.0:
		get_tree().create_timer(respawn_time, false).timeout.connect(_respawn)


func _respawn() -> void:
	global_transform = _spawn_transform
	_health.reset()
	is_armed = true
	state = State.IDLE
	_fire_cooldown = 1.0
	_telegraph_left = 0.0
	collision_layer = 4
	_build_body()


func _build_body() -> void:
	if _rig != null:
		_rig.queue_free()
	_parts.clear()
	_rig = Node3D.new()
	add_child(_rig)

	_eye_material = StandardMaterial3D.new()
	_eye_material.albedo_color = COLOR_CYAN
	_eye_material.emission_enabled = true
	_eye_material.emission = COLOR_CYAN
	_eye_material.emission_energy_multiplier = 2.0
	var dark: StandardMaterial3D = _material(COLOR_DARK)

	var legs: EnemyPart = _add_part(&"legs", Vector3(0, 0.45, 0), Vector3(0.5, 0.9, 0.32), 0.75, false, -1.0)
	_add_mesh(legs, Vector3(0.17, 0.85, 0.2), Vector3(-0.14, -0.02, 0), legs.flash_material)
	_add_mesh(legs, Vector3(0.17, 0.85, 0.2), Vector3(0.14, -0.02, 0), legs.flash_material)
	_add_mesh(legs, Vector3(0.44, 0.14, 0.26), Vector3(0, 0.4, 0), dark)

	var torso: EnemyPart = _add_part(&"torso", Vector3(0, 1.2, 0), Vector3(0.62, 0.62, 0.4), 1.0, false, -1.0)
	_add_mesh(torso, Vector3(0.62, 0.58, 0.38), Vector3.ZERO, torso.flash_material)
	_add_mesh(torso, Vector3(0.3, 0.2, 0.06), Vector3(0, 0.08, -0.2), dark)
	_add_mesh(torso, Vector3(0.18, 0.04, 0.02), Vector3(0, 0.08, -0.235), _eye_material)
	_add_mesh(torso, Vector3(0.36, 0.3, 0.12), Vector3(0, 0.05, 0.24), dark)

	var head: EnemyPart = _add_part(&"head", Vector3(0, 1.67, 0), Vector3(0.32, 0.28, 0.32), 2.2, true, head_health)
	_add_mesh(head, Vector3(0.3, 0.26, 0.3), Vector3.ZERO, head.flash_material)
	_add_mesh(head, Vector3(0.24, 0.06, 0.02), Vector3(0, 0.02, -0.155), _eye_material)
	_add_mesh(head, Vector3(0.04, 0.22, 0.04), Vector3(0.1, 0.2, 0.06), dark)

	var arm_l: EnemyPart = _add_part(&"arm_l", Vector3(-0.43, 1.18, 0), Vector3(0.18, 0.64, 0.2), 0.8, false, arm_health)
	_add_mesh(arm_l, Vector3(0.16, 0.62, 0.18), Vector3.ZERO, arm_l.flash_material)

	var arm_r: EnemyPart = _add_part(&"arm_r", Vector3(0.42, 1.28, -0.3), Vector3(0.2, 0.22, 0.8), 0.8, false, arm_health)
	_add_mesh(arm_r, Vector3(0.16, 0.16, 0.45), Vector3(0, 0, 0.1), arm_r.flash_material)
	_add_mesh(arm_r, Vector3(0.1, 0.14, 0.45), Vector3(0, -0.02, -0.2), dark)
	_add_mesh(arm_r, Vector3(0.11, 0.03, 0.2), Vector3(0, 0.06, -0.2), _eye_material)
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0, -0.02, -0.45)
	arm_r.visual.add_child(_muzzle)


func _add_part(part_name: StringName, pos: Vector3, size: Vector3, mult: float, crit: bool,
		health: float) -> EnemyPart:
	var part := EnemyPart.new()
	part.position = pos
	_rig.add_child(part)
	part.setup(self, part_name, size, mult, crit, health)
	part.visual = Node3D.new()
	part.add_child(part.visual)
	part.flash_material = _material(COLOR_BODY)
	_parts[part_name] = part
	return part


func _add_mesh(part: EnemyPart, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	part.visual.add_child(node)


func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.55
	mat.metallic = 0.4
	mat.emission_enabled = true
	mat.emission_energy_multiplier = 0.0
	return mat
