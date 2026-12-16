extends Node3D
## Szare miasto do testowania ruchu: siatka bloków o losowej wysokości, kładki między
## budynkami, belki nad ulicami i proste dachy. Wszystko generowane z ziarna,
## więc każdy start wygląda tak samo. Materiały mają siatkę 4 m (triplanar),
## żeby było widać prędkość i skalę. Na najbliższych niższych dachach stoją strażnicy.
## Między budynkami patrolują drony. Dach startowy to baza oporu (punkt dostarczania łupu i warsztat).

const WORLD_LAYER: int = 1
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")
const DRONE_SCENE: PackedScene = preload("res://scenes/enemies/drone.tscn")

@export var random_seed: int = 1337
@export var grid_size: int = 7
@export var block_size: float = 26.0
@export var street_width: float = 16.0
@export var min_height: float = 18.0
@export var max_height: float = 90.0
@export var tower_chance: float = 0.15
@export var tower_height: float = 160.0
@export var start_height: float = 30.0
@export var bridge_chance: float = 0.35
@export var beam_chance: float = 0.5
@export var guard_count: int = 8
## Strażnicy stają tylko na dachach niższych niż to (żeby było ich widać ze startu).
@export var guard_max_roof: float = 70.0
@export var drone_count: int = 5
@export var contract_max_roof: float = 100.0
## Drony patrolują pierścień wokół startu (odległość w poziomie).
@export var drone_min_distance: float = 60.0
@export var drone_max_distance: float = 120.0
@export var drone_min_height: float = 35.0
@export var drone_max_height: float = 60.0

var _rng := RandomNumberGenerator.new()
var _grid_texture: Texture2D
var _materials: Array[StandardMaterial3D] = []
var _ground_material: StandardMaterial3D
var _cyan: StandardMaterial3D
var _orange: StandardMaterial3D
## Dane budynków: indeks = i * grid_size + j, wartość = AABB.
var _buildings: Array[AABB] = []

@onready var player: Player = %Player


func _ready() -> void:
	_rng.seed = random_seed
	_create_materials()
	_create_environment()
	_build_ground()
	_build_blocks()
	_build_connections()
	_place_player()
	_spawn_guards()
	_spawn_drones()
	_create_base()


func _create_materials() -> void:
	var image := Image.create(64, 64, false, Image.FORMAT_RGB8)
	image.fill(Color(0.7, 0.7, 0.7))
	for i: int in 64:
		for k: int in 2:
			image.set_pixel(i, k, Color(0.42, 0.42, 0.42))
			image.set_pixel(k, i, Color(0.42, 0.42, 0.42))
	image.generate_mipmaps()
	_grid_texture = ImageTexture.create_from_image(image)

	for color: Color in [Color(0.62, 0.62, 0.64), Color(0.5, 0.51, 0.54), Color(0.72, 0.7, 0.66),
			Color(0.66, 0.56, 0.42)]:
		_materials.append(_grid_material(color))
	_ground_material = _grid_material(Color(0.3, 0.31, 0.33))
	_cyan = _emissive_material(Color(0.2, 0.9, 1.0))
	_orange = _emissive_material(Color(1.0, 0.5, 0.15))


func _grid_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = _grid_texture
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * 0.25
	mat.roughness = 0.9
	return mat


func _emissive_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.0
	return mat


func _create_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.32, 0.42, 0.58)
	sky_mat.sky_horizon_color = Color(0.85, 0.72, 0.58)
	sky_mat.ground_horizon_color = Color(0.6, 0.55, 0.5)
	sky_mat.ground_bottom_color = Color(0.2, 0.2, 0.22)
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.66, 0.6)
	env.fog_density = 0.0045
	env.fog_sky_affect = 0.4
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, -35.0, 0.0)
	sun.light_color = Color(1.0, 0.9, 0.78)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 180.0
	add_child(sun)


func _build_ground() -> void:
	var extent: float = grid_size * (block_size + street_width) + 200.0
	_add_box(Vector3(0, -0.5, 0), Vector3(extent, 1.0, extent), _ground_material)


func _build_blocks() -> void:
	var mid: int = grid_size / 2
	for i: int in grid_size:
		for j: int in grid_size:
			var center: Vector3 = _cell_center(i, j)
			var height: float
			if i == mid and j == mid:
				height = start_height
			elif _rng.randf() < tower_chance:
				height = tower_height * _rng.randf_range(0.8, 1.1)
			else:
				height = _rng.randf_range(min_height, max_height)
			var footprint: float = block_size * _rng.randf_range(0.7, 1.0)
			var box_size := Vector3(footprint, height, block_size * _rng.randf_range(0.7, 1.0))
			var mat: StandardMaterial3D = _materials[_rng.randi() % _materials.size()]
			_add_box(center + Vector3(0, height * 0.5, 0), box_size, mat)
			_buildings.append(AABB(center - Vector3(box_size.x, 0, box_size.z) * 0.5, box_size))
			if not (i == mid and j == mid):
				_decorate_building(center, box_size, mat)


func _decorate_building(center: Vector3, box_size: Vector3, mat: StandardMaterial3D) -> void:
	var top: float = box_size.y
	# Wąska „korona” na wysokich budynkach.
	if box_size.y > 70.0:
		var crown := Vector3(box_size.x * 0.55, _rng.randf_range(8.0, 20.0), box_size.z * 0.55)
		_add_box(center + Vector3(0, top + crown.y * 0.5, 0), crown, mat)
	# Zbiornik na wodę lub skrzynia klimatyzacji na dachu.
	if _rng.randf() < 0.6:
		var prop := Vector3(3.0, 3.5, 3.0)
		var offset := Vector3(_rng.randf_range(-0.3, 0.3) * box_size.x, 0, _rng.randf_range(-0.3, 0.3) * box_size.z)
		_add_box(center + offset + Vector3(0, top + prop.y * 0.5, 0), prop, _materials[1])
	# Antena: cienki, wysoki punkt zaczepienia.
	if _rng.randf() < 0.4:
		var antenna := Vector3(0.4, _rng.randf_range(6.0, 14.0), 0.4)
		var corner := Vector3(box_size.x * 0.4, 0, -box_size.z * 0.4)
		_add_box(center + corner + Vector3(0, top + antenna.y * 0.5, 0), antenna, _materials[1])
	# Świecący pas na fasadzie (cyjan = korporacja, pomarańcz = opór).
	if _rng.randf() < 0.35:
		var band_y: float = _rng.randf_range(0.3, 0.9) * top
		var band := Vector3(box_size.x + 0.2, 0.5, box_size.z + 0.2)
		var band_mat: StandardMaterial3D = _cyan if _rng.randf() < 0.7 else _orange
		_add_visual_box(center + Vector3(0, band_y, 0), band, band_mat)


func _build_connections() -> void:
	for i: int in grid_size:
		for j: int in grid_size:
			if i + 1 < grid_size:
				_maybe_connect(i, j, i + 1, j, Vector3.AXIS_X)
			if j + 1 < grid_size:
				_maybe_connect(i, j, i, j + 1, Vector3.AXIS_Z)


func _maybe_connect(ai: int, aj: int, bi: int, bj: int, axis: int) -> void:
	var a: AABB = _buildings[ai * grid_size + aj]
	var b: AABB = _buildings[bi * grid_size + bj]
	var max_y: float = minf(a.size.y, b.size.y)
	var start: float = a.end[axis]
	var finish: float = b.position[axis]
	var length: float = finish - start
	var mid_point: Vector3 = (a.get_center() + b.get_center()) * 0.5
	mid_point[axis] = (start + finish) * 0.5

	if max_y > 14.0 and _rng.randf() < bridge_chance:
		var y: float = _rng.randf_range(8.0, max_y - 4.0)
		var bridge := Vector3(4.0, 2.0, 4.0)
		bridge[axis] = length + 1.0
		var pos := Vector3(mid_point.x, y, mid_point.z)
		_add_box(pos, bridge, _materials[1])
		# Barierki: dodatkowe krawędzie do zaczepiania.
		var rail := Vector3(0.2, 1.0, 0.2)
		rail[axis] = length + 1.0
		var side_axis: int = Vector3.AXIS_Z if axis == Vector3.AXIS_X else Vector3.AXIS_X
		var rail_a: Vector3 = pos
		var rail_b: Vector3 = pos
		rail_a[side_axis] += 1.9
		rail_b[side_axis] -= 1.9
		rail_a.y += 1.5
		rail_b.y += 1.5
		_add_box(rail_a, rail, _materials[1])
		_add_box(rail_b, rail, _materials[1])

	if max_y > 20.0 and _rng.randf() < beam_chance:
		var beam_y: float = _rng.randf_range(15.0, max_y - 2.0)
		var beam := Vector3(0.6, 0.6, 0.6)
		beam[axis] = length + 1.0
		var beam_pos := Vector3(mid_point.x + _rng.randf_range(-6.0, 6.0) * (1 - int(axis == Vector3.AXIS_X)),
				beam_y, mid_point.z + _rng.randf_range(-6.0, 6.0) * int(axis == Vector3.AXIS_X))
		_add_box(beam_pos, beam, _materials[2])


func _place_player() -> void:
	var mid: int = grid_size / 2
	var spawn := Transform3D(Basis.IDENTITY, _cell_center(mid, mid) + Vector3(0, start_height + 0.1, 0))
	player.global_transform = spawn
	player.set_spawn(spawn)


func _create_base() -> void:
	var mid: int = grid_size / 2
	var base := ExtractionPoint.new()
	base.position = _cell_center(mid, mid) + Vector3(0, start_height, 0)
	add_child(base)
	# Handlarz z lewej strony płyty, lada zwrócona do środka bazy.
	var merchant := Merchant.new()
	merchant.name = "Merchant"
	merchant.position = base.position + Vector3(-3.3, 0, 0)
	add_child(merchant)
	var dropper := LootDropper.new()
	dropper.name = "LootDropper"
	add_child(dropper)
	# Zlecenia: cele tylko na dachach niższych niż `contract_max_roof` (bez wież).
	var roofs: Array[AABB] = []
	for index: int in _buildings.size():
		if index != mid * grid_size + mid and _buildings[index].size.y <= contract_max_roof:
			roofs.append(_buildings[index])
	var contracts := ContractManager.new()
	contracts.name = "Contracts"
	add_child(contracts)
	contracts.setup(roofs, base.position)


func _spawn_guards() -> void:
	var mid: int = grid_size / 2
	var start: Vector3 = _cell_center(mid, mid)
	var candidates: Array[int] = []
	for index: int in _buildings.size():
		if index == mid * grid_size + mid or _buildings[index].size.y > guard_max_roof:
			continue
		candidates.append(index)
	candidates.sort_custom(func(a: int, b: int) -> bool:
		return _buildings[a].get_center().distance_squared_to(start) \
				< _buildings[b].get_center().distance_squared_to(start))
	for k: int in mini(guard_count, candidates.size()):
		var roof: AABB = _buildings[candidates[k]]
		var center: Vector3 = roof.get_center()
		var top: float = roof.end.y
		# Krawędź dachu od strony startu, poza zasięgiem rekwizytów na środku.
		var to_start := Vector3(start.x - center.x, 0.0, start.z - center.z)
		var offset := Vector3.ZERO
		if absf(to_start.x) > absf(to_start.z):
			offset.x = signf(to_start.x) * roof.size.x * 0.42
		else:
			offset.z = signf(to_start.z) * roof.size.z * 0.42
		var guard := GUARD_SCENE.instantiate() as GuardEnemy
		guard.position = Vector3(center.x + offset.x, top + 0.05, center.z + offset.z)
		var look: Vector3 = start - guard.position
		guard.rotation.y = atan2(-look.x, -look.z)
		var margin := Vector3(1.5, 0.0, 1.5)
		guard.patrol_bounds = AABB(Vector3(roof.position.x, top, roof.position.z) + margin,
				Vector3(roof.size.x, 4.0, roof.size.z) - margin * 2.0)
		add_child(guard)


func _spawn_drones() -> void:
	# Osobne ziarno, żeby drony nie zmieniały układu miasta.
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed + 101
	var mid: int = grid_size / 2
	var start: Vector3 = _cell_center(mid, mid)
	for k: int in drone_count:
		var angle: float = TAU * (float(k) + rng.randf_range(-0.3, 0.3)) / float(drone_count)
		var dist: float = rng.randf_range(drone_min_distance, drone_max_distance)
		var pos: Vector3 = start + Vector3(sin(angle), 0.0, cos(angle)) * dist
		pos.y = rng.randf_range(drone_min_height, drone_max_height)
		# Nad budynkiem dron wisi ponad dachem, a nie w jego środku.
		for building: AABB in _buildings:
			var inside: bool = pos.x > building.position.x - 3.0 and pos.x < building.end.x + 3.0 \
					and pos.z > building.position.z - 3.0 and pos.z < building.end.z + 3.0
			if inside and pos.y < building.end.y + 6.0:
				pos.y = building.end.y + 8.0
		var drone := DRONE_SCENE.instantiate() as DroneEnemy
		drone.position = pos
		drone.rotation.y = atan2(-(start.x - pos.x), -(start.z - pos.z))
		add_child(drone)


func _cell_center(i: int, j: int) -> Vector3:
	var step: float = block_size + street_width
	var offset: float = (grid_size - 1) * 0.5
	return Vector3((i - offset) * step, 0.0, (j - offset) * step)


func _add_box(pos: Vector3, box_size: Vector3, mat: StandardMaterial3D) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	body.position = pos
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = box_size
	shape.shape = box_shape
	body.add_child(shape)
	body.add_child(_make_mesh(box_size, mat))
	add_child(body)


func _add_visual_box(pos: Vector3, box_size: Vector3, mat: StandardMaterial3D) -> void:
	var mesh: MeshInstance3D = _make_mesh(box_size, mat)
	mesh.position = pos
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)


func _make_mesh(box_size: Vector3, mat: StandardMaterial3D) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = box_size
	box.material = mat
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	return mesh
