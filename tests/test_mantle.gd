extends Node
## Test wchodzenia na krawędź: z linką zaczepioną pod gzymsem i bez linki (skok przy ścianie),
## biegu pionowo po ścianie z linką oraz sterowania w szybkim locie.
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const ROOF_HEIGHT: float = 7.0
const TOWER_HEIGHT: float = 22.0
const TOWER_X: float = 60.0

var _failures: int = 0
var _player: Player


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	# Bez zapisu gracza: testy liczą na bazowe statystyki broni.
	Inventory.autosave = false
	Inventory.reset()
	_add_box(Vector3(30, -0.5, 0), Vector3(160, 1, 80))
	# Wieża do biegu po ścianie: przednia ściana na z = -4.
	_add_box(Vector3(TOWER_X, TOWER_HEIGHT * 0.5, -14), Vector3(20, TOWER_HEIGHT, 20))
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

	await _test_wall_run()
	await _test_air_steer()

	print("TESTS %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _test_wall_run() -> void:
	# Gracz stoi pod wieżą, zaczepia linkę wysoko na ścianie i trzyma „do przodu”.
	_player.global_position = Vector3(TOWER_X, 0.05, 2.0)
	_player.velocity = Vector3.ZERO
	await _physics_frames(5)
	var hook: GrappleHook = _player.hook_left
	var eye: Vector3 = _player.camera.global_position
	var target := Vector3(TOWER_X, TOWER_HEIGHT - 2.0, -4.0)
	var aim: Vector3 = target - eye
	_player.set_view_angles(deg_to_rad(hook.aim_angle_deg) * hook.side, atan2(aim.y, absf(aim.z)))
	await _physics_frames(2)
	_check(hook.has_target and hook.target_point.y > TOWER_HEIGHT - 5.0,
			"linka celuje wysoko w wieżę (%.1f m)" % hook.target_point.y)
	Input.action_press(&"grapple_left")
	Input.action_press(&"move_forward")
	var ran: bool = false
	var mantled: bool = false
	var frames: int = 0
	for i: int in 400:
		frames = i
		ran = ran or _player.is_wall_running()
		mantled = mantled or _player.is_mantling()
		if mantled and not _player.is_mantling() and _player.is_on_floor():
			break
		await _physics_frames(1)
	Input.action_release(&"move_forward")
	Input.action_release(&"grapple_left")
	await _physics_frames(5)
	_check(ran, "z linką nad sobą gracz wbiega po ścianie")
	_check(mantled and _player.global_position.y > TOWER_HEIGHT - 0.2,
			"bieg kończy się wejściem na dach wieży (%s, %.1f s)" % [_player.global_position, frames / 60.0])

	# Odbicie od ściany skokiem.
	_player.global_position = Vector3(TOWER_X, 0.05, 2.0)
	_player.velocity = Vector3.ZERO
	await _physics_frames(3)
	_player.set_view_angles(deg_to_rad(hook.aim_angle_deg) * hook.side, atan2(aim.y, absf(aim.z)))
	await _physics_frames(2)
	Input.action_press(&"grapple_left")
	Input.action_press(&"move_forward")
	for i: int in 300:
		if _player.is_wall_running() and _player.global_position.y > 6.0:
			break
		await _physics_frames(1)
	Input.action_press(&"jump")
	await _physics_frames(2)
	Input.action_release(&"jump")
	var pushed: bool = _player.velocity.z > 4.0 and not _player.is_wall_running()
	Input.action_release(&"move_forward")
	Input.action_release(&"grapple_left")
	_check(pushed, "skok w biegu odbija od ściany (v = %s)" % _player.velocity)
	await _physics_frames(5)


func _test_air_steer() -> void:
	# Szybki lot w bok, gracz patrzy na -z i trzyma „do przodu”: tor skręca, prędkość zostaje.
	_player.global_position = Vector3(-30, 40, 20)
	_player.set_view_angles(0.0, 0.0)
	_player.velocity = Vector3(20, 0, 0)
	Input.action_press(&"move_forward")
	await _physics_frames(30)
	Input.action_release(&"move_forward")
	var horizontal := Vector3(_player.velocity.x, 0, _player.velocity.z)
	var turned: float = rad_to_deg(Vector3.RIGHT.angle_to(horizontal))
	_check(turned > 30.0 and horizontal.length() > 17.0,
			"WASD skręca szybki lot (%.0f°, %.1f m/s)" % [turned, horizontal.length()])
	# „Do tyłu” hamuje.
	_player.global_position = Vector3(-30, 40, 20)
	_player.velocity = Vector3(0, 0, -20)
	Input.action_press(&"move_back")
	await _physics_frames(30)
	Input.action_release(&"move_back")
	_check(-_player.velocity.z < 18.5, "„do tyłu” hamuje w locie (%.1f m/s)" % -_player.velocity.z)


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
