extends Node
## Test arsenału: bronie od startu (AR-7, SG-12, P-4, katana), slot 4 = pistolet, zakup BR-4, DM-5 i SR-9 u handlarza,
## zestaw 2 broni głównych (sloty 1 i 3, tylko w bazie), pistolet bez limitu zapasu, DM-5 na amunicji karabinu,
## SR-9 na własnych nabojach i z zamkiem blokującym strzał, półautomat (trzymanie = 1 strzał), luneta,
## BR-4: 20 naboi karabinu, kolimator (celowanie bez lunety), zamek na zaczepie po ostatnim naboju,
## moduły nowych broni, łup (moduły tylko do posiadanych broni, naboje SR-9 z mecha), zakładka ARSENAŁ, zapis.
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const WORKSHOP_SCENE: PackedScene = preload("res://scenes/ui/workshop.tscn")
const TEST_SAVE: String = "user://test_arsenal_save.json"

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

	_test_defaults()
	await _test_pistol()
	_test_buy()
	await _test_loadout()
	await _test_dmr()
	await _test_sniper()
	await _test_scope()
	await _test_battle()
	_test_mods()
	_test_loot()
	await _test_workshop()
	_test_save()

	if _failures == 0:
		print("TESTS PASSED")
		get_tree().quit(0)
	else:
		print("TESTS FAILED: %d" % _failures)
		get_tree().quit(1)


func _test_defaults() -> void:
	for kind: StringName in [&"rifle", &"shotgun", &"pistol", &"katana"]:
		_check(Inventory.owns_weapon(kind), "od startu: %s" % kind)
	_check(not Inventory.owns_weapon(&"dmr") and not Inventory.owns_weapon(&"sniper")
			and not Inventory.owns_weapon(&"battle"), "BR-4, DM-5 i SR-9 trzeba kupić")
	_check(_player.get_weapons() == ([_player.rifle, _player.katana, _player.shotgun, _player.pistol] as Array[Weapon]),
			"noszone: AR-7, katana, SG-12, P-4")
	_check(_player.current_weapon == _player.rifle, "na start w dłoni AR-7")
	_check(Inventory.sniper_ammo == Inventory.get_shop().start_sniper_ammo and Inventory.get_sniper_cap() == 25,
			"zapas naboi SR-9 na start %d/%d" % [Inventory.sniper_ammo, Inventory.get_sniper_cap()])
	_check(_player.pistol.get_kind() == &"pistol" and _player.dmr.get_kind() == &"dmr"
			and _player.sniper.get_kind() == &"sniper" and _player.battle.get_kind() == &"battle", "rodzaje nowych broni")
	_check(_player.get_all_weapons().has(_player.battle), "BR-4 wśród wszystkich broni gracza")
	_check(Inventory.PRIMARY_KINDS.has(&"battle"), "BR-4 może być bronią główną")
	var kinds: PackedStringArray = Inventory.get_loot_kinds()
	_check(kinds.has("pistol") and not kinds.has("dmr") and not kinds.has("sniper") and not kinds.has("battle"),
			"moduły wypadają tylko do posiadanych broni (%s)" % ", ".join(kinds))


func _test_pistol() -> void:
	await _press(&"weapon_slot_4")
	await _physics_frames(5)
	var pistol: HitscanWeapon = _player.pistol
	_check(_player.current_weapon == pistol and _player.get_firearm() == pistol, "klawisz 4 wyciąga pistolet")
	_check(pistol.get_pistol_viewmodel() != null and pistol.get_arms() != null, "P-4 ma model i ręce")
	_check(pistol.has_unlimited_reserve() and pistol.reserve_ammo == HitscanWeapon.UNLIMITED_RESERVE,
			"zapas pistoletu bez limitu")
	var ammo_before: int = Inventory.ammo
	var shells_before: int = Inventory.shells
	# Półautomat: trzymany spust = jeden strzał.
	Input.action_press(&"fire")
	await _physics_frames(40)
	Input.action_release(&"fire")
	await _physics_frames(2)
	_check(pistol.ammo_in_magazine == pistol.data.magazine_size - 1,
			"trzymanie spustu = 1 strzał (%d w magazynku)" % pistol.ammo_in_magazine)
	await _press(&"fire")
	await _physics_frames(2)
	_check(pistol.ammo_in_magazine == pistol.data.magazine_size - 2, "kolejne wciśnięcie = kolejny strzał")
	var left: int = pistol.ammo_in_magazine
	for i: int in left:
		await _physics_frames(10)
		await _press(&"fire")
	await _physics_frames(5)
	_check(pistol.ammo_in_magazine == 0 and pistol.get_pistol_viewmodel().slide_locked, "pusty magazynek: zamek na zaczepie")
	await _press(&"reload")
	await _physics_frames(2)
	_check(pistol.is_reloading and pistol.is_empty_reload(), "przeładowanie z pustego")
	await _physics_frames(int(pistol.get_reload_duration() * 60.0) + 5)
	_check(pistol.ammo_in_magazine == pistol.data.magazine_size and not pistol.get_pistol_viewmodel().slide_locked,
			"pełny magazynek, zamek zwolniony")
	_check(Inventory.ammo == ammo_before and Inventory.shells == shells_before
			and pistol.reserve_ammo == HitscanWeapon.UNLIMITED_RESERVE, "pistolet nie zużywa zapasów")


func _test_buy() -> void:
	var shop: ShopData = Inventory.get_shop()
	_check(shop.get_weapon(&"dmr").price == 250 and shop.get_weapon(&"sniper").price == 450, "ceny: DM-5 250, SR-9 450")
	Inventory.stash_credits = 100
	_check(not Inventory.buy_weapon(&"dmr") and not Inventory.owns_weapon(&"dmr"), "za mało kredytów")
	Inventory.stash_credits = 1000
	_check(Inventory.buy_weapon(&"dmr") and Inventory.owns_weapon(&"dmr") and Inventory.stash_credits == 750,
			"kupno DM-5 (zostało %d kr)" % Inventory.stash_credits)
	_check(Inventory.buy_weapon(&"sniper") and Inventory.owns_weapon(&"sniper") and Inventory.stash_credits == 300,
			"kupno SR-9 (zostało %d kr)" % Inventory.stash_credits)
	_check(not Inventory.buy_weapon(&"sniper") and Inventory.stash_credits == 300, "drugi raz się nie kupi")
	_check(shop.get_weapon(&"battle").price == 150, "cena BR-4: 150 kr")
	_check(Inventory.buy_weapon(&"battle") and Inventory.owns_weapon(&"battle") and Inventory.stash_credits == 150,
			"kupno BR-4 (zostało %d kr)" % Inventory.stash_credits)
	_check(Inventory.get_loot_kinds().has("battle"), "po zakupie moduły BR-4 mogą wypaść")
	_check(not Inventory.buy_weapon(&"rifle"), "AR-7 nie jest na sprzedaż")
	_check(Inventory.get_loot_kinds().has("dmr") and Inventory.get_loot_kinds().has("sniper"),
			"po zakupie moduły DM-5/SR-9 mogą wypaść")


func _test_loadout() -> void:
	await _press(&"weapon_slot_1")
	await _physics_frames(3)
	Inventory.set_in_base(false)
	_check(not Inventory.set_primary(0, &"dmr") and Inventory.get_primary(0) == &"rifle", "poza bazą zestaw się nie zmienia")
	Inventory.set_in_base(true)
	_check(Inventory.set_primary(0, &"dmr") and Inventory.get_primary(0) == &"dmr", "DM-5 w slocie 1")
	await _physics_frames(2)
	_check(_player.get_weapons()[0] == _player.dmr and _player.current_weapon == _player.dmr,
			"klawisz 1 = DM-5, aktywny AR-7 zamieniony na DM-5")
	_check(Inventory.set_primary(1, &"sniper") and _player.get_weapons()[2] == _player.sniper, "SR-9 w slocie 3")
	_check(Inventory.set_primary(0, &"sniper") and Inventory.get_loadout() == ([&"sniper", &"dmr"] as Array[StringName]),
			"broń z drugiego slotu zamienia się miejscami")
	Inventory.set_primary(0, &"dmr")
	_check(Inventory.get_loadout() == ([&"dmr", &"sniper"] as Array[StringName]), "zestaw DM-5 + SR-9")
	_check(_player.get_weapons()[1] == _player.katana and _player.get_weapons()[3] == _player.pistol,
			"katana i pistolet zawsze noszone")
	Inventory.set_in_base(false)
	await _press(&"weapon_slot_3")
	await _physics_frames(3)
	_check(_player.current_weapon == _player.sniper, "klawisz 3 wyciąga SR-9")
	await _press(&"weapon_slot_1")
	await _physics_frames(3)
	_check(_player.current_weapon == _player.dmr, "klawisz 1 wyciąga DM-5")


func _test_dmr() -> void:
	var dmr: HitscanWeapon = _player.dmr
	_check(dmr.get_long_gun_viewmodel() is DmrViewmodel, "DM-5 ma model z lunetą")
	_check(dmr.data.ammo_type == &"rifle" and not dmr.data.automatic, "DM-5: amunicja karabinu, półautomat")
	var ammo_before: int = Inventory.ammo
	Input.action_press(&"fire")
	await _physics_frames(45)
	Input.action_release(&"fire")
	await _physics_frames(2)
	_check(dmr.ammo_in_magazine == dmr.data.magazine_size - 1, "DM-5: trzymanie spustu = 1 strzał")
	await _physics_frames(20)
	await _press(&"reload")
	await _physics_frames(2)
	await _physics_frames(int(dmr.get_reload_duration() * 60.0) + 5)
	_check(dmr.ammo_in_magazine == dmr.data.magazine_size and Inventory.ammo == ammo_before - 1,
			"przeładowanie DM-5 bierze amunicję karabinu (%d -> %d)" % [ammo_before, Inventory.ammo])


func _test_sniper() -> void:
	await _press(&"weapon_slot_3")
	await _physics_frames(3)
	var sniper: HitscanWeapon = _player.sniper
	var vm := sniper.get_long_gun_viewmodel() as SniperViewmodel
	_check(vm != null, "SR-9 ma model z zamkiem")
	_check(sniper.data.ammo_type == &"sniper" and sniper.data.crit_mult > 1.0, "SR-9: własne naboje, premia za krytyk")
	var ammo_before: int = Inventory.ammo
	var sniper_before: int = Inventory.sniper_ammo
	await _press(&"fire")
	await _physics_frames(4)
	_check(sniper.ammo_in_magazine == 4 and sniper.is_busy(), "po strzale zamek w ruchu")
	# Nawet bez odstępu strzałów zamek w ruchu blokuje kolejny strzał.
	sniper.set("_cooldown", 0.0)
	await _press(&"fire")
	await _physics_frames(2)
	_check(sniper.ammo_in_magazine == 4, "strzał zablokowany, póki zamek jest w ruchu")
	for i: int in 120:
		if not sniper.is_busy():
			break
		await _physics_frames(1)
	_check(not sniper.is_busy(), "zamek wraca na miejsce")
	await _physics_frames(30)
	await _press(&"fire")
	await _physics_frames(2)
	_check(sniper.ammo_in_magazine == 3, "po cyklu zamka znów strzela")
	for i: int in 90:
		await _physics_frames(1)
		if not sniper.is_busy():
			break
	await _physics_frames(40)
	await _press(&"reload")
	await _physics_frames(2)
	await _physics_frames(int(sniper.get_reload_duration() * 60.0) + 5)
	_check(sniper.ammo_in_magazine == 5 and Inventory.sniper_ammo == sniper_before - 2 and Inventory.ammo == ammo_before,
			"przeładowanie SR-9 bierze naboje SR-9 (%d -> %d)" % [sniper_before, Inventory.sniper_ammo])
	# Ostatni nabój: łuska zostaje w komorze, przeładowanie z pustego przeładowuje zamek.
	sniper.ammo_in_magazine = 1
	await _physics_frames(2)
	await _press(&"fire")
	await _physics_frames(4)
	_check(sniper.ammo_in_magazine == 0 and vm.needs_cycle and not sniper.is_busy(), "ostatni nabój: zamek do przeładowania")
	await _press(&"reload")
	await _physics_frames(2)
	_check(sniper.is_empty_reload(), "przeładowanie z pustego (z zamkiem)")
	await _physics_frames(int(sniper.get_reload_duration() * 60.0) + 5)
	_check(sniper.ammo_in_magazine == 5 and not vm.needs_cycle, "pełny magazynek, nabój w komorze")


func _test_scope() -> void:
	var sniper: HitscanWeapon = _player.sniper
	Input.action_press(&"aim")
	await _physics_frames(45)
	_check(sniper.is_scoped() and not sniper.get_arms().visible, "SR-9 przy celowaniu: widok przez lunetę, bez rąk")
	_check(is_equal_approx(sniper.get_fov_mult(), sniper.get_long_gun_viewmodel().get_ads_fov_mult()),
			"powiększenie z modelu lunety (×%.2f)" % sniper.get_fov_mult())
	_check(_player.camera.fov < _player.base_fov * 0.3, "FOV kamery maleje (%.1f)" % _player.camera.fov)
	var scoped_spread: float = sniper.get_spread_deg()
	Input.action_release(&"aim")
	await _physics_frames(45)
	_check(not sniper.is_scoped() and sniper.get_arms().visible, "bez celowania ręce wracają")
	_check(sniper.get_spread_deg() > scoped_spread * 10.0, "duży rozrzut z biodra (%.2f° vs %.3f°)" %
			[sniper.get_spread_deg(), scoped_spread])


func _test_battle() -> void:
	Inventory.set_in_base(true)
	_check(Inventory.set_primary(1, &"battle") and _player.get_weapons()[2] == _player.battle, "BR-4 w slocie 3")
	Inventory.set_in_base(false)
	await _press(&"weapon_slot_3")
	await _physics_frames(3)
	var battle: HitscanWeapon = _player.battle
	_check(_player.current_weapon == battle, "klawisz 3 wyciąga BR-4")
	var vm := battle.get_long_gun_viewmodel() as BattleViewmodel
	_check(vm != null and vm.get_red_dot() != null, "BR-4 ma model z kolimatorem")
	_check(battle.data.ammo_type == &"rifle" and not battle.data.automatic and battle.data.magazine_size == 20
			and is_equal_approx(battle.data.damage, 32.0), "BR-4: 20 naboi karabinu, 32 obr., półautomat")
	_check(battle.ammo_in_magazine == 20, "pełny magazynek BR-4 (%d)" % battle.ammo_in_magazine)
	var ammo_before: int = Inventory.ammo
	Input.action_press(&"fire")
	await _physics_frames(45)
	Input.action_release(&"fire")
	await _physics_frames(2)
	_check(battle.ammo_in_magazine == 19, "BR-4: trzymanie spustu = 1 strzał (%d)" % battle.ammo_in_magazine)
	await _physics_frames(12)
	await _press(&"fire")
	await _physics_frames(2)
	_check(battle.ammo_in_magazine == 18, "BR-4: kolejne wciśnięcie = kolejny strzał")
	# Kolimator: celowanie bez lunety, broń i ręce zostają na ekranie.
	Input.action_press(&"aim")
	await _physics_frames(45)
	_check(not battle.is_scoped() and battle.get_arms().visible and vm.visible, "BR-4 przy celowaniu: kolimator, ręce widać")
	_check(is_equal_approx(battle.get_fov_mult(), 0.8), "lekkie powiększenie kolimatora (×%.2f)" % battle.get_fov_mult())
	Input.action_release(&"aim")
	await _physics_frames(30)
	# Ostatni nabój: zamek na zaczepie, przeładowanie z pustego.
	battle.ammo_in_magazine = 1
	await _physics_frames(15)
	await _press(&"fire")
	await _physics_frames(4)
	_check(battle.ammo_in_magazine == 0 and battle.is_busy(), "ostatni nabój: zamek BR-4 na zaczepie")
	await _press(&"reload")
	await _physics_frames(2)
	_check(battle.is_reloading and battle.is_empty_reload(), "BR-4: przeładowanie z pustego")
	await _physics_frames(int(battle.get_reload_duration() * 60.0) + 5)
	_check(battle.ammo_in_magazine == 20 and not battle.is_busy(), "pełny magazynek, zamek zwolniony")
	_check(Inventory.ammo == ammo_before - 20, "BR-4 bierze amunicję karabinu (%d -> %d)" % [ammo_before, Inventory.ammo])


func _test_mods() -> void:
	for kind: StringName in [&"pistol", &"dmr", &"sniper", &"battle"]:
		_check(_catalog.get_slots(kind).size() == 3, "%s ma 3 sloty" % kind)
		for slot: String in _catalog.get_slots(kind):
			_check(_catalog.affixes_for(kind, StringName(slot)).size() >= 3, "%s/%s: co najmniej 3 cechy" % [kind, slot])
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var only: bool = true
	for i: int in 30:
		var rolled: ModItem = ModGenerator.roll(rng, _catalog, &"", &"", null, PackedStringArray(["pistol"]))
		only = only and rolled.weapon_kind == &"pistol"
	_check(only, "losowanie zawężone do podanych rodzajów")
	var base_damage: float = _player.pistol.data.damage
	var barrel: ModItem = _make_mod(&"pistol", &"barrel", {&"pistol_damage": 10.0})
	var scope: ModItem = _make_mod(&"sniper", &"scope", {&"sniper_crit": 25.0})
	var core: ModItem = _make_mod(&"dmr", &"core", {&"dmr_magazine": 30.0})
	var battle_core: ModItem = _make_mod(&"battle", &"core", {&"battle_magazine": 25.0})
	for mod: ModItem in [barrel, scope, core, battle_core]:
		Inventory.stash_mods.append(mod)
		Inventory.equip(mod)
	_check(is_equal_approx(_player.pistol.data.damage, base_damage * 1.1), "moduł P-4: +10%% obrażeń (%.1f)" %
			_player.pistol.data.damage)
	_check(is_equal_approx(_player.sniper.data.crit_mult, 1.6 * 1.25), "moduł SR-9: +25%% krytyka (%.2f)" %
			_player.sniper.data.crit_mult)
	_check(_player.dmr.data.magazine_size == 13, "moduł DM-5: +30%% magazynka (%d)" % _player.dmr.data.magazine_size)
	_check(_player.battle.data.magazine_size == 25, "moduł BR-4: +25%% magazynka (%d)" %
			_player.battle.data.magazine_size)
	_check(is_equal_approx(_player.rifle.data.damage, 14.0), "AR-7 bez zmian")


func _test_loot() -> void:
	var mech: LootTable = load("res://resources/loot_tables/mech_loot.tres") as LootTable
	_check(mech.sniper_chance > 0.0 and mech.sniper_min > 0, "mech zostawia naboje SR-9")
	Inventory.set_sniper_ammo(5)
	var pickup := LootPickup.new()
	pickup.sniper_rounds = 4
	add_child(pickup)
	pickup.call("_collect")
	_check(Inventory.sniper_ammo == 9, "skrzyneczka naboi SR-9 trafia do zapasu (%d)" % Inventory.sniper_ammo)
	Inventory.stash_credits = 100
	var shop: ShopData = Inventory.get_shop()
	_check(Inventory.buy_sniper_pack() and Inventory.sniper_ammo == 9 + shop.sniper_pack_size
			and Inventory.stash_credits == 100 - shop.sniper_pack_price, "paczka naboi SR-9 u handlarza")
	_check(Inventory.add_sniper_ammo(100) == Inventory.get_sniper_cap() - 14, "limit zapasu SR-9")
	# Stoły bez naboi SR-9 losują to samo co wcześniej (naboje SR-9 są losowane na samym końcu).
	var guard: LootTable = load("res://resources/loot_tables/guard_loot.tres") as LootTable
	_check(is_zero_approx(guard.sniper_chance), "strażnik nie losuje naboi SR-9")


func _test_workshop() -> void:
	var workshop := WORKSHOP_SCENE.instantiate() as Control
	add_child(workshop)
	Inventory.set_in_base(true)
	workshop.call("open")
	var tabs: Dictionary = workshop.get("_kind_buttons") as Dictionary
	for kind: StringName in [&"pistol", &"battle", &"dmr", &"sniper", &"loadout"]:
		_check(tabs.has(kind), "zakładka %s" % kind)
	(tabs[&"loadout"] as Button).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var panel := workshop.get("_loadout") as LoadoutPanel
	_check(panel.is_visible_in_tree(), "zakładka ARSENAŁ pokazuje zestaw")
	await _test_arsenal_purchase(panel)
	(tabs[&"sniper"] as Button).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var summary := workshop.get("_summary") as Label
	_check(summary.text.begins_with("SR-9: 150 obr."), "podsumowanie SR-9 (%s)" % summary.text.get_slice("\n", 0))
	workshop.call("close")
	# W kryjówce: zaopatrzenie i zestaw.
	Inventory.set_in_base(true, true)
	workshop.call("open_supplies")
	await get_tree().process_frame
	_check((tabs[&"loadout"] as Button).visible and not (tabs[&"rifle"] as Button).visible, "w kryjówce zakładka ARSENAŁ")
	workshop.call("close")
	Inventory.set_in_base(false)
	workshop.queue_free()


func _test_save() -> void:
	var original_path: String = Inventory.save_path
	Inventory.save_path = TEST_SAVE
	Inventory.set_sniper_ammo(17)
	Inventory.save_game()
	Inventory.owned_weapons.clear()
	Inventory.loadout = ["rifle", "shotgun"]
	Inventory.set_sniper_ammo(1)
	Inventory.load_game()
	_check(Inventory.owns_weapon(&"dmr") and Inventory.owns_weapon(&"sniper") and Inventory.owns_weapon(&"battle"),
			"zapis kupionych broni")
	_check(Inventory.get_loadout() == ([&"dmr", &"battle"] as Array[StringName]), "zapis zestawu z BR-4")
	_check(Inventory.sniper_ammo == 17, "zapis naboi SR-9 (%d)" % Inventory.sniper_ammo)
	# Stary zapis (bez nowych kluczy) = wartości domyślne.
	var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 1, "ammo": 100, "shells": 10}))
	file.close()
	Inventory.load_game()
	_check(Inventory.owned_weapons.is_empty() and Inventory.get_loadout() == Inventory.DEFAULT_LOADOUT
			and Inventory.sniper_ammo == Inventory.get_shop().start_sniper_ammo, "stary zapis: domyślny arsenał")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	Inventory.save_path = original_path


func _press(action: StringName) -> void:
	Input.action_press(action)
	await _physics_frames(1)
	Input.action_release(action)


func _make_mod(kind: StringName, slot: StringName, values: Dictionary) -> ModItem:
	var mod := ModItem.new()
	mod.weapon_kind = kind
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
		return
	_failures += 1
	print("  FAIL " + label)


## Zakup broni prosto z zakładki ARSENAŁ: za mało kredytów = zablokowany, potem zakup i włożenie do slotu kolumny.
func _test_arsenal_purchase(panel: LoadoutPanel) -> void:
	var owned: Array = Inventory.owned_weapons.duplicate()
	var loadout: Array = Inventory.loadout.duplicate()
	var credits: int = Inventory.stash_credits
	Inventory.owned_weapons.clear()
	Inventory.loadout = ["rifle", "shotgun"]
	var price: int = Inventory.get_shop().get_weapon(&"dmr").price
	Inventory.stash_credits = price - 1
	Inventory.weapons_changed.emit()
	await get_tree().process_frame
	var button: Button = _arsenal_button(panel, 1, "DM-5")
	_check(button != null and button.disabled and button.text.contains("KUP ZA %d kr" % price),
			"ARSENAŁ: DM-5 do kupienia, za mało kredytów")
	Inventory.stash_credits = price + 5
	Inventory.shop_changed.emit()
	await get_tree().process_frame
	button = _arsenal_button(panel, 1, "DM-5")
	_check(button != null and not button.disabled, "ARSENAŁ: DM-5 do kupienia za kredyty")
	if button != null:
		button.pressed.emit()
	await get_tree().process_frame
	_check(Inventory.owns_weapon(&"dmr") and Inventory.stash_credits == 5, "ARSENAŁ: kupiono DM-5")
	_check(Inventory.get_loadout() == ([&"rifle", &"dmr"] as Array[StringName]), "ARSENAŁ: DM-5 w slocie [3]")
	button = _arsenal_button(panel, 1, "DM-5")
	_check(button != null and button.button_pressed and button.text.contains("W SLOCIE"), "ARSENAŁ: przycisk po zakupie")
	Inventory.owned_weapons.assign(owned)
	Inventory.loadout.assign(loadout)
	Inventory.stash_credits = credits
	Inventory.weapons_changed.emit()


func _arsenal_button(panel: LoadoutPanel, slot: int, name: String) -> Button:
	var lists: Array = panel.get("_slot_lists") as Array
	for child: Node in (lists[slot] as VBoxContainer).get_children():
		var button := child as Button
		if button != null and not button.is_queued_for_deletion() and button.text.begins_with(name):
			return button
	return null
