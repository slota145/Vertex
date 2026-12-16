extends Node
## Test strzelby: dane (śrut, spadek obrażeń), slot 3, strzał śrutem w strażnika, osobny zapas naboi,
## ładowanie po jednym naboju (i przerwanie strzałem), odrzut w powietrzu, naboje u handlarza i z łupu,
## moduły strzelby, zakładka STRZELBA w warsztacie, zapis.
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")
const TEST_SAVE: String = "user://test_shotgun_save.json"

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

	_test_data()
	await _test_switch()
	await _test_blast()
	await _test_reload()
	await _test_air_knockback()
	_test_shells_economy()
	_test_shell_pickup()
	_test_mods()
	await _test_workshop()
	_test_save()

	if _failures == 0:
		print("TESTS PASSED")
		get_tree().quit(0)
	else:
		print("TESTS FAILED: %d" % _failures)
		get_tree().quit(1)


func _test_data() -> void:
	var data: WeaponData = _player.shotgun.data
	_check(data.pellets == 10 and data.ammo_type == &"shells" and data.reload_per_round, "SG-12: 10 śrucin, naboje, ładowanie po jednym")
	_check(is_equal_approx(data.get_falloff_mult(5.0), 1.0), "pełne obrażenia z bliska")
	_check(is_equal_approx(data.get_falloff_mult(50.0), data.falloff_min_mult), "z daleka minimum (%.2f)" % data.get_falloff_mult(50.0))
	var mid: float = data.get_falloff_mult((data.falloff_start + data.falloff_end) * 0.5)
	_check(mid < 1.0 and mid > data.falloff_min_mult, "spadek obrażeń pomiędzy (%.2f)" % mid)
	_check(_player.rifle.data.pellets == 1 and _player.rifle.get_kind() == &"rifle", "karabin bez zmian (1 pocisk)")
	_check(_player.shotgun.get_kind() == &"shotgun", "rodzaj broni: shotgun")


func _test_switch() -> void:
	Input.action_press(&"weapon_slot_3")
	await _physics_frames(1)
	Input.action_release(&"weapon_slot_3")
	await _physics_frames(20)
	_check(_player.current_weapon == _player.shotgun, "klawisz 3 wyciąga strzelbę")
	_check(_player.get_firearm() == _player.shotgun, "HUD pokazuje strzelbę")
	_check(_player.shotgun.reserve_ammo == Inventory.shells and Inventory.shells == 24, "osobny zapas naboi (%d)" % Inventory.shells)


func _test_blast() -> void:
	var guard: GuardEnemy = _spawn_guard(Vector3(0, 0, -5))
	await _physics_frames(5)
	_aim_at(guard.global_position + Vector3(0, 1.1, 0))
	var ammo_before: int = Inventory.ammo
	var labels_before: int = _count_damage_labels()
	var weapon: HitscanWeapon = _player.shotgun
	await _press(&"fire")
	await _physics_frames(2)
	var lost: float = (1.0 - guard.get_health_ratio()) * guard.max_health
	_check(weapon.ammo_in_magazine == weapon.data.magazine_size - 1, "strzał zużywa jeden nabój")
	_check(Inventory.ammo == ammo_before, "amunicja karabinu nietknięta")
	_check(lost > weapon.data.damage * 3.0 or not guard.is_alive(), "śrut z bliska trafia wieloma śrucinami (%.0f obr.)" % lost)
	_check(_count_damage_labels() - labels_before == 1, "jedna zbiorcza liczba obrażeń (%d)" % (_count_damage_labels() - labels_before))
	guard.queue_free()
	await _physics_frames(2)


func _test_reload() -> void:
	var weapon: HitscanWeapon = _player.shotgun
	_aim_at(_player.camera.global_position + Vector3(0, 0.3, -10))
	for i: int in 2:
		await _physics_frames(60)
		await _press(&"fire")
	await _physics_frames(30)
	var mag: int = weapon.ammo_in_magazine
	var reserve: int = Inventory.shells
	_check(mag == weapon.data.magazine_size - 3, "trzy strzały (%d w magazynku)" % mag)
	await _press(&"reload")
	await _physics_frames(int(weapon.data.reload_time * 60.0) + 4)
	_check(weapon.ammo_in_magazine == mag + 1 and Inventory.shells == reserve - 1, "jeden nabój po jednym czasie ładowania")
	_check(weapon.is_reloading, "ładowanie trwa dalej")
	await _physics_frames(int(weapon.data.reload_time * 60.0))
	_check(weapon.ammo_in_magazine == mag + 2, "drugi nabój (%d)" % weapon.ammo_in_magazine)
	await _press(&"fire")
	await _physics_frames(2)
	_check(not weapon.is_reloading and weapon.ammo_in_magazine == mag + 1, "strzał przerywa ładowanie")
	await _physics_frames(60)
	await _press(&"reload")
	await _physics_frames(int(weapon.data.reload_time * 60.0) * 6 + 10)
	_check(weapon.ammo_in_magazine == weapon.data.magazine_size and not weapon.is_reloading, "ładowanie do pełna samo się kończy")


func _test_air_knockback() -> void:
	var weapon: HitscanWeapon = _player.shotgun
	_player.global_position = Vector3(0, 12, 0)
	_player.velocity = Vector3.ZERO
	_player.set_view_angles(0.0, 0.0)  # patrzy w -Z
	await _physics_frames(2)
	_check(not _player.is_on_floor(), "gracz w powietrzu")
	var vz_before: float = _player.velocity.z
	var mag_before: int = weapon.ammo_in_magazine
	await _press(&"fire")
	await _physics_frames(1)
	_check(weapon.ammo_in_magazine == mag_before - 1, "strzał w powietrzu")
	_check(_player.velocity.z - vz_before > weapon.data.air_knockback * 0.8,
			"strzał w powietrzu odpycha do tyłu (%.1f m/s)" % (_player.velocity.z - vz_before))
	await _physics_frames(120)
	_check(_player.is_on_floor(), "gracz wylądował")
	_player.velocity = Vector3.ZERO
	await _physics_frames(60)
	await _press(&"fire")
	await _physics_frames(1)
	_check(absf(_player.velocity.z) < 1.0, "na ziemi bez odrzutu (%.1f)" % _player.velocity.z)


func _test_shells_economy() -> void:
	var shop: ShopData = Inventory.get_shop()
	Inventory.stash_credits = 1000
	Inventory.set_shells(10)
	_check(Inventory.buy_shell_pack() and Inventory.shells == 10 + shop.shell_pack_size, "paczka naboi u handlarza")
	_check(Inventory.stash_credits == 1000 - shop.shell_pack_price, "paczka kosztuje %d kr" % shop.shell_pack_price)
	var price: int = Inventory.get_shell_fill_price()
	_check(price == shop.get_shell_price(Inventory.get_shell_cap() - Inventory.shells), "cena uzupełnienia (%d)" % price)
	_check(Inventory.buy_shell_fill() and Inventory.shells == Inventory.get_shell_cap(), "uzupełnienie do pełna")
	_check(not Inventory.buy_shell_pack(), "pełny zapas — nie kupisz więcej")
	var cap: int = Inventory.get_shell_cap()
	_check(Inventory.buy_upgrade(&"shell_belt") and Inventory.get_shell_cap() == cap + 12, "pas na naboje: +12 limitu")
	_check(Inventory.add_shells(100) == 12 and Inventory.shells == Inventory.get_shell_cap(), "limit zapasu naboi")


func _test_shell_pickup() -> void:
	Inventory.set_shells(5)
	var pickup := LootPickup.new()
	pickup.shells = 6
	add_child(pickup)
	pickup.call("_collect")
	_check(Inventory.shells == 11, "skrzyneczka naboi trafia do zapasu (%d)" % Inventory.shells)
	var mech: LootTable = load("res://resources/loot_tables/mech_loot.tres") as LootTable
	_check(is_equal_approx(mech.shell_chance, 1.0) and mech.shell_min >= 10, "mech zawsze zostawia naboje")


func _test_mods() -> void:
	_check(_catalog.get_slots(&"shotgun").size() == 3, "strzelba ma 3 sloty")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i: int in 20:
		var rolled: ModItem = ModGenerator.roll(rng, _catalog, &"shotgun")
		for entry: Dictionary in rolled.affixes:
			var affix := entry["affix"] as AffixData
			if affix.weapon_kind != &"shotgun":
				_check(false, "obca cecha w module strzelby: %s" % affix.id)
				return
	_check(true, "losowane moduły strzelby mają tylko cechy strzelby")
	var chamber: ModItem = _make_mod(&"chamber", {&"shotgun_pellets": 20.0, &"shotgun_magazine": 34.0})
	var choke: ModItem = _make_mod(&"choke", {&"shotgun_knockback": 50.0, &"shotgun_spread": -20.0})
	Inventory.stash_mods.append(chamber)
	Inventory.stash_mods.append(choke)
	Inventory.equip(chamber)
	Inventory.equip(choke)
	var data: WeaponData = _player.shotgun.data
	_check(data.pellets == 12, "+20%% śrucin = 12 (%d)" % data.pellets)
	_check(data.magazine_size == 8, "+34%% magazynka = 8 (%d)" % data.magazine_size)
	_check(is_equal_approx(data.air_knockback, 10.5), "+50%% odrzutu w locie (%.1f)" % data.air_knockback)
	_check(is_equal_approx(data.base_spread_deg, 4.4), "-20%% rozrzutu (%.2f)" % data.base_spread_deg)
	_check(_player.rifle.data.pellets == 1 and is_equal_approx(_player.rifle.data.base_spread_deg,
			(load("res://resources/weapons/rifle_ar7.tres") as WeaponData).base_spread_deg), "karabin nie dostaje modułów strzelby")


func _test_workshop() -> void:
	var workshop := (load("res://scenes/ui/workshop.tscn") as PackedScene).instantiate() as Control
	add_child(workshop)
	Inventory.set_in_base(true)
	workshop.call("open")
	var tabs: Dictionary = workshop.get("_kind_buttons") as Dictionary
	_check(tabs.has(&"shotgun") and (tabs[&"shotgun"] as Button).text == "STRZELBA", "warsztat ma zakładkę STRZELBA")
	(tabs[&"shotgun"] as Button).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var summary := workshop.get("_summary") as Label
	_check(summary.text.begins_with("SG-12: 12 ×"), "podsumowanie pokazuje statystyki strzelby (%s)" % summary.text.get_slice("\n", 0))
	workshop.call("close")
	Inventory.set_in_base(false)
	workshop.queue_free()


func _test_save() -> void:
	var original_path: String = Inventory.save_path
	Inventory.save_path = TEST_SAVE
	Inventory.set_shells(33)
	Inventory.save_game()
	Inventory.set_shells(1)
	Inventory.load_game()
	_check(Inventory.shells == 33, "zapis zapasu naboi (%d)" % Inventory.shells)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	Inventory.save_path = original_path


func _count_damage_labels() -> int:
	var count: int = 0
	for node: Node in Fx.container().get_children():
		if node is Label3D and not node.is_queued_for_deletion():
			count += 1
	return count


func _press(action: StringName) -> void:
	Input.action_press(action)
	await _physics_frames(1)
	Input.action_release(action)


func _make_mod(slot: StringName, values: Dictionary) -> ModItem:
	var mod := ModItem.new()
	mod.weapon_kind = &"shotgun"
	mod.slot = slot
	mod.rarity = _catalog.rarities[1]
	for id: StringName in values:
		mod.affixes.append({"affix": _catalog.get_affix(id), "value": values[id]})
	return mod


func _spawn_guard(pos: Vector3) -> GuardEnemy:
	var guard := GUARD_SCENE.instantiate() as GuardEnemy
	guard.position = pos
	guard.rotation.y = PI
	guard.respawn_time = 0.0
	add_child(guard)
	return guard


func _aim_at(point: Vector3) -> void:
	var dir: Vector3 = point - _player.camera.global_position
	var yaw: float = atan2(-dir.x, -dir.z)
	var pitch: float = atan2(dir.y, Vector2(dir.x, dir.z).length())
	_player.set_view_angles(yaw, pitch)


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
