class_name LootPickup
extends RigidBody3D
## Leżący łup: moduł (świecąca kostka w kolorze rzadkości + słup światła) albo złom.
## Po chwili od upadku przyciąga się do gracza w pobliżu i trafia do niesionych rzeczy.

const SCRAP_COLOR := Color(0.6, 0.62, 0.65)

## Moduł albo null, jeśli to złom.
var mod: ModItem
var scrap: int = 0

var _armed_in: float = 0.6
var _magnet: bool = false
var _magnet_speed: float = 4.0
var _visual: Node3D
var _spin: float = 0.0


func _ready() -> void:
	collision_layer = 32
	collision_mask = 1
	lock_rotation = true
	continuous_cd = true
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.15
	shape.shape = sphere
	add_child(shape)
	_build_visual()


func _physics_process(delta: float) -> void:
	_armed_in -= delta
	_spin += delta * 2.5
	_visual.rotation = Vector3(0.4, _spin, 0.0)
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null or _armed_in > 0.0 or not player.health.is_alive():
		return
	var target: Vector3 = player.global_position + Vector3(0, 1.0, 0)
	var distance: float = global_position.distance_to(target)
	if not _magnet and distance <= _magnet_radius():
		_magnet = true
		freeze = true
	if _magnet:
		_magnet_speed = minf(40.0, _magnet_speed + 60.0 * delta)
		global_position = global_position.move_toward(target, _magnet_speed * delta)
		if global_position.distance_to(target) < 0.5:
			_collect()


func _magnet_radius() -> float:
	return 6.0 if mod == null else 4.5


func _collect() -> void:
	if mod != null:
		Inventory.add_mod(mod)
		Fx.play_sound(Fx.LOOT_PICKUP, -4.0, 0.03)
	else:
		Inventory.add_scrap(scrap)
		Fx.play_sound(Fx.SCRAP_PICKUP, -10.0, 0.15)
	queue_free()


func _build_visual() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	var color: Color = mod.rarity.color if mod != null else SCRAP_COLOR
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.5 if mod != null else 0.4
	mat.metallic = 0.6
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.26, 0.26, 0.26) if mod != null else Vector3(0.14, 0.08, 0.18)
	mesh.material = mat
	var cube := MeshInstance3D.new()
	cube.mesh = mesh
	_visual.add_child(cube)
	if mod == null:
		return

	# Słup światła widoczny z daleka (jak w looter shooterach).
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.albedo_color = Color(color, 0.35)
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.03
	beam_mesh.bottom_radius = 0.08
	beam_mesh.height = 4.0
	beam_mesh.radial_segments = 8
	beam_mesh.cap_top = false
	beam_mesh.cap_bottom = false
	beam_mesh.material = beam_mat
	var beam := MeshInstance3D.new()
	beam.mesh = beam_mesh
	beam.position.y = 2.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.2
	light.omni_range = 3.0
	add_child(light)
