extends Node
## Test pętli łupu: losowanie modułów, nakładanie na broń, ekwipunek, zapis,
## a w arenie: łup z zabitego wroga, przyciąganie do gracza, dostarczenie do bazy i śmierć.
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")
const SAVE_PATH: String = "user://test_save.json"

var _failures: int = 0
var _catalog: LootCatalog


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.save_path = SAVE_PATH
	Inventory.reset()
	_catalog = Inventory.get_catalog()

	_test_generator()
	_test_apply_mods()
	_test_inventory()
	_test_save_load()
	await _test_arena()

	Inventory.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	print("TESTS %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _test_generator() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var valid: bool = true
	var counts: Dictionary = {}
	for i: int in 400:
		var mod: ModItem = ModGenerator.roll(rng, _catalog)
		counts[mod.rarity.id] = (counts.get(mod.rarity.id, 0) as int) + 1
		if not _catalog.get_slots(mod.weapon_kind).has(mod.slot):
			valid = false
		var pool_size: int = _catalog.affixes_for(mod.weapon_kind, mod.slot).size()
		if mod.affixes.size() != mini(mod.rarity.affix_count, pool_size):
			valid = false
		var seen: Array[AffixData] = []
		for entry: Dictionary in mod.affixes:
			var affix := entry["affix"] as AffixData
			var value: float = entry["value"] as float
			if seen.has(affix) or value < minf(affix.min_percent, affix.max_percent) - 0.5 \
					or value > maxf(affix.min_percent, affix.max_percent) + 0.5:
				valid = false
			seen.append(affix)
	_check(valid, "400 losowych modułów ma poprawne sloty, liczbę cech i wartości")
	_check((counts.get(&"common", 0) as int) > (counts.get(&"rare", 0) as int),
			"zwykłe moduły są częstsze niż rzadkie (%s)" % counts)

	var rng_a := RandomNumberGenerator.new()
	var rng_b := RandomNumberGenerator.new()
	rng_a.seed = 7
	rng_b.seed = 7
	_check(ModGenerator.roll(rng_a, _catalog).to_dict() == ModGenerator.roll(rng_b, _catalog).to_dict(),
			"to samo ziarno daje ten sam moduł")


func _test_apply_mods() -> void:
	var base: WeaponData = load("res://resources/weapons/rifle_ar7.tres") as WeaponData
	var mod: ModItem = _make_mod(&"rifle", &"core", {&"rifle_damage": 10.0, &"rifle_magazine": 20.0})
	var second: ModItem = _make_mod(&"rifle", &"barrel", {&"rifle_damage": 10.0, &"rifle_recoil": -20.0})
	var result := ModGenerator.apply_mods(base, [mod, second] as Array[ModItem]) as WeaponData
	_check(is_equal_approx(result.damage, base.damage * 1.2), "procenty obrażeń się sumują (%.1f)" % result.damage)
	_check(result.magazine_size == roundi(base.magazine_size * 1.2), "magazynek rośnie (%d)" % result.magazine_size)
	_check(result.recoil_pitch_deg < base.recoil_pitch_deg, "odrzut maleje")
	_check(is_equal_approx(base.damage, 14.0), "zasób bazowy pozostaje nietknięty")


func _test_inventory() -> void:
	Inventory.reset()
	var mod_a: ModItem = _make_mod(&"rifle", &"core", {&"rifle_damage": 10.0})
	var mod_b: ModItem = _make_mod(&"rifle", &"core", {&"rifle_fire_rate": 8.0})
	Inventory.add_mod(mod_a)
	Inventory.add_scrap(5)
	Inventory.lose_carried()
	_check(not Inventory.has_carried() and Inventory.stash_mods.is_empty(), "śmierć: niesiony łup przepada")

	Inventory.add_mod(mod_a)
	Inventory.add_mod(mod_b)
	Inventory.add_scrap(5)
	Inventory.deliver()
	_check(Inventory.stash_mods.size() == 2 and Inventory.stash_scrap == 5 and not Inventory.has_carried(),
			"dostarczenie przenosi łup do schowka")
	Inventory.equip(mod_a)
	_check(Inventory.get_equipped(&"rifle", &"core") == mod_a and Inventory.stash_mods.size() == 1,
			"montaż przenosi moduł ze schowka do slotu")
	Inventory.equip(mod_b)
	_check(Inventory.get_equipped(&"rifle", &"core") == mod_b and Inventory.stash_mods.has(mod_a),
			"montaż w zajęty slot oddaje poprzedni moduł do schowka")
	Inventory.lose_carried()
	_check(Inventory.get_equipped(&"rifle", &"core") == mod_b, "śmierć nie zabiera zamontowanych modułów")


func _test_save_load() -> void:
	var before_stash: int = Inventory.stash_mods.size()
	var equipped_dict: Dictionary = Inventory.get_equipped(&"rifle", &"core").to_dict()
	Inventory.save_game()
	Inventory.reset()
	Inventory.load_game()
	_check(Inventory.stash_mods.size() == before_stash and Inventory.stash_scrap == 5, "zapis odtwarza schowek")
	var loaded: ModItem = Inventory.get_equipped(&"rifle", &"core")
	_check(loaded != null and loaded.to_dict() == equipped_dict, "zapis odtwarza zamontowane moduły")


func _test_arena() -> void:
	Inventory.reset()
	_add_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80))
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	var base := ExtractionPoint.new()
	base.position = Vector3(25, 0, 0)
	add_child(base)
	var dropper := LootDropper.new()
	dropper.table = LootTable.new()
	dropper.table.mod_chance = 1.0
	dropper.random_seed = 3
	add_child(dropper)
	var guard := GUARD_SCENE.instantiate() as GuardEnemy
	guard.position = Vector3(0, 0, -3)
	guard.respawn_time = 0.0
	add_child(guard)
	await _physics_frames(10)
	guard.set_physics_process(false)

	# Moduł zwiększa obrażenia broni gracza od razu po zamontowaniu.
	var base_damage: float = player.rifle.data.damage
	var mod: ModItem = _make_mod(&"rifle", &"barrel", {&"rifle_damage": 15.0})
	Inventory.stash_mods.append(mod)
	Inventory.equip(mod)
	_check(player.rifle.data.damage > base_damage, "zamontowany moduł zmienia broń gracza (%.1f -> %.1f)" %
			[base_damage, player.rifle.data.damage])

	var head: EnemyPart = guard.get_part(&"head")
	head.apply_hit(500.0, head.global_position, Vector3.BACK, Vector3.FORWARD, 1.0)
	await _physics_frames(5)
	var pickups: int = 0
	for child: Node in get_children():
		if child is LootPickup:
			pickups += 1
	_check(pickups >= 2, "zabity wróg wyrzuca łup (%d szt.)" % pickups)

	for i: int in 240:
		if not Inventory.carried_mods.is_empty() and Inventory.carried_scrap > 0:
			break
		await _physics_frames(1)
	_check(not Inventory.carried_mods.is_empty() and Inventory.carried_scrap > 0,
			"łup przyciąga się do gracza (%d mod., %d złomu)" % [Inventory.carried_mods.size(), Inventory.carried_scrap])

	var carried: int = Inventory.carried_mods.size()
	player.global_position = base.global_position + Vector3(0, 0.1, 0)
	await _physics_frames(10)
	_check(Inventory.in_base, "gracz jest w bazie")
	_check(not Inventory.has_carried() and Inventory.stash_mods.size() >= carried,
			"wejście do bazy dostarcza łup (schowek: %d)" % Inventory.stash_mods.size())
	player.global_position = Vector3(0, 0.1, 0)
	await _physics_frames(10)
	_check(not Inventory.in_base, "wyjście z bazy")

	# Warsztat: otwiera się w bazie, pauzuje grę i pokazuje 3 sloty.
	var workshop := (load("res://scenes/ui/workshop.tscn") as PackedScene).instantiate() as Control
	add_child(workshop)
	Inventory.set_in_base(true)
	workshop.call("open")
	await get_tree().process_frame
	var slot_box := workshop.get("_slot_box") as VBoxContainer
	_check(get_tree().paused and workshop.visible, "warsztat otwiera się i pauzuje grę")
	_check(slot_box.get_child_count() == 3, "warsztat pokazuje 3 sloty (%d)" % slot_box.get_child_count())
	workshop.call("close")
	_check(not get_tree().paused, "zamknięcie warsztatu wznawia grę")
	Inventory.set_in_base(false)
	await _physics_frames(60)


func _make_mod(kind: StringName, slot: StringName, values: Dictionary) -> ModItem:
	var mod := ModItem.new()
	mod.weapon_kind = kind
	mod.slot = slot
	mod.rarity = _catalog.rarities[1]
	for id: StringName in values:
		mod.affixes.append({"affix": _catalog.get_affix(id), "value": values[id]})
	return mod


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
