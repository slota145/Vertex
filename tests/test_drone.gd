extends Node
## Test drona: unoszenie się, ostrzał gracza, wirnik (upadek), sensor (krytyk) i kamikaze.
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const DRONE_SCENE: PackedScene = preload("res://scenes/enemies/drone.tscn")

var _failures: int = 0
var _player: Player
var _kills: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	EventBus.enemy_killed.connect(func(_enemy: Node3D, _killer: Node) -> void: _kills += 1)
	_build_floor()
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)

	# Unoszenie się i ostrzał.
	var drone: DroneEnemy = _spawn_drone(Vector3(0, 10, -15))
	await _physics_frames(60)
	_check(drone.is_alive() and drone.global_position.y > 4.0,
			"dron unosi się w powietrzu (y = %.1f)" % drone.global_position.y)
	var hp_before: float = _player.health.health
	for i: int in 400:
		if _player.health.health < hp_before:
			break
		await _physics_frames(1)
	_check(drone.mode == DroneEnemy.Mode.COMBAT, "dron zauważył gracza i walczy")
	_check(_player.health.health < hp_before, "dron trafia gracza (%.0f -> %.0f)" % [hp_before, _player.health.health])
	_check(drone.global_position.y > _player.global_position.y + 3.0, "dron trzyma się nad graczem")

	# Sensor to krytyk: zniszczenie zabija.
	var sensor: EnemyPart = drone.get_part(&"sensor")
	var crit: HitResult = sensor.apply_hit(40.0, sensor.global_position, Vector3.UP, Vector3.FORWARD, 1.0)
	_check(crit.is_crit and crit.killed and not drone.is_alive(), "trafienie w sensor to krytyk, który zabija")
	_check(_kills == 1, "śmierć drona trafia do EventBus.enemy_killed")

	# Odstrzelony wirnik: dron spada i rozbija się.
	var faller: DroneEnemy = _spawn_drone(Vector3(15, 12, -10))
	await _physics_frames(10)
	var rotor: EnemyPart = faller.get_part(&"rotor_0")
	var rotor_hit: HitResult = rotor.apply_hit(30.0, rotor.global_position, Vector3.UP, Vector3.FORWARD, 1.0)
	_check(rotor_hit.part_destroyed and not rotor_hit.killed, "wirnik odpada, ale dron jeszcze żyje")
	_check(faller.mode == DroneEnemy.Mode.CRASHING and not faller.is_armed, "bez wirnika dron spada i nie strzela")
	for i: int in 300:
		if not faller.is_alive():
			break
		await _physics_frames(1)
	_check(not faller.is_alive(), "spadający dron rozbija się o ziemię")
	_check(_kills == 2, "rozbity dron liczy się jako zabity")

	# Bez działka dron atakuje jako kamikaze.
	_player.health.reset()
	var kamikaze: DroneEnemy = _spawn_drone(Vector3(0, 8, -12))
	await _physics_frames(10)
	var gun: EnemyPart = kamikaze.get_part(&"gun")
	gun.apply_hit(40.0, gun.global_position, Vector3.UP, Vector3.FORWARD, 1.0)
	_check(kamikaze.mode == DroneEnemy.Mode.KAMIKAZE and not kamikaze.is_armed, "bez działka dron przechodzi w kamikaze")
	# Zdrowie + tarcza: tarcza przejmuje część wybuchu.
	var hp_full: float = _player.health.health + _player.shield.shield
	for i: int in 480:
		if not kamikaze.is_alive():
			break
		await _physics_frames(1)
	_check(not kamikaze.is_alive(), "kamikaze wybucha")
	var hp_after: float = _player.health.health + _player.shield.shield
	_check(hp_after < hp_full - 10.0, "wybuch kamikaze rani gracza (%.0f -> %.0f)" % [hp_full, hp_after])

	await _test_safe_zone()

	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	await _physics_frames(90)
	print("TESTS %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


## Baza = bezpieczna strefa; daleki gracz jest niewidoczny; zaalarmowany dron w końcu odpuszcza.
func _test_safe_zone() -> void:
	_player.health.reset()
	_player.global_position = Vector3.ZERO
	var watcher: DroneEnemy = _spawn_drone(Vector3(0, 10, -15))
	await _physics_frames(40)
	_check(watcher.mode == DroneEnemy.Mode.COMBAT, "dron walczy z graczem poza bazą")
	Inventory.set_in_base(true)
	var hp: float = _player.health.health
	await _physics_frames(30)
	_check(watcher.mode == DroneEnemy.Mode.PATROL and not watcher.is_alert, "gracz w bazie: dron odpuszcza")
	await _physics_frames(180)
	_check(_player.health.health >= hp, "w bazie maszyny nie strzelają")
	Inventory.set_in_base(false)
	watcher.queue_free()

	var far: DroneEnemy = _spawn_drone(Vector3(0, 10, -55))
	await _physics_frames(60)
	_check(not far.is_alert, "spokojny dron nie widzi gracza z %d m" % roundi(far.global_position.distance_to(_player.global_position)))
	far.forget_time = 0.5
	far.is_alert = true
	_player.global_position = Vector3(0, 0, 50)
	await _physics_frames(120)
	_check(not far.is_alert and far.mode == DroneEnemy.Mode.PATROL, "dron gubi gracza poza zasięgiem")
	far.queue_free()


func _spawn_drone(pos: Vector3) -> DroneEnemy:
	var drone := DRONE_SCENE.instantiate() as DroneEnemy
	drone.position = pos
	drone.respawn_time = 0.0
	add_child(drone)
	return drone


func _build_floor() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(120, 1, 120)
	shape.shape = box
	shape.position.y = -0.5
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
