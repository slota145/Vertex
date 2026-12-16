class_name LootCache
extends Node3D
## Łup zgubiony przy śmierci: skrzynka ze słupem światła w ostatnim miejscu, gdzie gracz stał.
## Podejście do niej oddaje wszystko do niesionych rzeczy (trzeba jeszcze dowieźć do bazy).
## Jedna szansa: kolejna śmierć kasuje starą skrzynkę (nową tworzy `LootDropper`). Nie trafia do zapisu.

const GROUP: StringName = &"loot_cache"
const COLOR_CACHE := Color(1.0, 0.32, 0.22)
## Odległość od stóp gracza, z której zbiera się skrzynkę.
const PICKUP_RADIUS: float = 1.8
## Gracz musi najpierw odejść tak daleko (np. po odrodzeniu w tym samym miejscu).
const LEAVE_RADIUS: float = 4.0

var mods: Array[ModItem] = []
var scrap: int = 0
var credits: int = 0
var keycards: int = 0

var _player_left: bool = false
var _box: Node3D
var _spin: float = 0.0


func _ready() -> void:
	add_to_group(GROUP)
	_build_visual()


func _physics_process(delta: float) -> void:
	_spin += delta * 1.5
	_box.rotation.y = _spin
	_box.position.y = 0.45 + sin(_spin * 2.0) * 0.08
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null or not player.health.is_alive():
		return
	var distance: float = player.global_position.distance_to(global_position)
	if distance > LEAVE_RADIUS:
		_player_left = true
	elif _player_left and distance < PICKUP_RADIUS:
		_collect()


func get_summary() -> String:
	var parts := PackedStringArray()
	if not mods.is_empty():
		parts.append("%d mod." % mods.size())
	if scrap > 0:
		parts.append("%d złomu" % scrap)
	if credits > 0:
		parts.append("%d kr" % credits)
	if keycards > 0:
		parts.append("%d przep." % keycards)
	return ", ".join(parts)


## Zbieracz ruchu oporu zabiera skrzynkę (łup trafi do schowka po czasie, z działką zbieracza).
func send_collector() -> bool:
	if not Inventory.dispatch_collector(mods, scrap, credits, keycards):
		return false
	remove_from_group(GROUP)
	queue_free()
	return true


## Skrzynka w scenie (najwyżej jedna).
static func find(tree: SceneTree) -> LootCache:
	return tree.get_first_node_in_group(GROUP) as LootCache


func _collect() -> void:
	Inventory.recover(mods, scrap, credits, keycards)
	Fx.play_sound(Fx.LOOT_PICKUP, -2.0, 0.0)
	Fx.sparks(global_position + Vector3.UP * 0.5, Vector3.UP, COLOR_CACHE, 30, 6.0, 0.05, 0.5)
	queue_free()


func _build_visual() -> void:
	_box = Node3D.new()
	add_child(_box)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.19, 0.2)
	mat.metallic = 0.5
	var crate := MeshInstance3D.new()
	var crate_mesh := BoxMesh.new()
	crate_mesh.size = Vector3(0.6, 0.4, 0.4)
	crate_mesh.material = mat
	crate.mesh = crate_mesh
	_box.add_child(crate)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = COLOR_CACHE
	glow.emission_enabled = true
	glow.emission = COLOR_CACHE
	glow.emission_energy_multiplier = 3.0
	var stripe := MeshInstance3D.new()
	var stripe_mesh := BoxMesh.new()
	stripe_mesh.size = Vector3(0.62, 0.08, 0.42)
	stripe_mesh.material = glow
	stripe.mesh = stripe_mesh
	_box.add_child(stripe)

	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.albedo_color = Color(COLOR_CACHE, 0.35)
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.12
	beam_mesh.bottom_radius = 0.2
	beam_mesh.height = 40.0
	beam_mesh.material = beam_mat
	var beam := MeshInstance3D.new()
	beam.mesh = beam_mesh
	beam.position.y = 20.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
