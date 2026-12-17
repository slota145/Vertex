extends Node
## Test dopracowania ruchu: wahadło (kucanie z zaczepioną linką trzyma jej długość), wstawanie
## ze sprawdzaniem sufitu (bez klinowania pod kładką), linie prędkości w HUD.
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const HUD_SCENE: PackedScene = preload("res://scenes/ui/hud.tscn")

var _failures: int = 0
var _player: Player


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	_add_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80))           # podłoga
	_add_box(Vector3(10, 1.4 + 0.25, 0), Vector3(6, 0.5, 6))    # niski strop: 1,4 m nad podłogą
	_add_box(Vector3(-20, 40, 0), Vector3(4, 1, 4))             # belka na linkę
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	await _physics_frames(10)

	await _test_pendulum()
	await _test_crouch_ceiling()
	await _test_speed_lines()

	if _failures == 0:
		print("TESTS PASSED")
		get_tree().quit(0)
	else:
		print("TESTS FAILED: %d" % _failures)
		get_tree().quit(1)


func _test_pendulum() -> void:
	var hook: GrappleHook = _player.hook_left
	_player.global_position = Vector3(-8, 20, 0)
	_player.velocity = Vector3.ZERO
	await _physics_frames(2)
	_attach(hook, Vector3(-20, 39.5, 0))
	var length: float = hook.rope_length
	Input.action_press(&"crouch")
	await _physics_frames(90)
	_check(_player.is_pendulum(), "kucanie z linką w powietrzu = wahadło")
	_check(is_equal_approx(hook.rope_length, length), "wahadło trzyma długość linki (%.2f -> %.2f)" % [length, hook.rope_length])
	_check(hook.get_hip_position().distance_to(hook.anchor) <= hook.rope_length + 0.2, "gracz na linie, nie dalej")
	_check(not _player.is_crouching(), "w wahadle kapsuła się nie kurczy")
	# Bujanie: gracz przelatuje pod kotwicą na drugą stronę (z -8 przez -20).
	var min_x: float = INF
	for i: int in 150:
		await _physics_frames(1)
		min_x = minf(min_x, _player.global_position.x)
	_check(min_x < -24.0, "gracz buja się na drugą stronę kotwicy (min x %.1f)" % min_x)
	Input.action_release(&"crouch")
	await _physics_frames(30)
	_check(not _player.is_pendulum() and hook.rope_length < length - 1.0, "bez kucania linka znów się zwija (%.1f)" % hook.rope_length)
	hook.release()
	await _physics_frames(5)


func _test_crouch_ceiling() -> void:
	_player.global_position = Vector3(3, 0.1, 0)
	_player.velocity = Vector3.ZERO
	_player.set_view_angles(-PI / 2.0, 0.0)  # patrzy w +X
	await _physics_frames(30)
	_check(_player.is_on_floor() and not _player.is_crouching(), "gracz stoi przed niskim stropem")
	Input.action_press(&"crouch")
	await _physics_frames(30)
	_check(_player.is_crouching(), "kuca")
	Input.action_press(&"move_forward")
	await _physics_frames(150)
	Input.action_release(&"move_forward")
	_check(_player.global_position.x > 8.0 and _player.global_position.x < 12.5, "przeszedł pod strop (x %.1f)" % _player.global_position.x)
	Input.action_release(&"crouch")
	await _physics_frames(60)
	_check(_player.is_crouching(), "pod stropem nie wstaje")
	_check(_player.global_position.y < 0.3, "nie wciska się w strop ani nie wypada (y %.2f)" % _player.global_position.y)
	_player.set_view_angles(PI / 2.0, 0.0)  # z powrotem w -X
	Input.action_press(&"move_forward")
	await _physics_frames(150)
	Input.action_release(&"move_forward")
	await _physics_frames(30)
	_check(_player.global_position.x < 6.5, "wyszedł spod stropu na kucaka (x %.1f)" % _player.global_position.x)
	_check(not _player.is_crouching(), "po wyjściu sam wstaje")


func _test_speed_lines() -> void:
	var hud := HUD_SCENE.instantiate() as Control
	add_child(hud)
	await get_tree().process_frame
	await get_tree().process_frame
	_player.velocity = Vector3.ZERO
	_check(hud.call("get_speed_lines_strength") as float == 0.0, "bez pędu brak linii prędkości")
	_player.velocity = Vector3(0, 0, -30)
	var mid: float = hud.call("get_speed_lines_strength") as float
	_player.velocity = Vector3(0, 0, -60)
	var full: float = hud.call("get_speed_lines_strength") as float
	_check(mid > 0.2 and mid < 0.8 and is_equal_approx(full, 1.0), "linie prędkości rosną z pędem (%.2f, %.2f)" % [mid, full])
	hud.queue_free()


func _attach(hook: GrappleHook, point: Vector3) -> void:
	hook.state = GrappleHook.State.ATTACHED
	hook.anchor = point
	hook.rope_length = hook.get_hip_position().distance_to(point)


func _add_box(center: Vector3, box_size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = box_size
	shape.shape = box
	body.add_child(shape)
	body.position = center
	add_child(body)


func _physics_frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   " + label)
		return
	_failures += 1
	print("  FAIL " + label)
