extends Node
## Test menu pauzy i trybu deweloperskiego: Esc otwiera/zamyka menu i pauzuje grę, nie otwiera go przy
## otwartym oknie bazy, Esc na stronie trybu deweloperskiego wraca do menu; kody (nieśmiertelność także
## przy upadku, nieskończony gaz i psi, ślepi wrogowie), zasoby do schowka, moduł o wybranym rodzaju,
## slocie i rzadkości, odblokowanie broni, zabicie wrogów w pobliżu, tempo gry, reset flag.
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const WORKSHOP_SCENE: PackedScene = preload("res://scenes/ui/workshop.tscn")
const PAUSE_SCENE: PackedScene = preload("res://scenes/ui/pause_menu.tscn")
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")

var _failures: int = 0
var _player: Player
var _workshop: Control
var _menu: PauseMenu
var _panel: DevPanel


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	DevCheats.reset()
	_build_floor()
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	_workshop = WORKSHOP_SCENE.instantiate() as Control
	add_child(_workshop)
	_menu = PAUSE_SCENE.instantiate() as PauseMenu
	add_child(_menu)
	_panel = _menu.get_dev_panel()
	await _physics_frames(5)

	await _test_pause_menu()
	await _test_workshop_blocks_pause()
	await _test_god_mode()
	_test_resources()
	_test_modules()
	_test_unlocks()
	await _test_infinite_gas_and_psi()
	await _test_enemies()
	_test_game_speed()
	_test_reset_flags()

	get_tree().paused = false
	DevCheats.reset()
	# Dźwięk wybuchu zniszczonego strażnika musi wybrzmieć przed wyjściem (inaczej wyciek przy zamknięciu).
	await get_tree().create_timer(2.5).timeout
	if _failures == 0:
		print("TESTS PASSED")
		get_tree().quit(0)
	else:
		print("TESTS FAILED: %d" % _failures)
		get_tree().quit(1)


func _test_pause_menu() -> void:
	await _press_pause()
	_check(_menu.is_open and _menu.visible and get_tree().paused, "Esc otwiera menu pauzy i pauzuje grę")
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "menu zwalnia mysz")
	# Okno bazy nie otwiera się spod menu pauzy.
	Inventory.set_in_base(true)
	await _press(&"interact")
	_check(not (_workshop.get("is_open") as bool), "interakcja przy otwartym menu nie otwiera okna bazy")
	Inventory.set_in_base(false)
	await _press_pause()
	_check(not _menu.is_open and not _menu.visible and not get_tree().paused, "drugie Esc zamyka menu i wznawia grę")
	# Strona trybu deweloperskiego: Esc wraca do strony głównej, kolejne zamyka menu.
	_menu.open()
	_menu.show_dev_page()
	_check(_menu.is_dev_page_open() and _panel.is_visible_in_tree(), "przycisk TRYB DEWELOPERSKI pokazuje panel")
	await _press_pause()
	_check(_menu.is_open and not _menu.is_dev_page_open(), "Esc w panelu deweloperskim wraca do menu")
	await _press_pause()
	_check(not _menu.is_open and not get_tree().paused, "Esc w menu głównym zamyka menu")


func _test_workshop_blocks_pause() -> void:
	_workshop.call("open")
	_check(get_tree().paused, "okno bazy pauzuje grę")
	await _press_pause()
	_check(not (_workshop.get("is_open") as bool), "Esc zamyka okno bazy")
	_check(not _menu.is_open and not get_tree().paused, "Esc przy otwartym oknie bazy nie otwiera menu pauzy")


func _test_god_mode() -> void:
	_panel.set_cheat(&"god_mode", true)
	_check(DevCheats.god_mode and DevCheats.any_active(), "przełącznik włącza nieśmiertelność")
	var health: float = _player.health.health
	var shield: float = _player.shield.shield
	_player.take_damage(60.0, _player.global_position + Vector3(0, 1, -3))
	_check(is_equal_approx(_player.health.health, health) and is_equal_approx(_player.shield.shield, shield),
			"nieśmiertelność: obrażenia ignorowane")
	var start: Vector3 = _player.global_position
	_player.global_position = Vector3(start.x, _player.fall_death_y - 5.0, start.z)
	await _physics_frames(3)
	_check(_player.health.is_alive() and _player.global_position.y > _player.fall_death_y,
			"nieśmiertelność: upadek przenosi na bezpieczną pozycję (y %.1f)" % _player.global_position.y)
	_panel.set_cheat(&"god_mode", false)
	_player.take_damage(60.0, _player.global_position + Vector3(0, 1, -3))
	_check(_player.health.health + _player.shield.shield < health + shield, "bez kodu obrażenia działają")
	_panel.call("_restore_player")
	_check(is_equal_approx(_player.health.health, _player.health.max_health)
			and is_equal_approx(_player.shield.shield, _player.shield.data.capacity), "pełne zdrowie i tarcza")


func _test_resources() -> void:
	Inventory.dev_add_stash_credits(1000)
	Inventory.dev_add_stash_scrap(500)
	Inventory.dev_add_stash_keycards(5)
	_check(Inventory.stash_credits == 1000 and Inventory.stash_scrap == 500 and Inventory.stash_keycards == 5,
			"kredyty, złom i przepustki trafiają do schowka")
	_check(Inventory.carried_credits == 0 and Inventory.carried_scrap == 0, "niesione bez zmian")
	var level: int = Inventory.get_influence_level()
	Inventory.dev_add_influence_level()
	_check(Inventory.get_influence_level() == level + 1, "wpływy do następnego poziomu (%d)" % Inventory.get_influence_level())
	var points: int = Inventory.get_skill_points()
	Inventory.dev_add_levels(5)
	_check(Inventory.get_skill_points() == points + 5, "+5 punktów umiejętności (%d)" % Inventory.get_skill_points())
	Inventory.set_ammo(0)
	Inventory.set_shells(0)
	Inventory.set_sniper_ammo(0)
	Inventory.dev_fill_ammo()
	_check(Inventory.ammo == Inventory.get_ammo_cap() and Inventory.shells == Inventory.get_shell_cap()
			and Inventory.sniper_ammo == Inventory.get_sniper_cap(), "pełna amunicja wszystkich rodzajów")
	Inventory.dev_add_consumables(5)
	_check(Inventory.medkits == 5 and Inventory.gas_cans == 5, "+5 apteczek i kanistrów")
	_panel.refresh()
	_check(_panel.call("_status_text").contains("kredyty 1000"), "panel pokazuje bieżące wartości")


func _test_modules() -> void:
	var catalog: LootCatalog = Inventory.get_catalog()
	var slot := StringName(catalog.get_slots(&"shotgun")[1])
	_panel.select_mod_options(&"shotgun", slot, &"legendary")
	var count: int = Inventory.stash_mods.size()
	var mod: ModItem = _panel.add_selected_mod()
	_check(Inventory.stash_mods.size() == count + 1 and Inventory.stash_mods.has(mod), "moduł trafia do schowka")
	_check(mod.weapon_kind == &"shotgun" and mod.slot == slot and mod.rarity.id == &"legendary",
			"moduł ma wybrany rodzaj, slot i rzadkość (%s/%s/%s)" % [mod.weapon_kind, mod.slot, mod.rarity.id])
	_check(not mod.affixes.is_empty(), "moduł ma cechy")
	_panel.select_mod_options(EnergyShield.KIND, &"", &"common")
	mod = _panel.add_selected_mod()
	_check(mod.weapon_kind == EnergyShield.KIND and catalog.get_slots(EnergyShield.KIND).has(String(mod.slot))
			and mod.rarity.id == &"common", "moduł tarczy z losowym slotem")
	count = Inventory.stash_mods.size()
	for i: int in 5:
		Inventory.dev_add_stash_mod()
	_check(Inventory.stash_mods.size() == count + 5, "+5 losowych modułów")


func _test_unlocks() -> void:
	_check(not Inventory.owns_weapon(&"dmr"), "DM-5 na start zablokowany")
	Inventory.dev_unlock_weapons()
	_check(Inventory.owns_weapon(&"dmr") and Inventory.owns_weapon(&"sniper") and Inventory.owns_weapon(&"battle"),
			"odblokowanie BR-4, DM-5 i SR-9")
	Inventory.dev_unlock_safehouses()
	_check(Inventory.safehouses.size() == Inventory.get_resistance().get_safehouse_count(), "wszystkie kryjówki")
	Inventory.dev_max_projects()
	var maxed: bool = true
	for project: ResistanceProjectData in Inventory.get_resistance().projects:
		maxed = maxed and Inventory.get_project_level(project.id) == project.get_max_level()
	_check(maxed, "wszystkie projekty ruchu oporu na maksimum")


func _test_infinite_gas_and_psi() -> void:
	_panel.set_cheat(&"infinite_gas", true)
	_panel.set_cheat(&"infinite_psi", true)
	_player.gas = 0.0
	_player.psi.energy = 0.0
	await _physics_frames(2)
	_check(is_equal_approx(_player.gas, _player.gas_max), "nieskończony gaz (%.0f)" % _player.gas)
	_check(is_equal_approx(_player.psi.energy, _player.psi.get_data().max_energy),
			"nieskończona psi-energia (%.0f)" % _player.psi.energy)
	_panel.set_cheat(&"infinite_gas", false)
	_panel.set_cheat(&"infinite_psi", false)
	_player.gas = 0.0
	await _physics_frames(2)
	_check(_player.gas < _player.gas_max * 0.5, "bez kodu gaz się nie uzupełnia od razu")


func _test_enemies() -> void:
	_panel.set_cheat(&"god_mode", true)
	_player.global_position = Vector3(0, 0.1, 0)
	_player.rotation.y = 0.0
	var guard := GUARD_SCENE.instantiate() as GuardEnemy
	guard.position = Vector3(0, 0, -12)
	guard.respawn_time = 0.0
	add_child(guard)
	var far := GUARD_SCENE.instantiate() as GuardEnemy
	far.position = Vector3(150, 0, 0)
	far.respawn_time = 0.0
	far.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(far)
	for i: int in 120:
		await _physics_frames(1)
		if guard.is_alert:
			break
	_check(guard.is_alert, "strażnik widzi gracza")
	_panel.set_cheat(&"enemies_blind", true)
	await _physics_frames(20)
	_check(not guard.is_alert, "wrogowie nie widzą gracza: strażnik się uspokaja")
	_panel.set_cheat(&"enemies_blind", false)
	var killed: int = _panel.kill_nearby()
	_check(killed == 1 and not guard.is_alive(), "zabicie wrogów w pobliżu (%d)" % killed)
	_check(far.is_alive(), "wróg dalej niż 100 m zostaje")
	_panel.set_cheat(&"god_mode", false)


func _test_game_speed() -> void:
	_panel.set_game_speed(2.0)
	_check(is_equal_approx(Engine.time_scale, 2.0) and DevCheats.any_active(), "tempo gry ×2")
	Fx.set_slow_motion(0.5)
	_check(is_equal_approx(Engine.time_scale, 1.0), "spowolnienie mnoży tempo gry")
	Fx.set_slow_motion(1.0)
	_check(is_equal_approx(Engine.time_scale, 2.0), "koniec spowolnienia nie kasuje tempa gry")
	_panel.set_game_speed(1.0)
	_check(is_equal_approx(Engine.time_scale, 1.0), "tempo gry ×1")


func _test_reset_flags() -> void:
	DevCheats.god_mode = true
	DevCheats.infinite_gas = true
	DevCheats.infinite_psi = true
	DevCheats.enemies_blind = true
	Fx.set_game_speed(0.5)
	var fresh := PAUSE_SCENE.instantiate() as PauseMenu
	add_child(fresh)
	_check(not DevCheats.god_mode and not DevCheats.infinite_gas and not DevCheats.infinite_psi
			and not DevCheats.enemies_blind and is_equal_approx(Fx.get_game_speed(), 1.0)
			and not DevCheats.any_active(), "nowa gra (menu pauzy) zeruje kody")
	fresh.queue_free()


func _press_pause() -> void:
	await _press(&"pause")


func _press(action: StringName) -> void:
	Input.action_press(action)
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release(action)
	await get_tree().process_frame


func _build_floor() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	shape.shape = box
	shape.position.y = -0.5
	body.add_child(shape)
	add_child(body)


func _physics_frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok: " + label)
	else:
		_failures += 1
		print("  FAIL: " + label)
