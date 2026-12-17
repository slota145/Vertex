class_name HoundEnemy
extends Enemy
## Czworonóg („pies”): szybka maszyna bez broni palnej. Patroluje dachy po `PatrolNetwork`, po wykryciu
## gracza alarmuje stado i biegnie do niego po sieci (kładki, schody), z bliska przysiada (ostrzeżenie okiem)
## i skacze z ugryzieniem. Na gracza poza zasięgiem sieci (w powietrzu, na innym dachu) czeka najbliżej, jak się da.
## Części: tułów (bez zniszczenia), głowa z sensorem (krytyk) i cztery nogi — każda odstrzelona spowalnia,
## bez dwóch nóg nie skacze. Ciało budowane w kodzie (prototyp).

enum State { PATROL, CHASE, WAIT, WINDUP, LEAP, RECOVER }

const LEG_NAMES: Array[StringName] = [&"leg_fl", &"leg_fr", &"leg_bl", &"leg_br"]
const LEG_OFFSETS: Array[Vector3] = [
	Vector3(-0.2, 0.3, -0.38), Vector3(0.2, 0.3, -0.38), Vector3(-0.2, 0.3, 0.38), Vector3(0.2, 0.3, 0.38),
]
## Mnożnik prędkości wg liczby odstrzelonych nóg.
const LEG_SPEED: Array[float] = [1.0, 0.7, 0.45, 0.3, 0.2]

@export_group("Parts")
@export var head_health: float = 30.0
@export var leg_health: float = 22.0

@export_group("Movement")
@export var walk_speed: float = 2.4
@export var run_speed: float = 8.0
@export var turn_speed: float = 9.0
@export var gravity: float = 22.0
@export var patrol_radius: float = 25.0
@export var patrol_pause: Vector2 = Vector2(1.0, 3.0)
## Co tyle sekund nowa ścieżka do gracza.
@export var repath_time: float = 0.5
## Zaalarmowany pies podnosi alarm u innych psów w tym promieniu.
@export var pack_alert_radius: float = 25.0

@export_group("Attack")
@export var leap_range: float = 5.5
## Wysokość szczytu skoku nad dachem.
@export var leap_peak: float = 1.0
@export var windup_time: float = 0.4
@export var recover_time: float = 0.7
@export var bite_damage: float = 15.0
@export var bite_radius: float = 1.3

var network: PatrolNetwork
var state: State = State.PATROL
var legs_lost: int = 0

var _mover := PathFollower.new()
var _home: Vector3
var _wait: float = 0.0
var _state_time: float = 0.0
var _repath: float = 0.0
var _bitten: bool = false
var _network_checked: bool = false
var _gait: float = 0.0
var _pack_alerted: bool = false


func _physics_process(delta: float) -> void:
	if _dead or not _find_player():
		return
	if _update_knockback(delta):
		return
	if network == null and not _network_checked:
		_try_join_network()
	_update_sight(delta)
	_state_time += delta
	if is_alert and not _pack_alerted:
		_pack_alerted = true
		_alert_pack()
	if network == null:
		velocity.x = 0.0
		velocity.z = 0.0
		if is_alert:
			_face_point(_player.global_position, delta)
	elif is_alert:
		_update_hunt(delta)
	else:
		_update_patrol(delta)
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif state != State.LEAP:
		velocity.y = 0.0
	move_and_slide()
	_animate(delta)
	# Spadł z dachu: rozbija się.
	if network != null and global_position.y < _home.y - 15.0:
		_die(Vector3.ZERO)


func set_network(value: PatrolNetwork) -> void:
	network = value
	_network_checked = true
	_home = global_position
	_mover.clear()
	state = State.PATROL
	_wait = randf_range(0.0, patrol_pause.y)


func get_aim_point() -> Vector3:
	return global_position + Vector3(0, 0.75, 0)


func get_speed_mult() -> float:
	return LEG_SPEED[mini(legs_lost, LEG_SPEED.size() - 1)]


func _create_collision() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.1
	shape.shape = capsule
	shape.position.y = 0.55
	add_child(shape)


func _get_eye_position() -> Vector3:
	var head: EnemyPart = get_part(&"head")
	if head != null and not head.destroyed:
		return head.global_position
	return get_aim_point()


func _can_fire() -> bool:
	return false


func _part_kills(part: EnemyPart) -> bool:
	return part.part_name == &"head"


func _on_part_broken(part: EnemyPart) -> void:
	if LEG_NAMES.has(part.part_name):
		legs_lost += 1


func _on_calm() -> void:
	_pack_alerted = false
	state = State.PATROL
	_mover.clear()
	_wait = randf_range(patrol_pause.x, patrol_pause.y)


func _on_respawn() -> void:
	legs_lost = 0
	_pack_alerted = false
	state = State.PATROL
	_mover.clear()


func _try_join_network() -> void:
	_network_checked = true
	var city := get_tree().get_first_node_in_group("city") as GrayboxCity
	if city != null and city.patrol_network != null:
		set_network(city.patrol_network)


func _alert_pack() -> void:
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var hound := node as HoundEnemy
		if hound != null and hound != self and not hound.is_alert \
				and hound.global_position.distance_to(global_position) < pack_alert_radius:
			hound.alert()


# --- patrol -----------------------------------------------------------------

func _update_patrol(delta: float) -> void:
	if _mover.is_active():
		_move_along(walk_speed, delta)
		return
	velocity.x = 0.0
	velocity.z = 0.0
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = randf_range(patrol_pause.x, patrol_pause.y)
	var here: int = network.nearest(global_position)
	var candidates: Array[int] = network.points_near(_home, patrol_radius)
	for attempt: int in 5:
		if here < 0 or candidates.is_empty():
			return
		var target: int = candidates[randi() % candidates.size()]
		if network.is_link(target) or target == here:
			continue
		var path: PackedVector3Array = network.find_path(here, target)
		if path.size() >= 2 and PatrolNetwork.path_length(path) < patrol_radius * 2.5:
			_mover.set_path(path, global_position)
			return


# --- polowanie --------------------------------------------------------------

func _update_hunt(delta: float) -> void:
	var target: Vector3 = _player.global_position
	match state:
		State.PATROL, State.CHASE, State.WAIT:
			if _can_leap():
				_enter(State.WINDUP)
				return
			_repath -= delta
			if _repath <= 0.0:
				_repath = repath_time
				_plan_chase()
			if state == State.CHASE and _mover.is_active():
				_move_along(run_speed, delta)
			else:
				velocity.x = 0.0
				velocity.z = 0.0
				_face_point(target, delta)
		State.WINDUP:
			velocity.x = 0.0
			velocity.z = 0.0
			_face_point(target, delta)
			_set_eye_glow(clampf(_state_time / windup_time, 0.0, 1.0))
			if _state_time >= windup_time:
				_leap()
		State.LEAP:
			_check_bite()
			if _state_time > 0.15 and is_on_floor():
				velocity.x = 0.0
				velocity.z = 0.0
				_enter(State.RECOVER)
		State.RECOVER:
			velocity.x = move_toward(velocity.x, 0.0, 30.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 30.0 * delta)
			_face_point(target, delta)
			if _state_time >= recover_time:
				_repath = 0.0
				_enter(State.CHASE)


func parry_reflects() -> bool:
	return false


## Sparowane ugryzienie: pies odbija się mocno do tyłu i dłużej dochodzi do siebie.
func on_parried(stagger: float) -> void:
	_alert()
	var away: Vector3 = global_position - _player.global_position
	away.y = 0.0
	away = away.normalized() if away.length_squared() > 0.01 else -global_basis.z
	velocity = away * 9.0 + Vector3.UP * 3.0
	_enter(State.RECOVER)
	_state_time = -stagger


func _enter(next: State) -> void:
	state = next
	_state_time = 0.0
	if next != State.WINDUP:
		_set_eye_glow(0.0)


## Ścieżka do punktu sieci pod graczem; gdy gracz jest poza siecią, do najbliższego punktu, z którego go widać.
func _plan_chase() -> void:
	var here: int = network.nearest(global_position)
	var player_pos: Vector3 = _player.global_position
	var goal: int = network.nearest(player_pos, 3.0, 2.5)
	if goal < 0:
		goal = network.nearest(player_pos, 14.0, 60.0)
	if here < 0 or goal < 0:
		_enter(State.WAIT)
		return
	if here == goal:
		# Ten sam punkt sieci: ostatnie metry prosto do gracza (jest najwyżej 3 m od punktu).
		_mover.set_path(PackedVector3Array([global_position, network.get_point(goal)]), global_position)
		state = State.CHASE
		return
	var path: PackedVector3Array = network.find_path(here, goal)
	if path.size() < 2:
		_enter(State.WAIT)
		return
	_mover.set_path(path, global_position)
	if state != State.CHASE:
		_enter(State.CHASE)


## Skok z ugryzieniem: gracz blisko, na podobnej wysokości, widoczny i stoi tam, gdzie da się wylądować.
func _can_leap() -> bool:
	if legs_lost >= 2 or not _sees_player or not is_on_floor():
		return false
	var to_player: Vector3 = _player.global_position - global_position
	if absf(to_player.y) > 1.6 or Vector2(to_player.x, to_player.z).length() > leap_range:
		return false
	return network.nearest(_player.global_position, 2.0, 1.6) >= 0


func _leap() -> void:
	var to_player: Vector3 = _player.global_position - global_position
	var flat := Vector3(to_player.x, 0.0, to_player.z)
	var up_speed: float = sqrt(2.0 * gravity * leap_peak)
	var air_time: float = 2.0 * up_speed / gravity
	var speed: float = clampf(flat.length() / air_time, 3.0, 14.0)
	velocity = flat.normalized() * speed + Vector3.UP * up_speed
	_bitten = false
	_enter(State.LEAP)
	Fx.play_sound_3d(Fx.PART_BREAK, global_position, -6.0, 0.2)


func _check_bite() -> void:
	if _bitten:
		return
	var center: Vector3 = _player.global_position + Vector3(0, 0.9, 0)
	if (global_position + Vector3(0, 0.7, 0)).distance_to(center) > bite_radius:
		return
	_bitten = true
	_player.take_damage(bite_damage, global_position, self)
	_player.add_trauma(0.35)
	Fx.sparks(center, (global_position - center).normalized(), COLOR_FIRE, 10, 4.0, 0.04, 0.3)
	# Odbicie od gracza (nie przelatuje przez niego).
	velocity.x *= -0.25
	velocity.z *= -0.25


func _move_along(speed: float, delta: float) -> void:
	var move: Vector3 = _mover.step(global_position, speed * get_speed_mult(), delta)
	velocity.x = move.x
	velocity.z = move.z
	if move.length_squared() > 0.01:
		_face_direction(move, delta)


func _face_point(point: Vector3, delta: float) -> void:
	_face_direction(Vector3(point.x - global_position.x, 0.0, point.z - global_position.z), delta)


func _face_direction(dir: Vector3, delta: float) -> void:
	if dir.length_squared() < 0.01:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-turn_speed * delta))


## Chód: nogi machają w parach po przekątnej, przy przysiadzie przed skokiem tułów zjeżdża w dół.
func _animate(delta: float) -> void:
	if _rig == null:
		return
	var speed: float = Vector2(velocity.x, velocity.z).length()
	_gait += delta * (3.0 + speed * 1.6)
	var swing: float = clampf(speed / run_speed, 0.0, 1.0) * 0.7
	for i: int in LEG_NAMES.size():
		var leg: EnemyPart = get_part(LEG_NAMES[i])
		if leg == null or leg.destroyed or leg.visual == null:
			continue
		var phase: float = 0.0 if i == 0 or i == 3 else PI
		leg.visual.rotation.x = sin(_gait + phase) * swing
	var crouch: float = 0.0
	if state == State.WINDUP:
		crouch = 0.18
	elif state == State.LEAP:
		crouch = -0.05
	_rig.position.y = lerpf(_rig.position.y, -crouch, 1.0 - exp(-12.0 * delta))
	_rig.rotation.x = lerpf(_rig.rotation.x, 0.25 if state == State.LEAP else 0.0, 1.0 - exp(-10.0 * delta))


func _build_body() -> void:
	var dark: StandardMaterial3D = _material(COLOR_DARK)

	var torso: EnemyPart = _add_part(&"torso", Vector3(0, 0.72, 0), Vector3(0.5, 0.42, 1.1), 1.0, false, -1.0)
	_add_mesh(torso, Vector3(0.46, 0.38, 1.05), Vector3.ZERO, torso.flash_material)
	_add_mesh(torso, Vector3(0.3, 0.08, 0.7), Vector3(0, 0.22, 0.05), dark)
	_add_mesh(torso, Vector3(0.04, 0.02, 0.6), Vector3(0, 0.265, 0.05), _eye_material)
	# Antena-ogon z tyłu.
	var tail: MeshInstance3D = _add_mesh(torso, Vector3(0.04, 0.04, 0.45), Vector3(0, 0.2, 0.68), dark)
	tail.rotation.x = 0.5

	var head: EnemyPart = _add_part(&"head", Vector3(0, 0.92, -0.72), Vector3(0.3, 0.28, 0.4), 2.0, true, head_health)
	_add_mesh(head, Vector3(0.28, 0.24, 0.38), Vector3.ZERO, head.flash_material)
	_add_mesh(head, Vector3(0.22, 0.06, 0.02), Vector3(0, 0.03, -0.195), _eye_material)
	_add_mesh(head, Vector3(0.22, 0.08, 0.26), Vector3(0, -0.14, -0.08), dark)

	for i: int in LEG_NAMES.size():
		var leg: EnemyPart = _add_part(LEG_NAMES[i], LEG_OFFSETS[i], Vector3(0.14, 0.6, 0.14), 0.7, false, leg_health)
		_add_mesh(leg, Vector3(0.12, 0.58, 0.12), Vector3.ZERO, leg.flash_material)
		_add_mesh(leg, Vector3(0.16, 0.06, 0.2), Vector3(0, -0.28, -0.03), dark)
