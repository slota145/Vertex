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
const MODEL_PATH: String = "res://assets/models/enemies/mech.glb"
const COLOR_GRAPHITE := Color(0.2, 0.21, 0.23)
const COLOR_CORE := Color(0.25, 0.9, 1.0)
const COLOR_DUST := Color(0.55, 0.55, 0.58)
## Osie animacji w układzie mecha (z modelu): biodra (korpus), prawy bark, zawias wyrzutni, szyja w korpusie.
const TORSO_PIVOT := Vector3(0.0, 1.45, 0.0)
const SHOULDER_R := Vector3(0.88, 2.55, 0.05)
const POD_HINGE := Vector3(-0.95, 2.92, 0.38)
const NECK := Vector3(0.0, 1.41, -0.18)
## Chód: długość kroku (m), część cyklu na podparciu, wysokość uniesienia stopy, opadnięcie korpusu przy kroku.
const STRIDE: float = 1.2
const STANCE: float = 0.6
const STEP_HEIGHT: float = 0.26
const STEP_BOB: float = 0.07
## Obrót nóg względem korpusu: największy i ten, od którego mech przestępuje.
const TWIST_MAX: float = 0.6
const TWIST_STEP: float = 0.35
## Obroty luf działka przy serii (rad/s).
const BARREL_SPIN: float = 28.0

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
var _pod_glow: StandardMaterial3D
var _core_glow: StandardMaterial3D
var _vent_glow: StandardMaterial3D
var _torso: Node3D
var _hips: Node3D
var _pelvis: Node3D
var _pelvis_rest: Vector3 = Vector3.ZERO
var _arm_pivot: Node3D
var _arm_l: Node3D
var _barrels: Node3D
var _pod_pivot: Node3D
var _pod_lid: Node3D
var _rocket_ports: Array[Node3D] = []
var _legs: Array[LegRig] = []
var _anim_time: float = 0.0
var _stride: float = 0.0
var _impact: float = 0.0
var _stomp_anim: float = 0.0
var _drop: float = 0.0
var _pitch: float = 0.0
var _roll: float = 0.0
var _twist: float = 0.0
var _last_yaw: float = 0.0
var _shuffling: bool = false
var _arm_pitch: float = -0.35
var _barrel_speed: float = 0.0
var _last_burst: int = 0
var _gun_kick: float = 0.0
var _pod_open: float = 0.0
var _pod_hold: float = 0.0
var _pod_kick: float = 0.0
var _spark_timer: float = 0.0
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
	# Miednica nie jest częścią (nie odpada jako złom): znika w wybuchu.
	if is_instance_valid(_pelvis):
		_pelvis.visible = false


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
	_stomp_ring(center)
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
	_pod_kick = 1.0
	_pod_hold = 0.8
	var start: Vector3 = _rocket_start(0)
	for i: int in _rocket_targets.size():
		var rocket := MechRocket.new()
		rocket.damage = rocket_damage
		rocket.radius = rocket_radius
		rocket.owner_rid = get_rid()
		rocket.marker = _markers[i]
		get_parent().add_child(rocket)
		rocket.launch(_rocket_start(i), _rocket_targets[i])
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




# --- animacja ---------------------------------------------------------------

## Proceduralna animacja (E10c): ciężki chód z IK nóg (stopy stoją na ziemi, korpus opada przy każdym
## kroku), nogi zostają w miejscu, gdy korpus się obraca (po przekroczeniu kąta mech przestępuje),
## ramię z działkiem celuje w gracza, lufy się kręcą, wyrzutnia otwiera się i unosi przed salwą,
## przysiad i uderzenie przy tupnięciu, klęk bez nogi, rozglądanie się bez sensora.
func _animate(delta: float) -> void:
	if _rig == null or _torso == null:
		return
	_anim_time += delta
	var speed: float = Vector2(velocity.x, velocity.z).length()
	var walk: float = clampf(speed / walk_speed, 0.0, 1.0)
	_update_twist(delta, walk)
	if _shuffling:
		walk = maxf(walk, 0.55)
	_stride = move_toward(_stride, walk, delta * 2.5)
	_gait = fposmod(_gait + delta * STANCE * maxf(speed, walk_speed * 0.6 * _stride) / STRIDE, 1.0)
	_impact *= exp(-7.0 * delta)
	_stomp_anim *= exp(-5.0 * delta)

	# Poza korpusu: wysokość (przysiad), pochylenie, przechył.
	var drop: float = 0.04 * _stride
	var pitch: float = -0.06 * _stride
	var roll: float = 0.035 * _stride * sin(TAU * _gait)
	var stomp_lift: float = 0.0
	if crippled:
		drop = 0.62
		pitch = -0.22
		roll = 0.12 if _is_leg_gone(&"leg_l") else -0.12
	elif state == State.STOMP:
		var k: float = ease(clampf(_state_time / stomp_windup, 0.0, 1.0), 0.5)
		drop = 0.28 * k
		pitch = 0.08 * k
		roll = -0.05 * k
		stomp_lift = k
	drop += 0.14 * _stomp_anim
	pitch -= 0.1 * _stomp_anim
	var blend: float = 1.0 - exp(-8.0 * delta)
	_drop = lerpf(_drop, drop, blend)
	_pitch = lerpf(_pitch, pitch, blend)
	_roll = lerpf(_roll, roll, blend)
	var bob: float = STEP_BOB * _impact * _stride
	var yaw: float = 0.0
	if blind and not crippled:
		yaw = 0.22 * sin(_anim_time * 1.6) + 0.08 * sin(_anim_time * 4.3)
		_update_blind_sparks(delta)
	_torso.position = TORSO_PIVOT + Vector3(0.0, -_drop - bob, 0.0)
	_torso.rotation = Vector3(_pitch, lerpf(_torso.rotation.y, yaw, blend), _roll)
	if _pelvis != null:
		_pelvis.position = _pelvis_rest + Vector3(0.0, -_drop - bob, 0.0)
		_pelvis.rotation.z = _roll * 0.5

	for leg: LegRig in _legs:
		if leg.part.destroyed:
			continue
		var foot: Vector3 = _gait_offset(leg, fposmod(_gait + leg.phase, 1.0))
		var foot_pitch: float = foot.x
		foot.x = 0.0
		if crippled:
			foot = Vector3(0.0, 0.0, -0.38)
			foot_pitch = 0.0
		elif leg.side > 0.0 and (stomp_lift > 0.0 or _stomp_anim > 0.05):
			foot = foot.lerp(Vector3(0.0, 0.42, -0.18), stomp_lift)
			foot_pitch = lerpf(foot_pitch, 0.25, stomp_lift)
		_solve_leg(leg, _drop + bob, foot, foot_pitch)

	_animate_arms(delta)
	_animate_pod(delta)
	var heat: float = _barrel_speed / BARREL_SPIN
	if _vent_glow != null:
		_vent_glow.emission_energy_multiplier = 1.0 + 0.35 * sin(_anim_time * 2.2) + 2.5 * heat
	if _core_glow != null:
		_core_glow.emission_energy_multiplier = 2.5 + 0.8 * sin(_anim_time * 3.1)


## Kręcenie korpusem bez kroku: nogi stoją, a ich obrót względem korpusu (`_twist`) rośnie; za duży
## albo marsz = przestąpienie (nogi wracają pod korpus).
func _update_twist(delta: float, walk: float) -> void:
	var turned: float = wrapf(rotation.y - _last_yaw, -PI, PI)
	_last_yaw = rotation.y
	_twist = clampf(_twist - turned, -TWIST_MAX, TWIST_MAX)
	if crippled:
		_twist = move_toward(_twist, 0.0, 1.5 * delta)
		_shuffling = false
	elif walk > 0.2:
		_twist = move_toward(_twist, 0.0, 2.5 * delta)
		_shuffling = false
	elif absf(_twist) > TWIST_STEP:
		_shuffling = true
	if _shuffling:
		_twist = move_toward(_twist, 0.0, 1.1 * delta)
		if absf(_twist) < 0.04:
			_shuffling = false
	_hips.rotation.y = _twist


## Przesunięcie stopy względem spoczynku w fazie kroku `u` (0..1): podparcie (stopa sunie do tyłu po
## ziemi), potem przeniesienie łukiem do przodu. x = pochylenie stopy (palce w górę przy przeniesieniu).
func _gait_offset(leg: LegRig, u: float) -> Vector3:
	var half: float = STRIDE * 0.5 * _stride
	var stance: bool = u < STANCE
	if stance and not leg.planted and _stride > 0.3:
		_footstep(leg)
	leg.planted = stance
	if stance:
		return Vector3(0.0, 0.0, lerpf(-half, half, u / STANCE))
	var k: float = (u - STANCE) / (1.0 - STANCE)
	var lift: float = STEP_HEIGHT * sin(PI * k) * minf(1.0, _stride * 2.0)
	return Vector3(0.3 * sin(PI * k) * _stride, lift, lerpf(half, -half, smoothstep(0.0, 1.0, k)))


## Dwuczłonowe IK nogi w płaszczyźnie YZ: biodro opuszczone o `drop`, kostka przesunięta o `foot`
## (y = w górę, z = do tyłu), kolano zawsze do przodu; stopa leży płasko (+ `foot_pitch`).
func _solve_leg(leg: LegRig, drop: float, foot: Vector3, foot_pitch: float) -> void:
	var hip := Vector2(leg.hip_rest.y - drop, leg.hip_rest.z)
	var ankle_rest: Vector3 = leg.hip_rest + leg.knee_rest + leg.ankle_rest
	var d: Vector2 = Vector2(ankle_rest.y + foot.y, ankle_rest.z + foot.z) - hip
	var reach: float = clampf(d.length(), absf(leg.len_a - leg.len_b) + 0.01, leg.len_a + leg.len_b - 0.001)
	var cos_hip: float = (leg.len_a * leg.len_a + reach * reach - leg.len_b * leg.len_b) / (2.0 * leg.len_a * reach)
	var thigh_angle: float = d.angle() + acos(clampf(cos_hip, -1.0, 1.0))
	var knee: Vector2 = hip + Vector2.from_angle(thigh_angle) * leg.len_a
	var shin_angle: float = (hip + d.normalized() * reach - knee).angle()
	var thigh_rot: float = wrapf(thigh_angle - leg.rest_a, -PI, PI)
	var shin_rot: float = wrapf(shin_angle - leg.rest_b - thigh_rot, -PI, PI)
	leg.thigh.position = Vector3(leg.hip_rest.x, hip.x, hip.y)
	leg.thigh.rotation = Vector3(thigh_rot, 0.0, 0.0)
	leg.shin.rotation = Vector3(shin_rot, 0.0, 0.0)
	leg.foot.rotation = Vector3(foot_pitch - thigh_rot - shin_rot, 0.0, 0.0)


## Ramię z działkiem celuje w gracza (w patrolu opuszczone), lufy kręcą się przy ostrzeżeniu i serii,
## każdy strzał lekko szarpie ramieniem. Lewa ręka kołysze się w rytm kroków.
func _animate_arms(delta: float) -> void:
	var arm: EnemyPart = get_part(&"arm_r")
	var armed: bool = arm != null and not arm.destroyed
	var spin: float = 0.0
	if armed and _burst_left > 0:
		spin = BARREL_SPIN
	elif armed and _telegraph_left > 0.0:
		spin = BARREL_SPIN * (0.3 + 0.5 * (1.0 - _telegraph_left / telegraph_time))
	_barrel_speed = move_toward(_barrel_speed, spin, delta * (BARREL_SPIN * 2.0 if spin > _barrel_speed else 9.0))
	if _burst_left < _last_burst:
		_gun_kick = 1.0
	_last_burst = _burst_left
	_gun_kick *= exp(-14.0 * delta)
	if armed:
		var aim: float = -0.35
		if crippled:
			aim = -0.75
		elif state == State.STOMP:
			aim = -0.55
		elif is_alert and not is_ridden():
			var from: Vector3 = _arm_pivot.global_position
			var to: Vector3 = _target_eye()
			aim = clampf(atan2(to.y - from.y + 0.45, Vector2(to.x - from.x, to.z - from.z).length()), -0.6, 0.5)
		_arm_pitch = lerpf(_arm_pitch, aim, 1.0 - exp(-4.0 * delta))
		_arm_pivot.rotation.x = _arm_pitch
		_arm_pivot.position = SHOULDER_R - TORSO_PIVOT + Vector3(0.0, 0.0, 0.05 * _gun_kick)
		if is_instance_valid(_barrels):
			_barrels.rotation.z = wrapf(_barrels.rotation.z + _barrel_speed * delta, -PI, PI)
	var hull: EnemyPart = get_part(&"hull")
	if is_instance_valid(_arm_l) and hull != null and not hull.destroyed:
		var swing: float = -0.22 * _stride * sin(TAU * _gait)
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -0.5 if crippled else swing, 1.0 - exp(-6.0 * delta))


## Wyrzutnia: przy ładowaniu otwiera pokrywę i unosi się, po salwie odskakuje i chwilę zostaje otwarta.
func _animate_pod(delta: float) -> void:
	var pod: EnemyPart = get_part(&"pod")
	if pod == null or pod.destroyed:
		return
	_pod_hold -= delta
	var open: float = 1.0 if _rocket_charge > 0.0 or _pod_hold > 0.0 else 0.0
	_pod_open = move_toward(_pod_open, open, delta * (3.5 if open > _pod_open else 1.5))
	_pod_kick *= exp(-6.0 * delta)
	var eased: float = smoothstep(0.0, 1.0, _pod_open)
	_pod_pivot.rotation.x = 0.32 * eased + 0.18 * _pod_kick
	_pod_pivot.position = POD_HINGE - TORSO_PIVOT + Vector3(0.0, 0.0, 0.12 * _pod_kick)
	if is_instance_valid(_pod_lid):
		_pod_lid.rotation.x = 1.8 * eased
	if _rocket_charge > 0.0:
		_pod_glow.emission_energy_multiplier += 1.5 * sin(_anim_time * 40.0)


func _footstep(leg: LegRig) -> void:
	_impact = 1.0
	var at: Vector3 = leg.foot.global_position
	at.y = global_position.y + 0.05
	Fx.sparks(at, Vector3.UP, COLOR_DUST, 6, 2.0, 0.06, 0.35)
	Fx.play_sound_3d(Fx.WALL_STEP, at, -6.0, 0.1, 40.0)


## Bez sensora z szyi sypią się iskry.
func _update_blind_sparks(delta: float) -> void:
	_spark_timer -= delta
	if _spark_timer > 0.0:
		return
	_spark_timer = randf_range(0.5, 1.3)
	Fx.sparks(_torso.to_global(NECK), Vector3.UP, COLOR_CYAN, 6, 3.0, 0.03, 0.25)


## Fala uderzeniowa tupnięcia: pierścień rosnący do `stomp_radius`.
func _stomp_ring(center: Vector3) -> void:
	_stomp_anim = 1.0
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.88
	mesh.outer_radius = 1.0
	mesh.rings = 32
	mesh.ring_segments = 6
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.75, 0.45, 0.9)
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(ring)
	ring.global_position = center + Vector3.UP * 0.08
	ring.scale = Vector3(0.5, 0.2, 0.5)
	var tween: Tween = ring.create_tween().set_parallel(true)
	tween.tween_property(ring, "scale", Vector3(stomp_radius, 0.5, stomp_radius), 0.4).set_ease(Tween.EASE_OUT) \
			.set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.4)
	tween.chain().tween_callback(ring.queue_free)


func _is_leg_gone(leg_name: StringName) -> bool:
	var leg: EnemyPart = get_part(leg_name)
	return leg == null or leg.destroyed


## Punkt startu rakiety `index`: wylot rury w wyrzutni (stary punkt, gdy modelu brak).
func _rocket_start(index: int) -> Vector3:
	if index < _rocket_ports.size() and is_instance_valid(_rocket_ports[index]):
		return _rocket_ports[index].global_position
	return _pod_position() + Vector3(0, 0.2 * index, 0)


# --- budowa -----------------------------------------------------------------

## Model z `tools/blender/build_mech.py`. Korpus (`_torso`, oś w biodrach) niesie płyty, rdzeń, radiator,
## sensor, ramię (`_arm_pivot` w barku) i wyrzutnię (`_pod_pivot` na zawiasie); nogi i miednica wiszą
## pod `_hips`, który odkręca się od korpusu, gdy mech obraca się w miejscu.
func _build_body() -> void:
	var model: Node3D = _load_model(MODEL_PATH)
	var dark: StandardMaterial3D = _material(COLOR_GRAPHITE)
	_core_glow = _glow_material(COLOR_CORE, 2.5)
	_vent_glow = _glow_material(COLOR_FIRE, 1.0)
	_pod_glow = _glow_material(MechRocket.COLOR_ROCKET, 1.0)
	_legs.clear()
	_rocket_ports.clear()
	_twist = 0.0
	_last_yaw = rotation.y
	_drop = 0.0
	_pitch = 0.0
	_roll = 0.0
	_arm_pitch = -0.35
	_pod_open = 0.0
	_barrel_speed = 0.0
	_hips = Node3D.new()
	_rig.add_child(_hips)
	_torso = Node3D.new()
	_torso.position = TORSO_PIVOT
	_rig.add_child(_torso)
	_arm_pivot = Node3D.new()
	_arm_pivot.position = SHOULDER_R - TORSO_PIVOT
	_torso.add_child(_arm_pivot)
	_pod_pivot = Node3D.new()
	_pod_pivot.position = POD_HINGE - TORSO_PIVOT
	_torso.add_child(_pod_pivot)
	var hip: float = HIP_HEIGHT
	var chest: float = hip + 0.7

	for side: float in [-1.0, 1.0]:
		var suffix: String = "l" if side < 0.0 else "r"
		var leg: EnemyPart = _add_part(StringName("leg_" + suffix), Vector3(side * 0.55, hip * 0.5, 0.0),
				Vector3(0.45, hip, 0.6), 0.6, false, leg_health)
		var thigh: Node3D = _attach(model, "leg_" + suffix, leg, dark)
		_move_part(leg, _hips, Vector3.ZERO)
		if thigh != null:
			_legs.append(LegRig.new(leg, thigh, "_" + suffix, side))

	var hull: EnemyPart = _add_part(&"hull", Vector3(0, chest, 0.25), Vector3(1.6, 1.2, 1.0), 0.5, false, -1.0)
	_attach(model, "hull", hull, dark)
	_arm_l = hull.visual.find_child("arm_l", true, false) as Node3D
	_pelvis = _attach(model, "pelvis", hull, dark)
	if _pelvis != null:
		_pelvis_rest = hull.position + _pelvis.position
		_pelvis.reparent(_hips, false)
		_pelvis.position = _pelvis_rest

	var core: EnemyPart = _add_part(&"core", Vector3(0, chest - 0.05, -0.45), Vector3(0.6, 0.55, 0.4), 2.0, true,
			core_health)
	_attach(model, "core", core, dark)
	var front: EnemyPart = _add_part(&"plate_front", Vector3(0, chest, -0.72), Vector3(1.0, 0.9, 0.12), 0.3, false,
			plate_health)
	_attach(model, "plate_front", front, dark)
	var plates: Array[EnemyPart] = [front]
	for side: float in [-1.0, 1.0]:
		var plate_name: StringName = &"plate_l" if side < 0.0 else &"plate_r"
		var plate: EnemyPart = _add_part(plate_name, Vector3(side * 0.62, chest, -0.5), Vector3(0.36, 1.0, 0.5), 0.3,
				false, side_plate_health)
		_attach(model, String(plate_name), plate, dark)
		plates.append(plate)
	var vent: EnemyPart = _add_part(&"vent", Vector3(0, chest + 0.1, 0.82), Vector3(0.7, 0.5, 0.15), 2.0, true, -1.0)
	_attach(model, "vent", vent, dark)
	var sensor: EnemyPart = _add_part(&"sensor", Vector3(0, chest + 0.78, -0.2), Vector3(0.5, 0.35, 0.5), 1.2, false,
			sensor_health)
	_attach(model, "sensor", sensor, dark)
	for part: EnemyPart in [hull, core, vent, sensor] + plates:
		_move_part(part, _torso, TORSO_PIVOT)

	var arm: EnemyPart = _add_part(&"arm_r", Vector3(1.05, chest - 0.1, -0.3), Vector3(0.35, 0.35, 1.3), 0.8, false,
			arm_health)
	var arm_node: Node3D = _attach(model, "arm_r", arm, dark)
	_move_part(arm, _arm_pivot, SHOULDER_R)
	_muzzle = arm_node.find_child("muzzle", true, false) as Node3D if arm_node != null else null
	_barrels = arm_node.find_child("barrels", true, false) as Node3D if arm_node != null else null
	if _muzzle == null:
		_muzzle = Node3D.new()
		_muzzle.position = Vector3(0, 0, -0.75)
		arm.visual.add_child(_muzzle)

	var pod: EnemyPart = _add_part(&"pod", Vector3(-0.95, chest + 0.95, 0.0), Vector3(0.6, 0.5, 0.8), 1.0, false,
			pod_health)
	var pod_node: Node3D = _attach(model, "pod", pod, dark)
	_move_part(pod, _pod_pivot, POD_HINGE)
	if pod_node != null:
		_pod_lid = pod_node.find_child("pod_lid", true, false) as Node3D
		for i: int in 3:
			var port: Node3D = pod_node.find_child("rocket_%d" % i, true, false) as Node3D
			if port != null:
				_rocket_ports.append(port)
	if model != null:
		model.free()


## Węzeł modelu do części + materiały sterowane z kodu (rdzeń, radiator, rury wyrzutni).
func _attach(model: Node3D, node_name: String, part: EnemyPart, dark: Material) -> Node3D:
	var node: Node3D = _attach_model_node(model, node_name, part, dark)
	if node == null:
		return null
	for mesh_node: Node in [node] + node.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = mesh_node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i: int in mi.mesh.get_surface_count():
			var mat: Material = mi.mesh.surface_get_material(i)
			var mat_name: String = mat.resource_name if mat != null else ""
			if mat_name.begins_with("core_glow"):
				mi.set_surface_override_material(i, _core_glow)
			elif mat_name.begins_with("vent_glow"):
				mi.set_surface_override_material(i, _vent_glow)
			elif mat_name.begins_with("pod_glow"):
				mi.set_surface_override_material(i, _pod_glow)
	return node


## Przenosi część z `_rig` pod węzeł `parent`, którego początek leży w `origin` (układ `_rig`).
func _move_part(part: EnemyPart, parent: Node3D, origin: Vector3) -> void:
	_rig.remove_child(part)
	parent.add_child(part)
	part.position -= origin


func _glow_material(color: Color, energy: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = _material(color)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


## Noga z modelu: udo (początek w biodrze) → goleń (kolano) → stopa (kostka); bazy w spoczynku = jednostkowe.
class LegRig:
	var part: EnemyPart
	var thigh: Node3D
	var shin: Node3D
	var foot: Node3D
	var side: float
	## Przesunięcie fazy kroku (nogi na przemian).
	var phase: float
	var hip_rest: Vector3
	var knee_rest: Vector3
	var ankle_rest: Vector3
	var len_a: float
	var len_b: float
	var rest_a: float
	var rest_b: float
	## Stopa w fazie podparcia (zmiana na true = krok).
	var planted: bool = true

	func _init(leg_part: EnemyPart, thigh_node: Node3D, suffix: String, leg_side: float) -> void:
		part = leg_part
		thigh = thigh_node
		shin = thigh.find_child("shin" + suffix, true, false) as Node3D
		foot = shin.find_child("foot" + suffix, true, false) as Node3D
		side = leg_side
		phase = 0.0 if leg_side < 0.0 else 0.5
		hip_rest = thigh.position
		knee_rest = shin.position
		ankle_rest = foot.position
		len_a = Vector2(knee_rest.y, knee_rest.z).length()
		len_b = Vector2(ankle_rest.y, ankle_rest.z).length()
		rest_a = Vector2(knee_rest.y, knee_rest.z).angle()
		rest_b = Vector2(ankle_rest.y, ankle_rest.z).angle()
