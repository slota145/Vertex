extends Node
## Test perków progu II walki wręcz: Ładowany cios (bez perku trzymanie nic nie powtarza, z perkiem ładuje,
## mnożnik, próg, anulowanie blokiem, przebicie płyt), Egzekucja (ledwo żywy i rozbrojony wróg ginie
## od cięcia, zwrot gazu i tarczy, mech tylko ledwo żywy, znaczniki HUD) i Łańcuch (daleki doskok
## w szerokim stożku z obrotem kamery, okno, zasłona).
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")
const MECH_SCENE: PackedScene = preload("res://scenes/enemies/mech.tscn")

var _failures: int = 0
var _player: Player
var _katana: MeleeWeapon
var _hits: Array[HitResult] = []
var _executed: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	_build_box(Vector3(0, -0.5, 0), Vector3(120, 1, 120))
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	await _physics_frames(5)
	_katana = _player.katana
	_katana.hit_landed.connect(func(result: HitResult) -> void: _hits.append(result))
	_katana.executed.connect(func(_enemy: Enemy) -> void: _executed += 1)
	await _press(&"weapon_slot_2")
	await _physics_frames(10)
	_check(_player.current_weapon == _katana, "katana w dłoni")

	await _test_charged()
	_test_armor_pierce()
	await _test_execute()
	await _test_chain()

	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	await _physics_frames(30)
	if _failures == 0:
		print("TESTS PASSED")
	else:
		print("TESTS FAILED: %d" % _failures)
	get_tree().quit(_failures)


func _test_charged() -> void:
	# Bez perku trzymanie ognia łączy cięcia w kombinację.
	var guard: GuardEnemy = await _tough_guard(Vector3(0, 0, -2))
	_reset_player()
	_hits.clear()
	Input.action_press(&"fire")
	await _physics_frames(70)
	_check(not _katana.is_charging() and _hits.size() == 1, "bez perku trzymanie nie powtarza cięć i nie ładuje (%d)" % _hits.size())
	Input.action_release(&"fire")
	await _physics_frames(30)

	_give_skill(&"melee_charged", 3)
	_hits.clear()
	Input.action_press(&"fire")
	await _physics_frames(30)
	_check(_hits.size() == 1 and _katana.is_charging(), "z perkiem: kliknięcie tnie, dalsze trzymanie ładuje cios (%d, %s)" % [_hits.size(), _katana.is_charging()])
	var normal: float = _hits[0].damage if not _hits.is_empty() else 0.0
	_check(is_equal_approx(_katana.get_move_speed_mult(), MeleeWeapon.CHARGE_MOVE_MULT), "ładowanie spowalnia ruch")
	await _physics_frames(70)
	_check(_hits.size() == 1 and is_equal_approx(_katana.get_charge_ratio(), 1.0), "pełne naładowanie bez kolejnych cięć")
	Input.action_release(&"fire")
	await _physics_frames(30)
	_check(not _katana.is_charging() and _hits.size() == 2, "puszczenie zadaje ładowany cios")
	var charged: float = _hits[1].damage if _hits.size() == 2 else 0.0
	_check(normal > 0.0 and is_equal_approx(charged, normal * 3.0),
			"pełny ładowany cios ×3 na poz. 3 (%.0f → %.0f)" % [normal, charged])

	# Krótkie trzymanie po cięciu (poniżej progu) nic nie robi.
	_hits.clear()
	Input.action_press(&"fire")
	await _physics_frames(int((_katana.data.attack_interval + 0.1) * 60.0))
	Input.action_release(&"fire")
	await _physics_frames(30)
	_check(_hits.size() == 1 and not _katana.is_charging(), "puszczenie przed progiem nie zadaje ciosu")
	# Blok przerywa ładowanie.
	_hits.clear()
	Input.action_press(&"fire")
	await _physics_frames(45)
	_check(_katana.is_charging(), "ładowanie przed blokiem")
	Input.action_press(&"aim")
	await _physics_frames(3)
	_check(not _katana.is_charging() and _katana.is_aiming, "blok przerywa ładowanie")
	Input.action_release(&"fire")
	Input.action_release(&"aim")
	await _physics_frames(20)
	_check(_hits.size() == 1, "po przerwanym ładowaniu brak ciosu")
	# Kombinacja z kliknięć.
	_hits.clear()
	for i: int in 3:
		await _press(&"fire")
		await _physics_frames(int(_katana.data.attack_interval * 60.0) + 2)
	_check(_hits.size() == 3 and _katana.combo_index == 2, "kliknięcia dalej robią kombinację (%d)" % _katana.combo_index)
	guard.queue_free()
	Inventory.reset()
	await _physics_frames(10)


func _test_armor_pierce() -> void:
	var mech := MECH_SCENE.instantiate() as MechEnemy
	mech.position = Vector3(30, 0, 30)
	add_child(mech)
	mech.set_physics_process(false)
	var plate: EnemyPart = mech.get_part(&"plate_front")
	var weak: HitResult = plate.apply_hit(10.0, plate.global_position, Vector3.FORWARD, Vector3.BACK, 1.0)
	var pierce: HitResult = plate.apply_hit(10.0, plate.global_position, Vector3.FORWARD, Vector3.BACK, 1.0, 1.0, false, 1.0)
	_check(weak.damage < 10.0 and is_equal_approx(pierce.damage, 10.0),
			"ładowany cios nie słabnie na płycie pancerza (%.1f → %.1f)" % [weak.damage, pierce.damage])
	# Mech bez karabinu nie podlega Egzekucji, ledwo żywy już tak.
	mech.is_armed = false
	_check(not mech.can_be_executed(0.3), "rozbrojony mech nie ginie od Egzekucji")
	(mech.get("_health") as HealthComponent).health = mech.max_health * 0.2
	_check(mech.can_be_executed(0.3), "ledwo żywy mech podlega Egzekucji")
	mech.queue_free()


func _test_execute() -> void:
	# Bez perku ledwo żywy wróg z dużą pulą zdrowia przeżywa cięcie.
	var guard: GuardEnemy = await _tough_guard(Vector3(0, 0, -2))
	_set_health(guard, 0.12)
	_reset_player()
	await _press(&"fire")
	await _physics_frames(30)
	_check(guard.is_alive(), "bez perku ledwo żywy wróg przeżywa cięcie")
	guard.queue_free()
	await _physics_frames(5)

	_give_skill(&"melee_execute", 1)
	guard = await _tough_guard(Vector3(0, 0, -2))
	_set_health(guard, 0.12)
	_reset_player()
	var targets: Array[Enemy] = _katana.get_execution_targets()
	_check(targets.size() == 1 and targets[0] == guard, "HUD: ledwo żywy wróg oznaczony do egzekucji")
	_player.gas = 0.0
	_player.shield.shield = 0.0
	_executed = 0
	await _press(&"fire")
	await _physics_frames(30)
	_check(not guard.is_alive() and _executed == 1, "Egzekucja: ledwo żywy wróg ginie od cięcia")
	_check(_player.gas >= MeleeWeapon.EXECUTE_GAS - 1.0, "Egzekucja zwraca gaz (%.0f)" % _player.gas)
	_check(_player.shield.shield >= _player.shield.data.capacity * MeleeWeapon.EXECUTE_SHIELD_FRACTION - 0.5,
			"Egzekucja zwraca tarczę (%.0f)" % _player.shield.shield)
	guard.queue_free()
	await _physics_frames(5)

	# Rozbrojony przy pełnym zdrowiu też, uzbrojony w połowie zdrowia nie.
	guard = await _tough_guard(Vector3(0, 0, -2))
	var arm: EnemyPart = guard.get_part(&"arm_r")
	arm.apply_hit(1.0, arm.global_position, Vector3.BACK, Vector3.FORWARD, 1.0, 1000.0)
	_check(not guard.is_armed and guard.can_be_executed(0.15), "rozbrojony wróg podlega Egzekucji")
	_reset_player()
	await _press(&"fire")
	await _physics_frames(30)
	_check(not guard.is_alive(), "Egzekucja: rozbrojony wróg ginie od cięcia")
	guard.queue_free()
	await _physics_frames(5)
	guard = await _tough_guard(Vector3(0, 0, -2))
	_set_health(guard, 0.5)
	_check(not guard.can_be_executed(0.15) and _katana.get_execution_targets().is_empty(),
			"uzbrojony wróg w połowie zdrowia nie podlega Egzekucji")
	guard.queue_free()
	Inventory.reset()
	await _physics_frames(10)


func _test_chain() -> void:
	# Bez perku wróg 9 m obok (60°) jest poza zasięgiem i stożkiem doskoku.
	_check(not await _chain_attempt(false), "bez perku brak doskoku do wroga z boku")
	_give_skill(&"melee_chain", 1)
	_check(await _chain_attempt(false), "Łańcuch: po zabiciu doskok do wroga z boku i trafienie")
	_check(not await _chain_attempt(true), "Łańcuch nie skacze przez ścianę")
	# Okno łańcucha mija.
	var guard: GuardEnemy = await _tough_guard(Vector3(0, 0, -2))
	_set_health(guard, 0.01)
	_reset_player()
	await _press(&"fire")
	await _physics_frames(5)
	_check(_katana.has_chain(), "zabicie cięciem otwiera okno łańcucha")
	await _physics_frames(int(MeleeWeapon.CHAIN_WINDOW * 60.0) + 5)
	_check(not _katana.has_chain(), "okno łańcucha mija")
	guard.queue_free()
	Inventory.reset()
	await _physics_frames(10)


## Zabija strażnika przed graczem, potem jedno kliknięcie; true = gracz doskoczył do drugiego i go trafił.
func _chain_attempt(with_wall: bool) -> bool:
	var first: GuardEnemy = await _tough_guard(Vector3(0, 0, -2))
	var side := Vector3(sin(deg_to_rad(-60.0)), 0.0, -cos(deg_to_rad(60.0))) * 9.0
	var second: GuardEnemy = await _tough_guard(side)
	var wall: StaticBody3D = _build_box(side * 0.5 + Vector3(0, 1.5, 0), Vector3(1.5, 3, 1.5)) if with_wall else null
	await _physics_frames(2)
	_set_health(first, 0.01)
	_reset_player()
	await _press(&"fire")
	await _physics_frames(int(_katana.data.attack_interval * 60.0) + 2)
	var killed: bool = not first.is_alive()
	var start: Vector3 = _player.global_position
	await _press(&"fire")
	await _physics_frames(40)
	var moved: float = _player.global_position.distance_to(start)
	var hit: bool = second.get_health_ratio() < 1.0
	var facing: float = rad_to_deg((-_player.camera.global_basis.z).angle_to(second.get_aim_point() - _player.camera.global_position))
	print("    łańcuch: zabity %s, przesunięcie %.1f m, trafiony %s, kąt do celu %.0f°" % [killed, moved, hit, facing])
	first.queue_free()
	second.queue_free()
	if wall != null:
		wall.queue_free()
	await _physics_frames(10)
	return killed and moved > 5.0 and hit and facing < 30.0


## Strażnik z dużą pulą zdrowia (cięcie go nie zabija), zamrożony, zwrócony do gracza.
func _tough_guard(pos: Vector3) -> GuardEnemy:
	var guard := GUARD_SCENE.instantiate() as GuardEnemy
	guard.position = pos
	guard.respawn_time = 0.0
	guard.max_health = 1000.0
	add_child(guard)
	guard.look_at(Vector3(0, 0, 0))
	guard.rotate_y(PI)
	await _physics_frames(3)
	guard.set_physics_process(false)
	return guard


func _set_health(enemy: Enemy, ratio: float) -> void:
	var health := enemy.get("_health") as HealthComponent
	health.health = health.max_health * ratio


func _reset_player() -> void:
	_player.global_position = Vector3(0, 0.05, 0)
	_player.velocity = Vector3.ZERO
	_player.set_view_angles(0.0, deg_to_rad(-12.0))


func _give_skill(id: StringName, level: int) -> void:
	Inventory.skills[String(id)] = level


## Krótkie kliknięcie (2 klatki: wciśnięcie dociera do broni w następnej klatce fizyki).
func _press(action: StringName) -> void:
	Input.action_press(action)
	await _physics_frames(2)
	Input.action_release(action)


func _build_box(center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = center
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	return body


func _physics_frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		print("  FAIL ", label)
		_failures += 1
