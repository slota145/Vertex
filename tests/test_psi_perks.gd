extends Node
## Test perków progu II psioniki: Telekineza (chwyt pod celownikiem, trzymanie przed graczem, rzut w ścianę,
## we wroga i z dachu, za ciężki mech, brak celu, trzymanie przyciskiem slotu), Wabik (postawienie, wróg za
## ścianą walczy z iluzją, a nie z graczem, koniec po czasie) i Bariera kinetyczna (łapie pociski z przodu,
## odsyła je strzelcowi z mnożnikiem, nie łapie z tyłu, limit czasu i zużycie energii).
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")
const MECH_SCENE: PackedScene = preload("res://scenes/enemies/mech.tscn")
const LEDGE_HEIGHT: float = 12.0
const LEDGE_X: float = 45.0

var _failures: int = 0
var _player: Player
var _psi: PsiAbilities


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	_build_box(Vector3(0, -0.5, 0), Vector3(160, 1, 160))
	_build_box(Vector3(LEDGE_X, LEDGE_HEIGHT * 0.5, 0), Vector3(8, LEDGE_HEIGHT, 8))
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	await _physics_frames(5)
	_psi = _player.psi
	_player.health.max_health = 100000.0
	_player.health.reset()

	await _test_telekinesis()
	await _test_telekinesis_ledge()
	await _test_telekinesis_slot()
	await _test_decoy()
	await _test_barrier()

	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	await _physics_frames(30)
	if _failures == 0:
		print("TESTS PASSED")
	else:
		print("TESTS FAILED: %d" % _failures)
	get_tree().quit(_failures)


func _test_telekinesis() -> void:
	_give_skill(PsiAbilities.TELEKINESIS, 2)
	_reset_player(Vector3.ZERO)
	var data: PsiData = _psi.get_data()
	_aim_at(Vector3(20, 1.2, -6))
	_check(_psi.get_block_reason(PsiAbilities.TELEKINESIS) == "brak celu pod celownikiem", "Telekineza: brak celu")
	var mech := MECH_SCENE.instantiate() as MechEnemy
	mech.position = Vector3(0, 0, -14)
	add_child(mech)
	await _physics_frames(3)
	mech.set_physics_process(false)
	_aim_at(mech.get_aim_point())
	var energy: float = _psi.energy
	_check(_psi.get_block_reason(PsiAbilities.TELEKINESIS) == "za ciężki" and not _psi.use(PsiAbilities.TELEKINESIS)
			and is_equal_approx(_psi.energy, energy), "Telekineza: mech jest za ciężki, energia bez zmian")
	mech.queue_free()
	await _physics_frames(5)

	# Chwyt, trzymanie przed graczem i rzut w ścianę.
	var wall: StaticBody3D = _build_box(Vector3(0, 2, -17), Vector3(10, 4, 1))
	var guard: GuardEnemy = await _spawn_guard(Vector3(0, 0, -8))
	_aim_at(guard.get_aim_point())
	_check(_psi.use(PsiAbilities.TELEKINESIS) and guard.is_held(), "Telekineza: wróg pod celownikiem złapany")
	_check(is_equal_approx(_psi.energy, data.max_energy - data.tk_cost), "chwyt kosztuje energię")
	await _physics_frames(45)
	var camera: Camera3D = _player.camera
	var hold: Vector3 = camera.global_position - camera.global_basis.z * data.tk_hold_distance + Vector3.UP * data.tk_hold_lift
	_check(guard.get_aim_point().distance_to(hold) < 1.0, "trzymany wróg wisi przed graczem (%.2f m)" % guard.get_aim_point().distance_to(hold))
	_check(_psi.energy < data.max_energy - data.tk_cost - 5.0, "trzymanie zużywa energię (%.0f)" % _psi.energy)
	_check(_psi.get_active() == PsiAbilities.TELEKINESIS, "telekineza trwa")
	_psi.release_active()
	_check(guard.is_thrown() and not guard.is_held() and _psi.get_active() == &"", "puszczenie rzuca wroga")
	_check(_psi.get_cooldown_left(PsiAbilities.TELEKINESIS) > 0.0, "po rzucie odnowienie")
	await _physics_frames(60)
	_check(guard.get_health_ratio() < 1.0, "uderzenie w ścianę rani (%.0f%%)" % (guard.get_health_ratio() * 100.0))
	guard.queue_free()
	wall.queue_free()
	await _physics_frames(5)

	# Rzut we wroga: obaj obrywają.
	_psi.reset()
	var thrown: GuardEnemy = await _spawn_guard(Vector3(0, 0, -6))
	var target: GuardEnemy = await _spawn_guard(Vector3(0, 0, -13))
	# Cel stoi w miejscu (AI wyłączone), żeby nie zszedł z linii rzutu.
	target.set_physics_process(false)
	_aim_at(thrown.get_aim_point())
	_psi.use(PsiAbilities.TELEKINESIS)
	await _physics_frames(30)
	_aim_at(target.get_aim_point() + Vector3.DOWN * 0.3)
	await _physics_frames(10)
	_psi.release_active()
	await _physics_frames(60)
	_check(thrown.get_health_ratio() < 1.0 and target.get_health_ratio() < 1.0,
			"rzut we wroga rani obu (%.0f%% / %.0f%%)" % [thrown.get_health_ratio() * 100.0, target.get_health_ratio() * 100.0])
	thrown.queue_free()
	target.queue_free()
	await _physics_frames(5)


func _test_telekinesis_ledge() -> void:
	_psi.reset()
	_reset_player(Vector3(LEDGE_X, LEDGE_HEIGHT + 0.05, 2.5))
	var guard: GuardEnemy = await _spawn_guard(Vector3(LEDGE_X, LEDGE_HEIGHT, -1.5))
	_aim_at(guard.get_aim_point())
	_psi.use(PsiAbilities.TELEKINESIS)
	await _physics_frames(20)
	_psi.release_active()
	await _physics_frames(150)
	_check(not guard.is_alive(), "rzut z dachu: wróg spada i się rozbija")
	guard.queue_free()
	await _physics_frames(5)


func _test_telekinesis_slot() -> void:
	_psi.reset()
	_reset_player(Vector3.ZERO)
	Inventory.ability_slots[0] = String(PsiAbilities.TELEKINESIS)
	var guard: GuardEnemy = await _spawn_guard(Vector3(0, 0, -7))
	_aim_at(guard.get_aim_point())
	Input.action_press(&"ability_1")
	await _physics_frames(25)
	_check(guard.is_held() and _psi.get_active() == PsiAbilities.TELEKINESIS, "trzymanie przycisku slotu trzyma wroga")
	Input.action_release(&"ability_1")
	await _physics_frames(3)
	_check(not guard.is_held() and _psi.get_active() == &"", "puszczenie przycisku rzuca")
	guard.queue_free()
	Inventory.reset()
	await _physics_frames(10)


func _test_decoy() -> void:
	_give_skill(PsiAbilities.DECOY, 1)
	_psi.reset()
	_reset_player(Vector3.ZERO)
	_build_box(Vector3(0, 2, -8), Vector3(10, 4, 1))
	var guard: GuardEnemy = await _spawn_guard(Vector3(0, 0, -16), true)
	await _physics_frames(30)
	_check(not guard.is_alert, "strażnik za ścianą nie widzi gracza")
	_aim_at(Vector3(9, 0, -12))
	_check(_psi.use(PsiAbilities.DECOY), "Wabik użyty")
	var decoy: PsiDecoy = _psi.get_decoy()
	_check(decoy != null and decoy.global_position.distance_to(Vector3(9, 0, -12)) < 1.5,
			"wabik stoi tam, gdzie patrzył gracz (%s)" % (str(decoy.global_position) if decoy != null else "brak"))
	var hp: float = _player.health.health + _player.shield.shield
	var targeted: bool = false
	for i: int in 240:
		await _physics_frames(1)
		targeted = targeted or guard.is_targeting_decoy()
	_check(targeted and guard.is_alert, "strażnik walczy z wabikiem")
	_check(decoy != null and is_instance_valid(decoy) and decoy.health < _psi.get_data().decoy_health,
			"strażnik strzela w wabika (%.0f)" % (decoy.health if decoy != null and is_instance_valid(decoy) else -1.0))
	_check(is_equal_approx(_player.health.health + _player.shield.shield, hp), "gracz nie oberwał")
	await _physics_frames(int(Inventory.get_skill_value(PsiAbilities.DECOY) * 60.0))
	_check(_psi.get_decoy() == null, "wabik znika po czasie")
	guard.queue_free()
	Inventory.reset()
	await _physics_frames(10)


func _test_barrier() -> void:
	_give_skill(PsiAbilities.BARRIER, 3)
	_psi.reset()
	_reset_player(Vector3(-30, 0.05, 0))
	var data: PsiData = _psi.get_data()
	var shooter: GuardEnemy = await _spawn_guard(Vector3(-30, 0, -10))
	var behind: GuardEnemy = await _spawn_guard(Vector3(-30, 0, 10))
	shooter.set("_player", _player)
	behind.set("_player", _player)
	_aim_at(shooter.get_aim_point())
	_check(_psi.use(PsiAbilities.BARRIER) and _psi.get_active() == PsiAbilities.BARRIER, "Bariera włączona")
	await _physics_frames(2)
	var hp: float = _player.health.health + _player.shield.shield
	for i: int in 3:
		shooter.call(&"_shoot")
	_check(_psi.get_caught_count() == 3 and is_equal_approx(_player.health.health + _player.shield.shield, hp),
			"bariera łapie pociski z przodu (%d)" % _psi.get_caught_count())
	behind.call(&"_shoot")
	_check(_psi.get_caught_count() == 3 and _player.health.health + _player.shield.shield < hp,
			"pocisk z tyłu przechodzi")
	var before: float = shooter.get_health_ratio()
	_psi.release_active()
	var lost: float = (before - shooter.get_health_ratio()) * shooter.max_health
	_check(_psi.get_caught_count() == 0 and lost > 0.0, "puszczenie odsyła pociski do strzelca (%.0f)" % lost)
	_check(lost >= shooter.shot_damage * 3.0 * 2.0 * 0.5, "odesłane pociski ×2 na poz. 3")
	# Limit czasu i zużycie energii.
	_psi.reset()
	_psi.use(PsiAbilities.BARRIER)
	await _physics_frames(60)
	_check(_psi.energy < data.max_energy - data.barrier_cost - 5.0, "bariera zużywa energię")
	await _physics_frames(int(data.barrier_max_time * 60.0))
	_check(_psi.get_active() == &"", "bariera gaśnie po limicie czasu")
	shooter.queue_free()
	behind.queue_free()
	Inventory.reset()
	await _physics_frames(10)


## Strażnik bez broni (nie strzela do gracza), zwrócony do niego. `armed` = zwykły strażnik.
func _spawn_guard(pos: Vector3, armed: bool = false) -> GuardEnemy:
	var guard := GUARD_SCENE.instantiate() as GuardEnemy
	guard.position = pos
	guard.respawn_time = 0.0
	add_child(guard)
	var look := Vector3(_player.global_position.x, pos.y, _player.global_position.z)
	if look.distance_to(pos) > 0.1:
		guard.look_at(look)
	await _physics_frames(3)
	if not armed:
		guard.is_armed = false
	return guard


func _reset_player(pos: Vector3) -> void:
	_player.global_position = pos + Vector3(0, 0.05, 0)
	_player.velocity = Vector3.ZERO


func _aim_at(point: Vector3) -> void:
	var dir: Vector3 = point - _player.camera.global_position
	_player.set_view_angles(atan2(-dir.x, -dir.z), atan2(dir.y, Vector2(dir.x, dir.z).length()))


func _give_skill(id: StringName, level: int) -> void:
	Inventory.skills[String(id)] = level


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
