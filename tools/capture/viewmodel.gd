extends Node
## Zrzuty broni w dłoni (karabin AR-7): biodro, strzał, celowanie, zaczep zamka, przeładowanie.
## `--weapon=pistol|dmr|sniper`: ta broń w rozgrywce (kupiona i w zestawie): biodro, strzał, celowanie
## (DM-5/SR-9: widok przez lunetę), przeładowanie. `--loadout-ui`: okno bazy na zakładce ARSENAŁ.
## Użycie (stały krok klatki, żeby animacje były powtarzalne):
## xvfb-run -a godot --rendering-driver opengl3 --resolution 1920x1080 --fixed-fps 60 \
##     res://tools/capture/viewmodel.tscn -- --out=/katalog [--quick] [--weapon=pistol|dmr|sniper] [--loadout-ui]

var _out_dir: String = "user://"


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var weapon_kind: StringName = &""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
		elif arg.begins_with("--weapon="):
			weapon_kind = StringName(arg.substr(9))
	Inventory.autosave = false
	Inventory.reset()
	var level: Node3D = (load("res://scenes/levels/graybox_city.tscn") as PackedScene).instantiate() as Node3D
	add_child(level)
	var player := level.get_node("%Player") as Player
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	if "--loadout-ui" in OS.get_cmdline_user_args():
		await _loadout_ui(level)
		return
	if weapon_kind != &"":
		await _weapon_shots(player, weapon_kind)
		return
	player.switch_weapon(0)
	var rifle := player.get_firearm() as HitscanWeapon
	player.set_view_angles(player.rotation.y, deg_to_rad(4.0))
	await _frames(60)
	await _shot("vm_hip")
	if "--quick" in OS.get_cmdline_user_args():
		Input.action_press(&"aim")
		await _frames(40)
		await _shot("vm_ads")
		get_tree().quit()
		return
	# Seria: zamek w ruchu, płomień, łuska.
	Input.action_press(&"fire")
	for i: int in 4:
		await _frames(1)
		await _shot("vm_fire_%d" % i)
	await _frames(8)
	Input.action_release(&"fire")
	await _frames(30)
	await _shot("vm_hip_cover_open")
	# Celowanie.
	Input.action_press(&"aim")
	await _frames(40)
	await _shot("vm_ads")
	Input.action_press(&"fire")
	await _frames(2)
	await _shot("vm_ads_fire")
	Input.action_release(&"fire")
	Input.action_release(&"aim")
	await _frames(40)
	# Ostatni nabój: zamek zostaje z tyłu.
	rifle.ammo_in_magazine = 1
	Input.action_press(&"fire")
	await _frames(2)
	Input.action_release(&"fire")
	await _frames(40)
	await _shot("vm_empty_hold_open")
	# Przeładowanie: klatki co 0,15 s.
	rifle.start_reload()
	for i: int in 9:
		await _frames(9)
		await _shot("vm_reload_%d" % i)
	await _frames(40)
	await _shot("vm_after_reload")
	get_tree().quit()


## Nowa broń w rozgrywce: zakup, zestaw, kadry biodro / strzał / celowanie / przeładowanie.
func _weapon_shots(player: Player, kind: StringName) -> void:
	Inventory.stash_credits = 1000
	Inventory.buy_weapon(&"dmr")
	Inventory.buy_weapon(&"sniper")
	Inventory.set_in_base(true)
	if kind == &"dmr" or kind == &"sniper":
		Inventory.set_primary(0, kind)
	Inventory.set_in_base(false)
	player.switch_weapon(3 if kind == &"pistol" else 0)
	var gun := player.get_firearm() as HitscanWeapon
	player.set_view_angles(player.rotation.y, deg_to_rad(4.0))
	await _frames(60)
	await _shot("%s_hip" % kind)
	Input.action_press(&"fire")
	await _frames(2)
	await _shot("%s_fire" % kind)
	Input.action_release(&"fire")
	await _frames(70)
	Input.action_press(&"aim")
	await _frames(14)
	await _shot("%s_ads_half" % kind)
	await _frames(40)
	await _shot("%s_ads" % kind)
	if "--quick" in OS.get_cmdline_user_args():
		Input.action_release(&"aim")
		get_tree().quit()
		return
	Input.action_release(&"aim")
	await _frames(40)
	gun.ammo_in_magazine = 1
	Input.action_press(&"fire")
	await _frames(2)
	Input.action_release(&"fire")
	await _frames(40)
	gun.start_reload()
	var steps: int = 8
	var frames: int = maxi(1, int(gun.get_reload_duration() * 60.0 / steps))
	for i: int in steps:
		await _frames(frames)
		await _shot("%s_reload_%d" % [kind, i])
	get_tree().quit()


## Okno bazy na zakładce ARSENAŁ (DM-5 kupiony, SR-9 jeszcze nie).
func _loadout_ui(level: Node3D) -> void:
	Inventory.stash_credits = 600
	Inventory.buy_weapon(&"dmr")
	Inventory.set_in_base(true)
	Inventory.set_primary(1, &"dmr")
	var workshop := level.get_node("%Workshop") as Control
	workshop.call("open")
	workshop.call("_select_kind", &"loadout")
	await _frames(10)
	await _shot("loadout_ui")
	workshop.call("_select_kind", &"shop")
	await _frames(10)
	await _shot("shop_weapons_ui")
	workshop.call("close")
	get_tree().quit()


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	image.save_png(_out_dir + "/" + shot_name + ".png")
	print("saved ", shot_name)
