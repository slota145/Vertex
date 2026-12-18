class_name ExtractionPoint
extends Area3D
## Baza oporu w mieście: strefa, której wejście dostarcza niesiony łup do schowka i pozwala otworzyć warsztat.
## Z `show_pad` to płyta na dachu z pomarańczowym słupem światła; bez niej sama strefa (np. hala ukrytej bazy)
## i napis w `label_offset`.

const COLOR_RESISTANCE := Color(1.0, 0.5, 0.12)
const GROUP: StringName = &"extraction"

@export var pad_size: Vector2 = Vector2(9.0, 9.0)
@export var beacon_height: float = 120.0
@export var show_pad: bool = true
## Strefa bazy, gdy nie ma płyty (od podłogi w górę).
@export var area_size: Vector3 = Vector3(9.0, 4.0, 9.0)
## Napis „BAZA OPORU”, gdy nie ma płyty (względem węzła).
@export var label_offset: Vector3 = Vector3(0.0, 6.0, 0.0)
## Kierunek, w który napis bez płyty jest zwrócony na stałe (jak baner na ścianie, widoczny tylko z tej
## strony); zero = obraca się do kamery.
@export var label_facing: Vector3 = Vector3.ZERO

var _player_inside: bool = false


func _ready() -> void:
	add_to_group(GROUP)
	collision_layer = 128
	collision_mask = 2
	monitoring = true
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(pad_size.x, 4.0, pad_size.y) if show_pad else area_size
	shape.shape = box
	shape.position.y = box.size.y * 0.5
	add_child(shape)
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_build_visual()


## Punkt znacznika bazy na HUD: nad płytą albo przy napisie (brama ukrytej bazy).
func get_marker_position() -> Vector3:
	return global_position + (Vector3.UP * 3.0 if show_pad else label_offset)


func _physics_process(_delta: float) -> void:
	# Łup zebrany już w bazie też od razu trafia do schowka.
	if _player_inside and Inventory.has_carried():
		_deliver()


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		_player_inside = true
		Inventory.set_in_base(true)


func _on_body_exited(body: Node3D) -> void:
	if body is Player:
		_player_inside = false
		Inventory.set_in_base(false)


func _deliver() -> void:
	Inventory.deliver()
	Fx.play_sound(Fx.LOOT_DELIVER, -4.0, 0.0)
	Fx.sparks(global_position + Vector3.UP * 0.5, Vector3.UP, COLOR_RESISTANCE, 40, 8.0, 0.05, 0.6)


func _build_visual() -> void:
	if not show_pad:
		var label: Label3D = _add_label(label_offset)
		if label_facing != Vector3.ZERO:
			label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			label.double_sided = false
			label.pixel_size = 0.013
			label.basis = Basis.looking_at(-label_facing.normalized(), Vector3.UP)
		return
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.16, 0.16, 0.17)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = COLOR_RESISTANCE
	glow.emission_enabled = true
	glow.emission = COLOR_RESISTANCE
	glow.emission_energy_multiplier = 3.0

	_add_box(Vector3(pad_size.x, 0.08, pad_size.y), Vector3(0, 0.04, 0), dark)
	var border: float = 0.25
	_add_box(Vector3(pad_size.x, 0.1, border), Vector3(0, 0.05, pad_size.y * 0.5), glow)
	_add_box(Vector3(pad_size.x, 0.1, border), Vector3(0, 0.05, -pad_size.y * 0.5), glow)
	_add_box(Vector3(border, 0.1, pad_size.y), Vector3(pad_size.x * 0.5, 0.05, 0), glow)
	_add_box(Vector3(border, 0.1, pad_size.y), Vector3(-pad_size.x * 0.5, 0.05, 0), glow)
	# Konsola warsztatu.
	# Konsola warsztatu (z tyłu płyty, żeby nie zasłaniała widoku na starcie).
	_add_box(Vector3(1.4, 1.1, 0.6), Vector3(0, 0.55, pad_size.y * 0.5 - 0.6), dark)
	_add_box(Vector3(1.2, 0.05, 0.5), Vector3(0, 1.12, pad_size.y * 0.5 - 0.6), glow)

	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.albedo_color = Color(COLOR_RESISTANCE, 0.25)
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.6
	beam_mesh.bottom_radius = 0.6
	beam_mesh.height = beacon_height
	beam_mesh.radial_segments = 12
	beam_mesh.cap_top = false
	beam_mesh.cap_bottom = false
	beam_mesh.material = beam_mat
	var beam := MeshInstance3D.new()
	beam.mesh = beam_mesh
	beam.position = Vector3(pad_size.x * 0.5 - 0.8, beacon_height * 0.5, pad_size.y * 0.5 - 0.8)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)

	# Wysoko przy słupie światła: widoczny z sąsiednich dachów, nie zasłania widoku w bazie.
	_add_label(beam.position + Vector3(0, 12.0 - beacon_height * 0.5, 0))


func _add_label(pos: Vector3) -> Label3D:
	var label := Label3D.new()
	label.text = "BAZA OPORU"
	label.font_size = 64
	label.pixel_size = 0.02
	label.modulate = COLOR_RESISTANCE
	label.outline_size = 16
	label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	label.position = pos
	add_child(label)
	return label


func _add_box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	add_child(node)
