extends Node
## Test psioniki i mobilności (etap 1, część 2): sloty zdolności (auto, zamiana, zapis, reset),
## psi-energia (koszt, odnowienie, brak energii, odnowa, premia za zabicie), Psi-pchnięcie (odrzut w stożku,
## oszołomienie, zrzucenie z krawędzi), Skok antygrawitacyjny, Zakrzywienie światła, Dłuższe linki,
## Dash gazem i Wślizg.
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")
const SAVE_PATH: String = "user://test_psi_save.json"
## Podest do zrzucania wrogów z krawędzi.
const LEDGE_HEIGHT: float = 12.0

var _failures: int = 0
var _player: Player
## Gaz tuż przed i tuż po drugim wciśnięciu (dash).
var _gas_before_dash: float = 0.0
var _gas_after_dash: float = 0.0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	_test_slots()
	_build_world()
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	await _physics_frames(5)
	await _test_energy()
	await _test_push()
	await _test_push_off_ledge()
	await _test_antigrav()
	_test_light_bend()
	_test_long_rope()
	await _test_gas_dash()
	await _test_slide()
	Inventory.reset()

	if _failures == 0:
		print("TESTS PASSED")
		get_tree().quit(0)
	else:
		print("TESTS FAILED: %d" % _failures)
		get_tree().quit(1)


func _test_slots() -> void:
	Inventory.add_xp(Inventory.get_skill_tree().get_total_for(10))
	_check(Inventory.get_ability(0) == &"" and Inventory.get_ability(1) == &"", "puste sloty na start")
	Inventory.buy_skill(&"psi_light_bend")
	_check(Inventory.get_ability(0) == &"", "pasywny perk nie trafia do slotu")
	Inventory.buy_skill(&"psi_push")
	_check(Inventory.get_ability(0) == &"psi_push", "pierwsza aktywna zdolność trafia do slotu 1")
	Inventory.buy_skill(&"psi_push")
	_check(Inventory.get_ability(1) == &"", "kolejny poziom nie zajmuje drugiego slotu")
	Inventory.buy_skill(&"psi_antigrav_jump")
	_check(Inventory.get_ability(1) == &"psi_antigrav_jump", "druga zdolność do slotu 2")
	_check(Inventory.set_ability(0, &"psi_antigrav_jump") and Inventory.get_ability(0) == &"psi_antigrav_jump"
			and Inventory.get_ability(1) == &"psi_push", "przypisanie do zajętego slotu zamienia miejscami")
	_check(not Inventory.set_ability(0, &"psi_light_bend"), "pasywnego perku nie da się włożyć do slotu")
	_check(not Inventory.set_ability(1, &"psi_black_hole"), "niewykupionej zdolności nie da się włożyć do slotu")
	var old_path: String = Inventory.save_path
	Inventory.save_path = SAVE_PATH
	Inventory.save_game()
	Inventory.reset()
	Inventory.load_game()
	_check(Inventory.get_ability(0) == &"psi_antigrav_jump" and Inventory.get_ability(1) == &"psi_push",
			"zapis: sloty zdolności")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	Inventory.save_path = old_path
	Inventory.stash_credits = Inventory.get_respec_price()
	Inventory.respec()
	_check(Inventory.get_ability(0) == &"" and Inventory.get_ability(1) == &"", "reset punktów czyści sloty")
	Inventory.reset()


func _test_energy() -> void:
	var psi: PsiAbilities = _player.psi
	var data: PsiData = psi.get_data()
	_check(not psi.use_slot(0), "pusty slot nic nie robi")
	_give(&"psi_push", 1)
	Inventory.set_ability(0, &"psi_push")
	_check(psi.has_abilities(), "zdolność w slocie")
	psi.reset()
	_player.set_view_angles(0.0, 0.0)
	Input.action_press(&"ability_1")
	await _physics_frames(1)
	Input.action_release(&"ability_1")
	await _physics_frames(1)
	_check(is_equal_approx(psi.energy, data.max_energy - data.push_cost), "akcja ability_1 używa slotu 1 i kosztuje energię")
	_check(not psi.use(&"psi_push") and psi.get_block_reason(&"psi_push") == "odnawia się", "odnowienie blokuje")
	await _physics_frames(int(data.push_cooldown * 60.0) + 2)
	psi.energy = data.push_cost - 1.0
	_check(psi.get_block_reason(&"psi_push") == "za mało psi-energii", "brak energii blokuje")
	var before: float = psi.energy
	await _physics_frames(30)
	_check(psi.energy > before, "energia się odnawia")
	var guard: GuardEnemy = _spawn_guard(Vector3(20, 0, 20))
	await _physics_frames(3)
	before = psi.energy
	EventBus.enemy_killed.emit(guard, _player)
	_check(is_equal_approx(psi.energy, minf(data.max_energy, before + data.kill_bonus)), "zabicie daje psi-energię")
	guard.queue_free()
	psi.reset()
	Inventory.reset()


func _test_push() -> void:
	var psi: PsiAbilities = _player.psi
	_give(&"psi_push", 1)
	_player.global_position = Vector3(0, 0, 0)
	_player.set_view_angles(0.0, 0.0)
	var front: GuardEnemy = _spawn_guard(Vector3(0, 0, -5))
	var back: GuardEnemy = _spawn_guard(Vector3(0, 0, 5))
	var far: GuardEnemy = _spawn_guard(Vector3(0, 0, -20))
	await _physics_frames(10)
	var front_z: float = front.global_position.z
	_check(psi.use(&"psi_push"), "Psi-pchnięcie użyte")
	await _physics_frames(1)
	_check(front.is_stunned(), "wróg przed graczem oszołomiony")
	_check(front.get_health_ratio() < 1.0, "fala rani")
	_check(not back.is_stunned() and is_equal_approx(back.get_health_ratio(), 1.0), "wróg za plecami nietknięty")
	_check(not far.is_stunned(), "wróg poza zasięgiem nietknięty")
	await _physics_frames(30)
	_check(front.global_position.z < front_z - 3.0, "wróg odrzucony (%.1f m)" % (front_z - front.global_position.z))
	await _physics_frames(80)
	_check(not front.is_stunned() and front.is_alive(), "oszołomienie mija")
	for guard: GuardEnemy in [front, back, far]:
		guard.queue_free()
	psi.reset()
	Inventory.reset()
	await _physics_frames(5)


func _test_push_off_ledge() -> void:
	var psi: PsiAbilities = _player.psi
	_give(&"psi_push", 3)
	# Podest 12 m: gracz i wróg na nim, za wrogiem krawędź.
	_player.global_position = Vector3(40, LEDGE_HEIGHT, 0)
	_player.velocity = Vector3.ZERO
	_player.set_view_angles(0.0, 0.0)
	var guard: GuardEnemy = _spawn_guard(Vector3(40, LEDGE_HEIGHT, -3.5))
	await _physics_frames(15)
	_check(guard.is_on_floor(), "wróg stoi na podeście")
	var killed: Array[Node3D] = []
	var on_kill := func(enemy: Node3D, _killer: Node) -> void: killed.append(enemy)
	EventBus.enemy_killed.connect(on_kill)
	psi.use(&"psi_push")
	await _physics_frames(150)
	EventBus.enemy_killed.disconnect(on_kill)
	_check(killed.has(guard) and not guard.is_alive(), "zrzucony z krawędzi wróg się rozbija")
	guard.queue_free()
	_player.global_position = Vector3.ZERO
	psi.reset()
	Inventory.reset()
	await _physics_frames(30)


func _test_antigrav() -> void:
	var psi: PsiAbilities = _player.psi
	_give(&"psi_antigrav_jump", 1)
	_player.global_position = Vector3(0, 0, 10)
	_player.velocity = Vector3.ZERO
	await _physics_frames(10)
	var start_y: float = _player.global_position.y
	psi.use(&"psi_antigrav_jump")
	var top: float = start_y
	for i: int in 90:
		await _physics_frames(1)
		top = maxf(top, _player.global_position.y)
	_check(top - start_y > 4.5, "Skok antygrawitacyjny: %.1f m w górę" % (top - start_y))
	_check(top - start_y > _player.jump_velocity * _player.jump_velocity / (2.0 * _player.gravity) * 3.0,
			"dużo wyżej niż zwykły skok")
	psi.reset()
	Inventory.reset()
	await _physics_frames(40)


func _test_light_bend() -> void:
	var guard := GUARD_SCENE.instantiate() as GuardEnemy
	_check(is_equal_approx(guard.get_sight_range(), guard.sight_range), "bez perku pełny zasięg wykrycia")
	_give(&"psi_light_bend", 2)
	_check(is_equal_approx(guard.get_sight_range(), guard.sight_range * 0.6), "Zakrzywienie światła poz. 2: −40%")
	guard.free()
	Inventory.reset()


func _test_long_rope() -> void:
	var base: float = _player.hook_left.max_range
	_give(&"mob_long_rope", 3)
	Inventory.skills_changed.emit()
	_check(is_equal_approx(_player.hook_left.max_range, base * 1.45) and is_equal_approx(_player.hook_right.max_range,
			base * 1.45), "Dłuższe linki poz. 3: +45% zasięgu")
	Inventory.reset()
	_check(is_equal_approx(_player.hook_left.max_range, base), "reset przywraca zasięg linek")


func _test_gas_dash() -> void:
	_check(await _dash_speed() < 10.0, "bez perku podwójny gaz nie daje zrywu")
	_give(&"mob_gas_dash", 1)
	var speed: float = await _dash_speed()
	_check(speed >= 17.0, "Dash gazem: zryw %.1f m/s" % speed)
	_check(_gas_before_dash - _gas_after_dash >= _player.dash_gas_cost - 1.0, "dash kosztuje gaz (%.0f)" % (_gas_before_dash - _gas_after_dash))
	Inventory.reset()


## Skok + szybkie drugie wciśnięcie gazu patrząc wprost; zwraca prędkość poziomą tuż po nim.
func _dash_speed() -> float:
	_player.global_position = Vector3(-30, 0, 0)
	_player.velocity = Vector3.ZERO
	_player.set_view_angles(0.0, 0.0)
	await _physics_frames(20)
	_player.gas = _player.gas_max
	await _press(&"jump")
	await _physics_frames(4)
	_gas_before_dash = _player.gas
	await _press(&"jump")
	await _physics_frames(1)
	_gas_after_dash = _player.gas
	var speed: float = Vector2(_player.velocity.x, _player.velocity.z).length()
	await _physics_frames(60)
	return speed


func _test_slide() -> void:
	var plain: float = await _speed_after_crouch()
	_check(not _player.is_sliding() and plain < _player.crouch_speed + 0.5, "bez perku kucanie w biegu hamuje (%.1f m/s)" % plain)
	_give(&"mob_slide", 2)
	var slid: float = await _speed_after_crouch()
	_check(slid > _player.sprint_speed * 0.8, "Wślizg zachowuje pęd (%.1f m/s po 0,4 s)" % slid)
	await _physics_frames(60)
	_check(not _player.is_sliding(), "wślizg kończy się po czasie")
	Input.action_release(&"crouch")
	Inventory.reset()
	await _physics_frames(20)


## Rozpęd sprintem, kucnięcie i prędkość pozioma po 0,4 s (kucanie zostaje wciśnięte).
func _speed_after_crouch() -> float:
	Input.action_release(&"crouch")
	_player.global_position = Vector3(0, 0, 25)
	_player.velocity = Vector3.ZERO
	_player.set_view_angles(0.0, 0.0)
	await _physics_frames(20)
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await _physics_frames(50)
	Input.action_press(&"crouch")
	await _physics_frames(24)
	var speed: float = Vector2(_player.velocity.x, _player.velocity.z).length()
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	return speed


func _give(id: StringName, level: int) -> void:
	Inventory.skills[String(id)] = level


func _spawn_guard(pos: Vector3) -> GuardEnemy:
	var guard := GUARD_SCENE.instantiate() as GuardEnemy
	guard.position = pos
	guard.rotation.y = 0.0 if pos.z < _player.global_position.z else PI
	guard.respawn_time = 0.0
	add_child(guard)
	guard.set_physics_process(true)
	return guard


func _press(action: StringName) -> void:
	Input.action_press(action)
	await _physics_frames(1)
	Input.action_release(action)


func _build_world() -> void:
	_add_box(Vector3(160, 1, 160), Vector3(0, -0.5, 0))
	# Podest o krawędzi 5 m przed graczem (z = -5).
	_add_box(Vector3(10, LEDGE_HEIGHT, 10), Vector3(40, LEDGE_HEIGHT * 0.5, 0))


func _add_box(size: Vector3, center: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = center
	body.add_child(shape)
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
