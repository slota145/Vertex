class_name PsiDecoy
extends Node3D
## Wabik (perk psioniki `psi_decoy`): migocząca fioletowa iluzja gracza. Wróg w `attract_range`, który ją widzi,
## walczy z nią zamiast z graczem (`Enemy._target_pos()`): strzela, goni, ostrzeliwuje rakietami.
## Strzały wrogów trafiają ją geometrycznie (`segment_hit`), wybuchy przez `damage_near`.
## Znika po czasie albo po utracie zdrowia.

const GROUP: StringName = &"psi_decoy"
const HEIGHT: float = 1.8
const RADIUS: float = 0.45
const COLOR := Color(0.78, 0.5, 1.0)

var health: float = 80.0
var attract_range: float = 35.0

var _time_left: float = 6.0
var _vanished: bool = false
var _material: StandardMaterial3D
var _flash: float = 0.0
var _time: float = 0.0


func setup(duration: float, hp: float, attract: float) -> void:
	_time_left = duration
	health = hp
	attract_range = attract


func _ready() -> void:
	add_to_group(GROUP)
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.albedo_color = Color(COLOR, 0.45)
	var body := CapsuleMesh.new()
	body.radius = 0.34
	body.height = 1.45
	_add_mesh(body, Vector3(0, 0.75, 0))
	var head := SphereMesh.new()
	head.radius = 0.2
	head.height = 0.4
	_add_mesh(head, Vector3(0, 1.62, 0))
	var visor := BoxMesh.new()
	visor.size = Vector3(0.26, 0.06, 0.05)
	_add_mesh(visor, Vector3(0, 1.64, -0.18))
	Fx.sparks(global_position + Vector3.UP, Vector3.UP, COLOR, 30, 6.0, 0.05, 0.4)
	Fx.flash_light(global_position + Vector3.UP, COLOR, 3.0, 6.0, 0.25)


func _physics_process(delta: float) -> void:
	if _vanished:
		return
	_time += delta
	_time_left -= delta
	_flash = maxf(0.0, _flash - delta * 4.0)
	# Iluzja migocze; trafienie rozjaśnia ją na chwilę.
	var flicker: float = 0.35 + 0.1 * sin(_time * 23.0) + 0.06 * sin(_time * 57.0)
	_material.albedo_color = Color(COLOR.lerp(Color.WHITE, _flash), flicker + _flash * 0.4)
	if _time_left <= 0.0:
		vanish()


func is_active() -> bool:
	return not _vanished and is_inside_tree()


func get_time_left() -> float:
	return maxf(0.0, _time_left)


## Punkt, w który celują wrogowie (jak środek gracza).
func get_center() -> Vector3:
	return global_position + Vector3(0, 1.1, 0)


func get_eye() -> Vector3:
	return global_position + Vector3(0, 1.62, 0)


func take_hit(amount: float) -> void:
	if _vanished:
		return
	health -= amount
	_flash = 1.0
	if health <= 0.0:
		vanish()


func vanish() -> void:
	if _vanished:
		return
	_vanished = true
	remove_from_group(GROUP)
	Fx.sparks(global_position + Vector3.UP, Vector3.UP, COLOR, 40, 8.0, 0.05, 0.5)
	Fx.play_sound_3d(Fx.PSI_JUMP, global_position, -4.0, 0.1)
	queue_free()


## Najbliższy aktywny wabik, który wróg widzi ze swojego oka i który go przyciąga (null = brak).
static func find_for(enemy: Enemy, eye: Vector3) -> PsiDecoy:
	var best: PsiDecoy = null
	var best_dist: float = INF
	for node: Node in enemy.get_tree().get_nodes_in_group(GROUP):
		var decoy := node as PsiDecoy
		if decoy == null or not decoy.is_active():
			continue
		var dist: float = eye.distance_to(decoy.get_eye())
		if dist > decoy.attract_range or dist >= best_dist:
			continue
		var query := PhysicsRayQueryParameters3D.create(eye, decoy.get_eye(), 1, [enemy.get_rid()])
		if not enemy.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			continue
		best = decoy
		best_dist = dist
	return best


## Pierwszy wabik na odcinku strzału: {"decoy": PsiDecoy, "point": Vector3} albo pusty słownik.
static func segment_hit(tree: SceneTree, from: Vector3, to: Vector3) -> Dictionary:
	var result: Dictionary = {}
	var best: float = INF
	for node: Node in tree.get_nodes_in_group(GROUP):
		var decoy := node as PsiDecoy
		if decoy == null or not decoy.is_active():
			continue
		var base: Vector3 = decoy.global_position + Vector3(0, RADIUS, 0)
		var top: Vector3 = decoy.global_position + Vector3(0, HEIGHT - RADIUS, 0)
		var points: PackedVector3Array = Geometry3D.get_closest_points_between_segments(from, to, base, top)
		if points[0].distance_to(points[1]) > RADIUS:
			continue
		var dist: float = from.distance_to(points[0])
		if dist < best:
			best = dist
			result = {"decoy": decoy, "point": points[0]}
	return result


## Wybuch rani wabiki w promieniu.
static func damage_near(tree: SceneTree, center: Vector3, radius: float, damage: float) -> void:
	for node: Node in tree.get_nodes_in_group(GROUP):
		var decoy := node as PsiDecoy
		if decoy != null and decoy.is_active() and decoy.get_center().distance_to(center) < radius:
			decoy.take_hit(damage)


func _add_mesh(mesh: PrimitiveMesh, pos: Vector3) -> void:
	mesh.material = _material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
