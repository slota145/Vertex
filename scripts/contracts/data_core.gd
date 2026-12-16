class_name DataCore
extends Area3D
## Rdzeń danych (zlecenie „Odzysk danych”): wirujący, świecący sześcian na dachu.
## Dotknięcie przez gracza = podniesienie.

signal picked_up

const COLOR_DATA := Color(0.3, 1.0, 0.6)

var _visual: Node3D
var _time: float = 0.0


func _ready() -> void:
	collision_layer = 128
	collision_mask = 2
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.6
	shape.shape = sphere
	shape.position.y = 1.0
	add_child(shape)
	body_entered.connect(_on_body_entered)
	_visual = Node3D.new()
	_visual.position.y = 1.0
	add_child(_visual)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLOR_DATA
	mat.emission_enabled = true
	mat.emission = COLOR_DATA
	mat.emission_energy_multiplier = 3.0
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.5, 0.5, 0.5)
	var cube := MeshInstance3D.new()
	cube.mesh = mesh
	cube.material_override = mat
	cube.rotation = Vector3(0.6, 0.0, 0.6)
	_visual.add_child(cube)
	var light := OmniLight3D.new()
	light.light_color = COLOR_DATA
	light.light_energy = 1.5
	light.omni_range = 5.0
	_visual.add_child(light)


func _process(delta: float) -> void:
	_time += delta
	_visual.rotation.y += delta * 1.5
	_visual.position.y = 1.0 + sin(_time * 2.0) * 0.15


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		Fx.play_sound(Fx.LOOT_PICKUP, -2.0, 0.0)
		Fx.sparks(global_position + Vector3.UP, Vector3.UP, COLOR_DATA, 30, 6.0, 0.05, 0.5)
		picked_up.emit()
		queue_free()
