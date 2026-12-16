class_name ResistancePanel
extends HBoxContainer
## Zakładka RUCH OPORU w oknie bazy: poziom wpływów, kryjówki (wymagania, stan), projekty za kredyty
## i zbieracz łupu po śmierci (wariant „bez opłaty, bierze działkę”).

const COLOR_INFLUENCE := Color(1.0, 0.5, 0.12)
const COLOR_KEYCARD := LootPickup.KEYCARD_COLOR
const COLOR_PROJECT := Color(0.55, 0.8, 1.0)

var _left: VBoxContainer
var _right: VBoxContainer
var _refresh_queued: bool = false


func _ready() -> void:
	add_theme_constant_override("separation", 24)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left_column := VBoxContainer.new()
	left_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(left_column)
	left_column.add_child(UiStyle.make_label("RUCH OPORU", UiStyle.COLOR_ACCENT, 30))
	_left = UiStyle.make_scroll_list(left_column)
	var right_column := VBoxContainer.new()
	right_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_column.size_flags_stretch_ratio = 1.2
	add_child(right_column)
	right_column.add_child(UiStyle.make_label("PROJEKTY", UiStyle.COLOR_ACCENT, 30))
	_right = UiStyle.make_scroll_list(right_column)
	Inventory.resistance_changed.connect(_queue_refresh)
	Inventory.shop_changed.connect(_queue_refresh)
	Inventory.influence_gained.connect(func(_a: int, _l: bool) -> void: _queue_refresh())
	visibility_changed.connect(_queue_refresh)


func _process(_delta: float) -> void:
	# Odliczanie zbieracza (gra jest zapauzowana, ale panel może być otwarty, gdy wróci).
	if is_visible_in_tree() and Inventory.is_collector_busy() and Engine.get_process_frames() % 30 == 0:
		_queue_refresh()


func refresh() -> void:
	_refresh_queued = false
	if not is_visible_in_tree():
		return
	_clear(_left)
	_clear(_right)
	_build_status()
	_build_collector()
	_build_safehouses()
	_build_projects()


func _queue_refresh() -> void:
	if not _refresh_queued:
		_refresh_queued = true
		refresh.call_deferred()


func _build_status() -> void:
	var data: ResistanceData = Inventory.get_resistance()
	var level: int = Inventory.get_influence_level()
	var next: int = data.get_next_threshold(Inventory.influence)
	var text: String = "WPŁYWY: poziom %d/%d" % [level, data.get_max_level()]
	text += "  (%d/%d)" % [Inventory.influence, next] if next > 0 else "  (%d, maksimum)" % Inventory.influence
	_left.add_child(UiStyle.make_label(text, COLOR_INFLUENCE, 28))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	bar.add_theme_stylebox_override("background", _bar_style(Color(0, 0, 0, 0.5)))
	bar.add_theme_stylebox_override("fill", _bar_style(COLOR_INFLUENCE))
	var floor_value: int = data.level_thresholds[level - 1]
	bar.max_value = maxf(1.0, float(next - floor_value)) if next > 0 else 1.0
	bar.value = float(Inventory.influence - floor_value) if next > 0 else 1.0
	_left.add_child(bar)
	_left.add_child(UiStyle.make_label("Wpływy rosną za dostarczony łup, wykonane zlecenia i zniszczone mechy.\n"
			+ "Nie wydajesz ich — odblokowują kryjówki i kolejne poziomy projektów.", UiStyle.COLOR_DIM, 20))
	_left.add_child(UiStyle.make_label("PRZEPUSTKI KORPORACYJNE: %d w schowku" % Inventory.stash_keycards
			+ ("  (+%d niesione)" % Inventory.carried_keycards if Inventory.carried_keycards > 0 else ""),
			COLOR_KEYCARD, 24))
	_left.add_child(UiStyle.make_label("Zdobywasz je z ciężkich mechów, czasem z wieżyczek, za elitę i odzysk danych.",
			UiStyle.COLOR_DIM, 20))


func _build_collector() -> void:
	_left.add_child(UiStyle.make_label("ZBIERACZ ŁUPU", UiStyle.COLOR_ACCENT, 26))
	var cut: int = roundi(Inventory.get_collector_cut() * 100.0)
	if Inventory.is_collector_busy():
		_left.add_child(UiStyle.make_label("Zbieracz w drodze z twoim łupem — wróci za %d s." %
				ceili(Inventory.get_collector_time_left()), Color.WHITE))
		return
	var cache: LootCache = LootCache.find(get_tree())
	if cache == null:
		_left.add_child(UiStyle.make_label("Po śmierci zbieracz przyniesie łup ze skrzynki prosto do schowka.\n"
				+ "Bez opłaty, ale weźmie %d%% złomu i kredytów (moduły i przepustki oddaje)." % cut,
				UiStyle.COLOR_DIM, 20))
		return
	var kept: Vector2i = Inventory.get_collector_return(cache.scrap, cache.credits)
	var text: String = "WYŚLIJ ZBIERACZA PO SKRZYNKĘ (%s)\nwróci za %d s · odda %d złomu i %d kr (działka %d%%)" % [
			cache.get_summary(), roundi(Inventory.get_collector_time()), kept.x, kept.y, cut]
	var button: Button = UiStyle.make_button(text, LootCache.COLOR_CACHE)
	button.pressed.connect(func() -> void: cache.send_collector())
	_left.add_child(button)


func _build_safehouses() -> void:
	_left.add_child(UiStyle.make_label("KRYJÓWKI", UiStyle.COLOR_ACCENT, 26))
	var all: Array[Safehouse] = Safehouse.find_all(get_tree())
	if all.is_empty():
		_left.add_child(UiStyle.make_label("Brak kryjówek na tej mapie.", UiStyle.COLOR_DIM))
		return
	var base: Node3D = get_tree().get_first_node_in_group(ExtractionPoint.GROUP) as Node3D
	for safehouse: Safehouse in all:
		var dist: String = ""
		if base != null:
			dist = " · %d m od bazy" % roundi(base.global_position.distance_to(safehouse.spawn_point))
		if safehouse.is_unlocked():
			_left.add_child(UiStyle.make_label("%s%s — OTWARTA\nłup, odrodzenie, zaopatrzenie" % [
					safehouse.get_title(), dist], Safehouse.COLOR_OPEN))
		else:
			var reason: String = Inventory.safehouse_block_reason(safehouse.index)
			var state: String = "gotowa do otwarcia na miejscu" if reason == "" else reason
			_left.add_child(UiStyle.make_label("%s%s — zamknięta\n%s · %s" % [safehouse.get_title(), dist,
					safehouse.get_requirements_text(), state], UiStyle.COLOR_DIM))


func _build_projects() -> void:
	for project: ResistanceProjectData in Inventory.get_resistance().projects:
		var level: int = Inventory.get_project_level(project.id)
		var lines := PackedStringArray()
		lines.append("%s · poziom %d/%d" % [project.title.to_upper(), level, project.get_max_level()])
		lines.append(project.description)
		for i: int in project.get_max_level():
			var mark: String = "✔ " if i < level else "• "
			lines.append(mark + project.level_descriptions[i])
		_right.add_child(UiStyle.make_label("\n".join(lines), COLOR_PROJECT if level > 0 else Color.WHITE, 22))
		if level >= project.get_max_level():
			continue
		var reason: String = Inventory.project_block_reason(project.id)
		var text: String = "FINANSUJ POZIOM %d · %d kr · wpływy %d" % [level + 1, project.get_price(level),
				project.get_required_level(level)]
		if reason != "":
			text += "\n(" + reason + ")"
		var button: Button = UiStyle.make_button(text, COLOR_PROJECT)
		button.disabled = reason != ""
		button.pressed.connect(func() -> void: Inventory.buy_project(project.id))
		_right.add_child(button)


func _bar_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(3)
	return style


func _clear(list: VBoxContainer) -> void:
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
