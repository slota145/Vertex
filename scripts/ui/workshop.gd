extends Control
## Warsztat w bazie oporu: montowanie modułów ze schowka w 3 slotach karabinu i katany
## oraz tablica zleceń (zakładka ZLECENIA).
## Otwierany akcją `interact`, gdy gracz stoi w bazie. Pauzuje grę.
## Interfejs budowany w kodzie ze zwykłych kontrolek (działa myszą i dotykiem).

signal opened
signal closed

const COLOR_ACCENT := Color(1.0, 0.5, 0.12)
const COLOR_PANEL := Color(0.08, 0.085, 0.09, 0.96)
const COLOR_DIM := Color(0.7, 0.7, 0.72)
const FONT_SIZE: int = 24
const TAB_CONTRACTS: StringName = &"contracts"
const TABS: Array[StringName] = [&"rifle", &"katana", &"contracts"]
const KIND_NAMES: Dictionary = {&"rifle": "KARABIN AR-7", &"katana": "KATANA", &"contracts": "ZLECENIA"}
const COLOR_CONTRACT := Color(1.0, 0.78, 0.2)

var is_open: bool = false

var _kind: StringName = &"rifle"
var _slot: StringName = &""
var _scrap_label: Label
var _kind_buttons: Dictionary = {}
var _slot_box: VBoxContainer
var _stash_box: VBoxContainer
var _stash_title: Label
var _summary: Label
var _columns: HBoxContainer
var _board: VBoxContainer
var _board_scroll: ScrollContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build()
	Inventory.equipped_changed.connect(func(_k: StringName) -> void: _refresh())
	EventBus.contract_started.connect(func(_c: RefCounted) -> void: _refresh())


func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("interact"):
		if is_open:
			close()
		elif Inventory.in_base:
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
	if _kind != TAB_CONTRACTS:
		_slot = Inventory.get_catalog().get_slots(_kind)[0]
	_refresh()
	opened.emit()


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	get_tree().paused = false
	if not Platform.is_mobile:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


func _select_kind(kind: StringName) -> void:
	_kind = kind
	if kind != TAB_CONTRACTS:
		_slot = Inventory.get_catalog().get_slots(kind)[0]
	_refresh()


## Otwiera warsztat od razu na tablicy zleceń.
func open_contracts() -> void:
	_kind = TAB_CONTRACTS
	open()


func _select_slot(slot: StringName) -> void:
	_slot = slot
	_refresh()


func _refresh() -> void:
	if not is_open:
		return
	var catalog: LootCatalog = Inventory.get_catalog()
	_scrap_label.text = "ZŁOM: %d · KREDYTY: %d" % [Inventory.stash_scrap, Inventory.stash_credits]
	for kind: StringName in TABS:
		(_kind_buttons[kind] as Button).button_pressed = kind == _kind
	_columns.visible = _kind != TAB_CONTRACTS
	_board_scroll.visible = _kind == TAB_CONTRACTS
	if _kind == TAB_CONTRACTS:
		_refresh_board()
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
		button.custom_minimum_size = Vector2(520, 150)
		button.pressed.connect(_select_slot.bind(slot))
		_slot_box.add_child(button)

	for child: Node in _stash_box.get_children():
		child.queue_free()
	var mods: Array[ModItem] = Inventory.stash_for_slot(_kind, _slot)
	_stash_title.text = "SCHOWEK: %s (%d)" % [catalog.get_slot_name(_slot).to_upper(), mods.size()]
	if Inventory.get_equipped(_kind, _slot) != null:
		var remove: Button = _make_button("Zdejmij zamontowany moduł", COLOR_DIM)
		remove.pressed.connect(func() -> void: Inventory.unequip(_kind, _slot))
		_stash_box.add_child(remove)
	if mods.is_empty():
		var empty := Label.new()
		empty.text = "Brak modułów do tego slotu.\nZdobądź je z maszyn i dostarcz do bazy."
		empty.add_theme_font_size_override("font_size", FONT_SIZE)
		empty.add_theme_color_override("font_color", COLOR_DIM)
		_stash_box.add_child(empty)
	for mod: ModItem in mods:
		var button: Button = _make_button("ZAMONTUJ  " + _mod_text(mod, catalog), mod.rarity.color)
		button.custom_minimum_size = Vector2(0, 110)
		button.pressed.connect(func() -> void: Inventory.equip(mod))
		_stash_box.add_child(button)

	_summary.text = _summary_text(Inventory.get_equipped_mods(_kind))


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
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", color)
	return label


func _mod_text(mod: ModItem, catalog: LootCatalog) -> String:
	return "%s\n%s" % [mod.get_display_name(catalog), ", ".join(mod.get_affix_lines())]


## Suma cech zamontowanych modułów (np. „+23% obrażeń”).
func _summary_text(mods: Array[ModItem]) -> String:
	var totals: Dictionary = {}
	var order: Array[AffixData] = []
	for mod: ModItem in mods:
		for entry: Dictionary in mod.affixes:
			var affix := entry["affix"] as AffixData
			if not totals.has(affix):
				order.append(affix)
			totals[affix] = (totals.get(affix, 0.0) as float) + (entry["value"] as float)
	if order.is_empty():
		return "Brak premii z modułów."
	var lines := PackedStringArray()
	for affix: AffixData in order:
		lines.append(affix.format_value(totals[affix] as float))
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
	title.text = "WARSZTAT OPORU"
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

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 12)
	root.add_child(tabs)
	for kind: StringName in TABS:
		var tab: Button = _make_button(KIND_NAMES[kind] as String, Color.WHITE)
		tab.toggle_mode = true
		tab.custom_minimum_size = Vector2(300, 64)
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

	_slot_box = VBoxContainer.new()
	_slot_box.add_theme_constant_override("separation", 12)
	columns.add_child(_slot_box)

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

	var summary_column := VBoxContainer.new()
	summary_column.custom_minimum_size = Vector2(360, 0)
	columns.add_child(summary_column)
	var summary_title := Label.new()
	summary_title.text = "PREMIE Z MODUŁÓW"
	summary_title.add_theme_font_size_override("font_size", FONT_SIZE)
	summary_title.add_theme_color_override("font_color", COLOR_ACCENT)
	summary_column.add_child(summary_title)
	_summary = Label.new()
	_summary.add_theme_font_size_override("font_size", FONT_SIZE)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD
	summary_column.add_child(_summary)


func _make_button(text: String, color: Color) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode = TextServer.AUTOWRAP_WORD
	button.add_theme_font_size_override("font_size", FONT_SIZE)
	button.add_theme_color_override("font_color", color)
	button.add_theme_color_override("font_pressed_color", color)
	button.add_theme_color_override("font_hover_color", color.lightened(0.2))
	button.add_theme_color_override("font_disabled_color", Color(color, 0.4))
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_stylebox_override("normal", _button_style(Color(0.14, 0.145, 0.155), Color(0.3, 0.3, 0.32)))
	button.add_theme_stylebox_override("hover", _button_style(Color(0.18, 0.185, 0.2), Color(0.45, 0.45, 0.48)))
	button.add_theme_stylebox_override("pressed", _button_style(Color(0.2, 0.13, 0.08), COLOR_ACCENT))
	button.add_theme_stylebox_override("hover_pressed", _button_style(Color(0.22, 0.15, 0.09), COLOR_ACCENT))
	return button


func _button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(14)
	return style
