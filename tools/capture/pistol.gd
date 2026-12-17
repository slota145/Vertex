extends Node3D
## Zrzuty pistoletu P-4 w dłoniach (`PistolPreview`, bez gracza i rozgrywki) w prostej scenie: biodro,
## celowanie, klatki strzału (zamek, lufa, łuska), zaczep zamka po ostatnim naboju, klatki przeładowania
## taktycznego i z pustego (widok gracza i z lewej), widoki z boku i zbliżenia chwytów. Użycie:
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 60 \
##     res://tools/capture/pistol.tscn -- --out=/katalog [--quick]
## `--quick` = tylko biodro, celowanie i zaczep zamka; `--ortho` = tylko rzuty prostokątne chwytu.

## Postęp przeładowania, przy którym robimy klatki.
const RELOAD_FRAMES: Array[float] = [0.08, 0.16, 0.24, 0.32, 0.42, 0.52, 0.6, 0.66, 0.72, 0.78, 0.82, 0.9]
## Kamera jak u gracza (`player.tscn`: FOV bazowy 80°, near 0,05), oko na 1,6 m.
const CAMERA_FOV: float = 80.0
const EYE := Vector3(0.0, 1.6, 0.0)

var _out_dir: String = "user://"
var _camera: Camera3D
var _preview: PistolPreview
var _side: Camera3D


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var quick: bool = false
	var ortho: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
		elif arg == "--quick":
			quick = true
		elif arg == "--ortho":
			ortho = true
	DirAccess.make_dir_recursive_absolute(_out_dir)
	Inventory.autosave = false
	Inventory.reset()
	_build_stage()
	_camera = Camera3D.new()
	_camera.fov = CAMERA_FOV
	_camera.near = 0.05
	_camera.position = EYE
	add_child(_camera)
	_camera.current = true
	_preview = PistolPreview.new()
	_camera.add_child(_preview)
	_side = Camera3D.new()
	_side.fov = 35.0
	_side.near = 0.02
	add_child(_side)
	await _frames(30)
	await _shot("p4_hip")
	if ortho:
		_preview.set_aiming(true)
		await _frames(40)
		await _shot("p4_ads")
		_preview.set_aiming(false)
		await _frames(40)
		await _ortho_views("rest")
		# Każda dłoń osobno (druga ukryta), żeby było widać, co trzyma.
		for side: String in ["r", "l"]:
			_show_arm("l" if side == "r" else "r", false)
			await _ortho_views("only_" + side)
			_show_arm("l" if side == "r" else "r", true)
		get_tree().quit()
		return
	_preview.set_aiming(true)
	await _frames(40)
	await _shot("p4_ads")
	_preview.set_aiming(false)
	await _frames(40)
	if not quick:
		await _fire_shots()
	# Ostatni nabój: zamek zostaje z tyłu, zatrzask uniesiony.
	_preview.set_rounds(1)
	_preview.fire()
	await _frames(30)
	await _shot("p4_locked")
	if quick:
		get_tree().quit()
		return
	await _views("locked")
	await _reload_shots()
	_preview.set_rounds(_preview.magazine_size)
	await _frames(20)
	await _views("rest")
	print("slide locked after: ", _preview.get_viewmodel().slide_locked, " dropped: ",
			get_tree().get_nodes_in_group(&"dropped_magazine").size())
	get_tree().quit()


## Strzał: klatka po klatce (60 FPS) przez cały cykl zamka, z widoku gracza i z prawej (okno wyrzutowe).
func _fire_shots() -> void:
	for view: String in ["fpp", "right"]:
		_preview.set_rounds(5)
		await _frames(20)
		_preview.set_trigger_held(true)
		await _frames(3)
		_preview.fire()
		for i: int in 12:
			_view_cam(view)
			await _shot("p4_fire_%s_%02d" % [view, i])
			if i == 2:
				_preview.set_trigger_held(false)
		_camera.current = true
		_preview.viewmodel_fov = 55.0
		await _frames(30)


## Przeładowania taktyczne i z pustego: z widoku gracza i z lewej (kamera w układzie gracza, broń się przechyla).
func _reload_shots() -> void:
	for kind: String in ["tac", "empty"]:
		for view: String in ["fpp", "side"]:
			_camera.current = true
			_preview.viewmodel_fov = 55.0 if view == "fpp" else CAMERA_FOV
			if kind == "empty":
				_preview.set_rounds(1)
				await _frames(15)
				_preview.fire()
				await _frames(25)
			else:
				_preview.set_rounds(8)
				await _frames(15)
			_preview.start_reload()
			for p: float in RELOAD_FRAMES:
				while _preview.is_reloading and _preview.reload_progress < p:
					await get_tree().process_frame
				if view == "side":
					var space: Node3D = _preview.get_view_space()
					_side.global_position = space.global_transform * Vector3(-0.75, -0.05, -0.15)
					_side.look_at(space.global_transform * Vector3(0.04, -0.15, -0.3), Vector3.UP)
					_side.current = true
				await _shot("p4_%s_%s_%02d" % [kind, view, roundi(p * 100.0)])
			while _preview.is_reloading:
				await get_tree().process_frame
			await _frames(15)
			if view == "fpp":
				await _shot("p4_%s_fpp_done" % kind)
	_camera.current = true
	_preview.viewmodel_fov = 55.0


## Widoki z zewnątrz (bez osobnego FOV broni, żeby przestrzeń modelu nie była rozciągnięta).
func _views(prefix: String) -> void:
	_preview.viewmodel_fov = CAMERA_FOV
	await _frames(3)
	var vm: PistolViewmodel = _preview.get_viewmodel()
	# [nazwa, kamera, cel] w układzie modelu broni.
	for view: Array in [["right", Vector3(0.6, 0.02, 0.0), Vector3(0, -0.04, 0.0)],
			["left", Vector3(-0.6, 0.0, -0.05), Vector3(0, -0.04, 0.0)],
			["grip_r", Vector3(0.24, -0.02, 0.12), Vector3(0, -0.06, 0.04)],
			["grip_l", Vector3(-0.24, -0.04, -0.08), Vector3(0, -0.06, 0.03)],
			["grip_front", Vector3(0.04, -0.08, -0.3), Vector3(0, -0.06, 0.03)],
			["grip_below", Vector3(0.05, -0.32, -0.12), Vector3(0, -0.06, 0.03)],
			["top_back", Vector3(0.12, 0.2, 0.25), Vector3(0, 0.0, 0.0)]]:
		_side.global_position = vm.global_transform * (view[1] as Vector3)
		_side.look_at(vm.global_transform * (view[2] as Vector3), vm.global_basis.y)
		_side.current = true
		await _frames(2)
		await _shot("p4_%s_%s" % [prefix, view[0]])
	_camera.current = true
	_preview.viewmodel_fov = 55.0
	await _frames(3)


## Rzuty prostokątne z czterech stron (do ustawiania chwytów): prawy, lewy, przód, tył.
func _ortho_views(prefix: String) -> void:
	_preview.viewmodel_fov = CAMERA_FOV
	await _frames(3)
	var vm: PistolViewmodel = _preview.get_viewmodel()
	_side.projection = Camera3D.PROJECTION_ORTHOGONAL
	_side.size = 0.24
	var center := Vector3(0.0, -0.08, 0.06)
	for view: Array in [["right", Vector3.RIGHT], ["left", Vector3.LEFT], ["front", Vector3.FORWARD],
			["back", Vector3.BACK], ["below", Vector3.DOWN]]:
		var dir: Vector3 = view[1]
		_side.global_position = vm.global_transform * (center + dir * 0.6)
		var up: Vector3 = vm.global_basis.z if dir == Vector3.DOWN else vm.global_basis.y
		_side.look_at(vm.global_transform * center, up)
		_side.current = true
		await _frames(2)
		await _shot("p4_%s_ortho_%s" % [prefix, view[0]])
	_side.projection = Camera3D.PROJECTION_PERSPECTIVE
	_camera.current = true
	_preview.viewmodel_fov = 55.0
	await _frames(3)


func _show_arm(side: String, shown: bool) -> void:
	for part: String in ["upper_", "fore_", "hand_"]:
		(_preview.get_arms().find_child(part + side, false, false) as Node3D).visible = shown


func _view_cam(view: String) -> void:
	if view == "fpp":
		_camera.current = true
		return
	_preview.viewmodel_fov = CAMERA_FOV
	var vm: PistolViewmodel = _preview.get_viewmodel()
	_side.global_position = vm.global_transform * Vector3(0.32, 0.12, 0.05)
	_side.look_at(vm.global_transform * Vector3(0.0, 0.0, 0.0), vm.global_basis.y)
	_side.current = true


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
	box.size = Vector3(30, 1, 30)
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


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out_dir + "/" + shot_name + ".png")
	print("saved ", shot_name)
