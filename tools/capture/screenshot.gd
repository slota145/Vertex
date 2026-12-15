extends Node
## Robi zrzuty ekranu szarego miasta (do podglądu bez otwierania edytora).
## Użycie: xvfb-run godot --rendering-driver opengl3 res://tools/capture/screenshot.tscn -- --out=/ścieżka
## Opcjonalnie: --mobile (pokazuje sterowanie dotykowe).

func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var out_dir: String = "user://"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.substr(6)
	var level: Node3D = (load("res://scenes/levels/graybox_city.tscn") as PackedScene).instantiate() as Node3D
	add_child(level)
	var player := level.get_node("%Player") as Player
	await _frames(20)
	await _shot(out_dir + "/shot_spawn.png")

	# Odwróć się, aż lewa linka złapie cel, zaczep obie i poleć.
	for step: int in 72:
		if player.hook_left.has_target and player.hook_right.has_target:
			break
		player.add_look_input(Vector2(deg_to_rad(5.0), 0.0))
		await _frames(1)
	await _shot(out_dir + "/shot_aim.png")
	Input.action_press(&"grapple_left")
	Input.action_press(&"grapple_right")
	await _physics_frames(14)
	await _shot(out_dir + "/shot_swing.png")
	Input.action_release(&"grapple_left")
	Input.action_release(&"grapple_right")
	get_tree().quit()


func _physics_frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	image.save_png(path)
	print("saved ", path)
