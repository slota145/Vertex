extends Node
## Test perków progu III broni palnej i walki wręcz: Martwe oko (celowanie z broni palnej w locie zwalnia
## świat, zużywa gaz, od poz. 2 krótko na ziemi, hitstop wraca do spowolnienia, śmierć je kasuje) i Rzut kataną
## (R rzuca ostrze, które tnie części wroga po drodze i wraca; zasięg, ściana, przywołanie, brak cięć i bloku
## w trakcie lotu).
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")

var _failures: int = 0
var _player: Player
var _thrown: int = 0
var _caught: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	_build_box(Vector3(0, -0.5, 0), Vector3(400, 1, 400))
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	await _physics_frames(5)
	_player.health.max_health = 100000.0
	_player.health.reset()
	_player.katana.thrown.connect(func() -> void: _thrown += 1)
	_player.katana.throw_caught.connect(func() -> void: _caught += 1)

	await _test_dead_eye_air()
	await _test_dead_eye_ground()
	await _test_dead_eye_resets()
	await _test_throw_basics()
	await _test_throw_range()

	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	_check(is_equal_approx(Engine.time_scale, 1.0), "na koniec czas płynie normalnie (%.2f)" % Engine.time_scale)
	await _physics_frames(60)
	if _failures == 0:
		print("TESTS PASSED")
	else:
		print("TESTS FAILED: %d" % _failures)
	get_tree().quit(_failures)


func _test_dead_eye_air() -> void:
	_player.switch_weapon(0)
	# Bez perku: celowanie w locie nie zwalnia.
	_reset_player(Vector3(0, 80, 0))
	Input.action_press(&"aim")
	await _physics_frames(20)
	_check(not _player.is_dead_eye() and is_equal_approx(Engine.time_scale, 1.0), "Martwe oko: bez perku czas bez zmian")
	Input.action_release(&"aim")
	await _physics_frames(2)

	_give_skill(&"gun_dead_eye", 1)
	var slow: float = Inventory.get_skill_value(&"gun_dead_eye")
	_reset_player(Vector3(0, 200, 0))
	await _physics_frames(1)
	var gas: float = _player.gas
	Input.action_press(&"aim")
	await _physics_frames(30)
	_check(_player.is_dead_eye() and absf(Engine.time_scale - slow) < 0.01,
			"celowanie w locie zwalnia świat do ×%.2f (%.2f)" % [slow, Engine.time_scale])
	_check(_player.gas < gas - 3.0, "spowolnienie zużywa gaz (%.0f → %.0f)" % [gas, _player.gas])
	_check(_player.get_dead_eye_strength() > 0.99, "HUD dostaje pełną siłę spowolnienia")
	# Spadanie też zwalnia: prędkość rośnie wolniej niż przy normalnym czasie.
	var vy: float = _player.velocity.y
	var delta: float = get_physics_process_delta_time()
	await _physics_frames(10)
	var dv: float = vy - _player.velocity.y
	_check(dv < _player.gravity * 10.0 / 60.0 * 0.7, "grawitacja też zwalnia (Δv %.2f, delta %.4f)" % [dv, delta])
	# Hitstop w trakcie wraca do spowolnienia, a nie do normalnego czasu.
	Fx.hitstop(0.05, 0.05)
	await get_tree().create_timer(0.2, true, false, true).timeout
	_check(absf(Engine.time_scale - slow) < 0.01, "po hitstopie czas wraca do spowolnienia (%.2f)" % Engine.time_scale)
	# Katana: brak spowolnienia.
	_player.switch_weapon(1)
	await _physics_frames(20)
	_check(not _player.is_dead_eye() and is_equal_approx(Engine.time_scale, 1.0), "z kataną (blok) bez spowolnienia")
	_player.switch_weapon(0)
	await _physics_frames(20)
	_check(_player.is_dead_eye(), "powrót do karabinu wznawia spowolnienie")
	Input.action_release(&"aim")
	await _physics_frames(20)
	_check(not _player.is_dead_eye() and is_equal_approx(Engine.time_scale, 1.0), "puszczenie celowania przywraca czas")
	# Bez gazu: koniec.
	_player.gas = 1.0
	Input.action_press(&"aim")
	await _physics_frames(30)
	_check(_player.gas < _player.dead_eye_min_gas, "gaz nie odrasta ponad próg startu (%.1f)" % _player.gas)
	_check(not _player.is_dead_eye() and is_equal_approx(Engine.time_scale, 1.0), "bez gazu spowolnienie się kończy")
	Input.action_release(&"aim")
	await _land()


func _test_dead_eye_ground() -> void:
	# Poz. 1: na ziemi nic.
	_reset_player(Vector3.ZERO)
	await _physics_frames(3)
	_player.gas = _player.gas_max
	Input.action_press(&"aim")
	await _physics_frames(10)
	_check(not _player.is_dead_eye(), "Martwe oko poz. 1: na ziemi bez spowolnienia")
	Input.action_release(&"aim")
	await _physics_frames(2)
	# Poz. 2: na ziemi do 1,5 s.
	_give_skill(&"gun_dead_eye", 2)
	await _physics_frames(2)
	Input.action_press(&"aim")
	await _physics_frames(2)
	_check(_player.is_dead_eye(), "poz. 2: na ziemi spowolnienie działa")
	var start: int = Time.get_ticks_msec()
	var ticks: int = 0
	while _player.is_dead_eye() and ticks < 600:
		ticks += 1
		await _physics_frames(1)
	var ground_time: float = Player.DEAD_EYE_GROUND_TIME[2]
	_check(absf(ticks / 60.0 - ground_time) < 0.15,
			"na ziemi trwa %.1f s czasu rzeczywistego (%.2f s, %d ms)" % [ground_time, ticks / 60.0, Time.get_ticks_msec() - start])
	await _physics_frames(10)
	_check(not _player.is_dead_eye(), "po limicie dalsze trzymanie nie wznawia")
	Input.action_release(&"aim")
	await _physics_frames(2)
	Input.action_press(&"aim")
	await _physics_frames(2)
	_check(_player.is_dead_eye(), "ponowne celowanie odnawia limit")
	Input.action_release(&"aim")
	await _physics_frames(20)


func _test_dead_eye_resets() -> void:
	_reset_player(Vector3(0, 80, 0))
	Input.action_press(&"aim")
	await _physics_frames(20)
	_check(_player.is_dead_eye(), "spowolnienie przed śmiercią")
	_player.health.kill()
	_check(not _player.is_dead_eye() and is_equal_approx(Engine.time_scale, 1.0), "śmierć przywraca normalny czas")
	Input.action_release(&"aim")
	_player.respawn()
	_player.health.max_health = 100000.0
	_player.health.reset()
	_give_skill(&"gun_dead_eye", 0)
	await _physics_frames(5)


func _test_throw_basics() -> void:
	_player.switch_weapon(1)
	_reset_player(Vector3(0, 0, 40))
	_player.set_view_angles(0.0, 0.0)
	await _physics_frames(20)
	await _press(&"reload")
	_check(not _player.katana.is_thrown(), "Rzut kataną: bez perku R nic nie robi")

	_give_skill(&"melee_throw", 1)
	var guard: GuardEnemy = await _spawn_guard(Vector3(0, 0, 30))
	var hp: float = guard.get_health()
	_aim_at(guard.global_position + Vector3(0, 1.3, 0))
	await _physics_frames(2)
	await _press(&"reload")
	_check(_player.katana.is_thrown() and _thrown == 1, "R rzuca ostrze")
	Input.action_press(&"aim")
	await _physics_frames(2)
	_check(not _player.katana.is_aiming, "bez ostrza nie ma bloku")
	Input.action_release(&"aim")
	await _press(&"fire")
	_check(not _player.katana.is_swinging(), "bez ostrza nie ma cięcia")
	await _wait_caught()
	_check(not _player.katana.is_thrown() and _caught == 1, "ostrze wraca do dłoni")
	var broken: int = 0
	for child: Node in guard.find_children("*", "EnemyPart", true, false):
		if (child as EnemyPart).destroyed:
			broken += 1
	_check(guard.get_health() < hp, "przelatujące ostrze rani wroga (%.0f → %.0f)" % [hp, guard.get_health()])
	_check(broken > 0, "ostrze odcina części (%d)" % broken)
	await _physics_frames(30)
	await _press(&"fire")
	await _physics_frames(2)
	_check(_player.katana.is_swinging(), "po powrocie znów można ciąć")
	guard.queue_free()
	await _physics_frames(30)


func _test_throw_range() -> void:
	# Pusta przestrzeń: zawraca na zasięgu perku.
	_reset_player(Vector3(0, 0, 40))
	_player.set_view_angles(0.0, 0.0)
	await _physics_frames(5)
	var reach: float = await _throw_reach(false)
	_check(absf(reach - MeleeWeapon.THROW_RANGE[1]) < 1.5, "zasięg rzutu poz. 1: %.1f m" % reach)
	_give_skill(&"melee_throw", 3)
	reach = await _throw_reach(false)
	_check(absf(reach - MeleeWeapon.THROW_RANGE[3]) < 1.5, "zasięg rzutu poz. 3: %.1f m" % reach)
	# Przywołanie: ponowne R zawraca od razu.
	reach = await _throw_reach(true)
	_check(reach < 8.0, "ponowne R przywołuje ostrze (%.1f m)" % reach)
	# Ściana: ostrze odbija się i wraca.
	var wall: StaticBody3D = _build_box(Vector3(0, 2, 32), Vector3(10, 4, 1))
	reach = await _throw_reach(false)
	_check(reach < 8.6, "ściana zawraca ostrze (%.1f m)" % reach)
	wall.queue_free()
	_give_skill(&"melee_throw", 0)
	await _physics_frames(5)


## Rzut prosto przed siebie; zwraca największą odległość ostrza od gracza.
func _throw_reach(recall: bool) -> float:
	await _physics_frames(30)
	var origin: Vector3 = _player.camera.global_position
	await _press(&"reload")
	if recall:
		await _physics_frames(4)
		await _press(&"reload")
	var reach: float = 0.0
	for i: int in 240:
		var blade: KatanaThrow = _player.katana.get_thrown_blade()
		if blade == null:
			break
		reach = maxf(reach, blade.global_position.distance_to(origin))
		await _physics_frames(1)
	return reach


func _wait_caught() -> void:
	for i: int in 300:
		if not _player.katana.is_thrown():
			return
		await _physics_frames(1)


func _press(action: StringName) -> void:
	Input.action_press(action)
	await _physics_frames(2)
	Input.action_release(action)
	await _physics_frames(1)


func _land() -> void:
	_reset_player(Vector3.ZERO)
	await _physics_frames(5)


func _spawn_guard(pos: Vector3) -> GuardEnemy:
	var guard := GUARD_SCENE.instantiate() as GuardEnemy
	guard.position = pos
	guard.respawn_time = 0.0
	guard.max_health = 1000.0
	add_child(guard)
	await _physics_frames(3)
	guard.is_armed = false
	guard.set_physics_process(false)
	return guard


func _aim_at(point: Vector3) -> void:
	var dir: Vector3 = point - _player.camera.global_position
	_player.set_view_angles(atan2(-dir.x, -dir.z), atan2(dir.y, Vector2(dir.x, dir.z).length()))


func _reset_player(pos: Vector3) -> void:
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
