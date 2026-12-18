class_name LootPickup
extends RigidBody3D
## Leżący łup: moduł (świecąca kostka w kolorze rzadkości + słup światła), złom, paczka amunicji (karabin, śrut, SR-9)
## albo przepustka korporacyjna (różowa karta ze słupem światła).
## Po chwili od upadku przyciąga się do gracza w pobliżu i trafia do niesionych rzeczy.

const SCRAP_COLOR := Color(0.6, 0.62, 0.65)
const AMMO_COLOR := Color(0.95, 0.75, 0.25)
const KEYCARD_COLOR := Color(1.0, 0.35, 0.8)
const SHELL_COLOR := Color(0.9, 0.22, 0.15)
const SNIPER_COLOR := Color(0.35, 0.75, 1.0)

## Moduł albo null, jeśli to złom.
var mod: ModItem
var scrap: int = 0
## Naboje do zapasu (paczka amunicji), 0 = to nie amunicja.
var ammo: int = 0
## Przepustki korporacyjne (otwierają kryjówki), 0 = to nie przepustka.
var keycards: int = 0
## Naboje do strzelby (czerwona skrzyneczka), 0 = to nie naboje.
var shells: int = 0
## Naboje do SR-9 (ciemna skrzyneczka z niebieskim paskiem), 0 = to nie naboje.
var sniper_rounds: int = 0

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
	if not _magnet and distance <= _magnet_radius() and _wanted():
		_magnet = true
		freeze = true
	if _magnet:
		_magnet_speed = minf(40.0, _magnet_speed + 60.0 * delta)
		global_position = global_position.move_toward(target, _magnet_speed * delta)
		if global_position.distance_to(target) < 0.5:
			_collect()


## Pełny zapas amunicji = paczka leży i czeka.
func _wanted() -> bool:
	if sniper_rounds > 0:
		return Inventory.sniper_ammo < Inventory.get_sniper_cap()
	if shells > 0:
		return Inventory.shells < Inventory.get_shell_cap()
	return ammo <= 0 or Inventory.ammo < Inventory.get_ammo_cap()


func _magnet_radius() -> float:
	return 6.0 if mod == null and keycards <= 0 else 4.5


func _collect() -> void:
	if sniper_rounds > 0:
		Inventory.sniper_ammo_picked_up.emit(Inventory.add_sniper_ammo(sniper_rounds))
		Fx.play_sound(Fx.AMMO_PICKUP, -6.0, 0.1)
	elif shells > 0:
		var shells_added: int = Inventory.add_shells(shells)
		Inventory.shells_picked_up.emit(shells_added)
		Fx.play_sound(Fx.AMMO_PICKUP, -6.0, 0.1)
	elif ammo > 0:
		var added: int = Inventory.add_ammo(ammo)
		Inventory.ammo_picked_up.emit(added)
		Fx.play_sound(Fx.AMMO_PICKUP, -6.0, 0.1)
	elif keycards > 0:
		Inventory.add_keycards(keycards)
		Fx.play_sound(Fx.LOOT_PICKUP, -4.0, 0.03)
	elif mod != null:
		Inventory.add_mod(mod)
		Fx.play_sound(Fx.LOOT_PICKUP, -4.0, 0.03)
	else:
		Inventory.add_scrap(scrap)
		Fx.play_sound(Fx.SCRAP_PICKUP, -10.0, 0.15)
	queue_free()


func _build_visual() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	if ammo > 0 or shells > 0 or sniper_rounds > 0:
		_build_ammo_visual()
		return
	var shiny: bool = mod != null or keycards > 0
	var color: Color = mod.rarity.color if mod != null else (KEYCARD_COLOR if keycards > 0 else SCRAP_COLOR)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.5 if shiny else 0.4
	mat.metallic = 0.6
	var mesh := BoxMesh.new()
	if keycards > 0:
		mesh.size = Vector3(0.3, 0.03, 0.2)
	else:
		mesh.size = Vector3(0.26, 0.26, 0.26) if mod != null else Vector3(0.14, 0.08, 0.18)
	mesh.material = mat
	var cube := MeshInstance3D.new()
	cube.mesh = mesh
	_visual.add_child(cube)
	if not shiny:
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


## Skrzyneczka amunicji: oliwkowe pudełko z żółtym paskiem i trzema nabojami na wierzchu
## (naboje do strzelby: ciemne pudełko z czerwonym paskiem i grubszymi łuskami; do SR-9: niebieski pasek).
func _build_ammo_visual() -> void:
	var accent: Color = SNIPER_COLOR if sniper_rounds > 0 else (SHELL_COLOR if shells > 0 else AMMO_COLOR)
	var box_mat := StandardMaterial3D.new()
	box_mat.albedo_color = Color(0.2, 0.18, 0.18) if shells > 0 or sniper_rounds > 0 else Color(0.28, 0.33, 0.2)
	box_mat.roughness = 0.7
	var box := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(0.26, 0.14, 0.16)
	box_mesh.material = box_mat
	box.mesh = box_mesh
	_visual.add_child(box)
	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = accent
	stripe_mat.emission_enabled = true
	stripe_mat.emission = accent
	stripe_mat.emission_energy_multiplier = 1.5
	var stripe := MeshInstance3D.new()
	var stripe_mesh := BoxMesh.new()
	stripe_mesh.size = Vector3(0.27, 0.035, 0.165)
	stripe_mesh.material = stripe_mat
	stripe.mesh = stripe_mesh
	_visual.add_child(stripe)
	var round_mesh := CylinderMesh.new()
	round_mesh.top_radius = 0.022 if shells > 0 else 0.008
	round_mesh.bottom_radius = 0.022 if shells > 0 else 0.016
	round_mesh.height = 0.08
	round_mesh.radial_segments = 6
	round_mesh.rings = 1
	round_mesh.material = stripe_mat
	for i: int in 3:
		var bullet := MeshInstance3D.new()
		bullet.mesh = round_mesh
		bullet.position = Vector3(-0.06 + 0.06 * i, 0.11, 0.0)
		_visual.add_child(bullet)
	var light := OmniLight3D.new()
	light.light_color = accent
	light.light_energy = 0.6
	light.omni_range = 1.5
	add_child(light)
