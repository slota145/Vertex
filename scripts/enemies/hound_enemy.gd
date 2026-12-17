class_name HoundEnemy
extends Enemy
## Czworonóg („pies”): szybka maszyna bez broni palnej. Patroluje dachy po `PatrolNetwork`, po wykryciu
## gracza alarmuje stado i biegnie do niego po sieci (kładki, schody), z bliska przysiada (ostrzeżenie okiem)
## i skacze z ugryzieniem. Na gracza poza zasięgiem sieci (w powietrzu, na innym dachu) czeka najbliżej, jak się da.
## Części: tułów (bez zniszczenia), głowa z sensorem (krytyk) i cztery nogi — każda odstrzelona spowalnia,
## bez dwóch nóg nie skacze. Ciało = model `hound.glb` (`tools/blender/build_hound.py`): człony z originami
## w stawach, a `_animate` liczy trucht, galop, przysiad, skok z otwartą paszczą, lądowanie, kulenie bez nóg
## i lot po odrzucie (IK nóg do punktów na ziemi).

enum State { PATROL, CHASE, WAIT, WINDUP, LEAP, RECOVER }

const LEG_NAMES: Array[StringName] = [&"leg_fl", &"leg_fr", &"leg_bl", &"leg_br"]
const LEG_OFFSETS: Array[Vector3] = [
	Vector3(-0.2, 0.3, -0.38), Vector3(0.2, 0.3, -0.38), Vector3(-0.2, 0.3, 0.38), Vector3(0.2, 0.3, 0.38),
]
## Mnożnik prędkości wg liczby odstrzelonych nóg.
const LEG_SPEED: Array[float] = [1.0, 0.7, 0.45, 0.3, 0.2]
const MODEL_PATH: String = "res://assets/models/enemies/hound.glb"
## Jasny pancerz (koncept E2); elita zostaje złota.
const COLOR_ARMOR := Color(0.8, 0.82, 0.85)
## Łapy w spoczynku (układ wroga, na ziemi) i przesunięcie nadgarstka / stawu skokowego nad łapą.
const PAW_REST: Array[Vector3] = [
	Vector3(-0.2, 0.0, -0.4), Vector3(0.2, 0.0, -0.4), Vector3(-0.2, 0.0, 0.36), Vector3(0.2, 0.0, 0.36),
]
const WRIST_ABOVE_PAW := Vector3(0.0, 0.13, 0.05)
const HOCK_ABOVE_PAW := Vector3(0.0, 0.2, 0.07)
## Fazy nóg w cyklu: trucht (po przekątnej) i galop (obrotowy).
const TROT_PHASE: Array[float] = [0.0, 0.5, 0.5, 0.0]
const GALLOP_PHASE: Array[float] = [0.0, 0.12, 0.55, 0.67]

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

## Człony modelu: nazwa -> węzeł, część, staw w spoczynku (układ wroga), transformacja lokalna w spoczynku.
var _nodes: Dictionary = {}
var _node_part: Dictionary = {}
var _rest: Dictionary = {}
var _rest_local: Dictionary = {}
var _run_w: float = 0.0
var _crouch_w: float = 0.0
var _leap_w: float = 0.0
var _knock_w: float = 0.0
var _jaw: float = 0.0
var _body_pitch: float = 0.0
var _body_roll: float = 0.0
var _body_drop: float = 0.0
var _time: float = 0.0


func _physics_process(delta: float) -> void:
	if _dead or not _find_player():
		return
	if _update_knockback(delta):
		_animate(delta)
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
			_face_point(_target_pos(), delta)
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
	var target: Vector3 = _target_pos()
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
	var player_pos: Vector3 = _target_pos()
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
	var to_player: Vector3 = _target_pos() - global_position
	if absf(to_player.y) > 1.6 or Vector2(to_player.x, to_player.z).length() > leap_range:
		return false
	return network.nearest(_target_pos(), 2.0, 1.6) >= 0


func _leap() -> void:
	var to_player: Vector3 = _target_pos() - global_position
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
	var center: Vector3 = _target_pos() + Vector3(0, 0.9, 0)
	if (global_position + Vector3(0, 0.7, 0)).distance_to(center) > bite_radius:
		return
	_bitten = true
	if is_targeting_decoy():
		_decoy.take_hit(bite_damage)
	else:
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


## Rig wroga (strefy trafień): przysiad przed skokiem i pochylenie w locie jak dotąd; model ma własną pozę.
func _animate(delta: float) -> void:
	if _rig == null:
		return
	var k: float = 1.0 if delta <= 0.0 else 1.0 - exp(-12.0 * delta)
	var rig_crouch: float = 0.18 if state == State.WINDUP else (-0.05 if state == State.LEAP else 0.0)
	_rig.position.y = lerpf(_rig.position.y, -rig_crouch, k)
	_rig.rotation.x = lerpf(_rig.rotation.x, 0.25 if state == State.LEAP else 0.0, 1.0 if delta <= 0.0 else 1.0 - exp(-10.0 * delta))
	_pose_model(delta)


func _build_body() -> void:
	var dark: StandardMaterial3D = _material(COLOR_DARK)
	var model: Node3D = _load_model(MODEL_PATH)
	_nodes.clear()
	_node_part.clear()

	var torso: EnemyPart = _add_part(&"torso", Vector3(0, 0.72, 0), Vector3(0.5, 0.42, 1.1), 1.0, false, -1.0)
	var head: EnemyPart = _add_part(&"head", Vector3(0, 0.92, -0.72), Vector3(0.3, 0.28, 0.4), 2.0, true, head_health)
	var parts: Array[EnemyPart] = [torso, head]
	for i: int in LEG_NAMES.size():
		parts.append(_add_part(LEG_NAMES[i], LEG_OFFSETS[i], Vector3(0.14, 0.6, 0.14), 0.7, false, leg_health))
	for part: EnemyPart in parts:
		if not is_elite:
			part.flash_material.albedo_color = COLOR_ARMOR
		var node: Node3D = _attach_model_node(model, String(part.part_name), part, dark)
		if node != null:
			_collect(node, part, part.position + node.transform.origin)
	if model != null:
		model.free()
	_gait = 0.0
	_run_w = 0.0
	_crouch_w = 0.0
	_leap_w = 0.0
	_knock_w = 0.0
	_jaw = 0.0
	_body_pitch = 0.0
	_body_roll = 0.0
	_body_drop = 0.0
	_pose_model(0.0)


func _collect(node: Node3D, part: EnemyPart, pivot: Vector3) -> void:
	var key := StringName(node.name)
	_nodes[key] = node
	_node_part[key] = part
	_rest[key] = pivot
	_rest_local[key] = node.transform
	for child: Node in node.get_children():
		var child_3d := child as Node3D
		if child_3d != null:
			_collect(child_3d, part, pivot + child_3d.transform.origin)


# --- animacja modelu ----------------------------------------------------------
# Pozy w układzie wroga (stopy = 0, przód = -Z): tułów -> szyja -> głowa (FK), nogi przez IK do łap.

## `delta` = 0 ustawia pozę od razu.
func _pose_model(delta: float) -> void:
	if not _nodes.has(&"torso") or _dead:
		return
	var k: float = 1.0 if delta <= 0.0 else 1.0 - exp(-10.0 * delta)
	_time += delta
	var in_tree: bool = is_inside_tree()
	var local_vel: Vector3 = global_basis.inverse() * velocity if in_tree else Vector3.ZERO
	var flat := Vector3(local_vel.x, 0.0, local_vel.z)
	var speed: float = flat.length()
	var knocked: bool = is_stunned() or _held
	var grounded: bool = not in_tree or is_on_floor()
	var move_w: float = clampf(speed / 0.8, 0.0, 1.0) if grounded and not knocked else 0.0
	_run_w = lerpf(_run_w, clampf((speed - 3.0) / 3.5, 0.0, 1.0), k)
	_crouch_w = lerpf(_crouch_w, 1.0 if state == State.WINDUP and not knocked else 0.0, k)
	_leap_w = lerpf(_leap_w, 1.0 if state == State.LEAP and not knocked else 0.0, 1.0 if delta <= 0.0 else 1.0 - exp(-14.0 * delta))
	_knock_w = lerpf(_knock_w, 1.0 if knocked else 0.0, k)
	var cycle: float = lerpf(0.75, 1.7, _run_w)
	_gait = fmod(_gait + speed * delta / cycle, 1.0)
	var landing: float = 0.0
	var stumble: float = 0.0
	if state == State.RECOVER and not knocked:
		landing = clampf(1.0 - _state_time / 0.25, 0.0, 1.0)
		stumble = clampf(1.0 - _state_time / maxf(recover_time, 0.1), 0.0, 1.0)

	# odstrzelone nogi: tułów opada w stronę brakujących, chód kuleje
	var tilt_pitch: float = 0.0
	var tilt_roll: float = 0.0
	for i: int in LEG_NAMES.size():
		var leg: EnemyPart = get_part(LEG_NAMES[i])
		if leg == null or leg.destroyed:
			tilt_roll -= signf(PAW_REST[i].x) * 0.11
			tilt_pitch += -0.09 if PAW_REST[i].z < 0.0 else 0.07
	var limp: float = minf(legs_lost, 2) * 0.5 * move_w

	# tułów
	var bob: float = move_w * (0.015 + 0.035 * _run_w) * (0.5 - 0.5 * cos(TAU * 2.0 * _gait))
	bob += limp * 0.05 * absf(sin(TAU * _gait))
	var drop: float = bob + 0.13 * _crouch_w + 0.035 * minf(legs_lost, 3) + 0.08 * landing - 0.06 * _leap_w
	var pitch: float = sin(TAU * _gait) * 0.07 * _run_w * move_w - 0.07 * _crouch_w - 0.16 * landing + tilt_pitch
	if _leap_w > 0.01 and in_tree:
		pitch += clampf(velocity.y / 7.0, -0.35, 0.35) * _leap_w
	var roll: float = tilt_roll + sin(_time * 15.0) * 0.12 * stumble + sin(TAU * _gait) * 0.05 * limp
	var knock_dir: Vector3 = Vector3(_knock_velocity.x, 0.0, _knock_velocity.z) if knocked else Vector3.ZERO
	if knock_dir.length_squared() > 0.01 and in_tree:
		knock_dir = global_basis.inverse() * knock_dir.normalized()
	roll += (1.1 + 0.15 * sin(_time * 9.0)) * _knock_w * (signf(knock_dir.x) if absf(knock_dir.x) > 0.2 else 1.0)
	pitch += 0.4 * _knock_w * (-signf(knock_dir.z) if absf(knock_dir.z) > 0.2 else 0.0)
	_body_drop = lerpf(_body_drop, drop, k)
	_body_pitch = lerpf(_body_pitch, pitch, k)
	_body_roll = lerpf(_body_roll, roll, k)
	var torso_rest: Vector3 = _rest[&"torso"]
	var body_x := Transform3D(EnemyLimbIK.ypr(0.0, _body_pitch, _body_roll), torso_rest - Vector3(0, _body_drop, 0))
	_place(&"torso", body_x)

	# szyja, głowa, żuchwa
	var neck_pitch: float = -0.12 * _run_w * move_w - 0.3 * _crouch_w + 0.25 * _leap_w - 0.2 * landing + 0.3 * _knock_w
	neck_pitch -= _body_pitch * 0.5
	neck_pitch += sin(TAU * 2.0 * _gait) * 0.04 * move_w
	var neck_x: Transform3D = body_x * Transform3D(Basis(Vector3.RIGHT, neck_pitch), _rest[&"neck"] - torso_rest)
	_set_local(&"neck", Basis(Vector3.RIGHT, neck_pitch))
	var head_pitch: float = 0.2 * _crouch_w - 0.1 * _leap_w + 0.15 * landing - 0.2 * _knock_w
	var head_x: Transform3D = neck_x * Transform3D(Basis(Vector3.RIGHT, head_pitch), _rest[&"head"] - _rest[&"neck"])
	_place(&"head", head_x)
	var jaw_open: float = 0.04 + 0.03 * sin(_time * 7.0) * move_w
	if state == State.WINDUP:
		jaw_open = 0.3
	elif state == State.LEAP:
		jaw_open = 0.15 if _bitten else 0.8
	if knocked:
		jaw_open = 0.55
	_jaw = lerpf(_jaw, jaw_open, 1.0 if delta <= 0.0 else 1.0 - exp(-(25.0 if jaw_open < _jaw else 12.0) * delta))
	_set_local(&"jaw", Basis(Vector3.RIGHT, -_jaw))

	# ogon (ozdoba): merda w patrolu, w galopie leci za psem, w skoku i przysiadzie w górę
	var wag: float = sin(_time * (6.0 + speed)) * (0.35 * (1.0 - _run_w) + 0.12)
	var tail_lift: float = 0.2 - 0.25 * _run_w * move_w + 0.35 * _crouch_w + 0.4 * _leap_w - 0.3 * _knock_w
	for i: int in 3:
		var key := StringName("tail_%d" % (i + 1))
		var phase: float = float(i) * 0.7
		_set_local(key, Basis(Vector3.UP, sin(_time * (6.0 + speed) - phase) * absf(wag) * (0.5 + 0.3 * i) * signf(wag + 0.0001))
				* Basis(Vector3.RIGHT, tail_lift * (1.0 - 0.3 * i) - 0.12 * i + sin(TAU * 2.0 * _gait + phase) * 0.15 * _run_w))

	# nogi
	var dir: Vector3 = flat / speed if speed > 0.05 else Vector3.ZERO
	var stance: float = lerpf(0.6, 0.38, _run_w)
	var half: float = minf(cycle * stance * 0.5, 0.28)
	var lift: float = lerpf(0.08, 0.15, _run_w) * (1.0 + limp * 0.5)
	for i: int in LEG_NAMES.size():
		var leg_name: StringName = LEG_NAMES[i]
		if not _nodes.has(leg_name) or (_node_part[leg_name] as EnemyPart).destroyed:
			continue
		var front: bool = i < 2
		var t: float = fmod(_gait + lerpf(TROT_PHASE[i], GALLOP_PHASE[i], _run_w), 1.0)
		var offset: float
		var up: float = 0.0
		var curl: float = 0.0
		if t < stance:
			offset = lerpf(half, -half, t / stance)
		else:
			var u: float = (t - stance) / (1.0 - stance)
			offset = lerpf(-half, half, smoothstep(0.0, 1.0, u))
			up = sin(u * PI) * lift
			curl = sin(u * PI)
		if not front:
			offset *= 0.8
		var paw: Vector3 = PAW_REST[i] + (dir * offset + Vector3.UP * up) * move_w
		curl *= move_w
		if _crouch_w > 0.01:
			paw += Vector3(0.0, 0.0, (-0.05 if front else 0.07) * _crouch_w)
		var joint: Vector3 = body_x * (_rest[leg_name] - torso_rest)
		if _leap_w > 0.01:
			var reach: Vector3 = Vector3(0.0, -0.3, -0.34) if front else Vector3(0.0, -0.34, 0.4)
			paw = paw.lerp(joint + body_x.basis * reach, _leap_w)
			curl = maxf(curl, 0.6 * _leap_w)
		if landing > 0.0 and front:
			paw += Vector3(0.0, 0.0, -0.08 * landing)
		if _knock_w > 0.01:
			var flail := Vector3(sin(_time * 13.0 + i * 1.7) * 0.12, -0.32, cos(_time * 11.0 + i * 2.3) * 0.15)
			paw = paw.lerp(joint + body_x.basis * flail, _knock_w)
			curl = maxf(curl, 0.5 * _knock_w)
		if limp > 0.0 and legs_lost > 0:
			# zdrowe nogi stawiają krótsze, szybsze kroki pod środkiem ciężkości
			paw.x *= 1.0 - 0.15 * limp
		_pose_leg(leg_name, front, joint, paw, body_x, curl)


func _pose_leg(leg: StringName, front: bool, joint: Vector3, paw: Vector3, body_x: Transform3D, curl: float) -> void:
	var lower := StringName(String(leg) + "_lower")
	var foot := StringName(String(leg) + "_paw")
	var paw_rest: Vector3 = PAW_REST[LEG_NAMES.find(leg)]
	var above: Vector3 = WRIST_ABOVE_PAW if front else HOCK_ABOVE_PAW
	var l1: float = (_rest[leg] - _rest[lower]).length()
	var l2: float = (_rest[lower] - _rest[foot]).length()
	var side: Vector3 = body_x.basis * Vector3.RIGHT
	# skulenie łapy w powietrzu: nadgarstek / staw skokowy przesuwa się do tyłu
	var target: Vector3 = paw + body_x.basis * (above + Vector3(0.0, 0.0, 0.0))
	var foot_dir: Vector3 = (paw - target)
	foot_dir = foot_dir.rotated(side, (0.9 if front else -0.6) * curl).normalized()
	target = paw - foot_dir * (_rest[foot] - paw_rest).length()
	var pole: Vector3 = body_x.basis * (Vector3.BACK if front else Vector3.FORWARD)
	var knee: Vector3 = EnemyLimbIK.two_bone(joint, target, l1, l2, pole)
	var reach: Vector3 = knee + (target - knee).normalized() * l2
	var upper_x: Transform3D = EnemyLimbIK.bone(joint, knee, _rest[lower] - _rest[leg], Vector3.RIGHT, side)
	var lower_x: Transform3D = EnemyLimbIK.bone(knee, reach, _rest[foot] - _rest[lower], Vector3.RIGHT, side)
	var paw_x: Transform3D = EnemyLimbIK.bone(reach, reach + foot_dir, paw_rest - _rest[foot], Vector3.RIGHT, side)
	_place(leg, upper_x)
	_place(lower, lower_x, upper_x)
	_place(foot, paw_x, lower_x)


## Obrót członu-dziecka (szyja, żuchwa, ogon) wokół jego stawu.
func _set_local(key: StringName, rot: Basis) -> void:
	var node: Node3D = _nodes.get(key) as Node3D
	var part: EnemyPart = _node_part.get(key) as EnemyPart
	if node == null or part == null or part.destroyed:
		return
	node.transform = Transform3D(rot, (_rest_local[key] as Transform3D).origin)


## Ustawia człon w pozie `xform` (układ wroga). Bez `parent_x` węzeł siedzi w `part.visual`.
func _place(key: StringName, xform: Transform3D, parent_x: Variant = null) -> void:
	var node: Node3D = _nodes.get(key) as Node3D
	var part: EnemyPart = _node_part.get(key) as EnemyPart
	if node == null or part == null or part.destroyed or part.visual == null:
		return
	if parent_x == null:
		node.transform = (_rig.transform * part.transform).affine_inverse() * xform
	else:
		node.transform = (parent_x as Transform3D).affine_inverse() * xform
