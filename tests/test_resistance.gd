extends Node
## Test ruchu oporu: wpływy (dostawa, zlecenia, mechy), projekty, przepustki korporacyjne,
## kryjówka (otwarcie, dostawa, zaopatrzenie, odrodzenie), zbieracz łupu, sieć informatorów, zapis.
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")

var _failures: int = 0
var _catalog: LootCatalog
var _data: ResistanceData


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	_catalog = Inventory.get_catalog()
	_data = Inventory.get_resistance()

	_test_influence()
	_test_projects()
	_test_keycards()
	await _test_collector()
	_test_informants()
	_test_save_load()
	await _test_safehouse()

	if _failures == 0:
		print("TESTS PASSED")
		get_tree().quit(0)
	else:
		print("TESTS FAILED: %d" % _failures)
		get_tree().quit(1)


func _test_influence() -> void:
	Inventory.reset()
	_check(Inventory.get_influence_level() == 1 and Inventory.influence == 0, "start: poziom wpływów 1")
	var gains: Array[int] = []
	Inventory.influence_gained.connect(func(amount: int, _up: bool) -> void: gains.append(amount))
	Inventory.add_mod(_make_mod(&"rare"))
	Inventory.add_mod(_make_mod(&"common"))
	Inventory.add_scrap(25)
	Inventory.add_credits(60)
	Inventory.deliver()
	# rzadki 8 + zwykły 2 + 25 złomu / 10 = 2 + 60 kr / 25 = 2
	_check(Inventory.influence == 14 and gains == [14], "dostawa łupu daje wpływy (%d)" % Inventory.influence)
	EventBus.contract_completed.emit(Contract.new())
	_check(Inventory.influence == 14 + _data.contract_influence, "wykonane zlecenie daje wpływy")
	var mech := (load("res://scenes/enemies/mech.tscn") as PackedScene).instantiate() as MechEnemy
	EventBus.enemy_killed.emit(mech, null)
	mech.free()
	_check(Inventory.influence == 14 + _data.contract_influence + 40, "zniszczony mech daje wpływy (%d)" % Inventory.influence)
	_check(Inventory.get_influence_level() == 2, "84 wpływów = poziom 2")
	Inventory.add_mod(_make_mod(&"legendary"))
	Inventory.lose_carried()
	_check(Inventory.influence == 84, "łup stracony po śmierci nie daje wpływów")
	for node: Node in get_tree().get_nodes_in_group(LootCache.GROUP):
		node.queue_free()


func _test_projects() -> void:
	Inventory.reset()
	Inventory.stash_credits = 1000
	_check(Inventory.buy_project(&"informants") and Inventory.get_project_level(&"informants") == 1
			and Inventory.stash_credits == 800, "sieć informatorów poziom 1 za 200 kr")
	_check(not Inventory.buy_project(&"informants") and Inventory.project_block_reason(&"informants") == "wymaga wpływów 2",
			"poziom 2 wymaga wpływów 2")
	Inventory.add_influence(60)
	_check(Inventory.buy_project(&"informants") and Inventory.get_project_level(&"informants") == 2, "z wpływami 2 można dalej")
	Inventory.stash_credits = 10
	Inventory.add_influence(500)
	_check(not Inventory.buy_project(&"informants") and Inventory.project_block_reason(&"informants") == "za mało kredytów",
			"bez kredytów projekt stoi")


func _test_keycards() -> void:
	Inventory.reset()
	Inventory.add_keycards(2)
	_check(Inventory.carried_keycards == 2 and Inventory.has_carried(), "przepustki są niesionym łupem")
	var dropped: Array[int] = []
	var on_drop := func(_m: Array[ModItem], _s: int, _c: int, keycards: int) -> void: dropped.append(keycards)
	Inventory.carried_dropped.connect(on_drop)
	Inventory.lose_carried()
	Inventory.carried_dropped.disconnect(on_drop)
	_check(Inventory.carried_keycards == 0 and dropped == [2], "po śmierci przepustki zostają w skrzynce")
	Inventory.recover([], 0, 0, 2)
	Inventory.deliver()
	_check(Inventory.stash_keycards == 2, "dostarczone przepustki trafiają do schowka")
	# Mech zawsze zostawia przepustkę; inne tabele bez szansy nic nie losują dodatkowo.
	var mech_table := load("res://resources/loot_tables/mech_loot.tres") as LootTable
	_check(mech_table.keycard_chance >= 1.0 and mech_table.influence == 40, "mech: przepustka i wpływy w tabeli łupu")
	var dropper := LootDropper.new()
	dropper.random_seed = 7
	add_child(dropper)
	dropper.drop_at(Vector3(0, 50, 0), mech_table)
	var cards: int = 0
	for child: Node in get_children():
		if child is LootPickup and (child as LootPickup).keycards > 0:
			cards += 1
		if child is LootPickup:
			child.queue_free()
	dropper.queue_free()
	_check(cards == 1, "z mecha wypada przepustka")
	var elite := load("res://resources/contracts/elite_hunt.tres") as ContractTypeData
	var rng := RandomNumberGenerator.new()
	var roofs: Array[AABB] = [AABB(Vector3(100, 0, 0), Vector3(20, 30, 20))]
	var contract: Contract = ContractGenerator.make(rng, [elite] as Array[ContractTypeData], roofs, Vector3.ZERO, _catalog)
	_check(contract.reward_keycards == 1 and contract.get_reward_text().ends_with("1 przepustka"),
			"polowanie na elitę daje przepustkę: %s" % contract.get_reward_text())


func _test_collector() -> void:
	Inventory.reset()
	var mod: ModItem = _make_mod(&"rare")
	Inventory.add_mod(mod)
	Inventory.add_scrap(50)
	Inventory.add_credits(100)
	Inventory.add_keycards(1)
	var dropper := LootDropper.new()
	add_child(dropper)
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	await get_tree().physics_frame
	Inventory.lose_carried()
	await get_tree().process_frame
	var cache: LootCache = LootCache.find(get_tree())
	_check(cache != null and cache.keycards == 1, "skrzynka po śmierci ma przepustkę")
	var kept: Vector2i = Inventory.get_collector_return(50, 100)
	_check(kept == Vector2i(35, 70), "zbieracz bierze 30%% złomu i kredytów (%s)" % kept)
	_check(cache.send_collector(), "zbieracz rusza po skrzynkę")
	await get_tree().process_frame
	_check(LootCache.find(get_tree()) == null and Inventory.is_collector_busy(), "skrzynka znika, zbieracz w drodze")
	_check(absf(Inventory.get_collector_time_left() - _data.get_collector_time(0)) < 0.5, "powrót po 60 s")
	Inventory.collector_job["time"] = 0.05
	await get_tree().create_timer(0.2).timeout
	_check(not Inventory.is_collector_busy() and Inventory.stash_mods.has(mod) and Inventory.stash_scrap == 35
			and Inventory.stash_credits == 70 and Inventory.stash_keycards == 1,
			"zbieracz oddaje moduły i przepustki w całości, złom i kredyty po działce")
	Inventory.projects["collectors"] = 2
	_check(is_equal_approx(Inventory.get_collector_cut(), 0.1) and is_equal_approx(Inventory.get_collector_time(), 20.0),
			"projekt Zbieracze zmniejsza działkę i czas")
	player.queue_free()
	dropper.queue_free()
	await get_tree().process_frame


func _test_informants() -> void:
	Inventory.reset()
	var manager := ContractManager.new()
	manager.random_seed = 3
	add_child(manager)
	var roofs: Array[AABB] = []
	for i: int in 8:
		roofs.append(AABB(Vector3(80 + i * 30, 0, 40), Vector3(20, 30, 20)))
	manager.setup(roofs, Vector3.ZERO)
	_check(manager.offers.size() == 3, "tablica: 3 oferty")
	Inventory.projects["informants"] = 1
	Inventory.resistance_changed.emit()
	_check(manager.offers.size() == 4, "informatorzy: 4 oferty")
	Inventory.projects["informants"] = 4
	var rare_index: int = _catalog.rarities.find(_catalog.get_rarity(&"rare"))
	var ok: bool = true
	for i: int in 20:
		var contract: Contract = manager.create_contract(&"sabotage", Vector3.ZERO)
		ok = ok and _catalog.rarities.find(contract.reward_rarity) >= rare_index
	_check(ok, "informatorzy poziom 4: nagrody o rzadkość wyżej")
	manager.queue_free()


func _test_save_load() -> void:
	Inventory.reset()
	Inventory.save_path = "user://test_resistance_save.json"
	Inventory.influence = 333
	Inventory.projects["informants"] = 2
	Inventory.safehouses.append(1)
	Inventory.stash_keycards = 3
	Inventory.collector_job = {"mods": [_make_mod(&"uncommon")] as Array[ModItem], "scrap": 5, "credits": 7,
			"keycards": 1, "time": 12.0}
	Inventory.save_game()
	Inventory.reset()
	Inventory.load_game()
	_check(Inventory.influence == 333 and Inventory.get_project_level(&"informants") == 2
			and Inventory.is_safehouse_unlocked(1) and Inventory.stash_keycards == 3, "zapis: wpływy, projekty, kryjówki, przepustki")
	_check(Inventory.is_collector_busy() and (Inventory.collector_job["mods"] as Array[ModItem]).size() == 1
			and is_equal_approx(Inventory.get_collector_time_left(), 12.0), "zapis: zbieracz w drodze")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Inventory.save_path))
	Inventory.save_path = "user://save.json"
	Inventory.reset()


func _test_safehouse() -> void:
	Inventory.reset()
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	shape.shape = box
	shape.position.y = -0.5
	floor_body.add_child(shape)
	add_child(floor_body)
	var house := Safehouse.new()
	house.index = 0
	house.area_size = Vector3(8, 3.4, 8)
	house.position = Vector3(20, 0, 0)
	house.spawn_point = Vector3(20, 0, 0)
	house.terminal_point = Vector3(22.5, 0, 0)
	add_child(house)
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	player.set_spawn(Transform3D(Basis.IDENTITY, Vector3(-20, 0.1, 0)))
	player.global_position = Vector3(19, 0.1, 1)
	await _physics_frames(5)
	_check(house.is_player_inside() and not Inventory.in_base, "zamknięta kryjówka to nie baza")
	_check(Inventory.safehouse_block_reason(0).begins_with("brak przepustek"), "bez przepustki nie otworzysz")
	Inventory.stash_keycards = 1
	Inventory.stash_credits = 299
	_check(Inventory.safehouse_block_reason(0).begins_with("za mało kredytów"), "bez kredytów nie otworzysz")
	Inventory.stash_credits = 400
	Input.action_press(&"interact")
	await _physics_frames(1)
	Input.action_release(&"interact")
	await _physics_frames(2)
	_check(house.is_unlocked() and Inventory.stash_credits == 100 and Inventory.stash_keycards == 0,
			"[F] w kryjówce otwiera ją za 300 kr i przepustkę")
	_check(Inventory.in_base and Inventory.in_safehouse, "otwarta kryjówka: bezpieczna strefa")
	Inventory.add_scrap(12)
	await _physics_frames(2)
	_check(Inventory.stash_scrap == 12 and not Inventory.has_carried(), "kryjówka dostarcza łup")
	# Zaopatrzenie: okno bazy otwiera się na samym mini-handlarzu.
	var workshop := (load("res://scenes/ui/workshop.tscn") as PackedScene).instantiate() as Control
	add_child(workshop)
	workshop.call("open_supplies")
	await get_tree().process_frame
	await get_tree().process_frame
	var tabs: Dictionary = workshop.get("_kind_buttons") as Dictionary
	var shop := workshop.get("_shop") as ShopPanel
	_check(shop.visible and shop.supplies_only and not (tabs[&"rifle"] as Button).visible
			and (tabs[&"shop"] as Button).visible, "w kryjówce okno pokazuje tylko zaopatrzenie")
	workshop.call("close")
	workshop.call("open")
	workshop.call("_select_kind", &"resistance")
	await get_tree().process_frame
	await get_tree().process_frame
	var panel := workshop.get("_resistance") as ResistancePanel
	_check(panel.visible and (tabs[&"rifle"] as Button).visible and not shop.supplies_only, "zakładka RUCH OPORU w bazie")
	workshop.call("close")
	workshop.queue_free()
	# Odrodzenie: bliżej kryjówki niż bazy.
	player.global_position = Vector3(10, 0.1, 5)
	await _physics_frames(3)
	player.respawn()
	await _physics_frames(3)
	_check(player.global_position.distance_to(house.spawn_point) < 0.3, "odrodzenie w kryjówce bliżej miejsca śmierci")
	player.global_position = Vector3(-15, 0.1, 5)
	await _physics_frames(3)
	player.respawn()
	await _physics_frames(3)
	_check(player.global_position.distance_to(Vector3(-20, 0.1, 0)) < 0.3 and not Inventory.in_base,
			"odrodzenie w bazie, gdy jest bliżej")
	player.queue_free()


func _make_mod(rarity: StringName) -> ModItem:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	return ModGenerator.roll(rng, _catalog, &"rifle", &"", _catalog.get_rarity(rarity))


func _physics_frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
