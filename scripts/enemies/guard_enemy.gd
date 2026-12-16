class_name GuardEnemy
extends Enemy
## Korporacyjny strażnik: maszyna z modułów (nogi, tułów, głowa, dwa ramiona).
## Głowa to punkt krytyczny (odstrzelenie = śmierć), prawe ramię trzyma broń
## (odstrzelenie = rozbrojenie). Strzela seriami po sygnale ostrzegawczym oka.
## Im szybciej leci gracz, tym gorzej trafia — mobilność jest obroną.
## Z siecią patrolową (`PatrolNetwork`, daje ją miasto) chodzi po dachach, kładkach i schodach, a po
## wykryciu gracza biegnie do osłony od jego strony: za niską kuca i wstaje do serii, zza wysokiej
## wychyla się w bok. Bez sieci tylko stoi i przesuwa się w `patrol_bounds`.
## Ciało budowane w kodzie (prototyp, do czasu modeli z Blendera).

enum State { PATROL, MOVE_TO_COVER, HIDE, PEEK, EXPOSED }

const LEG_HEIGHT: float = 0.9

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
var _path: PackedVector3Array = PackedVector3Array()
var _path_index: int = 0
var _wait: float = 0.0
var _state_time: float = 0.0
var _phase_left: float = 0.0
var _cover_kind: PatrolNetwork.Cover = PatrolNetwork.Cover.NONE
var _peek_pos: Vector3 = Vector3.INF
var _crouch: float = 0.0
var _crouch_target: float = 0.0
var _progress_pos: Vector3 = Vector3.ZERO
var _progress_time: float = 0.0
var _was_firing: bool = false
var _network_checked: bool = false
var _cover_retry: float = 0.0


func _physics_process(delta: float) -> void:
	if _dead or not _find_player():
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


## Podłącza strażnika do sieci patrolowej (miasto woła po jej zbudowaniu; strażnicy ze zleceń sami).
func set_network(value: PatrolNetwork) -> void:
	_leave_cover()
	network = value
	_network_checked = true
	state = State.PATROL
	_home = global_position
	_path = PackedVector3Array()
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


func _on_part_broken(part: EnemyPart) -> void:
	if part.part_name == &"arm_r":
		is_armed = false
		_stop_firing()


func _on_calm() -> void:
	_leave_cover()
	state = State.PATROL
	_path = PackedVector3Array()
	_wait = randf_range(patrol_pause.x, patrol_pause.y)


func _on_died() -> void:
	_leave_cover()


func _on_respawn() -> void:
	state = State.PATROL
	_crouch = 0.0
	_crouch_target = 0.0
	_path = PackedVector3Array()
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
	if _path_index < _path.size():
		if _follow_path(walk_speed, delta):
			_path = PackedVector3Array()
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
	_path = path
	_path_index = 1 if path.size() > 1 else 0
	_progress_pos = global_position
	_progress_time = 0.0


## Idzie do kolejnych punktów ścieżki; true = dotarł do końca (albo utknął).
func _follow_path(speed: float, delta: float) -> bool:
	if _path_index >= _path.size():
		return true
	var target: Vector3 = _path[_path_index]
	var flat := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	if flat.length() < 0.35 and absf(target.y - global_position.y) < 1.5:
		_path_index += 1
		if _path_index >= _path.size():
			velocity.x = 0.0
			velocity.z = 0.0
			return true
		target = _path[_path_index]
		flat = Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	var move: Vector3 = flat.normalized() * minf(speed, flat.length() / maxf(delta, 0.001))
	velocity.x = move.x
	velocity.z = move.z
	if not is_alert:
		_face_direction(flat, delta)
	# Utknął (np. o wroga albo luźny łup): porzuca ścieżkę.
	_progress_time += delta
	if _progress_time > 1.5:
		var moved: float = global_position.distance_to(_progress_pos)
		_progress_pos = global_position
		_progress_time = 0.0
		if moved < 0.4:
			_path_index = _path.size()
			velocity.x = 0.0
			velocity.z = 0.0
			return true
	return false


# --- walka zza osłon --------------------------------------------------------

func _update_combat(delta: float) -> void:
	_face_player(delta)
	var to_player: Vector3 = _player.global_position - global_position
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
	var player_pos: Vector3 = _player.global_position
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
			var d: float = p.distance_to(_player.global_position)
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
	var query := PhysicsRayQueryParameters3D.create(eye, _player.camera.global_position, 1, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Kucanie: tułów i głowa zjeżdżają w dół, nogi się skracają (ciało zostaje nad dachem).
func _update_crouch(delta: float) -> void:
	_crouch = move_toward(_crouch, _crouch_target, delta * 4.0)
	if _rig == null:
		return
	var drop: float = crouch_depth * _crouch
	_rig.position.y = -drop
	var legs: EnemyPart = get_part(&"legs")
	if legs != null and not legs.destroyed and legs.visual != null:
		var squash: float = (LEG_HEIGHT - drop) / LEG_HEIGHT
		legs.visual.scale.y = squash
		legs.visual.position.y = drop - LEG_HEIGHT * 0.5 * (1.0 - squash)


func _face_direction(dir: Vector3, delta: float) -> void:
	if dir.length_squared() < 0.01:
		return
	var target_yaw: float = atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))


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
