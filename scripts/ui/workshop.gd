extends Control
## Okno bazy oporu: warsztat (montowanie modułów ze schowka w 3 slotach każdej broni i tarczy,
## ulepszanie, przekucie cechy i rozbiórka modułów za złom, porównanie z zamontowanym),
## tablica zleceń (zakładka ZLECENIA), drzewko rozwoju (zakładka ROZWÓJ, `SkillPanel`)
## handlarz (zakładka HANDLARZ, `ShopPanel`) i zestaw broni (zakładka ARSENAŁ, `LoadoutPanel`, także w kryjówce).
## Otwierany akcją `interact`, gdy gracz stoi w bazie (przy handlarzu — od razu na jego zakładce). Pauzuje grę.
## Interfejs budowany w kodzie ze zwykłych kontrolek (działa myszą i dotykiem).

signal opened
signal closed

const COLOR_ACCENT := UiStyle.COLOR_ACCENT
const COLOR_PANEL := UiStyle.COLOR_PANEL
const COLOR_DIM := UiStyle.COLOR_DIM
const FONT_SIZE: int = UiStyle.FONT_SIZE
const TAB_CONTRACTS: StringName = &"contracts"
const TAB_SHOP: StringName = &"shop"
const TAB_RESISTANCE: StringName = &"resistance"
const TAB_SKILLS: StringName = &"skills"
const TAB_LOADOUT: StringName = &"loadout"
const TABS: Array[StringName] = [&"rifle", &"shotgun", &"battle", &"dmr", &"sniper", &"pistol", &"katana", &"shield",
		&"loadout", &"skills", &"contracts", &"resistance", &"shop"]
const KIND_NAMES: Dictionary = {&"rifle": "KARABIN AR-7", &"shotgun": "STRZELBA", &"battle": "BR-4", &"dmr": "DM-5",
		&"sniper": "SR-9", &"pistol": "PISTOLET", &"katana": "KATANA", &"shield": "TARCZA", &"loadout": "ARSENAŁ",
		&"skills": "ROZWÓJ", &"contracts": "ZLECENIA", &"resistance": "RUCH OPORU", &"shop": "HANDLARZ"}
## Bronie palne z podsumowaniem statystyk w warsztacie (dane bazowe + moduły).
const FIREARM_TABS: Array[StringName] = [&"shotgun", &"battle", &"dmr", &"sniper", &"pistol"]
const COLOR_CONTRACT := Color(1.0, 0.78, 0.2)
const COLOR_SCRAP := Color(0.85, 0.75, 0.55)
const COLOR_BETTER := Color(0.45, 0.95, 0.6)
const COLOR_WORSE := Color(1.0, 0.45, 0.4)

var is_open: bool = false

var _kind: StringName = &"rifle"
var _slot: StringName = &""
## Moduł wybrany w warsztacie (ze schowka albo zamontowany).
var _selected: ModItem
var _confirm_dismantle: bool = false
var _scrap_label: Label
var _kind_buttons: Dictionary = {}
var _slot_box: VBoxContainer
var _stash_box: VBoxContainer
var _stash_title: Label
var _summary: Label
var _detail_box: VBoxContainer
var _slot_column: VBoxContainer
var _columns: HBoxContainer
var _board: VBoxContainer
var _board_scroll: ScrollContainer
var _shop: ShopPanel
var _resistance: ResistancePanel
var _skills: SkillPanel
var _loadout: LoadoutPanel
var _title: Label
## Okno otwarte w kryjówce: tylko zaopatrzenie (mini-handlarz).
var _supplies_only: bool = false
var _refresh_queued: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(PauseMenu.MODAL_GROUP)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build()
	Inventory.equipped_changed.connect(func(_k: StringName) -> void: _queue_refresh())
	Inventory.mod_crafted.connect(func(_m: ModItem) -> void: _queue_refresh())
	EventBus.contract_started.connect(func(_c: RefCounted) -> void: _refresh())
	Inventory.shop_changed.connect(_refresh_header)


func _process(_delta: float) -> void:
	# Menu pauzy (albo inne okno) jest na wierzchu: okno bazy nie reaguje.
	if not is_open and PauseMenu.is_modal_open(get_tree(), self):
		return
	if Input.is_action_just_pressed("interact"):
		if is_open:
			close()
		elif Inventory.in_base:
			var player := get_tree().get_first_node_in_group("player") as Node3D
			if Inventory.in_safehouse:
				open_supplies()
			elif player != null and Merchant.find_near(player) != null:
				open_shop()
			else:
				open()
	elif is_open and Input.is_action_just_pressed("pause"):
		close()


func open() -> void:
	if is_open:
		return
	is_open = true
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _is_weapon_tab(_kind):
		_slot = Inventory.get_catalog().get_slots(_kind)[0]
		_selected = Inventory.get_equipped(_kind, _slot)
		_confirm_dismantle = false
	_refresh()
	opened.emit()


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	_supplies_only = false
	get_tree().paused = false
	if not Platform.is_mobile:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


## Odświeżenie odroczone: sygnały przychodzą z `pressed` przycisków, które `_refresh` przebudowuje.
func _queue_refresh() -> void:
	if not _refresh_queued:
		_refresh_queued = true
		_refresh.call_deferred()


func _select_kind(kind: StringName) -> void:
	_kind = kind
	if _is_weapon_tab(kind):
		_select_slot(Inventory.get_catalog().get_slots(kind)[0])
		return
	_refresh()


## Otwiera warsztat od razu na tablicy zleceń.
func open_contracts() -> void:
	_kind = TAB_CONTRACTS
	open()


## Otwiera okno bazy od razu na drzewku rozwoju.
func open_skills() -> void:
	_kind = TAB_SKILLS
	if is_open:
		_refresh()
	open()


## Otwiera okno bazy od razu u handlarza.
func open_shop() -> void:
	_kind = TAB_SHOP
	if is_open:
		_refresh()
	open()


## Okno w kryjówce: sama zakładka zaopatrzenia (amunicja, apteczki, kanistry).
func open_supplies() -> void:
	_supplies_only = true
	_kind = TAB_SHOP
	if is_open:
		_refresh()
	open()


func _is_weapon_tab(kind: StringName) -> bool:
	return kind != TAB_CONTRACTS and kind != TAB_SHOP and kind != TAB_RESISTANCE and kind != TAB_SKILLS \
			and kind != TAB_LOADOUT


func _refresh_header() -> void:
	if _scrap_label != null:
		_scrap_label.text = "ZŁOM: %d · KREDYTY: %d · AMUNICJA: %d · NABOJE: %d · SR-9: %d" % [
				Inventory.stash_scrap, Inventory.stash_credits, Inventory.ammo, Inventory.shells, Inventory.sniper_ammo]


func _select_slot(slot: StringName) -> void:
	_slot = slot
	_selected = Inventory.get_equipped(_kind, slot)
	_confirm_dismantle = false
	_refresh()


func _refresh() -> void:
	_refresh_queued = false
	if not is_open:
		return
	var catalog: LootCatalog = Inventory.get_catalog()
	_refresh_header()
	for kind: StringName in TABS:
		(_kind_buttons[kind] as Button).button_pressed = kind == _kind
		(_kind_buttons[kind] as Button).visible = not _supplies_only or kind == TAB_SHOP or kind == TAB_LOADOUT
	_title.text = "KRYJÓWKA · ZAOPATRZENIE" if _supplies_only else "BAZA OPORU"
	_shop.supplies_only = _supplies_only
	_columns.visible = _is_weapon_tab(_kind)
	_board_scroll.visible = _kind == TAB_CONTRACTS
	_shop.visible = _kind == TAB_SHOP
	_resistance.visible = _kind == TAB_RESISTANCE
	_skills.visible = _kind == TAB_SKILLS
	_loadout.visible = _kind == TAB_LOADOUT
	if _kind == TAB_LOADOUT:
		_loadout.refresh()
		return
	if _kind == TAB_SKILLS:
		_skills.refresh()
		return
	if _kind == TAB_RESISTANCE:
		_resistance.refresh()
		return
	if _kind == TAB_CONTRACTS:
		_refresh_board()
		return
	if _kind == TAB_SHOP:
		_shop.refresh()
		return

	for child: Node in _slot_box.get_children():
		child.queue_free()
	for slot_name: String in catalog.get_slots(_kind):
		var slot := StringName(slot_name)
		var mod: ModItem = Inventory.get_equipped(_kind, slot)
		var text: String = catalog.get_slot_name(slot).to_upper() + "\n"
		text += _mod_text(mod, catalog) if mod != null else "— pusty —"
		var button: Button = _make_button(text, mod.rarity.color if mod != null else COLOR_DIM)
		button.toggle_mode = true
		button.button_pressed = slot == _slot
		button.custom_minimum_size = Vector2(460, 130)
		button.pressed.connect(_select_slot.bind(slot))
		_slot_box.add_child(button)

	for child: Node in _stash_box.get_children():
		child.queue_free()
	var mods: Array[ModItem] = Inventory.stash_for_slot(_kind, _slot)
	_stash_title.text = "SCHOWEK: %s (%d)" % [catalog.get_slot_name(_slot).to_upper(), mods.size()]
	if mods.is_empty():
		var empty := Label.new()
		empty.text = "Brak modułów do tego slotu.\nZdobądź je z maszyn i dostarcz do bazy."
		empty.add_theme_font_size_override("font_size", FONT_SIZE)
		empty.add_theme_color_override("font_color", COLOR_DIM)
		_stash_box.add_child(empty)
	for mod: ModItem in mods:
		var button: Button = _make_button(_mod_text(mod, catalog), mod.rarity.color)
		button.toggle_mode = true
		button.button_pressed = mod == _selected
		button.custom_minimum_size = Vector2(0, 110)
		button.pressed.connect(_select_mod.bind(mod))
		_stash_box.add_child(button)

	_refresh_detail(catalog)
	_summary.text = _summary_text(Inventory.get_equipped_mods(_kind))
	if _kind == EnergyShield.KIND:
		_summary.text = _shield_stats_text() + "\n" + _summary.text
	elif FIREARM_TABS.has(_kind):
		_summary.text = _firearm_stats_text(_kind) + "\n" + _summary.text


## Panel wybranego modułu: cechy, porównanie z zamontowanym i akcje warsztatu (złom).
func _refresh_detail(catalog: LootCatalog) -> void:
	for child: Node in _detail_box.get_children():
		child.queue_free()
	if _selected != null and not Inventory.owns_mod(_selected):
		_selected = null
	var mod: ModItem = _selected
	if mod == null:
		_detail_box.add_child(_make_label("Wybierz moduł ze schowka albo slot z zamontowanym modułem.", COLOR_DIM))
		return
	var crafting: CraftingData = Inventory.get_crafting()
	var equipped: bool = Inventory.is_equipped(mod)
	_detail_box.add_child(UiStyle.make_label(mod.get_display_name(catalog).to_upper(), mod.rarity.color, 28))
	_detail_box.add_child(_make_label("%s · poziom %d/%d" % ["ZAMONTOWANY" if equipped else "W SCHOWKU",
			mod.level, crafting.max_level], COLOR_DIM))

	var reforge_cost: int = Inventory.get_reforge_cost(mod)
	for i: int in mod.affixes.size():
		var entry: Dictionary = mod.affixes[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var line: Label = _make_label((entry["affix"] as AffixData).format_value(mod.get_value(entry)), Color.WHITE)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(line)
		var reforge: Button = _make_button("PRZEKUJ · %d" % reforge_cost, COLOR_SCRAP)
		reforge.autowrap_mode = TextServer.AUTOWRAP_OFF
		reforge.custom_minimum_size = Vector2(190, 0)
		reforge.tooltip_text = "Wymienia tę cechę na losową inną (%d złomu)" % reforge_cost
		reforge.disabled = not Inventory.can_reforge(mod, i)
		reforge.pressed.connect(_reforge.bind(mod, i))
		row.add_child(reforge)
		_detail_box.add_child(row)

	if not equipped:
		_detail_box.add_child(UiStyle.make_label("PO ZAMONTOWANIU", COLOR_ACCENT))
		for line: Array in _compare_lines(mod):
			_detail_box.add_child(_make_label(line[0] as String, line[1] as Color))

	var install: Button
	if equipped:
		install = _make_button("ZDEJMIJ", COLOR_DIM)
		install.pressed.connect(func() -> void: Inventory.unequip(mod.weapon_kind, mod.slot))
	else:
		install = _make_button("ZAMONTUJ", COLOR_ACCENT)
		install.pressed.connect(func() -> void: Inventory.equip(mod))
	_detail_box.add_child(install)

	var upgrade: Button
	if mod.level >= crafting.max_level:
		upgrade = _make_button("MAKSYMALNY POZIOM", COLOR_DIM)
		upgrade.disabled = true
	else:
		upgrade = _make_button("ULEPSZ DO +%d (+%d%% cech) · %d złomu" % [mod.level + 1,
				roundi(crafting.level_bonus * 100.0), Inventory.get_upgrade_cost(mod)], COLOR_SCRAP)
		upgrade.disabled = not Inventory.can_upgrade(mod)
		upgrade.pressed.connect(func() -> void: Inventory.upgrade_mod(mod))
	_detail_box.add_child(upgrade)

	if not equipped:
		var scrap: int = Inventory.get_dismantle_scrap(mod)
		var text: String = "POTWIERDŹ ROZBIÓRKĘ (+%d złomu)" % scrap if _confirm_dismantle \
				else "ROZBIERZ NA ZŁOM (+%d)" % scrap
		var dismantle: Button = _make_button(text, Color(1.0, 0.4, 0.35))
		dismantle.pressed.connect(_dismantle.bind(mod))
		_detail_box.add_child(dismantle)


## Zmiana premii broni po zamontowaniu `mod` zamiast modułu w jego slocie: [tekst, kolor].
func _compare_lines(mod: ModItem) -> Array[Array]:
	var current: Array[ModItem] = Inventory.get_equipped_mods(mod.weapon_kind)
	var swapped: Array[ModItem] = []
	for other: ModItem in current:
		if other.slot != mod.slot:
			swapped.append(other)
	swapped.append(mod)
	var before: Dictionary = ModGenerator.affix_totals(current)
	var after: Dictionary = ModGenerator.affix_totals(swapped)
	var keys: Array = before.keys()
	for affix: Variant in after.keys():
		if not keys.has(affix):
			keys.append(affix)
	var lines: Array[Array] = []
	for key: Variant in keys:
		var affix := key as AffixData
		var delta: float = (after.get(affix, 0.0) as float) - (before.get(affix, 0.0) as float)
		if absf(delta) < 0.5:
			continue
		var better: bool = (delta < 0.0) == affix.lower_is_better()
		lines.append([affix.format_value(delta), COLOR_BETTER if better else COLOR_WORSE])
	if lines.is_empty():
		lines.append(["bez zmian", COLOR_DIM])
	return lines


func _select_mod(mod: ModItem) -> void:
	_selected = mod
	_confirm_dismantle = false
	_refresh()


func _reforge(mod: ModItem, index: int) -> void:
	_confirm_dismantle = false
	Inventory.reforge_mod(mod, index)


## Rozbiórka wymaga drugiego kliknięcia (potwierdzenia).
func _dismantle(mod: ModItem) -> void:
	if not _confirm_dismantle:
		_confirm_dismantle = true
		_refresh()
		return
	_confirm_dismantle = false
	_selected = null
	Inventory.dismantle_mod(mod)


func _refresh_board() -> void:
	for child: Node in _board.get_children():
		child.queue_free()
	var contracts := get_tree().get_first_node_in_group("contracts") as ContractManager
	if contracts == null:
		_board.add_child(_make_label("Brak łączności z siecią oporu.", COLOR_DIM))
		return
	if contracts.active != null:
		_board.add_child(_make_label("AKTYWNE: %s — %s" % [contracts.active.get_title(), contracts.get_status_text()],
				COLOR_CONTRACT))
		var abandon: Button = _make_button("PORZUĆ ZLECENIE", COLOR_DIM)
		abandon.custom_minimum_size = Vector2(0, 70)
		abandon.pressed.connect(func() -> void:
			contracts.abandon()
			_refresh())
		_board.add_child(abandon)
	_board.add_child(_make_label("Zlecenia ruchu oporu. Nagroda trafia do niesionego łupu: dowieź ją do bazy. "
			+ "Śmierć = zlecenie przepada.", COLOR_DIM))
	var base: Vector3 = contracts.global_position
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player != null:
		base = player.global_position
	for contract: Contract in contracts.offers:
		var dist: float = Vector2(contract.site.x - base.x, contract.site.z - base.z).length()
		var text: String = "%s · %d m\n%s\nNagroda: %s" % [contract.get_title().to_upper(), roundi(dist),
				contract.type.description, contract.get_reward_text()]
		var button: Button = _make_button(text, COLOR_CONTRACT)
		button.custom_minimum_size = Vector2(0, 150)
		button.disabled = contracts.active != null
		button.pressed.connect(func() -> void:
			if contracts.accept(contract):
				close())
		_board.add_child(button)


func _make_label(text: String, color: Color) -> Label:
	return UiStyle.make_label(text, color)


func _mod_text(mod: ModItem, catalog: LootCatalog) -> String:
	return "%s\n%s" % [mod.get_display_name(catalog), ", ".join(mod.get_affix_lines())]


## Suma cech zamontowanych modułów (np. „+23% obrażeń”), z premią z poziomów ulepszeń.
## Wynikowe statystyki tarczy z zamontowanymi modułami.
func _shield_stats_text() -> String:
	var base: ShieldData = preload("res://resources/items/energy_shield.tres")
	var data := ModGenerator.apply_mods(base, Inventory.get_equipped_mods(EnergyShield.KIND)) as ShieldData
	return "TARCZA: %d pkt · pochłania %d%% · odnowa %d/s po %.1f s" % [roundi(data.capacity),
			roundi(minf(data.absorb_fraction, EnergyShield.MAX_ABSORB) * 100.0), roundi(data.recharge_rate),
			data.recharge_delay]


## Wynikowe statystyki broni palnej (strzelba, BR-4, DM-5, SR-9, pistolet) z zamontowanymi modułami.
func _firearm_stats_text(kind: StringName) -> String:
	var base := load(HitscanWeapon.DATA_PATHS[kind] as String) as WeaponData
	var data := ModGenerator.apply_mods(base, Inventory.get_equipped_mods(kind)) as WeaponData
	if kind == &"shotgun":
		return "SG-12: %d × %d obr. · pełne do %d m · %d naboi · odrzut w locie %.1f" % [data.pellets,
				roundi(data.damage), roundi(data.falloff_start), data.magazine_size, data.air_knockback]
	var text: String = "%s: %d obr. · %d/min · %d naboi · przeładowanie %.1f s" % [data.display_name,
			roundi(data.damage), roundi(data.fire_rate_rpm), data.magazine_size, data.reload_time]
	if data.crit_mult > 1.0:
		text += " · krytyk ×%.2f" % data.crit_mult
	if not Inventory.owns_weapon(kind):
		text += "\nBroń do kupienia u handlarza (moduły do niej wypadają dopiero po zakupie)."
	return text


func _summary_text(mods: Array[ModItem]) -> String:
	var totals: Dictionary = ModGenerator.affix_totals(mods)
	if totals.is_empty():
		return "Brak premii z modułów."
	var lines := PackedStringArray()
	for affix: Variant in totals.keys():
		lines.append((affix as AffixData).format_value(totals[affix] as float))
	return "\n".join(lines)


func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_PANEL
	style.border_color = COLOR_ACCENT
	style.set_border_width_all(3)
	style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", style)
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 80
	panel.offset_top = 60
	panel.offset_right = -80
	panel.offset_bottom = -60
	add_child(panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 18)
	panel.add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 24)
	root.add_child(header)
	var title := Label.new()
	_title = title
	title.text = "BAZA OPORU"
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", COLOR_ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_scrap_label = Label.new()
	_scrap_label.add_theme_font_size_override("font_size", 30)
	header.add_child(_scrap_label)
	var close_button: Button = _make_button("ZAMKNIJ", COLOR_DIM)
	close_button.custom_minimum_size = Vector2(200, 64)
	close_button.pressed.connect(close)
	header.add_child(close_button)

	# Zakładki zawijają się do drugiego rzędu, gdy nie mieszczą się w jednym.
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 12)
	tabs.add_theme_constant_override("v_separation", 8)
	root.add_child(tabs)
	for kind: StringName in TABS:
		var tab: Button = _make_button(KIND_NAMES[kind] as String, Color.WHITE)
		tab.toggle_mode = true
		tab.autowrap_mode = TextServer.AUTOWRAP_OFF
		tab.custom_minimum_size = Vector2(120, 56)
		tab.pressed.connect(_select_kind.bind(kind))
		tabs.add_child(tab)
		_kind_buttons[kind] = tab

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(columns)
	_columns = columns

	_board_scroll = ScrollContainer.new()
	_board_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_board_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(_board_scroll)
	_board = VBoxContainer.new()
	_board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board.add_theme_constant_override("separation", 14)
	_board_scroll.add_child(_board)

	_shop = ShopPanel.new()
	_shop.visible = false
	root.add_child(_shop)
	_resistance = ResistancePanel.new()
	_resistance.visible = false
	root.add_child(_resistance)
	_skills = SkillPanel.new()
	_skills.visible = false
	root.add_child(_skills)
	_loadout = LoadoutPanel.new()
	_loadout.visible = false
	root.add_child(_loadout)

	_slot_column = VBoxContainer.new()
	_slot_column.add_theme_constant_override("separation", 12)
	columns.add_child(_slot_column)
	_slot_box = VBoxContainer.new()
	_slot_box.add_theme_constant_override("separation", 12)
	_slot_column.add_child(_slot_box)

	var stash_column := VBoxContainer.new()
	stash_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(stash_column)
	_stash_title = Label.new()
	_stash_title.add_theme_font_size_override("font_size", FONT_SIZE)
	stash_column.add_child(_stash_title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stash_column.add_child(scroll)
	_stash_box = VBoxContainer.new()
	_stash_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stash_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_stash_box)

	var detail_column := VBoxContainer.new()
	detail_column.custom_minimum_size = Vector2(500, 0)
	columns.add_child(detail_column)
	_detail_box = UiStyle.make_scroll_list(detail_column, 10)
	var summary_title := Label.new()
	summary_title.text = "PREMIE Z MODUŁÓW"
	summary_title.add_theme_font_size_override("font_size", FONT_SIZE)
	summary_title.add_theme_color_override("font_color", COLOR_ACCENT)
	_slot_column.add_child(summary_title)
	_summary = Label.new()
	_summary.add_theme_font_size_override("font_size", FONT_SIZE)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD
	_slot_column.add_child(_summary)


func _make_button(text: String, color: Color) -> Button:
	return UiStyle.make_button(text, color)
