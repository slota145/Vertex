extends Control
## Sterowanie dotykowe (tylko gdy `Platform.is_mobile`).
## Lewa strona: pływający joystick ruchu (pełne wychylenie = sprint).
## Prawa strona: przeciąganie obraca kamerę. Przyciski naciskają akcje inputu,
## więc logika gracza nie wie o dotyku. Przyciski z `look_drag` też obracają kamerę
## przy przeciąganiu, dzięki czemu można trzymać linkę i jednocześnie celować.


class TouchButton:
	var action: StringName
	var label: String
	## Róg ekranu (0..1), od którego liczymy `offset`.
	var anchor: Vector2
	var offset: Vector2
	var radius: float
	var look_drag: bool
	var touch_index: int = -1
	## Opcjonalny warunek: przycisk jest widoczny i aktywny tylko, gdy zwraca true.
	var enabled_check: Callable = Callable()

	func is_enabled() -> bool:
		return not enabled_check.is_valid() or enabled_check.call() as bool


const JOY_RADIUS: float = 120.0
const JOY_ZONE_WIDTH: float = 0.4
const SPRINT_THRESHOLD: float = 0.92
const COLOR_BASE := Color(1, 1, 1, 0.12)
const COLOR_EDGE := Color(1, 1, 1, 0.35)
const COLOR_PRESSED := Color(1.0, 0.55, 0.15, 0.45)

## Radiany obrotu na piksel przeciągnięcia (w jednostkach bazowej rozdzielczości 1920x1080).
@export var look_sensitivity: float = 0.0045

var _buttons: Array[TouchButton] = []
var _joy_touch: int = -1
var _joy_origin: Vector2 = Vector2.ZERO
var _joy_vector: Vector2 = Vector2.ZERO
var _look_touch: int = -1
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = Platform.is_mobile
	set_process_input(visible)
	_font = ThemeDB.fallback_font
	Inventory.base_presence_changed.connect(func(_inside: bool) -> void: queue_redraw())
	_add_button(&"grapple_left", "L", Vector2(0, 1), Vector2(170, -430), 80.0, true)
	_add_button(&"grapple_right", "R", Vector2(1, 1), Vector2(-170, -430), 80.0, true)
	_add_button(&"jump", "SKOK\nGAZ", Vector2(1, 1), Vector2(-170, -180), 95.0, true)
	_add_button(&"crouch", "KUC", Vector2(1, 1), Vector2(-390, -110), 55.0, false)
	_add_button(&"fire", "OGIEŃ", Vector2(1, 1), Vector2(-400, -300), 95.0, true)
	_add_button(&"aim", "CEL", Vector2(1, 1), Vector2(-620, -310), 55.0, true)
	_add_button(&"reload", "PRZEŁ.", Vector2(1, 1), Vector2(-600, -130), 50.0, false)
	_add_button(&"weapon_next", "BROŃ", Vector2(1, 1), Vector2(-620, -480), 50.0, false)
	# Pistolet (slot 4) od razu, bez przewijania przez wszystkie bronie.
	_add_button(&"weapon_slot_4", "PIST.", Vector2(1, 1), Vector2(-770, -430), 42.0, false)
	var workshop: TouchButton = _add_button(&"interact", "BAZA", Vector2(0.5, 1), Vector2(0, -150), 70.0, false)
	workshop.enabled_check = func() -> bool: return Inventory.in_base
	# Ten sam przycisk interakcji poza bazą przyjmuje sygnał ze zleceniem.
	var accept: TouchButton = _add_button(&"interact", "PRZYJ-\nMIJ", Vector2(0.5, 1), Vector2(0, -150), 70.0, false)
	accept.enabled_check = _has_signal
	# W zamkniętej kryjówce ten sam przycisk ją otwiera.
	var unlock: TouchButton = _add_button(&"interact", "OTWÓRZ", Vector2(0.5, 1), Vector2(0, -150), 70.0, false)
	unlock.enabled_check = func() -> bool:
		var safehouse: Safehouse = Safehouse.find_current(get_tree())
		return safehouse != null and not safehouse.is_unlocked()
	# Przed skrzynką z łupem ten sam przycisk (trzymany) ją otwiera.
	var container: TouchButton = _add_button(&"interact", "OTWÓRZ", Vector2(0.5, 1), Vector2(0, -150), 70.0, false)
	container.enabled_check = func() -> bool:
		var target: LootContainer = LootContainer.find_target(get_tree())
		return target != null and not target.is_open
	EventBus.contract_signal_changed.connect(func(_c: RefCounted) -> void: queue_redraw())
	# Zapasy od handlarza: widoczne tylko, gdy coś zostało.
	var medkit: TouchButton = _add_button(&"use_medkit", "APT.", Vector2(0, 1), Vector2(330, -540), 50.0, false)
	medkit.enabled_check = func() -> bool: return Inventory.medkits > 0
	var gas_can: TouchButton = _add_button(&"use_gas_can", "GAZ+", Vector2(0, 1), Vector2(170, -610), 50.0, false)
	gas_can.enabled_check = func() -> bool: return Inventory.gas_cans > 0
	Inventory.shop_changed.connect(queue_redraw)
	# Aktywne zdolności psioniki: widoczne, gdy w slocie coś jest.
	var ability_1: TouchButton = _add_button(&"ability_1", "PSI 1", Vector2(1, 1), Vector2(-170, -620), 55.0, false)
	ability_1.enabled_check = func() -> bool: return Inventory.get_ability(0) != &""
	var ability_2: TouchButton = _add_button(&"ability_2", "PSI 2", Vector2(1, 1), Vector2(-400, -510), 55.0, false)
	ability_2.enabled_check = func() -> bool: return Inventory.get_ability(1) != &""
	# Ultimate: widoczny, gdy jakiś jest wybrany.
	var ult: TouchButton = _add_button(&"ultimate", "ULT", Vector2(1, 1), Vector2(-400, -720), 55.0, false)
	ult.enabled_check = func() -> bool: return Inventory.get_ultimate() != &""
	Inventory.skills_changed.connect(queue_redraw)
	# Menu pauzy (jak Esc): mały przycisk u góry, obok licznika amunicji.
	_add_button(&"pause", "II", Vector2(1, 0), Vector2(-330, 64), 40.0, false)


func _process(_delta: float) -> void:
	# Wejście do zamkniętej kryjówki nie ma sygnału: przycisk OTWÓRZ sprawdzamy co kilka klatek.
	if visible and Engine.get_process_frames() % 15 == 0:
		queue_redraw()


func _has_signal() -> bool:
	var contracts := get_tree().get_first_node_in_group("contracts") as ContractManager
	return not Inventory.in_base and contracts != null and contracts.pending_signal != null \
			and Safehouse.find_current(get_tree()) == null


func _notification(what: int) -> void:
	# Gra zapauzowana (np. warsztat): puszczenia palców nie dotrą, więc zwolnij wszystko od razu.
	if what == NOTIFICATION_PAUSED:
		_release_all()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_on_touch_down(touch.index, touch.position)
		else:
			_on_touch_up(touch.index)
		queue_redraw()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		_on_drag(drag.index, drag.position, drag.relative)
		queue_redraw()


func _draw() -> void:
	var joy_center: Vector2 = _joy_origin if _joy_touch >= 0 else Vector2(240, size.y - 220)
	draw_circle(joy_center, JOY_RADIUS, COLOR_BASE)
	draw_arc(joy_center, JOY_RADIUS, 0, TAU, 48, COLOR_EDGE, 2.0, true)
	draw_circle(joy_center + _joy_vector * JOY_RADIUS, 45.0, COLOR_EDGE)

	for button: TouchButton in _buttons:
		if not button.is_enabled():
			continue
		var center: Vector2 = _button_center(button)
		var pressed: bool = button.touch_index >= 0
		draw_circle(center, button.radius, COLOR_PRESSED if pressed else COLOR_BASE)
		draw_arc(center, button.radius, 0, TAU, 48, COLOR_EDGE, 2.0, true)
		var lines: PackedStringArray = button.label.split("\n")
		var line_height: float = 26.0
		var y: float = center.y - (lines.size() - 1) * line_height * 0.5 + 8.0
		for line: String in lines:
			draw_string(_font, Vector2(center.x - button.radius, y), line,
					HORIZONTAL_ALIGNMENT_CENTER, button.radius * 2.0, 24, Color.WHITE)
			y += line_height


func _add_button(action: StringName, label: String, anchor: Vector2, offset: Vector2,
		radius: float, look_drag: bool) -> TouchButton:
	var button := TouchButton.new()
	button.action = action
	button.label = label
	button.anchor = anchor
	button.offset = offset
	button.radius = radius
	button.look_drag = look_drag
	_buttons.append(button)
	return button


func _release_all() -> void:
	for button: TouchButton in _buttons:
		if button.touch_index >= 0:
			button.touch_index = -1
			Input.action_release(button.action)
	_joy_touch = -1
	_look_touch = -1
	_set_joystick(Vector2.ZERO)
	queue_redraw()


func _button_center(button: TouchButton) -> Vector2:
	return size * button.anchor + button.offset


func _on_touch_down(index: int, pos: Vector2) -> void:
	for button: TouchButton in _buttons:
		if button.touch_index < 0 and button.is_enabled() and pos.distance_to(_button_center(button)) <= button.radius * 1.15:
			button.touch_index = index
			Input.action_press(button.action)
			return
	if pos.x < size.x * JOY_ZONE_WIDTH:
		if _joy_touch < 0:
			_joy_touch = index
			_joy_origin = pos
			_set_joystick(Vector2.ZERO)
	elif _look_touch < 0:
		_look_touch = index


func _on_touch_up(index: int) -> void:
	for button: TouchButton in _buttons:
		if button.touch_index == index:
			button.touch_index = -1
			Input.action_release(button.action)
			return
	if index == _joy_touch:
		_joy_touch = -1
		_set_joystick(Vector2.ZERO)
	elif index == _look_touch:
		_look_touch = -1


func _on_drag(index: int, pos: Vector2, relative: Vector2) -> void:
	if index == _joy_touch:
		_set_joystick(((pos - _joy_origin) / JOY_RADIUS).limit_length(1.0))
		return
	var is_look: bool = index == _look_touch
	for button: TouchButton in _buttons:
		if button.touch_index == index and button.look_drag:
			is_look = true
	if is_look:
		var player := get_tree().get_first_node_in_group("player") as Player
		if player != null:
			player.add_look_input(relative * look_sensitivity)


func _set_joystick(vector: Vector2) -> void:
	_joy_vector = vector
	_set_axis(&"move_left", &"move_right", vector.x)
	_set_axis(&"move_forward", &"move_back", vector.y)
	if vector.length() >= SPRINT_THRESHOLD:
		Input.action_press(&"sprint")
	else:
		Input.action_release(&"sprint")


func _set_axis(negative: StringName, positive: StringName, value: float) -> void:
	if value < 0.0:
		Input.action_press(negative, -value)
		Input.action_release(positive)
	elif value > 0.0:
		Input.action_press(positive, value)
		Input.action_release(negative)
	else:
		Input.action_release(negative)
		Input.action_release(positive)
