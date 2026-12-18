class_name DroneEnemy
extends Enemy
## Latający dron bojowy: krąży nad graczem i strzela z góry krótkimi seriami.
## Części: kadłub, sensor (krytyk — zniszczenie zabija), działko pod spodem
## (zniszczenie = dron przechodzi w atak kamikaze) i cztery wirniki
## (odstrzelenie dowolnego = dron spada i wybucha przy uderzeniu).

enum Mode { PATROL, COMBAT, KAMIKAZE, CRASHING }

const COLOR_RED := Color(1.0, 0.25, 0.15)
const COLOR_GRAPHITE := Color(0.2, 0.21, 0.23)
const COLOR_SMOKE := Color(0.2, 0.2, 0.21, 0.75)
const MODEL_PATH: String = "res://assets/models/enemies/drone.glb"
## Prędkość łopat (rad/s) w trybach lotu; zmienia się płynnie (`BLADE_SPIN_UP`).
const BLADE_SPEED_PATROL: float = 42.0
const BLADE_SPEED_COMBAT: float = 58.0
const BLADE_SPEED_KAMIKAZE: float = 80.0
const BLADE_SPEED_CRASHING: float = 24.0
const BLADE_SPIN_UP: float = 3.0
## Spadanie: przechył w stronę urwanego wirnika (rad na metr przesunięcia wirnika) i chybotanie.
const CRASH_TILT: float = 0.9
## Dalej od domu dron leci szybko (przelot), bliżej krąży wolno.
const TRANSIT_DISTANCE: float = 15.0
const CRASH_WOBBLE: float = 0.22
## Lekkie kołysanie w zawisie (m, rad/s).
const HOVER_BOB: float = 0.035
const HOVER_BOB_SPEED: float = 2.3
const HUM_START_DISTANCE: float = 45.0
## Jazda na maszynie: jak daleko i szybko dron szarpie (m, m/s) i jak szybko się kręci (rad/s).
const THRASH_DISTANCE: float = 6.0
const THRASH_SPEED: float = 14.0
const THRASH_SPIN: float = 5.0
const HUM_STOP_DISTANCE: float = 55.0
const ROTOR_OFFSETS: Array[Vector3] = [
	Vector3(-0.55, 0.06, -0.55), Vector3(0.55, 0.06, -0.55),
	Vector3(-0.55, 0.06, 0.55), Vector3(0.55, 0.06, 0.55),
]

@export_group("Parts")
@export var sensor_health: float = 30.0
@export var gun_health: float = 25.0
@export var rotor_health: float = 18.0

@export_group("Flight")
@export var max_speed: float = 11.0
@export var acceleration: float = 14.0
@export var orbit_radius: float = 14.0
## Prędkość krążenia wokół gracza (m/s po okręgu).
@export var orbit_speed: float = 4.0
@export var hover_height: float = 6.0
@export var min_clearance: float = 3.5
## Jak daleko od miejsca startu dron goni gracza, którego nie widzi.
@export var leash_range: float = 80.0
## Po ilu sekundach bez kontaktu wzrokowego dron wraca do patrolu.
@export var lose_track_time: float = 7.0

@export_group("Kamikaze")
@export var dive_speed: float = 18.0
@export var dive_windup: float = 0.8
@export var explosion_radius: float = 4.5
@export var explosion_damage: float = 25.0
@export var crash_damage: float = 15.0
@export var crash_gravity: float = 16.0

static var _smoke_tex: Texture2D

## Dom patrolu ustawiony z zewnątrz (posiłki lecące nad posterunek); INF = miejsce startu.
var patrol_home: Vector3 = Vector3.INF
var mode: Mode = Mode.PATROL

var _orbit_angle: float = 0.0
var _orbit_dir: float = 1.0
var _orbit_flip_timer: float = 4.0
var _lost_time: float = 0.0
var _mode_time: float = 0.0
var _beep_timer: float = 0.0
var _thrash_timer: float = 0.0
var _thrash_target: Vector3 = Vector3.ZERO
var _smoke_timer: float = 0.0
var _time: float = 0.0
var _blades: Array[Node3D] = []
var _blade_angle_speed: float = 0.0
## Dym z urwanego wirnika (cząstki w układzie świata, żeby ciągnęły się za spadającym dronem).
var _smoke: CPUParticles3D
var _crash_tilt: Vector2 = Vector2.ZERO
var _hum: AudioStreamPlayer3D


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	super._ready()
	_time = randf() * 10.0
	_hum = AudioStreamPlayer3D.new()
	_hum.stream = Fx.DRONE_HUM
	_hum.volume_db = -7.0
	_hum.unit_size = 5.0
	_hum.max_distance = HUM_STOP_DISTANCE
	add_child(_hum)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	_time += delta
	_mode_time += delta
	_spin_blades(delta)
	if not _find_player():
		return
	if _update_knockback(delta):
		_update_pose(delta)
		return
	if is_ridden() and (mode == Mode.PATROL or mode == Mode.COMBAT):
		_thrash(delta)
	else:
		_update_mode(delta)
	if _dead:
		return
	move_and_slide()
	_update_pose(delta)
	_update_hum()
	_hum.pitch_scale = clampf(0.9 + velocity.length() * 0.025, 0.85, 1.4)
	if mode == Mode.CRASHING:
		_hum.pitch_scale = 0.75 + 0.15 * sin(_time * 30.0)


func _update_mode(delta: float) -> void:
	match mode:
		Mode.PATROL:
			_update_sight(delta)
			if is_alert:
				_enter_combat()
			# Daleko od domu (posiłki posterunku w drodze) dron leci szybko.
			var far: bool = global_position.distance_to(get_home()) > TRANSIT_DISTANCE
			_steer(_patrol_target(), max_speed if far else 3.0, acceleration * (1.0 if far else 0.5), delta)
		Mode.COMBAT:
			_update_sight(delta)
			_update_combat(delta)
		Mode.KAMIKAZE:
			_update_kamikaze(delta)
		Mode.CRASHING:
			_update_crash(delta)


## Jazda na maszynie: dron szarpie się w losowe strony i kręci, żeby zrzucić gracza z linki.
func _thrash(delta: float) -> void:
	_thrash_timer -= delta
	if _thrash_timer <= 0.0:
		_thrash_timer = randf_range(0.25, 0.5)
		var home: Vector3 = global_position
		_thrash_target = home + Vector3(randf_range(-1, 1), randf_range(0.2, 1.0), randf_range(-1, 1)).normalized() \
				* THRASH_DISTANCE
		_beep_timer = 0.0
	_steer(_thrash_target, THRASH_SPEED, acceleration * 2.0, delta)
	rotation.y += THRASH_SPIN * delta
	_beep_timer -= delta
	if _beep_timer <= 0.0:
		_beep_timer = 0.3
		Fx.play_sound_3d(Fx.DRONE_BEEP, global_position, -6.0, 0.1, 60.0)
	_set_eye_glow(0.8, COLOR_RED)


func get_aim_point() -> Vector3:
	return global_position


func _create_collision() -> void:
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.6
	shape.shape = sphere
	add_child(shape)


func _get_eye_position() -> Vector3:
	var sensor: EnemyPart = get_part(&"sensor")
	if sensor != null and not sensor.destroyed:
		return sensor.global_position
	return global_position


func _can_fire() -> bool:
	return mode == Mode.COMBAT and is_armed and _sees_player


func can_be_ridden() -> bool:
	return is_alive() and (mode == Mode.PATROL or mode == Mode.COMBAT)


func can_be_hijacked() -> bool:
	return is_alive() and is_armed and (mode == Mode.PATROL or mode == Mode.COMBAT)


func _part_kills(part: EnemyPart) -> bool:
	return part.part_name == &"sensor"


func _on_part_broken(part: EnemyPart) -> void:
	if part.part_name == &"gun":
		is_armed = false
		_stop_firing()
		if mode != Mode.CRASHING:
			_set_mode(Mode.KAMIKAZE)
	elif String(part.part_name).begins_with("rotor"):
		is_armed = false
		_stop_firing()
		if mode != Mode.CRASHING:
			_start_crash(part)
		_set_mode(Mode.CRASHING)


## Pętla brzęczenia gra tylko w zasięgu słuchu (oszczędza głosy audio).
func _update_hum() -> void:
	var dist: float = global_position.distance_to(_player.global_position)
	if not _hum.playing and dist < HUM_START_DISTANCE:
		_hum.play(randf() * 0.9)
	elif _hum.playing and dist > HUM_STOP_DISTANCE:
		_hum.stop()


func _on_died() -> void:
	_hum.stop()
	if is_instance_valid(_smoke):
		_smoke.emitting = false


func _on_respawn() -> void:
	_crash_tilt = Vector2.ZERO
	mode = Mode.PATROL
	_mode_time = 0.0
	_lost_time = 0.0


# --- tryby ------------------------------------------------------------------

func _set_mode(next: Mode) -> void:
	mode = next
	_mode_time = 0.0
	_beep_timer = 0.0


func _enter_combat() -> void:
	_set_mode(Mode.COMBAT)
	var rel: Vector3 = global_position - _target_pos()
	_orbit_angle = atan2(rel.x, rel.z)
	_orbit_dir = 1.0 if randf() < 0.5 else -1.0
	_lost_time = 0.0


func _on_calm() -> void:
	if mode == Mode.COMBAT:
		_set_mode(Mode.PATROL)


func _update_combat(delta: float) -> void:
	if mode != Mode.COMBAT:
		return
	_lost_time = 0.0 if _sees_player else _lost_time + delta
	var far_from_home: bool = global_position.distance_to(get_home()) > leash_range
	if _lost_time > lose_track_time or (far_from_home and not _sees_player):
		is_alert = false
		_stop_firing()
		_set_mode(Mode.PATROL)
		return
	_orbit_flip_timer -= delta
	if _orbit_flip_timer <= 0.0:
		_orbit_flip_timer = randf_range(3.0, 7.0)
		_orbit_dir = -_orbit_dir
	_orbit_angle += _orbit_dir * orbit_speed / orbit_radius * delta
	var offset := Vector3(sin(_orbit_angle), 0.0, cos(_orbit_angle)) * orbit_radius
	var bob: float = sin(_time * 1.3) * 1.2
	var target: Vector3 = _target_pos() + offset + Vector3.UP * (hover_height + bob)
	_steer(target, max_speed, acceleration, delta)
	_face(_target_pos(), delta, 7.0)
	_update_weapon(delta)


func _update_kamikaze(delta: float) -> void:
	var target: Vector3 = _target_pos() + Vector3(0, 1.0, 0)
	var dist: float = global_position.distance_to(target)
	var urgency: float = clampf(_mode_time / 3.0, 0.0, 1.0)
	_beep_timer -= delta
	if _beep_timer <= 0.0:
		_beep_timer = lerpf(0.35, 0.08, urgency)
		Fx.play_sound_3d(Fx.DRONE_BEEP, global_position, -2.0, 0.0, 60.0)
		_set_eye_glow(1.0, COLOR_RED)
	else:
		_set_eye_glow(0.3, COLOR_RED)
	_face(target, delta, 10.0)
	if _mode_time < dive_windup:
		# Krótkie zawahanie: dron podrywa się i trzęsie, zanim zanurkuje.
		var shake := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 2.0
		velocity = velocity.move_toward(Vector3.UP * 2.0 + shake, 30.0 * delta)
		return
	velocity = velocity.move_toward((target - global_position).normalized() * dive_speed, 28.0 * delta)
	var bumped: bool = _mode_time > dive_windup + 0.3 and get_slide_collision_count() > 0
	if dist < 2.0 or bumped or _mode_time > 7.0:
		_explode(explosion_radius, explosion_damage)


func _update_crash(delta: float) -> void:
	velocity.y -= crash_gravity * delta
	velocity.x = move_toward(velocity.x, 0.0, 2.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 2.0 * delta)
	rotation.y += (6.0 + _mode_time * 6.0) * delta
	_smoke_timer -= delta
	if _smoke_timer <= 0.0:
		_smoke_timer = 0.05
		Fx.sparks(global_position, Vector3.UP, COLOR_FIRE, 3, 2.5, 0.05, 0.35)
	var hit_something: bool = _mode_time > 0.15 and get_slide_collision_count() > 0
	if hit_something or _mode_time > 4.0:
		_explode(3.5, crash_damage)


## Punkt, nad którym dron patroluje: `patrol_home` (posiłki posterunku) albo miejsce startu.
func get_home() -> Vector3:
	return patrol_home if patrol_home.is_finite() else _spawn_transform.origin


func _patrol_target() -> Vector3:
	var home: Vector3 = get_home()
	return home + Vector3(sin(_time * 0.37) * 4.0, sin(_time * 0.9) * 0.8, cos(_time * 0.29) * 4.0)


# --- lot --------------------------------------------------------------------

func _steer(target: Vector3, speed: float, accel: float, delta: float) -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	# Minimalny prześwit nad ziemią / dachem.
	var down := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * 30.0, 1, [get_rid()])
	var ground: Dictionary = space.intersect_ray(down)
	if not ground.is_empty():
		target.y = maxf(target.y, (ground["position"] as Vector3).y + min_clearance)
	var to_target: Vector3 = target - global_position
	var dist: float = to_target.length()
	var desired := Vector3.ZERO
	if dist > 0.05:
		desired = to_target / dist * minf(speed, dist * 1.5)
	# Omijanie przeszkód: wzdłuż ściany i w górę.
	if desired.length() > 0.5:
		var look: Vector3 = desired.normalized() * 5.0
		var ahead := PhysicsRayQueryParameters3D.create(global_position, global_position + look, 1, [get_rid()])
		var hit: Dictionary = space.intersect_ray(ahead)
		if not hit.is_empty():
			var normal: Vector3 = hit["normal"] as Vector3
			desired = desired.slide(normal) + normal * speed * 0.5 + Vector3.UP * speed * 0.6
	velocity = velocity.move_toward(desired, accel * delta)


func _face(point: Vector3, delta: float, rate: float) -> void:
	var to_point: Vector3 = point - global_position
	to_point.y = 0.0
	if to_point.length_squared() < 0.01:
		return
	var target_yaw: float = atan2(-to_point.x, -to_point.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-rate * delta))


## Przechył w stronę lotu, jak u prawdziwego wielowirnikowca; przy spadaniu — w stronę urwanego wirnika
## z chybotaniem, w zawisie lekkie kołysanie.
func _update_pose(delta: float) -> void:
	if _rig == null:
		return
	var local: Vector3 = global_basis.inverse() * velocity
	var pitch: float = clampf(local.z * 0.035, -0.4, 0.4)
	var roll: float = clampf(-local.x * 0.035, -0.4, 0.4)
	var bob: float = sin(_time * HOVER_BOB_SPEED) * HOVER_BOB
	if mode == Mode.CRASHING:
		var wobble: float = CRASH_WOBBLE * minf(1.0, _mode_time * 2.0)
		pitch = _crash_tilt.y + sin(_time * 11.0) * wobble
		roll = _crash_tilt.x + cos(_time * 9.0) * wobble
		bob = 0.0
	elif mode == Mode.KAMIKAZE and _mode_time < dive_windup:
		pitch += sin(_time * 47.0) * 0.06
		roll += cos(_time * 53.0) * 0.06
	var blend: float = 1.0 - exp(-6.0 * delta)
	_rig.rotation.x = lerpf(_rig.rotation.x, pitch, blend)
	_rig.rotation.z = lerpf(_rig.rotation.z, roll, blend)
	_rig.position.y = lerpf(_rig.position.y, bob, blend)


## Spadanie: przechył w stronę urwanego wirnika i dym z jego ramienia.
func _start_crash(rotor: EnemyPart) -> void:
	var offset: Vector3 = rotor.position
	_crash_tilt = Vector2(-offset.x, offset.z) * CRASH_TILT
	if _smoke != null:
		return
	_smoke = CPUParticles3D.new()
	_smoke.amount = 28
	_smoke.lifetime = 1.6
	_smoke.local_coords = false
	_smoke.direction = Vector3.UP
	_smoke.spread = 35.0
	_smoke.gravity = Vector3(0, 1.5, 0)
	_smoke.initial_velocity_min = 0.6
	_smoke.initial_velocity_max = 1.6
	_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_smoke.emission_sphere_radius = 0.08
	_smoke.scale_amount_min = 0.6
	_smoke.scale_amount_max = 1.1
	var grow := Curve.new()
	grow.max_value = 3.0
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(1.0, 2.2))
	_smoke.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, COLOR_SMOKE)
	fade.set_color(1, Color(COLOR_SMOKE, 0.0))
	_smoke.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.5)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	# Bez tego nieaktywne cząstki (skala 0) rysują się czarną plamą przy emiterze.
	material.billboard_keep_scale = true
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _smoke_texture()
	quad.material = material
	_smoke.mesh = quad
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_smoke.position = offset * 0.6
	_rig.add_child(_smoke)


## Miękka okrągła plama (raz na grę).
static func _smoke_texture() -> Texture2D:
	if _smoke_tex != null:
		return _smoke_tex
	var n: int = 32
	var image := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y: int in n:
		for x: int in n:
			var d: float = Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length() / (n * 0.5)
			image.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - d, 0.0, 1.0) ** 1.5))
	_smoke_tex = ImageTexture.create_from_image(image)
	return _smoke_tex


func _spin_blades(delta: float) -> void:
	var target: float = BLADE_SPEED_PATROL
	match mode:
		Mode.COMBAT:
			target = BLADE_SPEED_COMBAT
		Mode.KAMIKAZE:
			target = BLADE_SPEED_KAMIKAZE
		Mode.CRASHING:
			target = BLADE_SPEED_CRASHING * (1.0 + 0.5 * sin(_time * 13.0))
	if is_ridden():
		target = BLADE_SPEED_KAMIKAZE
	if _dead:
		target = 0.0
	_blade_angle_speed = lerpf(_blade_angle_speed, target, 1.0 - exp(-BLADE_SPIN_UP * delta))
	for i: int in _blades.size():
		var blade: Node3D = _blades[i]
		if not is_instance_valid(blade):
			continue
		var rotor: EnemyPart = get_part(StringName("rotor_%d" % i))
		if rotor == null or rotor.destroyed:
			continue
		# Sąsiednie wirniki kręcą się w przeciwne strony (po przekątnej w tę samą).
		var dir: float = 1.0 if i == 0 or i == 3 else -1.0
		blade.rotate_y(dir * _blade_angle_speed * delta)


func _explode(radius: float, damage: float) -> void:
	var center: Vector3 = global_position
	Fx.sparks(center, Vector3.UP, COLOR_RED, 40, 14.0, 0.08, 0.6)
	Fx.flash_light(center, Color(1.0, 0.45, 0.2), 14.0, radius * 4.0, 0.35)
	var player_center: Vector3 = _player.global_position + Vector3(0, 1.0, 0)
	var dist: float = center.distance_to(player_center)
	if dist < radius:
		_player.take_damage(damage * (1.0 - 0.5 * dist / radius), center)
		_player.add_trauma(0.6)
	PsiDecoy.damage_near(get_tree(), center, radius, damage)
	_die(Vector3.ZERO)


# --- ciało ------------------------------------------------------------------

## Model z Blendera (`tools/blender/build_drone.py`): węzeł na część, łopaty jako dzieci wirników.
func _build_body() -> void:
	_blades.clear()
	_blade_angle_speed = 0.0
	_smoke = null
	var dark: StandardMaterial3D = _material(COLOR_GRAPHITE)
	var model: Node3D = _load_model(MODEL_PATH)

	var core: EnemyPart = _add_part(&"core", Vector3.ZERO, Vector3(0.7, 0.3, 0.7), 1.0, false, -1.0)
	_attach_model_node(model, "core", core, dark)

	var sensor: EnemyPart = _add_part(&"sensor", Vector3(0, -0.02, -0.37), Vector3(0.26, 0.2, 0.16), 2.0, true,
			sensor_health)
	_attach_model_node(model, "sensor", sensor, dark)

	var gun: EnemyPart = _add_part(&"gun", Vector3(0, -0.24, -0.08), Vector3(0.18, 0.18, 0.56), 0.8, false,
			gun_health)
	# Wylot jest dzieckiem węzła działka: odczytać go, zanim węzeł opuści model.
	var muzzle_point: Vector3 = _model_point(model, "muzzle")
	_attach_model_node(model, "gun", gun, dark)
	_muzzle = Node3D.new()
	_muzzle.position = muzzle_point - gun.position
	gun.visual.add_child(_muzzle)

	for i: int in ROTOR_OFFSETS.size():
		var rotor: EnemyPart = _add_part(StringName("rotor_%d" % i), ROTOR_OFFSETS[i], Vector3(0.52, 0.14, 0.52),
				0.7, false, rotor_health)
		var node: Node3D = _attach_model_node(model, "rotor_%d" % i, rotor, dark)
		var blade: Node3D = node.find_child("rotor_%d_blades" % i, true, false) as Node3D if node != null else null
		if blade == null:
			blade = Node3D.new()
			rotor.visual.add_child(blade)
		_blades.append(blade)
	model.free()
