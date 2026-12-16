extends Node
## Test handlarza: amunicja (zapas, limit, zakup), apteczki i kanistry, stałe ulepszenia,
## sprzedaż złomu i modułów, oferta modułów, zapis, paczki amunicji z wrogów i zakładka w oknie bazy.
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const WORKSHOP_SCENE: PackedScene = preload("res://scenes/ui/workshop.tscn")
const TEST_SAVE: String = "user://test_save.json"

var _failures: int = 0
var _player: Player
var _picked_ammo: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	Inventory.ammo_picked_up.connect(func(amount: int) -> void: _picked_ammo += amount)
	_add_box(Vector3(0, -0.5, 0), Vector3(200, 1, 200))
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	await _physics_frames(5)

	_test_ammo()
	_test_consumables()
	_test_upgrades()
	_test_selling()
	_test_offer()
	_test_save()
	await _test_ammo_drops()
	await _test_workshop()

	await _physics_frames(90)
	print("TESTS %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _test_ammo() -> void:
	var shop: ShopData = Inventory.get_shop()
	_check(Inventory.ammo == shop.start_ammo and Inventory.get_ammo_cap() == shop.base_ammo_cap,
			"start: %d/%d amunicji" % [Inventory.ammo, Inventory.get_ammo_cap()])
	_check(_player.rifle.reserve_ammo == Inventory.ammo, "zapas karabinu = amunicja z ekwipunku")
	_check(not Inventory.buy_ammo_pack(), "bez kredytów nie kupisz amunicji")
	Inventory.stash_credits = 1000
	_check(Inventory.buy_ammo_pack() and Inventory.ammo == shop.start_ammo + shop.ammo_pack_size
			and Inventory.stash_credits == 1000 - shop.ammo_pack_price, "zakup paczki amunicji")
	var price: int = Inventory.get_ammo_fill_price()
	var credits: int = Inventory.stash_credits
	_check(price == ceili((shop.base_ammo_cap - Inventory.ammo) * float(shop.ammo_pack_price) / shop.ammo_pack_size),
			"cena uzupełnienia liczona od brakujących nabojów (%d kr)" % price)
	_check(Inventory.buy_ammo_fill() and Inventory.ammo == Inventory.get_ammo_cap()
			and Inventory.stash_credits == credits - price, "uzupełnienie do pełna")
	_check(not Inventory.buy_ammo_pack() and Inventory.add_ammo(50) == 0, "limit zapasu amunicji")
	_player.rifle.reserve_ammo = 5
	_check(Inventory.ammo == 5, "karabin zużywa amunicję z ekwipunku")
	Inventory.add_scrap(3)
	Inventory.lose_carried()
	_check(Inventory.ammo == 5, "śmierć nie zabiera amunicji")


func _test_consumables() -> void:
	var shop: ShopData = Inventory.get_shop()
	Inventory.stash_credits = 1000
	for i: int in shop.max_consumables:
		Inventory.buy_medkit()
		Inventory.buy_gas_can()
	_check(Inventory.medkits == shop.max_consumables and Inventory.gas_cans == shop.max_consumables,
			"zakup apteczek i kanistrów")
	_check(not Inventory.buy_medkit() and not Inventory.buy_gas_can(), "limit apteczek i kanistrów")
	_check(not _player.use_medkit() and Inventory.medkits == shop.max_consumables,
			"apteczka przy pełnym zdrowiu się nie zużywa")
	_player.health.take_damage(70.0)
	_check(_player.use_medkit() and is_equal_approx(_player.health.health, 30.0 + shop.medkit_heal)
			and Inventory.medkits == shop.max_consumables - 1, "apteczka leczy %d HP" % roundi(shop.medkit_heal))
	_player.gas = 5.0
	_check(_player.use_gas_can() and is_equal_approx(_player.gas, _player.gas_max)
			and Inventory.gas_cans == shop.max_consumables - 1, "kanister napełnia gaz")
	_check(not _player.use_gas_can(), "kanister przy pełnym zbiorniku się nie zużywa")


func _test_upgrades() -> void:
	Inventory.stash_credits = 10000
	var health_before: float = _player.health.max_health
	var gas_before: float = _player.gas_max
	var cap_before: int = Inventory.get_ammo_cap()
	var armor: ShopUpgradeData = Inventory.get_shop().get_upgrade(&"armor")
	var credits: int = Inventory.stash_credits
	_check(Inventory.buy_upgrade(&"armor") and Inventory.stash_credits == credits - armor.get_price(0),
			"ulepszenie kosztuje %d kr" % armor.get_price(0))
	_check(is_equal_approx(_player.health.max_health, health_before + armor.amount_per_level),
			"pancerz podnosi maks. zdrowie do %d" % roundi(_player.health.max_health))
	_check(Inventory.buy_upgrade(&"gas_tank") and _player.gas_max > gas_before, "większy zbiornik gazu")
	_check(Inventory.buy_upgrade(&"ammo_pouch") and Inventory.get_ammo_cap() > cap_before, "ładownice podnoszą limit")
	_check(armor.get_price(1) > armor.get_price(0), "kolejny poziom droższy")
	while Inventory.get_upgrade_level(&"armor") < armor.max_level:
		Inventory.buy_upgrade(&"armor")
	_check(not Inventory.buy_upgrade(&"armor"), "ulepszenie ma maksymalny poziom")
	_check(not Inventory.buy_upgrade(&"nope"), "nieznane ulepszenie")


func _test_selling() -> void:
	var shop: ShopData = Inventory.get_shop()
	Inventory.stash_credits = 0
	Inventory.stash_scrap = 25
	_check(Inventory.sell_scrap(10) == 10 * shop.scrap_sell_price and Inventory.stash_scrap == 15,
			"sprzedaż złomu")
	_check(Inventory.sell_scrap(100) == 15 * shop.scrap_sell_price and Inventory.stash_scrap == 0,
			"sprzedaż reszty złomu")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var mod: ModItem = ModGenerator.roll(rng, Inventory.get_catalog())
	Inventory.stash_mods.append(mod)
	var credits: int = Inventory.stash_credits
	_check(Inventory.sell_mod(mod) and Inventory.stash_credits == credits + shop.get_sell_price(mod)
			and Inventory.stash_mods.is_empty(), "sprzedaż modułu (%d kr)" % shop.get_sell_price(mod))
	_check(not Inventory.sell_mod(mod), "nie sprzedasz modułu, którego nie masz")


func _test_offer() -> void:
	var shop: ShopData = Inventory.get_shop()
	_check(Inventory.shop_offer.size() == shop.offer_size, "oferta ma %d moduły" % shop.offer_size)
	var min_rank: int = _rarity_rank(shop.offer_min_rarity)
	var rare_enough: bool = true
	for offered: ModItem in Inventory.shop_offer:
		rare_enough = rare_enough and _rarity_rank(offered.rarity.id) >= min_rank
	_check(rare_enough, "oferta co najmniej niezwykła")
	var mod: ModItem = Inventory.shop_offer[0]
	Inventory.stash_credits = 0
	_check(not Inventory.buy_offer(mod), "bez kredytów nie kupisz modułu")
	Inventory.stash_credits = 5000
	_check(Inventory.buy_offer(mod) and Inventory.stash_mods.has(mod)
			and Inventory.shop_offer.size() == shop.offer_size - 1, "kupiony moduł trafia do schowka")
	Inventory.add_scrap(2)
	Inventory.deliver()
	_check(Inventory.shop_offer.size() == shop.offer_size and not Inventory.shop_offer.has(mod),
			"nowa dostawa po dostarczeniu łupu")


func _test_save() -> void:
	var original_path: String = Inventory.save_path
	Inventory.save_path = TEST_SAVE
	Inventory.set_ammo(77)
	var medkits: int = Inventory.medkits
	var level: int = Inventory.get_upgrade_level(&"armor")
	var offer_name: String = Inventory.shop_offer[0].get_display_name(Inventory.get_catalog())
	Inventory.save_game()
	Inventory.set_ammo(10)
	Inventory.medkits = 0
	Inventory.upgrades.clear()
	Inventory.load_game()
	_check(Inventory.ammo == 77 and Inventory.medkits == medkits
			and Inventory.get_upgrade_level(&"armor") == level, "zapis amunicji, apteczek i ulepszeń")
	_check(Inventory.shop_offer[0].get_display_name(Inventory.get_catalog()) == offer_name, "zapis oferty handlarza")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	Inventory.save_path = original_path


func _test_ammo_drops() -> void:
	_player.global_position = Vector3.ZERO
	_player.velocity = Vector3.ZERO
	Inventory.set_ammo(100)
	_picked_ammo = 0
	var pickup := LootPickup.new()
	pickup.ammo = 25
	add_child(pickup)
	pickup.global_position = Vector3(2, 1, 0)
	await _physics_frames(120)
	_check(Inventory.ammo == 125 and _picked_ammo == 25 and not is_instance_valid(pickup),
			"paczka amunicji leci do gracza i trafia do zapasu")

	Inventory.set_ammo(Inventory.get_ammo_cap())
	var ignored := LootPickup.new()
	ignored.ammo = 20
	add_child(ignored)
	ignored.global_position = Vector3(2, 1, 0)
	await _physics_frames(90)
	_check(is_instance_valid(ignored), "przy pełnym zapasie paczka zostaje na ziemi")
	ignored.queue_free()

	var table := LootTable.new()
	table.mod_chance = 0.0
	table.ammo_chance = 1.0
	var dropper := LootDropper.new()
	dropper.random_seed = 5
	add_child(dropper)
	dropper.drop_at(Vector3(30, 2, 30), table)
	var ammo_drops: int = 0
	var amount_ok: bool = true
	for child: Node in get_children():
		var drop := child as LootPickup
		if drop != null and drop.ammo > 0 and not drop.is_queued_for_deletion():
			ammo_drops += 1
			amount_ok = amount_ok and drop.ammo >= table.ammo_min and drop.ammo <= table.ammo_max
	_check(ammo_drops == 1 and amount_ok, "wróg może zrzucić paczkę %d–%d naboi" % [table.ammo_min, table.ammo_max])
	table.ammo_chance = 0.0
	var before: int = ammo_drops
	dropper.drop_at(Vector3(30, 2, 30), table)
	ammo_drops = 0
	for child: Node in get_children():
		var drop := child as LootPickup
		if drop != null and drop.ammo > 0 and not drop.is_queued_for_deletion():
			ammo_drops += 1
	_check(ammo_drops == before, "przy zerowej szansie brak amunicji (%d → %d)" % [before, ammo_drops])
	await _physics_frames(2)


func _test_workshop() -> void:
	_player.global_position = Vector3.ZERO
	var merchant := Merchant.new()
	add_child(merchant)
	merchant.global_position = Vector3(-30, 0, 0)
	var workshop := WORKSHOP_SCENE.instantiate() as Control
	add_child(workshop)
	Inventory.set_in_base(true)
	await _press_interact()
	_check(workshop.visible and workshop.get("_kind") == &"rifle", "daleko od handlarza: warsztat")
	workshop.call("close")
	merchant.global_position = Vector3(2, 0, 0)
	await _physics_frames(2)
	await _press_interact()
	var panel := workshop.get("_shop") as ShopPanel
	_check(workshop.visible and workshop.get("_kind") == &"shop" and panel.is_visible_in_tree(),
			"przy handlarzu: zakładka HANDLARZ")

	Inventory.stash_credits = 500
	Inventory.set_ammo(0)
	await get_tree().process_frame
	await get_tree().process_frame
	var bought: bool = false
	for child: Node in (panel.get("_buy_list") as VBoxContainer).get_children():
		var button := child as Button
		if button != null and button.text.begins_with("AMUNICJA +") and not button.disabled:
			button.pressed.emit()
			bought = true
			break
	await get_tree().process_frame
	_check(bought and Inventory.ammo == Inventory.get_shop().ammo_pack_size, "przycisk w sklepie kupuje amunicję")
	workshop.call("close")
	Inventory.set_in_base(false)
	_check(not get_tree().paused, "zamknięcie okna wznawia grę")


func _press_interact() -> void:
	Input.action_press("interact")
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release("interact")
	await get_tree().process_frame


func _rarity_rank(id: StringName) -> int:
	var rarities: Array = Inventory.get_catalog().rarities
	for i: int in rarities.size():
		if (rarities[i] as RarityData).id == id:
			return i
	return -1


func _add_box(pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.position = pos


func _physics_frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
