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
	_test_crafting()
	await _test_workshop_crafting()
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


## Warsztat: ulepszanie, przekucie i rozbiórka za złom (ceny z `resources/loot/crafting.tres`).
func _test_crafting() -> void:
	Inventory.reset()
	var crafting: CraftingData = Inventory.get_crafting()
	var mod: ModItem = _make_mod(&"rifle", &"barrel", {&"rifle_damage": 10.0, &"rifle_recoil": -20.0})
	Inventory.stash_mods.append(mod)
	var cost: int = Inventory.get_upgrade_cost(mod)
	_check(not Inventory.upgrade_mod(mod) and mod.level == 0, "bez złomu nie ulepszysz modułu")

	Inventory.stash_scrap = 1000
	_check(Inventory.upgrade_mod(mod) and mod.level == 1 and Inventory.stash_scrap == 1000 - cost,
			"ulepszenie kosztuje %d złomu i podnosi poziom" % cost)
	_check(Inventory.get_upgrade_cost(mod) > cost, "kolejny poziom jest droższy (%d)" % Inventory.get_upgrade_cost(mod))
	_check(is_equal_approx(mod.get_value(mod.affixes[0]), 10.0 * crafting.get_level_mult(1)),
			"poziom wzmacnia cechy (%s)" % ", ".join(mod.get_affix_lines()))
	var base: WeaponData = load("res://resources/weapons/rifle_ar7.tres") as WeaponData
	var result := ModGenerator.apply_mods(base, [mod] as Array[ModItem]) as WeaponData
	_check(is_equal_approx(result.damage, base.damage * (1.0 + 0.1 * crafting.get_level_mult(1))),
			"broń dostaje cechy z premią z poziomu (%.2f)" % result.damage)
	while Inventory.upgrade_mod(mod):
		pass
	_check(mod.level == crafting.max_level, "ulepszanie kończy się na +%d" % crafting.max_level)

	var reforge_cost: int = Inventory.get_reforge_cost(mod)
	var kept: AffixData = mod.affixes[1]["affix"] as AffixData
	var scrap: int = Inventory.stash_scrap
	_check(Inventory.reforge_mod(mod, 0) and Inventory.stash_scrap == scrap - reforge_cost,
			"przekucie kosztuje %d złomu" % reforge_cost)
	var new_affix := mod.affixes[0]["affix"] as AffixData
	var pool: Array[AffixData] = _catalog.affixes_for(&"rifle", &"barrel")
	_check(new_affix != kept and pool.has(new_affix) and mod.affixes[1]["affix"] == kept,
			"przekucie wymienia tylko wybraną cechę, bez powtórek (%s)" % new_affix.id)
	_check(Inventory.get_reforge_cost(mod) > reforge_cost, "każde przekucie podnosi cenę kolejnego")
	var valid: bool = true
	for i: int in 30:
		Inventory.stash_scrap = 100000
		Inventory.reforge_mod(mod, i % 2)
		if mod.affixes[0]["affix"] == mod.affixes[1]["affix"]:
			valid = false
	_check(valid, "30 przekuć nigdy nie daje dwóch takich samych cech")

	var saved: Dictionary = mod.to_dict()
	var loaded: ModItem = ModItem.from_dict(saved, _catalog)
	_check(loaded.level == mod.level and loaded.reforges == mod.reforges and loaded.invested_scrap == mod.invested_scrap,
			"zapis pamięta poziom, przekucia i włożony złom")
	var old_save: Dictionary = saved.duplicate()
	old_save.erase("level")
	old_save.erase("reforges")
	old_save.erase("invested")
	_check(ModItem.from_dict(old_save, _catalog).level == 0, "stary zapis bez poziomu wczytuje moduł +0")

	var fresh: ModItem = _make_mod(&"rifle", &"core", {&"rifle_damage": 10.0})
	Inventory.stash_mods.append(fresh)
	Inventory.equip(fresh)
	Inventory.stash_scrap = 0
	_check(Inventory.dismantle_mod(fresh) == 0 and Inventory.is_equipped(fresh), "zamontowanego modułu nie rozbierzesz")
	var refund: int = Inventory.get_dismantle_scrap(mod)
	_check(refund > int(crafting.dismantle_scrap["uncommon"]), "rozbiórka zwraca część włożonego złomu (%d)" % refund)
	_check(Inventory.dismantle_mod(mod) == refund and Inventory.stash_scrap == refund
			and not Inventory.stash_mods.has(mod), "rozbiórka zamienia moduł na złom")

	# Ulepszenie zamontowanego modułu od razu przelicza broń (sygnał equipped_changed).
	var changed: Array[StringName] = []
	var on_changed := func(kind: StringName) -> void: changed.append(kind)
	Inventory.equipped_changed.connect(on_changed)
	Inventory.stash_scrap = 1000
	Inventory.upgrade_mod(fresh)
	Inventory.equipped_changed.disconnect(on_changed)
	_check(changed.has(&"rifle"), "ulepszenie zamontowanego modułu odświeża broń")


## Panel modułu w warsztacie: porównanie z zamontowanym, ulepszanie i rozbiórka z potwierdzeniem.
func _test_workshop_crafting() -> void:
	Inventory.reset()
	Inventory.stash_scrap = 500
	var worn: ModItem = _make_mod(&"rifle", &"core", {&"rifle_damage": 10.0})
	var spare: ModItem = _make_mod(&"rifle", &"core", {&"rifle_damage": 4.0, &"rifle_magazine": 20.0})
	Inventory.stash_mods.append(worn)
	Inventory.equip(worn)
	Inventory.stash_mods.append(spare)
	var workshop := (load("res://scenes/ui/workshop.tscn") as PackedScene).instantiate() as Control
	add_child(workshop)
	Inventory.set_in_base(true)
	workshop.call("open")
	workshop.call("_select_slot", &"core")
	workshop.call("_select_mod", spare)
	await get_tree().process_frame
	var lines: Array = workshop.call("_compare_lines", spare) as Array
	var texts := PackedStringArray()
	for line: Variant in lines:
		texts.append((line as Array)[0] as String)
	_check(texts.size() == 2 and "−6% obrażeń" in texts and "+20% pojemności magazynka" in texts,
			"porównanie z zamontowanym: %s" % ", ".join(texts))
	var detail := workshop.get("_detail_box") as VBoxContainer
	var upgrade: Button = _find_button(detail, "ULEPSZ")
	_check(upgrade != null and not upgrade.disabled, "panel modułu ma przycisk ulepszenia")
	if upgrade != null:
		upgrade.pressed.emit()
	await get_tree().process_frame
	_check(spare.level == 1, "przycisk ulepsza moduł")
	var dismantle: Button = _find_button(detail, "ROZBIERZ")
	if dismantle != null:
		dismantle.pressed.emit()
	await get_tree().process_frame
	_check(Inventory.stash_mods.has(spare), "pierwsze kliknięcie rozbiórki tylko pyta o potwierdzenie")
	dismantle = _find_button(detail, "POTWIERDŹ")
	if dismantle != null:
		dismantle.pressed.emit()
	await get_tree().process_frame
	_check(not Inventory.stash_mods.has(spare), "potwierdzenie rozbiera moduł")
	workshop.call("close")
	workshop.queue_free()
	Inventory.set_in_base(false)


func _find_button(box: Node, prefix: String) -> Button:
	for child: Node in box.get_children():
		var button := child as Button
		if button != null and not button.is_queued_for_deletion() and button.text.begins_with(prefix):
			return button
	return null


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
	await _physics_frames(10)
	await _test_death_cache(player)
	await _physics_frames(60)


## Śmierć zostawia skrzynkę z niesionym łupem w ostatnim miejscu na podłodze; jedna szansa na odzyskanie.
func _test_death_cache(player: Player) -> void:
	player.set_spawn(Transform3D(Basis.IDENTITY, Vector3(-20, 0.1, 0)))
	player.global_position = Vector3(10, 0.1, 10)
	for child: Node in get_children():
		if child is LootPickup:
			child.queue_free()
	await _physics_frames(10)
	Inventory.carried_mods.clear()
	Inventory.carried_scrap = 0
	Inventory.carried_credits = 0
	var lost: ModItem = _make_mod(&"rifle", &"core", {&"rifle_damage": 7.0})
	Inventory.add_mod(lost)
	Inventory.add_scrap(9)
	Inventory.add_credits(30)
	# Gracz zeskakuje z „dachu” i ginie w powietrzu: skrzynka zostaje tam, gdzie ostatnio stał.
	player.global_position = Vector3(10, 6.0, 14)
	await _physics_frames(2)
	player.health.take_damage(10000.0)
	await _physics_frames(2)
	var cache: LootCache = LootCache.find(get_tree())
	_check(not Inventory.has_carried(), "śmierć zabiera niesiony łup")
	_check(cache != null and cache.mods.has(lost) and cache.scrap == 9 and cache.credits == 30,
			"po śmierci zostaje skrzynka z łupem (%s)" % (cache.get_summary() if cache != null else "brak"))
	_check(cache != null and cache.global_position.distance_to(Vector3(10, 0, 10)) < 1.0,
			"skrzynka stoi w ostatnim miejscu na podłodze (%s)" % (cache.global_position if cache != null else Vector3.INF))
	if cache == null:
		return
	player.global_position = cache.global_position + Vector3(0, 0.1, 0)
	await _physics_frames(10)
	_check(Inventory.carried_mods.has(lost) and Inventory.carried_scrap == 9 and Inventory.carried_credits == 30
			and LootCache.find(get_tree()) == null, "podejście do skrzynki oddaje łup do niesionych")

	# Druga śmierć przed odzyskaniem: stara skrzynka znika, nowa ma tylko to, co niesione teraz.
	Inventory.lose_carried()
	var first: LootCache = LootCache.find(get_tree())
	Inventory.add_scrap(4)
	Inventory.lose_carried()
	await get_tree().process_frame
	var second: LootCache = LootCache.find(get_tree())
	_check(not is_instance_valid(first) and second != null and second.scrap == 4 and second.mods.is_empty(),
			"kolejna śmierć kasuje starą skrzynkę (jedna szansa)")
	if second != null:
		second.queue_free()

	# Upadek pod miasto zabija, a łup zostaje na ostatniej podłodze, na której gracz stał.
	player.global_position = Vector3(-12, 0.1, 8)
	await _physics_frames(10)
	Inventory.add_scrap(6)
	var died: Array[bool] = [false]
	var on_died := func() -> void: died[0] = true
	EventBus.player_died.connect(on_died)
	player.global_position = Vector3(-12, player.fall_death_y - 1.0, 8)
	await _physics_frames(3)
	EventBus.player_died.disconnect(on_died)
	var fallen: LootCache = LootCache.find(get_tree())
	_check(died[0] and not Inventory.has_carried(), "upadek pod miasto zabija gracza")
	_check(fallen != null and fallen.scrap == 6 and fallen.global_position.distance_to(Vector3(-12, 0, 8)) < 1.0,
			"łup z upadku leży tam, gdzie gracz ostatnio stał")
	_check(player.global_position.distance_to(Vector3(-20, 0.1, 0)) < 1.0 and player.health.is_alive(),
			"po upadku gracz odradza się w bazie")
	if fallen != null:
		fallen.queue_free()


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
