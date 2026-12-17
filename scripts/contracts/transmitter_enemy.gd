class_name TransmitterEnemy
extends Enemy
## Nadajnik korporacji (cel zlecenia „Sabotaż”): nieruchoma maszyna z części.
## Antena i talerz to słabe punkty (krytyk), podstawa trzyma resztę. Nie strzela.
## Model z `tools/blender/build_transmitter.py` (koncepty E11/E11b): talerz obraca się i nadaje (pionowa
## wiązka z anteny); po złamaniu masztu talerz opada na kikut, a z miejsc zniszczenia sypią się iskry.

const MODEL_PATH: String = "res://assets/models/enemies/transmitter.glb"
const COLOR_GRAPHITE := Color(0.2, 0.21, 0.23)
## Obrót talerza (rad/s) i wiązka nadawania nad anteną (m).
const DISH_SPIN: float = 0.8
const BEAM_HEIGHT: float = 36.0
## O tyle talerz opada po złamaniu masztu (od szczytu masztu do kikuta) i tyle trwa upadek.
const MAST_FALL: float = 1.3
const FALL_TIME: float = 0.45
## Punkty iskier w układzie nadajnika: złamanie masztu i szczyt masztu bez talerza.
const MAST_BREAK := Vector3(0.0, 1.78, 0.0)
const MAST_TOP := Vector3(0.0, 3.18, 0.0)

var _blink_time: float = 0.0
var _dish: Node3D
var _tip: Node3D
var _beam: MeshInstance3D
var _beam_material: StandardMaterial3D
var _dish_rest: Vector3 = Vector3.ZERO
var _fall: float = 0.0
var _spark_timer: float = 0.0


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
	var dish: EnemyPart = get_part(&"dish")
	var mast: EnemyPart = get_part(&"mast")
	var dish_ok: bool = dish != null and not dish.destroyed
	var mast_ok: bool = mast != null and not mast.destroyed
	if dish_ok and is_instance_valid(_dish):
		_dish.rotation.y += delta * DISH_SPIN * (1.0 if mast_ok else 0.15)
	if dish_ok and not mast_ok and _fall < 1.0:
		_fall = minf(1.0, _fall + delta / FALL_TIME)
		var k: float = _fall * _fall
		dish.position = _dish_rest + Vector3(0.0, -MAST_FALL * k, 0.0)
		dish.rotation = Vector3(0.25 * k, 0.0, 0.4 * k)
		if _fall >= 1.0:
			Fx.sparks(dish.global_position, Vector3.UP, COLOR_FIRE, 20, 5.0, 0.05, 0.4)
			Fx.play_sound_3d(Fx.PART_BREAK, dish.global_position, -4.0, 0.1)
	_update_beam(dish_ok and mast_ok)
	_update_sparks(delta, dish_ok, mast_ok)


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


func _on_part_broken(part: EnemyPart) -> void:
	if part.part_name == &"mast" or part.part_name == &"dish":
		_spark_timer = 0.0


func _on_died() -> void:
	if _beam != null:
		_beam.visible = false


## Wiązka nadawania: pionowo nad anteną, pulsuje; gaśnie bez talerza albo masztu.
func _update_beam(on: bool) -> void:
	if _beam == null:
		return
	_beam.visible = on and is_instance_valid(_tip)
	if not _beam.visible:
		return
	_beam.global_position = _tip.global_position + Vector3.UP * BEAM_HEIGHT * 0.5
	_beam.global_rotation = Vector3.ZERO
	var pulse: float = 0.5 + 0.5 * sin(_blink_time * 5.0)
	_beam_material.albedo_color = Color(_eye_color, 0.1 + 0.12 * pulse)
	var width: float = 1.0 + 0.25 * pulse
	_beam.scale = Vector3(width, 1.0, width)


## Iskry z kikuta masztu albo ze szczytu masztu bez talerza.
func _update_sparks(delta: float, dish_ok: bool, mast_ok: bool) -> void:
	if dish_ok and mast_ok:
		return
	_spark_timer -= delta
	if _spark_timer > 0.0:
		return
	_spark_timer = randf_range(0.4, 1.1)
	var point: Vector3 = MAST_BREAK if not mast_ok else MAST_TOP
	Fx.sparks(to_global(point), Vector3.UP, COLOR_CYAN, 8, 3.5, 0.03, 0.3)


func _build_body() -> void:
	var model: Node3D = _load_model(MODEL_PATH)
	var dark: StandardMaterial3D = _material(COLOR_GRAPHITE)
	var base: EnemyPart = _add_part(&"base", Vector3(0, 0.6, 0), Vector3(1.6, 1.2, 1.6), 1.0, false, -1.0)
	_attach_model_node(model, "base", base, dark)
	var mast: EnemyPart = _add_part(&"mast", Vector3(0, 2.2, 0), Vector3(0.4, 2.0, 0.4), 1.3, true, 120.0)
	_attach_model_node(model, "mast", mast, dark)
	var dish: EnemyPart = _add_part(&"dish", Vector3(0, 3.5, 0), Vector3(1.4, 0.8, 1.4), 1.6, true, 90.0)
	_dish = _attach_model_node(model, "dish", dish, dark)
	_tip = _dish.find_child("tip", true, false) as Node3D if _dish != null else null
	_dish_rest = dish.position
	_fall = 0.0
	if model != null:
		model.free()
	_beam_material = StandardMaterial3D.new()
	_beam_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_beam_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam_material.albedo_color = Color(_eye_color, 0.25)
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.22
	mesh.bottom_radius = 0.08
	mesh.height = BEAM_HEIGHT
	mesh.radial_segments = 12
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	_beam = MeshInstance3D.new()
	_beam.mesh = mesh
	_beam.material_override = _beam_material
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rig.add_child(_beam)
