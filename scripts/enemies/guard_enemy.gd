class_name GuardEnemy
extends Enemy
## Korporacyjny strażnik: maszyna z modułów (nogi, tułów, głowa, dwa ramiona).
## Głowa to punkt krytyczny (odstrzelenie = śmierć), prawe ramię trzyma broń
## (odstrzelenie = rozbrojenie). Strzela seriami po sygnale ostrzegawczym oka.
## Im szybciej leci gracz, tym gorzej trafia — mobilność jest obroną.
## Z siecią patrolową (`PatrolNetwork`, daje ją miasto) chodzi po dachach, kładkach i schodach, a po
## wykryciu gracza biegnie do osłony od jego strony: za niską kuca i wstaje do serii, zza wysokiej
## wychyla się w bok. Bez sieci tylko stoi i przesuwa się w `patrol_bounds`.
## Ciało = model `guard.glb` (`tools/blender/build_guard.py`): człony z originami w stawach, pozy (chód, bieg,
## kucanie, celowanie, odrzut broni, zachwianie) liczy `_animate` przez IK nóg i rąk.

enum State { PATROL, MOVE_TO_COVER, HIDE, PEEK, EXPOSED }

const MODEL_PATH: String = "res://assets/models/enemies/guard.glb"
## Jasny pancerz (koncept E1); elita zostaje złota.
const COLOR_ARMOR := Color(0.8, 0.82, 0.85)
## Wysokość originu miednicy w spoczynku i w przyklęku, wysokość kostki.
const REST_PELVIS_Y: float = 0.94
const CROUCH_PELVIS_Y: float = 0.5
const ANKLE_Y: float = 0.1
## Pozy broni w układzie tułowia (origin = środek chwytu prawej dłoni, lufa = -Z): nisko w patrolu,
## jedną ręką przy biegu, w górę za osłoną.
const RIFLE_LOW := Transform3D(Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, -0.45), Vector3(0.14, 0.03, -0.26))
const RIFLE_RUN := Transform3D(Basis(Vector3.UP, 0.1) * Basis(Vector3.RIGHT, -1.05), Vector3(0.3, -0.08, -0.06))
const RIFLE_HIDE := Transform3D(Basis(Vector3.UP, 0.45) * Basis(Vector3.RIGHT, 1.15) * Basis(Vector3.BACK, -0.3),
		Vector3(0.1, 0.1, -0.2))
## Kolba przy celowaniu: przesunięcie od barku (układ tułowia).
const SHOULDER_POCKET := Vector3(-0.07, -0.07, -0.03)
## Środek pięści względem nadgarstka (dłoń w spoczynku zwisa w dół).
const PALM_OFFSET := Vector3(0.0, -0.065, 0.0)

@export_group("Parts")
@export var head_health: float = 45.0
@export var arm_health: float = 38.0

@export_group("Movement")
@export var move_speed: float = 2.6
@export var turn_speed: float = 6.0
@export var gravity: float = 22.0
## Obszar (XZ), w którym strażnik może się przemieszczać, np. dach budynku (bez sieci patrolowej).
@export var patrol_bounds: AABB = AABB()

@export_group("Patrol and cover")
@export var walk_speed: float = 2.0
@export var run_speed: float = 4.6
## Jak daleko od miejsca startu strażnik wybiera cele patrolu.
@export var patrol_radius: float = 35.0
## Jeśli niepusty: cele patrolu tylko w tym prostokącie (np. piętro wieży); do walki strażnik i tak wychodzi.
@export var patrol_zone: AABB = AABB()
@export var patrol_pause: Vector2 = Vector2(1.5, 4.0)
## Promień szukania osłony po wykryciu gracza.
@export var cover_search_radius: float = 16.0
## Osłona bliżej gracza niż tyle się nie liczy.
@export var cover_min_distance: float = 7.0
@export var hide_time: Vector2 = Vector2(1.0, 2.2)
@export var peek_time_max: float = 3.0
@export var crouch_depth: float = 0.8

var network: PatrolNetwork
var state: State = State.PATROL
## Punkt sieci z osłoną, którą strażnik zajmuje (-1 = brak).
var cover_id: int = -1

var _strafe_dir: float = 1.0
var _strafe_timer: float = 0.0
var _home: Vector3
var _mover := PathFollower.new()
var _wait: float = 0.0
var _state_time: float = 0.0
var _phase_left: float = 0.0
var _cover_kind: PatrolNetwork.Cover = PatrolNetwork.Cover.NONE
var _peek_pos: Vector3 = Vector3.INF
var _crouch: float = 0.0
var _crouch_target: float = 0.0
var _was_firing: bool = false
var _network_checked: bool = false
var _cover_retry: float = 0.0

## Ułożenie dłoni na broni (w układzie broni): prawa na chwycie, lewa pod łożem dłonią do góry.
static var _hand_r_grip: Basis = EnemyLimbIK.aim(Vector3.DOWN, Vector3.LEFT, Vector3(0.0, -0.35, -1.0).normalized(), Vector3.LEFT)
static var _hand_l_grip: Basis = EnemyLimbIK.aim(Vector3.DOWN, Vector3.RIGHT, Vector3(0.15, 0.0, -1.0).normalized(), Vector3.UP)

## Człony modelu: nazwa -> węzeł, część, staw w spoczynku (układ wroga).
var _nodes: Dictionary = {}
var _node_part: Dictionary = {}
var _rest: Dictionary = {}
var _gait: float = 0.0
var _run_w: float = 0.0
var _aim_w: float = 0.0
var _hide_w: float = 0.0
var _recoil: float = 0.0
var _prev_burst: int = 0
## Zachwianie: kierunek (układ wroga) × siła.
var _flinch: Vector3 = Vector3.ZERO
var _aim_dir: Vector3 = Vector3.FORWARD
var _rifle_pose: Transform3D = Transform3D.IDENTITY
var _rifle_pose_set: bool = false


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
	if network == null:
		if is_alert:
			_face_player(delta)
			_update_strafe(delta)
			_update_weapon(delta)
		else:
			velocity.x = 0.0
			velocity.z = 0.0
	elif is_alert:
		_update_combat(delta)
	else:
		_update_patrol(delta)
	_update_crouch(delta)
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0
	move_and_slide()
	_animate(delta)


## Podłącza strażnika do sieci patrolowej (miasto woła po jej zbudowaniu; strażnicy ze zleceń sami).
func set_network(value: PatrolNetwork) -> void:
	_leave_cover()
	network = value
	_network_checked = true
	state = State.PATROL
	_home = global_position
	_mover.clear()
	_wait = randf_range(0.0, patrol_pause.y)


## Idzie po sieci do punktu najbliższego `target` (jak w patrolu); false = brak drogi.
func walk_to(target: Vector3) -> bool:
	if network == null:
		return false
	var path: PackedVector3Array = network.find_path(network.nearest(global_position),
			network.nearest(target))
	if path.size() < 2:
		return false
	_set_path(path)
	return true


func is_crouching() -> bool:
	return _crouch > 0.5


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
	return global_position + Vector3(0, 1.66 - crouch_depth * _crouch, 0)


func _can_fire() -> bool:
	if not super._can_fire():
		return false
	return network == null or state == State.PEEK or state == State.EXPOSED


func on_part_hit(part: EnemyPart, result: HitResult, normal: Vector3, impulse: Vector3) -> void:
	super(part, result, normal, impulse)
	if is_alive():
		var dir: Vector3 = impulse if impulse.length_squared() > 0.01 else -normal
		_add_flinch(dir, clampf(result.damage / 40.0, 0.12, 0.7) + (0.5 if result.part_destroyed else 0.0))


func on_parried(stagger: float) -> void:
	super(stagger)
	_add_flinch(global_basis.z, 1.0)


func _on_part_broken(part: EnemyPart) -> void:
	if part.part_name == &"arm_r":
		is_armed = false
		_stop_firing()


func _on_calm() -> void:
	_leave_cover()
	state = State.PATROL
	_mover.clear()
	_wait = randf_range(patrol_pause.x, patrol_pause.y)


func _on_died() -> void:
	_leave_cover()


func _on_respawn() -> void:
	state = State.PATROL
	_crouch = 0.0
	_crouch_target = 0.0
	_mover.clear()
	_wait = randf_range(patrol_pause.x, patrol_pause.y)


func _try_join_network() -> void:
	# Jedno sprawdzenie: strażnicy sprzed zbudowania sieci dostaną ją od miasta.
	_network_checked = true
	var city := get_tree().get_first_node_in_group("city") as GrayboxCity
	if city != null and city.patrol_network != null:
		set_network(city.patrol_network)


# --- patrol -----------------------------------------------------------------

func _update_patrol(delta: float) -> void:
	_crouch_target = 0.0
	if _mover.is_active():
		if _follow_path(walk_speed, delta):
			_mover.clear()
			_wait = randf_range(patrol_pause.x, patrol_pause.y)
		return
	velocity.x = 0.0
	velocity.z = 0.0
	_wait -= delta
	if _wait <= 0.0:
		_pick_patrol_target()


## Losowy punkt sieci w promieniu patrolu (najchętniej na innym dachu), do którego da się dojść.
func _pick_patrol_target() -> void:
	_wait = randf_range(patrol_pause.x, patrol_pause.y)
	var here: int = network.nearest(global_position)
	if here < 0:
		return
	var candidates: Array[int] = network.points_near(_home, patrol_radius)
	if patrol_zone.size != Vector3.ZERO:
		candidates = candidates.filter(func(id: int) -> bool: return patrol_zone.has_point(network.get_point(id)))
	for attempt: int in 6:
		if candidates.is_empty():
			return
		var target: int = candidates[randi() % candidates.size()]
		if network.is_link(target) or target == here:
			continue
		var path: PackedVector3Array = network.find_path(here, target)
		if path.size() >= 2 and PatrolNetwork.path_length(path) < patrol_radius * 2.5:
			_set_path(path)
			return


func _set_path(path: PackedVector3Array) -> void:
	_mover.set_path(path, global_position)


## Idzie do kolejnych punktów ścieżki; true = dotarł do końca (albo utknął).
func _follow_path(speed: float, delta: float) -> bool:
	var move: Vector3 = _mover.step(global_position, speed, delta)
	velocity.x = move.x
	velocity.z = move.z
	if not is_alert:
		_face_direction(move, delta)
	return not _mover.is_active()


# --- walka zza osłon --------------------------------------------------------

func _update_combat(delta: float) -> void:
	_face_player(delta)
	var to_player: Vector3 = _target_pos() - global_position
	to_player.y = 0.0
	match state:
		State.PATROL:
			_seek_cover()
		State.MOVE_TO_COVER:
			_crouch_target = 0.0
			if _follow_path(run_speed, delta):
				if global_position.distance_to(network.get_point(cover_id)) < 1.0:
					_enter(State.HIDE)
				else:
					_leave_cover()
					_enter(State.EXPOSED)
		State.HIDE:
			velocity.x = 0.0
			velocity.z = 0.0
			_crouch_target = 1.0 if _cover_kind == PatrolNetwork.Cover.LOW else 0.0
			_phase_left -= delta
			if _phase_left <= 0.0:
				# Osłona już nie chroni (gracz obszedł strażnika): szuka nowej.
				var kind: PatrolNetwork.Cover = network.cover_from(cover_id, to_player)
				if kind == PatrolNetwork.Cover.NONE:
					_seek_cover()
				else:
					_cover_kind = kind
					_start_peek()
		State.PEEK:
			_crouch_target = 0.0
			_update_peek(delta)
		State.EXPOSED:
			_crouch_target = 0.0
			velocity.x = 0.0
			velocity.z = 0.0
			_update_weapon(delta)
			_cover_retry -= delta
			if _cover_retry <= 0.0 and not _is_firing():
				_seek_cover()


func _enter(next: State) -> void:
	state = next
	_state_time = 0.0
	match next:
		State.HIDE:
			_stop_firing()
			_phase_left = randf_range(hide_time.x, hide_time.y)
		State.EXPOSED:
			_cover_retry = randf_range(2.5, 4.0)


## Najlepsza osiągalna osłona od strony gracza w pobliżu; bez osłony walczy na odkrytym.
func _seek_cover() -> void:
	_leave_cover()
	var here: int = network.nearest(global_position)
	var player_pos: Vector3 = _target_pos()
	var best_path := PackedVector3Array()
	var best_score: float = INF
	var best_id: int = -1
	var best_kind: PatrolNetwork.Cover = PatrolNetwork.Cover.NONE
	if here >= 0:
		var candidates: Array[int] = []
		for id: int in network.points_near(global_position, cover_search_radius):
			if network.has_cover(id) and not network.is_claimed(id, self):
				candidates.append(id)
		var scores: Dictionary = {}
		for id: int in candidates:
			var p: Vector3 = network.get_point(id)
			var dir := Vector3(player_pos.x - p.x, 0.0, player_pos.z - p.z)
			if dir.length() < cover_min_distance or network.cover_from(id, dir) == PatrolNetwork.Cover.NONE:
				continue
			scores[id] = p.distance_to(global_position) + absf(dir.length() - 18.0) * 0.3
		var ordered: Array = scores.keys()
		ordered.sort_custom(func(a: int, b: int) -> bool: return (scores[a] as float) < (scores[b] as float))
		for k: int in mini(ordered.size(), 8):
			var id: int = ordered[k] as int
			var path: PackedVector3Array = network.find_path(here, id)
			if path.size() >= 1 and PatrolNetwork.path_length(path) < cover_search_radius * 1.8:
				var p: Vector3 = network.get_point(id)
				var score: float = PatrolNetwork.path_length(path) + absf(p.distance_to(player_pos) - 18.0) * 0.3
				# Niska osłona (attyka, skrzynie) lepiej czyta się jako chowanie się: lekka premia.
				if network.cover_from(id, Vector3(player_pos.x - p.x, 0.0, player_pos.z - p.z)) == PatrolNetwork.Cover.LOW:
					score -= 3.0
				if score < best_score:
					best_score = score
					best_id = id
					best_path = path
		if best_id >= 0:
			var p: Vector3 = network.get_point(best_id)
			best_kind = network.cover_from(best_id, Vector3(player_pos.x - p.x, 0.0, player_pos.z - p.z))
	if best_id < 0 or not network.claim(best_id, self):
		_enter(State.EXPOSED)
		return
	cover_id = best_id
	_cover_kind = best_kind
	_stop_firing()
	_set_path(best_path)
	_enter(State.MOVE_TO_COVER)


func _leave_cover() -> void:
	if cover_id >= 0 and network != null:
		network.release(cover_id, self)
	cover_id = -1


## Wychylenie: zza niskiej osłony wstaje w miejscu, zza wysokiej wychodzi na sąsiedni punkt z widokiem.
func _start_peek() -> void:
	_peek_pos = network.get_point(cover_id)
	if _cover_kind == PatrolNetwork.Cover.HIGH:
		var best: float = INF
		for other: int in network.astar.get_point_connections(cover_id):
			var p: Vector3 = network.get_point(other)
			if network.is_link(other) or not _can_see_player_from(p + Vector3.UP * 1.66):
				continue
			var d: float = p.distance_to(_target_pos())
			if d < best:
				best = d
				_peek_pos = p
	_was_firing = false
	_fire_cooldown = minf(_fire_cooldown, 0.25)
	_enter(State.PEEK)


func _update_peek(delta: float) -> void:
	var flat := Vector3(_peek_pos.x - global_position.x, 0.0, _peek_pos.z - global_position.z)
	if flat.length() > 0.2:
		var move: Vector3 = flat.normalized() * minf(run_speed * 0.7, flat.length() / maxf(delta, 0.001))
		velocity.x = move.x
		velocity.z = move.z
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	_update_weapon(delta)
	if _is_firing():
		_was_firing = true
	var burst_done: bool = _was_firing and not _is_firing()
	var no_target: bool = _state_time > 1.2 and not _sees_player and not _is_firing()
	if burst_done or no_target or (_state_time > peek_time_max and not _is_firing()):
		_return_to_cover()


func _return_to_cover() -> void:
	var cover: Vector3 = network.get_point(cover_id)
	if global_position.distance_to(cover) > 0.4:
		_set_path(PackedVector3Array([global_position, cover]))
		_enter(State.MOVE_TO_COVER)
	else:
		_enter(State.HIDE)


func _is_firing() -> bool:
	return _burst_left > 0 or _telegraph_left > 0.0


func _can_see_player_from(eye: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(eye, _target_eye(), 1, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Kucanie: strefy trafień zjeżdżają w dół o `crouch_depth`, a model przyklęka i garbi się (`_animate`).
func _update_crouch(delta: float) -> void:
	_crouch = move_toward(_crouch, _crouch_target, delta * 4.0)
	if _rig == null:
		return
	_rig.position.y = -crouch_depth * _crouch


func _face_direction(dir: Vector3, delta: float) -> void:
	if dir.length_squared() < 0.01:
		return
	var target_yaw: float = atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))


func _face_player(delta: float) -> void:
	var to_player: Vector3 = _target_pos() - global_position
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
	var model: Node3D = _load_model(MODEL_PATH)
	_nodes.clear()
	_node_part.clear()

	var legs: EnemyPart = _add_part(&"legs", Vector3(0, 0.45, 0), Vector3(0.5, 0.9, 0.32), 0.75, false, -1.0)
	var torso: EnemyPart = _add_part(&"torso", Vector3(0, 1.2, 0), Vector3(0.62, 0.62, 0.4), 1.0, false, -1.0)
	var head: EnemyPart = _add_part(&"head", Vector3(0, 1.67, 0), Vector3(0.32, 0.28, 0.32), 2.2, true, head_health)
	var arm_l: EnemyPart = _add_part(&"arm_l", Vector3(-0.43, 1.18, 0), Vector3(0.18, 0.64, 0.2), 0.8, false, arm_health)
	var arm_r: EnemyPart = _add_part(&"arm_r", Vector3(0.42, 1.28, -0.3), Vector3(0.2, 0.22, 0.8), 0.8, false, arm_health)
	for part: EnemyPart in [legs, torso, head, arm_l, arm_r]:
		if not is_elite:
			part.flash_material.albedo_color = COLOR_ARMOR
		_attach(model, String(part.part_name), part, dark)
	_attach(model, "rifle", arm_r, dark)
	_muzzle = _nodes.get(&"muzzle") as Node3D
	if _muzzle == null:
		_muzzle = Node3D.new()
		_muzzle.position = Vector3(0, -0.02, -0.45)
		arm_r.visual.add_child(_muzzle)
	if model != null:
		model.free()
	_reset_animation()
	_animate(0.0)


## Przenosi węzeł modelu do części i zapamiętuje jego człony (i znaczniki) z pozycjami spoczynkowymi.
func _attach(model: Node3D, node_name: String, part: EnemyPart, dark: Material) -> void:
	var node: Node3D = _attach_model_node(model, node_name, part, dark)
	if node == null:
		return
	_collect(node, part, part.position + node.transform.origin)


func _collect(node: Node3D, part: EnemyPart, pivot: Vector3) -> void:
	var key := StringName(node.name)
	_nodes[key] = node
	_node_part[key] = part
	_rest[key] = pivot
	for child: Node in node.get_children():
		var child_3d := child as Node3D
		if child_3d != null:
			_collect(child_3d, part, pivot + child_3d.transform.origin)


# --- animacja ---------------------------------------------------------------
# Pozy liczone w układzie wroga (metry, stopy = 0, przód = -Z), potem przeliczane na układ rodzica węzła.
# Miednica -> tułów -> głowa i barki (FK), nogi i ręce przez IK do stóp i chwytów broni (`EnemyLimbIK`).

func _reset_animation() -> void:
	_gait = 0.0
	_recoil = 0.0
	_flinch = Vector3.ZERO
	_aim_w = 0.0
	_hide_w = 0.0
	_run_w = 0.0
	_prev_burst = 0
	_rifle_pose = Transform3D.IDENTITY
	_rifle_pose_set = false
	_aim_dir = Vector3.FORWARD


## Wołane co klatkę fizyki (też w locie po odrzucie). `delta` = 0 ustawia pozę od razu.
func _animate(delta: float) -> void:
	var pelvis: Node3D = _nodes.get(&"legs") as Node3D
	if pelvis == null or _dead:
		return
	var k: float = 1.0 if delta <= 0.0 else 1.0 - exp(-10.0 * delta)
	var local_vel: Vector3 = global_basis.inverse() * velocity if is_inside_tree() else Vector3.ZERO
	local_vel.y = 0.0
	var speed: float = local_vel.length()
	var airborne: bool = is_inside_tree() and not is_on_floor() and (is_stunned() or _held)
	var move_w: float = clampf(speed / 0.8, 0.0, 1.0)
	_run_w = lerpf(_run_w, clampf((speed - 2.4) / 1.8, 0.0, 1.0), k)
	var aiming: bool = _is_firing() or (is_alert and is_armed and (network == null or state == State.PEEK
			or state == State.EXPOSED))
	_aim_w = lerpf(_aim_w, 1.0 if aiming and not airborne else 0.0, 1.0 if delta <= 0.0 else 1.0 - exp(-8.0 * delta))
	_hide_w = lerpf(_hide_w, 1.0 if state == State.HIDE and is_alert else 0.0, k)
	var crouch: float = _crouch
	if _burst_left < _prev_burst:
		_recoil = 1.0
	_prev_burst = _burst_left
	_recoil = move_toward(_recoil, 0.0, delta * 7.0)
	_flinch = _flinch.move_toward(Vector3.ZERO, delta * (1.6 if (is_stunned() or _held) else 3.2))
	if is_stunned() or _held:
		_flinch = _flinch.normalized() * maxf(_flinch.length(), 0.8) if _flinch.length_squared() > 0.01 else Vector3.BACK * 0.8
	var cycle: float = lerpf(1.15, 1.9, _run_w)
	_gait = fmod(_gait + speed * delta / cycle * TAU, TAU)
	var flinch_back: float = _flinch.z
	var flinch_side: float = _flinch.x

	# miednica
	var bob: float = move_w * (0.012 + 0.025 * _run_w) * (0.5 - 0.5 * cos(2.0 * _gait))
	var stand_y: float = REST_PELVIS_Y - 0.025 * move_w - 0.045 * _run_w - 0.035 * _aim_w - bob
	var pelvis_pos := Vector3(flinch_side * 0.06, lerpf(stand_y, CROUCH_PELVIS_Y, crouch), flinch_back * 0.06)
	var pelvis_yaw: float = sin(_gait) * 0.1 * move_w - 0.25 * _aim_w * (1.0 - crouch)
	var pelvis_x := Transform3D(EnemyLimbIK.ypr(pelvis_yaw, -0.25 * crouch, -flinch_side * 0.08), pelvis_pos)

	# tułów i głowa
	var lean: float = 0.05 * move_w + 0.24 * _run_w + 0.55 * crouch + 0.04 * _aim_w - flinch_back * 0.6
	var torso_yaw: float = -sin(_gait) * 0.14 * move_w * (1.0 - _aim_w) + 0.25 * _aim_w * (1.0 - crouch)
	var torso_x: Transform3D = pelvis_x * Transform3D(EnemyLimbIK.ypr(torso_yaw, -lean, -flinch_side * 0.45),
			_rest[&"torso"] - _rest[&"legs"])
	var head_pitch: float = lean * 0.75 + 0.1 * _aim_w + flinch_back * 0.5
	var head_x: Transform3D = torso_x * Transform3D(EnemyLimbIK.ypr(-torso_yaw * 0.6, head_pitch, flinch_side * 0.4),
			_rest[&"head"] - _rest[&"torso"])
	_place(&"legs", pelvis_x)
	_place(&"torso", torso_x)
	_place(&"head", head_x)

	_animate_legs(pelvis_x, local_vel, speed, move_w, crouch, airborne)
	_animate_arms(torso_x, delta, k, crouch)


func _animate_legs(pelvis_x: Transform3D, local_vel: Vector3, speed: float, move_w: float, crouch: float,
		airborne: bool) -> void:
	var dir: Vector3 = local_vel / speed if speed > 0.05 else Vector3.ZERO
	var stance: float = lerpf(0.6, 0.42, _run_w)
	var half: float = minf(lerpf(1.15, 1.9, _run_w) * stance * 0.5, 0.33)
	var lift: float = lerpf(0.08, 0.16, _run_w)
	for i: int in 2:
		var side: float = -1.0 if i == 0 else 1.0
		var tag: String = "l" if i == 0 else "r"
		var thigh := StringName("thigh_" + tag)
		if not _nodes.has(thigh):
			continue
		var base := Vector3(0.13 * side, ANKLE_Y, -0.035 * side)
		base = base.lerp(Vector3(0.17 * side, ANKLE_Y, 0.18 if side > 0.0 else -0.2), _aim_w * (1.0 - crouch))
		var foot_pitch: float = 0.0
		if side > 0.0:
			base = base.lerp(Vector3(0.14, 0.13, 0.4), crouch)
			foot_pitch = -0.55 * crouch
		else:
			base = base.lerp(Vector3(-0.15, ANKLE_Y, -0.3), crouch)
		var t: float = fmod(_gait + (0.0 if i == 0 else PI), TAU) / TAU
		var offset: float
		var up: float = 0.0
		if t < stance:
			offset = lerpf(half, -half, t / stance)
		else:
			var u: float = (t - stance) / (1.0 - stance)
			offset = lerpf(-half, half, smoothstep(0.0, 1.0, u))
			up = sin(u * PI) * lift
			foot_pitch += sin(u * PI) * 0.35 * move_w
		var ankle: Vector3 = base + (dir * offset + Vector3.UP * up) * move_w * (1.0 - crouch)
		var hip: Vector3 = pelvis_x * (_rest[thigh] - _rest[&"legs"])
		if airborne:
			ankle = hip + Vector3(0.02 * side, -0.68, 0.12 * side + _flinch.z * 0.2)
		var shin := StringName("shin_" + tag)
		var foot := StringName("foot_" + tag)
		var l1: float = (_rest[thigh] - _rest[shin]).length()
		var l2: float = (_rest[shin] - _rest[foot]).length()
		var pole: Vector3 = pelvis_x.basis * Vector3(0.12 * side, 0.0, -1.0)
		var knee: Vector3 = EnemyLimbIK.two_bone(hip, ankle, l1, l2, pole)
		ankle = knee + (ankle - knee).normalized() * l2 if knee.distance_to(ankle) > l2 + 0.001 else ankle
		var thigh_x: Transform3D = EnemyLimbIK.bone(hip, knee, Vector3.DOWN, Vector3.FORWARD, pole)
		var shin_x: Transform3D = EnemyLimbIK.bone(knee, ankle, Vector3.DOWN, Vector3.FORWARD, pole)
		var foot_x := Transform3D(Basis(Vector3.UP, pelvis_x.basis.get_euler().y * 0.5) * Basis(Vector3.RIGHT, foot_pitch), ankle)
		_place(thigh, thigh_x, pelvis_x)
		_place(shin, shin_x, thigh_x)
		_place(foot, foot_x, shin_x)


func _animate_arms(torso_x: Transform3D, delta: float, k: float, crouch: float) -> void:
	var has_rifle: bool = _nodes.has(&"rifle") and not (_node_part[&"rifle"] as EnemyPart).destroyed
	var shoulder_r: Vector3 = torso_x * (_rest[&"arm_r"] - _rest[&"torso"])
	var shoulder_l: Vector3 = torso_x * (_rest[&"arm_l"] - _rest[&"torso"])
	var rifle_x: Transform3D = torso_x
	if has_rifle:
		var target: Transform3D = RIFLE_LOW
		target = EnemyLimbIK.blend(target, RIFLE_RUN, _run_w * (1.0 - _aim_w))
		target = EnemyLimbIK.blend(target, RIFLE_HIDE, _hide_w * (1.0 - _aim_w))
		target = EnemyLimbIK.blend(target, _aim_pose(torso_x, shoulder_r, delta), _aim_w)
		if _flinch.length_squared() > 0.0001:
			target = EnemyLimbIK.blend(target, RIFLE_LOW.rotated_local(Vector3.RIGHT, -0.4), minf(_flinch.length(), 1.0) * 0.6)
		_rifle_pose = target if not _rifle_pose_set else EnemyLimbIK.blend(_rifle_pose, target, k)
		_rifle_pose_set = true
		rifle_x = torso_x * _rifle_pose
		# odrzut: broń cofa się wzdłuż lufy i podbija w górę
		rifle_x = rifle_x * Transform3D(Basis(Vector3.RIGHT, 0.09 * _recoil), Vector3(0.0, 0.0, 0.05 * _recoil))
		_place(&"rifle", rifle_x)
	var run_swing: float = sin(_gait) * _run_w
	# prawa ręka: chwyt pistoletowy (bez broni wisi)
	if _nodes.has(&"arm_r") and not (_node_part[&"arm_r"] as EnemyPart).destroyed:
		if has_rifle:
			_solve_arm(&"r", shoulder_r, rifle_x.basis * _hand_r_grip, rifle_x.origin, torso_x, 1.0)
		else:
			_free_arm(&"r", shoulder_r, torso_x, -run_swing, 1.0)
	if _nodes.has(&"arm_l") and not (_node_part[&"arm_l"] as EnemyPart).destroyed:
		var support: float = (1.0 - _run_w * (1.0 - _aim_w)) if has_rifle else 0.0
		if _flinch.length() > 0.5:
			support = 0.0
		if support > 0.5:
			var grip: Vector3 = rifle_x * (_rest[&"grip_l"] - _rest[&"rifle"])
			_solve_arm(&"l", shoulder_l, rifle_x.basis * _hand_l_grip, grip, torso_x, -1.0)
		else:
			_free_arm(&"l", shoulder_l, torso_x, run_swing, -1.0)


## Broń przy ramieniu, lufą w cel (kolba w zagłębieniu barku); w układzie tułowia.
func _aim_pose(torso_x: Transform3D, shoulder: Vector3, delta: float) -> Transform3D:
	var want: Vector3 = Vector3.FORWARD
	if _player != null and is_inside_tree():
		var from: Vector3 = global_transform * shoulder
		var to: Vector3 = _target_pos() + Vector3(0, 1.1, 0) - from
		if to.length_squared() > 0.01:
			want = global_basis.inverse() * to.normalized()
	want = (torso_x.basis.inverse() * want).normalized()
	want.y = clampf(want.y, -0.8, 0.8)
	_aim_dir = want if delta <= 0.0 else _aim_dir.slerp(want.normalized(), 1.0 - exp(-12.0 * delta)).normalized()
	var basis := Basis.looking_at(_aim_dir, Vector3.UP)
	var pocket: Vector3 = (shoulder - torso_x.origin) * torso_x.basis + SHOULDER_POCKET
	var stock: Vector3 = _rest[&"stock"] - _rest[&"rifle"]
	return Transform3D(basis, pocket - basis * stock)


## Ręka do chwytu: nadgarstek za środkiem dłoni, łokieć w stronę `elbow_pole` (w dół i na zewnątrz).
func _solve_arm(tag: StringName, shoulder: Vector3, hand_basis: Basis, palm: Vector3, torso_x: Transform3D,
		side: float) -> void:
	var upper := StringName("arm_" + tag)
	var fore := StringName("fore_" + tag)
	var hand := StringName("hand_" + tag)
	var l1: float = (_rest[upper] - _rest[fore]).length()
	var l2: float = (_rest[fore] - _rest[hand]).length()
	var wrist: Vector3 = palm - hand_basis * PALM_OFFSET
	var pole: Vector3 = torso_x.basis * Vector3(0.7 * side, -0.6, 0.5)
	var elbow: Vector3 = EnemyLimbIK.two_bone(shoulder, wrist, l1, l2, pole)
	var reach: Vector3 = elbow + (wrist - elbow).normalized() * l2
	var upper_x: Transform3D = EnemyLimbIK.bone(shoulder, elbow, Vector3.DOWN, Vector3.BACK, pole)
	var fore_x: Transform3D = EnemyLimbIK.bone(elbow, reach, Vector3.DOWN, Vector3.BACK, pole)
	_place(upper, upper_x)
	_place(fore, fore_x, upper_x)
	_place(hand, Transform3D(hand_basis, reach), fore_x)


## Wolna ręka: zwisa albo pracuje w biegu; przy zachwianiu odlatuje w bok.
func _free_arm(tag: StringName, shoulder: Vector3, torso_x: Transform3D, swing: float, side: float) -> void:
	var local := Vector3(0.05 * side, -0.5, 0.02).lerp(Vector3(0.04 * side, -0.33, -0.12 - 0.2 * swing), _run_w)
	var fl: float = minf(_flinch.length(), 1.0)
	local = local.lerp(Vector3(0.38 * side, -0.25, 0.05), fl)
	var wrist: Vector3 = shoulder + torso_x.basis * local
	var upper := StringName("arm_" + tag)
	var fore := StringName("fore_" + tag)
	var hand := StringName("hand_" + tag)
	var l1: float = (_rest[upper] - _rest[fore]).length()
	var l2: float = (_rest[fore] - _rest[hand]).length()
	var pole: Vector3 = torso_x.basis * Vector3(0.3 * side, 0.0, 1.0)
	var elbow: Vector3 = EnemyLimbIK.two_bone(shoulder, wrist, l1, l2, pole)
	var reach: Vector3 = elbow + (wrist - elbow).normalized() * l2
	var upper_x: Transform3D = EnemyLimbIK.bone(shoulder, elbow, Vector3.DOWN, Vector3.BACK, pole)
	var fore_x: Transform3D = EnemyLimbIK.bone(elbow, reach, Vector3.DOWN, Vector3.BACK, pole)
	_place(upper, upper_x)
	_place(fore, fore_x, upper_x)
	_place(hand, Transform3D(fore_x.basis, reach), fore_x)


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


## Zachwianie od trafienia: tułów odchyla się w stronę lotu pocisku (w układzie wroga).
func _add_flinch(direction: Vector3, amount: float) -> void:
	var local: Vector3 = global_basis.inverse() * direction
	local.y = 0.0
	if local.length_squared() < 0.0001:
		local = Vector3.BACK
	_flinch = (_flinch + local.normalized() * amount).limit_length(1.2)
