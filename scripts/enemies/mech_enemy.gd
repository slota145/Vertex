class_name MechEnemy
extends Enemy
## Ciężki mech: wolny dwunożny kolos pilnujący jednego dużego dachu (`arena`), po którym chodzi po
## `PatrolNetwork` (przez kładki się nie mieści). Korpus obraca się powoli, więc da się go obejść bokiem.
## Broń: ciężki karabin w prawym ramieniu (długie serie, tylko w stożku przed korpusem), wyrzutnia rakiet
## na lewym barku (czerwone kręgi na ziemi pokazują, gdzie spadną rakiety) i tupnięcie, gdy gracz podejdzie.
## Części: przednie płyty pancerza (zasłaniają rdzeń, przyjmują mało obrażeń), rdzeń (krytyk, zabija),
## radiator z tyłu (krytyk dla flankujących), sensor (po zniszczeniu mech prawie ślepy), ramię z karabinem,
## wyrzutnia (trafiona podczas ładowania wybucha i rani mecha), dwie nogi (bez jednej mech klęka i stoi).

enum State { PATROL, COMBAT, STOMP }

const COLOR_MARKER := Color(1.0, 0.2, 0.12)
const HIP_HEIGHT: float = 1.5
## Jazda na maszynie: szarpanie korpusem (rad/s) i jak często zmienia kierunek.
const RIDE_SHAKE_SPEED: float = 2.2
const RIDE_SHAKE_RATE: float = 2.5
const PLATE_NAMES: Array[StringName] = [&"plate_front", &"plate_l", &"plate_r"]

@export_group("Parts")
@export var core_health: float = 120.0
@export var plate_health: float = 160.0
@export var side_plate_health: float = 120.0
@export var sensor_health: float = 80.0
@export var arm_health: float = 150.0
@export var pod_health: float = 120.0
@export var leg_health: float = 220.0
## Obrażenia dla mecha, gdy wyrzutnia wybuchnie podczas ładowania.
@export var pod_explosion_damage: float = 200.0

@export_group("Movement")
@export var walk_speed: float = 1.6
## Obrót korpusu (rad/s).
@export var turn_speed: float = 0.9
@export var gravity: float = 22.0
@export var patrol_pause: Vector2 = Vector2(2.0, 4.0)
## Bez widoku na gracza przez tyle sekund mech idzie w jego stronę (w obrębie dachu).
@export var reposition_time: float = 2.5

@export_group("Machine gun")
## Karabin strzela tylko, gdy gracz jest w tym stożku przed korpusem.
@export var gun_cone_deg: float = 18.0

@export_group("Rockets")
@export var rocket_count: int = 3
@export var rocket_damage: float = 30.0
@export var rocket_radius: float = 3.5
@export var rocket_charge_time: float = 1.4
@export var rocket_cooldown: Vector2 = Vector2(6.0, 9.0)
@export var rocket_min_range: float = 8.0
@export var rocket_max_range: float = 60.0
## Odległość między kręgami kolejnych rakiet.
@export var rocket_spread: float = 3.2

@export_group("Stomp")
@export var stomp_trigger_range: float = 3.5
@export var stomp_radius: float = 4.5
@export var stomp_windup: float = 0.7
@export var stomp_damage: float = 25.0
@export var stomp_cooldown: float = 3.0

@export_group("Blind")
## Po zniszczeniu sensora: zasięg wzroku i mnożnik rozrzutu.
@export var blind_sight_range: float = 15.0
@export var blind_spread_mult: float = 3.0

var network: PatrolNetwork
## Dach, którego mech pilnuje (punkty sieci poza nim są dla niego niedostępne).
var arena: AABB = AABB()
var state: State = State.PATROL
var crippled: bool = false
var blind: bool = false
var has_rockets: bool = true

var _mover := PathFollower.new()
var _wait: float = 0.0
var _state_time: float = 0.0
var _unseen: float = 0.0
var _repath: float = 0.0
var _rocket_timer: float = 4.0
var _rocket_charge: float = 0.0
var _rocket_targets: Array[Vector3] = []
var _markers: Array[MeshInstance3D] = []
var _stomp_timer: float = 0.0
var _gait: float = 0.0
var _leg_pivots: Dictionary = {}
var _pod_glow: StandardMaterial3D
var _network_checked: bool = false
var _base_spread: float = 0.0
var _base_sight: float = 0.0
var _base_track: float = 0.0


func _ready() -> void:
	# Ciężki: psi-pchnięcie ledwo go przesuwa.
	knockback_resist = 0.75
	_base_spread = base_spread_deg
	_base_sight = sight_range
	_base_track = track_range
	super._ready()


func _physics_process(delta: float) -> void:
	if _dead or not _find_player():
		return
	if _update_knockback(delta):
		return
	if network == null and not _network_checked:
		_try_join_network()
	_update_sight(delta)
	_state_time += delta
	_stomp_timer -= delta
	if is_ridden():
		_shake_rider(delta)
	elif is_alert:
		_update_combat(delta)
	else:
		_update_patrol(delta)
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0
	move_and_slide()
	_update_markers()
	_animate(delta)


func set_network(value: PatrolNetwork, roof: AABB) -> void:
	network = value
	arena = roof
	_network_checked = true
	_mover.clear()
	state = State.PATROL
	_wait = randf_range(0.0, patrol_pause.y)


func get_aim_point() -> Vector3:
	return global_position + Vector3(0, HIP_HEIGHT + 0.7, 0)


## Czy wyrzutnia właśnie ładuje rakiety (kręgi na ziemi widoczne).
func is_charging_rockets() -> bool:
	return _rocket_charge > 0.0


## Mech bez karabinu dalej walczy (rakiety, tupnięcie): Egzekucja tylko na ledwo żywego.
func can_be_executed(threshold: float) -> bool:
	return is_alive() and get_health_ratio() <= threshold


func get_rocket_targets() -> Array[Vector3]:
	return _rocket_targets


func _create_collision() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.8
	capsule.height = 3.2
	shape.shape = capsule
	shape.position.y = 1.6
	add_child(shape)


func _get_eye_position() -> Vector3:
	var sensor: EnemyPart = get_part(&"sensor")
	if sensor != null and not sensor.destroyed:
		return sensor.global_position
	return get_aim_point() + Vector3.UP * 0.5


func _can_fire() -> bool:
	if not super._can_fire() or state == State.STOMP or _rocket_charge > 0.0:
		return false
	return _facing_error(_target_pos()) < deg_to_rad(gun_cone_deg)


func _part_kills(part: EnemyPart) -> bool:
	return part.part_name == &"core"


func _on_part_broken(part: EnemyPart) -> void:
	match part.part_name:
		&"arm_r":
			is_armed = false
			_stop_firing()
		&"pod":
			has_rockets = false
			if _rocket_charge > 0.0:
				# Ładunek w wyrzutni wybucha: mech obrywa.
				Fx.sparks(part.global_position, Vector3.UP, MechRocket.COLOR_ROCKET, 50, 10.0, 0.07, 0.6)
				Fx.flash_light(part.global_position, MechRocket.COLOR_ROCKET, 8.0, 10.0, 0.25)
				Fx.play_sound_3d(Fx.KILL_BOOM, part.global_position, 2.0, 0.1, 150.0)
				_health.take_damage(pod_explosion_damage, part.global_position)
			_cancel_rockets()
		&"sensor":
			blind = true
			sight_range = minf(sight_range, blind_sight_range)
			track_range = minf(track_range, blind_sight_range * 1.6)
			base_spread_deg = _base_spread * blind_spread_mult
		&"leg_l", &"leg_r":
			crippled = true
			_mover.clear()
			velocity.x = 0.0
			velocity.z = 0.0


func _on_died() -> void:
	_cancel_rockets()


func _on_calm() -> void:
	state = State.PATROL
	_mover.clear()
	_cancel_rockets()
	_wait = randf_range(patrol_pause.x, patrol_pause.y)


func _on_respawn() -> void:
	crippled = false
	blind = false
	has_rockets = true
	base_spread_deg = _base_spread
	sight_range = _base_sight
	track_range = _base_track
	state = State.PATROL
	_mover.clear()
	_cancel_rockets()
	_rocket_timer = 4.0


func _try_join_network() -> void:
	_network_checked = true
	var city := get_tree().get_first_node_in_group("city") as GrayboxCity
	if city != null and city.patrol_network != null:
		var size := Vector3(30, 0, 30)
		set_network(city.patrol_network, AABB(global_position - size * 0.5, size))


# --- patrol -----------------------------------------------------------------

func _update_patrol(delta: float) -> void:
	if crippled or network == null:
		_halt()
		return
	if _mover.is_active():
		_walk(delta)
		return
	_halt()
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = randf_range(patrol_pause.x, patrol_pause.y)
	var candidates: Array[int] = _arena_points(arena.get_center(), maxf(arena.size.x, arena.size.z))
	if candidates.is_empty():
		return
	_path_to(candidates[randi() % candidates.size()])


# --- walka ------------------------------------------------------------------

func _update_combat(delta: float) -> void:
	var target: Vector3 = _target_pos()
	if state == State.STOMP:
		_halt()
		if _state_time >= stomp_windup:
			_stomp()
		return
	state = State.COMBAT
	if _stomp_timer <= 0.0 and _player_close():
		_stop_firing()
		_cancel_rockets()
		state = State.STOMP
		_state_time = 0.0
		return
	_turn_towards(target, delta)
	_update_weapon(delta)
	_update_rockets(delta)
	# Gracz poza widokiem: mech przechodzi w jego stronę, ale nie schodzi z dachu.
	if _sees_player:
		_unseen = 0.0
		_mover.clear()
		_halt()
		return
	_unseen += delta
	if crippled or network == null:
		_halt()
		return
	_repath -= delta
	if _unseen > reposition_time and _repath <= 0.0:
		_repath = 2.0
		var near: Array[int] = _arena_points(target, 30.0)
		var best: int = -1
		var best_dist: float = INF
		for id: int in near:
			var dist: float = network.get_point(id).distance_to(target)
			if dist < best_dist and dist > stomp_radius:
				best = id
				best_dist = dist
		if best >= 0:
			_path_to(best)
	if _mover.is_active():
		_walk(delta)
	else:
		_halt()


## Jazda na maszynie: mech nie strzela i nie tupie, tylko szarpie korpusem w obie strony, żeby zrzucić gracza.
func _shake_rider(delta: float) -> void:
	_stop_firing()
	_cancel_rockets()
	_halt()
	state = State.COMBAT
	rotate_y(RIDE_SHAKE_SPEED * signf(sin(_state_time * RIDE_SHAKE_RATE)) * delta)


func can_be_ridden() -> bool:
	return is_alive()


func _player_close() -> bool:
	var to_player: Vector3 = _player.global_position - global_position
	return absf(to_player.y) < 2.0 and Vector2(to_player.x, to_player.z).length() < stomp_trigger_range


func _stomp() -> void:
	_stomp_timer = stomp_cooldown
	state = State.COMBAT
	_state_time = 0.0
	var center: Vector3 = global_position
	Fx.sparks(center + Vector3.UP * 0.1, Vector3.UP, COLOR_FIRE, 40, 9.0, 0.07, 0.5)
	Fx.play_sound_3d(Fx.KILL_BOOM, center, -4.0, 0.15, 100.0)
	var to_player: Vector3 = _player.global_position - center
	if absf(to_player.y) < 2.5 and Vector2(to_player.x, to_player.z).length() < stomp_radius:
		var push := Vector3(to_player.x, 0.0, to_player.z)
		push = push.normalized() if push.length_squared() > 0.01 else -global_basis.z
		_player.take_damage(stomp_damage, center)
		_player.add_trauma(0.6)
		_player.velocity = push * 14.0 + Vector3.UP * 7.0


## Rakiety: odliczanie, potem ładowanie z kręgami na ziemi (śledzą gracza), na końcu salwa w kręgi.
func _update_rockets(delta: float) -> void:
	if not has_rockets:
		return
	if _rocket_charge > 0.0:
		_rocket_charge -= delta
		_pod_glow.emission_energy_multiplier = lerpf(1.0, 8.0, 1.0 - _rocket_charge / rocket_charge_time)
		if _rocket_charge > rocket_charge_time * 0.35:
			_aim_rockets()
		if _rocket_charge <= 0.0:
			_fire_rockets()
		return
	_rocket_timer -= delta
	if _rocket_timer > 0.0 or not _sees_player:
		return
	var dist: float = global_position.distance_to(_target_pos())
	if dist < rocket_min_range or dist > rocket_max_range:
		return
	_rocket_charge = rocket_charge_time
	_stop_firing()
	_aim_rockets()
	Fx.play_sound_3d(Fx.DRONE_BEEP, _pod_position(), 0.0, 0.0)


## Kręgi celu: przed graczem (wyprzedzenie ruchu) i po bokach, położone na ziemi pod tym punktem.
func _aim_rockets() -> void:
	var flat_velocity := Vector3(_target_velocity().x, 0.0, _target_velocity().z)
	var aim: Vector3 = _target_pos() + flat_velocity.limit_length(10.0) * 0.4
	var side: Vector3 = (aim - global_position).cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 0.01 else Vector3.RIGHT
	_rocket_targets.clear()
	for i: int in rocket_count:
		var offset: float = (float(i) - float(rocket_count - 1) * 0.5) * rocket_spread
		_rocket_targets.append(_ground_below(aim + side * offset))
	while _markers.size() < _rocket_targets.size():
		_markers.append(_make_marker())
	for i: int in _markers.size():
		_markers[i].visible = i < _rocket_targets.size()
		if i < _rocket_targets.size():
			_markers[i].global_position = _rocket_targets[i] + Vector3.UP * 0.06


func _fire_rockets() -> void:
	_rocket_charge = 0.0
	_rocket_timer = randf_range(rocket_cooldown.x, rocket_cooldown.y)
	_pod_glow.emission_energy_multiplier = 1.0
	var start: Vector3 = _pod_position()
	for i: int in _rocket_targets.size():
		var rocket := MechRocket.new()
		rocket.damage = rocket_damage
		rocket.radius = rocket_radius
		rocket.owner_rid = get_rid()
		rocket.marker = _markers[i]
		get_parent().add_child(rocket)
		rocket.launch(start + Vector3(0, 0.2 * i, 0), _rocket_targets[i])
	# Kręgi przejęły rakiety (usuwają je po wybuchu).
	_markers.clear()
	_rocket_targets.clear()
	Fx.play_sound_3d(Fx.ENEMY_SHOT, start, 4.0, 0.0)
	Fx.flash_light(start, MechRocket.COLOR_ROCKET, 4.0, 6.0, 0.1)


func _cancel_rockets() -> void:
	_rocket_charge = 0.0
	_rocket_targets.clear()
	for marker: MeshInstance3D in _markers:
		if is_instance_valid(marker):
			marker.queue_free()
	_markers.clear()
	if _pod_glow != null:
		_pod_glow.emission_energy_multiplier = 1.0


func _update_markers() -> void:
	var pulse: float = 0.45 + 0.25 * sin(Time.get_ticks_msec() * 0.015)
	for marker: MeshInstance3D in _markers:
		if is_instance_valid(marker):
			(marker.material_override as StandardMaterial3D).albedo_color = Color(COLOR_MARKER, pulse)


func _make_marker() -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(COLOR_MARKER, 0.5)
	mat.no_depth_test = false
	var mesh := CylinderMesh.new()
	mesh.top_radius = rocket_radius
	mesh.bottom_radius = rocket_radius
	mesh.height = 0.04
	mesh.radial_segments = 32
	var marker := MeshInstance3D.new()
	marker.mesh = mesh
	marker.material_override = mat
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(marker)
	return marker


func _ground_below(point: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 1.5, point + Vector3.DOWN * 40.0, 1,
			[get_rid()])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return point if hit.is_empty() else hit["position"] as Vector3


func _pod_position() -> Vector3:
	var pod: EnemyPart = get_part(&"pod")
	return pod.global_position + Vector3.UP * 0.3 if pod != null else get_aim_point() + Vector3.UP


# --- ruch -------------------------------------------------------------------

## Punkty sieci na dachu mecha (bez łączy kładek), w promieniu od punktu.
func _arena_points(center: Vector3, radius: float) -> Array[int]:
	var result: Array[int] = []
	var zone: AABB = arena.grow(0.5)
	zone.position.y -= 1.0
	zone.size.y += 2.0
	for id: int in network.points_near(center, radius):
		if not network.is_link(id) and zone.has_point(network.get_point(id)):
			result.append(id)
	return result


func _path_to(goal: int) -> void:
	var here: int = network.nearest(global_position)
	if here < 0 or here == goal:
		return
	var path: PackedVector3Array = network.find_path(here, goal)
	var zone: AABB = arena.grow(0.6)
	zone.position.y -= 1.0
	zone.size.y += 2.0
	for point: Vector3 in path:
		if not zone.has_point(point):
			return
	if path.size() >= 2:
		_mover.set_path(path, global_position)


func _walk(delta: float) -> void:
	var move: Vector3 = _mover.step(global_position, walk_speed, delta)
	velocity.x = move.x
	velocity.z = move.z
	if move.length_squared() > 0.01:
		_turn_towards(global_position + move, delta)


func _halt() -> void:
	velocity.x = 0.0
	velocity.z = 0.0


func _turn_towards(point: Vector3, delta: float) -> void:
	var dir := Vector3(point.x - global_position.x, 0.0, point.z - global_position.z)
	if dir.length_squared() < 0.01:
		return
	var goal: float = atan2(-dir.x, -dir.z)
	var speed: float = turn_speed * (0.6 if crippled else 1.0)
	rotation.y += clampf(wrapf(goal - rotation.y, -PI, PI), -speed * delta, speed * delta)


## Kąt między przodem korpusu a kierunkiem na punkt (w poziomie).
func _facing_error(point: Vector3) -> float:
	var forward: Vector3 = -global_basis.z
	var dir := Vector3(point.x - global_position.x, 0.0, point.z - global_position.z)
	if dir.length_squared() < 0.01:
		return 0.0
	return Vector3(forward.x, 0.0, forward.z).angle_to(dir)


## Chód: nogi kołyszą się na przemian, korpus buja się; przed tupnięciem przysiada, bez nogi klęka.
func _animate(delta: float) -> void:
	if _rig == null:
		return
	var speed: float = Vector2(velocity.x, velocity.z).length()
	_gait += delta * (1.5 + speed * 2.0)
	var swing: float = clampf(speed / walk_speed, 0.0, 1.0) * 0.35
	for leg_name: Variant in _leg_pivots.keys():
		var leg: EnemyPart = get_part(leg_name as StringName)
		if leg == null or leg.destroyed or leg.visual == null:
			continue
		var phase: float = 0.0 if leg_name == &"leg_l" else PI
		leg.visual.rotation.x = sin(_gait + phase) * swing
	var drop: float = 0.0
	if crippled:
		drop = 0.7
	elif state == State.STOMP:
		drop = 0.25 * clampf(_state_time / stomp_windup, 0.0, 1.0)
	_rig.position.y = lerpf(_rig.position.y, -drop + absf(sin(_gait)) * swing * 0.1, 1.0 - exp(-8.0 * delta))
	_rig.rotation.x = lerpf(_rig.rotation.x, 0.15 if crippled else 0.0, 1.0 - exp(-6.0 * delta))


func _build_body() -> void:
	var dark: StandardMaterial3D = _material(COLOR_DARK)
	_leg_pivots.clear()
	var hip: float = HIP_HEIGHT
	var chest: float = hip + 0.7

	for side: float in [-1.0, 1.0]:
		var leg_name: StringName = &"leg_l" if side < 0.0 else &"leg_r"
		var leg: EnemyPart = _add_part(leg_name, Vector3(side * 0.55, hip * 0.5, 0.0), Vector3(0.45, hip, 0.6), 0.6,
				false, leg_health)
		_add_mesh(leg, Vector3(0.36, 0.75, 0.42), Vector3(0, 0.32, 0), leg.flash_material)
		_add_mesh(leg, Vector3(0.3, 0.7, 0.34), Vector3(0, -0.35, 0.05), dark)
		_add_mesh(leg, Vector3(0.48, 0.12, 0.7), Vector3(0, -hip * 0.5 + 0.06, -0.08), dark)
		_add_mesh(leg, Vector3(0.38, 0.22, 0.22), Vector3(0, 0.0, -0.24), leg.flash_material)
		_leg_pivots[leg_name] = leg

	var hull: EnemyPart = _add_part(&"hull", Vector3(0, chest, 0.25), Vector3(1.6, 1.2, 1.0), 0.5, false, -1.0)
	_add_mesh(hull, Vector3(1.55, 1.15, 0.98), Vector3.ZERO, hull.flash_material)
	_add_mesh(hull, Vector3(1.2, 0.3, 0.6), Vector3(0, -0.7, -0.1), dark)
	_add_mesh(hull, Vector3(1.6, 0.06, 0.06), Vector3(0, 0.45, -0.5), _eye_material)

	var core: EnemyPart = _add_part(&"core", Vector3(0, chest - 0.05, -0.45), Vector3(0.6, 0.55, 0.4), 2.0, true,
			core_health)
	_add_mesh(core, Vector3(0.56, 0.5, 0.38), Vector3.ZERO, dark)
	_add_mesh(core, Vector3(0.34, 0.3, 0.06), Vector3(0, 0, -0.18), _eye_material)

	var front: EnemyPart = _add_part(&"plate_front", Vector3(0, chest, -0.72), Vector3(1.0, 0.9, 0.12), 0.3, false,
			plate_health)
	_add_mesh(front, Vector3(1.0, 0.88, 0.1), Vector3.ZERO, front.flash_material)
	_add_mesh(front, Vector3(0.8, 0.05, 0.02), Vector3(0, 0.3, -0.06), dark)
	_add_mesh(front, Vector3(0.8, 0.05, 0.02), Vector3(0, -0.3, -0.06), dark)
	for side: float in [-1.0, 1.0]:
		var plate_name: StringName = &"plate_l" if side < 0.0 else &"plate_r"
		var plate: EnemyPart = _add_part(plate_name, Vector3(side * 0.62, chest, -0.5), Vector3(0.36, 1.0, 0.5), 0.3,
				false, side_plate_health)
		_add_mesh(plate, Vector3(0.34, 0.98, 0.48), Vector3.ZERO, plate.flash_material)

	var vent: EnemyPart = _add_part(&"vent", Vector3(0, chest + 0.1, 0.82), Vector3(0.7, 0.5, 0.15), 2.0, true, -1.0)
	_add_mesh(vent, Vector3(0.68, 0.48, 0.12), Vector3.ZERO, dark)
	for i: int in 4:
		_add_mesh(vent, Vector3(0.6, 0.04, 0.02), Vector3(0, -0.15 + i * 0.1, 0.07), _material(COLOR_FIRE))

	var sensor: EnemyPart = _add_part(&"sensor", Vector3(0, chest + 0.78, -0.2), Vector3(0.5, 0.35, 0.5), 1.2, false,
			sensor_health)
	_add_mesh(sensor, Vector3(0.48, 0.32, 0.48), Vector3.ZERO, sensor.flash_material)
	_add_mesh(sensor, Vector3(0.36, 0.08, 0.02), Vector3(0, 0.02, -0.25), _eye_material)

	var arm: EnemyPart = _add_part(&"arm_r", Vector3(1.05, chest - 0.1, -0.3), Vector3(0.35, 0.35, 1.3), 0.8, false,
			arm_health)
	_add_mesh(arm, Vector3(0.4, 0.4, 0.5), Vector3(0, 0, 0.4), arm.flash_material)
	_add_mesh(arm, Vector3(0.18, 0.18, 1.2), Vector3(0, 0, -0.1), dark)
	_add_mesh(arm, Vector3(0.26, 0.26, 0.3), Vector3(0, 0, -0.55), dark)
	_add_mesh(arm, Vector3(0.2, 0.03, 0.4), Vector3(0, 0.14, 0.1), _eye_material)
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0, 0, -0.75)
	arm.visual.add_child(_muzzle)

	var pod: EnemyPart = _add_part(&"pod", Vector3(-0.95, chest + 0.65, 0.0), Vector3(0.6, 0.5, 0.8), 1.0, false,
			pod_health)
	_add_mesh(pod, Vector3(0.58, 0.48, 0.78), Vector3.ZERO, pod.flash_material)
	_pod_glow = _material(MechRocket.COLOR_ROCKET)
	_pod_glow.emission = MechRocket.COLOR_ROCKET
	_pod_glow.emission_energy_multiplier = 1.0
	for x: int in 2:
		for y: int in 2:
			_add_mesh(pod, Vector3(0.16, 0.16, 0.04), Vector3(-0.13 + x * 0.26, -0.11 + y * 0.22, -0.4), _pod_glow)
