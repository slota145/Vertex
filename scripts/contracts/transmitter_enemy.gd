class_name TransmitterEnemy
extends Enemy
## Nadajnik korporacji (cel zlecenia „Sabotaż”): nieruchoma maszyna z części.
## Antena i talerz to słabe punkty (krytyk), podstawa trzyma resztę. Nie strzela.

var _blink_time: float = 0.0
var _dish: Node3D


func _ready() -> void:
	is_armed = false
	knockback_resist = 1.0
	respawn_time = 0.0
	super._ready()


func _physics_process(delta: float) -> void:
	if _dead:
		return
	_blink_time += delta
	_set_eye_glow(0.5 + 0.5 * sin(_blink_time * 5.0))
	if _dish != null and is_instance_valid(_dish):
		_dish.rotation.y += delta * 0.8


func get_aim_point() -> Vector3:
	return global_position + Vector3(0, 2.2, 0)


func _create_collision() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.6, 4.4, 1.6)
	shape.shape = box
	shape.position.y = 2.2
	add_child(shape)


func _can_fire() -> bool:
	return false


## Nadajnik nigdy nie strzela, więc Egzekucja działa tylko na ledwo żywy.
func can_be_executed(threshold: float) -> bool:
	return is_alive() and get_health_ratio() <= threshold


func _part_kills(_part: EnemyPart) -> bool:
	return false


func _build_body() -> void:
	var dark: StandardMaterial3D = _material(COLOR_DARK)
	var base: EnemyPart = _add_part(&"base", Vector3(0, 0.6, 0), Vector3(1.6, 1.2, 1.6), 1.0, false, -1.0)
	_add_mesh(base, Vector3(1.5, 1.1, 1.5), Vector3.ZERO, base.flash_material)
	_add_mesh(base, Vector3(1.2, 0.06, 0.06), Vector3(0, 0.2, -0.76), _eye_material)
	_add_mesh(base, Vector3(1.2, 0.06, 0.06), Vector3(0, 0.2, 0.76), _eye_material)

	var mast: EnemyPart = _add_part(&"mast", Vector3(0, 2.2, 0), Vector3(0.4, 2.0, 0.4), 1.3, true, 120.0)
	_add_mesh(mast, Vector3(0.22, 2.0, 0.22), Vector3.ZERO, mast.flash_material)
	_add_mesh(mast, Vector3(0.5, 0.08, 0.5), Vector3(0, 0.5, 0), dark)
	_add_mesh(mast, Vector3(0.5, 0.08, 0.5), Vector3(0, -0.3, 0), dark)

	var dish: EnemyPart = _add_part(&"dish", Vector3(0, 3.5, 0), Vector3(1.4, 0.8, 1.4), 1.6, true, 90.0)
	_dish = Node3D.new()
	dish.visual.add_child(_dish)
	var plate := MeshInstance3D.new()
	var plate_mesh := CylinderMesh.new()
	plate_mesh.top_radius = 0.7
	plate_mesh.bottom_radius = 0.25
	plate_mesh.height = 0.3
	plate.mesh = plate_mesh
	plate.material_override = dish.flash_material
	plate.rotation.x = 1.1
	_dish.add_child(plate)
	var tip := MeshInstance3D.new()
	var tip_mesh := SphereMesh.new()
	tip_mesh.radius = 0.12
	tip_mesh.height = 0.24
	tip.mesh = tip_mesh
	tip.material_override = _eye_material
	tip.position = Vector3(0, 0.5, -0.3)
	_dish.add_child(tip)
