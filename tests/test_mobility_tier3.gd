extends Node
## Test perków progu III mobilności: Jetpack (gaz bez linek unosi i skręca WASD, z linką jak dotąd, mniejsze
## zużycie na wyższym poziomie), Hak w wroga — przyciąganie (hak rani, lekki wróg ląduje pod nogami
## oszołomiony, ciężka maszyna tylko obrywa), abordaż (z kataną gracz leci do wroga, dolot = cięcie)
## i Jazda na maszynie (dron jako ruchoma kotwica: szarpie, nie strzela, linka zrywa się po czasie).
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")
const TURRET_SCENE: PackedScene = preload("res://scenes/enemies/turret.tscn")
const DRONE_SCENE: PackedScene = preload("res://scenes/enemies/drone.tscn")
const MECH_SCENE: PackedScene = preload("res://scenes/enemies/mech.tscn")

var _failures: int = 0
var _player: Player
var _combat: HookCombat
var _boarded: int = 0
var _ride_snapped: bool = false


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	_build_box(Vector3(0, -0.5, 0), Vector3(240, 1, 240))
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	await _physics_frames(5)
	_combat = _player.hook_combat
	_player.health.max_health = 100000.0
	_player.health.reset()
	_combat.boarded.connect(func(_enemy: Enemy) -> void: _boarded += 1)
	_combat.ride_ended.connect(func(_enemy: Enemy, snapped: bool) -> void: _ride_snapped = snapped)

	await _test_jetpack()
	await _test_hook_pull()
	await _test_board()
	await _test_ride()

	for action: StringName in [&"grapple_left", &"grapple_right", &"jump", &"move_right"]:
		Input.action_release(action)
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	await _physics_frames(90)
	if _failures == 0:
		print("TESTS PASSED")
	else:
		print("TESTS FAILED: %d" % _failures)
	get_tree().quit(_failures)


func _test_jetpack() -> void:
	# Bez perku: gaz w powietrzu = ciąg w kierunku patrzenia, grawitacja dalej ciągnie w dół.
	_air_start(Vector3(0, 20, 0))
	Input.action_press("jump")
	await _physics_frames(30)
	_check(_player.is_boosting and not _player.is_jetpacking and _player.velocity.z < -5.0 and _player.velocity.y < 0.0,
			"Jetpack: bez perku gaz pcha w kierunku wzroku (%s)" % _player.velocity)
	Input.action_release("jump")
	await _land()

	_give_skill(&"mob_jetpack", 1)
	_air_start(Vector3(0, 20, 0))
	var start_y: float = _player.global_position.y
	var gas_before: float = _player.gas
	Input.action_press("jump")
	await _physics_frames(60)
	_check(_player.is_jetpacking, "z perkiem gaz bez linek = jetpack")
	_check(_player.global_position.y > start_y + 2.0 and _player.velocity.y > 3.0,
			"jetpack unosi w górę (%.2f m, %.1f m/s)" % [_player.global_position.y - start_y, _player.velocity.y])
	_check(absf(_player.velocity.z) < 1.0, "bez klawiszy ruchu jetpack nie pcha do przodu (%.2f)" % _player.velocity.z)
	var used_l1: float = gas_before - _player.gas
	Input.action_press("move_right")
	await _physics_frames(30)
	Input.action_release("move_right")
	_check(_player.velocity.x > 4.0, "klawisze ruchu sterują lotem w poziomie (%.1f m/s)" % _player.velocity.x)
	Input.action_release("jump")
	await _land()
	_give_skill(&"mob_jetpack", 3)
	_air_start(Vector3(0, 20, 0))
	gas_before = _player.gas
	Input.action_press("jump")
	await _physics_frames(60)
	Input.action_release("jump")
	var used_l3: float = gas_before - _player.gas
	_check(used_l3 < used_l1 * 0.8, "poz. 3 zużywa mniej gazu (%.1f < %.1f)" % [used_l3, used_l1])
	await _land()

	# Z linką gaz działa jak dotąd (lot po prostej do kotwicy).
	var wall: StaticBody3D = _build_box(Vector3(0, 20, -25), Vector3(60, 40, 1))
	await _physics_frames(3)
	_air_start(Vector3(0, 12, 0))
	await _physics_frames(2)
	Input.action_press("grapple_left")
	await _physics_frames(12)
	_check(_player.hook_left.is_attached(), "linka zaczepiona")
	Input.action_press("jump")
	await _physics_frames(10)
	_check(_player.is_boosting and not _player.is_jetpacking, "z linką gaz to lot do kotwicy, nie jetpack")
	Input.action_release("jump")
	Input.action_release("grapple_left")
	wall.queue_free()
	await _land()
	Inventory.skills.erase("mob_jetpack")


func _test_hook_pull() -> void:
	_reset_player(Vector3.ZERO)
	var guard: GuardEnemy = await _spawn_guard(Vector3(0, 0, -16))
	_aim_hook(_player.hook_left, guard.get_aim_point())
	await _physics_frames(2)
	_check(_player.hook_left.target_enemy == null, "Hak w wroga: bez perku linka nie łapie wroga")
	_give_skill(&"mob_hook_pull", 1)
	await _physics_frames(2)
	_check(_player.hook_left.target_enemy == guard and _combat.get_mode(guard) == HookCombat.Mode.PULL,
			"z perkiem i bronią palną: cel = wróg, tryb przyciągania")
	await _fire_hook(&"grapple_left")
	_check(guard.get_health() <= guard.max_health - 19.0, "hak rani wroga (%.0f)" % guard.get_health())
	await _physics_frames(70)
	var dist: float = guard.global_position.distance_to(_player.global_position)
	_check(dist < 4.0, "lekki wróg przyciągnięty pod nogi (%.2f m)" % dist)
	_check(guard.is_stunned(), "przyciągnięty wróg oszołomiony")
	_check(not _player.hook_left.is_attached() and _combat.get_pulled() == null, "po przyciągnięciu linka wraca")
	_check(_player.global_position.distance_to(Vector3.ZERO) < 1.0, "gracza linka nie ciągnie do wroga")
	guard.queue_free()
	await _physics_frames(30)

	# Ciężka maszyna tylko obrywa.
	var turret := TURRET_SCENE.instantiate() as TurretEnemy
	turret.position = Vector3(0, 0, -14)
	turret.respawn_time = 0.0
	add_child(turret)
	await _physics_frames(3)
	turret.is_armed = false
	_aim_hook(_player.hook_left, turret.get_aim_point())
	await _physics_frames(2)
	_check(_player.hook_left.target_enemy == turret and _combat.get_mode(turret) == HookCombat.Mode.HIT,
			"wieżyczka: tryb samego trafienia")
	await _fire_hook(&"grapple_left")
	await _physics_frames(10)
	_check(turret.get_health_ratio() < 1.0 and turret.global_position.distance_to(Vector3(0, 0, -14)) < 0.01
			and not _player.hook_left.is_attached(), "ciężka maszyna obrywa, nie rusza się, linka wraca")
	turret.queue_free()
	# Z kataną bez abordażu: tylko trafienie.
	_player.switch_weapon(1)
	await _physics_frames(5)
	var other: GuardEnemy = await _spawn_guard(Vector3(0, 0, -12))
	_check(_combat.get_mode(other) == HookCombat.Mode.HIT, "z kataną bez abordażu: tylko trafienie")
	var mech := MECH_SCENE.instantiate() as MechEnemy
	mech.position = Vector3(40, 0, 40)
	add_child(mech)
	await _physics_frames(3)
	mech.set_physics_process(false)
	_player.switch_weapon(0)
	await _physics_frames(5)
	_check(_combat.get_mode(mech) == HookCombat.Mode.HIT, "mech bez Jazdy na maszynie: tylko trafienie")
	_give_skill(&"mob_ride", 1)
	_check(_combat.get_mode(mech) == HookCombat.Mode.RIDE and mech.can_be_ridden(), "mech z Jazdą: ruchoma kotwica")
	Inventory.skills.erase("mob_ride")
	mech.queue_free()
	other.queue_free()
	await _physics_frames(5)


func _test_board() -> void:
	_reset_player(Vector3.ZERO)
	_give_skill(&"mob_hook_board", 2)
	_player.switch_weapon(1)
	await _physics_frames(10)
	var guard: GuardEnemy = await _spawn_guard(Vector3(3, 0, -20))
	guard.set_physics_process(false)
	_aim_hook(_player.hook_right, guard.get_aim_point())
	await _physics_frames(2)
	_check(_combat.get_mode(guard) == HookCombat.Mode.BOARD and _player.hook_right.target_enemy == guard,
			"Abordaż: z kataną cel = wróg")
	var health: float = guard.get_health()
	var hook_damage: float = Inventory.get_skill_value(&"mob_hook_pull")
	await _fire_hook(&"grapple_right")
	for i: int in 90:
		await _physics_frames(1)
		if _boarded > 0 and not _player.katana.is_boarding():
			break
	await _physics_frames(3)
	var dist: float = _player.camera.global_position.distance_to(guard.get_aim_point())
	_check(_boarded == 1 and dist < 3.0, "gracz doleciał do wroga (%.2f m)" % dist)
	var cut: float = health - hook_damage - guard.get_health() if guard.is_alive() else health
	_check(cut >= _player.katana.data.damage * 2.0 * 0.99 or not guard.is_alive(),
			"dolot kończy się cięciem ×2 (%.0f obrażeń)" % cut)
	guard.queue_free()
	_player.switch_weapon(0)
	Inventory.skills.erase("mob_hook_board")
	await _physics_frames(30)


func _test_ride() -> void:
	_reset_player(Vector3.ZERO)
	_give_skill(&"mob_ride", 1)
	await _physics_frames(10)
	var drone := DRONE_SCENE.instantiate() as DroneEnemy
	drone.position = Vector3(0, 9, -14)
	drone.respawn_time = 0.0
	add_child(drone)
	await _physics_frames(3)
	_aim_hook(_player.hook_left, drone.get_aim_point())
	await _physics_frames(2)
	_check(_combat.get_mode(drone) == HookCombat.Mode.RIDE and _player.hook_left.target_enemy == drone,
			"Jazda: z perkiem dron jest ruchomą kotwicą (przed przyciąganiem)")
	var hp: float = _player.health.health + _player.shield.shield
	await _fire_hook(&"grapple_left")
	_check(_combat.get_ridden() == drone and drone.is_ridden(), "linka zaczepiona o drona")
	var from: Vector3 = drone.global_position
	await _physics_frames(120)
	_check(drone.global_position.distance_to(from) > 1.5, "dron szarpie (%.1f m)" % drone.global_position.distance_to(from))
	_check(_player.hook_left.is_attached() and _player.hook_left.anchor.distance_to(drone.global_position) < 1.0,
			"kotwica jedzie z dronem")
	_check(is_equal_approx(_player.health.health + _player.shield.shield, hp), "dron nie strzela do gracza na lince")
	await _physics_frames(roundi(Inventory.get_skill_value(&"mob_ride") * 60.0) - 120 + 10)
	_check(_combat.get_ridden() == null and not drone.is_ridden() and not _player.hook_left.is_attached() and _ride_snapped,
			"linka zrywa się po czasie z perku")
	Input.action_release("grapple_left")
	drone.queue_free()
	Inventory.skills.erase("mob_ride")
	Inventory.skills.erase("mob_hook_pull")
	await _physics_frames(10)


## Hak `hook` celuje w punkt (linka patrzy o `aim_angle_deg` w bok od środka ekranu).
func _aim_hook(hook: GrappleHook, point: Vector3) -> void:
	var want: Vector3 = (point - _player.camera.global_position).normalized()
	var yaw: float = atan2(-want.x, -want.z)
	var pitch: float = asin(want.y)
	# Linka patrzy w bok od środka ekranu (w układzie kamery), więc poprawiamy widok kilka razy.
	for i: int in 8:
		_player.set_view_angles(yaw, pitch)
		var dir: Vector3 = hook.get_aim_direction()
		yaw += wrapf(atan2(-want.x, -want.z) - atan2(-dir.x, -dir.z), -PI, PI)
		pitch += asin(want.y) - asin(dir.y)
	_player.set_view_angles(yaw, pitch)


func _fire_hook(action: StringName) -> void:
	Input.action_release(action)
	await _physics_frames(2)
	Input.action_press(action)
	for i: int in 20:
		await _physics_frames(1)
		var hook: GrappleHook = _player.hook_left if action == &"grapple_left" else _player.hook_right
		if hook.state != GrappleHook.State.FLYING:
			break


func _air_start(pos: Vector3) -> void:
	_reset_player(pos)
	_player.gas = _player.gas_max
	_player.set_view_angles(0.0, 0.0)


func _land() -> void:
	for i: int in 240:
		await _physics_frames(1)
		if _player.is_on_floor():
			break
	await _physics_frames(10)


func _spawn_guard(pos: Vector3) -> GuardEnemy:
	var guard := GUARD_SCENE.instantiate() as GuardEnemy
	guard.position = pos
	guard.respawn_time = 0.0
	add_child(guard)
	var look := Vector3(_player.global_position.x, pos.y, _player.global_position.z)
	if look.distance_to(pos) > 0.1:
		guard.look_at(look)
	await _physics_frames(3)
	guard.is_armed = false
	return guard


func _reset_player(pos: Vector3) -> void:
	for hook: GrappleHook in _player.get_hooks():
		hook.release()
	_player.global_position = pos + Vector3(0, 0.05, 0)
	_player.velocity = Vector3.ZERO


func _give_skill(id: StringName, level: int) -> void:
	Inventory.skills[String(id)] = level
	Inventory.skills_changed.emit()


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
