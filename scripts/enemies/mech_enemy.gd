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
## Wysokość środka klatki piersiowej (punkt celowania, znacznik HUD) i szyi nad stopami.
const CHEST_HEIGHT: float = 3.3
## Jazda na maszynie: szarpanie korpusem (rad/s) i jak często zmienia kierunek.
const RIDE_SHAKE_SPEED: float = 2.2
const RIDE_SHAKE_RATE: float = 2.5
const PLATE_NAMES: Array[StringName] = [&"plate_front", &"plate_l", &"plate_r"]
const MODEL_PATH: String = "res://assets/models/enemies/mech.glb"
const COLOR_GRAPHITE := Color(0.2, 0.21, 0.23)
const COLOR_CORE := Color(0.25, 0.9, 1.0)
const COLOR_DUST := Color(0.55, 0.55, 0.58)
## Osie animacji w układzie mecha, gdy modelu brak (normalnie czytane z węzłów modelu): pas (korpus),
## barki, szyja, podstawa słupa wyrzutni i zawias wyrzutni na jego szczycie.
const WAIST := Vector3(0.0, 2.5, 0.02)
const SHOULDER_R := Vector3(1.02, 3.58, 0.02)
const SHOULDER_L := Vector3(-1.02, 3.58, 0.02)
const NECK := Vector3(0.0, 4.0, -0.04)
const POST_BASE := Vector3(-0.6, 3.84, 0.5)
const POD_HINGE := Vector3(-0.86, 4.3, 0.36)
## Chód: długość kroku (m), część cyklu na podparciu, wysokość uniesienia stopy, opadnięcie korpusu przy kroku,
## rozstaw stóp na zewnątrz od bioder (szeroka postawa z E10) i kołysanie bioder na boki.
const STRIDE: float = 1.5
const STANCE: float = 0.6
const STEP_HEIGHT: float = 0.34
const STEP_BOB: float = 0.1
const STANCE_WIDTH: float = 0.18
const HIP_SWAY: float = 0.06
## Obrót nóg względem korpusu: największy i ten, od którego mech przestępuje.
const TWIST_MAX: float = 0.6
const TWIST_STEP: float = 0.35
## Obroty luf działka przy serii (rad/s).
const BARREL_SPIN: float = 28.0
## Klęk bez nogi: o ile opada miednica.
const KNEEL_DROP: float = 0.95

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
var _waist: Vector3 = WAIST
var _pelvis: EnemyPart
var _pelvis_rest: Vector3 = Vector3.ZERO
var _neck: Node3D
var _neck_rest: Vector3 = NECK
var _arm_r: ArmRig
var _arm_l: ArmRig
var _fingers: Array[Node3D] = []
var _thumb: Node3D
var _barrels: Node3D
var _post: Node3D
var _post_base: Vector3 = POST_BASE
var _pod_hinge: Vector3 = POD_HINGE
var _pod_pivot: Node3D
var _pod_lid: Node3D
var _pod_tubes: Node3D
var _pod_tubes_rest: Vector3 = Vector3.ZERO
var _rocket_ports: Array[Node3D] = []
var _legs: Array[LegRig] = []
## Dodatkowe bryły stref trafień (nazwa części → bryły), wyłączane, gdy część odpadnie.
var _extra_shapes: Dictionary = {}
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
var _sway: float = 0.0
var _lead: float = 0.0
var _head_yaw: float = 0.0
var _head_pitch: float = 0.0
var _curl: float = 0.3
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
	return global_position + Vector3(0, CHEST_HEIGHT, 0)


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
	capsule.height = 4.0
	shape.shape = capsule
	shape.position.y = 2.0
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
	var shapes: Array = _extra_shapes.get(part.part_name, [])
	for shape: Variant in shapes:
		(shape as CollisionShape3D).set_deferred("disabled", true)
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

## Proceduralna animacja (E10c): ciężki chód z IK nóg (`EnemyLimbIK`; stopy stoją na ziemi w szerokim
## rozkroku, korpus opada i kołysze się na boki przy każdym kroku), nogi zostają w miejscu, gdy korpus się
## obraca (po przekroczeniu kąta mech przestępuje), korpus i głowa odwracają się do celu, prawe ramię podnosi
## działko do celowania, lufy się kręcą, lewa ręka kołysze się w marszu i zwisa w spoczynku, słup wyrzutni
## odchyla się, a wyrzutnia unosi, wysuwa rury i uchyla pokrywę przed salwą, przysiad z pięścią w górze
## i uderzenie przy tupnięciu, klęk bez nogi (dłoń na kolanie, działko oparte), rozglądanie się bez sensora.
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

	# Poza korpusu: wysokość (ugięte kolana, przysiad), pochylenie, przechył, kołysanie bioder.
	var drop: float = 0.08 * _stride
	var pitch: float = -0.05 - 0.06 * _stride
	var roll: float = 0.035 * _stride * sin(TAU * _gait)
	var sway: float = HIP_SWAY * _stride * sin(TAU * _gait)
	var stomp_lift: float = 0.0
	if crippled:
		drop = KNEEL_DROP
		pitch = -0.36
		roll = 0.1 if _is_leg_gone(&"leg_l") else -0.1
		sway = 0.0
	elif state == State.STOMP:
		var k: float = ease(clampf(_state_time / stomp_windup, 0.0, 1.0), 0.5)
		drop = 0.32 * k
		pitch = 0.06 * k
		roll = -0.06 * k
		sway = -0.1 * k
		stomp_lift = k
	drop += 0.2 * _stomp_anim
	pitch -= 0.14 * _stomp_anim
	var blend: float = 1.0 - exp(-8.0 * delta)
	_drop = lerpf(_drop, drop, blend)
	_pitch = lerpf(_pitch, pitch, blend)
	_roll = lerpf(_roll, roll, blend)
	_sway = lerpf(_sway, sway, blend)
	var bob: float = STEP_BOB * _impact * _stride
	var lead: float = 0.0
	if blind and not crippled:
		lead = 0.22 * sin(_anim_time * 1.6) + 0.08 * sin(_anim_time * 4.3)
		_update_blind_sparks(delta)
	elif is_alert and not is_ridden() and state != State.STOMP:
		lead = clampf(_local_yaw(_target_pos()), -0.3, 0.3)
	_lead = lerpf(_lead, lead, 1.0 - exp(-3.0 * delta))
	_torso.position = _waist + Vector3(_sway, -_drop - bob, 0.0)
	_torso.rotation = Vector3(_pitch, _lead, _roll)
	if _pelvis != null:
		_pelvis.position = _pelvis_rest + Vector3(_sway, -_drop - bob, 0.0)
		_pelvis.rotation = Vector3(_pitch * 0.4, 0.0, _roll * 0.5)

	for leg: LegRig in _legs:
		if leg.part.destroyed:
			continue
		var foot: Vector3 = _gait_offset(leg, fposmod(_gait + leg.phase, 1.0))
		var foot_pitch: float = foot.x
		foot.x = leg.side * STANCE_WIDTH
		if crippled:
			foot = Vector3(leg.side * 0.04, 0.0, -0.62)
			foot_pitch = 0.0
		elif leg.side > 0.0 and (stomp_lift > 0.0 or _stomp_anim > 0.05):
			foot = foot.lerp(Vector3(leg.side * 0.2, 0.62, -0.3), stomp_lift)
			foot_pitch = lerpf(foot_pitch, 0.2, stomp_lift)
		leg.swing = foot.z
		leg.solve(_drop + bob, _sway, foot, foot_pitch)

	_animate_arms(delta)
	_animate_head(delta)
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


## Prawe ramię: w spoczynku działko zwisa skośnie w przód, w walce ramię i łokieć podnoszą je na linię
## celu (lufy kręcą się przy ostrzeżeniu i serii, każdy strzał szarpie łokciem). Lewa ręka kołysze się
## w rytm kroków (przeciwnie do nogi po tej samej stronie), przy tupnięciu zaciska pięść nad głową.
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
	var t: float = 1.0 - exp(-5.0 * delta)
	var half: float = STRIDE * 0.5
	var swing_l: float = 0.0
	var swing_r: float = 0.0
	for leg: LegRig in _legs:
		if leg.side < 0.0:
			swing_l = leg.swing / half
		else:
			swing_r = leg.swing / half
	var stomp: float = ease(clampf(_state_time / stomp_windup, 0.0, 1.0), 0.5) if state == State.STOMP else 0.0
	if armed and _arm_r != null:
		var shoulder: float = 0.16 + 0.12 * swing_r
		var elbow: float = 0.55
		var yaw: float = 0.0
		if crippled:
			shoulder = 0.3
			elbow = 0.55
		elif state == State.STOMP:
			shoulder = lerpf(shoulder, -0.2, stomp)
			elbow = lerpf(elbow, 0.35, stomp)
		elif is_alert and not is_ridden():
			var aim: Vector2 = _arm_aim(_arm_r, _target_eye())
			yaw = aim.x
			shoulder = clampf(aim.y * 0.4, 0.15, 0.85)
			elbow = clampf(aim.y - shoulder, 0.2, 1.6)
		_arm_r.pose(shoulder, elbow - 0.14 * _gun_kick, yaw, 0.06, t, Vector3(0.0, 0.0, 0.06 * _gun_kick))
		if is_instance_valid(_barrels):
			_barrels.rotation.y = wrapf(_barrels.rotation.y + _barrel_speed * delta, -PI, PI)
	if _arm_l != null and not _arm_l.part.destroyed:
		var shoulder_l: float = 0.06 + 0.02 * sin(_anim_time * 1.3) + 0.26 * swing_l
		var elbow_l: float = 0.22 + 0.12 * _stride
		var roll_l: float = -0.08
		var curl: float = 0.35 + 0.1 * _stride
		if crippled:
			shoulder_l = 0.55
			elbow_l = 0.45
			roll_l = -0.02
			curl = 0.15
		elif state == State.STOMP or _stomp_anim > 0.05:
			var fist: float = maxf(stomp, _stomp_anim)
			shoulder_l = lerpf(shoulder_l, 0.7, fist)
			elbow_l = lerpf(elbow_l, 1.6, fist)
			roll_l = lerpf(roll_l, -0.25, fist)
			curl = lerpf(curl, 1.4, fist)
		elif _rocket_charge > 0.0:
			curl = 1.0
		_arm_l.pose(shoulder_l, elbow_l, 0.0, roll_l, t, Vector3.ZERO)
		_curl = lerpf(_curl, curl, t)
		for i: int in _fingers.size():
			_fingers[i].rotation.z = _curl * (0.9 + 0.08 * float(i))
		if is_instance_valid(_thumb):
			_thumb.rotation.z = _curl * 0.6


## Kierunek celu z barku w układzie korpusu: x = odchylenie ramienia, y = kąt przedramienia od pionu w dół.
func _arm_aim(arm: ArmRig, target: Vector3) -> Vector2:
	var local: Vector3 = _torso.global_transform.affine_inverse() * target - arm.shoulder
	var yaw: float = clampf(atan2(-local.x, -local.z), -0.35, 0.35)
	var elevation: float = atan2(local.y, Vector2(local.x, local.z).length())
	return Vector2(yaw, clampf(PI * 0.5 + elevation, 0.6, 2.3))


## Głowa (sensor) obraca się na szyi w stronę celu; bez celu powoli się rozgląda.
func _animate_head(delta: float) -> void:
	var sensor: EnemyPart = get_part(&"sensor")
	if _neck == null or sensor == null or sensor.destroyed:
		return
	var yaw: float = 0.35 * sin(_anim_time * 0.35) + 0.1 * sin(_anim_time * 1.1)
	var pitch: float = -0.1
	if crippled:
		pitch = 0.15
	if is_alert and not is_ridden():
		var local: Vector3 = _torso.global_transform.affine_inverse() * _target_eye() - _neck.position
		yaw = clampf(atan2(-local.x, -local.z), -0.75, 0.75)
		pitch = clampf(atan2(local.y, Vector2(local.x, local.z).length()), -0.45, 0.35)
	var t: float = 1.0 - exp(-4.0 * delta)
	_head_yaw = lerpf(_head_yaw, yaw, t)
	_head_pitch = lerpf(_head_pitch, pitch, t)
	_neck.rotation = Vector3(_head_pitch, _head_yaw, 0.0)


## Wyrzutnia: przy ładowaniu słup odchyla się, wyrzutnia unosi przód, wysuwa rury i uchyla pokrywę,
## po salwie odskakuje i chwilę zostaje otwarta.
func _animate_pod(delta: float) -> void:
	var pod: EnemyPart = get_part(&"pod")
	_pod_hold -= delta
	var open: float = 1.0 if _rocket_charge > 0.0 or _pod_hold > 0.0 else 0.0
	if pod == null or pod.destroyed:
		open = 0.0
	_pod_open = move_toward(_pod_open, open, delta * (3.5 if open > _pod_open else 1.5))
	_pod_kick *= exp(-6.0 * delta)
	var eased: float = smoothstep(0.0, 1.0, _pod_open)
	var post_angle: float = 0.18 * eased - 0.12 * _pod_kick
	if is_instance_valid(_post):
		_post.rotation.x = post_angle
	if pod == null or pod.destroyed:
		return
	var base: Vector3 = _post_base - _waist
	var hinge: Vector3 = base + Basis(Vector3.RIGHT, post_angle) * (_pod_hinge - _post_base)
	_pod_pivot.position = hinge + Vector3(0.0, 0.0, 0.1 * _pod_kick)
	_pod_pivot.rotation.x = post_angle + 0.2 * eased + 0.2 * _pod_kick
	if is_instance_valid(_pod_lid):
		_pod_lid.rotation.x = 0.75 * eased
	if is_instance_valid(_pod_tubes):
		_pod_tubes.position = _pod_tubes_rest + Vector3(0.0, 0.0, -0.1 * eased + 0.08 * _pod_kick)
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
	Fx.sparks(_torso.to_global(_neck_rest - _waist), Vector3.UP, COLOR_CYAN, 6, 3.0, 0.03, 0.25)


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


## Kąt (w poziomie) od przodu mecha do punktu; dodatni = cel po lewej.
func _local_yaw(point: Vector3) -> float:
	var local: Vector3 = global_transform.affine_inverse() * point
	return atan2(-local.x, -local.z)


## Punkt startu rakiety `index`: wylot rury w wyrzutni (stary punkt, gdy modelu brak).
func _rocket_start(index: int) -> Vector3:
	if index < _rocket_ports.size() and is_instance_valid(_rocket_ports[index]):
		return _rocket_ports[index].global_position
	return _pod_position() + Vector3(0, 0.2 * index, 0)


# --- budowa -----------------------------------------------------------------

## Model z `tools/blender/build_mech.py` (E10). Korpus (`_torso`, oś w pasie) niesie kadłub z naramiennikami
## i słupem wyrzutni, płyty, rdzeń, radiator, głowę (`_neck`), oba ramiona (`ArmRig`: bark → łokieć, prawe
## z działkiem, lewe z dłonią) i wyrzutnię (`_pod_pivot` na szczycie słupa); nogi i miednica wiszą pod
## `_hips`, który odkręca się od korpusu, gdy mech obraca się w miejscu. Lewe ramię i miednica to osobne
## strefy trafień (×0,5 jak kadłub, nie do odstrzelenia), żeby kule trafiały w to, co widać.
func _build_body() -> void:
	var model: Node3D = _load_model(MODEL_PATH)
	var dark: StandardMaterial3D = _material(COLOR_GRAPHITE)
	_core_glow = _glow_material(COLOR_CORE, 2.5)
	_vent_glow = _glow_material(COLOR_FIRE, 1.0)
	_pod_glow = _glow_material(MechRocket.COLOR_ROCKET, 1.0)
	_legs.clear()
	_rocket_ports.clear()
	_fingers.clear()
	_extra_shapes.clear()
	_twist = 0.0
	_last_yaw = rotation.y
	_drop = 0.0
	_pitch = 0.0
	_roll = 0.0
	_sway = 0.0
	_lead = 0.0
	_head_yaw = 0.0
	_head_pitch = 0.0
	_pod_open = 0.0
	_barrel_speed = 0.0
	_waist = _point(model, "hull", WAIST)
	_neck_rest = _point(model, "sensor", NECK)
	_post_base = _point(model, "pod_post", POST_BASE)
	_pod_hinge = _point(model, "pod", POD_HINGE)
	_pelvis_rest = _point(model, "pelvis", Vector3(0.0, 2.2, 0.0))
	var shoulder_r: Vector3 = _point(model, "arm_r", SHOULDER_R)
	var shoulder_l: Vector3 = _point(model, "arm_l", SHOULDER_L)
	_hips = Node3D.new()
	_rig.add_child(_hips)
	_torso = Node3D.new()
	_torso.position = _waist
	_rig.add_child(_torso)
	_neck = Node3D.new()
	_neck.position = _neck_rest - _waist
	_torso.add_child(_neck)
	_pod_pivot = Node3D.new()
	_pod_pivot.position = _pod_hinge - _waist
	_torso.add_child(_pod_pivot)

	for side: float in [-1.0, 1.0]:
		var suffix: String = "l" if side < 0.0 else "r"
		var hip: Vector3 = _point(model, "leg_" + suffix, Vector3(side * 0.5, 2.12, 0.0))
		var leg: EnemyPart = _add_part(StringName("leg_" + suffix), hip + Vector3(0.0, -0.45, -0.06),
				Vector3(0.56, 1.0, 0.8), 0.6, false, leg_health)
		var thigh: Node3D = _attach(model, "leg_" + suffix, leg, dark)
		_move_part(leg, _hips, Vector3.ZERO)
		if thigh != null:
			var rig := LegRig.new(leg, thigh, "_" + suffix, side)
			rig.thigh_shape = _first_shape(leg)
			rig.shin_shape = _add_shape(leg, Vector3(0.55, 1.35, 0.76))
			_legs.append(rig)
	_pelvis = _add_part(&"pelvis", _pelvis_rest, Vector3(1.0, 0.6, 0.62), 0.5, false, -1.0)
	_attach(model, "pelvis", _pelvis, dark)
	_move_part(_pelvis, _hips, Vector3.ZERO)

	var hull: EnemyPart = _add_part(&"hull", Vector3(0.0, 3.2, 0.25), Vector3(1.5, 1.5, 1.4), 0.5, false, -1.0)
	var hull_node: Node3D = _attach(model, "hull", hull, dark)
	for side: float in [-1.0, 1.0]:
		_add_shape(hull, Vector3(0.62, 0.62, 0.9), Transform3D(Basis(), Vector3(side * 1.14, 3.72, 0.0) - hull.position))
	_post = hull_node.find_child("pod_post", true, false) as Node3D if hull_node != null else null
	var core: EnemyPart = _add_part(&"core", Vector3(0.0, 3.36, -0.33), Vector3(0.5, 0.5, 0.28), 2.0, true,
			core_health)
	_attach(model, "core", core, dark)
	var front: EnemyPart = _add_part(&"plate_front", Vector3(0.0, 3.42, -0.56), Vector3(1.0, 0.92, 0.18), 0.3,
			false, plate_health)
	_attach(model, "plate_front", front, dark)
	var plates: Array[EnemyPart] = [front]
	for side: float in [-1.0, 1.0]:
		var plate_name: StringName = &"plate_l" if side < 0.0 else &"plate_r"
		var plate: EnemyPart = _add_part(plate_name, Vector3(side * 0.68, 3.58, -0.15), Vector3(0.42, 0.66, 0.8), 0.3,
				false, side_plate_health)
		_attach(model, String(plate_name), plate, dark)
		plates.append(plate)
	var vent: EnemyPart = _add_part(&"vent", Vector3(0.0, 3.42, 1.0), Vector3(0.72, 0.72, 0.12), 2.0, true, -1.0)
	_attach(model, "vent", vent, dark)
	for part: EnemyPart in [hull, core, vent] + plates:
		_move_part(part, _torso, _waist)
	var sensor: EnemyPart = _add_part(&"sensor", Vector3(0.0, 4.3, -0.06), Vector3(0.66, 0.62, 0.7), 1.2, false,
			sensor_health)
	_attach(model, "sensor", sensor, dark)
	_move_part(sensor, _neck, _neck_rest)

	var arm: EnemyPart = _add_part(&"arm_r", shoulder_r + Vector3(0.04, -1.35, -0.02), Vector3(0.55, 1.6, 0.68), 0.8,
			false, arm_health)
	_arm_r = _make_arm(model, "arm_r", "fore_r", arm, shoulder_r, dark, Vector3(0.0, -0.75, -0.02))
	var arm_node: Node3D = _arm_r.upper
	_muzzle = arm_node.find_child("muzzle", true, false) as Node3D if arm_node != null else null
	_barrels = arm_node.find_child("barrels", true, false) as Node3D if arm_node != null else null
	if _muzzle == null:
		_muzzle = Node3D.new()
		_muzzle.position = Vector3(0, -1.5, 0)
		arm.visual.add_child(_muzzle)
	var arm_l: EnemyPart = _add_part(&"arm_l", shoulder_l + Vector3(-0.04, -1.25, 0.0), Vector3(0.45, 1.2, 0.5), 0.5,
			false, -1.0)
	_arm_l = _make_arm(model, "arm_l", "fore_l", arm_l, shoulder_l, dark, Vector3(0.0, -0.55, -0.02))
	if _arm_l.upper != null:
		for i: int in 4:
			var finger: Node3D = _arm_l.upper.find_child("finger_l_%d" % i, true, false) as Node3D
			if finger != null:
				_fingers.append(finger)
		_thumb = _arm_l.upper.find_child("thumb_l", true, false) as Node3D

	var pod: EnemyPart = _add_part(&"pod", Vector3(-0.9, 4.62, 0.12), Vector3(0.8, 0.6, 1.06), 1.0, false,
			pod_health)
	var pod_node: Node3D = _attach(model, "pod", pod, dark)
	_move_part(pod, _pod_pivot, _pod_hinge)
	if pod_node != null:
		_pod_lid = pod_node.find_child("pod_lid", true, false) as Node3D
		_pod_tubes = pod_node.find_child("pod_tubes", true, false) as Node3D
		if _pod_tubes != null:
			_pod_tubes_rest = _pod_tubes.position
		for i: int in 6:
			var port: Node3D = pod_node.find_child("rocket_%d" % i, true, false) as Node3D
			if port != null:
				_rocket_ports.append(port)
	if model != null:
		model.free()
	# Od razu poza spoczynkowa (ręce i nogi jak w biegu AI), także gdy fizyka jeszcze nie ruszyła.
	_animate(1.0)


## Ramię z modelu: pivot w barku (dziecko korpusu), część trafień przeniesiona pod niego; pierwsza bryła
## kolizji jedzie z przedramieniem, druga (dodana) z ramieniem.
func _make_arm(model: Node3D, node_name: String, fore_name: String, part: EnemyPart, shoulder: Vector3,
		dark: Material, fore_center: Vector3) -> ArmRig:
	var rig := ArmRig.new()
	rig.part = part
	rig.shoulder = shoulder - _waist
	rig.pivot = Node3D.new()
	rig.pivot.position = rig.shoulder
	_torso.add_child(rig.pivot)
	rig.upper = _attach(model, node_name, part, dark)
	_move_part(part, rig.pivot, shoulder)
	rig.fore = rig.upper.find_child(fore_name, true, false) as Node3D if rig.upper != null else null
	rig.fore_shape = _first_shape(part)
	rig.fore_center = fore_center
	rig.upper_shape = _add_shape(part, Vector3(0.52, 0.95, 0.56))
	return rig


## Punkt węzła modelu w układzie mecha (zapasowy, gdy węzła brak).
func _point(model: Node3D, node_name: String, fallback: Vector3) -> Vector3:
	if model == null or model.find_child(node_name, true, false) == null:
		return fallback
	return _model_point(model, node_name)


## Dodatkowa bryła strefy trafień części (Area3D może mieć kilka); wyłączana, gdy część odpadnie.
func _add_shape(part: EnemyPart, size: Vector3, xform: Transform3D = Transform3D.IDENTITY) -> CollisionShape3D:
	var box := BoxShape3D.new()
	box.size = size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.transform = xform
	part.add_child(shape)
	var shapes: Array = _extra_shapes.get(part.part_name, [])
	shapes.append(shape)
	_extra_shapes[part.part_name] = shapes
	return shape


## Bryła kolizji założona przez `EnemyPart.setup()`.
func _first_shape(part: EnemyPart) -> CollisionShape3D:
	for child: Node in part.get_children():
		if child is CollisionShape3D:
			return child as CollisionShape3D
	return null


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


## Ramię z modelu: `pivot` w barku obraca całe ramię (pochylenie, odchylenie, odwiedzenie), `fore` zgina
## łokieć; bryły strefy trafień jadą za ramieniem i przedramieniem.
class ArmRig:
	var part: EnemyPart
	var pivot: Node3D
	## Węzeł modelu ramienia (origin w barku) i przedramienia (origin w łokciu).
	var upper: Node3D
	var fore: Node3D
	## Bark w układzie korpusu.
	var shoulder: Vector3
	var fore_shape: CollisionShape3D
	var upper_shape: CollisionShape3D
	## Środek bryły przedramienia względem łokcia.
	var fore_center: Vector3
	var pitch: float = 0.15
	var elbow: float = 0.4
	var yaw: float = 0.0
	var roll: float = 0.0

	## Płynne przejście do pozy: `t` = udział nowej pozy w tej klatce, `offset` = przesunięcie barku (odrzut).
	func pose(shoulder_pitch: float, elbow_bend: float, arm_yaw: float, arm_roll: float, t: float,
			offset: Vector3) -> void:
		if part.destroyed:
			return
		pitch = lerpf(pitch, shoulder_pitch, t)
		elbow = lerpf(elbow, elbow_bend, t)
		yaw = lerpf(yaw, arm_yaw, t)
		roll = lerpf(roll, arm_roll, t)
		pivot.position = shoulder + offset
		pivot.rotation = Vector3(pitch, yaw, roll)
		if upper == null or fore == null:
			return
		fore.rotation.x = elbow
		if fore_shape != null:
			fore_shape.transform = upper.transform * fore.transform * Transform3D(Basis(), fore_center)
		if upper_shape != null:
			upper_shape.transform = upper.transform * Transform3D(Basis(), Vector3(0.04, -0.4, 0.0))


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
	var knee_off: Vector3
	var ankle_off: Vector3
	var len_a: float
	var len_b: float
	## Stopa w fazie podparcia (zmiana na true = krok).
	var planted: bool = true
	## Ostatnie przesunięcie stopy w przód/tył (+ = do tyłu): kołysanie ręki po tej stronie.
	var swing: float = 0.0
	var thigh_shape: CollisionShape3D
	var shin_shape: CollisionShape3D

	func _init(leg_part: EnemyPart, thigh_node: Node3D, suffix: String, leg_side: float) -> void:
		part = leg_part
		thigh = thigh_node
		shin = thigh.find_child("shin" + suffix, true, false) as Node3D
		foot = shin.find_child("foot" + suffix, true, false) as Node3D
		side = leg_side
		phase = 0.0 if leg_side < 0.0 else 0.5
		hip_rest = thigh.position
		knee_off = shin.position
		ankle_off = foot.position
		len_a = knee_off.length()
		len_b = ankle_off.length()

	## IK nogi (`EnemyLimbIK`): biodro opuszczone o `drop` i przesunięte w bok o `sway`, kostka przesunięta
	## o `offset` względem spoczynku (y = w górę, z = do tyłu), kolano do przodu i lekko na zewnątrz,
	## stopa leży płasko (+ `foot_pitch`, dodatni = palce w górę). Bryły trafień jadą za udem i goleni.
	func solve(drop: float, sway: float, offset: Vector3, foot_pitch: float) -> void:
		var hip: Vector3 = hip_rest + Vector3(sway, -drop, 0.0)
		var ankle: Vector3 = hip_rest + knee_off + ankle_off + offset
		var knee: Vector3 = EnemyLimbIK.two_bone(hip, ankle, len_a, len_b, Vector3(side * 0.15, 0.0, -1.0))
		var thigh_basis: Basis = EnemyLimbIK.aim(knee_off, Vector3.RIGHT, knee - hip, Vector3.RIGHT)
		var shin_basis: Basis = EnemyLimbIK.aim(ankle_off, Vector3.RIGHT, ankle - knee, Vector3.RIGHT)
		thigh.transform = Transform3D(thigh_basis, hip)
		shin.transform = Transform3D(thigh_basis.transposed() * shin_basis, knee_off)
		foot.transform = Transform3D(shin_basis.transposed() * Basis(Vector3.RIGHT, foot_pitch), ankle_off)
		if thigh_shape != null:
			thigh_shape.transform = thigh.transform * Transform3D(Basis(), knee_off * 0.5 + Vector3(0.0, 0.0, -0.06))
		if shin_shape != null:
			shin_shape.transform = thigh.transform * shin.transform \
					* Transform3D(Basis(), ankle_off * 0.5 + Vector3(0.0, -0.18, -0.02))
