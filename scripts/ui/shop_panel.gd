class_name ShopPanel
extends HBoxContainer
## Zakładka HANDLARZ w oknie bazy: kupno (amunicja, apteczki, kanistry, bronie na stałe, ulepszenia, moduły)
## i sprzedaż (złom, moduły ze schowka). Płaci się kredytami ze schowka.
## W kryjówce (`supplies_only`) tylko zaopatrzenie: amunicja, apteczki, kanistry.

const COLOR_UPGRADE := Color(0.55, 0.8, 1.0)
const COLOR_WEAPON := Color(1.0, 0.82, 0.45)
const SCRAP_BATCH: int = 10

var _buy_list: VBoxContainer
var _sell_list: VBoxContainer
var _refresh_queued: bool = false
var _sell_column: VBoxContainer
## Mini-handlarz w kryjówce: bez ulepszeń, modułów i sprzedaży.
var supplies_only: bool = false:
	set(value):
		if supplies_only != value:
			supplies_only = value
			_queue_refresh()


func _ready() -> void:
	add_theme_constant_override("separation", 24)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var buy_column := VBoxContainer.new()
	buy_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy_column.size_flags_stretch_ratio = 1.3
	add_child(buy_column)
	buy_column.add_child(UiStyle.make_label("KUP", UiStyle.COLOR_ACCENT, 30))
	_buy_list = UiStyle.make_scroll_list(buy_column)
	var sell_column := VBoxContainer.new()
	_sell_column = sell_column
	sell_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(sell_column)
	sell_column.add_child(UiStyle.make_label("SPRZEDAJ", UiStyle.COLOR_ACCENT, 30))
	_sell_list = UiStyle.make_scroll_list(sell_column)
	# Odświeżanie odroczone: przyciski są przebudowywane, a sygnał może przyjść z ich własnego `pressed`.
	Inventory.shop_changed.connect(_queue_refresh)
	Inventory.ammo_changed.connect(func(_a: int) -> void: _queue_refresh())
	Inventory.shells_changed.connect(func(_a: int) -> void: _queue_refresh())
	Inventory.sniper_ammo_changed.connect(func(_a: int) -> void: _queue_refresh())
	visibility_changed.connect(_queue_refresh)


func refresh() -> void:
	_refresh_queued = false
	if not is_visible_in_tree():
		return
	_clear(_buy_list)
	_clear(_sell_list)
	_sell_column.visible = not supplies_only
	_build_buy()
	if not supplies_only:
		_build_sell()


func _queue_refresh() -> void:
	if not _refresh_queued:
		_refresh_queued = true
		refresh.call_deferred()


func _build_buy() -> void:
	var shop: ShopData = Inventory.get_shop()
	var credits: int = Inventory.stash_credits
	var cap: int = Inventory.get_ammo_cap()
	var full: bool = Inventory.ammo >= cap

	_section(_buy_list, "ZAOPATRZENIE")
	_offer(_buy_list, "AMUNICJA +%d   (zapas %d/%d)" % [shop.ammo_pack_size, Inventory.ammo, cap],
			shop.ammo_pack_price, Color.WHITE, full, Inventory.buy_ammo_pack)
	var missing: int = cap - Inventory.ammo
	_offer(_buy_list, "UZUPEŁNIJ AMUNICJĘ DO PEŁNA (+%d)" % missing, Inventory.get_ammo_fill_price(),
			Color.WHITE, full, Inventory.buy_ammo_fill)
	var shell_cap: int = Inventory.get_shell_cap()
	var shells_full: bool = Inventory.shells >= shell_cap
	_offer(_buy_list, "NABOJE DO STRZELBY +%d   (zapas %d/%d)" % [shop.shell_pack_size, Inventory.shells, shell_cap],
			shop.shell_pack_price, Color.WHITE, shells_full, Inventory.buy_shell_pack)
	_offer(_buy_list, "UZUPEŁNIJ NABOJE DO PEŁNA (+%d)" % (shell_cap - Inventory.shells),
			Inventory.get_shell_fill_price(), Color.WHITE, shells_full, Inventory.buy_shell_fill)
	var sniper_cap: int = Inventory.get_sniper_cap()
	var sniper_full: bool = Inventory.sniper_ammo >= sniper_cap
	_offer(_buy_list, "NABOJE DO SR-9 +%d   (zapas %d/%d)" % [shop.sniper_pack_size, Inventory.sniper_ammo, sniper_cap],
			shop.sniper_pack_price, Color.WHITE, sniper_full, Inventory.buy_sniper_pack)
	_offer(_buy_list, "UZUPEŁNIJ NABOJE DO SR-9 DO PEŁNA (+%d)" % (sniper_cap - Inventory.sniper_ammo),
			Inventory.get_sniper_fill_price(), Color.WHITE, sniper_full, Inventory.buy_sniper_fill)
	_offer(_buy_list, "APTECZKA — leczy %d HP, klawisz [H]   (masz %d/%d)" % [
			roundi(shop.medkit_heal), Inventory.medkits, shop.max_consumables],
			shop.medkit_price, Color.WHITE, Inventory.medkits >= shop.max_consumables, Inventory.buy_medkit)
	_offer(_buy_list, "KANISTER GAZU — pełny zbiornik, klawisz [G]   (masz %d/%d)" % [
			Inventory.gas_cans, shop.max_consumables],
			shop.gas_can_price, Color.WHITE, Inventory.gas_cans >= shop.max_consumables, Inventory.buy_gas_can)
	if supplies_only:
		_buy_list.add_child(UiStyle.make_label("Kredyty ze schowka (KREDYTY: %d). Ulepszenia, moduły i skup — u handlarza w bazie."
				% credits, UiStyle.COLOR_DIM))
		return

	_section(_buy_list, "BROŃ (na stałe; zestaw wybierasz w zakładce ARSENAŁ)")
	for weapon: ShopWeaponData in shop.weapons:
		var title: String = "%s\n%s" % [weapon.title.to_upper(), weapon.description]
		if Inventory.owns_weapon(weapon.kind):
			var owned: Button = UiStyle.make_button(title + "\nKUPIONA", COLOR_WEAPON)
			owned.disabled = true
			_buy_list.add_child(owned)
		else:
			_offer(_buy_list, title, weapon.price, COLOR_WEAPON, false, Inventory.buy_weapon.bind(weapon.kind))

	_section(_buy_list, "ULEPSZENIA (na stałe)")
	for upgrade: ShopUpgradeData in shop.upgrades:
		var level: int = Inventory.get_upgrade_level(upgrade.id)
		var text: String = "%s · poziom %d/%d\n%s" % [upgrade.title.to_upper(), level, upgrade.max_level,
				upgrade.description]
		if level >= upgrade.max_level:
			var maxed: Button = UiStyle.make_button(text + "\nMAKSYMALNY POZIOM", COLOR_UPGRADE)
			maxed.disabled = true
			_buy_list.add_child(maxed)
		else:
			_offer(_buy_list, text, upgrade.get_price(level), COLOR_UPGRADE, false,
					Inventory.buy_upgrade.bind(upgrade.id))

	_section(_buy_list, "MODUŁY (nowa dostawa po każdym dostarczeniu łupu)")
	if Inventory.shop_offer.is_empty():
		_buy_list.add_child(UiStyle.make_label("Wyprzedane. Wróć z łupem.", UiStyle.COLOR_DIM))
	var catalog: LootCatalog = Inventory.get_catalog()
	for mod: ModItem in Inventory.shop_offer:
		_offer(_buy_list, _mod_text(mod, catalog), shop.get_mod_price(mod), mod.rarity.color, false,
				Inventory.buy_offer.bind(mod))
	if credits <= 0:
		_buy_list.add_child(UiStyle.make_label(
				"Kredyty dostajesz za zlecenia i sprzedaż złomu oraz modułów.", UiStyle.COLOR_DIM))


func _build_sell() -> void:
	var shop: ShopData = Inventory.get_shop()
	var scrap: int = Inventory.stash_scrap
	_section(_sell_list, "ZŁOM (w schowku: %d)" % scrap)
	var batch: int = mini(SCRAP_BATCH, scrap)
	_sale(_sell_list, "SPRZEDAJ %d ZŁOMU" % batch, batch * shop.scrap_sell_price, Color.WHITE, batch <= 0,
			func() -> void: Inventory.sell_scrap(SCRAP_BATCH))
	_sale(_sell_list, "SPRZEDAJ CAŁY ZŁOM (%d)" % scrap, scrap * shop.scrap_sell_price, Color.WHITE, scrap <= 0,
			func() -> void: Inventory.sell_scrap(Inventory.stash_scrap))

	_section(_sell_list, "MODUŁY ZE SCHOWKA (zamontowanych nie sprzedasz)")
	if Inventory.stash_mods.is_empty():
		_sell_list.add_child(UiStyle.make_label("Schowek jest pusty.", UiStyle.COLOR_DIM))
	var catalog: LootCatalog = Inventory.get_catalog()
	for mod: ModItem in Inventory.stash_mods:
		_sale(_sell_list, _mod_text(mod, catalog), shop.get_sell_price(mod), mod.rarity.color, false,
				func() -> void: Inventory.sell_mod(mod))


func _section(list: VBoxContainer, text: String) -> void:
	list.add_child(UiStyle.make_label(text, UiStyle.COLOR_DIM))


## Przycisk zakupu: zablokowany, gdy brak kredytów albo `blocked` (np. pełny zapas).
func _offer(list: VBoxContainer, text: String, price: int, color: Color, blocked: bool, action: Callable) -> void:
	var button: Button = UiStyle.make_button("%s\nCENA: %d kr" % [text, price], color)
	button.disabled = blocked or price > Inventory.stash_credits
	button.pressed.connect(func() -> void: action.call())
	list.add_child(button)


func _sale(list: VBoxContainer, text: String, price: int, color: Color, blocked: bool, action: Callable) -> void:
	var button: Button = UiStyle.make_button("%s\n+%d kr" % [text, price], color)
	button.disabled = blocked
	button.pressed.connect(action)
	list.add_child(button)


func _mod_text(mod: ModItem, catalog: LootCatalog) -> String:
	return "%s · %s\n%s" % [catalog.get_kind_name(mod.weapon_kind), mod.get_display_name(catalog),
			", ".join(mod.get_affix_lines())]


func _clear(list: VBoxContainer) -> void:
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
