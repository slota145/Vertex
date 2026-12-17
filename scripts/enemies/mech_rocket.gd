class_name MechRocket
extends Node3D
## Rakieta ciężkiego mecha: leci łukiem (krzywa Béziera) do wyznaczonego punktu, wybucha przy pierwszej
## przeszkodzie albo u celu. Obrażenia obszarowe maleją z odległością od środka wybuchu.
## Znacznik celu (`marker`) na ziemi ostrzega gracza; rakieta usuwa go po wybuchu.

const COLOR_ROCKET := Color(1.0, 0.45, 0.2)
## Model z `tools/blender/build_mech.py` (przód = -Z, zgodnie z `look_at`).
const MODEL_PATH: String = "res://assets/models/enemies/mech_rocket.glb"

var damage: float = 30.0
var radius: float = 3.5
var speed: float = 24.0
## Wysokość łuku nad prostą start–cel.
var arc_height: float = 6.0
## Ciało, które rakieta ignoruje (mech, który ją wystrzelił).
var owner_rid: RID
var marker: Node3D

var _start: Vector3
var _target: Vector3
var _control: Vector3
var _duration: float = 1.0
var _time: float = 0.0
var _exploded: bool = false


## Ustawia tor lotu. Wołać po dodaniu do drzewa.
func launch(from: Vector3, target: Vector3) -> void:
	_start = from
	_target = target
	_control = (from + target) * 0.5 + Vector3.UP * arc_height
	_duration = maxf(0.4, from.distance_to(target) / speed)
	global_position = from
	_build_visual()


func _physics_process(delta: float) -> void:
	if _exploded:
		return
	_time += delta
	var t: float = minf(1.0, _time / _duration)
	var next: Vector3 = _point(t)
	var query := PhysicsRayQueryParameters3D.create(global_position, next, 1 | 2, [owner_rid])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		_explode(hit["position"] as Vector3)
		return
	if next.distance_squared_to(global_position) > 0.0001:
		look_at(next, Vector3.UP if absf((next - global_position).normalized().y) < 0.99 else Vector3.RIGHT)
	global_position = next
	if t >= 1.0:
		_explode(next)


func _point(t: float) -> Vector3:
	var a: Vector3 = _start.lerp(_control, t)
	var b: Vector3 = _control.lerp(_target, t)
	return a.lerp(b, t)


func _explode(at: Vector3) -> void:
	_exploded = true
	Fx.sparks(at, Vector3.UP, COLOR_ROCKET, 40, 10.0, 0.07, 0.6)
	Fx.flash_light(at, COLOR_ROCKET, 6.0, radius * 3.0, 0.2)
	Fx.play_sound_3d(Fx.KILL_BOOM, at, -2.0, 0.12, 120.0)
	var player := get_tree().get_first_node_in_group("player") as Player
	if player != null and player.health.is_alive():
		var center: Vector3 = player.global_position + Vector3(0, 0.9, 0)
		var dist: float = center.distance_to(at)
		if dist < radius:
			var falloff: float = lerpf(1.0, 0.35, dist / radius)
			player.take_damage(damage * falloff, at)
			var push: Vector3 = (center - at).normalized()
			player.velocity += push * 7.0 * falloff + Vector3.UP * 3.0 * falloff
	PsiDecoy.damage_near(get_tree(), at, radius, damage)
	if is_instance_valid(marker):
		marker.queue_free()
	queue_free()


func _build_visual() -> void:
	var scene: PackedScene = load(MODEL_PATH) as PackedScene
	if scene != null:
		add_child(scene.instantiate())
	else:
		var body_mat := StandardMaterial3D.new()
		body_mat.albedo_color = Color(0.2, 0.2, 0.22)
		var body := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.14, 0.14, 0.6)
		mesh.material = body_mat
		body.mesh = mesh
		add_child(body)
	# Płomień silnika za dyszą.
	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow_mat.albedo_color = Color(COLOR_ROCKET, 0.9)
	var glow := MeshInstance3D.new()
	var glow_mesh := CylinderMesh.new()
	glow_mesh.top_radius = 0.05
	glow_mesh.bottom_radius = 0.0
	glow_mesh.height = 0.4
	glow_mesh.radial_segments = 6
	glow_mesh.rings = 1
	glow_mesh.material = glow_mat
	glow.mesh = glow_mesh
	glow.rotation.x = -PI * 0.5
	glow.position.z = 0.45
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glow)
