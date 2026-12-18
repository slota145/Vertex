class_name DevPanel
extends VBoxContainer
## Tryb deweloperski w menu pauzy (do testów): kody gracza (`DevCheats`), waluty i zasoby do schowka,
## moduły wybranego rodzaju, slotu i rzadkości, arsenał i postęp, świat (wrogowie, tempo gry).
## Zmiany idą przez API `Inventory` / `Player` / `Enemy` (sekcje „Dev / cheats”), więc sygnały, HUD
## i autozapis działają jak w grze. Nagłówek pokazuje bieżące wartości, odświeżane po każdej akcji.

signal back_requested
signal resume_requested

const COLOR_DEV := Color(1.0, 0.45, 0.4)
const COLOR_ON := Color(0.45, 0.95, 0.6)
const KILL_RADIUS: float = 100.0
const GAME_SPEEDS: Array[float] = [0.25, 0.5, 1.0, 2.0]
const CREDITS_AMOUNT: int = 1000
const SCRAP_AMOUNT: int = 500
const KEYCARDS_AMOUNT: int = 5
const CONSUMABLES_AMOUNT: int = 5
const SKILL_POINTS_AMOUNT: int = 5
const RANDOM_MODS_COUNT: int = 5

var _status: Label
var _feedback: Label
## Przełączniki kodów: nazwa flagi `DevCheats` -> [przycisk, podpis].
var _toggles: Dictionary = {}
var _speed_buttons: Array[Button] = []
var _kind_picker: OptionButton
var _slot_picker: OptionButton
var _rarity_picker: OptionButton
var _kinds: Array[StringName] = []
var _reset_button: Button
var _confirm_reset: bool = false


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build()
	visibility_changed.connect(refresh)


## Odświeża stan przełączników i wartości (po każdej akcji i przy pokazaniu panelu).
func refresh() -> void:
	if _status == null:
		return
	for flag: String in _toggles.keys():
		var entry: Array = _toggles[flag] as Array
		var button := entry[0] as Button
		var on: bool = DevCheats.get_flag(StringName(flag))
		button.set_pressed_no_signal(on)
		button.text = "%s: %s" % [entry[1] as String, "WŁ." if on else "WYŁ."]
		button.add_theme_color_override("font_color", COLOR_ON if on else Color.WHITE)
	for i: int in _speed_buttons.size():
		_speed_buttons[i].set_pressed_no_signal(is_equal_approx(Fx.get_game_speed(), GAME_SPEEDS[i]))
	_reset_button.text = "NA PEWNO? KLIKNIJ PONOWNIE, ŻEBY WYMAZAĆ POSTĘP" if _confirm_reset \
			else "RESET POSTĘPU (nowa gra)"
	_status.text = _status_text()


func get_feedback() -> String:
	return _feedback.text


# --- akcje (publiczne: testy i zrzuty) --------------------------------------

func set_cheat(flag: StringName, on: bool) -> void:
	DevCheats.set_flag(flag, on)
	_done("%s: %s" % [(_toggles[String(flag)] as Array)[1] as String, "włączona" if on else "wyłączona"])


func set_game_speed(speed: float) -> void:
	Fx.set_game_speed(speed)
	_done("Tempo gry ×%s" % String.num(speed))


## Moduł wybranego w panelu rodzaju, slotu i rzadkości prosto do schowka.
func add_selected_mod() -> ModItem:
	var kind: StringName = _kinds[_kind_picker.selected]
	var slot: StringName = &""
	if _slot_picker.selected > 0:
		slot = StringName(Inventory.get_catalog().get_slots(kind)[_slot_picker.selected - 1])
	var rarity_id: StringName = &""
	if _rarity_picker.selected > 0:
		rarity_id = Inventory.get_catalog().rarities[_rarity_picker.selected - 1].id
	var mod: ModItem = Inventory.dev_add_stash_mod(kind, slot, rarity_id)
	_done("Do schowka: %s · %s" % [Inventory.get_catalog().get_kind_name(mod.weapon_kind),
			mod.get_display_name(Inventory.get_catalog())])
	return mod


## Wybór w pickerach modułu (rarity_id puste = losowa, slot pusty = losowy).
func select_mod_options(kind: StringName, slot: StringName, rarity_id: StringName) -> void:
	_kind_picker.select(maxi(0, _kinds.find(kind)))
	_fill_slots()
	var slots: PackedStringArray = Inventory.get_catalog().get_slots(kind)
	_slot_picker.select(slots.find(String(slot)) + 1 if slot != &"" else 0)
	var rarity_index: int = 0
	var rarities: Array[RarityData] = Inventory.get_catalog().rarities
	for i: int in rarities.size():
		if rarities[i].id == rarity_id:
			rarity_index = i + 1
	_rarity_picker.select(rarity_index)


## Niszczy żywe maszyny w promieniu `KILL_RADIUS` od gracza (zwykłą drogą: łup i XP). Zwraca liczbę.
func kill_nearby() -> int:
	var player: Player = _player()
	var count: int = 0
	if player != null:
		for node: Node in get_tree().get_nodes_in_group("enemies"):
			var enemy := node as Enemy
			if enemy != null and enemy.is_alive() \
					and enemy.global_position.distance_to(player.global_position) <= KILL_RADIUS:
				enemy.kill_instantly()
				count += 1
	_done("Zniszczono maszyn w promieniu %d m: %d" % [roundi(KILL_RADIUS), count])
	return count


# --- prywatne ----------------------------------------------------------------

func _player() -> Player:
	return get_tree().get_first_node_in_group("player") as Player


func _done(message: String) -> void:
	_confirm_reset = false
	_feedback.text = message
	refresh()


func _restore_player() -> void:
	var player: Player = _player()
	if player == null:
		return
	player.restore_full()
	_done("Pełne zdrowie, tarcza i gaz")


func _charge_ultimate() -> void:
	if Inventory.get_ultimate() == &"":
		_done("Brak wybranego ultimate (ROZWÓJ, próg IV)")
		return
	Inventory.add_ultimate_charge(Inventory.get_ultimate_data().charge_max)
	_done("Ultimate naładowany")


func _teleport_to_base() -> void:
	var player: Player = _player()
	if player == null:
		return
	player.teleport_to(player.get_base_spawn())
	_done("Teleport do bazy")


func _reset_progress() -> void:
	if not _confirm_reset:
		_confirm_reset = true
		_feedback.text = "Reset wymaże cały postęp i zapis. Kliknij jeszcze raz, żeby potwierdzić."
		refresh()
		return
	Inventory.dev_reset_progress()
	_done("Postęp wyzerowany")


func _status_text() -> String:
	var catalog: LootCatalog = Inventory.get_catalog()
	var weapons := PackedStringArray()
	for offer: ShopWeaponData in Inventory.get_shop().weapons:
		weapons.append("%s %s" % [offer.title, "✓" if Inventory.owns_weapon(offer.kind) else "—"])
	var resistance: ResistanceData = Inventory.get_resistance()
	var lines := PackedStringArray([
		"SCHOWEK · kredyty %d · złom %d · przepustki %d · moduły %d" % [Inventory.stash_credits,
				Inventory.stash_scrap, Inventory.stash_keycards, Inventory.stash_mods.size()],
		"NIESIONE · kredyty %d · złom %d · moduły %d" % [Inventory.carried_credits, Inventory.carried_scrap,
				Inventory.carried_mods.size()],
		"POZIOM %d (XP %d) · punkty umiejętności %d · wpływy %d (poziom %d) · kryjówki %d/%d" % [
				Inventory.get_level(), Inventory.xp, Inventory.get_skill_points(), Inventory.influence,
				Inventory.get_influence_level(), Inventory.safehouses.size(), resistance.get_safehouse_count()],
		"AMUNICJA %d/%d · śrut %d/%d · SR-9 %d/%d · apteczki %d · kanistry %d · ultimate %d%%" % [
				Inventory.ammo, Inventory.get_ammo_cap(), Inventory.shells, Inventory.get_shell_cap(),
				Inventory.sniper_ammo, Inventory.get_sniper_cap(), Inventory.medkits, Inventory.gas_cans,
				roundi(Inventory.get_ultimate_ratio() * 100.0)],
		"BRONIE · " + " · ".join(weapons) + " · rodzaje modułów w katalogu: %d" % catalog.weapon_slots.size(),
	])
	var player: Player = _player()
	if player != null:
		lines.append("GRACZ · zdrowie %d/%d · tarcza %d/%d · gaz %d/%d · psi %d" % [roundi(player.health.health),
				roundi(player.health.max_health), roundi(player.shield.shield), roundi(player.shield.data.capacity),
				roundi(player.gas), roundi(player.gas_max), roundi(player.psi.energy)])
	return "\n".join(lines)


func _fill_slots() -> void:
	var catalog: LootCatalog = Inventory.get_catalog()
	_slot_picker.clear()
	_slot_picker.add_item("losowy")
	if _kinds.is_empty():
		return
	for slot: String in catalog.get_slots(_kinds[_kind_picker.selected]):
		_slot_picker.add_item(catalog.get_slot_name(StringName(slot)))
	_slot_picker.select(0)


func _build() -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	add_child(header)
	var title: Label = UiStyle.make_label("TRYB DEWELOPERSKI", COLOR_DEV, 40)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var back: Button = _button("WSTECZ", UiStyle.COLOR_DIM, func() -> void: back_requested.emit())
	back.custom_minimum_size = Vector2(180, 60)
	header.add_child(back)
	var resume: Button = _button("WZNÓW GRĘ", Color.WHITE, func() -> void: resume_requested.emit())
	resume.custom_minimum_size = Vector2(220, 60)
	header.add_child(resume)

	_status = UiStyle.make_label("", Color.WHITE, 18)
	add_child(_status)
	_feedback = UiStyle.make_label("Wybierz akcję. Zasoby trafiają do SCHOWKA (nie przepadają po śmierci).",
			UiStyle.COLOR_ACCENT, 22)
	add_child(_feedback)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 20)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(columns)
	var left: VBoxContainer = _column(columns)
	var middle: VBoxContainer = _column(columns)
	var world: VBoxContainer = _column(columns)
	var right: VBoxContainer = _column(columns)

	_section(left, "GRACZ")
	_toggle(left, &"god_mode", "NIEŚMIERTELNOŚĆ")
	_toggle(left, &"infinite_gas", "NIESKOŃCZONY GAZ")
	_toggle(left, &"infinite_psi", "NIESKOŃCZONA PSI-ENERGIA")
	left.add_child(_button("PEŁNE ZDROWIE I TARCZA", Color.WHITE, _restore_player))
	left.add_child(_button("NAŁADUJ ULTIMATE", Color.WHITE, _charge_ultimate))
	left.add_child(_button("TELEPORT DO BAZY", Color.WHITE, _teleport_to_base))
	_section(world, "ŚWIAT")
	world.add_child(_button("ZABIJ WSZYSTKICH WROGÓW W POBLIŻU (%d m)" % roundi(KILL_RADIUS), COLOR_DEV,
			func() -> void: kill_nearby()))
	_toggle(world, &"enemies_blind", "WROGOWIE NIE WIDZĄ GRACZA")
	world.add_child(UiStyle.make_label("TEMPO GRY", UiStyle.COLOR_DIM, 20))
	var speeds := HBoxContainer.new()
	speeds.add_theme_constant_override("separation", 8)
	world.add_child(speeds)
	for speed: float in GAME_SPEEDS:
		var button: Button = _button("×%s" % String.num(speed), Color.WHITE, set_game_speed.bind(speed))
		button.toggle_mode = true
		button.alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		speeds.add_child(button)
		_speed_buttons.append(button)

	_section(middle, "WALUTY I ZASOBY")
	middle.add_child(_button("+%d KREDYTÓW (do schowka)" % CREDITS_AMOUNT, UiStyle.COLOR_CREDITS, func() -> void:
		Inventory.dev_add_stash_credits(CREDITS_AMOUNT)
		_done("+%d kredytów w schowku" % CREDITS_AMOUNT)))
	middle.add_child(_button("+%d ZŁOMU (do schowka)" % SCRAP_AMOUNT, Color(0.85, 0.75, 0.55), func() -> void:
		Inventory.dev_add_stash_scrap(SCRAP_AMOUNT)
		_done("+%d złomu w schowku" % SCRAP_AMOUNT)))
	middle.add_child(_button("+%d PRZEPUSTEK (do schowka)" % KEYCARDS_AMOUNT, Color.WHITE, func() -> void:
		Inventory.dev_add_stash_keycards(KEYCARDS_AMOUNT)
		_done("+%d przepustek w schowku" % KEYCARDS_AMOUNT)))
	middle.add_child(_button("+WPŁYWY (do następnego poziomu)", Color.WHITE, func() -> void:
		Inventory.dev_add_influence_level()
		_done("Wpływy: poziom %d" % Inventory.get_influence_level())))
	middle.add_child(_button("+1 POZIOM (XP)", Color.WHITE, func() -> void:
		Inventory.dev_add_levels(1)
		_done("Poziom %d" % Inventory.get_level())))
	middle.add_child(_button("+%d PUNKTÓW UMIEJĘTNOŚCI (XP na %d poziomów)" % [SKILL_POINTS_AMOUNT,
			SKILL_POINTS_AMOUNT], Color.WHITE, func() -> void:
		Inventory.dev_add_levels(SKILL_POINTS_AMOUNT)
		_done("Wolne punkty umiejętności: %d" % Inventory.get_skill_points())))
	middle.add_child(_button("PEŁNA AMUNICJA (karabin, śrut, SR-9)", Color.WHITE, func() -> void:
		Inventory.dev_fill_ammo()
		_done("Pełna amunicja")))
	middle.add_child(_button("+%d APTECZEK I +%d KANISTRÓW GAZU" % [CONSUMABLES_AMOUNT, CONSUMABLES_AMOUNT],
			Color.WHITE, func() -> void:
		Inventory.dev_add_consumables(CONSUMABLES_AMOUNT)
		_done("+%d apteczek i kanistrów" % CONSUMABLES_AMOUNT)))
	_section(world, "ARSENAŁ I POSTĘP")
	world.add_child(_button("ODBLOKUJ WSZYSTKIE BRONIE (BR-4, DM-5, SR-9)", Color.WHITE, func() -> void:
		Inventory.dev_unlock_weapons()
		_done("Wszystkie bronie odblokowane")))
	world.add_child(_button("ODBLOKUJ WSZYSTKIE KRYJÓWKI", Color.WHITE, func() -> void:
		Inventory.dev_unlock_safehouses()
		_done("Wszystkie kryjówki otwarte")))
	world.add_child(_button("WYKUP WSZYSTKIE PROJEKTY RUCHU OPORU", Color.WHITE, func() -> void:
		Inventory.dev_max_projects()
		_done("Projekty ruchu oporu na maksimum")))
	_reset_button = _button("", COLOR_DEV, _reset_progress)
	world.add_child(_reset_button)

	_section(right, "MODUŁY")
	var catalog: LootCatalog = Inventory.get_catalog()
	for kind: Variant in catalog.weapon_slots.keys():
		_kinds.append(StringName(str(kind)))
	right.add_child(UiStyle.make_label("Rodzaj", UiStyle.COLOR_DIM, 20))
	_kind_picker = _picker(right)
	for kind: StringName in _kinds:
		_kind_picker.add_item(catalog.get_kind_name(kind))
	_kind_picker.item_selected.connect(func(_index: int) -> void: _fill_slots())
	right.add_child(UiStyle.make_label("Slot", UiStyle.COLOR_DIM, 20))
	_slot_picker = _picker(right)
	right.add_child(UiStyle.make_label("Rzadkość", UiStyle.COLOR_DIM, 20))
	_rarity_picker = _picker(right)
	_rarity_picker.add_item("losowa")
	for rarity: RarityData in catalog.rarities:
		_rarity_picker.add_item(rarity.display_name)
	_fill_slots()
	right.add_child(_button("DODAJ MODUŁ DO SCHOWKA", UiStyle.COLOR_ACCENT, func() -> void: add_selected_mod()))
	right.add_child(_button("DODAJ %d LOSOWYCH MODUŁÓW" % RANDOM_MODS_COUNT, Color.WHITE, func() -> void:
		for i: int in RANDOM_MODS_COUNT:
			Inventory.dev_add_stash_mod()
		_done("+%d losowych modułów w schowku" % RANDOM_MODS_COUNT)))
	right.add_child(UiStyle.make_label("Moduły montuje się w oknie bazy (warsztat).", UiStyle.COLOR_DIM, 20))
	refresh()


func _column(parent: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	return UiStyle.make_scroll_list(column, 8)


func _section(parent: Control, text: String) -> void:
	parent.add_child(UiStyle.make_label(text, UiStyle.COLOR_ACCENT, 28))


func _button(text: String, color: Color, action: Callable) -> Button:
	var button: Button = _compact(UiStyle.make_button(text, color))
	button.pressed.connect(action)
	return button


## Mniejsza czcionka i marginesy: cały panel mieści się na ekranie bez przewijania.
func _compact(button: Button) -> Button:
	button.add_theme_font_size_override("font_size", 20)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var style := button.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		style.content_margin_top = 9.0
		style.content_margin_bottom = 9.0
		button.add_theme_stylebox_override(state, style)
	return button


func _toggle(parent: Control, flag: StringName, label: String) -> void:
	var button: Button = _compact(UiStyle.make_button(label, Color.WHITE))
	button.toggle_mode = true
	button.toggled.connect(func(on: bool) -> void: set_cheat(flag, on))
	parent.add_child(button)
	_toggles[String(flag)] = [button, label]


func _picker(parent: Control) -> OptionButton:
	var picker := OptionButton.new()
	picker.focus_mode = Control.FOCUS_NONE
	picker.add_theme_font_size_override("font_size", 22)
	picker.get_popup().add_theme_font_size_override("font_size", 22)
	picker.custom_minimum_size = Vector2(0, 52)
	parent.add_child(picker)
	return picker
