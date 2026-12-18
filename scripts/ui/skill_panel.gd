class_name SkillPanel
extends VBoxContainer
## Zakładka ROZWÓJ w oknie bazy: poziom postaci i XP, wolne punkty, cztery ścieżki perków
## pogrupowane w progi (I od razu, II/III/ultimate po wydaniu punktów w ścieżce) i reset za kredyty.
## Perk to przycisk: kliknięcie wykupuje kolejny poziom (logika w `Inventory.buy_skill`).

const SKILL_FONT_SIZE: int = 19
const SKILL_ICON_SIZE: int = 64
const COLOR_XP := Color(0.55, 0.85, 1.0)
const SLOT_KEYS: Array[String] = ["Z", "X"]
const TIER_NAMES: Array[String] = ["PRÓG I", "PRÓG II", "PRÓG III", "ULTIMATE"]

var _header: HBoxContainer
var _columns: HBoxContainer
var _confirm_respec: bool = false
var _refresh_queued: bool = false


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_header = HBoxContainer.new()
	_header.add_theme_constant_override("separation", 24)
	add_child(_header)
	_columns = HBoxContainer.new()
	_columns.add_theme_constant_override("separation", 16)
	_columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_columns)
	Inventory.skills_changed.connect(_queue_refresh)
	Inventory.shop_changed.connect(_queue_refresh)
	Inventory.xp_gained.connect(func(_a: int, _l: bool) -> void: _queue_refresh())
	visibility_changed.connect(func() -> void:
		_confirm_respec = false
		_queue_refresh())


func refresh() -> void:
	_refresh_queued = false
	if not is_visible_in_tree():
		return
	_clear(_header)
	_clear(_columns)
	_build_header()
	for path: StringName in SkillTreeData.PATHS:
		_build_path(path)


func _queue_refresh() -> void:
	if not _refresh_queued:
		_refresh_queued = true
		refresh.call_deferred()


func _build_header() -> void:
	var tree: SkillTreeData = Inventory.get_skill_tree()
	var level: int = Inventory.get_level()
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.add_child(info)
	var text: String = "POZIOM %d" % level
	if level < tree.max_level:
		text += "  ·  XP %d / %d" % [Inventory.xp, tree.get_total_for(level + 1)]
	else:
		text += "  ·  maksimum"
	info.add_child(UiStyle.make_label(text, COLOR_XP, 28))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 12)
	bar.add_theme_stylebox_override("background", _bar_style(Color(0, 0, 0, 0.5)))
	bar.add_theme_stylebox_override("fill", _bar_style(COLOR_XP))
	bar.max_value = float(tree.get_step(level))
	bar.value = float(Inventory.xp - tree.get_total_for(level)) if level < tree.max_level else bar.max_value
	info.add_child(bar)
	info.add_child(UiStyle.make_label("XP za zniszczone maszyny, zlecenia i dostarczony łup. Każdy poziom = 1 punkt.",
			UiStyle.COLOR_DIM, 18))
	var points: int = Inventory.get_skill_points()
	var points_label: Label = UiStyle.make_label("PUNKTY: %d" % points, COLOR_XP if points > 0 else UiStyle.COLOR_DIM, 34)
	points_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_header.add_child(points_label)
	var reason: String = Inventory.respec_block_reason()
	var respec_text: String = "RESET PUNKTÓW · %d kr" % Inventory.get_respec_price()
	if _confirm_respec:
		respec_text = "NA PEWNO? zwraca %d pkt · %d kr" % [Inventory.get_spent_points(), Inventory.get_respec_price()]
	elif reason != "":
		respec_text += "\n(" + reason + ")"
	var respec: Button = UiStyle.make_button(respec_text, UiStyle.COLOR_ACCENT)
	respec.custom_minimum_size = Vector2(360, 0)
	respec.disabled = reason != ""
	respec.pressed.connect(_on_respec_pressed)
	_header.add_child(respec)


func _build_path(path: StringName) -> void:
	var tree: SkillTreeData = Inventory.get_skill_tree()
	var color: Color = SkillTreeData.PATH_COLORS[path] as Color
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_columns.add_child(column)
	column.add_child(UiStyle.make_label(SkillTreeData.PATH_NAMES[path] as String, color, 26))
	var spent: int = Inventory.get_path_points(path)
	column.add_child(UiStyle.make_label("wydane w ścieżce: %d" % spent, UiStyle.COLOR_DIM, 18))
	var list: VBoxContainer = UiStyle.make_scroll_list(column, 8)
	var tier: int = 0
	for skill: SkillData in tree.get_path_skills(path):
		if skill.tier != tier:
			tier = skill.tier
			var needed: int = tree.get_tier_requirement(tier)
			var title: String = TIER_NAMES[clampi(tier - 1, 0, TIER_NAMES.size() - 1)]
			if needed > 0:
				title += " · od %d pkt" % needed
			list.add_child(UiStyle.make_label(title, color if spent >= needed else UiStyle.COLOR_DIM, 20))
		list.add_child(_make_skill_button(skill, color))
		if skill.active and Inventory.get_skill_level(skill.id) > 0:
			list.add_child(_make_slot_row(skill, color))
		if skill.is_ultimate() and Inventory.get_skill_level(skill.id) > 0:
			list.add_child(_make_ultimate_button(skill, color))


func _make_skill_button(skill: SkillData, color: Color) -> Button:
	var level: int = Inventory.get_skill_level(skill.id)
	var reason: String = Inventory.skill_block_reason(skill.id)
	var lines := PackedStringArray()
	var head: String = skill.title.to_upper()
	if skill.active:
		head += " (aktywna)"
	elif skill.is_ultimate():
		head += " (ultimate)"
	if skill.available:
		head += "  %d/%d" % [level, skill.get_max_level()]
	lines.append(head)
	if level > 0:
		lines.append("✔ " + skill.get_level_description(level))
	if skill.available and level < skill.get_max_level():
		var next: String = skill.get_level_description(level + 1)
		lines.append(("→ " + next) if next != "" else skill.description)
	elif not skill.available:
		lines.append(skill.description)
	if reason != "" and reason != "brak punktów" and reason != "maksymalny poziom":
		lines.append("(" + reason + ")")
	var button: Button = UiStyle.make_button("\n".join(lines), color if level > 0 else Color.WHITE)
	button.add_theme_font_size_override("font_size", SKILL_FONT_SIZE)
	button.disabled = reason != ""
	button.tooltip_text = skill.description
	var icon: Texture2D = GameTextures.skill_icon(skill.id)
	if icon != null:
		button.icon = icon
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", SKILL_ICON_SIZE)
		button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if level == 0:
			button.add_theme_color_override("icon_normal_color", Color(1, 1, 1, 0.45))
			button.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.3))
	button.pressed.connect(func() -> void: Inventory.buy_skill(skill.id))
	return button


## Przyciski slotów aktywnej zdolności (zaznaczony = zdolność jest w tym slocie).
func _make_slot_row(skill: SkillData, color: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var current: int = Inventory.get_ability_slot(skill.id)
	for slot: int in Inventory.ABILITY_SLOTS:
		var text: String = "SLOT %d" % (slot + 1)
		if not Platform.is_mobile:
			text += " [%s]" % SLOT_KEYS[slot]
		var button: Button = UiStyle.make_button(text, color if slot == current else UiStyle.COLOR_DIM)
		button.add_theme_font_size_override("font_size", SKILL_FONT_SIZE)
		button.toggle_mode = true
		button.button_pressed = slot == current
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(func() -> void: Inventory.set_ability(slot, skill.id))
		row.add_child(button)
	return row


## Wybór ultimate (jeden naraz, wspólny pasek ładowany walką).
func _make_ultimate_button(skill: SkillData, color: Color) -> Button:
	var chosen: bool = Inventory.get_ultimate() == skill.id
	var text: String = "WYBRANY ULTIMATE" if chosen else "WYBIERZ JAKO ULTIMATE"
	if not Platform.is_mobile:
		text += " [V]"
	var button: Button = UiStyle.make_button(text, color if chosen else UiStyle.COLOR_DIM)
	button.add_theme_font_size_override("font_size", SKILL_FONT_SIZE)
	button.toggle_mode = true
	button.button_pressed = chosen
	button.pressed.connect(func() -> void: Inventory.set_ultimate(skill.id))
	return button


func _on_respec_pressed() -> void:
	if not _confirm_respec:
		_confirm_respec = true
		_queue_refresh()
		return
	_confirm_respec = false
	Inventory.respec()
	_queue_refresh()


func _bar_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(3)
	return style


func _clear(box: Container) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()

