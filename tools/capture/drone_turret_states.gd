extends Node3D
## Zrzuty stanów drona i wieżyczki (bez gracza): widoki modelu, a potem stany animacji ustawiane wprost
## przez wewnętrzne metody wroga (kamikaze, spadanie z dymem, wychylenie lufy, laser, odrzut, elita, przejęcie).
## Użycie:
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --resolution 1280x720 \
##     --fixed-fps 60 res://tools/capture/drone_turret_states.tscn -- --enemy=drone|turret --out=/katalog

const DRONE_SCENE: String = "res://scenes/enemies/drone.tscn"
const TURRET_SCENE: String = "res://scenes/enemies/turret.tscn"
const DRONE_HEIGHT: float = 1.6
const STEP: float = 1.0 / 60.0

var _out_dir: String = "user://"
var _camera: Camera3D


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var kind: String = "drone"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
		elif arg.begins_with("--enemy="):
			kind = arg.substr(8)
	Inventory.autosave = false
	Inventory.reset()
	_build_stage()
	if kind == "drone":
		await _drone()
	else:
		await _turret()
	get_tree().quit()


# --- dron ---------------------------------------------------------------------

func _drone() -> void:
	var drone: Enemy = _spawn(DRONE_SCENE, Vector3(0, DRONE_HEIGHT, 0))
	await _frames(20)
	var center := Vector3(0, DRONE_HEIGHT, 0)
	for view: Array in [["front", 0.0, 0.1, 2.6], ["side", 90.0, 0.1, 2.6], ["three_quarter", 35.0, 1.0, 2.6],
			["top", 180.0, 2.6, 0.4], ["bottom", 20.0, -1.4, 1.8], ["rear", 150.0, 0.6, 2.4]]:
		_orbit(center, view[1] as float, view[2] as float, view[3] as float)
		await _frames(2)
		await _shot("drone_view_" + (view[0] as String))
	# Kamikaze: działko odstrzelone, oko na czerwono, drżenie przed nurkowaniem.
	_orbit(center, 30.0, 0.6, 2.4)
	_break(drone, &"gun")
	drone.set("_mode_time", 0.0)
	for i: int in 20:
		_drone_tick(drone)
		await _frames(1)
	drone.call("_set_eye_glow", 0.3, DroneEnemy.COLOR_RED)
	await _frames(1)
	await _shot("drone_state_kamikaze")
	drone.queue_free()
	# Spadanie: urwany wirnik, przechył, chybotanie, dym.
	var faller: Enemy = _spawn(DRONE_SCENE, Vector3(0, DRONE_HEIGHT, 0))
	await _frames(5)
	_break(faller, &"rotor_1")
	for i: int in 50:
		_drone_tick(faller)
		await _frames(1)
	_orbit(center, 25.0, 0.5, 2.6)
	await _frames(1)
	await _shot("drone_state_crashing")
	faller.queue_free()
	# Sensor zniszczony (bez zabijania: tylko odpięcie części), elita, przejęcie.
	var elite: Enemy = (load(DRONE_SCENE) as PackedScene).instantiate() as Enemy
	elite.make_elite(2.0, 1.5)
	elite.position = center
	add_child(elite)
	await _frames(10)
	_orbit(center, 35.0, 0.8, 2.6)
	await _shot("drone_state_elite")
	elite.queue_free()
	var psi: Enemy = _spawn(DRONE_SCENE, center)
	await _frames(5)
	psi.set("_eye_color", Enemy.COLOR_HIJACK)
	psi.call("_set_eye_glow", 0.2)
	await _frames(2)
	await _shot("drone_state_hijack")
	psi.queue_free()


func _drone_tick(drone: Enemy) -> void:
	drone.set("_time", (drone.get("_time") as float) + STEP)
	drone.set("_mode_time", (drone.get("_mode_time") as float) + STEP)
	drone.call("_update_pose", STEP)


# --- wieżyczka ----------------------------------------------------------------

func _turret() -> void:
	var turret: Enemy = _spawn(TURRET_SCENE, Vector3.ZERO)
	await _frames(20)
	var center := Vector3(0, 0.8, 0)
	for view: Array in [["front", 0.0, 0.2, 3.6], ["side", 90.0, 0.2, 3.6], ["back", 180.0, 0.3, 3.6],
			["three_quarter", 35.0, 1.2, 3.6], ["top", 200.0, 3.6, 0.5], ["rear_quarter", 140.0, 1.0, 3.4]]:
		_orbit(center, view[1] as float, view[2] as float, view[3] as float)
		await _frames(2)
		await _shot("turret_view_" + (view[0] as String))
	# Wychylenie lufy w górę i w dół (zakres z konceptu E9b: +40 / −20°) i obrót głowicy.
	_orbit(center, 80.0, 0.4, 3.6)
	for pitch: float in [40.0, -20.0]:
		for i: int in 120:
			turret.call("_turn_to", deg_to_rad(15.0), deg_to_rad(pitch), STEP)
			await _frames(1)
		await _shot("turret_pitch_%d" % int(pitch))
	# Laser podczas ostrzeżenia + odrzut luf.
	for i: int in 120:
		turret.call("_turn_to", deg_to_rad(-35.0), deg_to_rad(5.0), STEP)
		await _frames(1)
	turret.set("_telegraph_left", (turret.get("telegraph_time") as float) * 0.3)
	turret.call("_update_laser")
	turret.call("_set_eye_glow", 0.8)
	_orbit(center, 60.0, 0.8, 3.2)
	await _frames(2)
	await _shot("turret_state_laser")
	turret.set("_telegraph_left", 0.0)
	turret.call("_update_laser")
	turret.call("_kick_barrel")
	await _frames(2)
	_orbit(center, 80.0, 0.3, 3.0)
	await _shot("turret_state_recoil")
	# Uszkodzenia: tarcza, potem lufa.
	_orbit(center, 30.0, 0.8, 3.4)
	_break(turret, &"shield")
	await _frames(20)
	await _shot("turret_state_shield_off")
	_break(turret, &"barrel")
	await _frames(20)
	await _shot("turret_state_barrel_off")
	turret.queue_free()
	var elite: Enemy = (load(TURRET_SCENE) as PackedScene).instantiate() as Enemy
	elite.make_elite(2.0, 1.5)
	add_child(elite)
	await _frames(10)
	_orbit(center, 35.0, 1.0, 3.4)
	await _shot("turret_state_elite")
	elite.queue_free()
	var psi: Enemy = _spawn(TURRET_SCENE, Vector3.ZERO)
	await _frames(5)
	psi.set("_eye_color", Enemy.COLOR_HIJACK)
	psi.call("_set_eye_glow", 0.2)
	await _frames(2)
	await _shot("turret_state_hijack")


# --- wspólne -------------------------------------------------------------------

func _spawn(path: String, pos: Vector3) -> Enemy:
	var enemy := (load(path) as PackedScene).instantiate() as Enemy
	enemy.respawn_time = 0.0
	enemy.position = pos
	add_child(enemy)
	return enemy


func _break(enemy: Enemy, part_name: StringName) -> void:
	var part: EnemyPart = enemy.get_part(part_name)
	var hit := HitResult.new()
	hit.position = part.global_position
	hit.part_destroyed = true
	part.destroyed = false
	enemy.on_part_hit(part, hit, Vector3.UP, Vector3.ZERO)


## Kamera na orbicie: kąt wokół celu (0 = przód, -Z), wysokość nad celem, odległość w poziomie.
func _orbit(center: Vector3, angle_deg: float, height: float, dist: float) -> void:
	var a: float = deg_to_rad(angle_deg)
	_camera.global_position = center + Vector3(sin(a), 0.0, -cos(a)) * dist + Vector3.UP * height
	var up: Vector3 = Vector3.UP if dist > 0.6 else Vector3.FORWARD
	_camera.look_at(center, up)


func _build_stage() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.42, 0.45, 0.5)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.58, 0.63)
	e.ambient_light_energy = 0.8
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	shape.shape = box
	floor_body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	mesh.mesh = bm
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.3, 0.31, 0.33)
	mesh.material_override = floor_mat
	floor_body.add_child(mesh)
	floor_body.position = Vector3(0, -0.5, 0)
	add_child(floor_body)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	add_child(_camera)
	_camera.make_current()


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out_dir + "/" + shot_name + ".png")
	print("saved ", shot_name)
