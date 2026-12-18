extends Node
## Ekwipunek i postęp gracza (autoload: Inventory). Zapisywany na dysk.
## - niesione (carried): zebrane w terenie (moduły, złom, kredyty); przepadają po śmierci,
## - schowek (stash): dostarczone do bazy; bezpieczne,
## - zamontowane (equipped): moduły w slotach broni; bezpieczne,
## - wyposażenie: zapas amunicji, apteczki, kanistry gazu, ulepszenia; nie przepada po śmierci,
## - arsenał: kupione bronie (`owned_weapons`) i zestaw 2 broni głównych (`loadout`); pistolet i katana zawsze.
## Tu jest też handel z handlarzem w bazie (ceny w `resources/shop/shop.tres`),
## warsztat: rozbiórka, ulepszanie i przekucie modułów za złom (ceny w `resources/loot/crafting.tres`)
## i ruch oporu: wpływy, projekty, kryjówki, przepustki korporacyjne i zbieracz łupu
## (`resources/resistance/resistance.tres`).
## Rozwój postaci: doświadczenie, poziomy i perki drzewka (`resources/skills/skill_tree.tres`).

signal carried_changed
signal mod_picked_up(mod: ModItem)
signal delivered(mod_count: int, scrap: int, credits: int)
signal carried_lost(mod_count: int, scrap: int, credits: int)
## Przy śmierci, przed wyczyszczeniem niesionych: z tego `LootDropper` robi skrzynkę do odzyskania.
signal carried_dropped(mods: Array[ModItem], scrap: int, credits: int, keycards: int)
## Odzyskano łup ze skrzynki po śmierci.
signal recovered(mod_count: int, scrap: int, credits: int)
signal equipped_changed(kind: StringName)
signal base_presence_changed(in_base: bool)
signal ammo_changed(ammo: int)
signal ammo_picked_up(amount: int)
signal shells_changed(shells: int)
signal shells_picked_up(amount: int)
signal sniper_ammo_changed(rounds: int)
signal sniper_ammo_picked_up(amount: int)
## Kupiona nowa broń (`buy_weapon`).
signal weapons_changed
## Zmienił się zestaw broni głównych (`set_primary`).
signal loadout_changed
## Zmiana kredytów, ulepszeń, apteczek/kanistrów albo oferty handlarza.
signal shop_changed
## Moduł ulepszony, przekuty albo rozebrany (warsztat).
signal mod_crafted(mod: ModItem)
## Przybyło wpływów ruchu oporu (`level_up` = nowy poziom).
signal influence_gained(amount: int, level_up: bool)
## Zmiana projektów, kryjówek, przepustek albo zbieracza.
signal resistance_changed
## Zbieracz przyniósł łup do schowka.
signal collector_returned(mod_count: int, scrap: int, credits: int, keycards: int)
signal keycards_picked_up(amount: int)
## Przybyło doświadczenia (`level_up` = nowy poziom postaci).
signal xp_gained(amount: int, level_up: bool)
## Wykupiono perk albo zresetowano drzewko.
signal skills_changed
## Ładunek paska ultimate się zmienił (`ready` = pasek właśnie się zapełnił).
signal ultimate_charged(ready: bool)

const CATALOG: LootCatalog = preload("res://resources/loot/loot_catalog.tres")
const SHOP: ShopData = preload("res://resources/shop/shop.tres")
const CRAFTING: CraftingData = preload("res://resources/loot/crafting.tres")
const RESISTANCE: ResistanceData = preload("res://resources/resistance/resistance.tres")
const SKILLS: SkillTreeData = preload("res://resources/skills/skill_tree.tres")
const PSI: PsiData = preload("res://resources/skills/psi.tres")
const ULTIMATE: UltimateData = preload("res://resources/skills/ultimate.tres")
## Sloty aktywnych zdolności (akcje `ability_1`, `ability_2`).
const ABILITY_SLOTS: int = 2
## Bronie główne do wyboru w zestawie (2 sloty); pistolet i katana są noszone zawsze.
const PRIMARY_KINDS: Array[StringName] = [&"rifle", &"shotgun", &"battle", &"dmr", &"sniper"]
const DEFAULT_LOADOUT: Array[StringName] = [&"rifle", &"shotgun"]
const SAVE_VERSION: int = 1

## Ścieżkę i zapisywanie można zmienić w testach.
var save_path: String = "user://save.json"
var autosave: bool = true

var carried_mods: Array[ModItem] = []
var carried_scrap: int = 0
var carried_credits: int = 0
## Przepustki korporacyjne: niesione (przepadają jak łup) i w schowku (otwierają kryjówki).
var carried_keycards: int = 0
var stash_keycards: int = 0
var stash_mods: Array[ModItem] = []
var stash_scrap: int = 0
var stash_credits: int = 0
## kind (String) -> slot (String) -> ModItem
var equipped: Dictionary = {}
## Czy gracz stoi w strefie bazy (albo otwartej kryjówki).
var in_base: bool = false
## Czy ta strefa to kryjówka (tylko zaopatrzenie, bez warsztatu).
var in_safehouse: bool = false
## Zapas amunicji karabinu (poza magazynkiem).
var ammo: int = SHOP.start_ammo
## Zapas naboi do strzelby (jak `ammo`: zapisywany, nie przepada po śmierci).
var shells: int = SHOP.start_shells
## Naboje do SR-9 (osobny zapas, jak naboje do strzelby).
var sniper_ammo: int = SHOP.start_sniper_ammo
var medkits: int = 0
var gas_cans: int = 0
## id ulepszenia (String) -> poziom
var upgrades: Dictionary = {}
## Moduły wystawione przez handlarza.
var shop_offer: Array[ModItem] = []
## Wpływy ruchu oporu (rosną, nie przepadają).
var influence: int = 0
## id projektu (String) -> poziom
var projects: Dictionary = {}
## Indeksy otwartych kryjówek (kolejność od najbliższej bazy).
var safehouses: Array[int] = []
## Zbieracz w drodze: {"mods": Array[ModItem], "scrap", "credits", "keycards", "time"}; puste = brak.
var collector_job: Dictionary = {}
## Doświadczenie postaci (rośnie, nie przepada po śmierci).
var xp: int = 0
## id perku (String) -> poziom
var skills: Dictionary = {}
## id aktywnej zdolności w każdym slocie ("" = pusty).
var ability_slots: Array[String] = ["", ""]
## Wybrany ultimate ("" = brak) i ładunek jego paska (nie przepada po śmierci).
var ultimate: String = ""
var ultimate_charge: float = 0.0
## Bronie kupione u handlarza (rodzaje z `ShopData.weapons`); pozostałe są od startu.
var owned_weapons: Array[String] = []
## Bronie główne w slotach 1 i 3 (klawisze `weapon_slot_1` / `weapon_slot_3`).
var loadout: Array[String] = ["rifle", "shotgun"]

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	EventBus.player_died.connect(lose_carried)
	EventBus.contract_completed.connect(_on_contract_completed)
	EventBus.enemy_killed.connect(_on_enemy_killed)
	load_game()
	if shop_offer.is_empty():
		refresh_shop_offer()


func _process(delta: float) -> void:
	if collector_job.is_empty():
		return
	collector_job["time"] = (collector_job["time"] as float) - delta
	if (collector_job["time"] as float) <= 0.0:
		_collector_arrived()


func _notification(what: int) -> void:
	# Na Androidzie aplikację zwykle się usypia, a nie zamyka.
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		_autosave()


func get_catalog() -> LootCatalog:
	return CATALOG


func add_mod(mod: ModItem) -> void:
	carried_mods.append(mod)
	mod_picked_up.emit(mod)
	carried_changed.emit()


func add_scrap(amount: int) -> void:
	carried_scrap += amount
	carried_changed.emit()


func add_credits(amount: int) -> void:
	carried_credits += amount
	carried_changed.emit()


func add_keycards(amount: int) -> void:
	carried_keycards += amount
	keycards_picked_up.emit(amount)
	carried_changed.emit()


## Zużywa przepustkę (sejfy na posterunkach): najpierw niesioną, potem ze schowka.
func spend_keycard() -> bool:
	if carried_keycards > 0:
		carried_keycards -= 1
		carried_changed.emit()
		return true
	if stash_keycards > 0:
		stash_keycards -= 1
		resistance_changed.emit()
		_autosave()
		return true
	return false


func get_keycard_count() -> int:
	return carried_keycards + stash_keycards


## Apteczki i kanistry ze skrzynek (do limitu handlarza). Zwraca, ile weszło: Vector2i(apteczki, kanistry).
func add_consumables(medkit_count: int, gas_count: int) -> Vector2i:
	var added := Vector2i(clampi(medkit_count, 0, SHOP.max_consumables - medkits),
			clampi(gas_count, 0, SHOP.max_consumables - gas_cans))
	if added == Vector2i.ZERO:
		return added
	medkits += added.x
	gas_cans += added.y
	_traded()
	return added


func has_carried() -> bool:
	return not carried_mods.is_empty() or carried_scrap > 0 or carried_credits > 0 or carried_keycards > 0


## Przenosi niesione do schowka (gracz dotarł do bazy).
func deliver() -> void:
	if not has_carried():
		return
	var count: int = carried_mods.size()
	var scrap: int = carried_scrap
	var credits: int = carried_credits
	var gained: int = get_delivery_influence(carried_mods, scrap, credits, carried_keycards)
	var gained_xp: int = get_delivery_xp(carried_mods, scrap)
	stash_mods.append_array(carried_mods)
	stash_scrap += carried_scrap
	stash_credits += carried_credits
	stash_keycards += carried_keycards
	carried_mods.clear()
	carried_scrap = 0
	carried_credits = 0
	carried_keycards = 0
	carried_changed.emit()
	delivered.emit(count, scrap, credits)
	add_influence(gained)
	add_xp(gained_xp)
	# Handlarz wystawia nowy towar po każdej dostawie łupu.
	refresh_shop_offer()
	_autosave()


## Śmierć: wszystko, co niesione, przepada (jedna szansa na odzyskanie: `LootCache`).
func lose_carried() -> void:
	if not has_carried():
		return
	var count: int = carried_mods.size()
	var scrap: int = carried_scrap
	var credits: int = carried_credits
	carried_dropped.emit(carried_mods.duplicate(), scrap, credits, carried_keycards)
	carried_mods.clear()
	carried_scrap = 0
	carried_credits = 0
	carried_keycards = 0
	carried_changed.emit()
	carried_lost.emit(count, scrap, credits)


## Łup ze skrzynki po śmierci wraca do niesionych rzeczy.
func recover(mods: Array[ModItem], scrap: int, credits: int, keycards: int = 0) -> void:
	carried_mods.append_array(mods)
	carried_scrap += scrap
	carried_credits += credits
	carried_keycards += keycards
	carried_changed.emit()
	recovered.emit(mods.size(), scrap, credits)


## `safehouse` = strefa kryjówki (zaopatrzenie zamiast warsztatu).
func set_in_base(value: bool, safehouse: bool = false) -> void:
	in_safehouse = value and safehouse
	if in_base == value:
		return
	in_base = value
	base_presence_changed.emit(in_base)


func get_equipped(kind: StringName, slot: StringName) -> ModItem:
	var slots: Dictionary = equipped.get(String(kind), {}) as Dictionary
	return slots.get(String(slot)) as ModItem


func get_equipped_mods(kind: StringName) -> Array[ModItem]:
	var result: Array[ModItem] = []
	var slots: Dictionary = equipped.get(String(kind), {}) as Dictionary
	for mod: Variant in slots.values():
		result.append(mod as ModItem)
	return result


## Montuje moduł ze schowka; poprzedni ze slotu wraca do schowka.
func equip(mod: ModItem) -> void:
	var index: int = stash_mods.find(mod)
	if index < 0:
		return
	stash_mods.remove_at(index)
	var kind := String(mod.weapon_kind)
	if not equipped.has(kind):
		equipped[kind] = {}
	var slots: Dictionary = equipped[kind] as Dictionary
	var previous := slots.get(String(mod.slot)) as ModItem
	if previous != null:
		stash_mods.append(previous)
	slots[String(mod.slot)] = mod
	equipped_changed.emit(mod.weapon_kind)
	_autosave()


## Zdejmuje moduł ze slotu do schowka.
func unequip(kind: StringName, slot: StringName) -> void:
	var slots: Dictionary = equipped.get(String(kind), {}) as Dictionary
	var mod := slots.get(String(slot)) as ModItem
	if mod == null:
		return
	slots.erase(String(slot))
	stash_mods.append(mod)
	equipped_changed.emit(kind)
	_autosave()


func stash_for_slot(kind: StringName, slot: StringName) -> Array[ModItem]:
	var result: Array[ModItem] = []
	for mod: ModItem in stash_mods:
		if mod.weapon_kind == kind and mod.slot == slot:
			result.append(mod)
	return result


# --- wyposażenie i handel ---------------------------------------------------

func get_shop() -> ShopData:
	return SHOP


func get_upgrade_level(id: StringName) -> int:
	return int(upgrades.get(String(id), 0))


## Suma premii z ulepszeń danego rodzaju (np. max_health).
func get_stat_bonus(stat: StringName) -> float:
	var total: float = 0.0
	for upgrade: ShopUpgradeData in SHOP.upgrades:
		if upgrade.stat == stat:
			total += upgrade.amount_per_level * get_upgrade_level(upgrade.id)
	return total


func get_ammo_cap() -> int:
	return SHOP.base_ammo_cap + roundi(get_stat_bonus(&"ammo_cap"))


func set_ammo(value: int) -> void:
	var clamped: int = clampi(value, 0, get_ammo_cap())
	if clamped == ammo:
		return
	ammo = clamped
	ammo_changed.emit(ammo)


## Dodaje amunicję do limitu. Zwraca, ile faktycznie weszło.
func add_ammo(amount: int) -> int:
	var before: int = ammo
	set_ammo(ammo + amount)
	return ammo - before


func get_shell_cap() -> int:
	return SHOP.base_shell_cap + roundi(get_stat_bonus(&"shell_cap"))


func set_shells(value: int) -> void:
	var clamped: int = clampi(value, 0, get_shell_cap())
	if clamped == shells:
		return
	shells = clamped
	shells_changed.emit(shells)


## Dodaje naboje do strzelby do limitu. Zwraca, ile faktycznie weszło.
func add_shells(amount: int) -> int:
	var before: int = shells
	set_shells(shells + amount)
	return shells - before


func get_sniper_cap() -> int:
	return SHOP.base_sniper_cap + roundi(get_stat_bonus(&"sniper_cap"))


func set_sniper_ammo(value: int) -> void:
	var clamped: int = clampi(value, 0, get_sniper_cap())
	if clamped == sniper_ammo:
		return
	sniper_ammo = clamped
	sniper_ammo_changed.emit(sniper_ammo)


## Dodaje naboje do SR-9 do limitu. Zwraca, ile faktycznie weszło.
func add_sniper_ammo(amount: int) -> int:
	var before: int = sniper_ammo
	set_sniper_ammo(sniper_ammo + amount)
	return sniper_ammo - before


## Zapas amunicji danego rodzaju (`WeaponData.ammo_type`): &"rifle", &"shells" albo &"sniper".
func get_reserve(ammo_type: StringName) -> int:
	match ammo_type:
		&"shells":
			return shells
		&"sniper":
			return sniper_ammo
	return ammo


func set_reserve(ammo_type: StringName, value: int) -> void:
	match ammo_type:
		&"shells":
			set_shells(value)
		&"sniper":
			set_sniper_ammo(value)
		_:
			set_ammo(value)


func get_reserve_cap(ammo_type: StringName) -> int:
	match ammo_type:
		&"shells":
			return get_shell_cap()
		&"sniper":
			return get_sniper_cap()
	return get_ammo_cap()


func spend_credits(price: int) -> bool:
	if price > stash_credits:
		return false
	stash_credits -= price
	return true


func buy_ammo_pack() -> bool:
	if ammo >= get_ammo_cap() or not spend_credits(SHOP.ammo_pack_price):
		return false
	add_ammo(SHOP.ammo_pack_size)
	return _traded()


func get_ammo_fill_price() -> int:
	return SHOP.get_ammo_price(get_ammo_cap() - ammo)


func buy_ammo_fill() -> bool:
	if ammo >= get_ammo_cap() or not spend_credits(get_ammo_fill_price()):
		return false
	set_ammo(get_ammo_cap())
	return _traded()


func buy_shell_pack() -> bool:
	if shells >= get_shell_cap() or not spend_credits(SHOP.shell_pack_price):
		return false
	add_shells(SHOP.shell_pack_size)
	return _traded()


func get_shell_fill_price() -> int:
	return SHOP.get_shell_price(get_shell_cap() - shells)


func buy_shell_fill() -> bool:
	if shells >= get_shell_cap() or not spend_credits(get_shell_fill_price()):
		return false
	set_shells(get_shell_cap())
	return _traded()


func buy_sniper_pack() -> bool:
	if sniper_ammo >= get_sniper_cap() or not spend_credits(SHOP.sniper_pack_price):
		return false
	add_sniper_ammo(SHOP.sniper_pack_size)
	return _traded()


func get_sniper_fill_price() -> int:
	return SHOP.get_sniper_price(get_sniper_cap() - sniper_ammo)


func buy_sniper_fill() -> bool:
	if sniper_ammo >= get_sniper_cap() or not spend_credits(get_sniper_fill_price()):
		return false
	set_sniper_ammo(get_sniper_cap())
	return _traded()


# --- arsenał: kupione bronie i zestaw ----------------------------------------

## Czy gracz ma broń danego rodzaju (bronie spoza oferty handlarza są od startu).
func owns_weapon(kind: StringName) -> bool:
	return SHOP.get_weapon(kind) == null or owned_weapons.has(String(kind))


## Zakup broni na stałe u handlarza (kredyty ze schowka).
func buy_weapon(kind: StringName) -> bool:
	var offer: ShopWeaponData = SHOP.get_weapon(kind)
	if offer == null or owns_weapon(kind) or not spend_credits(offer.price):
		return false
	owned_weapons.append(String(kind))
	weapons_changed.emit()
	return _traded()


## Bronie główne w slotach 1 i 3 (klawisze 1 i 3).
func get_loadout() -> Array[StringName]:
	var result: Array[StringName] = []
	for kind: String in loadout:
		result.append(StringName(kind))
	return result


## Broń główna w slocie zestawu (0 = klawisz 1, 1 = klawisz 3).
func get_primary(slot: int) -> StringName:
	return StringName(loadout[clampi(slot, 0, loadout.size() - 1)])


## Posiadane bronie główne (do wyboru w zestawie).
func get_owned_primaries() -> Array[StringName]:
	var result: Array[StringName] = []
	for kind: StringName in PRIMARY_KINDS:
		if owns_weapon(kind):
			result.append(kind)
	return result


## Powód, dla którego nie da się włożyć broni do slotu zestawu ("" = można).
func loadout_block_reason(slot: int, kind: StringName) -> String:
	if slot < 0 or slot >= DEFAULT_LOADOUT.size() or not PRIMARY_KINDS.has(kind):
		return "To nie jest broń główna"
	if not owns_weapon(kind):
		return "Kup tę broń (ARSENAŁ albo handlarz)"
	if not in_base:
		return "Zestaw zmienisz tylko w bazie albo w kryjówce"
	return ""


## Wkłada broń do slotu zestawu; jeśli jest w drugim slocie, bronie zamieniają się miejscami.
func set_primary(slot: int, kind: StringName) -> bool:
	if loadout_block_reason(slot, kind) != "":
		return false
	if loadout[slot] == String(kind):
		return true
	var other: int = loadout.find(String(kind))
	if other >= 0:
		loadout[other] = loadout[slot]
	loadout[slot] = String(kind)
	loadout_changed.emit()
	_autosave()
	return true


## Rodzaje modułów, które mogą wypaść (u wrogów, w ofercie, w nagrodach): bez broni jeszcze niekupionych.
func get_loot_kinds() -> PackedStringArray:
	var result := PackedStringArray()
	for kind: Variant in CATALOG.weapon_slots.keys():
		if owns_weapon(StringName(str(kind))):
			result.append(str(kind))
	return result


func buy_medkit() -> bool:
	if medkits >= SHOP.max_consumables or not spend_credits(SHOP.medkit_price):
		return false
	medkits += 1
	return _traded()


func buy_gas_can() -> bool:
	if gas_cans >= SHOP.max_consumables or not spend_credits(SHOP.gas_can_price):
		return false
	gas_cans += 1
	return _traded()


func use_medkit() -> bool:
	if medkits <= 0:
		return false
	medkits -= 1
	return _traded()


func use_gas_can() -> bool:
	if gas_cans <= 0:
		return false
	gas_cans -= 1
	return _traded()


func buy_upgrade(id: StringName) -> bool:
	var upgrade: ShopUpgradeData = SHOP.get_upgrade(id)
	if upgrade == null:
		return false
	var level: int = get_upgrade_level(id)
	if level >= upgrade.max_level or not spend_credits(upgrade.get_price(level)):
		return false
	upgrades[String(id)] = level + 1
	return _traded()


func buy_offer(mod: ModItem) -> bool:
	if not shop_offer.has(mod) or not spend_credits(SHOP.get_mod_price(mod)):
		return false
	shop_offer.erase(mod)
	stash_mods.append(mod)
	return _traded()


## Sprzedaż modułu ze schowka (zamontowanych nie da się sprzedać).
func sell_mod(mod: ModItem) -> bool:
	var index: int = stash_mods.find(mod)
	if index < 0:
		return false
	stash_mods.remove_at(index)
	stash_credits += SHOP.get_sell_price(mod)
	return _traded()


## Sprzedaż złomu ze schowka. Zwraca zarobione kredyty.
func sell_scrap(amount: int) -> int:
	amount = mini(amount, stash_scrap)
	if amount <= 0:
		return 0
	stash_scrap -= amount
	stash_credits += amount * SHOP.scrap_sell_price
	_traded()
	return amount * SHOP.scrap_sell_price


# --- warsztat: złom --------------------------------------------------------

func get_crafting() -> CraftingData:
	return CRAFTING


## Czy moduł jest w schowku albo zamontowany (tylko takie można obrabiać w warsztacie).
func owns_mod(mod: ModItem) -> bool:
	return stash_mods.has(mod) or is_equipped(mod)


func is_equipped(mod: ModItem) -> bool:
	return mod != null and get_equipped(mod.weapon_kind, mod.slot) == mod


func get_upgrade_cost(mod: ModItem) -> int:
	return CRAFTING.get_upgrade_cost(mod.rarity.id, mod.level)


func can_upgrade(mod: ModItem) -> bool:
	return owns_mod(mod) and mod.level < CRAFTING.max_level and stash_scrap >= get_upgrade_cost(mod)


## Ulepszenie modułu o poziom (wszystkie cechy rosną o `level_bonus`).
func upgrade_mod(mod: ModItem) -> bool:
	if not can_upgrade(mod):
		return false
	var cost: int = get_upgrade_cost(mod)
	stash_scrap -= cost
	mod.invested_scrap += cost
	mod.level += 1
	return _crafted(mod)


func get_reforge_cost(mod: ModItem) -> int:
	return CRAFTING.get_reforge_cost(mod.rarity.id, mod.reforges)


func can_reforge(mod: ModItem, index: int) -> bool:
	return owns_mod(mod) and index >= 0 and index < mod.affixes.size() and stash_scrap >= get_reforge_cost(mod)


## Przekucie cechy `index` na losową inną (pozostałe cechy zostają).
func reforge_mod(mod: ModItem, index: int) -> bool:
	if not can_reforge(mod, index):
		return false
	var cost: int = get_reforge_cost(mod)
	stash_scrap -= cost
	mod.invested_scrap += cost
	mod.reforges += 1
	ModGenerator.reforge(_rng, CATALOG, mod, index)
	return _crafted(mod)


func get_dismantle_scrap(mod: ModItem) -> int:
	return CRAFTING.get_dismantle_scrap(mod.rarity.id, mod.invested_scrap)


## Rozbiórka modułu ze schowka (zamontowanego nie da się rozebrać). Zwraca odzyskany złom.
func dismantle_mod(mod: ModItem) -> int:
	var index: int = stash_mods.find(mod)
	if index < 0:
		return 0
	stash_mods.remove_at(index)
	var scrap: int = get_dismantle_scrap(mod)
	stash_scrap += scrap
	_crafted(mod)
	return scrap


func _crafted(mod: ModItem) -> bool:
	if is_equipped(mod):
		equipped_changed.emit(mod.weapon_kind)
	mod_crafted.emit(mod)
	shop_changed.emit()
	_autosave()
	return true


func refresh_shop_offer() -> void:
	shop_offer.clear()
	for i: int in SHOP.offer_size:
		var rarity: RarityData = ModGenerator.roll_rarity_at_least(_rng, CATALOG, SHOP.offer_min_rarity)
		shop_offer.append(ModGenerator.roll(_rng, CATALOG, &"", &"", rarity, get_loot_kinds()))
	shop_changed.emit()


func _traded() -> bool:
	shop_changed.emit()
	_autosave()
	return true


# --- ruch oporu: wpływy, projekty, kryjówki, zbieracz -----------------------

func get_resistance() -> ResistanceData:
	return RESISTANCE


func get_influence_level() -> int:
	return RESISTANCE.get_level(influence)


func add_influence(amount: int) -> void:
	if amount <= 0:
		return
	var before: int = get_influence_level()
	influence += amount
	influence_gained.emit(amount, get_influence_level() > before)
	_autosave()


## Wpływy za dostawę łupu do bazy (albo kryjówki).
func get_delivery_influence(mods: Array[ModItem], scrap: int, credits: int, keycards: int) -> int:
	var total: int = 0
	for mod: ModItem in mods:
		total += int(RESISTANCE.mod_influence.get(String(mod.rarity.id), 2))
	total += scrap / maxi(1, RESISTANCE.scrap_per_influence)
	total += credits / maxi(1, RESISTANCE.credits_per_influence)
	total += keycards * RESISTANCE.keycard_influence
	return total


func get_project_level(id: StringName) -> int:
	return int(projects.get(String(id), 0))


## Powód, dla którego nie da się kupić kolejnego poziomu projektu ("" = można).
func project_block_reason(id: StringName) -> String:
	var project: ResistanceProjectData = RESISTANCE.get_project(id)
	if project == null:
		return "nieznany projekt"
	var level: int = get_project_level(id)
	if level >= project.get_max_level():
		return "maksymalny poziom"
	if get_influence_level() < project.get_required_level(level):
		return "wymaga wpływów %d" % project.get_required_level(level)
	if stash_credits < project.get_price(level):
		return "za mało kredytów"
	return ""


func buy_project(id: StringName) -> bool:
	if project_block_reason(id) != "":
		return false
	var level: int = get_project_level(id)
	spend_credits(RESISTANCE.get_project(id).get_price(level))
	projects[String(id)] = level + 1
	return _resisted()


# --- rozwój postaci ----------------------------------------------------------

func get_skill_tree() -> SkillTreeData:
	return SKILLS


func get_level() -> int:
	return SKILLS.get_level(xp)


func add_xp(amount: int) -> void:
	if amount <= 0:
		return
	var before: int = get_level()
	xp += amount
	xp_gained.emit(amount, get_level() > before)
	_autosave()


## XP za zniszczenie maszyny (tabela łupu, bez niej `default_kill_xp`; elita razy więcej).
func get_kill_xp(enemy: Enemy) -> int:
	var amount: float = float(enemy.loot_table.xp if enemy.loot_table != null else SKILLS.default_kill_xp)
	if enemy.is_elite:
		amount *= SKILLS.elite_xp_mult
	return roundi(amount)


## XP za dostawę łupu do bazy (albo kryjówki).
func get_delivery_xp(mods: Array[ModItem], scrap: int) -> int:
	var total: int = 0
	for mod: ModItem in mods:
		total += SKILLS.get_mod_xp(mod.rarity.id)
	return total + scrap / maxi(1, SKILLS.scrap_per_xp)


func get_spent_points() -> int:
	var total: int = 0
	for id: Variant in skills.keys():
		total += int(skills[id])
	return total


## Wolne punkty: 1 za każdy poziom powyżej pierwszego.
func get_skill_points() -> int:
	return get_level() - 1 - get_spent_points()


## Punkty wydane w ścieżce (otwierają kolejne progi).
func get_path_points(path: StringName) -> int:
	var total: int = 0
	for skill: SkillData in SKILLS.get_path_skills(path):
		total += get_skill_level(skill.id)
	return total


func get_skill_level(id: StringName) -> int:
	return int(skills.get(String(id), 0))


## Wartość perku na wykupionym poziomie (0 = brak).
func get_skill_value(id: StringName) -> float:
	var level: int = get_skill_level(id)
	if level <= 0:
		return 0.0
	var skill: SkillData = SKILLS.get_skill(id)
	return skill.get_value(level) if skill != null else 0.0


## Powód, dla którego nie da się wykupić kolejnego poziomu perku ("" = można).
func skill_block_reason(id: StringName) -> String:
	var skill: SkillData = SKILLS.get_skill(id)
	if skill == null:
		return "nieznany perk"
	if not skill.available:
		return "wkrótce"
	if get_skill_level(id) >= skill.get_max_level():
		return "maksymalny poziom"
	var needed: int = SKILLS.get_tier_requirement(skill.tier)
	if get_path_points(skill.path) < needed:
		return "wymaga %d pkt w ścieżce" % needed
	if get_skill_points() <= 0:
		return "brak punktów"
	return ""


func buy_skill(id: StringName) -> bool:
	if skill_block_reason(id) != "":
		return false
	skills[String(id)] = get_skill_level(id) + 1
	# Nowa aktywna zdolność trafia do pierwszego wolnego slotu.
	if SKILLS.get_skill(id).active and get_ability_slot(id) < 0:
		var empty: int = ability_slots.find("")
		if empty >= 0:
			ability_slots[empty] = String(id)
	# Pierwszy wykupiony ultimate od razu jest wybrany.
	if SKILLS.get_skill(id).is_ultimate() and ultimate == "":
		ultimate = String(id)
	skills_changed.emit()
	_autosave()
	return true


func get_psi_data() -> PsiData:
	return PSI


## Zdolność w slocie (&"" = pusty).
func get_ability(slot: int) -> StringName:
	return StringName(ability_slots[slot]) if slot >= 0 and slot < ABILITY_SLOTS else &""


## Slot, w którym jest zdolność (-1 = nie ma jej w slotach).
func get_ability_slot(id: StringName) -> int:
	return ability_slots.find(String(id))


## Wkłada wykupioną aktywną zdolność do slotu (zamienia się miejscami, jeśli była w drugim).
func set_ability(slot: int, id: StringName) -> bool:
	var skill: SkillData = SKILLS.get_skill(id)
	if slot < 0 or slot >= ABILITY_SLOTS or skill == null or not skill.active or get_skill_level(id) <= 0:
		return false
	var previous: int = get_ability_slot(id)
	if previous >= 0:
		ability_slots[previous] = ability_slots[slot]
	ability_slots[slot] = String(id)
	skills_changed.emit()
	_autosave()
	return true


func get_ultimate_data() -> UltimateData:
	return ULTIMATE


## Wybrany ultimate (&"" = brak).
func get_ultimate() -> StringName:
	return StringName(ultimate)


## Wybiera wykupiony ultimate (jeden naraz; pasek jest wspólny).
func set_ultimate(id: StringName) -> bool:
	var skill: SkillData = SKILLS.get_skill(id)
	if skill == null or not skill.is_ultimate() or get_skill_level(id) <= 0:
		return false
	ultimate = String(id)
	skills_changed.emit()
	_autosave()
	return true


func get_ultimate_ratio() -> float:
	return clampf(ultimate_charge / ULTIMATE.charge_max, 0.0, 1.0)


func is_ultimate_ready() -> bool:
	return ultimate_charge >= ULTIMATE.charge_max


## Ładunek paska ultimate z walki (obrażenia i zniszczone maszyny); bez wybranego ultimate nie rośnie.
func add_ultimate_charge(amount: float) -> void:
	if amount <= 0.0 or ultimate == "" or is_ultimate_ready():
		return
	ultimate_charge = minf(ULTIMATE.charge_max, ultimate_charge + amount)
	ultimate_charged.emit(is_ultimate_ready())


## Zużywa pełny pasek (użycie ultimate).
func consume_ultimate() -> bool:
	if not is_ultimate_ready():
		return false
	ultimate_charge = 0.0
	ultimate_charged.emit(false)
	_autosave()
	return true


func get_respec_price() -> int:
	return SKILLS.respec_base + SKILLS.respec_per_level * get_level()


## Powód, dla którego nie da się zresetować drzewka ("" = można). Reset tylko w bazie, za kredyty.
func respec_block_reason() -> String:
	if get_spent_points() <= 0:
		return "brak wydanych punktów"
	if stash_credits < get_respec_price():
		return "za mało kredytów"
	return ""


func respec() -> bool:
	if respec_block_reason() != "":
		return false
	spend_credits(get_respec_price())
	skills.clear()
	ability_slots = ["", ""]
	ultimate = ""
	skills_changed.emit()
	shop_changed.emit()
	_autosave()
	return true


func is_safehouse_unlocked(index: int) -> bool:
	return safehouses.has(index)


## Powód, dla którego nie da się otworzyć kryjówki ("" = można).
func safehouse_block_reason(index: int) -> String:
	if index < 0 or index >= RESISTANCE.get_safehouse_count():
		return "brak kryjówki"
	if is_safehouse_unlocked(index):
		return "już otwarta"
	if get_influence_level() < RESISTANCE.get_safehouse_level(index):
		return "wymaga wpływów %d" % RESISTANCE.get_safehouse_level(index)
	if stash_keycards < RESISTANCE.get_safehouse_keycards(index):
		return "brak przepustek (w schowku %d/%d)" % [stash_keycards, RESISTANCE.get_safehouse_keycards(index)]
	if stash_credits < RESISTANCE.get_safehouse_price(index):
		return "za mało kredytów (%d/%d)" % [stash_credits, RESISTANCE.get_safehouse_price(index)]
	return ""


## Otwiera kryjówkę: kredyty i przepustki ze schowka.
func unlock_safehouse(index: int) -> bool:
	if safehouse_block_reason(index) != "":
		return false
	spend_credits(RESISTANCE.get_safehouse_price(index))
	stash_keycards -= RESISTANCE.get_safehouse_keycards(index)
	safehouses.append(index)
	return _resisted()


func get_collector_cut() -> float:
	return RESISTANCE.get_collector_cut(get_project_level(&"collectors"))


func get_collector_time() -> float:
	return RESISTANCE.get_collector_time(get_project_level(&"collectors"))


## Ile złomu i kredytów zbieracz odda (po działce): Vector2i(złom, kredyty).
func get_collector_return(scrap: int, credits: int) -> Vector2i:
	var cut: float = get_collector_cut()
	return Vector2i(scrap - roundi(scrap * cut), credits - roundi(credits * cut))


func is_collector_busy() -> bool:
	return not collector_job.is_empty()


func get_collector_time_left() -> float:
	return collector_job.get("time", 0.0) as float


## Zbieracz rusza po łup ze skrzynki (wariant B: bez opłaty, bierze działkę ze złomu i kredytów;
## moduły i przepustki oddaje w całości). Łup trafi do schowka po `get_collector_time()` s.
func dispatch_collector(mods: Array[ModItem], scrap: int, credits: int, keycards: int) -> bool:
	if is_collector_busy():
		return false
	var kept: Vector2i = get_collector_return(scrap, credits)
	collector_job = {"mods": mods.duplicate(), "scrap": kept.x, "credits": kept.y, "keycards": keycards,
			"time": get_collector_time()}
	return _resisted()


func _collector_arrived() -> void:
	var mods: Array[ModItem] = collector_job["mods"] as Array[ModItem]
	var scrap: int = collector_job["scrap"] as int
	var credits: int = collector_job["credits"] as int
	var keycards: int = collector_job["keycards"] as int
	collector_job = {}
	stash_mods.append_array(mods)
	stash_scrap += scrap
	stash_credits += credits
	stash_keycards += keycards
	collector_returned.emit(mods.size(), scrap, credits, keycards)
	shop_changed.emit()
	_resisted()


func _on_enemy_killed(enemy: Node3D, _killer: Node) -> void:
	var machine := enemy as Enemy
	if machine == null:
		return
	if machine.loot_table != null:
		add_influence(machine.loot_table.influence)
	add_xp(get_kill_xp(machine))


func _on_contract_completed(_contract: RefCounted) -> void:
	add_influence(RESISTANCE.contract_influence)
	add_xp(SKILLS.contract_xp)


func _resisted() -> bool:
	resistance_changed.emit()
	shop_changed.emit()
	_autosave()
	return true


# --- Dev / cheats (panel trybu deweloperskiego, `DevPanel`) ----------------------
# Wszystko trafia do schowka (nie przepada po śmierci), emituje zwykłe sygnały i zapisuje grę.

func dev_add_stash_credits(amount: int) -> void:
	stash_credits += amount
	_traded()


func dev_add_stash_scrap(amount: int) -> void:
	stash_scrap += amount
	_traded()


func dev_add_stash_keycards(amount: int) -> void:
	stash_keycards += amount
	_resisted()


## Wpływy do następnego poziomu (na maksymalnym: +100).
func dev_add_influence_level() -> void:
	var next: int = RESISTANCE.get_next_threshold(influence)
	add_influence(next - influence if next > influence else 100)
	_resisted()


## XP na `levels` kolejnych poziomów (każdy poziom = 1 punkt umiejętności).
func dev_add_levels(levels: int) -> void:
	var target: int = mini(get_level() + levels, SKILLS.max_level)
	add_xp(SKILLS.get_total_for(target) - xp)


func dev_fill_ammo() -> void:
	set_ammo(get_ammo_cap())
	set_shells(get_shell_cap())
	set_sniper_ammo(get_sniper_cap())
	_traded()


func dev_add_consumables(amount: int) -> void:
	medkits += amount
	gas_cans += amount
	_traded()


## Moduł prosto do schowka. `kind`/`slot` puste = losowe, `rarity_id` puste = losowa rzadkość.
func dev_add_stash_mod(kind: StringName = &"", slot: StringName = &"", rarity_id: StringName = &"") -> ModItem:
	var rarity: RarityData = CATALOG.get_rarity(rarity_id) if rarity_id != &"" else null
	var mod: ModItem = ModGenerator.roll(_rng, CATALOG, kind, slot, rarity)
	stash_mods.append(mod)
	mod_crafted.emit(mod)
	_traded()
	return mod


## Wszystkie bronie handlarza na stałe (DM-5, SR-9, BR-4).
func dev_unlock_weapons() -> void:
	for offer: ShopWeaponData in SHOP.weapons:
		if not owned_weapons.has(String(offer.kind)):
			owned_weapons.append(String(offer.kind))
	weapons_changed.emit()
	_traded()


func dev_unlock_safehouses() -> void:
	for i: int in RESISTANCE.get_safehouse_count():
		if not safehouses.has(i):
			safehouses.append(i)
	_resisted()


## Wszystkie projekty ruchu oporu na maksymalnym poziomie.
func dev_max_projects() -> void:
	for project: ResistanceProjectData in RESISTANCE.projects:
		projects[String(project.id)] = project.get_max_level()
	_resisted()


## Nowa gra: czyści postęp i zapisuje pusty stan.
func dev_reset_progress() -> void:
	reset()
	_resisted()


## Czyści cały postęp (testy, nowa gra).
func reset() -> void:
	carried_mods.clear()
	carried_scrap = 0
	carried_credits = 0
	carried_keycards = 0
	stash_keycards = 0
	influence = 0
	projects.clear()
	safehouses.clear()
	collector_job = {}
	xp = 0
	skills.clear()
	ability_slots = ["", ""]
	ultimate = ""
	ultimate_charge = 0.0
	owned_weapons.clear()
	loadout = ["rifle", "shotgun"]
	stash_mods.clear()
	stash_scrap = 0
	stash_credits = 0
	equipped.clear()
	ammo = SHOP.start_ammo
	shells = SHOP.start_shells
	sniper_ammo = SHOP.start_sniper_ammo
	medkits = 0
	gas_cans = 0
	upgrades.clear()
	refresh_shop_offer()
	ammo_changed.emit(ammo)
	shells_changed.emit(shells)
	sniper_ammo_changed.emit(sniper_ammo)
	weapons_changed.emit()
	loadout_changed.emit()
	carried_changed.emit()
	resistance_changed.emit()
	skills_changed.emit()
	for kind: Variant in CATALOG.weapon_slots.keys():
		equipped_changed.emit(StringName(str(kind)))


func save_game() -> void:
	var stash: Array[Dictionary] = []
	for mod: ModItem in stash_mods:
		stash.append(mod.to_dict())
	var slots_data: Dictionary = {}
	for kind: Variant in equipped.keys():
		var kind_slots: Dictionary = {}
		for slot: Variant in (equipped[kind] as Dictionary).keys():
			kind_slots[slot] = ((equipped[kind] as Dictionary)[slot] as ModItem).to_dict()
		slots_data[kind] = kind_slots
	var offer: Array[Dictionary] = []
	for mod: ModItem in shop_offer:
		offer.append(mod.to_dict())
	var job: Dictionary = {}
	if not collector_job.is_empty():
		var job_mods: Array[Dictionary] = []
		for mod: ModItem in collector_job["mods"] as Array[ModItem]:
			job_mods.append(mod.to_dict())
		job = {"mods": job_mods, "scrap": collector_job["scrap"], "credits": collector_job["credits"],
				"keycards": collector_job["keycards"], "time": collector_job["time"]}
	var data: Dictionary = {"version": SAVE_VERSION, "stash_scrap": stash_scrap, "ammo": ammo, "shells": shells,
			"sniper_ammo": sniper_ammo, "owned_weapons": owned_weapons, "loadout": loadout,
			"stash_keycards": stash_keycards, "influence": influence, "projects": projects,
			"safehouses": safehouses, "collector": job, "xp": xp, "skills": skills,
			"ability_slots": ability_slots, "ultimate": ultimate, "ultimate_charge": ultimate_charge,
			"medkits": medkits, "gas_cans": gas_cans, "upgrades": upgrades, "shop_offer": offer,
			"stash_credits": stash_credits, "stash_mods": stash,
			"equipped": slots_data}
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		push_warning("Nie można zapisać gry: %s" % save_path)
		return
	file.store_string(JSON.stringify(data, "\t"))


func load_game() -> void:
	if not FileAccess.file_exists(save_path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not parsed is Dictionary:
		push_warning("Uszkodzony zapis gry: %s" % save_path)
		return
	var data := parsed as Dictionary
	stash_scrap = int(data.get("stash_scrap", 0))
	stash_credits = int(data.get("stash_credits", 0))
	stash_keycards = int(data.get("stash_keycards", 0))
	influence = int(data.get("influence", 0))
	projects.clear()
	var saved_projects: Dictionary = data.get("projects", {}) as Dictionary
	for id: Variant in saved_projects.keys():
		projects[str(id)] = int(saved_projects[id])
	xp = maxi(0, int(data.get("xp", 0)))
	skills.clear()
	var saved_skills: Dictionary = data.get("skills", {}) as Dictionary
	for id: Variant in saved_skills.keys():
		var skill: SkillData = SKILLS.get_skill(StringName(str(id)))
		if skill != null:
			skills[str(id)] = clampi(int(saved_skills[id]), 0, skill.get_max_level())
	ability_slots = ["", ""]
	var saved_slots: Array = data.get("ability_slots", []) as Array
	for i: int in mini(saved_slots.size(), ABILITY_SLOTS):
		var slotted := StringName(str(saved_slots[i]))
		var active: SkillData = SKILLS.get_skill(slotted)
		if active != null and active.active and get_skill_level(slotted) > 0:
			ability_slots[i] = String(slotted)
	ultimate = ""
	var saved_ult := StringName(str(data.get("ultimate", "")))
	var ult_skill: SkillData = SKILLS.get_skill(saved_ult)
	if ult_skill != null and ult_skill.is_ultimate() and get_skill_level(saved_ult) > 0:
		ultimate = String(saved_ult)
	ultimate_charge = clampf(float(data.get("ultimate_charge", 0.0)), 0.0, ULTIMATE.charge_max)
	safehouses.clear()
	for index: Variant in data.get("safehouses", []) as Array:
		safehouses.append(int(index))
	collector_job = {}
	var job: Dictionary = data.get("collector", {}) as Dictionary
	if not job.is_empty():
		var job_mods: Array[ModItem] = []
		for entry: Variant in job.get("mods", []) as Array:
			var job_mod: ModItem = ModItem.from_dict(entry as Dictionary, CATALOG)
			if job_mod != null:
				job_mods.append(job_mod)
		collector_job = {"mods": job_mods, "scrap": int(job.get("scrap", 0)), "credits": int(job.get("credits", 0)),
				"keycards": int(job.get("keycards", 0)), "time": float(job.get("time", 0.0))}
	medkits = int(data.get("medkits", 0))
	gas_cans = int(data.get("gas_cans", 0))
	upgrades.clear()
	var saved_upgrades: Dictionary = data.get("upgrades", {}) as Dictionary
	for id: Variant in saved_upgrades.keys():
		upgrades[str(id)] = int(saved_upgrades[id])
	ammo = clampi(int(data.get("ammo", SHOP.start_ammo)), 0, get_ammo_cap())
	shells = clampi(int(data.get("shells", SHOP.start_shells)), 0, get_shell_cap())
	sniper_ammo = clampi(int(data.get("sniper_ammo", SHOP.start_sniper_ammo)), 0, get_sniper_cap())
	owned_weapons.clear()
	for kind: Variant in data.get("owned_weapons", []) as Array:
		if SHOP.get_weapon(StringName(str(kind))) != null and not owned_weapons.has(str(kind)):
			owned_weapons.append(str(kind))
	loadout = ["rifle", "shotgun"]
	var saved_loadout: Array = data.get("loadout", []) as Array
	if saved_loadout.size() == DEFAULT_LOADOUT.size():
		var first := StringName(str(saved_loadout[0]))
		var second := StringName(str(saved_loadout[1]))
		if first != second and PRIMARY_KINDS.has(first) and PRIMARY_KINDS.has(second) \
				and owns_weapon(first) and owns_weapon(second):
			loadout = [String(first), String(second)]
	shop_offer.clear()
	for entry: Variant in data.get("shop_offer", []) as Array:
		var offered: ModItem = ModItem.from_dict(entry as Dictionary, CATALOG)
		if offered != null:
			shop_offer.append(offered)
	stash_mods.clear()
	for entry: Variant in data.get("stash_mods", []) as Array:
		var mod: ModItem = ModItem.from_dict(entry as Dictionary, CATALOG)
		if mod != null:
			stash_mods.append(mod)
	equipped.clear()
	var slots_data: Dictionary = data.get("equipped", {}) as Dictionary
	for kind: Variant in slots_data.keys():
		var kind_slots: Dictionary = {}
		for slot: Variant in (slots_data[kind] as Dictionary).keys():
			var mod: ModItem = ModItem.from_dict((slots_data[kind] as Dictionary)[slot] as Dictionary, CATALOG)
			if mod != null:
				kind_slots[str(slot)] = mod
		equipped[str(kind)] = kind_slots


func _autosave() -> void:
	if autosave:
		save_game()
