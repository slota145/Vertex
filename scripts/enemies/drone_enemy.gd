class_name DroneEnemy
extends Enemy
## Latający dron bojowy: krąży nad graczem i strzela z góry krótkimi seriami.
## Części: kadłub, sensor (krytyk — zniszczenie zabija), działko pod spodem
## (zniszczenie = dron przechodzi w atak kamikaze) i cztery wirniki
## (odstrzelenie dowolnego = dron spada i wybucha przy uderzeniu).

enum Mode { PATROL, COMBAT, KAMIKAZE, CRASHING }

const COLOR_RED := Color(1.0, 0.25, 0.15)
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
			_steer(_patrol_target(), 3.0, acceleration * 0.5, delta)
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


func _on_respawn() -> void:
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
	var far_from_home: bool = global_position.distance_to(_spawn_transform.origin) > leash_range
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


func _patrol_target() -> Vector3:
	var home: Vector3 = _spawn_transform.origin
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


## Przechył w stronę lotu, jak u prawdziwego wielowirnikowca.
func _update_pose(delta: float) -> void:
	if _rig == null:
		return
	var local: Vector3 = global_basis.inverse() * velocity
	var pitch: float = clampf(local.z * 0.035, -0.4, 0.4)
	var roll: float = clampf(-local.x * 0.035, -0.4, 0.4)
	var blend: float = 1.0 - exp(-6.0 * delta)
	_rig.rotation.x = lerpf(_rig.rotation.x, pitch, blend)
	_rig.rotation.z = lerpf(_rig.rotation.z, roll, blend)


func _spin_blades(delta: float) -> void:
	for i: int in _blades.size():
		var blade: Node3D = _blades[i]
		if not is_instance_valid(blade):
			continue
		var rotor: EnemyPart = get_part(StringName("rotor_%d" % i))
		if rotor == null or rotor.destroyed:
			continue
		blade.rotate_y((40.0 if i % 2 == 0 else -40.0) * delta)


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

func _build_body() -> void:
	_blades.clear()
	var dark: StandardMaterial3D = _material(COLOR_DARK)

	var core: EnemyPart = _add_part(&"core", Vector3.ZERO, Vector3(0.7, 0.3, 0.7), 1.0, false, -1.0)
	_add_mesh(core, Vector3(0.62, 0.24, 0.62), Vector3.ZERO, core.flash_material)
	_add_mesh(core, Vector3(0.4, 0.1, 0.4), Vector3(0, 0.16, 0), dark)
	_add_mesh(core, Vector3(0.3, 0.02, 0.02), Vector3(0, 0.0, 0.32), _eye_material)
	# Świecący pas od spodu: dron widać z ulicy na tle nieba.
	_add_mesh(core, Vector3(0.5, 0.02, 0.08), Vector3(0, -0.125, 0.12), _eye_material)
	for offset: Vector3 in ROTOR_OFFSETS:
		# Ramię od kadłuba do silnika.
		var arm: MeshInstance3D = _add_mesh(core, Vector3(0.08, 0.05, 0.62), offset * 0.5, dark)
		arm.rotation.y = atan2(offset.x, offset.z)

	var sensor: EnemyPart = _add_part(&"sensor", Vector3(0, -0.02, -0.37), Vector3(0.26, 0.2, 0.16), 2.0, true,
			sensor_health)
	_add_mesh(sensor, Vector3(0.24, 0.18, 0.12), Vector3.ZERO, sensor.flash_material)
	_add_mesh(sensor, Vector3(0.16, 0.08, 0.02), Vector3(0, 0.0, -0.065), _eye_material)

	var gun: EnemyPart = _add_part(&"gun", Vector3(0, -0.24, -0.08), Vector3(0.18, 0.18, 0.56), 0.8, false,
			gun_health)
	_add_mesh(gun, Vector3(0.16, 0.12, 0.2), Vector3(0, 0.02, 0.1), gun.flash_material)
	_add_mesh(gun, Vector3(0.07, 0.07, 0.4), Vector3(0, -0.02, -0.12), dark)
	_add_mesh(gun, Vector3(0.08, 0.02, 0.12), Vector3(0, 0.05, -0.1), _eye_material)
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0, -0.02, -0.34)
	gun.visual.add_child(_muzzle)

	var disc_material := StandardMaterial3D.new()
	disc_material.albedo_color = Color(0.7, 0.75, 0.8, 0.22)
	disc_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i: int in ROTOR_OFFSETS.size():
		var rotor: EnemyPart = _add_part(StringName("rotor_%d" % i), ROTOR_OFFSETS[i], Vector3(0.52, 0.14, 0.52),
				0.7, false, rotor_health)
		_add_mesh(rotor, Vector3(0.12, 0.1, 0.12), Vector3.ZERO, rotor.flash_material)
		var blade := Node3D.new()
		blade.position.y = 0.06
		rotor.visual.add_child(blade)
		for k: int in 2:
			var bar := MeshInstance3D.new()
			var bar_mesh := BoxMesh.new()
			bar_mesh.size = Vector3(0.5, 0.012, 0.05)
			bar.mesh = bar_mesh
			bar.material_override = dark
			bar.rotation.y = k * PI * 0.5
			blade.add_child(bar)
		var disc := MeshInstance3D.new()
		var disc_mesh := CylinderMesh.new()
		disc_mesh.top_radius = 0.26
		disc_mesh.bottom_radius = 0.26
		disc_mesh.height = 0.005
		disc_mesh.radial_segments = 20
		disc_mesh.rings = 1
		disc.mesh = disc_mesh
		disc.material_override = disc_material
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc.position.y = 0.06
		rotor.visual.add_child(disc)
		_blades.append(blade)
