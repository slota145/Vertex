extends Node3D
## Zrzuty broni długich w dłoni (DM-5 / SR-9 / BR-4) przez `ViewmodelPreview`, bez gracza i rozgrywki: biodro,
## celowanie przez lunetę albo kolimator BR-4 (cele 40 i 120 m), klatki strzału (SR-9: wszystkie 4 kroki zamka), zaczep zamka / łuska w komorze,
## klatki przeładowania taktycznego i z pustego (widok oka i z lewej), widoki z boku i zbliżenia chwytów. Użycie:
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 60 \
##     res://tools/capture/long_guns.tscn -- --gun=dm5|sr9|br4 --out=/katalog [--quick | --reload]
## (`--quick` = tylko biodro i celowanie, `--reload` = tylko klatki przeładowań)

const RELOAD_FRAMES: Array[float] = [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]
const CAMERA_FOV: float = 75.0
const STEP_NAMES: Array[String] = ["closed", "up", "back", "forward", "down"]

var _out_dir: String = "user://"
var _prefix: String = "dm5"
var _camera: Camera3D
var _side_cam: Camera3D
var _preview: ViewmodelPreview


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var gun: ViewmodelPreview.Gun = ViewmodelPreview.Gun.DM5
	var quick: bool = false
	var reload_only: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
		elif arg == "--gun=sr9":
			gun = ViewmodelPreview.Gun.SR9
			_prefix = "sr9"
		elif arg == "--gun=br4":
			gun = ViewmodelPreview.Gun.BR4
			_prefix = "br4"
		elif arg == "--quick":
			quick = true
		elif arg == "--reload":
			reload_only = true
	Inventory.autosave = false
	Inventory.reset()
	_build_stage()
	_camera = Camera3D.new()
	_camera.fov = CAMERA_FOV
	_camera.near = 0.05
	_camera.position = Vector3(0.0, 1.6, 0.0)
	add_child(_camera)
	_camera.current = true
	_side_cam = Camera3D.new()
	_side_cam.near = 0.02
	add_child(_side_cam)
	_preview = ViewmodelPreview.new()
	_preview.gun = gun
	_camera.add_child(_preview)
	await _frames(30)
	if reload_only:
		await _reload_shots()
		get_tree().quit()
		return
	await _shot("hip")
	_preview.set_aiming(true)
	await _frames(40)
	await _shot("ads")
	if gun == ViewmodelPreview.Gun.BR4:
		# Środek ekranu (kropka kolimatora) z bliska.
		var full: Image = get_viewport().get_texture().get_image()
		var size: Vector2i = full.get_size()
		full.get_region(Rect2i(size.x / 2 - 160, size.y / 2 - 90, 320, 180)).save_png(
				_out_dir + "/" + _prefix + "_ads_center.png")
	_preview.set_aiming(false)
	await _frames(40)
	if quick:
		get_tree().quit()
		return
	await _fire_shots()
	await _reload_shots()
	await _side_shots()
	get_tree().quit()


func _fire_shots() -> void:
	var vm: LongGunViewmodel = _preview.get_viewmodel()
	_preview.fire()
	if vm is SniperViewmodel:
		var sniper := vm as SniperViewmodel
		var i: int = 0
		while sniper.is_busy() or i == 0:
			await _shot("fire_%02d_%s" % [i, STEP_NAMES[sniper.get_bolt_step()]])
			await _frames(3)
			i += 1
		await _frames(10)
		# Ostatni nabój: łuska zostaje w komorze, zamek czeka na przeładowanie.
		_preview.set_rounds(1)
		_preview.fire()
		await _frames(50)
		await _shot("last_round")
		_look_at_model(Vector3(0.45, 0.12, 0.05), Vector3(0, 0.0, 0.02), 30.0)
		await _shot("last_round_port")
	else:
		for i: int in 8:
			await _shot("fire_%02d" % i)
			await _frames(1)
		await _frames(20)
		_preview.set_rounds(1)
		_preview.fire()
		await _frames(30)
		await _shot("bolt_lock")
		_look_at_model(Vector3(0.4, 0.1, 0.0), Vector3(0, 0.03, 0.0), 30.0)
		await _shot("bolt_lock_port")
		print("bolt locked: ", (vm as DmrViewmodel).bolt_locked)
	_camera.current = true


func _reload_shots() -> void:
	var vm: LongGunViewmodel = _preview.get_viewmodel()
	for kind: String in ["tac", "empty"]:
		for view: String in ["fpp", "side"]:
			_camera.current = true
			_preview.set_rounds(0 if kind == "empty" else 3)
			# Naboje zwalniają zaczep zamka po poprzednich klatkach (inaczej „taktyczne” byłoby z pustego).
			await _frames(2)
			if kind == "empty" and vm is DmrViewmodel:
				_preview.set_rounds(1)
				_preview.fire()
				await _frames(30)
			elif kind == "empty" and vm is SniperViewmodel:
				_preview.set_rounds(1)
				_preview.fire()
				await _frames(60)
			_preview.start_reload()
			for p: float in RELOAD_FRAMES:
				while _preview.is_reloading and _preview.reload_progress < p:
					await get_tree().process_frame
				if view == "side":
					var space: Node3D = _preview.get_view_space()
					_side_cam.fov = 40.0
					_side_cam.global_position = space.global_transform * Vector3(-1.0, -0.05, -0.3)
					_side_cam.look_at(space.global_transform * Vector3(0.05, -0.2, -0.32), Vector3.UP)
					_side_cam.current = true
				await _shot("%s_%s_%02d" % [kind, view, roundi(p * 100.0)])
			while _preview.is_reloading:
				await get_tree().process_frame
			await _frames(30)
	_camera.current = true
	print("dropped magazines: ", get_tree().get_nodes_in_group(&"dropped_magazine").size())


func _side_shots() -> void:
	# Bez osobnego FOV broni, żeby przestrzeń modelu nie była rozciągnięta.
	_preview.viewmodel_fov = CAMERA_FOV
	_preview.ads_viewmodel_fov = 0.0
	await _frames(5)
	var views: Array = [["right", Vector3(0.85, 0.05, 0.0), Vector3(0, -0.05, -0.15), 35.0],
			["left", Vector3(-0.85, 0.0, -0.15), Vector3(0, -0.05, -0.15), 35.0],
			["grip_r", Vector3(0.32, -0.08, 0.14), Vector3(0, -0.09, 0.07), 35.0],
			["grip_r_back", Vector3(0.1, 0.05, 0.42), Vector3(0, -0.09, 0.07), 35.0],
			["guard_l", Vector3(-0.3, -0.1, -0.24), Vector3(0, -0.04, -0.3), 35.0],
			["guard_l_below", Vector3(0.05, -0.35, -0.3), Vector3(0, -0.04, -0.3), 35.0]]
	for view: Array in views:
		_look_at_model(view[1] as Vector3, view[2] as Vector3, view[3] as float)
		await _frames(2)
		await _shot("side_" + (view[0] as String))
	var vm: LongGunViewmodel = _preview.get_viewmodel()
	# Chwyt kulki zamka (SR-9) i rączki napinającej (DM-5): klatka w połowie ruchu.
	_camera.current = true
	if vm is SniperViewmodel:
		var sniper := vm as SniperViewmodel
		_preview.set_rounds(5)
		_preview.fire()
		while sniper.get_bolt_step() != SniperViewmodel.Step.BACK:
			await get_tree().process_frame
		Engine.time_scale = 0.0
		for view: Array in [["knob", Vector3(0.3, 0.12, 0.25), Vector3(0.03, 0.0, 0.05)],
				["knob_top", Vector3(0.12, 0.35, 0.12), Vector3(0.03, 0.0, 0.05)]]:
			_look_at_model(view[1] as Vector3, view[2] as Vector3, 35.0)
			await _shot("grab_" + (view[0] as String))
		Engine.time_scale = 1.0
	else:
		_preview.set_rounds(0)
		_preview.set_reload_progress(0.0, true)
		_preview.set_reload_progress(0.74, true)
		await _frames(30)
		for view: Array in [["charging", Vector3(-0.3, 0.25, 0.35), Vector3(0, 0.05, 0.1)],
				["charging_side", Vector3(-0.5, 0.05, 0.1), Vector3(0, 0.05, 0.1)]]:
			_look_at_model(view[1] as Vector3, view[2] as Vector3, 35.0)
			await _shot("grab_" + (view[0] as String))
		_preview.set_reload_progress(1.0, true)


## Kamera boczna w układzie modelu broni.
func _look_at_model(from: Vector3, to: Vector3, fov: float) -> void:
	var vm: LongGunViewmodel = _preview.get_viewmodel()
	_side_cam.fov = fov
	_side_cam.global_position = vm.global_transform * from
	_side_cam.look_at(vm.global_transform * to, vm.global_basis.y)
	_side_cam.current = true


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
	_add_box(Vector3(0, -0.5, -100), Vector3(60, 1, 240), Color(0.35, 0.37, 0.4))
	# Cele: 40 m i 120 m (powiększenie lunety), z pasami co 0,5 m.
	for target: Vector2 in [Vector2(-0.6, -40.0), Vector2(1.5, -120.0)]:
		_add_box(Vector3(target.x, 1.0, target.y), Vector3(1.0, 2.0, 0.3), Color(0.75, 0.42, 0.15))
		for i: int in 4:
			_add_box(Vector3(target.x, 0.25 + i * 0.5, target.y + 0.16), Vector3(1.02, 0.08, 0.02), Color(0.1, 0.1, 0.1))
	for i: int in 12:
		_add_box(Vector3(-6.0 + (i % 2) * 12.0, 3.0, -10.0 - i * 18.0), Vector3(2, 6, 2), Color(0.5, 0.52, 0.56))


func _add_box(pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	bm.material = mat
	mesh.mesh = bm
	mesh.position = pos
	add_child(mesh)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out_dir + "/" + _prefix + "_" + shot_name + ".png")
	print("saved ", shot_name)
