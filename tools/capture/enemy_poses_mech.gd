extends Node3D
## Zrzuty póz i stanów ciężkiego mecha, nadajnika i rdzenia danych (z graczem, żeby działała AI i animacja):
## chód, obrót w miejscu, celowanie, ładowanie i salwa rakiet, tupnięcie, klęk bez nogi, ślepota,
## odsłonięty rdzeń, elita; nadajnik: nadawanie, bez talerza, złamany maszt; rdzeń danych.
## Użycie:
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --resolution 1280x720 \
##     --fixed-fps 60 res://tools/capture/enemy_poses_mech.tscn -- --out=/katalog [--enemy=mech|transmitter]

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const MECH_SCENE: PackedScene = preload("res://scenes/enemies/mech.tscn")

var _out_dir: String = "user://"
var _camera: Camera3D
var _player: Player
var _player_spot: Vector3 = Vector3(0, 0, 0)


func _ready() -> void:
	_run.call_deferred()


func _physics_process(_delta: float) -> void:
	if _player != null:
		_player.global_position = _player_spot
		_player.velocity = Vector3.ZERO
		_player.health.reset()


func _run() -> void:
	var kind: String = "mech"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
		elif arg.begins_with("--enemy="):
			kind = arg.substr(8)
	Inventory.autosave = false
	Inventory.reset()
	_build_stage()
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	_player.health.max_health = 1000000.0
	_player_spot = Vector3(0, 0, 60)
	await _frames(5)
	_camera.make_current()
	if kind == "transmitter":
		await _transmitter()
	else:
		await _mech()
	get_tree().quit()


func _mech() -> void:
	var network := PatrolNetwork.new(get_viewport().world_3d.direct_space_state)
	var arena := AABB(Vector3(-20, 0, -20), Vector3(40, 0, 40))
	network.add_roof(arena)
	var mech: MechEnemy = _spawn_mech(Vector3.ZERO, network, arena)
	mech.set("_rocket_timer", 100.0)
	await _frames(20)
	_view(mech, -30.0, 2.4, 10.1, 2.4)
	await _shot("mech_idle")
	_view(mech, 150.0, 2.7, 10.1, 2.4)
	await _shot("mech_idle_back")
	# Chód: patrol do punktu na wschód (widok z boku).
	mech.set("_wait", 0.0)
	mech.set("_mover", PathFollower.new())
	var goal: int = network.nearest(Vector3(14, 0, 0))
	mech.call("_path_to", goal)
	for i: int in 50:
		await _frames(1)
		_view(mech, 90.0, 1.9, 10.8, 2.4)
	for k: int in 4:
		await _frames(9)
		_view(mech, 90.0, 1.9, 10.8, 2.4)
		await _shot("mech_walk_%d" % k)
	await _frames(240)
	# Obrót w miejscu: gracz z boku, nogi stoją, korpus się kręci.
	(mech.get("_mover") as PathFollower).clear()
	mech.rotation.y = 0.0
	_player_spot = mech.global_position + Vector3(18, 0, 4)
	mech.alert()
	await _frames(25)
	_view(mech, -20.0, 2.2, 10.8, 2.4)
	await _shot("mech_twist")
	await _frames(150)
	# Walka: celowanie i seria.
	_player_spot = mech.global_position - mech.global_basis.z * 16.0
	mech.set("_fire_cooldown", 0.0)
	for i: int in 240:
		await _frames(1)
		if (mech.get("_burst_left") as int) > 3:
			break
	_view(mech, 40.0, 2.2, 10.8, 2.4)
	await _shot("mech_firing")
	# Rakiety: ładowanie (pokrywa otwarta, wyrzutnia uniesiona) i salwa.
	mech.set("_rocket_timer", 0.0)
	mech.set("_fire_cooldown", 100.0)
	for i: int in 120:
		await _frames(1)
		if mech.is_charging_rockets() and (mech.get("_rocket_charge") as float) < 0.6:
			break
	_view(mech, 140.0, 2.6, 10.8, 2.4)
	await _shot("mech_rocket_charge")
	for i: int in 60:
		await _frames(1)
		if not mech.is_charging_rockets():
			break
	await _frames(4)
	_view(mech, 60.0, 2.4, 12.2, 2.4)
	await _shot("mech_salvo")
	mech.set("_rocket_timer", 100.0)
	await _frames(90)
	# Tupnięcie: przysiad z uniesioną stopą, potem fala.
	_player_spot = mech.global_position - mech.global_basis.z * 2.5
	for i: int in 120:
		await _frames(1)
		if mech.state == MechEnemy.State.STOMP and (mech.get("_state_time") as float) > mech.stomp_windup * 0.85:
			break
	_view(mech, 75.0, 1.9, 10.8, 2.4)
	await _shot("mech_stomp_windup")
	for i: int in 30:
		await _frames(1)
		if mech.state != MechEnemy.State.STOMP:
			break
	await _frames(5)
	_view(mech, 40.0, 3.2, 13.5, 2.4)
	await _shot("mech_stomp_impact")
	_player_spot = mech.global_position - mech.global_basis.z * 16.0
	await _frames(60)
	# Odsłonięty rdzeń (bez płyt) i ślepota (bez sensora).
	for part_name: StringName in MechEnemy.PLATE_NAMES:
		_break(mech, part_name)
	_break(mech, &"sensor")
	await _frames(40)
	_view(mech, 25.0, 2.2, 9.5, 2.4)
	await _shot("mech_core_exposed_blind")
	# Bez wyrzutni i działka, potem bez nogi: klęk.
	_break(mech, &"pod")
	_break(mech, &"arm_r")
	await _frames(30)
	_view(mech, -35.0, 2.2, 10.8, 2.4)
	await _shot("mech_no_pod_arm")
	_break(mech, &"leg_l")
	await _frames(80)
	_view(mech, 50.0, 1.9, 10.8, 2.4)
	await _shot("mech_kneel")
	mech.queue_free()
	await _frames(5)
	# Elita.
	var elite: MechEnemy = MECH_SCENE.instantiate() as MechEnemy
	elite.make_elite(2.0, 1.5)
	elite.position = Vector3.ZERO
	add_child(elite)
	elite.set_network(network, arena)
	elite.set("_rocket_timer", 100.0)
	await _frames(30)
	_view(elite, 35.0, 2.2, 12.2, 2.4)
	await _shot("mech_elite")
	elite.queue_free()


func _transmitter() -> void:
	var transmitter := TransmitterEnemy.new()
	transmitter.max_health = 2000.0
	add_child(transmitter)
	await _frames(40)
	_view(transmitter, 30.0, 2.6, 9.0, 2.6)
	await _shot("transmitter_idle")
	await _frames(40)
	_view(transmitter, 30.0, 4.0, 14.0, 6.0)
	await _shot("transmitter_beam")
	_break(transmitter, &"dish")
	await _frames(40)
	_view(transmitter, 30.0, 2.6, 9.0, 2.2)
	await _shot("transmitter_no_dish")
	transmitter.queue_free()
	transmitter = TransmitterEnemy.new()
	transmitter.max_health = 2000.0
	add_child(transmitter)
	await _frames(10)
	_break(transmitter, &"mast")
	await _frames(150)
	_view(transmitter, 60.0, 2.0, 7.0, 1.6)
	await _shot("transmitter_mast_broken")
	transmitter.queue_free()
	var core := DataCore.new()
	core.position = Vector3(3, 0, 0)
	add_child(core)
	await _frames(20)
	_view(core, 30.0, 1.6, 2.2, 1.0)
	await _shot("data_core")


func _spawn_mech(pos: Vector3, network: PatrolNetwork, arena: AABB) -> MechEnemy:
	var mech := MECH_SCENE.instantiate() as MechEnemy
	mech.position = pos + Vector3.UP * 0.05
	mech.respawn_time = 0.0
	mech.max_health = 100000.0
	add_child(mech)
	mech.set_network(network, arena)
	return mech


## Odstrzelenie części prawdziwą ścieżką trafienia (pancerz części na zero).
func _break(enemy: Enemy, part_name: StringName) -> void:
	var part: EnemyPart = enemy.get_part(part_name)
	if part == null or part.destroyed:
		return
	part.apply_hit(part.part_health / maxf(part.damage_mult, 0.01) + 1.0, part.global_position, Vector3.UP,
			Vector3.FORWARD, 1.0)


## Kamera wokół wroga: kąt od przodu (stopnie), wysokość, odległość, wysokość punktu, w który patrzy.
func _view(target: Node3D, angle_deg: float, height: float, dist: float, look_height: float = 1.8) -> void:
	var forward: Vector3 = -target.global_basis.z
	var dir: Vector3 = forward.rotated(Vector3.UP, deg_to_rad(angle_deg))
	var center: Vector3 = target.global_position + Vector3.UP * look_height
	_camera.global_position = target.global_position + dir * dist + Vector3.UP * height
	_camera.look_at(center)


func _build_stage() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.42, 0.45, 0.5)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.58, 0.63)
	e.ambient_light_energy = 0.8
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -150, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	shape.shape = box
	floor_body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	mesh.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.38, 0.41)
	mesh.material_override = mat
	floor_body.add_child(mesh)
	floor_body.position = Vector3(0, -0.5, 0)
	add_child(floor_body)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	add_child(_camera)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out_dir + "/" + shot_name + ".png")
	print("saved ", shot_name)
