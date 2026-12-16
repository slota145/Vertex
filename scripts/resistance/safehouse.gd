class_name Safehouse
extends Area3D
## Kryjówka ruchu oporu w pomieszczeniu wieży (strefa = całe piętro pomieszczenia).
## Zamknięta: terminal z czerwonym ekranem; `interact` w środku otwiera ją za kredyty i przepustki ze schowka
## (`Inventory.unlock_safehouse`). Otwarta działa jak mała baza: dostarcza łup, jest strefą bez wrogów
## (`Inventory.in_base`), daje zaopatrzenie (mini-handlarz w oknie bazy) i punkt odrodzenia.
## Indeks = kolejność od najbliższej bazy (ceny i wymagania w `ResistanceData`, zapis w `Inventory.safehouses`).

const GROUP: StringName = &"safehouse"
const COLOR_OPEN := Color(1.0, 0.5, 0.12)
const COLOR_LOCKED := Color(0.75, 0.2, 0.18)

@export var index: int = 0
## Rozmiar strefy (od podłogi w górę, środek w węźle).
@export var area_size: Vector3 = Vector3(10.0, 3.6, 10.0)
## Punkt odrodzenia (globalny) i terminal z zaopatrzeniem (globalny, obrót w Y).
var spawn_point: Vector3 = Vector3.ZERO
var terminal_point: Vector3 = Vector3.ZERO
var terminal_yaw: float = 0.0

var _player_inside: bool = false
var _screen_mat: StandardMaterial3D
var _label: Label3D
var _light: OmniLight3D


func _ready() -> void:
	add_to_group(GROUP)
	collision_layer = 128
	collision_mask = 2
	monitoring = true
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = area_size
	shape.shape = box
	shape.position.y = area_size.y * 0.5
	add_child(shape)
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_build_visual()
	Inventory.resistance_changed.connect(_on_resistance_changed)
	_update_visual()


func _physics_process(_delta: float) -> void:
	if not _player_inside:
		return
	if is_unlocked():
		if Inventory.has_carried():
			Inventory.deliver()
			Fx.play_sound(Fx.LOOT_DELIVER, -4.0, 0.0)
			Fx.sparks(terminal_point + Vector3.UP * 1.2, Vector3.UP, COLOR_OPEN, 30, 6.0, 0.05, 0.5)
	elif Input.is_action_just_pressed("interact"):
		try_unlock()


func is_unlocked() -> bool:
	return Inventory.is_safehouse_unlocked(index)


func is_player_inside() -> bool:
	return _player_inside


## Otwiera kryjówkę, jeśli stać na to gracza (kredyty i przepustki ze schowka, poziom wpływów).
func try_unlock() -> bool:
	if not Inventory.unlock_safehouse(index):
		Fx.play_sound(Fx.DRY_FIRE, -4.0, 0.0)
		return false
	Fx.play_sound(Fx.LOOT_DELIVER, -2.0, 0.0)
	Fx.sparks(terminal_point + Vector3.UP * 1.2, Vector3.UP, COLOR_OPEN, 50, 8.0, 0.05, 0.7)
	return true


func get_title() -> String:
	return "KRYJÓWKA %d" % (index + 1)


## Wymagania otwarcia (do HUD i zakładki RUCH OPORU).
func get_requirements_text() -> String:
	var data: ResistanceData = Inventory.get_resistance()
	return "%d kr · %d przep. · wpływy %d" % [data.get_safehouse_price(index), data.get_safehouse_keycards(index),
			data.get_safehouse_level(index)]


func get_marker_position() -> Vector3:
	return terminal_point + Vector3.UP * 2.2


func get_spawn_transform() -> Transform3D:
	var look: Vector3 = terminal_point - spawn_point
	look.y = 0.0
	var basis := Basis.IDENTITY
	if look.length() > 0.1:
		basis = Basis(Vector3.UP, atan2(-look.x, -look.z))
	return Transform3D(basis, spawn_point + Vector3.UP * 0.05)


## Wszystkie kryjówki w scenie, w kolejności indeksów.
static func find_all(tree: SceneTree) -> Array[Safehouse]:
	var result: Array[Safehouse] = []
	for node: Node in tree.get_nodes_in_group(GROUP):
		if node is Safehouse:
			result.append(node as Safehouse)
	result.sort_custom(func(a: Safehouse, b: Safehouse) -> bool: return a.index < b.index)
	return result


## Kryjówka, w której stoi gracz (albo null).
static func find_current(tree: SceneTree) -> Safehouse:
	for safehouse: Safehouse in find_all(tree):
		if safehouse.is_player_inside():
			return safehouse
	return null


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		_player_inside = true
		if is_unlocked():
			Inventory.set_in_base(true, true)


func _on_body_exited(body: Node3D) -> void:
	if body is Player:
		_player_inside = false
		if Inventory.in_safehouse:
			Inventory.set_in_base(false)


func _on_resistance_changed() -> void:
	_update_visual()
	if _player_inside and is_unlocked() and not Inventory.in_base:
		Inventory.set_in_base(true, true)
	elif _player_inside and not is_unlocked() and Inventory.in_safehouse:
		Inventory.set_in_base(false)


func _update_visual() -> void:
	var open: bool = is_unlocked()
	var color: Color = COLOR_OPEN if open else COLOR_LOCKED
	_screen_mat.albedo_color = color
	_screen_mat.emission = color
	_label.modulate = color
	_label.text = get_title() if open else get_title() + "\n(zamknięta)"
	_light.visible = open


func _build_visual() -> void:
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.17, 0.17, 0.19)
	dark.roughness = 0.8
	var olive := StandardMaterial3D.new()
	olive.albedo_color = Color(0.28, 0.33, 0.2)
	_screen_mat = StandardMaterial3D.new()
	_screen_mat.emission_enabled = true
	_screen_mat.emission_energy_multiplier = 2.5

	var terminal := StaticBody3D.new()
	terminal.collision_layer = 1 | 64
	terminal.collision_mask = 0
	add_child(terminal)
	terminal.global_position = terminal_point
	terminal.rotation.y = terminal_yaw
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.8, 1.6, 0.5)
	shape.shape = box
	shape.position.y = 0.8
	terminal.add_child(shape)
	# Szafka z ekranem (front w -Z), skrzynki z zaopatrzeniem obok.
	_mesh(terminal, Vector3(0.8, 1.6, 0.5), Vector3(0, 0.8, 0), dark)
	_mesh(terminal, Vector3(0.6, 0.4, 0.02), Vector3(0, 1.2, -0.26), _screen_mat)
	_mesh(terminal, Vector3(0.6, 0.06, 0.02), Vector3(0, 0.6, -0.26), _screen_mat)
	_mesh(terminal, Vector3(0.5, 0.35, 0.4), Vector3(0.75, 0.175, 0.0), olive)
	_mesh(terminal, Vector3(0.4, 0.3, 0.35), Vector3(0.72, 0.5, 0.02), olive)

	_label = Label3D.new()
	_label.font_size = 48
	_label.pixel_size = 0.007
	_label.outline_size = 12
	_label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_label.no_depth_test = false
	terminal.add_child(_label)
	_label.position = Vector3(0, 1.95, 0)

	_light = OmniLight3D.new()
	_light.light_color = COLOR_OPEN
	_light.light_energy = 1.4
	_light.omni_range = 6.0
	terminal.add_child(_light)
	_light.position = Vector3(0, 1.4, -0.8)


func _mesh(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	parent.add_child(node)
