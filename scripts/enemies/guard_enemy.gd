class_name GuardEnemy
extends Enemy
## Korporacyjny strażnik: maszyna z modułów (nogi, tułów, głowa, dwa ramiona).
## Głowa to punkt krytyczny (odstrzelenie = śmierć), prawe ramię trzyma broń
## (odstrzelenie = rozbrojenie). Strzela seriami po sygnale ostrzegawczym oka.
## Im szybciej leci gracz, tym gorzej trafia — mobilność jest obroną.
## Ciało budowane w kodzie (prototyp, do czasu modeli z Blendera).

@export_group("Parts")
@export var head_health: float = 45.0
@export var arm_health: float = 38.0

@export_group("Movement")
@export var move_speed: float = 2.6
@export var turn_speed: float = 6.0
@export var gravity: float = 22.0
## Obszar (XZ), w którym strażnik może się przemieszczać, np. dach budynku.
@export var patrol_bounds: AABB = AABB()

var _strafe_dir: float = 1.0
var _strafe_timer: float = 0.0


func _physics_process(delta: float) -> void:
	if _dead or not _find_player():
		return
	_update_sight(delta)
	if is_alert:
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


func get_aim_point() -> Vector3:
	return global_position + Vector3(0, 1.2, 0)


func _create_collision() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.9
	shape.shape = capsule
	shape.position.y = 0.95
	add_child(shape)


func _get_eye_position() -> Vector3:
	return global_position + Vector3(0, 1.66, 0)


func _on_part_broken(part: EnemyPart) -> void:
	if part.part_name == &"arm_r":
		is_armed = false
		_stop_firing()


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


func _build_body() -> void:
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
