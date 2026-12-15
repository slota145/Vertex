extends Node
## Test integracyjny walki: płaska arena, gracz z karabinem i strażnicy.
## Sprawdza strzał, obrażenia, headshot, odstrzelenie ramienia, przeładowanie i ogień wroga.
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")

var _failures: int = 0
var _player: Player


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	# Bez zapisu gracza: testy liczą na bazowe statystyki broni.
	Inventory.autosave = false
	Inventory.reset()
	_build_floor()
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	var guard: GuardEnemy = _spawn_guard(Vector3(0, 0, -12))
	await _physics_frames(20)

	var weapon: HitscanWeapon = _player.rifle
	_check(weapon.ammo_in_magazine == weapon.data.magazine_size, "pełny magazynek na starcie")

	# Pojedynczy strzał w tułów.
	_aim_at(guard.global_position + Vector3(0, 1.2, 0))
	Input.action_press(&"fire")
	await _physics_frames(1)
	Input.action_release(&"fire")
	await _physics_frames(2)
	_check(weapon.ammo_in_magazine == weapon.data.magazine_size - 1, "strzał zużywa nabój")
	_check(guard.get_health_ratio() < 1.0, "trafienie w tułów zadaje obrażenia (%.0f%%)" % (guard.get_health_ratio() * 100.0))

	# Wróg widzi gracza i strzela.
	var hp_before: float = _player.health.health
	for i: int in 300:
		if _player.health.health < hp_before:
			break
		await _physics_frames(1)
	_check(_player.health.health < hp_before, "strażnik trafia gracza (%.0f -> %.0f)" % [hp_before, _player.health.health])

	# Headshoty zabijają.
	Input.action_press(&"fire")
	for i: int in 90:
		if not guard.is_alive():
			break
		_aim_at(guard.global_position + Vector3(0, 1.67, 0))
		await _physics_frames(1)
	Input.action_release(&"fire")
	_check(not guard.is_alive(), "strzały w głowę niszczą strażnika")
	_check(guard.get_part(&"head").destroyed, "głowa odpadła")

	# Przeładowanie.
	var reserve_before: int = weapon.reserve_ammo
	Input.action_press(&"reload")
	await _physics_frames(2)
	Input.action_release(&"reload")
	_check(weapon.is_reloading, "przeładowanie się zaczyna")
	await _physics_frames(roundi(weapon.data.reload_time * 60.0) + 10)
	_check(weapon.ammo_in_magazine == weapon.data.magazine_size and weapon.reserve_ammo < reserve_before,
			"przeładowanie uzupełnia magazynek (%d / %d)" % [weapon.ammo_in_magazine, weapon.reserve_ammo])

	# Odstrzelenie ramienia z bronią rozbraja.
	var second: GuardEnemy = _spawn_guard(Vector3(8, 0, -12))
	await _physics_frames(5)
	var arm: EnemyPart = second.get_part(&"arm_r")
	var result: HitResult = arm.apply_hit(100.0, arm.global_position, Vector3.FORWARD, Vector3.BACK, 2.0)
	_check(result.part_destroyed and arm.destroyed, "ramię z bronią odpada")
	_check(not second.is_armed and second.is_alive(), "strażnik bez ramienia jest rozbrojony, ale żyje")

	await _test_katana()

	# Uśpij wrogów i pozwól wybrzmieć dźwiękom, żeby nie wisiały przy wyjściu.
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	await _physics_frames(90)
	print("TESTS %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _test_katana() -> void:
	Input.action_press(&"weapon_slot_2")
	await _physics_frames(2)
	Input.action_release(&"weapon_slot_2")
	var katana: MeleeWeapon = _player.katana
	_check(_player.current_weapon == katana, "klawisz 2 wyciąga katanę")

	# Cięcie w głowę z bliska zabija.
	_player.global_position = Vector3(-10, 0, 0)
	_player.velocity = Vector3.ZERO
	var target: GuardEnemy = _spawn_guard(Vector3(-10, 0, -2.0))
	await _physics_frames(5)
	target.set_physics_process(false)
	await _slash_at(target.global_position + Vector3(0, 1.67, 0))
	_check(not target.is_alive(), "cięcie katany w głowę zabija")

	# Cięcie w ramię odcina je.
	var armed: GuardEnemy = _spawn_guard(Vector3(-16, 0, -2.0))
	_player.global_position = Vector3(-16, 0, 0)
	await _physics_frames(5)
	# Bez AI: strażnik nie ucieka spod ostrza między wciśnięciem a trafieniem.
	armed.set_physics_process(false)
	await _slash_at(armed.get_part(&"arm_l").global_position)
	_check(armed.get_part(&"arm_l").destroyed and armed.is_alive(), "cięcie w ramię odcina je, wróg żyje")

	# Doskok: wróg 6 m przed nami, cięcie przyciąga gracza do niego.
	var far: GuardEnemy = _spawn_guard(Vector3(-22, 0, -6.5))
	_player.global_position = Vector3(-22, 0, 0)
	await _physics_frames(10)
	var before: float = _player.global_position.distance_to(far.global_position)
	await _slash_at(far.global_position + Vector3(0, 1.2, 0))
	var after: float = _player.global_position.distance_to(far.global_position)
	_check(after < before - 2.0, "cięcie z dystansu robi doskok (%.1f m -> %.1f m)" % [before, after])

	# Blok: obrażenia z przodu są mocno zmniejszone.
	_player.health.reset()
	_player.set_view_angles(0.0, 0.0)
	Input.action_press(&"aim")
	await _physics_frames(2)
	_player.take_damage(10.0, _player.global_position + Vector3(0, 1.5, -5))
	Input.action_release(&"aim")
	var lost: float = _player.health.max_health - _player.health.health
	_check(lost > 0.0 and lost < 5.0, "blok katany zmniejsza obrażenia z przodu (stracone %.1f)" % lost)


func _slash_at(point: Vector3) -> void:
	_aim_at(point)
	Input.action_press(&"fire")
	await _physics_frames(1)
	_aim_at(point)
	Input.action_release(&"fire")
	await _physics_frames(30)


func _build_floor() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	shape.shape = box
	shape.position.y = -0.5
	body.add_child(shape)
	add_child(body)


func _spawn_guard(pos: Vector3) -> GuardEnemy:
	var guard := GUARD_SCENE.instantiate() as GuardEnemy
	guard.position = pos
	guard.rotation.y = PI
	guard.respawn_time = 0.0
	add_child(guard)
	return guard


func _aim_at(point: Vector3) -> void:
	var dir: Vector3 = point - _player.camera.global_position
	var yaw: float = atan2(-dir.x, -dir.z)
	var pitch: float = atan2(dir.y, Vector2(dir.x, dir.z).length())
	_player.set_view_angles(yaw, pitch)


func _physics_frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
