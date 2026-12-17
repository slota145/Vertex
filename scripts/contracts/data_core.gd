class_name DataCore
extends Area3D
## Rdzeń danych (zlecenie „Odzysk danych”): wirujący, świecący sześcian na dachu.
## Dotknięcie przez gracza = podniesienie.

signal picked_up

const COLOR_DATA := Color(0.3, 1.0, 0.6)
## Model z `tools/blender/build_transmitter.py`: grafitowa rama z jaśniejszymi narożnikami, w środku
## świecący sześcian za półprzezroczystą szybą (materiały `data_glow` / `data_glass` ustawia kod).
const MODEL_PATH: String = "res://assets/models/enemies/data_core.glb"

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
	_visual.add_child(_build_model())
	var light := OmniLight3D.new()
	light.light_color = COLOR_DATA
	light.light_energy = 1.5
	light.omni_range = 5.0
	_visual.add_child(light)


func _process(delta: float) -> void:
	_time += delta
	_visual.rotation.y += delta * 1.5
	_visual.position.y = 1.0 + sin(_time * 2.0) * 0.15


func _build_model() -> Node3D:
	var glow := StandardMaterial3D.new()
	glow.albedo_color = COLOR_DATA
	glow.emission_enabled = true
	glow.emission = COLOR_DATA
	glow.emission_energy_multiplier = 2.0
	var scene: PackedScene = load(MODEL_PATH) as PackedScene
	var core: Node3D = scene.instantiate() as Node3D if scene != null else null
	if core == null:
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.5, 0.5, 0.5)
		var cube := MeshInstance3D.new()
		cube.mesh = mesh
		cube.material_override = glow
		core = cube
	else:
		var glass := StandardMaterial3D.new()
		glass.albedo_color = Color(COLOR_DATA, 0.18)
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.emission_enabled = true
		glass.emission = COLOR_DATA
		glass.emission_energy_multiplier = 0.25
		for node: Node in core.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = node as MeshInstance3D
			for i: int in mi.mesh.get_surface_count():
				var mat: Material = mi.mesh.surface_get_material(i)
				var mat_name: String = mat.resource_name if mat != null else ""
				if mat_name.begins_with("data_glow"):
					mi.set_surface_override_material(i, glow)
				elif mat_name.begins_with("data_glass"):
					mi.set_surface_override_material(i, glass)
	core.rotation = Vector3(0.6, 0.0, 0.6)
	return core


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		Fx.play_sound(Fx.LOOT_PICKUP, -2.0, 0.0)
		Fx.sparks(global_position + Vector3.UP, Vector3.UP, COLOR_DATA, 30, 6.0, 0.05, 0.5)
		picked_up.emit()
		queue_free()
