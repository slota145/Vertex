class_name Merchant
extends StaticBody3D
## Handlarz w bazie oporu: lada, robot-sprzedawca z pomarańczową twarzą-ekranem, skrzynie i daszek.
## Sam niczego nie sprzedaje — `interact` przy nim otwiera zakładkę HANDLARZ w oknie bazy.
## Lokalnie front stoiska patrzy w +X.

const COLOR_SCREEN := Color(1.0, 0.55, 0.15)
const COLOR_AWNING := Color(0.85, 0.32, 0.12)

## Z jakiej odległości `interact` otwiera sklep (a nie warsztat).
@export var interact_range: float = 2.6

var _head: Node3D
var _face_mat: StandardMaterial3D
var _time: float = 0.0


func _ready() -> void:
	add_to_group("merchant")
	collision_layer = 1 | 64
	collision_mask = 0
	_build()


func _process(delta: float) -> void:
	_time += delta
	# Robot lekko kiwa głową i mruga ekranem — żeby było widać, że „żyje”.
	_head.rotation.y = sin(_time * 0.7) * 0.35
	_head.rotation.z = sin(_time * 1.3) * 0.05
	var blink: float = 0.25 if fmod(_time, 4.0) < 0.12 else 1.0
	_face_mat.emission_energy_multiplier = 2.2 * blink


## Czy gracz stoi na tyle blisko, żeby handlować.
func is_in_range(body: Node3D) -> bool:
	return body.global_position.distance_to(global_position) <= interact_range


static func find_near(body: Node3D) -> Merchant:
	for node: Node in body.get_tree().get_nodes_in_group("merchant"):
		var merchant := node as Merchant
		if merchant != null and merchant.is_in_range(body):
			return merchant
	return null


func _build() -> void:
	var dark := _mat(Color(0.17, 0.17, 0.19), 0.8, 0.3)
	var metal := _mat(Color(0.42, 0.44, 0.47), 0.4, 0.7)
	var crate := _mat(Color(0.36, 0.3, 0.2), 0.9, 0.0)
	var olive := _mat(Color(0.28, 0.33, 0.2), 0.8, 0.0)
	var awning := _mat(COLOR_AWNING, 0.7, 0.0)
	var glow := _mat(COLOR_SCREEN, 0.5, 0.0)
	glow.emission_enabled = true
	glow.emission = COLOR_SCREEN
	glow.emission_energy_multiplier = 2.5

	# Lada (z kolizją) i pomarańczowy pasek na froncie.
	_box(Vector3(0.8, 1.05, 2.6), Vector3(0.6, 0.525, 0), dark, true)
	_box(Vector3(0.9, 0.06, 2.7), Vector3(0.6, 1.08, 0), metal)
	_box(Vector3(0.02, 0.08, 2.4), Vector3(1.01, 0.85, 0), glow)
	# Na ladzie: skrzynka amunicji, apteczka, kanister.
	_box(Vector3(0.3, 0.16, 0.22), Vector3(0.6, 1.19, -0.8), olive)
	_box(Vector3(0.31, 0.04, 0.23), Vector3(0.6, 1.2, -0.8), glow)
	_box(Vector3(0.26, 0.18, 0.26), Vector3(0.55, 1.2, 0.75), _mat(Color(0.9, 0.9, 0.88), 0.6, 0.0))
	var cross := _mat(Color(0.85, 0.12, 0.1), 0.6, 0.0)
	_box(Vector3(0.02, 0.12, 0.04), Vector3(0.69, 1.2, 0.75), cross)
	_box(Vector3(0.02, 0.04, 0.12), Vector3(0.69, 1.2, 0.75), cross)
	_cylinder(0.11, 0.3, Vector3(0.55, 1.26, 0.25), _mat(Color(0.2, 0.55, 0.85), 0.5, 0.3))

	# Robot za ladą: tułów, ramiona, głowa-monitor.
	_box(Vector3(0.45, 0.8, 0.6), Vector3(-0.2, 1.1, 0), metal, true)
	_box(Vector3(0.12, 0.5, 0.12), Vector3(-0.05, 1.15, 0.42), dark)
	_box(Vector3(0.12, 0.5, 0.12), Vector3(-0.05, 1.15, -0.42), dark)
	_box(Vector3(0.36, 0.1, 0.1), Vector3(0.12, 1.0, 0.42), dark)
	_box(Vector3(0.36, 0.1, 0.1), Vector3(0.12, 1.0, -0.42), dark)
	_head = Node3D.new()
	_head.position = Vector3(-0.2, 1.62, 0)
	add_child(_head)
	_box(Vector3(0.1, 0.18, 0.1), Vector3(0, 0.0, 0), dark, false, _head)
	_box(Vector3(0.36, 0.38, 0.5), Vector3(0, 0.27, 0), dark, false, _head)
	_face_mat = glow.duplicate() as StandardMaterial3D
	_box(Vector3(0.02, 0.28, 0.4), Vector3(0.19, 0.27, 0), _face_mat, false, _head)
	_box(Vector3(0.025, 0.06, 0.06), Vector3(0.2, 0.31, 0.09), dark, false, _head)
	_box(Vector3(0.025, 0.06, 0.06), Vector3(0.2, 0.31, -0.09), dark, false, _head)
	_box(Vector3(0.025, 0.03, 0.18), Vector3(0.2, 0.19, 0), dark, false, _head)
	_cylinder(0.01, 0.3, Vector3(0, 0.6, 0.12), metal, _head)
	_box(Vector3(0.05, 0.05, 0.05), Vector3(0, 0.76, 0.12), glow, false, _head)

	# Skrzynie za i obok stoiska.
	_box(Vector3(0.7, 0.6, 0.7), Vector3(-0.9, 0.3, 1.0), crate, true)
	_box(Vector3(0.6, 0.5, 0.6), Vector3(-0.85, 0.85, 1.0), olive, true)
	_box(Vector3(0.7, 0.6, 0.7), Vector3(-0.9, 0.3, -1.0), crate, true)

	# Daszek na dwóch słupkach.
	_box(Vector3(0.08, 2.6, 0.08), Vector3(-1.2, 1.3, 1.35), metal, true)
	_box(Vector3(0.08, 2.6, 0.08), Vector3(-1.2, 1.3, -1.35), metal, true)
	var roof := _box(Vector3(2.4, 0.06, 3.0), Vector3(0, 2.45, 0), awning)
	roof.rotation.z = deg_to_rad(-8.0)
	_box(Vector3(0.04, 0.25, 3.0), Vector3(1.18, 2.2, 0), awning)

	var sign_label := Label3D.new()
	sign_label.text = "HANDLARZ"
	sign_label.font_size = 64
	sign_label.pixel_size = 0.005
	sign_label.outline_size = 10
	sign_label.modulate = COLOR_SCREEN
	sign_label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sign_label.position = Vector3(0.6, 2.85, 0)
	add_child(sign_label)

	var light := OmniLight3D.new()
	light.light_color = COLOR_SCREEN
	light.light_energy = 1.0
	light.omni_range = 4.0
	light.position = Vector3(0.8, 2.0, 0)
	add_child(light)


func _mat(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat


func _box(size: Vector3, pos: Vector3, mat: Material, solid: bool = false, parent: Node3D = null) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	(parent if parent != null else self).add_child(instance)
	if solid:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		shape.position = pos
		add_child(shape)
	return instance


func _cylinder(radius: float, height: float, pos: Vector3, mat: Material, parent: Node3D = null) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	mesh.material = mat
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	(parent if parent != null else self).add_child(instance)
