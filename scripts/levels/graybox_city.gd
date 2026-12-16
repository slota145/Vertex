extends Node3D
## Szare miasto do testowania ruchu: siatka bloków o losowej wysokości. Wokół bazy pierścień dachów
## „średniego poziomu” (koncept A3) o zbliżonych wysokościach, połączonych kładkami kratownicowymi
## na poziomie dachów (pochylnie przy różnicy wysokości). Dachy mają attyki, rekwizyty-zasłony
## (`RooftopKit`), wystające belki i kable; dalej wyższe budynki, wieże, dźwigi, kładki i belki nad ulicami.
## Wszystko generowane z ziarna, więc każdy start wygląda tak samo. Geometria scalana przez `CityMeshBuilder`.
## Materiały mają siatkę 4 m (triplanar), żeby było widać prędkość i skalę. Na najbliższych niższych
## dachach stoją strażnicy, między budynkami patrolują drony. Dach startowy to baza oporu.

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
@export_group("Mid level")
## Pierścienie wokół bazy (w komórkach) z dachami na zbliżonych wysokościach.
@export var mid_rings: int = 2
## Możliwe przesunięcia wysokości dachów pierścieni względem `start_height` (m).
@export var mid_tiers: PackedFloat32Array = PackedFloat32Array([-6.0, 0.0, 0.0, 6.0, 12.0])
## Największa różnica wysokości dachów połączonych kładką (dalej = pochylnia za stroma).
@export var walkway_max_rise: float = 12.0
@export var walkway_max_roof: float = 80.0
@export var walkway_chance_mid: float = 0.8
@export var walkway_chance_outer: float = 0.3
@export var prop_chance: float = 0.45
@export var cantilever_chance: float = 0.3
@export var crane_count: int = 2
@export_group("Enemies")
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
## Kładki na poziomie dachów: {"from": indeks, "to": indeks, "start": Vector3, "end": Vector3}.
var walkways: Array[Dictionary] = []
var _builder := CityMeshBuilder.new()
var _kit: RooftopKit
## Przerwy w attykach: indeks budynku -> Array[Vector3] (krawędź, środek, szerokość).
var _gaps: Dictionary = {}

@onready var player: Player = %Player


func _ready() -> void:
	_rng.seed = random_seed
	_create_materials()
	_create_environment()
	# Osobne ziarno dla rekwizytów, żeby nie przesuwały układu budynków.
	var kit_rng := RandomNumberGenerator.new()
	kit_rng.seed = random_seed + 202
	_kit = RooftopKit.new(_builder, kit_rng, _materials[0], _materials[1], _orange)
	_build_ground()
	_build_blocks()
	_build_walkways()
	_build_connections()
	_build_roofs()
	_builder.build(self)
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
			var ring: int = maxi(absi(i - mid), absi(j - mid))
			if i == mid and j == mid:
				height = start_height
			elif ring <= mid_rings:
				# Średni poziom wokół bazy: dachy blisko siebie wysokością, do chodzenia po kładkach.
				height = start_height + mid_tiers[_rng.randi() % mid_tiers.size()]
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


## Kładki na poziomie dachów między sąsiadami o zbliżonej wysokości.
func _build_walkways() -> void:
	var mid: int = grid_size / 2
	for i: int in grid_size:
		for j: int in grid_size:
			for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var bi: int = i + step.x
				var bj: int = j + step.y
				if bi >= grid_size or bj >= grid_size:
					continue
				var ring: int = maxi(maxi(absi(i - mid), absi(j - mid)), maxi(absi(bi - mid), absi(bj - mid)))
				var touches_base: bool = (i == mid and j == mid) or (bi == mid and bj == mid)
				var chance: float = walkway_chance_mid if ring <= mid_rings else walkway_chance_outer
				if touches_base:
					chance = 1.0
				if _kit.rng.randf() < chance:
					_try_walkway(i * grid_size + j, bi * grid_size + bj, step.x == 1)


func _try_walkway(a_index: int, b_index: int, along_x: bool) -> void:
	var a: AABB = _buildings[a_index]
	var b: AABB = _buildings[b_index]
	if absf(a.end.y - b.end.y) > walkway_max_rise or maxf(a.end.y, b.end.y) > walkway_max_roof:
		return
	# Kładka w środkowej części wspólnego odcinka ścian (narożniki zostają dla rekwizytów).
	var lo: float = maxf(a.position.z, b.position.z) if along_x else maxf(a.position.x, b.position.x)
	var hi: float = minf(a.end.z, b.end.z) if along_x else minf(a.end.x, b.end.x)
	if hi - lo < RooftopKit.WALKWAY_WIDTH * 3.0:
		return
	var c: float = (lo + hi) * 0.5 + _kit.rng.randf_range(-0.2, 0.2) * (hi - lo)
	var start: Vector3
	var end: Vector3
	if along_x:
		start = Vector3(a.end.x, a.end.y, c)
		end = Vector3(b.position.x, b.end.y, c)
	else:
		start = Vector3(c, a.end.y, a.end.z)
		end = Vector3(c, b.end.y, b.position.z)
	_kit.walkway(start, end)
	# Pod kładką zwisa kabel (wygląd z konceptu A3).
	if _kit.rng.randf() < 0.6:
		var drop := Vector3.DOWN * _kit.rng.randf_range(2.0, 5.0)
		var shift: Vector3 = (Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)) * _kit.rng.randf_range(-6.0, 6.0)
		_kit.sagging_cable(start + drop + shift, end + drop + shift, _kit.rng.randf_range(1.5, 4.0))
	var gap_width: float = RooftopKit.WALKWAY_WIDTH + 0.6
	_add_gap(a_index, RooftopKit.Edge.MAX_X if along_x else RooftopKit.Edge.MAX_Z, c, gap_width)
	_add_gap(b_index, RooftopKit.Edge.MIN_X if along_x else RooftopKit.Edge.MIN_Z, c, gap_width)
	walkways.append({"from": a_index, "to": b_index, "start": start, "end": end})


func _add_gap(index: int, edge: int, center: float, width: float) -> void:
	if not _gaps.has(index):
		_gaps[index] = []
	(_gaps[index] as Array).append(Vector3(edge, center, width))


## Attyki, rekwizyty, wystające belki i dźwigi.
func _build_roofs() -> void:
	var mid: int = grid_size / 2
	var base_index: int = mid * grid_size + mid
	var cranes_left: int = crane_count
	for index: int in _buildings.size():
		var roof: AABB = _buildings[index]
		var gaps: Array = _gaps.get(index, []) as Array
		_kit.parapet(roof, gaps)
		if index == base_index:
			continue
		var free: Array[Vector2] = _kit.roof_props(roof, prop_chance)
		var i: int = index / grid_size
		var j: int = index % grid_size
		var ring: int = maxi(absi(i - mid), absi(j - mid))
		# Dźwig na wolnym narożniku średnio wysokiego budynku w zewnętrznym pierścieniu.
		if cranes_left > 0 and ring == mid_rings + 1 and not free.is_empty() and roof.end.y > 35.0 \
				and roof.end.y < 80.0 and _kit.rng.randf() < 0.35:
			var corner: Vector2 = free[0]
			var center: Vector3 = roof.get_center()
			var base := Vector3(center.x + corner.x * (roof.size.x * 0.5 - 2.0), roof.end.y,
					center.z + corner.y * (roof.size.z * 0.5 - 2.0))
			var toward: Vector3 = _cell_center(mid, mid) - base
			_kit.crane(base, toward)
			cranes_left -= 1
		# Dwuteownik wystający nad ulicę z krawędzi bez kładki.
		if _kit.rng.randf() < cantilever_chance:
			var edge: int = _kit.rng.randi() % 4
			var used: bool = false
			for gap: Vector3 in gaps:
				used = used or int(gap.x) == edge
			if not used:
				var center: Vector3 = roof.get_center()
				var outward: Vector3 = [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK][edge]
				var half: float = roof.size.x * 0.5 if edge <= RooftopKit.Edge.MAX_X else roof.size.z * 0.5
				var lateral: Vector3 = Vector3(outward.z, 0.0, outward.x) * _kit.rng.randf_range(-3.0, 3.0)
				var base: Vector3 = center + outward * half + lateral
				base.y = roof.end.y - 0.4
				_kit.cantilever(base, outward, _kit.rng.randf_range(4.0, 7.0))


func _decorate_building(center: Vector3, box_size: Vector3, mat: StandardMaterial3D) -> void:
	var top: float = box_size.y
	# Wąska „korona” na wysokich budynkach.
	if box_size.y > 70.0:
		var crown := Vector3(box_size.x * 0.55, _rng.randf_range(8.0, 20.0), box_size.z * 0.55)
		_add_box(center + Vector3(0, top + crown.y * 0.5, 0), crown, mat)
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
		# Kładka między ścianami w połowie wysokości (do czasu wnętrz budynków — punkt zaczepienia i półka).
		var y: float = _rng.randf_range(8.0, max_y - 4.0)
		var from := Vector3(mid_point.x, y, mid_point.z)
		var to := Vector3(mid_point.x, y, mid_point.z)
		from[axis] = start - 0.5
		to[axis] = finish + 0.5
		_kit.walkway(from, to, 4.0)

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
	_builder.add_box(Transform3D(Basis.IDENTITY, pos), box_size, mat)


func _add_visual_box(pos: Vector3, box_size: Vector3, mat: StandardMaterial3D) -> void:
	_builder.add_box(Transform3D(Basis.IDENTITY, pos), box_size, mat, false, false)
