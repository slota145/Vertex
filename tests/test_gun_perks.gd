extends Node
## Test perków progu II ścieżki broni palnej: Przebijające pociski (wróg za wrogiem, cienka i gruba
## osłona), Rykoszet (odbicie od ściany w wroga obok) i Analiza słabych punktów (odsłonięte wnętrze
## po odstrzeleniu części, krytyk, zamknięcie po śmierci).
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")

var _failures: int = 0
var _player: Player


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	Inventory.set_reserve(&"rifle", 200)
	_build_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80))
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	await _physics_frames(5)
	await _test_pierce_enemies()
	await _test_pierce_walls()
	await _test_ricochet()
	await _test_weak_points()

	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	await _physics_frames(30)
	if _failures == 0:
		print("TESTS PASSED")
	else:
		print("TESTS FAILED: %d" % _failures)
	get_tree().quit(_failures)


func _test_pierce_enemies() -> void:
	# Bez perku kula zatrzymuje się na pierwszym wrogu.
	var lost: Array[float] = await _shoot_through_two()
	_check(lost[0] > 0.0 and lost[1] == 0.0, "bez perku tylny strażnik cały (%.0f / %.0f)" % [lost[0], lost[1]])
	_give_skill(&"gun_piercing", 1)
	lost = await _shoot_through_two()
	_check(lost[0] > 0.0 and lost[1] > 0.0, "Przebijające pociski: kula rani też tylnego (%.0f / %.0f)" % [lost[0], lost[1]])
	_check(lost[1] < lost[0], "po przebiciu kula jest słabsza")
	_give_skill(&"gun_piercing", 3)
	var stronger: Array[float] = await _shoot_through_two()
	_check(stronger[1] > lost[1], "wyższy poziom zostawia więcej obrażeń (%.0f → %.0f)" % [lost[1], stronger[1]])
	Inventory.reset()
	Inventory.set_reserve(&"rifle", 200)


## Strzał przez dwóch strażników w linii; zwraca utracone zdrowie [przedni, tylny].
func _shoot_through_two() -> Array[float]:
	var front: GuardEnemy = _spawn_guard(Vector3(0, 0, -5))
	var back: GuardEnemy = _spawn_guard(Vector3(0, 0, -9))
	await _physics_frames(3)
	front.set_physics_process(false)
	back.set_physics_process(false)
	_fire_at(back.global_position + Vector3(0, 1.1, 0))
	var lost: Array[float] = [(1.0 - front.get_health_ratio()) * front.max_health,
			(1.0 - back.get_health_ratio()) * back.max_health]
	front.queue_free()
	back.queue_free()
	await _physics_frames(10)
	return lost


func _test_pierce_walls() -> void:
	_check(await _shoot_past_wall(0.3) == 0.0, "bez perku cienka osłona zatrzymuje kulę")
	_give_skill(&"gun_piercing", 2)
	_check(await _shoot_past_wall(0.3) > 0.0, "Przebijające pociski: kula przechodzi przez cienką osłonę")
	_check(await _shoot_past_wall(1.0) == 0.0, "gruba ściana zatrzymuje kulę także z perkiem")
	Inventory.reset()
	Inventory.set_reserve(&"rifle", 200)


## Strzał w strażnika za ścianą danej grubości; zwraca utracone zdrowie strażnika.
func _shoot_past_wall(thickness: float) -> float:
	var guard: GuardEnemy = _spawn_guard(Vector3(0, 0, -8))
	var wall: StaticBody3D = _build_box(Vector3(0, 1.5, -4), Vector3(3, 3, thickness))
	await _physics_frames(3)
	guard.set_physics_process(false)
	_fire_at(guard.global_position + Vector3(0, 1.1, 0))
	var lost: float = (1.0 - guard.get_health_ratio()) * guard.max_health
	guard.queue_free()
	wall.queue_free()
	await _physics_frames(10)
	return lost


func _test_ricochet() -> void:
	var direct: float = await _direct_damage()
	_check(await _shoot_ricochet() == 0.0, "bez perku strzał w ścianę nikogo nie rani")
	_give_skill(&"gun_ricochet", 1)
	var bounced: float = await _shoot_ricochet()
	_check(bounced > 0.0, "Rykoszet: kula od ściany trafia strażnika obok (%.0f)" % bounced)
	_check(absf(bounced - direct * HitscanWeapon.RICOCHET_DAMAGE_MULT) < direct * 0.1,
			"rykoszet ×%.1f obrażeń (%.0f z %.0f)" % [HitscanWeapon.RICOCHET_DAMAGE_MULT, bounced, direct])
	Inventory.reset()
	Inventory.set_reserve(&"rifle", 200)


## Obrażenia strzału prosto w tułów strażnika.
func _direct_damage() -> float:
	var guard: GuardEnemy = _spawn_guard(Vector3(0, 0, -6))
	await _physics_frames(3)
	guard.set_physics_process(false)
	_fire_at(guard.global_position + Vector3(0, 1.1, 0))
	var lost: float = (1.0 - guard.get_health_ratio()) * guard.max_health
	guard.queue_free()
	await _physics_frames(10)
	return lost


## Strzał w ścianę 10 m przed graczem, strażnik stoi 4 m obok miejsca trafienia.
func _shoot_ricochet() -> float:
	var wall: StaticBody3D = _build_box(Vector3(0, 2, -10.5), Vector3(20, 4, 1))
	var guard: GuardEnemy = _spawn_guard(Vector3(4, 0, -7))
	await _physics_frames(3)
	guard.set_physics_process(false)
	_fire_at(Vector3(0, 1.4, -10))
	var lost: float = (1.0 - guard.get_health_ratio()) * guard.max_health
	guard.queue_free()
	wall.queue_free()
	await _physics_frames(10)
	return lost


func _test_weak_points() -> void:
	# Bez perku odstrzelona część znika z warstwy trafień.
	var guard: GuardEnemy = _spawn_guard(Vector3(0, 0, -6))
	await _physics_frames(3)
	guard.set_physics_process(false)
	var arm: EnemyPart = guard.get_part(&"arm_r")
	arm.apply_hit(1.0, arm.global_position, Vector3.BACK, Vector3.FORWARD, 1.0, 1000.0)
	await _physics_frames(2)
	_check(arm.destroyed and not arm.exposed and arm.collision_layer == 0, "bez perku odstrzelona część znika")
	guard.queue_free()
	await _physics_frames(5)

	_give_skill(&"gun_weak_points", 2)
	guard = _spawn_guard(Vector3(0, 0, -6))
	await _physics_frames(3)
	guard.set_physics_process(false)
	arm = guard.get_part(&"arm_r")
	arm.apply_hit(1.0, arm.global_position, Vector3.BACK, Vector3.FORWARD, 1.0, 1000.0)
	await _physics_frames(2)
	_check(arm.destroyed and arm.exposed and arm.collision_layer == 8,
			"Analiza słabych punktów: po odstrzeleniu zostaje odsłonięte wnętrze")
	var before: float = guard.get_health_ratio()
	var result: HitResult = arm.apply_hit(10.0, arm.global_position, Vector3.BACK, Vector3.FORWARD, 1.0)
	_check(result.is_crit and is_equal_approx(result.damage, 20.0), "trafienie w wnętrze = krytyk ×2 (%.1f)" % result.damage)
	_check(guard.get_health_ratio() < before, "trafienie w wnętrze rani maszynę")
	# Broń trafia w odsłonięte wnętrze.
	var hp: float = guard.get_health_ratio()
	_fire_at(arm.global_position)
	_check(guard.get_health_ratio() < hp, "kula karabinu trafia w odsłonięte wnętrze")
	# Śmierć zamyka wnętrze.
	guard.get_part(&"head").apply_hit(5000.0, guard.global_position + Vector3(0, 1.67, 0), Vector3.BACK, Vector3.FORWARD, 1.0)
	await _physics_frames(2)
	_check(not guard.is_alive() and not arm.exposed and arm.collision_layer == 0, "śmierć zamyka odsłonięte wnętrze")
	guard.queue_free()
	Inventory.reset()
	await _physics_frames(5)


func _fire_at(point: Vector3) -> void:
	_aim_at(point)
	var rifle: HitscanWeapon = _player.rifle
	rifle.current_spread_deg = 0.0
	rifle.ammo_in_magazine = rifle.data.magazine_size
	rifle.call(&"_fire")


func _give_skill(id: StringName, level: int) -> void:
	Inventory.skills[String(id)] = level


func _spawn_guard(pos: Vector3) -> GuardEnemy:
	var guard := GUARD_SCENE.instantiate() as GuardEnemy
	guard.position = pos
	guard.rotation.y = PI
	guard.respawn_time = 0.0
	add_child(guard)
	return guard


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
		print("  ok   ", label)
	else:
		print("  FAIL ", label)
		_failures += 1
