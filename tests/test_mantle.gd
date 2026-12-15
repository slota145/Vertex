extends Node
## Test wchodzenia na krawędź: z linką zaczepioną pod gzymsem i bez linki (skok przy ścianie).
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const ROOF_HEIGHT: float = 7.0

var _failures: int = 0
var _player: Player


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	# Bez zapisu gracza: testy liczą na bazowe statystyki broni.
	Inventory.autosave = false
	Inventory.reset()
	_add_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80))
	# Budynek: przednia ściana na z = -4, dach na wysokości ROOF_HEIGHT.
	_add_box(Vector3(0, ROOF_HEIGHT * 0.5, -14), Vector3(30, ROOF_HEIGHT, 20))
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	await _physics_frames(10)

	# Z linką: celuj pod gzyms, zaczep i daj się podciągnąć.
	_player.set_view_angles(0.0, deg_to_rad(40.0))
	await _physics_frames(2)
	var hook: GrappleHook = _player.hook_left
	_check(hook.has_target, "linka ma cel na ścianie")
	Input.action_press(&"grapple_left")
	var mantled: bool = false
	for i: int in 400:
		if _player.is_mantling():
			mantled = true
		if mantled and not _player.is_mantling() and _player.is_on_floor():
			break
		await _physics_frames(1)
	Input.action_release(&"grapple_left")
	await _physics_frames(5)
	_check(mantled, "linka przy gzymsie uruchamia wejście na krawędź")
	_check(_player.global_position.y > ROOF_HEIGHT - 0.2 and _player.global_position.z < -4.0,
			"gracz stoi na dachu (%s)" % _player.global_position)

	# Bez linki: gracz w powietrzu przy ścianie, wciska „do przodu”.
	_player.global_position = Vector3(0, ROOF_HEIGHT - 1.6, -3.6)
	_player.velocity = Vector3.ZERO
	_player.set_view_angles(0.0, 0.0)
	Input.action_press(&"move_forward")
	mantled = false
	for i: int in 120:
		if _player.is_mantling():
			mantled = true
		if mantled and not _player.is_mantling():
			break
		await _physics_frames(1)
	Input.action_release(&"move_forward")
	await _physics_frames(5)
	_check(mantled and _player.global_position.y > ROOF_HEIGHT - 0.2,
			"skok przy ścianie + do przodu wciąga na krawędź (%s)" % _player.global_position)

	# Za wysoko bez linki: nic się nie dzieje.
	_player.global_position = Vector3(0, ROOF_HEIGHT - 4.0, -3.6)
	_player.velocity = Vector3.ZERO
	Input.action_press(&"move_forward")
	mantled = false
	for i: int in 20:
		mantled = mantled or _player.is_mantling()
		await _physics_frames(1)
	Input.action_release(&"move_forward")
	_check(not mantled, "krawędź poza zasięgiem rąk nie wciąga")

	print("TESTS %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _add_box(pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)


func _physics_frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
