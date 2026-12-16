extends Node
## Test tarczy energetycznej: pochłanianie, pęknięcie, opóźnienie i szybkość odnowy, moduły tarczy
## (statystyki, zapis, losowanie), zakładka TARCZA w warsztacie.
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")

var _failures: int = 0
var _player: Player
var _catalog: LootCatalog


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	_catalog = Inventory.get_catalog()
	_build_floor()
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	await _physics_frames(5)

	_test_absorb()
	await _test_recharge()
	_test_mods()
	_test_catalog()
	await _test_workshop()

	if _failures == 0:
		print("TESTS PASSED")
		get_tree().quit(0)
	else:
		print("TESTS FAILED: %d" % _failures)
		get_tree().quit(1)


func _test_absorb() -> void:
	var shield: EnergyShield = _player.shield
	_check(is_equal_approx(shield.shield, 50.0), "tarcza pełna na starcie (%.0f)" % shield.shield)
	var hp: float = _player.health.health
	_player.take_damage(20.0, Vector3(0, 1, -5))
	_check(is_equal_approx(shield.shield, 36.0), "tarcza przejmuje 70%% trafienia (%.1f)" % shield.shield)
	_check(is_equal_approx(_player.health.health, hp - 6.0), "reszta (30%%) idzie w zdrowie (%.1f)" % _player.health.health)
	# Trafienie większe niż ładunek: tarcza pęka, nadwyżka przechodzi na zdrowie.
	var broke: Array[bool] = [false]
	shield.broken.connect(func() -> void: broke[0] = true, CONNECT_ONE_SHOT)
	hp = _player.health.health
	_player.take_damage(80.0, Vector3(0, 1, -5))
	_check(shield.shield == 0.0 and broke[0], "duże trafienie rozbija tarczę")
	_check(is_equal_approx(_player.health.health, hp - 44.0), "nadwyżka ponad ładunek trafia w zdrowie (%.1f)" % (hp - _player.health.health))
	hp = _player.health.health
	_player.take_damage(10.0, Vector3(0, 1, -5))
	_check(is_equal_approx(_player.health.health, hp - 10.0), "pusta tarcza nic nie pochłania")


func _test_recharge() -> void:
	var shield: EnergyShield = _player.shield
	await _physics_frames(150)  # 2,5 s < 3 s opóźnienia
	_check(shield.shield == 0.0, "przed upływem opóźnienia tarcza się nie odnawia")
	await _physics_frames(60)  # +1 s: 0,5 s odnowy po 25/s
	_check(shield.shield > 8.0 and shield.shield < 18.0 and shield.is_recharging(),
			"po opóźnieniu tarcza się odnawia (%.1f)" % shield.shield)
	await _physics_frames(150)
	_check(is_equal_approx(shield.shield, 50.0) and not shield.is_recharging(), "tarcza wraca do pełna")
	_player.take_damage(5.0, Vector3.ZERO)
	_player.respawn()
	_check(is_equal_approx(shield.shield, 50.0), "odrodzenie przywraca tarczę")


func _test_mods() -> void:
	var shield: EnergyShield = _player.shield
	var emitter: ModItem = _make_mod(&"emitter", {&"shield_capacity": 20.0, &"shield_absorb": 10.0})
	var regulator: ModItem = _make_mod(&"regulator", {&"shield_recharge_delay": -20.0, &"shield_recharge_rate": 40.0})
	Inventory.stash_mods.append(emitter)
	Inventory.stash_mods.append(regulator)
	Inventory.equip(emitter)
	Inventory.equip(regulator)
	_check(is_equal_approx(shield.data.capacity, 60.0) and is_equal_approx(shield.shield, 60.0),
			"emiter zwiększa pojemność (%.0f)" % shield.data.capacity)
	_check(is_equal_approx(shield.get_absorb_fraction(), 0.77), "emiter zwiększa pochłanianie (%.2f)" % shield.get_absorb_fraction())
	_check(is_equal_approx(shield.data.recharge_delay, 2.4) and is_equal_approx(shield.data.recharge_rate, 35.0),
			"regulator skraca opóźnienie i przyspiesza odnowę")
	_check(shield.base_data.capacity == 50.0, "dane bazowe tarczy bez zmian")

	# Zapis i odczyt modułów tarczy.
	var data: Dictionary = emitter.to_dict()
	var loaded: ModItem = ModItem.from_dict(data, _catalog)
	_check(loaded != null and loaded.weapon_kind == EnergyShield.KIND and loaded.slot == &"emitter"
			and loaded.affixes.size() == 2, "moduł tarczy zapisuje się i wczytuje")

	Inventory.unequip(EnergyShield.KIND, &"emitter")
	Inventory.unequip(EnergyShield.KIND, &"regulator")
	_check(is_equal_approx(shield.data.capacity, 50.0), "zdjęcie modułów przywraca bazowe statystyki")


func _test_catalog() -> void:
	_check(_catalog.get_slots(EnergyShield.KIND) == PackedStringArray(["emitter", "capacitor", "regulator"]),
			"tarcza ma 3 sloty: emiter, kondensator, regulator")
	for slot: String in _catalog.get_slots(EnergyShield.KIND):
		_check(_catalog.affixes_for(EnergyShield.KIND, StringName(slot)).size() >= 2, "slot %s ma co najmniej 2 cechy" % slot)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var found: bool = false
	for i: int in 60:
		var mod: ModItem = ModGenerator.roll(rng, _catalog)
		if mod.weapon_kind == EnergyShield.KIND:
			found = true
			for entry: Dictionary in mod.affixes:
				_check((entry["affix"] as AffixData).weapon_kind == EnergyShield.KIND, "cechy modułu tarczy są cechami tarczy")
			break
	_check(found, "moduły tarczy wypadają z losowania")


func _test_workshop() -> void:
	var workshop := (load("res://scenes/ui/workshop.tscn") as PackedScene).instantiate() as Control
	add_child(workshop)
	Inventory.set_in_base(true)
	workshop.call("open")
	var tabs: Dictionary = workshop.get("_kind_buttons") as Dictionary
	_check(tabs.has(EnergyShield.KIND) and (tabs[EnergyShield.KIND] as Button).text == "TARCZA", "warsztat ma zakładkę TARCZA")
	(tabs[EnergyShield.KIND] as Button).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var slots := workshop.get("_slot_box") as VBoxContainer
	var count: int = 0
	for child: Node in slots.get_children():
		if not child.is_queued_for_deletion():
			count += 1
	_check(count == 3, "zakładka TARCZA ma 3 sloty (%d)" % count)
	var summary := workshop.get("_summary") as Label
	_check(summary.text.begins_with("TARCZA: 50 pkt"), "podsumowanie pokazuje statystyki tarczy")
	workshop.call("close")
	workshop.queue_free()
	Inventory.set_in_base(false)


func _make_mod(slot: StringName, values: Dictionary) -> ModItem:
	var mod := ModItem.new()
	mod.weapon_kind = EnergyShield.KIND
	mod.slot = slot
	mod.rarity = _catalog.rarities[1]
	for id: StringName in values:
		mod.affixes.append({"affix": _catalog.get_affix(id), "value": values[id]})
	return mod


func _build_floor() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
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
