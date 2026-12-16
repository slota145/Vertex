extends Node
## Test wieżyczki i czworonoga: śledzenie gracza z ograniczoną prędkością obrotu, laser przed serią, tarcza
## chroniąca sensor od frontu, rozbrojenie przez lufę, krytyk w sensor; pies goni po sieci, skacze i gryzie,
## alarmuje stado, zwalnia bez nóg i ginie od trafienia w głowę.
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const TURRET_SCENE: PackedScene = preload("res://scenes/enemies/turret.tscn")
const HOUND_SCENE: PackedScene = preload("res://scenes/enemies/hound.tscn")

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
	await _physics_frames(5)
	await _test_turret()
	await _test_hound()
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	await _physics_frames(90)
	print("TESTS %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _test_turret() -> void:
	_player.health.reset()
	_player.global_position = Vector3.ZERO
	# Wieżyczka stoi tyłem do gracza: musi się obrócić.
	var turret := TURRET_SCENE.instantiate() as TurretEnemy
	turret.position = Vector3(0, 0, -15)
	turret.respawn_time = 0.0
	add_child(turret)
	await _physics_frames(2)
	var to_player: Vector3 = (_player.global_position + Vector3(0, 1.1, 0) - turret.get_aim_point()).normalized()
	_check(turret.get_barrel_direction().angle_to(to_player) > PI * 0.8, "wieżyczka zaczyna odwrócona od gracza")
	await _physics_frames(30)
	var error: float = turret.get_barrel_direction().angle_to(to_player)
	_check(turret.is_alert and error > deg_to_rad(60.0),
			"głowica obraca się powoli (po 0,5 s jeszcze %.0f° od gracza)" % rad_to_deg(error))
	var hp: float = _player.health.health
	var laser_seen: bool = false
	for i: int in 360:
		laser_seen = laser_seen or turret.get("_telegraph_left") as float > 0.0
		if _player.health.health < hp:
			break
		await _physics_frames(1)
	_check(laser_seen, "przed serią wieżyczka celuje laserem")
	_check(_player.health.health < hp, "wieżyczka trafia gracza (%.0f -> %.0f)" % [hp, _player.health.health])

	# Od frontu sensor zasłania tarcza; z góry sensor jest odsłonięty.
	var sensor: EnemyPart = turret.get_part(&"sensor")
	var front: Object = _hitbox_between(_player.global_position + Vector3(0, 1.0, 0), sensor.global_position)
	_check(front is EnemyPart and (front as EnemyPart).part_name == &"shield",
			"od frontu strzał w sensor trafia w tarczę (%s)" % [(front as EnemyPart).part_name if front is EnemyPart else "nic"])
	var above: Object = _hitbox_between(sensor.global_position + Vector3(0.5, 4.0, 1.0), sensor.global_position)
	_check(above is EnemyPart and (above as EnemyPart).part_name == &"sensor", "z góry sensor jest odsłonięty")

	# Lufa: rozbrojenie.
	var barrel: EnemyPart = turret.get_part(&"barrel")
	var barrel_hit: HitResult = barrel.apply_hit(60.0, barrel.global_position, Vector3.UP, Vector3.FORWARD, 1.0)
	_check(barrel_hit.part_destroyed and not barrel_hit.killed and not turret.is_armed, "bez lufy wieżyczka nie strzela")
	_player.health.reset()
	await _physics_frames(240)
	_check(_player.health.health >= _player.health.max_health, "rozbrojona wieżyczka nie rani")
	var crit: HitResult = sensor.apply_hit(40.0, sensor.global_position, Vector3.UP, Vector3.FORWARD, 1.0)
	_check(crit.is_crit and crit.killed and not turret.is_alive(), "sensor to krytyk, który zabija wieżyczkę")
	turret.queue_free()


func _test_hound() -> void:
	_player.health.reset()
	_player.global_position = Vector3.ZERO
	var network := PatrolNetwork.new(get_viewport().world_3d.direct_space_state)
	network.add_roof(AABB(Vector3(-24, 0, -24), Vector3(48, 0, 48)))
	_check(network.point_count() > 300, "sieć na płycie: %d punktów" % network.point_count())

	var hound := _spawn_hound(Vector3(0, 0, -18), network)
	var buddy := _spawn_hound(Vector3(14, 0, -20), network)
	buddy.sight_range = 1.0
	var hp: float = _player.health.health
	var leaped: bool = false
	for i: int in 600:
		leaped = leaped or hound.state == HoundEnemy.State.LEAP
		if _player.health.health < hp:
			break
		await _physics_frames(1)
	_check(hound.is_alert and buddy.is_alert, "pies alarmuje stado")
	_check(leaped, "pies dobiega i skacze")
	_check(_player.health.health < hp, "skok z ugryzieniem rani gracza (%.0f -> %.0f)" % [hp, _player.health.health])
	buddy.queue_free()

	# Dwie odstrzelone nogi: wolniej i bez skoków.
	for leg_name: StringName in [&"leg_fl", &"leg_br"]:
		var leg: EnemyPart = hound.get_part(leg_name)
		leg.apply_hit(40.0, leg.global_position, Vector3.UP, Vector3.FORWARD, 1.0)
	_check(hound.legs_lost == 2 and hound.is_alive() and hound.get_speed_mult() < 0.5,
			"bez dwóch nóg pies zwalnia (×%.2f)" % hound.get_speed_mult())
	hound.global_position = Vector3(0, 0.05, -6)
	await _physics_frames(120)
	_check(hound.state != HoundEnemy.State.LEAP and hound.state != HoundEnemy.State.WINDUP, "bez dwóch nóg pies nie skacze")
	var head: EnemyPart = hound.get_part(&"head")
	var crit: HitResult = head.apply_hit(40.0, head.global_position, Vector3.UP, Vector3.FORWARD, 1.0)
	_check(crit.is_crit and crit.killed and not hound.is_alive(), "głowa psa to krytyk")
	hound.queue_free()


func _spawn_hound(pos: Vector3, network: PatrolNetwork) -> HoundEnemy:
	var hound := HOUND_SCENE.instantiate() as HoundEnemy
	hound.position = pos + Vector3.UP * 0.05
	hound.respawn_time = 0.0
	add_child(hound)
	hound.set_network(network)
	return hound


func _hitbox_between(from: Vector3, to: Vector3) -> Object:
	var query := PhysicsRayQueryParameters3D.create(from, to + (to - from).normalized() * 0.3, 8)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit: Dictionary = get_viewport().world_3d.direct_space_state.intersect_ray(query)
	return null if hit.is_empty() else hit["collider"] as Object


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
