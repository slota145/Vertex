extends Node3D
## Szare miasto do testowania ruchu: siatka bloków (`CityBlock`) o zróżnicowanej wysokości. Wokół bazy
## pierścienie dachów „średniego poziomu” (koncepty A3/D1): kilka dużych dachów scalonych nad ulicą,
## niższe przybudówki przyklejone do wysokich brył, kładki kratownicowe na poziomie dachów (pochylnie
## przy różnicy wysokości). Gdy sąsiad jest dużo wyższy, kładka wchodzi drzwiami do jego wnętrza:
## pomieszczenia (`InteriorKit`) albo tunele na wylot, z których wychodzi się na kolejną kładkę,
## balkon albo dach. Dalej wyższe budynki, wieże, dźwigi, belki i kable.
## Wszystko generowane z ziarna, więc każdy start wygląda tak samo. Geometria scalana przez `CityMeshBuilder`.
## Na najbliższych niższych dachach stoją strażnicy, między budynkami patrolują drony. Dach startowy to baza oporu.

const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")
const DRONE_SCENE: PackedScene = preload("res://scenes/enemies/drone.tscn")

@export var random_seed: int = 1337
@export var grid_size: int = 7
@export var block_size: float = 26.0
@export var street_width: float = 16.0
@export var min_height: float = 14.0
@export var max_height: float = 95.0
@export var tower_chance: float = 0.15
@export var tower_height: float = 160.0
@export var start_height: float = 30.0
@export var beam_chance: float = 0.45
@export_group("Mid level")
## Pierścienie wokół bazy (w komórkach) z dachami na zbliżonych wysokościach.
@export var mid_rings: int = 2
## Przesunięcia wysokości dachów względem `start_height` (m): pierwszy pierścień i dalsze.
@export var inner_tiers: PackedFloat32Array = PackedFloat32Array([-6.0, 0.0, 6.0, 12.0, 24.0])
@export var outer_tiers: PackedFloat32Array = PackedFloat32Array([-12.0, -6.0, 0.0, 6.0, 12.0, 20.0, 32.0, 45.0])
## Ile par sąsiednich komórek scalić w duże dachy (pierścienie 1..mid_rings+1).
@export var merge_count: int = 4
## Szansa na niższą przybudówkę przy bryle wyższej niż `annex_min_height`.
@export var annex_chance: float = 0.45
@export var annex_min_height: float = 40.0
## Największa różnica wysokości dachów połączonych kładką (dalej = kładka do drzwi wyższego budynku).
@export var walkway_max_rise: float = 12.0
## Największa różnica wysokości między dachem a drzwiami albo między dwojgiem drzwi.
@export var door_max_rise: float = 5.0
@export var walkway_max_roof: float = 80.0
@export var walkway_chance_base: float = 0.85
@export var walkway_chance_mid: float = 0.5
@export var walkway_chance_outer: float = 0.2
## Kładki drzwi–drzwi między ścianami w połowie wysokości.
@export var bridge_chance: float = 0.12
@export_group("Interiors")
## Szansa, że wnętrze z jednymi drzwiami stanie się tunelem na wylot.
@export var tunnel_chance: float = 0.6
## Dodatkowe pomieszczenia z balkonem w wysokich budynkach (wejście z linki).
@export var extra_rooms: int = 6
@export var room_balcony_chance: float = 0.4
@export_group("Props")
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

## Kładki: {"from": blok, "to": blok, "start": Vector3, "end": Vector3, "kind": "roof"/"door",
## "from_box": AABB, "to_box": AABB} — `start` leży na `from_box` (dach albo bryła z drzwiami), `end` na `to_box`.
var walkways: Array[Dictionary] = []

var _rng := RandomNumberGenerator.new()
var _grid_texture: Texture2D
var _materials: Array[StandardMaterial3D] = []
var _ground_material: StandardMaterial3D
var _cyan: StandardMaterial3D
var _orange: StandardMaterial3D
var _blocks: Array[CityBlock] = []
## Komórka siatki (i * grid_size + j) -> indeks bloku.
var _cell_block: Array[int] = []
var _base_block: int = -1
var _builder := CityMeshBuilder.new()
var _kit: RooftopKit
var _interiors: InteriorKit

@onready var player: Player = %Player


func _ready() -> void:
	_rng.seed = random_seed
	_create_materials()
	_create_environment()
	# Osobne ziarna dla rekwizytów i wnętrz, żeby nie przesuwały układu budynków.
	var kit_rng := RandomNumberGenerator.new()
	kit_rng.seed = random_seed + 202
	_kit = RooftopKit.new(_builder, kit_rng, _materials[0], _materials[1], _orange)
	var interior_rng := RandomNumberGenerator.new()
	interior_rng.seed = random_seed + 303
	_interiors = InteriorKit.new(_builder, interior_rng, _emissive_material(Color(0.85, 0.9, 1.0)),
			_materials[3], _kit.steel)
	_build_ground()
	_plan_blocks()
	_build_walkways()
	_build_connections()
	_finish_floors()
	_build_blocks()
	_build_roofs()
	_builder.build(self)
	_place_player()
	_spawn_guards()
	_spawn_drones()
	_create_base()


## Wszystkie dachy (bryły i przybudówki) poza bazą.
func get_roofs(max_top: float = INF) -> Array[AABB]:
	var roofs: Array[AABB] = []
	for index: int in _blocks.size():
		if index == _base_block:
			continue
		for roof: AABB in _blocks[index].get_roofs():
			if roof.end.y <= max_top:
				roofs.append(roof)
	return roofs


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


# --- plan bloków ----------------------------------------------------------------------------------

## Bloki: najpierw scalone pary komórek (duże dachy), potem pojedyncze komórki, przybudówki.
func _plan_blocks() -> void:
	var mid: int = grid_size / 2
	_cell_block.resize(grid_size * grid_size)
	_cell_block.fill(-1)
	var merges_left: int = merge_count
	var attempts: int = 0
	while merges_left > 0 and attempts < 200:
		attempts += 1
		var cell := Vector2i(_rng.randi_range(0, grid_size - 1), _rng.randi_range(0, grid_size - 1))
		var other: Vector2i = cell + (Vector2i(1, 0) if _rng.randf() < 0.5 else Vector2i(0, 1))
		if other.x >= grid_size or other.y >= grid_size:
			continue
		var ring: int = mini(_ring(cell), _ring(other))
		if ring < 1 or maxi(_ring(cell), _ring(other)) > mid_rings + 1:
			continue
		if _cell_block[_cell_index(cell)] >= 0 or _cell_block[_cell_index(other)] >= 0:
			continue
		_new_block([cell, other], _roof_height(ring))
		merges_left -= 1
	for i: int in grid_size:
		for j: int in grid_size:
			var cell := Vector2i(i, j)
			if _cell_block[_cell_index(cell)] >= 0:
				continue
			var index: int = _new_block([cell], _roof_height(_ring(cell)))
			if i == mid and j == mid:
				_base_block = index
			else:
				_maybe_annex(_blocks[index])


func _ring(cell: Vector2i) -> int:
	var mid: int = grid_size / 2
	return maxi(absi(cell.x - mid), absi(cell.y - mid))


func _roof_height(ring: int) -> float:
	if ring == 0:
		return start_height
	if ring == 1:
		return start_height + inner_tiers[_rng.randi() % inner_tiers.size()]
	if ring <= mid_rings:
		return start_height + outer_tiers[_rng.randi() % outer_tiers.size()]
	if _rng.randf() < tower_chance:
		return tower_height * _rng.randf_range(0.8, 1.1)
	return _rng.randf_range(min_height, max_height)


func _new_block(cells: Array[Vector2i], height: float) -> int:
	var block := CityBlock.new()
	block.cells = cells
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for cell: Vector2i in cells:
		var center: Vector3 = _cell_center(cell.x, cell.y)
		var half := Vector2(block_size * _rng.randf_range(0.35, 0.5), block_size * _rng.randf_range(0.35, 0.5))
		lo = Vector2(minf(lo.x, center.x - half.x), minf(lo.y, center.z - half.y))
		hi = Vector2(maxf(hi.x, center.x + half.x), maxf(hi.y, center.z + half.y))
	block.mass = AABB(Vector3(lo.x, 0.0, lo.y), Vector3(hi.x - lo.x, height, hi.y - lo.y))
	block.material = _materials[_rng.randi() % _materials.size()]
	_blocks.append(block)
	var index: int = _blocks.size() - 1
	for cell: Vector2i in cells:
		_cell_block[_cell_index(cell)] = index
	return index


## Niższe skrzydło na jednej krawędzi wysokiej bryły; z jego dachu drzwi prowadzą do wnętrza bryły.
func _maybe_annex(block: CityBlock) -> void:
	if block.mass.size.y < annex_min_height or _rng.randf() >= annex_chance:
		return
	var edge: int = _rng.randi() % 4
	var mass: AABB = block.mass
	var annex: AABB = mass
	var along_x: bool = edge <= RooftopKit.Edge.MAX_X
	var depth: float = (mass.size.x if along_x else mass.size.z) * _rng.randf_range(0.35, 0.45)
	match edge:
		RooftopKit.Edge.MIN_X:
			annex.size.x = depth
			mass.position.x += depth
			mass.size.x -= depth
		RooftopKit.Edge.MAX_X:
			annex.position.x = mass.end.x - depth
			annex.size.x = depth
			mass.size.x -= depth
		RooftopKit.Edge.MIN_Z:
			annex.size.z = depth
			mass.position.z += depth
			mass.size.z -= depth
		_:
			annex.position.z = mass.end.z - depth
			annex.size.z = depth
			mass.size.z -= depth
	annex.size.y = maxf(10.0, mass.size.y - _rng.randf_range(12.0, 24.0))
	block.mass = mass
	block.annex = annex
	block.annex_edge = edge
	# Drzwi z dachu przybudówki do bryły, bez attyki przy ścianie bryły.
	var span: Vector2 = CityBlock.edge_range(mass, edge)
	block.get_floor(annex.end.y).add_door(edge, (span.x + span.y) * 0.5)
	var inner: int = edge ^ 1
	var annex_span: Vector2 = CityBlock.edge_range(annex, inner)
	block.annex_gaps.append(Vector3(inner, (annex_span.x + annex_span.y) * 0.5, annex_span.y - annex_span.x + 1.0))


# --- kładki ---------------------------------------------------------------------------------------

## Kładki między sąsiednimi blokami: na poziomie dachów albo z niższego dachu do drzwi wyższej bryły.
func _build_walkways() -> void:
	var done: Dictionary = {}
	for i: int in grid_size:
		for j: int in grid_size:
			for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var cell := Vector2i(i, j)
				var other: Vector2i = cell + step
				if other.x >= grid_size or other.y >= grid_size:
					continue
				var a: int = _cell_block[_cell_index(cell)]
				var b: int = _cell_block[_cell_index(other)]
				var key: int = mini(a, b) * 1000 + maxi(a, b)
				if a == b or done.has(key):
					continue
				done[key] = true
				var ring: int = maxi(_ring(cell), _ring(other))
				var chance: float = walkway_chance_mid if ring <= mid_rings else walkway_chance_outer
				if a == _base_block or b == _base_block:
					chance = walkway_chance_base
				if _rng.randf() < chance:
					_try_walkway(a, b, step.x == 1)


func _try_walkway(a_index: int, b_index: int, along_x: bool) -> void:
	var a: CityBlock = _blocks[a_index]
	var b: CityBlock = _blocks[b_index]
	var edge_a: int = RooftopKit.Edge.MAX_X if along_x else RooftopKit.Edge.MAX_Z
	var edge_b: int = edge_a ^ 1
	var roof_a: AABB = a.facing_roof(edge_a)
	var roof_b: AABB = b.facing_roof(edge_b)
	# Kładka w środkowej części wspólnego odcinka ścian (narożniki zostają dla rekwizytów).
	var range_a: Vector2 = CityBlock.edge_range(roof_a, edge_a)
	var range_b: Vector2 = CityBlock.edge_range(roof_b, edge_b)
	var lo: float = maxf(range_a.x, range_b.x)
	var hi: float = minf(range_a.y, range_b.y)
	if hi - lo < RooftopKit.WALKWAY_WIDTH * 3.0 or minf(roof_a.end.y, roof_b.end.y) > walkway_max_roof:
		return
	var c: float = (lo + hi) * 0.5 + _rng.randf_range(-0.2, 0.2) * (hi - lo)
	var rise: float = roof_b.end.y - roof_a.end.y
	if absf(rise) <= walkway_max_rise:
		if maxf(roof_a.end.y, roof_b.end.y) > walkway_max_roof:
			return
		var start: Vector3 = CityBlock.edge_point(roof_a, edge_a, c, roof_a.end.y)
		var end: Vector3 = CityBlock.edge_point(roof_b, edge_b, c, roof_b.end.y)
		_roof_gap(a, edge_a, c)
		_roof_gap(b, edge_b, c)
		_add_walkway(a_index, b_index, start, end, "roof", roof_a, roof_b)
		# Pod kładką zwisa kabel (wygląd z konceptu A3).
		if _kit.rng.randf() < 0.6:
			var drop := Vector3.DOWN * _kit.rng.randf_range(2.0, 5.0)
			var shift: Vector3 = (Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)) * _kit.rng.randf_range(-6.0, 6.0)
			_kit.sagging_cable(start + drop + shift, end + drop + shift, _kit.rng.randf_range(1.5, 4.0))
		return
	# Sąsiad dużo wyższy: kładka z niższego dachu do drzwi w jego bryle.
	var low_is_a: bool = rise > 0.0
	var high_index: int = b_index if low_is_a else a_index
	var high: CityBlock = _blocks[high_index]
	var high_edge: int = edge_b if low_is_a else edge_a
	var low: CityBlock = a if low_is_a else b
	var low_edge: int = edge_a if low_is_a else edge_b
	var low_roof: AABB = roof_a if low_is_a else roof_b
	if high.facing_is_annex(high_edge) or not _can_host(high_index):
		return
	var level: float = high.fit_floor_y(low_roof.end.y + _rng.randf_range(0.0, 3.0))
	if is_nan(level) or absf(level - low_roof.end.y) > door_max_rise or _door_blocked(high, level, high_edge, c):
		return
	high.get_floor(level).add_door(high_edge, c)
	_roof_gap(low, low_edge, c)
	var roof_point: Vector3 = CityBlock.edge_point(low_roof, low_edge, c, low_roof.end.y)
	var door_point: Vector3 = CityBlock.edge_point(high.mass, high_edge, c, level)
	if low_is_a:
		_add_walkway(a_index, b_index, roof_point, door_point, "door", low_roof, high.mass)
	else:
		_add_walkway(a_index, b_index, door_point, roof_point, "door", high.mass, low_roof)


func _add_walkway(from: int, to: int, start: Vector3, end: Vector3, kind: String, from_box: AABB,
		to_box: AABB) -> void:
	_kit.walkway(start, end)
	walkways.append({"from": from, "to": to, "start": start, "end": end, "kind": kind,
			"from_box": from_box, "to_box": to_box})


## Przerwa w attyce dachu widocznego od strony `edge` (bryła albo przybudówka).
func _roof_gap(block: CityBlock, edge: int, center: float) -> void:
	block.add_gap(block.facing_is_annex(edge), Vector3(edge, center, RooftopKit.WALKWAY_WIDTH + 0.6))


## Bryła bazy zostaje pełna (bezpieczna strefa bez wejść od dołu).
func _can_host(block_index: int) -> bool:
	return block_index != _base_block


## Czy na tej wysokości i ścianie są już drzwi blisko `center`.
func _door_blocked(block: CityBlock, level: float, edge: int, center: float) -> bool:
	var span: Vector2 = CityBlock.edge_range(block.mass, edge)
	if center < span.x + InteriorFloor.DOOR_WIDTH or center > span.y - InteriorFloor.DOOR_WIDTH:
		return true
	for storey: InteriorFloor in block.floors:
		if absf(storey.y - level) > 0.01:
			continue
		for door: Vector3 in storey.doors:
			if int(door.x) == edge and absf(door.y - center) < InteriorFloor.DOOR_WIDTH + 3.0:
				return true
	return false


## Kładki drzwi–drzwi w połowie wysokości i belki nad ulicami.
func _build_connections() -> void:
	var done: Dictionary = {}
	for i: int in grid_size:
		for j: int in grid_size:
			for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var cell := Vector2i(i, j)
				var other: Vector2i = cell + step
				if other.x >= grid_size or other.y >= grid_size:
					continue
				var a: int = _cell_block[_cell_index(cell)]
				var b: int = _cell_block[_cell_index(other)]
				var key: int = mini(a, b) * 1000 + maxi(a, b)
				if a == b or done.has(key):
					continue
				done[key] = true
				_maybe_connect(a, b, step.x == 1)


func _maybe_connect(a_index: int, b_index: int, along_x: bool) -> void:
	var a: CityBlock = _blocks[a_index]
	var b: CityBlock = _blocks[b_index]
	var edge_a: int = RooftopKit.Edge.MAX_X if along_x else RooftopKit.Edge.MAX_Z
	var edge_b: int = edge_a ^ 1
	var range_a: Vector2 = CityBlock.edge_range(a.mass, edge_a)
	var range_b: Vector2 = CityBlock.edge_range(b.mass, edge_b)
	var lo: float = maxf(range_a.x, range_b.x)
	var hi: float = minf(range_a.y, range_b.y)
	var top: float = minf(a.mass.end.y, b.mass.end.y)
	if hi - lo < 10.0:
		return
	var c: float = (lo + hi) * 0.5 + _rng.randf_range(-0.2, 0.2) * (hi - lo)

	if top > 22.0 and _rng.randf() < bridge_chance and _can_host(a_index) and _can_host(b_index) \
			and not a.facing_is_annex(edge_a) and not b.facing_is_annex(edge_b):
		var level_a: float = a.fit_floor_y(_rng.randf_range(CityBlock.MIN_FLOOR_Y + 2.0, top - 10.0))
		var level_b: float = NAN if is_nan(level_a) else b.fit_floor_y(level_a)
		if not is_nan(level_b) and absf(level_a - level_b) <= door_max_rise \
				and not _door_blocked(a, level_a, edge_a, c) and not _door_blocked(b, level_b, edge_b, c):
			a.get_floor(level_a).add_door(edge_a, c)
			b.get_floor(level_b).add_door(edge_b, c)
			_add_walkway(a_index, b_index, CityBlock.edge_point(a.mass, edge_a, c, level_a),
					CityBlock.edge_point(b.mass, edge_b, c, level_b), "door", a.mass, b.mass)

	if top > 20.0 and _rng.randf() < beam_chance:
		var axis: int = Vector3.AXIS_X if along_x else Vector3.AXIS_Z
		var start: float = a.mass.end[axis]
		var finish: float = b.mass.position[axis]
		var beam := Vector3(0.6, 0.6, 0.6)
		beam[axis] = finish - start + 1.0
		var pos := Vector3.ZERO
		pos[axis] = (start + finish) * 0.5
		pos.y = _rng.randf_range(15.0, top - 2.0)
		var lateral: float = clampf(c + _rng.randf_range(-6.0, 6.0), lo + 1.0, hi - 1.0)
		if along_x:
			pos.z = lateral
		else:
			pos.x = lateral
		_add_box(pos, beam, _materials[2])


# --- wnętrza --------------------------------------------------------------------------------------

## Dodatkowe pomieszczenia z balkonami, tunele na wylot (wyjście na kładkę, dach sąsiada albo balkon)
## i rodzaj każdego wnętrza.
func _finish_floors() -> void:
	var added: int = 0
	var attempts: int = 0
	while added < extra_rooms and attempts < 200:
		attempts += 1
		var index: int = _rng.randi() % _blocks.size()
		var block: CityBlock = _blocks[index]
		if not _can_host(index) or block.mass.size.y < 40.0:
			continue
		var level: float = block.fit_floor_y(_rng.randf_range(CityBlock.MIN_FLOOR_Y + 6.0, block.mass.end.y - 12.0))
		var edge: int = _rng.randi() % 4
		if is_nan(level) or edge == block.annex_edge:
			continue
		var span: Vector2 = CityBlock.edge_range(block.mass, edge)
		var center: float = (span.x + span.y) * 0.5
		if _door_blocked(block, level, edge, center):
			continue
		block.get_floor(level).add_door(edge, center, true)
		added += 1

	for index: int in _blocks.size():
		for storey: InteriorFloor in _blocks[index].floors.duplicate():
			if storey.doors.size() == 1 and _rng.randf() < tunnel_chance:
				_extend_tunnel(index, storey)

	for block: CityBlock in _blocks:
		for storey: InteriorFloor in block.floors:
			var straight: bool = storey.doors.size() >= 2 and storey.is_straight()
			storey.kind = InteriorFloor.Kind.TUNNEL if straight else InteriorFloor.Kind.ROOM
			if straight or _rng.randf() >= room_balcony_chance:
				continue
			# Drugie wejście do pomieszczenia: balkon na wolnej ścianie.
			var edge: int = _rng.randi() % 4
			var span: Vector2 = CityBlock.edge_range(block.mass, edge)
			var center: float = (span.x + span.y) * 0.5
			if edge != block.annex_edge and not storey.has_door_on(edge) \
					and not _door_blocked(block, storey.y, edge, center):
				storey.add_door(edge, center, true)


## Drzwi naprzeciwko jedynych drzwi wnętrza; za nimi kładka na dach sąsiada, kładka do drzwi sąsiada
## albo balkon.
func _extend_tunnel(index: int, storey: InteriorFloor) -> void:
	var block: CityBlock = _blocks[index]
	var exit_edge: int = int(storey.doors[0].x) ^ 1
	var c: float = storey.doors[0].y
	if exit_edge == block.annex_edge:
		return
	var point: Vector3 = CityBlock.edge_point(block.mass, exit_edge, c, storey.y)
	var out: Vector3 = CityBlock.outward(exit_edge)
	var other_index: int = _block_at(point + out * (street_width + 2.0))
	if other_index >= 0 and other_index != index:
		var other: CityBlock = _blocks[other_index]
		var facing: int = exit_edge ^ 1
		var roof: AABB = other.facing_roof(facing)
		var span: Vector2 = CityBlock.edge_range(roof, facing)
		var roof_point: Vector3 = CityBlock.edge_point(roof, facing, c, roof.end.y)
		if c > span.x + 2.5 and c < span.y - 2.5 and (roof_point - point).dot(out) > 2.0:
			if absf(roof.end.y - storey.y) <= walkway_max_rise and roof.end.y <= walkway_max_roof:
				storey.add_door(exit_edge, c)
				_roof_gap(other, facing, c)
				_add_walkway(index, other_index, point, roof_point, "door", block.mass, roof)
				return
			if not other.facing_is_annex(facing) and _can_host(other_index):
				var level: float = other.fit_floor_y(storey.y)
				if not is_nan(level) and absf(level - storey.y) <= door_max_rise \
						and not _door_blocked(other, level, facing, c):
					storey.add_door(exit_edge, c)
					other.get_floor(level).add_door(facing, c)
					_add_walkway(index, other_index, point, CityBlock.edge_point(other.mass, facing, c, level),
							"door", block.mass, other.mass)
					return
	storey.add_door(exit_edge, c, true)


func _block_at(pos: Vector3) -> int:
	var step: float = block_size + street_width
	var offset: float = (grid_size - 1) * 0.5
	var cell := Vector2i(roundi(pos.x / step + offset), roundi(pos.z / step + offset))
	if cell.x < 0 or cell.y < 0 or cell.x >= grid_size or cell.y >= grid_size:
		return -1
	return _cell_block[_cell_index(cell)]


# --- budowa ---------------------------------------------------------------------------------------

func _build_blocks() -> void:
	for index: int in _blocks.size():
		var block: CityBlock = _blocks[index]
		_interiors.build_mass(block)
		if block.has_annex():
			_add_box(block.annex.get_center(), block.annex.size, block.material)
		if index != _base_block:
			_decorate_building(block.mass, block.material)


## Attyki, rekwizyty, wystające belki i dźwigi.
func _build_roofs() -> void:
	var mid: int = grid_size / 2
	var cranes_left: int = crane_count
	for index: int in _blocks.size():
		var block: CityBlock = _blocks[index]
		_kit.parapet(block.mass, block.mass_gaps)
		if block.has_annex():
			_kit.parapet(block.annex, block.annex_gaps)
		if index == _base_block:
			continue
		var roof: AABB = block.mass
		var free: Array[Vector2] = _kit.roof_props(roof, prop_chance)
		if block.has_annex():
			_kit.roof_props(block.annex, prop_chance * 0.6)
		# Dźwig na wolnym narożniku średnio wysokiego budynku w zewnętrznym pierścieniu.
		if cranes_left > 0 and _ring(block.cells[0]) == mid_rings + 1 and not free.is_empty() \
				and roof.end.y > 35.0 and roof.end.y < 80.0 and _kit.rng.randf() < 0.35:
			var corner: Vector2 = free[0]
			var center: Vector3 = roof.get_center()
			var base := Vector3(center.x + corner.x * (roof.size.x * 0.5 - 2.0), roof.end.y,
					center.z + corner.y * (roof.size.z * 0.5 - 2.0))
			_kit.crane(base, _cell_center(mid, mid) - base)
			cranes_left -= 1
		# Dwuteownik wystający nad ulicę z krawędzi bez kładki i przybudówki.
		if _kit.rng.randf() < cantilever_chance:
			var edge: int = _kit.rng.randi() % 4
			var used: bool = edge == block.annex_edge
			for gap: Vector3 in block.mass_gaps:
				used = used or int(gap.x) == edge
			if not used:
				var out: Vector3 = CityBlock.outward(edge)
				var span: Vector2 = CityBlock.edge_range(roof, edge)
				var base: Vector3 = CityBlock.edge_point(roof, edge,
						(span.x + span.y) * 0.5 + _kit.rng.randf_range(-3.0, 3.0), roof.end.y - 0.4)
				_kit.cantilever(base, out, _kit.rng.randf_range(4.0, 7.0))


func _decorate_building(box: AABB, mat: StandardMaterial3D) -> void:
	var center: Vector3 = box.get_center()
	var top: float = box.end.y
	# Wąska „korona” na wysokich budynkach.
	if top > 70.0:
		var crown := Vector3(box.size.x * 0.55, _rng.randf_range(8.0, 20.0), box.size.z * 0.55)
		_add_box(Vector3(center.x, top + crown.y * 0.5, center.z), crown, mat)
	# Świecący pas na fasadzie (cyjan = korporacja, pomarańcz = opór).
	if _rng.randf() < 0.35:
		var band := Vector3(box.size.x + 0.2, 0.5, box.size.z + 0.2)
		var band_mat: StandardMaterial3D = _cyan if _rng.randf() < 0.7 else _orange
		_add_visual_box(Vector3(center.x, _rng.randf_range(0.3, 0.9) * top, center.z), band, band_mat)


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
	var contracts := ContractManager.new()
	contracts.name = "Contracts"
	add_child(contracts)
	contracts.setup(get_roofs(contract_max_roof), base.position)


func _spawn_guards() -> void:
	var mid: int = grid_size / 2
	var start: Vector3 = _cell_center(mid, mid)
	var candidates: Array[AABB] = get_roofs(guard_max_roof)
	candidates.sort_custom(func(a: AABB, b: AABB) -> bool:
		return a.get_center().distance_squared_to(start) < b.get_center().distance_squared_to(start))
	for k: int in mini(guard_count, candidates.size()):
		var roof: AABB = candidates[k]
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
	var roofs: Array[AABB] = get_roofs()
	roofs.append(_blocks[_base_block].mass)
	for k: int in drone_count:
		var angle: float = TAU * (float(k) + rng.randf_range(-0.3, 0.3)) / float(drone_count)
		var dist: float = rng.randf_range(drone_min_distance, drone_max_distance)
		var pos: Vector3 = start + Vector3(sin(angle), 0.0, cos(angle)) * dist
		pos.y = rng.randf_range(drone_min_height, drone_max_height)
		# Nad budynkiem dron wisi ponad dachem, a nie w jego środku.
		for building: AABB in roofs:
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


func _cell_index(cell: Vector2i) -> int:
	return cell.x * grid_size + cell.y


func _add_box(pos: Vector3, box_size: Vector3, mat: StandardMaterial3D) -> void:
	_builder.add_box(Transform3D(Basis.IDENTITY, pos), box_size, mat)


func _add_visual_box(pos: Vector3, box_size: Vector3, mat: StandardMaterial3D) -> void:
	_builder.add_box(Transform3D(Basis.IDENTITY, pos), box_size, mat, false, false)
