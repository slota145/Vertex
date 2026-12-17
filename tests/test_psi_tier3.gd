extends Node
## Test psioniki progu III: Czarna dziura (wciąga i unosi wrogów w promieniu, rani, wieżyczki tylko rani,
## na koniec zapada się i rozrzuca złapanych), Przejęcie maszyny (tylko wieżyczki i drony, przejęta wieżyczka
## strzela do wrogów, nigdy do gracza, po czasie wybucha, raniąc wrogów obok, i liczy się jako zabicie)
## i Zakrzywienie grawitacji (przyklejenie do ściany, chód w górę i w bok względem widoku, obejście narożnika,
## skok odbija, koniec czasu puszcza, górna krawędź wybija na dach).
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")
const TURRET_SCENE: PackedScene = preload("res://scenes/enemies/turret.tscn")
const DRONE_SCENE: PackedScene = preload("res://scenes/enemies/drone.tscn")

var _failures: int = 0
var _player: Player
var _psi: PsiAbilities
var _collapse_hits: int = -1
var _kills: Array[Enemy] = []


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	_build_box(Vector3(0, -0.5, 0), Vector3(200, 1, 200))
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	await _physics_frames(5)
	_psi = _player.psi
	_player.health.max_health = 100000.0
	_player.health.reset()
	EventBus.enemy_killed.connect(func(enemy: Node3D, _killer: Node) -> void: _kills.append(enemy as Enemy))

	await _test_black_hole()
	await _test_hijack()
	await _test_gravity_walk()

	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	await _physics_frames(90)
	if _failures == 0:
		print("TESTS PASSED")
	else:
		print("TESTS FAILED: %d" % _failures)
	get_tree().quit(_failures)


func _test_black_hole() -> void:
	_give_skill(PsiAbilities.BLACK_HOLE, 1)
	_reset_player(Vector3.ZERO)
	_psi.reset()
	var data: PsiData = _psi.get_data()
	var wall: StaticBody3D = _build_box(Vector3(0, 3, -15), Vector3(16, 6, 1))
	var near_a: GuardEnemy = await _spawn_guard(Vector3(3, 0, -12))
	var near_b: GuardEnemy = await _spawn_guard(Vector3(-3.5, 0, -11))
	var far: GuardEnemy = await _spawn_guard(Vector3(14, 0, -12))
	var turret := TURRET_SCENE.instantiate() as TurretEnemy
	turret.position = Vector3(4.5, 0, -13.5)
	turret.respawn_time = 0.0
	add_child(turret)
	await _physics_frames(3)
	turret.is_armed = false
	_aim_at(Vector3(0, 4.0, -14.5))
	_check(_psi.use(PsiAbilities.BLACK_HOLE), "Czarna dziura: użycie")
	_check(is_equal_approx(_psi.energy, data.max_energy - data.bh_cost), "czarna dziura kosztuje energię")
	var hole: PsiBlackHole = _psi.get_black_hole()
	_check(hole != null, "pole stoi w świecie")
	if hole == null:
		return
	hole.collapsed.connect(func(hits: int) -> void: _collapse_hits = hits)
	var center: Vector3 = hole.global_position
	_check(center.distance_to(Vector3(0, PsiAbilities.BLACK_HOLE_HEIGHT, -13)) < 0.3, "pole odsunięte od ściany, nisko nad podłogą (%s)" % center)
	_check(_psi.get_cooldown_left(PsiAbilities.BLACK_HOLE) > 0.0, "czarna dziura: odnowienie")
	await _physics_frames(75)
	for guard: GuardEnemy in [near_a, near_b]:
		var dist: float = guard.get_aim_point().distance_to(center)
		_check(dist < 2.6, "wróg wciągnięty do środka (%.2f m)" % dist)
		_check(guard.global_position.y > 1.0 and guard.is_stunned(), "wróg unosi się bez AI (y %.2f)" % guard.global_position.y)
		_check(guard.get_health_ratio() < 1.0, "pole rani (%.0f%%)" % (guard.get_health_ratio() * 100.0))
	_check(hole.get_caught().size() == 3, "złapani: 2 strażników i wieżyczka (%d)" % hole.get_caught().size())
	_check(far.get_health_ratio() == 1.0 and not far.is_stunned(), "wróg poza promieniem nietknięty")
	_check(turret.global_position.distance_to(Vector3(4.5, 0, -13.5)) < 0.01 and turret.get_health_ratio() < 1.0,
			"wieżyczka nie rusza się, ale obrywa")
	var health_before: float = near_a.get_health()
	await _physics_frames(roundi((data.bh_duration + 0.1) * 60.0) - 75)
	_check(_psi.get_black_hole() == null and _collapse_hits == 3, "pole zapada się po czasie (trafieni %d)" % _collapse_hits)
	_check(near_a.get_health() < health_before - data.bh_burst_damage * 0.9, "zapadnięcie rani")
	await _physics_frames(30)
	for guard: GuardEnemy in [near_a, near_b]:
		var flat := Vector3(guard.global_position.x - center.x, 0.0, guard.global_position.z - center.z)
		_check(flat.length() > 3.0, "zapadnięcie rozrzuca złapanych (%.2f m)" % flat.length())
	for node: Node3D in [near_a, near_b, far, turret, wall]:
		node.queue_free()
	await _physics_frames(5)


func _test_hijack() -> void:
	_give_skill(PsiAbilities.HIJACK, 1)
	_reset_player(Vector3.ZERO)
	_psi.reset()
	var data: PsiData = _psi.get_data()
	_aim_at(Vector3(30, 1.2, 10))
	_check(_psi.get_block_reason(PsiAbilities.HIJACK) == "brak maszyny pod celownikiem", "Przejęcie: brak celu")
	var guard: GuardEnemy = await _spawn_guard(Vector3(-4, 0, -9))
	_aim_at(guard.get_aim_point())
	_check(_psi.get_block_reason(PsiAbilities.HIJACK) == "tylko wieżyczki i drony", "Przejęcie: strażnika nie da się")
	var drone := DRONE_SCENE.instantiate() as DroneEnemy
	drone.position = Vector3(-20, 6, 20)
	drone.respawn_time = 0.0
	add_child(drone)
	await _physics_frames(3)
	_check(drone.can_be_hijacked() and not guard.can_be_hijacked(), "dron da się przejąć")
	drone.queue_free()

	# Wieżyczka zwrócona do gracza; strażnik obok niej jest celem.
	var turret := TURRET_SCENE.instantiate() as TurretEnemy
	turret.position = Vector3(0, 0, -10)
	turret.respawn_time = 0.0
	add_child(turret)
	await _physics_frames(3)
	guard.set_physics_process(false)
	var bystander: GuardEnemy = await _spawn_guard(Vector3(40, 0, -40))
	var player_hp: float = _player.health.health + _player.shield.shield
	_aim_at(turret.get_aim_point())
	_check(_psi.use(PsiAbilities.HIJACK) and turret.is_hijacked(), "wieżyczka przejęta")
	_check(is_equal_approx(_psi.energy, data.max_energy - data.hijack_cost), "przejęcie kosztuje energię")
	_check(_psi.get_hijacked() == turret and _psi.get_block_reason(PsiAbilities.HIJACK) == "trwa", "przejęcie trwa")
	await _physics_frames(60)
	_check(turret.get_ally_target() == guard, "przejęta wieżyczka celuje w najbliższego wroga")
	await _physics_frames(180)
	_check(guard.get_health_ratio() < 1.0 or not guard.is_alive(),
			"przejęta wieżyczka rani wroga (%.0f%%)" % (guard.get_health_ratio() * 100.0))
	_check(is_equal_approx(_player.health.health + _player.shield.shield, player_hp), "przejęta wieżyczka nie strzela do gracza")
	var hp_before_blast: float = guard.get_health() if guard.is_alive() else 0.0
	_kills.clear()
	await _physics_frames(roundi(Inventory.get_skill_value(PsiAbilities.HIJACK) * 60.0) - 240 + 10)
	_check(not turret.is_alive() and not turret.is_hijacked(), "po czasie wieżyczka się przeciąża i wybucha")
	_check(_kills.has(turret), "wybuch przejętej maszyny liczy się jako zabicie (łup, XP)")
	_check(not guard.is_alive() or guard.get_health() < hp_before_blast - data.hijack_blast_damage * 0.4,
			"wybuch rani wroga obok")
	_check(bystander.get_health_ratio() == 1.0, "daleki wróg nietknięty")
	_check(is_equal_approx(_player.health.health + _player.shield.shield, player_hp), "gracz bez obrażeń")
	for node: Node3D in [guard, bystander, turret]:
		node.queue_free()
	await _physics_frames(5)


func _test_gravity_walk() -> void:
	_give_skill(PsiAbilities.GRAVITY, 1)
	_psi.reset()
	# Budynek 10×10 m, wysoki na 6 m; ściana od strony gracza na z = -2.5.
	var block: StaticBody3D = _build_box(Vector3(0, 3, -7.5), Vector3(10, 6, 10))
	_reset_player(Vector3(0, 0, -1.6))
	_player.set_view_angles(0.0, 0.0)
	await _physics_frames(10)
	Input.action_press("move_forward")
	await _physics_frames(10)
	_check(not _player.is_wall_walking(), "bez zdolności gracz nie chodzi po ścianie")
	_check(_psi.use(PsiAbilities.GRAVITY) and _psi.is_gravity_walk(), "Zakrzywienie grawitacji: użycie")
	_check(_psi.get_block_reason(PsiAbilities.GRAVITY) == "trwa", "zakrzywienie trwa")
	await _physics_frames(5)
	_check(_player.is_wall_walking() and _player.get_wall_walk_normal().is_equal_approx(Vector3.BACK),
			"do przodu przy ścianie = przyklejenie")
	var start_y: float = _player.global_position.y
	await _physics_frames(20)
	_check(_player.global_position.y > start_y + 1.5, "patrząc w ścianę, do przodu = w górę (%.2f m)" % (_player.global_position.y - start_y))
	# W bok: widok w lewo wzdłuż ściany.
	_player.set_view_angles(PI * 0.5, 0.0)
	var side_from: Vector3 = _player.global_position
	await _physics_frames(30)
	var moved: Vector3 = _player.global_position - side_from
	_check(moved.x < -2.5 and absf(moved.y) < 0.6, "patrząc wzdłuż ściany, do przodu = w bok (%s)" % moved)
	for i: int in 40:
		await _physics_frames(1)
		if _player.get_wall_walk_normal().is_equal_approx(Vector3.LEFT):
			break
	_check(_player.is_wall_walking() and _player.get_wall_walk_normal().is_equal_approx(Vector3.LEFT),
			"narożnik zewnętrzny: gracz przechodzi na boczną ścianę (%s)" % _player.get_wall_walk_normal())
	Input.action_release("move_forward")
	await _physics_frames(10)
	_check(_player.is_wall_walking() and absf(_player.velocity.y) < 0.5, "bez ruchu gracz wisi na ścianie")
	Input.action_press("jump")
	await _physics_frames(2)
	Input.action_release("jump")
	_check(not _player.is_wall_walking() and _player.velocity.x < -3.0, "skok odbija od ściany (%s)" % _player.velocity)
	await _physics_frames(60)

	# Koniec czasu na ścianie: gracz spada.
	_reset_player(Vector3(0, 0, -1.6))
	_player.set_view_angles(0.0, 0.0)
	Input.action_press("move_forward")
	await _physics_frames(20)
	Input.action_release("move_forward")
	_check(_player.is_wall_walking(), "ponowne przyklejenie")
	var left: float = _psi.get_gravity_left()
	await _physics_frames(roundi(left * 60.0) + 5)
	_check(not _psi.is_gravity_walk() and not _player.is_wall_walking(), "koniec zdolności puszcza ścianę")
	var drop_y: float = _player.global_position.y
	await _physics_frames(15)
	_check(_player.global_position.y < drop_y - 0.2 or _player.is_on_floor(), "po puszczeniu gracz spada")
	_check(_psi.get_cooldown_left(PsiAbilities.GRAVITY) > 0.0, "zakrzywienie: odnowienie")
	await _physics_frames(60)

	# Górna krawędź: wybicie na dach.
	_psi.reset()
	_reset_player(Vector3(0, 0, -1.6))
	_player.set_view_angles(0.0, 0.0)
	await _physics_frames(5)
	_psi.use(PsiAbilities.GRAVITY)
	Input.action_press("move_forward")
	await _physics_frames(100)
	Input.action_release("move_forward")
	await _physics_frames(60)
	_check(_player.global_position.y > 5.9 and _player.is_on_floor(),
			"górna krawędź ściany wybija na dach (y %.2f)" % _player.global_position.y)
	_psi.reset()
	_check(not _psi.is_gravity_walk(), "reset kończy zakrzywienie")
	block.queue_free()
	await _physics_frames(5)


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
