class_name PatrolNetwork
extends RefCounted
## Sieć punktów, po których chodzą wrogowie piesi: siatka na dachach (sprawdzana fizyką: podłoga pod nogami,
## miejsce na ciało, wolne przejście między sąsiadami) plus łącza po kładkach i schodach.
## Ścieżki liczy `AStar3D`. Każdy punkt siatki zna swoje osłony: w 8 kierunkach niska (attyka, skrzynia —
## chowa się kucając) albo wysoka (nadbudówka, zbiornik — wychyla się w bok).
## Budować po pierwszej klatce fizyki (kształty muszą być już w przestrzeni).

enum Cover { NONE, LOW, HIGH }

const SPACING: float = 2.5
const BODY_RADIUS: float = 0.42
const BODY_HEIGHT: float = 1.9
## Kapsuła sprawdzająca przejście jest uniesiona: niskie progi i stopnie jej nie blokują.
const STEP_LIFT: float = 0.35
const COVER_REACH: float = 1.3
## Niska osłona musi zasłaniać kucającego (attyka ma 1 m): promień na wysokości 0,9 m.
const LOW_COVER_Y: float = 0.9
const HIGH_COVER_Y: float = 1.55
const HASH_CELL: float = 8.0
const WORLD_MASK: int = 1

var astar := AStar3D.new()
## Punkty łączy (kładki, schody): nie są celem patrolu ani osłoną.
var _is_link: PackedByteArray = PackedByteArray()
var _cover_low: PackedInt32Array = PackedInt32Array()
var _cover_high: PackedInt32Array = PackedInt32Array()
var _hash: Dictionary = {}
## Osłony zajęte przez wrogów: id punktu → wróg.
var _claims: Dictionary = {}
var _space: PhysicsDirectSpaceState3D
var _capsule := CapsuleShape3D.new()
var _safe_center: Vector3 = Vector3.INF
var _safe_radius: float = 0.0


func _init(space: PhysicsDirectSpaceState3D) -> void:
	_space = space
	_capsule.radius = BODY_RADIUS
	_capsule.height = BODY_HEIGHT - STEP_LIFT


## Strefa bez wrogów (np. wokół bazy): punkty w niej nie powstają.
func set_safe_zone(center: Vector3, radius: float) -> void:
	_safe_center = center
	_safe_radius = radius


func point_count() -> int:
	return astar.get_point_count()


func get_point(id: int) -> Vector3:
	return astar.get_point_position(id)


func is_link(id: int) -> bool:
	return _is_link[id] == 1


func in_safe_zone(pos: Vector3) -> bool:
	if not _safe_center.is_finite():
		return false
	return Vector2(pos.x - _safe_center.x, pos.z - _safe_center.z).length() < _safe_radius


## Siatka punktów na dachu `roof` (prostokąt pod nogami, `end.y` = poziom podłogi).
func add_roof(roof: AABB) -> void:
	var top: float = roof.end.y
	var cols: int = maxi(1, floori((roof.size.x - 1.0) / SPACING) + 1)
	var rows: int = maxi(1, floori((roof.size.z - 1.0) / SPACING) + 1)
	var start := Vector2(roof.get_center().x - (cols - 1) * SPACING * 0.5,
			roof.get_center().z - (rows - 1) * SPACING * 0.5)
	var grid: Dictionary = {}
	for i: int in cols:
		for j: int in rows:
			var pos := Vector3(start.x + i * SPACING, top, start.y + j * SPACING)
			if in_safe_zone(pos):
				continue
			var floor_y: float = _floor_at(pos, top)
			if is_nan(floor_y):
				continue
			pos.y = floor_y
			if not _body_fits(pos):
				continue
			grid[Vector2i(i, j)] = _add_point(pos, false)
	for key: Vector2i in grid:
		var id: int = grid[key] as int
		for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
			if grid.has(key + step):
				var other: int = grid[key + step] as int
				if _clear_path(get_point(id), get_point(other)):
					astar.connect_points(id, other)
	for key: Vector2i in grid:
		_find_covers(grid[key] as int)


## Łącze po linii łamanej (kładka, schody): pierwszy i ostatni punkt leżą na dachach i są doczepiane
## do najbliższych punktów siatki; punkty pośrednie są łączone bez sprawdzania (geometria znana z budowy).
func add_link(points: PackedVector3Array) -> bool:
	if points.size() < 2:
		return false
	for p: Vector3 in points:
		if in_safe_zone(p):
			return false
	var ends: Array[int] = []
	for k: int in [0, points.size() - 1]:
		var anchor: int = _anchor_for(points[k])
		if anchor < 0:
			return false
		ends.append(anchor)
	if ends[0] == ends[1] and points.size() == 2:
		return false
	var previous: int = ends[0]
	for k: int in range(1, points.size() - 1):
		var id: int = _add_point(points[k], true)
		astar.connect_points(previous, id)
		previous = id
	astar.connect_points(previous, ends[1])
	return true


## Najbliższy punkt w promieniu `max_dist` (-1 = brak). `max_dy` ogranicza różnicę wysokości.
func nearest(pos: Vector3, max_dist: float = 4.0, max_dy: float = 1.5) -> int:
	var best: int = -1
	var best_d: float = max_dist * max_dist
	for id: int in points_near(pos, max_dist):
		var p: Vector3 = get_point(id)
		if absf(p.y - pos.y) > max_dy:
			continue
		var d: float = Vector2(p.x - pos.x, p.z - pos.z).length_squared()
		if d < best_d:
			best_d = d
			best = id
	return best


## Wszystkie punkty w poziomym promieniu `radius`.
func points_near(pos: Vector3, radius: float) -> Array[int]:
	var result: Array[int] = []
	var lo: Vector2i = _hash_key(pos - Vector3(radius, 0, radius))
	var hi: Vector2i = _hash_key(pos + Vector3(radius, 0, radius))
	for x: int in range(lo.x, hi.x + 1):
		for z: int in range(lo.y, hi.y + 1):
			var cell: Variant = _hash.get(Vector2i(x, z))
			if cell == null:
				continue
			for id: int in cell as Array[int]:
				var p: Vector3 = get_point(id)
				if Vector2(p.x - pos.x, p.z - pos.z).length() <= radius:
					result.append(id)
	return result


## Ścieżka po sieci (pusta = brak połączenia).
func find_path(from_id: int, to_id: int) -> PackedVector3Array:
	if from_id < 0 or to_id < 0:
		return PackedVector3Array()
	return astar.get_point_path(from_id, to_id)


static func path_length(path: PackedVector3Array) -> float:
	var total: float = 0.0
	for k: int in range(1, path.size()):
		total += path[k - 1].distance_to(path[k])
	return total


## Jaka osłona chroni punkt `id` przed strzałami z kierunku `dir` (poziomego, od punktu do strzelca).
## Kierunki co 45°, więc tolerancja ±22,5° (szerzej łapałoby attykę biegnącą obok, a nie przed punktem).
func cover_from(id: int, dir: Vector3) -> Cover:
	if is_link(id):
		return Cover.NONE
	var bit: int = 1 << posmod(roundi(atan2(dir.z, dir.x) / (PI / 4.0)), 8)
	if _cover_high[id] & bit:
		return Cover.HIGH
	if _cover_low[id] & bit:
		return Cover.LOW
	return Cover.NONE


func has_cover(id: int) -> bool:
	return not is_link(id) and (_cover_low[id] != 0 or _cover_high[id] != 0)


func claim(id: int, owner: Object) -> bool:
	var current: Object = _claims.get(id) as Object
	if current != null and current != owner and is_instance_valid(current):
		return false
	_claims[id] = owner
	return true


func release(id: int, owner: Object) -> void:
	if _claims.get(id) == owner:
		_claims.erase(id)


func is_claimed(id: int, owner: Object) -> bool:
	var current: Object = _claims.get(id) as Object
	return current != null and current != owner and is_instance_valid(current)


func _add_point(pos: Vector3, link: bool) -> int:
	var id: int = astar.get_available_point_id()
	astar.add_point(id, pos)
	_is_link.resize(id + 1)
	_cover_low.resize(id + 1)
	_cover_high.resize(id + 1)
	_is_link[id] = 1 if link else 0
	var key: Vector2i = _hash_key(pos)
	if not _hash.has(key):
		var bucket: Array[int] = []
		_hash[key] = bucket
	(_hash[key] as Array[int]).append(id)
	return id


func _hash_key(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / HASH_CELL), floori(pos.z / HASH_CELL))


## Punkt siatki, do którego doczepić koniec łącza: najbliższy osiągalny w linii prostej.
func _anchor_for(pos: Vector3) -> int:
	var candidates: Array[int] = points_near(pos, SPACING * 2.0)
	candidates.sort_custom(func(a: int, b: int) -> bool:
		return get_point(a).distance_squared_to(pos) < get_point(b).distance_squared_to(pos))
	for id: int in candidates:
		if is_link(id) or absf(get_point(id).y - pos.y) > 0.6:
			continue
		if _clear_path(pos, get_point(id)):
			return id
	return -1


## Wysokość podłogi pod punktem, jeśli to płaski dach blisko `expected` (NAN = brak, np. moduł albo dziura).
func _floor_at(pos: Vector3, expected: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(pos.x, expected + 2.5, pos.z),
			Vector3(pos.x, expected - 1.0, pos.z), WORLD_MASK)
	var hit: Dictionary = _space.intersect_ray(query)
	if hit.is_empty():
		return NAN
	var y: float = (hit["position"] as Vector3).y
	if absf(y - expected) > 0.3 or (hit["normal"] as Vector3).y < 0.9:
		return NAN
	return y


func _capsule_params(feet: Vector3) -> PhysicsShapeQueryParameters3D:
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _capsule
	params.collision_mask = WORLD_MASK
	params.transform = Transform3D(Basis.IDENTITY, feet + Vector3.UP * (STEP_LIFT + _capsule.height * 0.5))
	return params


func _body_fits(feet: Vector3) -> bool:
	return _space.intersect_shape(_capsule_params(feet), 1).is_empty()


## Ciało przejdzie z `a` do `b` (bez przeszkód po drodze i z podłogą w połowie drogi).
func _clear_path(a: Vector3, b: Vector3) -> bool:
	var params: PhysicsShapeQueryParameters3D = _capsule_params(a)
	params.motion = b - a
	var result: PackedFloat32Array = _space.cast_motion(params)
	if result.size() < 1 or result[0] < 1.0:
		return false
	var mid: Vector3 = (a + b) * 0.5
	return not is_nan(_floor_at(mid, mid.y))


func _find_covers(id: int) -> void:
	var p: Vector3 = get_point(id)
	var low: int = 0
	var high: int = 0
	for k: int in 8:
		var angle: float = k * PI / 4.0
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		if not _ray_hits(p + Vector3.UP * LOW_COVER_Y, dir):
			continue
		if _ray_hits(p + Vector3.UP * HIGH_COVER_Y, dir):
			high |= 1 << k
		else:
			low |= 1 << k
	_cover_low[id] = low
	_cover_high[id] = high


func _ray_hits(from: Vector3, dir: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * COVER_REACH, WORLD_MASK)
	return not _space.intersect_ray(query).is_empty()
