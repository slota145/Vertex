extends Node
## Test zleceń: generator, kredyty, tablica, cztery rodzaje zleceń (elita, sabotaż, odzysk danych,
## wyścig), porażka po śmierci, porzucenie i sygnał w mieście.
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")

var _failures: int = 0
var _player: Player
var _manager: ContractManager
var _roofs: Array[AABB] = []
var _completed: int = 0
var _failed: int = 0
var _last_reason: String = ""


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	EventBus.contract_completed.connect(func(_c: RefCounted) -> void: _completed += 1)
	EventBus.contract_failed.connect(func(_c: RefCounted, reason: String) -> void:
		_failed += 1
		_last_reason = reason)
	_build_city()
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	await _physics_frames(5)

	_test_generator()
	_test_credits()

	_manager = ContractManager.new()
	_manager.random_seed = 7
	add_child(_manager)
	_manager.setup(_roofs, Vector3.ZERO)
	var kinds: Array[StringName] = []
	for offer: Contract in _manager.offers:
		if not kinds.has(offer.type.kind):
			kinds.append(offer.type.kind)
	_check(_manager.offers.size() == 3 and kinds.size() == 3, "tablica ma 3 różne zlecenia")

	await _test_elite()
	await _test_sabotage()
	await _test_data()
	await _test_race()
	await _test_fail_and_abandon()

	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	await _physics_frames(90)
	print("TESTS %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _test_generator() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var types: Array[ContractTypeData] = []
	for path: String in ContractManager.DEFAULT_TYPES:
		types.append(load(path) as ContractTypeData)
	var catalog: LootCatalog = Inventory.get_catalog()
	var ok_rarity: bool = true
	var ok_distance: bool = true
	for i: int in 40:
		var contract: Contract = ContractGenerator.make(rng, types, _roofs, Vector3.ZERO, catalog)
		if _rarity_index(contract.reward_rarity.id) < _rarity_index(contract.type.reward_min_rarity):
			ok_rarity = false
		var dist: float = Vector2(contract.site.x, contract.site.z).length()
		if dist < contract.type.min_distance - 1.0 or dist > contract.type.max_distance + 1.0:
			ok_distance = false
	_check(ok_rarity, "nagroda ma co najmniej minimalną rzadkość typu")
	_check(ok_distance, "cel zlecenia jest w zasięgu typu")
	var race: Contract = ContractGenerator.make(rng, types, _roofs, Vector3.ZERO, catalog, &"race")
	_check(race.checkpoints.size() == race.type.checkpoint_count and race.time_limit > race.type.race_time_bonus,
			"wyścig ma %d pierścieni i limit %.0f s" % [race.checkpoints.size(), race.time_limit])


func _test_credits() -> void:
	Inventory.add_credits(50)
	_check(Inventory.has_carried() and Inventory.carried_credits == 50, "kredyty trafiają do niesionego łupu")
	Inventory.deliver()
	_check(Inventory.stash_credits == 50 and Inventory.carried_credits == 0, "kredyty dostarczone do schowka")
	Inventory.add_credits(30)
	Inventory.lose_carried()
	_check(Inventory.carried_credits == 0 and Inventory.stash_credits == 50, "niesione kredyty przepadają po śmierci")
	Inventory.reset()


func _test_elite() -> void:
	var contract: Contract = _manager.create_contract(&"elite", Vector3.ZERO)
	_check(_manager.accept(contract) and _manager.active == contract, "przyjęcie zlecenia na elitę")
	await _physics_frames(3)
	var elite: Enemy = null
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy != null and enemy.is_elite:
			elite = enemy
	_check(elite != null and elite.max_health > 200.0, "na dachu czeka elitarna maszyna")
	_check(_manager.get_objective_position().distance_to(elite.get_aim_point()) < 0.1, "znacznik celu wskazuje elitę")
	var before: int = _completed
	await _kill(elite)
	_check(_completed == before + 1 and _manager.active == null, "zniszczenie elity kończy zlecenie")
	var reward: ModItem = Inventory.carried_mods.back() if not Inventory.carried_mods.is_empty() else null
	_check(reward != null and _rarity_index(reward.rarity.id) >= _rarity_index(&"rare")
			and Inventory.carried_credits > 0 and Inventory.carried_scrap > 0,
			"nagroda: moduł min. rzadki, złom i kredyty (%d kr)" % Inventory.carried_credits)
	_check(_manager.offers.size() == 3, "tablica uzupełniona po zleceniu")


func _test_sabotage() -> void:
	_manager.accept(_manager.create_contract(&"sabotage", Vector3.ZERO))
	await _physics_frames(3)
	var transmitter: TransmitterEnemy = null
	for child: Node in _manager.get_children():
		if child is TransmitterEnemy:
			transmitter = child as TransmitterEnemy
	_check(transmitter != null, "na dachu stoi nadajnik")
	var before: int = _completed
	await _kill(transmitter)
	_check(_completed == before + 1, "zniszczenie nadajnika kończy sabotaż")


func _test_data() -> void:
	_manager.accept(_manager.create_contract(&"data", Vector3.ZERO))
	await _physics_frames(3)
	var core: DataCore = null
	for child: Node in _manager.get_children():
		if child is DataCore:
			core = child as DataCore
	_check(core != null, "na dachu leży rdzeń danych")
	_player.global_position = core.global_position
	_player.velocity = Vector3.ZERO
	await _physics_frames(5)
	_check(_manager.carrying_data, "dotknięcie rdzenia go podnosi")
	_check(_manager.get_objective_position().distance_to(Vector3(0, 2, 0)) < 0.1, "z rdzeniem cel wskazuje bazę")
	var hunted: bool = false
	for i: int in 420:
		for child: Node in _manager.get_children():
			var drone := child as DroneEnemy
			if drone != null and drone.is_alert:
				hunted = true
		if hunted:
			break
		await _physics_frames(1)
	_check(hunted, "gdy niesiesz rdzeń, nadlatuje dron łowca")
	var before: int = _completed
	_player.health.reset()
	Inventory.set_in_base(true)
	await _physics_frames(2)
	Inventory.set_in_base(false)
	_check(_completed == before + 1, "dostarczenie rdzenia do bazy kończy zlecenie")


func _test_race() -> void:
	var contract: Contract = _manager.create_contract(&"race", Vector3.ZERO)
	_manager.accept(contract)
	await _physics_frames(3)
	_check(not _manager.race_started, "wyścig startuje dopiero w pierwszym pierścieniu")
	var before: int = _completed
	for point: Vector3 in contract.checkpoints:
		_player.global_position = point - Vector3(0, 1.0, 0)
		_player.velocity = Vector3.ZERO
		await _physics_frames(4)
	_check(_completed == before + 1, "przelot przez wszystkie pierścienie kończy wyścig")


func _test_fail_and_abandon() -> void:
	Inventory.add_credits(10)
	_manager.accept(_manager.create_contract(&"race", Vector3.ZERO))
	var before: int = _failed
	EventBus.player_died.emit()
	_check(_failed == before + 1 and _manager.active == null, "śmierć: zlecenie przepada (%s)" % _last_reason)
	_check(not Inventory.has_carried(), "śmierć: niesiona nagroda przepada")

	# Elita z eskortą tuż obok gracza: po śmierci nikt nie goni go na respawn.
	var hunt: Contract = _manager.create_contract(&"elite", Vector3.ZERO)
	_manager.accept(hunt)
	await _physics_frames(3)
	var hunt_enemies: Array[Enemy] = []
	for child: Node in _manager.get_children():
		if child is Enemy:
			hunt_enemies.append(child as Enemy)
	_player.global_position = hunt_enemies[0].global_position + Vector3(3, 0, 0)
	EventBus.player_died.emit()
	await _physics_frames(2)
	var alive: int = 0
	for enemy: Enemy in hunt_enemies:
		if is_instance_valid(enemy):
			alive += 1
	_check(hunt_enemies.size() > 0 and alive == 0, "śmierć na polowaniu: elita i eskorta znikają (%d)" % alive)
	_player.global_position = Vector3(0, 0.1, 0)

	_manager.accept(_manager.create_contract(&"sabotage", Vector3.ZERO))
	await _physics_frames(2)
	_manager.abandon()
	await _physics_frames(2)
	var leftovers: int = 0
	for child: Node in _manager.get_children():
		if child is TransmitterEnemy:
			leftovers += 1
	_check(_manager.active == null and leftovers == 0, "porzucenie sprząta cele zlecenia")

	_player.global_position = Vector3(0, 0.1, 0)
	_manager.spawn_signal()
	_check(_manager.pending_signal != null and _manager.pending_signal.from_signal, "w mieście pojawia się sygnał")
	_check(_manager.accept_signal() and _manager.active != null and _manager.pending_signal == null,
			"przyjęcie sygnału zaczyna zlecenie")
	_manager.abandon()
	await _physics_frames(2)


func _kill(enemy: Enemy) -> void:
	for i: int in 60:
		if not is_instance_valid(enemy) or not enemy.is_alive():
			break
		for part_name: StringName in [&"torso", &"core", &"base"]:
			var part: EnemyPart = enemy.get_part(part_name)
			if part != null:
				part.apply_hit(80.0, part.global_position, Vector3.UP, Vector3.FORWARD, 1.0)
				break
		await _physics_frames(1)


func _rarity_index(id: StringName) -> int:
	var rarities: Array[RarityData] = Inventory.get_catalog().rarities
	for i: int in rarities.size():
		if rarities[i].id == id:
			return i
	return -1


## Płaska ziemia i 10 budynków w pierścieniu 50–170 m od bazy (środek świata).
func _build_city() -> void:
	_add_box(Vector3(0, -0.5, 0), Vector3(500, 1, 500))
	for i: int in 10:
		var angle: float = TAU * i / 10.0
		var dist: float = 50.0 + 13.0 * i
		var height: float = 10.0 + (i % 3) * 4.0
		var center := Vector3(cos(angle) * dist, height * 0.5, sin(angle) * dist)
		var size := Vector3(16, height, 16)
		_add_box(center, size)
		_roofs.append(AABB(Vector3(center.x - 8.0, 0.0, center.z - 8.0), size))


func _add_box(pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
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
