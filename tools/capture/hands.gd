extends Node3D
## Szybkie zrzuty rąk z karabinem w prostej scenie (bez miasta): biodro, celowanie i widok z boku
## (łokcie). Z `--reload`: klatki przeładowania taktycznego i z pustego (widok gracza i z lewej),
## z `--fire`: klatki serii (lot łusek). `--shotgun`: to samo dla strzelby SG-12 (biodro, celowanie, widoki
## z boku, klatki pompki po strzale, ładowania po jednym naboju i dosłania naboju po pustym magazynku). Użycie:
## xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 60 \
##     res://tools/capture/hands.tscn -- --out=/katalog [--reload | --fire | --shotgun]

## Postęp przeładowania, przy którym robimy klatki.
const RELOAD_FRAMES: Array[float] = [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")

var _out_dir: String = "user://"


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var reload_only: bool = false
	var fire_only: bool = false
	var shotgun: bool = false
	var quick: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
		elif arg == "--reload":
			reload_only = true
		elif arg == "--fire":
			fire_only = true
		elif arg == "--shotgun":
			shotgun = true
		elif arg == "--quick":
			quick = true
	Inventory.autosave = false
	Inventory.reset()
	_build_stage()
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	await _frames(5)
	player.switch_weapon(2 if shotgun else 0)
	player.set_view_angles(0.0, 0.0)
	await _frames(40)
	if shotgun:
		await _shotgun_shots(player, quick)
		get_tree().quit()
		return
	if reload_only:
		await _reload_shots(player)
		get_tree().quit()
		return
	if fire_only:
		Input.action_press(&"fire")
		for i: int in 9:
			await get_tree().physics_frame
			await get_tree().physics_frame
			await _shot("fire_%02d" % i)
		Input.action_release(&"fire")
		get_tree().quit()
		return
	await _shot("hands_hip")
	Input.action_press(&"aim")
	await _frames(40)
	await _shot("hands_ads")
	Input.action_release(&"aim")
	await _frames(40)
	# Widoki z zewnątrz (łokcie, chwyt). Bez osobnego FOV broni, żeby przestrzeń modelu nie była rozciągnięta.
	var rifle: HitscanWeapon = player.get_firearm()
	rifle.viewmodel_fov = player.camera.fov
	await _frames(3)
	var cam := Camera3D.new()
	cam.fov = 35.0
	cam.near = 0.02
	add_child(cam)
	var vm: RifleViewmodel = rifle.get_viewmodel()
	# [nazwa, kamera, cel] w układzie modelu broni.
	for view: Array in [["hands_right", Vector3(0.75, 0.05, 0.1), Vector3(0, -0.05, -0.08)],
			["hands_left", Vector3(-0.75, 0.0, -0.1), Vector3(0, -0.05, -0.08)],
			["grip_r", Vector3(0.32, -0.08, 0.12), Vector3(0, -0.09, 0.06)],
			["grip_r_back", Vector3(0.1, 0.05, 0.4), Vector3(0, -0.09, 0.06)],
			["guard_l", Vector3(-0.3, -0.1, -0.2), Vector3(0, -0.02, -0.26)],
			["guard_l_below", Vector3(0.05, -0.35, -0.25), Vector3(0, -0.02, -0.26)]]:
		cam.global_position = vm.global_transform * (view[1] as Vector3)
		cam.look_at(vm.global_transform * (view[2] as Vector3), vm.global_basis.y)
		cam.current = true
		await _frames(2)
		await _shot(view[0] as String)
	get_tree().quit()


func _reload_shots(player: Player) -> void:
	var rifle: HitscanWeapon = player.get_firearm()
	var vm: RifleViewmodel = rifle.get_viewmodel()
	var cam := Camera3D.new()
	cam.fov = 40.0
	cam.near = 0.02
	add_child(cam)
	for kind: String in ["tac", "empty"]:
		for view: String in ["fpp", "side"]:
			player.camera.current = true
			rifle.viewmodel_fov = 55.0 if view == "fpp" else player.camera.fov
			if kind == "empty":
				rifle.ammo_in_magazine = 1
				Input.action_press(&"fire")
				await _frames(3)
				Input.action_release(&"fire")
				await _frames(20)
			else:
				rifle.ammo_in_magazine = 12
				await _frames(5)
			rifle.start_reload()
			for p: float in RELOAD_FRAMES:
				while rifle.is_reloading and rifle.reload_progress < p:
					await get_tree().physics_frame
				if view == "side":
					# Kamera z lewej-z przodu, w układzie gracza (broń się przechyla, kadr zostaje).
					var space: Node3D = rifle.get_arms().get_parent_node_3d()
					cam.global_position = space.global_transform * Vector3(-1.0, -0.05, -0.3)
					cam.look_at(space.global_transform * Vector3(0.05, -0.22, -0.32), Vector3.UP)
					cam.current = true
				await _shot("%s_%s_%02d" % [kind, view, roundi(p * 100.0)])
			while rifle.is_reloading:
				await get_tree().physics_frame
			await _frames(10)
	print("bolt locked after: ", vm.bolt_locked, " dropped: ", get_tree().get_nodes_in_group(&"dropped_magazine").size())


## Strzelba: kadr z biodra i przy celowaniu, widoki z boku, pompka po strzale, ładowanie i dosłanie naboju.
## `quick` = tylko kadr z biodra, celowanie i ładowanie z widoku gracza.
func _shotgun_shots(player: Player, quick: bool) -> void:
	var gun: HitscanWeapon = player.get_firearm()
	var vm: ShotgunViewmodel = gun.get_shotgun_viewmodel()
	var space: Node3D = gun.get_arms().get_parent_node_3d()
	var cam := Camera3D.new()
	cam.fov = 40.0
	cam.near = 0.02
	add_child(cam)
	await _shot("sg_hip")
	Input.action_press(&"aim")
	await _frames(40)
	await _shot("sg_ads")
	Input.action_release(&"aim")
	await _frames(40)
	# Widoki z zewnątrz w układzie modelu (bez osobnego FOV broni).
	gun.viewmodel_fov = player.camera.fov
	await _frames(3)
	for view: Array in [] if quick else [["sg_right", Vector3(0.8, 0.1, 0.05), Vector3(0, -0.05, -0.1)],
			["sg_left", Vector3(-0.8, 0.05, -0.1), Vector3(0, -0.05, -0.1)],
			["sg_grip_r", Vector3(0.3, -0.05, 0.25), Vector3(0, -0.06, 0.07)],
			["sg_pump_below", Vector3(0.05, -0.4, -0.3), Vector3(0, -0.04, -0.36)]]:
		cam.global_position = vm.global_transform * (view[1] as Vector3)
		cam.look_at(vm.global_transform * (view[2] as Vector3), vm.global_basis.y)
		cam.current = true
		await _frames(2)
		await _shot(view[0] as String)
	for view: String in ["fpp"] if quick else ["fpp", "side"]:
		player.camera.current = true
		gun.viewmodel_fov = 55.0 if view == "fpp" else player.camera.fov
		await _frames(30)
		# Pompka: klatki co 3 klatki od strzału.
		gun.ammo_in_magazine = 3
		Input.action_press(&"fire")
		await get_tree().physics_frame
		await get_tree().physics_frame
		Input.action_release(&"fire")
		for i: int in 14:
			_side_cam(cam, space, view)
			await _shot("sg_%s_pump_%02d" % [view, i])
			await _frames(3)
		await _frames(30)
		# Ładowanie po jednym naboju (dwa naboje).
		gun.ammo_in_magazine = 3
		gun.start_reload()
		var rounds_before: int = gun.ammo_in_magazine
		for p: float in [0.05, 0.2, 0.35, 0.5, 0.65, 0.75, 0.85, 0.95]:
			while gun.is_reloading and gun.reload_progress < p:
				await get_tree().physics_frame
			_side_cam(cam, space, view)
			await _shot("sg_%s_reload_%02d" % [view, roundi(p * 100.0)])
		while gun.is_reloading and gun.ammo_in_magazine < rounds_before + 2:
			await get_tree().physics_frame
		for p: float in [0.2, 0.5, 0.8]:
			while gun.is_reloading and gun.reload_progress < p:
				await get_tree().physics_frame
			_side_cam(cam, space, view)
			await _shot("sg_%s_reload2_%02d" % [view, roundi(p * 100.0)])
		while gun.is_reloading:
			await get_tree().physics_frame
		await _frames(30)
		# Ostatni nabój: czółno zostaje z tyłu; jeden nabój i dosłanie.
		gun.ammo_in_magazine = 1
		Input.action_press(&"fire")
		await get_tree().physics_frame
		await get_tree().physics_frame
		Input.action_release(&"fire")
		await _frames(40)
		_side_cam(cam, space, view)
		await _shot("sg_%s_open" % view)
		gun.start_reload()
		while gun.is_reloading and gun.ammo_in_magazine == 0:
			await get_tree().physics_frame
		gun._stop_reload()
		for i: int in 8:
			_side_cam(cam, space, view)
			await _shot("sg_%s_chamber_%02d" % [view, i])
			await _frames(3)
		await _frames(20)
	print("action open after: ", vm.action_open)


func _side_cam(cam: Camera3D, space: Node3D, view: String) -> void:
	if view != "side":
		return
	# Z lewej i z dołu: okno ładowania pod komorą i lewa dłoń.
	cam.global_position = space.global_transform * Vector3(-0.55, -0.45, -0.25)
	cam.look_at(space.global_transform * Vector3(0.05, -0.12, -0.4), Vector3.UP)
	cam.current = true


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
