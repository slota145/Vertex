class_name PauseMenu
extends Control
## Menu pauzy pod akcją `pause` (Esc / przycisk II na dotyku): WZNÓW, TRYB DEWELOPERSKI (`DevPanel`),
## WYJDŹ DO PULPITU. Pauzuje drzewo i zwalnia mysz, jak okno bazy (`workshop.gd`). Nie otwiera się,
## gdy inne okno (grupa `MODAL_GROUP`, np. okno bazy) jest otwarte: wtedy Esc zamyka tamto okno.
## Esc na stronie trybu deweloperskiego wraca do strony głównej menu.

signal opened
signal closed

## Okna modalne (właściwość `is_open`): menu pauzy, okno bazy.
const MODAL_GROUP: StringName = &"modal_ui"

var is_open: bool = false

var _main_page: Control
var _dev_page: Control
var _dev_panel: DevPanel


static func is_modal_open(tree: SceneTree, except: Node = null) -> bool:
	for node: Node in tree.get_nodes_in_group(MODAL_GROUP):
		if node != except and node.get("is_open") == true:
			return true
	return false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Przed oknem bazy: Esc, które je zamyka, nie może w tej samej klatce otworzyć menu.
	process_priority = -10
	add_to_group(MODAL_GROUP)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	# Kody trybu deweloperskiego nie przetrwają nowej gry ani przeładowania poziomu.
	DevCheats.reset()
	_build()


func _process(_delta: float) -> void:
	if not Input.is_action_just_pressed("pause"):
		return
	if is_open:
		if _dev_page.visible:
			show_main_page()
		else:
			close()
	elif not is_modal_open(get_tree(), self):
		open()


func open() -> void:
	if is_open:
		return
	is_open = true
	visible = true
	show_main_page()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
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


func show_main_page() -> void:
	_main_page.visible = true
	_dev_page.visible = false


func show_dev_page() -> void:
	if not DevCheats.DEV_MENU_ENABLED:
		return
	_main_page.visible = false
	_dev_page.visible = true
	_dev_panel.refresh()


func get_dev_panel() -> DevPanel:
	return _dev_panel


func is_dev_page_open() -> bool:
	return is_open and _dev_page.visible


func _quit_to_desktop() -> void:
	if Inventory.autosave:
		Inventory.save_game()
	get_tree().quit()


func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_main_page = center
	var panel: PanelContainer = _make_panel()
	panel.custom_minimum_size = Vector2(620, 0)
	center.add_child(panel)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 16)
	panel.add_child(list)
	list.add_child(UiStyle.make_label("PAUZA", UiStyle.COLOR_ACCENT, 44))
	var resume: Button = _make_menu_button("WZNÓW", Color.WHITE)
	resume.pressed.connect(close)
	list.add_child(resume)
	var dev: Button = _make_menu_button("TRYB DEWELOPERSKI", Color(1.0, 0.45, 0.4))
	dev.visible = DevCheats.DEV_MENU_ENABLED
	dev.pressed.connect(show_dev_page)
	list.add_child(dev)
	var quit: Button = _make_menu_button("WYJDŹ DO PULPITU", UiStyle.COLOR_DIM)
	quit.pressed.connect(_quit_to_desktop)
	list.add_child(quit)
	list.add_child(UiStyle.make_label("[Esc] wznów · postęp zapisuje się przy wyjściu", UiStyle.COLOR_DIM, 20))

	var dev_panel_box: PanelContainer = _make_panel()
	dev_panel_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	dev_panel_box.offset_left = 60
	dev_panel_box.offset_top = 40
	dev_panel_box.offset_right = -60
	dev_panel_box.offset_bottom = -40
	add_child(dev_panel_box)
	_dev_page = dev_panel_box
	_dev_panel = DevPanel.new()
	_dev_panel.back_requested.connect(show_main_page)
	_dev_panel.resume_requested.connect(close)
	dev_panel_box.add_child(_dev_panel)
	_dev_page.visible = false


func _make_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = UiStyle.COLOR_PANEL
	style.border_color = UiStyle.COLOR_ACCENT
	style.set_border_width_all(3)
	style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _make_menu_button(text: String, color: Color) -> Button:
	var button: Button = UiStyle.make_button(text, color)
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.custom_minimum_size = Vector2(0, 76)
	button.add_theme_font_size_override("font_size", 30)
	return button
