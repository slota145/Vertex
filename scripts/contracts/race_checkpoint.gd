class_name RaceCheckpoint
extends Area3D
## Pierścień wyścigu na linkach. Świeci mocno, gdy jest następnym celem, słabo, gdy jest kolejnym.

signal reached(checkpoint: RaceCheckpoint)

const COLOR_RACE := Color(1.0, 0.78, 0.2)
const RADIUS: float = 4.0

var index: int = 0
var is_current: bool = false

var _material: StandardMaterial3D
var _ring: MeshInstance3D


func _ready() -> void:
	collision_layer = 128
	collision_mask = 2
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = RADIUS + 0.5
	shape.shape = sphere
	add_child(shape)
	body_entered.connect(_on_body_entered)
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.albedo_color = COLOR_RACE
	var torus := TorusMesh.new()
	torus.inner_radius = RADIUS - 0.25
	torus.outer_radius = RADIUS
	torus.rings = 32
	torus.ring_segments = 6
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.material_override = _material
	_ring.rotation.x = PI * 0.5
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	set_state(false, false)


## `current` = następny cel, `upcoming` = kolejny po nim (widoczny słabiej), oba false = ukryty.
func set_state(current: bool, upcoming: bool) -> void:
	is_current = current
	visible = current or upcoming
	set_deferred("monitoring", current)
	_material.albedo_color = Color(COLOR_RACE, 0.95 if current else 0.25)


## Obraca pierścień przodem do kierunku lotu.
func face(direction: Vector3) -> void:
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() > 0.01:
		rotation.y = atan2(flat.x, flat.z)


func _on_body_entered(body: Node3D) -> void:
	if is_current and body is Player:
		reached.emit(self)
