extends Node3D
## Zrzuty katany w dłoniach (model z Blendera + `FppArms`) w prostej scenie: gotowość, klatki trzech cięć
## kombinacji, blok, ładowanie i wypuszczenie ciosu, cięcie w locie, kontra, abordaż, rzut, lot i złapanie.
## Każda klatka z kamery gracza (`<nazwa>.png`) i z boku (`<nazwa>_side.png`, gra stoi wtedy na pauzie). Użycie:
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 60 \
##     res://tools/capture/katana.tscn -- --out=/katalog [--quick] [--no-side]
## (--quick = tylko gotowość, cięcia i blok; --no-side = bez widoku z boku)

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")

var _out_dir: String = "user://"
var _player: Player
var _katana: MeleeWeapon
var _side_cam: Camera3D
var _no_side: bool = false


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var quick: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
		elif arg == "--quick":
			quick = true
		elif arg == "--no-side":
			_no_side = true
	Inventory.autosave = false
	Inventory.reset()
	for id: StringName in [&"melee_charged", &"melee_throw", &"melee_riposte"]:
		Inventory.skills[String(id)] = 1
	Inventory.skills_changed.emit()
	_build_stage()
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	await _frames(5)
	_player.switch_weapon(1)
	_player.set_view_angles(0.0, 0.0)
	_katana = _player.katana
	_side_cam = Camera3D.new()
	_side_cam.fov = 50.0
	_side_cam.near = 0.02
	add_child(_side_cam)
	await _frames(50)
	await _shot("idle")
	# Trzy cięcia kombinacji: klatka co fizyczny tick, aż cięcie się skończy.
	for i: int in 3:
		while _katana._cooldown > 0.0:
			await _physics(1)
		await _click()
		var f: int = 0
		while _katana.is_swinging() and f < 16:
			await _shot("slash%d_%02d" % [i, f])
			f += 1
	await _physics(40)
	Input.action_press(&"aim")
	await _physics(30)
	await _shot("block")
	Input.action_release(&"aim")
	await _physics(30)
	if quick:
		get_tree().quit()
		return
	# Ładowany cios: kliknięcie, trzymanie (ładowanie) i puszczenie.
	await _click()
	await _physics(25)
	Input.action_press(&"fire")
	await _physics(30)
	await _shot("charge")
	await _physics(40)
	await _shot("charge_full")
	Input.action_release(&"fire")
	for f: int in 10:
		await _shot("charge_release_%02d" % f)
	await _physics(40)
	# Kontra (jak po paradzie: cięcie od razu w chwili trafienia).
	_katana._riposte_left = 1.0
	await _click()
	for f: int in 8:
		await _shot("riposte_%02d" % f)
	await _physics(40)
	# Cięcie w locie: gracz w powietrzu, szybki lot.
	_player.global_position = Vector3(0.0, 6.0, 0.0)
	_player.velocity = Vector3(0.0, 0.0, -16.0)
	await _physics(1)
	await _click()
	var tick: int = 0
	while _katana.is_air_slashing() and tick < 24:
		await _shot("air_%02d" % tick)
		tick += 1
	_player.global_position = Vector3.ZERO
	_player.velocity = Vector3.ZERO
	await _physics(60)
	# Abordaż: lot do wroga (poza uniesiona), cięcie po dolocie.
	var guard := GUARD_SCENE.instantiate() as GuardEnemy
	guard.position = Vector3(0.0, 0.0, -9.0)
	add_child(guard)
	await _physics(3)
	guard.set_physics_process(false)
	_player.apply_lunge(Vector3(0.0, 0.0, -12.0), 0.5, 0.5)
	_katana.board_strike(guard, 1.0, 12.0)
	await _physics(12)
	await _shot("board")
	while _katana.is_boarding():
		await _physics(1)
	for f: int in 8:
		await _shot("board_strike_%02d" % f)
	guard.queue_free()
	_player.global_position = Vector3.ZERO
	_player.velocity = Vector3.ZERO
	await _physics(60)
	# Rzut, lot, powrót i złapanie.
	Input.action_press(&"reload")
	await _physics(2)
	Input.action_release(&"reload")
	for f: int in 6:
		await _shot("throw_%02d" % f)
		await _physics(1)
	await _physics(10)
	await _shot("thrown")
	while _katana.is_thrown() and not _katana.get_thrown_blade().is_returning():
		await _physics(1)
	await _physics(8)
	await _shot("returning")
	while _katana.is_thrown():
		await _physics(1)
	for f: int in 10:
		await _shot("catch_%02d" % f)
		await _physics(1)
	await _physics(40)
	await _shot("idle_after")
	get_tree().quit()


## Kliknięcie: wciśnięcie trwa jeden tick fizyki broni (sygnał `physics_frame` jest przed tickiem węzłów).
func _click() -> void:
	Input.action_press(&"fire")
	await _physics(2)
	Input.action_release(&"fire")


## Zrzut z kamery gracza (gra idzie dalej o klatkę), potem z boku na pauzie.
func _shot(shot_name: String) -> void:
	_player.camera.current = true
	await _save(shot_name)
	if _no_side:
		return
	get_tree().paused = true
	var space: Node3D = _katana.get_arms().get_parent_node_3d()
	_side_cam.global_position = space.global_transform * Vector3(1.25, 0.05, -0.15)
	_side_cam.look_at(space.global_transform * Vector3(0.0, -0.2, -0.42), _player.camera.global_basis.y)
	_side_cam.current = true
	await _save(shot_name + "_side")
	_player.camera.current = true
	get_tree().paused = false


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
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 1.3
	add_child(sun)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	shape.shape = box
	floor_body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	mesh.mesh = bm
	floor_body.add_child(mesh)
	floor_body.position = Vector3(0, -0.5, 0)
	add_child(floor_body)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _physics(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _save(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out_dir + "/" + shot_name + ".png")
	print("saved ", shot_name)
