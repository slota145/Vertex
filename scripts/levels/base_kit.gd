class_name BaseKit
extends RefCounted
## Ukryta baza oporu wewnątrz budynku (koncepty G1–G3). Z zewnątrz budynek wygląda na opuszczony
## (zabite deskami okna, rusztowanie i plandeki przy bramie), a jedyne wygodne wejście to kładka do bramy.
## W środku: punkt kontrolny za bramą, wysoka hala z kolumnami, handlarz w kontenerze, warsztat z robotem
## na podnośniku, stojak z bronią, klatka na łup, tablica zleceń, antresola z pryczami (schody), wyjście
## awaryjne na balkon i punkt obserwacyjny na dachu. Układ lokalny: x wzdłuż ściany z bramą, z w głąb hali.

const HALL_HEIGHT: float = 9.0
const SLAB: float = 0.6
const WALL: float = 0.6
const GATE_WIDTH: float = 4.0
const GATE_HEIGHT: float = 3.6
const MEZZANINE_HEIGHT: float = 4.5
const MEZZANINE_DEPTH: float = 5.0

var kit: RooftopKit
var builder: CityMeshBuilder
var rng: RandomNumberGenerator
var concrete: StandardMaterial3D
var wood: StandardMaterial3D
var tarp: StandardMaterial3D
var cloth: StandardMaterial3D
var rust: StandardMaterial3D
var fence: StandardMaterial3D
var sand: StandardMaterial3D
var white: StandardMaterial3D
var warm: StandardMaterial3D
var screen: StandardMaterial3D

## Wyniki budowy (świat): punkt startu gracza, środek podłogi hali, rozmiar strefy bazy, punkt bramy,
## pozycja i obrót handlarza.
var spawn_point: Vector3
var hall_center: Vector3
var hall_size: Vector3
var gate_point: Vector3
var merchant_position: Vector3
var merchant_yaw: float

var _xform: Transform3D
var _width: float
var _depth: float


func _init(rooftop: RooftopKit, mass_material: StandardMaterial3D) -> void:
	kit = rooftop
	builder = rooftop.builder
	rng = rooftop.rng
	concrete = mass_material
	wood = _plain(Color(0.9, 0.86, 0.8))
	GameTextures.apply_tile(wood, "base/plywood", 2.4)
	tarp = _plain(Color(0.85, 0.85, 0.8))
	GameTextures.apply_tile(tarp, "base/tarp", 3.0)
	cloth = _plain(Color(0.85, 0.42, 0.14))
	rust = _plain(Color(0.85, 0.8, 0.78))
	GameTextures.apply_tile(rust, "base/container", 2.6)
	fence = _plain(Color(0.6, 0.62, 0.64))
	GameTextures.apply_tile(fence, "base/chainlink", 1.5, 0.0)
	fence.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	fence.cull_mode = BaseMaterial3D.CULL_DISABLED
	sand = _plain(Color(0.95, 0.92, 0.86))
	GameTextures.apply_tile(sand, "base/sandbags", 1.6)
	white = _plain(Color(0.88, 0.88, 0.86))
	warm = _glow(Color(1.0, 0.72, 0.4), 2.5)
	screen = _glow(Color(0.2, 0.9, 1.0), 2.0)


## Wysokość dachu budynku z bazą, gdy podłoga hali jest na `floor_y`.
static func roof_height(floor_y: float) -> float:
	return floor_y + HALL_HEIGHT + SLAB


## Buduje bazę w bryle `box` (dach = `roof_height(floor_y)`), brama na krawędzi `gate_edge`.
## Światła hali dodaje do `parent`.
func build(box: AABB, floor_y: float, gate_edge: int, parent: Node3D) -> void:
	var inward: Vector3 = -CityBlock.outward(gate_edge)
	var span: Vector2 = CityBlock.edge_range(box, gate_edge)
	_width = span.y - span.x
	_depth = box.size.z if gate_edge >= RooftopKit.Edge.MIN_Z else box.size.x
	gate_point = CityBlock.edge_point(box, gate_edge, (span.x + span.y) * 0.5, floor_y)
	_xform = Transform3D(Basis(Vector3.UP.cross(inward), Vector3.UP, inward), gate_point)
	var w: float = _width
	var d: float = _depth

	# Pełny cokół pod halą i strop.
	var center: Vector3 = box.get_center()
	builder.add_box(Transform3D(Basis.IDENTITY, Vector3(center.x, (box.position.y + floor_y) * 0.5, center.z)),
			Vector3(box.size.x, floor_y - box.position.y, box.size.z), concrete)
	_box(Vector3(0, HALL_HEIGHT + SLAB * 0.5, d * 0.5), Vector3(w, SLAB, d), concrete)

	_walls(w, d)
	_gate_outside(w)
	_checkpoint(w)
	_columns(w, d)
	_mezzanine(w, d)
	_merchant_stall(w, d)
	_workshop(w, d)
	_loot_cage(w, d)
	_mission_board(w, d)
	_emergency_exit(w, d)
	_ceiling(w, d)
	_roof_lookout(w, d)
	_lights(w, d, parent)

	hall_center = _point(Vector3(0, 0, d * 0.5))
	var interior: Vector3 = (_xform.basis * Vector3(w - 2.0 * WALL, HALL_HEIGHT, d - 2.0 * WALL)).abs()
	hall_size = interior
	spawn_point = _point(Vector3(0, 0.1, d * 0.45))


# --- ściany --------------------------------------------------------------------------------------

func _walls(w: float, d: float) -> void:
	var half: float = w * 0.5
	var t: float = WALL * 0.5
	var gate: Array[Rect2] = [Rect2(half - GATE_WIDTH * 0.5, 0.0, GATE_WIDTH, GATE_HEIGHT)]
	_wall(Vector3(-half, 0, t), Vector3(half, 0, t), _with_windows(w, gate))
	var exit_x: float = w * 0.3
	var back: Array[Rect2] = [Rect2(half + exit_x - 1.0, 0.0, 2.0, 2.6)]
	_wall(Vector3(-half, 0, d - t), Vector3(half, 0, d - t), _with_windows(w, back))
	var none: Array[Rect2] = []
	_wall(Vector3(-half + t, 0, WALL), Vector3(-half + t, 0, d - WALL), _with_windows(d - 2.0 * WALL, none))
	_wall(Vector3(half - t, 0, WALL), Vector3(half - t, 0, d - WALL), _with_windows(d - 2.0 * WALL, none))


## Dwa rzędy okien co ~4 m, z dala od innych otworów.
func _with_windows(length: float, holes: Array[Rect2]) -> Array[Rect2]:
	var result: Array[Rect2] = holes.duplicate()
	var count: int = int((length - 2.0) / 4.0)
	for k: int in count:
		var x: float = 2.0 + (k + 0.5) * (length - 4.0) / count - 1.1
		var free: bool = true
		for hole: Rect2 in holes:
			free = free and (x + 2.2 < hole.position.x - 0.8 or x > hole.end.x + 0.8)
		if not free:
			continue
		result.append(Rect2(x, 1.4, 2.2, 1.4))
		result.append(Rect2(x, 5.4, 2.2, 2.0))
	return result


## Ściana od `a` do `b` (lokalnie, na podłodze, środek grubości) z otworami Rect2(od, dół, szer., wys.).
## Otwory na wysokości okien zabite deskami ze szparami (smugi światła), część z plandeką od środka.
func _wall(a: Vector3, b: Vector3, holes: Array[Rect2]) -> void:
	var dir: Vector3 = (b - a).normalized()
	var length: float = a.distance_to(b)
	var along_x: bool = absf(dir.x) > 0.5
	var cuts: Array[float] = [0.0, length]
	for hole: Rect2 in holes:
		cuts.append(hole.position.x)
		cuts.append(hole.end.x)
	cuts.sort()
	for i: int in cuts.size() - 1:
		var x0: float = cuts[i]
		var x1: float = cuts[i + 1]
		if x1 - x0 < 0.01:
			continue
		var spans: Array[Vector2] = []
		for hole: Rect2 in holes:
			if hole.position.x < x1 - 0.001 and hole.end.x > x0 + 0.001:
				spans.append(Vector2(hole.position.y, hole.end.y))
		spans.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
		var y: float = 0.0
		spans.append(Vector2(HALL_HEIGHT, HALL_HEIGHT))
		for span: Vector2 in spans:
			if span.x - y > 0.01:
				var mid: Vector3 = a + dir * (x0 + x1) * 0.5 + Vector3.UP * (y + span.x) * 0.5
				var len: float = x1 - x0
				_box(mid, Vector3(len, span.x - y, WALL) if along_x else Vector3(WALL, span.x - y, len), concrete)
			y = maxf(y, span.y)
	for hole: Rect2 in holes:
		if hole.position.y < 0.5:
			continue
		var center: Vector3 = a + dir * hole.get_center().x
		var planks: int = 3
		var gap: float = 0.14
		var plank_h: float = (hole.size.y - gap * (planks - 1)) / planks
		for k: int in planks:
			var y: float = hole.position.y + k * (plank_h + gap) + plank_h * 0.5
			var size := Vector3(hole.size.x + 0.3, plank_h, 0.08)
			if not along_x:
				size = Vector3(0.08, plank_h, hole.size.x + 0.3)
			builder.add_box(Transform3D(_xform.basis * Basis(Vector3.FORWARD, rng.randf_range(-0.06, 0.06)),
					_point(center + Vector3.UP * y)), size, wood)
		if rng.randf() < 0.35:
			var inner: Vector3 = Vector3(0, 0, 0.36) if along_x else Vector3(0.36 * -signf(a.x), 0, 0)
			if along_x and a.z > _depth * 0.5:
				inner = -inner
			var tarp_size := Vector3(hole.size.x + 0.6, hole.size.y + 0.4, 0.04)
			if not along_x:
				tarp_size = Vector3(0.04, hole.size.y + 0.4, hole.size.x + 0.6)
			_box(center + inner + Vector3.UP * hole.get_center().y, tarp_size, cloth, false)


# --- brama i wejście ----------------------------------------------------------------------------

## Z zewnątrz: rozsunięte skrzydła bramy, rusztowanie, plandeki i siatka maskująca, kamera, znak oporu.
func _gate_outside(w: float) -> void:
	for s: float in [-1.0, 1.0]:
		_box(Vector3(s * (GATE_WIDTH * 0.5 + 1.15), GATE_HEIGHT * 0.5, -0.12), Vector3(2.2, GATE_HEIGHT, 0.12),
				kit.steel)
	_box(Vector3(0, GATE_HEIGHT + 0.15, -0.2), Vector3(GATE_WIDTH + 0.8, 0.3, 0.3), kit.steel)
	_box(Vector3(0, GATE_HEIGHT - 0.15, -0.32), Vector3(0.5, 0.12, 0.12), warm, false)
	_box(Vector3(0, 0.02, 0.4), Vector3(GATE_WIDTH - 0.4, 0.04, 0.3), warm, false)
	# Rusztowanie wokół bramy (bez kolizji, żeby nie blokowało wejścia z kładki).
	for x: float in [-GATE_WIDTH * 0.5 - 2.6, -GATE_WIDTH * 0.5 - 0.4, GATE_WIDTH * 0.5 + 0.4,
			GATE_WIDTH * 0.5 + 2.6]:
		_beam(Vector3(x, 0, -1.4), Vector3(x, 7.0, -1.4), Vector2(0.08, 0.08), kit.metal)
	for y: float in [2.4, 4.8, 7.0]:
		_beam(Vector3(-GATE_WIDTH * 0.5 - 2.6, y, -1.4), Vector3(GATE_WIDTH * 0.5 + 2.6, y, -1.4),
				Vector2(0.08, 0.08), kit.metal)
	# Plandeki i siatka maskująca zwisające nad bramą.
	_box(Vector3(0, 6.0, -1.5), Vector3(GATE_WIDTH + 5.0, 2.2, 0.05), tarp, false)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(s * (GATE_WIDTH * 0.5 + 1.5), 3.4, -1.5), Vector3(2.0, 2.6, 0.05), tarp, false)
	builder.add_box(Transform3D(_xform.basis * Basis(Vector3.RIGHT, 0.5), _point(Vector3(0, 4.4, -0.8))),
			Vector3(GATE_WIDTH + 1.0, 0.04, 1.8), tarp, false, false)
	# Kamera owinięta szmatą i mały pomarańczowy znak.
	_box(Vector3(-GATE_WIDTH * 0.5 - 0.6, GATE_HEIGHT + 0.6, -0.3), Vector3(0.5, 0.3, 0.6), kit.dark, false)
	_box(Vector3(GATE_WIDTH * 0.5 + 0.6, 1.8, -0.02), Vector3(0.5, 0.5, 0.03), cloth, false)


## Za bramą: przegroda z przejściem, worki z piaskiem, bramka obrotowa i stanowisko strażnika.
func _checkpoint(w: float) -> void:
	var z: float = 5.2
	var half: float = w * 0.5 - WALL
	var opening: float = 2.2
	for s: float in [-1.0, 1.0]:
		var from: float = s * opening
		var to: float = s * half
		_box(Vector3((from + to) * 0.5, 1.5, z), Vector3(absf(to - from), 3.0, 0.4), concrete)
		# Worki z piaskiem przy przejściu (zasłona do pasa).
		_box(Vector3(s * (opening + 1.4), 0.5, z + 1.0), Vector3(2.4, 1.0, 0.8), sand)
		_box(Vector3(s * (opening + 0.9), 0.5, 2.2), Vector3(1.4, 1.0, 0.9), sand)
	_box(Vector3(-opening - 0.4, 0.55, z - 1.4), Vector3(1.6, 1.1, 0.8), kit.steel)
	_box(Vector3(-opening - 0.4, 1.3, z - 1.4), Vector3(0.6, 0.4, 0.05), screen, false)
	_box(Vector3(0.9, 0.5, z), Vector3(0.3, 1.0, 0.3), kit.metal, false)
	_beam(Vector3(0.9, 0.95, z), Vector3(0.0, 0.95, z), Vector2(0.05, 0.05), kit.metal, false)


# --- hala ----------------------------------------------------------------------------------------

func _columns(w: float, d: float) -> void:
	for x: float in [-w * 0.25, w * 0.25]:
		for z: float in [d * 0.38, d * 0.68]:
			_box(Vector3(x, HALL_HEIGHT * 0.5, z), Vector3(0.8, HALL_HEIGHT, 0.8), concrete)


## Antresola przy tylnej ścianie (prycze, szafki, kuchnia) ze schodami w dół do hali.
func _mezzanine(w: float, d: float) -> void:
	var x0: float = -w * 0.5 + WALL
	var x1: float = w * 0.1
	var z0: float = d - WALL - MEZZANINE_DEPTH
	var z1: float = d - WALL
	var y: float = MEZZANINE_HEIGHT
	_box(Vector3((x0 + x1) * 0.5, y - 0.15, (z0 + z1) * 0.5), Vector3(x1 - x0, 0.3, z1 - z0), kit.steel)
	for x: float in [x0 + 2.0, (x0 + x1) * 0.5, x1 - 0.3]:
		_box(Vector3(x, (y - 0.3) * 0.5, z0 + 0.2), Vector3(0.25, y - 0.3, 0.25), kit.steel)
	var stair_x: float = -w * 0.12
	var stair_w: float = 1.6
	kit.stairs(_point(Vector3(stair_x, y, z0)), _dir(Vector3.FORWARD), y, stair_w, kit.steel)
	# Barierka na krawędzi (poza wejściem ze schodów) i z boku.
	_rail(Vector3(x0, y, z0 + 0.05), Vector3(stair_x - stair_w * 0.5, y, z0 + 0.05))
	_rail(Vector3(stair_x + stair_w * 0.5, y, z0 + 0.05), Vector3(x1, y, z0 + 0.05))
	_rail(Vector3(x1 - 0.05, y, z0), Vector3(x1 - 0.05, y, z1))
	# Prycze, szafki, stół i kuchnia.
	for k: int in 3:
		var x: float = x0 + 1.4 + k * 2.4
		_box(Vector3(x, y + 0.3, z1 - 1.2), Vector3(0.9, 0.6, 2.0), tarp)
	_box(Vector3(x1 - 1.6, y + 0.9, z1 - 0.35), Vector3(2.4, 1.8, 0.5), kit.metal)
	_box(Vector3(x0 + 0.6, y + 0.5, z0 + 2.2), Vector3(0.8, 1.0, 2.6), kit.steel)
	_box(Vector3(x1 - 3.4, y + 0.4, z0 + 1.6), Vector3(1.6, 0.8, 1.0), wood)


## Handlarz w kontenerze przy lewej ścianie.
func _merchant_stall(w: float, d: float) -> void:
	var x_wall: float = -w * 0.5 + WALL
	var z: float = d * 0.42
	var length: float = 6.0
	var depth: float = 2.6
	var h: float = 2.7
	for s: float in [-1.0, 1.0]:
		_box(Vector3(x_wall + depth * 0.5, h * 0.5, z + s * length * 0.5), Vector3(depth, h, 0.12), rust)
	_box(Vector3(x_wall + depth * 0.5, h + 0.06, z), Vector3(depth + 0.2, 0.12, length + 0.2), rust)
	_box(Vector3(x_wall + 0.3, 1.2, z), Vector3(0.5, 2.4, length - 0.4), kit.steel)
	for k: int in 3:
		_box(Vector3(x_wall + 0.35, 0.6 + k * 0.7, z - 1.4), Vector3(0.45, 0.4, 1.8), kit.metal, false)
	_box(Vector3(x_wall + depth + 0.02, h - 0.3, z), Vector3(0.04, 0.3, 2.2), cloth, false)
	# Skrzynie amunicji przed kontenerem.
	_box(Vector3(x_wall + depth + 0.6, 0.35, z + length * 0.5 + 0.6), Vector3(1.0, 0.7, 0.7), kit.steel)
	_box(Vector3(x_wall + depth + 0.5, 0.3, z - length * 0.5 - 0.5), Vector3(0.9, 0.6, 0.6), kit.steel)
	merchant_position = _point(Vector3(x_wall + 1.0, 0, z))
	var front: Vector3 = _dir(Vector3.RIGHT)
	merchant_yaw = atan2(-front.z, front.x)


## Warsztat: stoły, robot na podnośniku, monitory i stojak z bronią przy tylnej ścianie.
func _workshop(w: float, d: float) -> void:
	var x: float = w * 0.18
	var z: float = d * 0.6
	_box(Vector3(x, 0.45, z), Vector3(3.2, 0.9, 1.2), kit.steel)
	_box(Vector3(x - 0.8, 1.2, z - 0.3), Vector3(0.7, 0.45, 0.05), screen, false)
	_box(Vector3(x + 0.2, 1.2, z - 0.3), Vector3(0.7, 0.45, 0.05), screen, false)
	# Robot-strażnik na podnośniku.
	var lift := Vector3(x, 0, z - 2.4)
	_box(lift + Vector3(0, 0.35, 0), Vector3(1.8, 0.7, 1.2), kit.dark)
	_box(lift + Vector3(0, 1.3, 0), Vector3(0.7, 1.0, 0.45), white)
	_box(lift + Vector3(0, 2.0, 0), Vector3(0.4, 0.35, 0.35), white)
	_box(lift + Vector3(0, 2.02, -0.18), Vector3(0.12, 0.08, 0.02), screen, false)
	_box(lift + Vector3(0.55, 1.3, 0), Vector3(0.18, 0.9, 0.18), kit.dark, false)
	# Stojak z karabinem i kataną.
	var rack := Vector3(w * 0.15, 0, d - WALL - 0.3)
	_box(rack + Vector3(0, 1.3, 0), Vector3(2.4, 2.0, 0.1), wood)
	_box(rack + Vector3(-0.5, 1.6, -0.1), Vector3(1.1, 0.25, 0.08), kit.dark, false)
	_box(rack + Vector3(0.5, 1.1, -0.1), Vector3(1.3, 0.05, 0.05), kit.metal, false)
	_box(rack + Vector3(0.5, 1.1, -0.12), Vector3(1.0, 0.02, 0.02), cloth, false)


## Klatka na łup (zrzut złomu) z otwartym bokiem.
func _loot_cage(w: float, d: float) -> void:
	var c := Vector3(w * 0.36, 0, d * 0.4)
	var size := Vector3(3.6, 2.6, 3.4)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(c + Vector3(sx * size.x * 0.5, size.y * 0.5, sz * size.z * 0.5), Vector3(0.1, size.y, 0.1), kit.metal)
	_box(c + Vector3(0, size.y * 0.5, size.z * 0.5), Vector3(size.x, size.y, 0.04), fence)
	_box(c + Vector3(0, size.y * 0.5, -size.z * 0.5), Vector3(size.x, size.y, 0.04), fence)
	_box(c + Vector3(size.x * 0.5, size.y * 0.5, 0), Vector3(0.04, size.y, size.z), fence)
	_box(c + Vector3(0, size.y, 0), Vector3(size.x, 0.04, size.z), fence, false)
	for k: int in 6:
		var p := Vector3(rng.randf_range(-1.2, 1.2), 0.3 + rng.randf() * 0.5, rng.randf_range(-1.1, 1.1))
		builder.add_box(Transform3D(_xform.basis * Basis(Vector3.UP, rng.randf() * TAU), _point(c + p)),
				Vector3(0.6, 0.6, 0.6) * rng.randf_range(0.6, 1.3), [kit.metal, rust, kit.steel][k % 3] as Material,
				false, true)


## Tablica zleceń z mapą miasta przy prawej ścianie.
func _mission_board(w: float, d: float) -> void:
	var x: float = w * 0.5 - WALL - 0.08
	var z: float = d * 0.78
	_box(Vector3(x, 1.9, z), Vector3(0.1, 2.2, 3.6), wood)
	_box(Vector3(x - 0.06, 1.9, z), Vector3(0.02, 1.8, 3.2), white, false)
	for k: int in 4:
		var a := Vector3(x - 0.08, rng.randf_range(1.2, 2.6), z + rng.randf_range(-1.4, 1.4))
		var b := Vector3(x - 0.08, rng.randf_range(1.2, 2.6), z + rng.randf_range(-1.4, 1.4))
		_beam(a, b, Vector2(0.03, 0.03), cloth)
	_box(Vector3(x - 1.2, 0.45, z), Vector3(1.0, 0.9, 2.2), wood)
	_box(Vector3(x - 1.2, 1.25, z + 0.8), Vector3(0.25, 0.12, 0.25), warm, false)


## Drzwi awaryjne w tylnej ścianie na balkon z drabiną (wyjście na linkę).
func _emergency_exit(w: float, d: float) -> void:
	var x: float = w * 0.3
	var z: float = d
	_box(Vector3(x, -0.15, z + 1.2), Vector3(3.2, 0.3, 2.4), kit.steel)
	_rail(Vector3(x - 1.55, 0, z + 2.35), Vector3(x + 1.55, 0, z + 2.35))
	for s: float in [-1.0, 1.0]:
		_rail(Vector3(x + s * 1.55, 0, z), Vector3(x + s * 1.55, 0, z + 2.4))
	_box(Vector3(x - 1.7, 1.3, z + 0.08), Vector3(0.8, 2.6, 0.08), kit.steel, false)
	_box(Vector3(x, 2.85, z + 0.1), Vector3(0.4, 0.12, 0.12), warm, false)
	kit.ladder(_point(Vector3(x + 1.2, -6.0, z + 2.4)), 6.0, _dir(Vector3.BACK))


func _ceiling(w: float, d: float) -> void:
	for z: float in [d * 0.38, d * 0.68]:
		_beam(Vector3(-w * 0.5 + WALL, HALL_HEIGHT - 0.4, z), Vector3(w * 0.5 - WALL, HALL_HEIGHT - 0.4, z),
				Vector2(0.4, 0.6), kit.steel)
	# Girlandy żarówek nad halą.
	for z: float in [d * 0.3, d * 0.55]:
		var a := Vector3(-w * 0.5 + WALL, 6.2, z)
		var b := Vector3(w * 0.5 - WALL, 6.2, z + 2.0)
		var bulbs: int = 14
		for k: int in bulbs + 1:
			var t: float = float(k) / bulbs
			var p: Vector3 = a.lerp(b, t) + Vector3.DOWN * 1.2 * 4.0 * t * (1.0 - t)
			_box(p, Vector3(0.14, 0.18, 0.14), warm, false)
		kit.sagging_cable(_point(a), _point(b), 1.2)


## Punkt obserwacyjny na dachu: worki z piaskiem, maskująca plandeka, „rura”-antena i zbiorniki.
func _roof_lookout(w: float, d: float) -> void:
	var y: float = HALL_HEIGHT + SLAB
	var c := Vector3(-w * 0.28, y, d * 0.25)
	for k: int in 6:
		var a: float = TAU * k / 6.0
		var spot: Vector3 = c + Vector3(cos(a) * 2.0, 0.45, sin(a) * 2.0)
		builder.add_box(Transform3D(_xform.basis * Basis(Vector3.UP, -a), _point(spot)), Vector3(0.8, 0.9, 1.8), sand)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(c + Vector3(sx * 1.6, 1.2, sz * 1.6), Vector3(0.1, 2.4, 0.1), kit.metal, false)
	_box(c + Vector3(0, 2.45, 0), Vector3(3.6, 0.06, 3.6), tarp, false)
	_box(Vector3(w * 0.3, y + 5.0, d * 0.2), Vector3(0.25, 10.0, 0.25), kit.steel)
	for x: float in [w * 0.25, w * 0.35]:
		builder.add_cylinder(Transform3D(Basis.IDENTITY, _point(Vector3(x, y + 1.0, d * 0.75))), 0.8, 2.0, kit.metal)


func _lights(w: float, d: float, parent: Node3D) -> void:
	for z: float in [d * 0.35, d * 0.7]:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.72, 0.45)
		lamp.light_energy = 1.6
		lamp.omni_range = maxf(w, d) * 0.7
		lamp.shadow_enabled = false
		lamp.position = _point(Vector3(0, HALL_HEIGHT - 2.5, z))
		parent.add_child(lamp)
		_box(Vector3(0, HALL_HEIGHT - 2.2, z), Vector3(0.5, 0.3, 0.5), warm, false)
		_beam(Vector3(0, HALL_HEIGHT - 2.05, z), Vector3(0, HALL_HEIGHT, z), Vector2(0.03, 0.03), kit.cable, false)


# --- pomocnicze ---------------------------------------------------------------------------------

func _point(local: Vector3) -> Vector3:
	return _xform * local


func _dir(local: Vector3) -> Vector3:
	return _xform.basis * local


func _box(local: Vector3, size: Vector3, mat: Material, collide: bool = true) -> void:
	builder.add_box(Transform3D(_xform.basis, _point(local)), size, mat, collide, collide)


func _beam(a: Vector3, b: Vector3, thickness: Vector2, mat: Material, collide: bool = false) -> void:
	builder.add_beam(_point(a), _point(b), thickness, mat, collide, collide)


func _rail(a: Vector3, b: Vector3) -> void:
	_beam(a + Vector3.UP * RooftopKit.RAIL_HEIGHT, b + Vector3.UP * RooftopKit.RAIL_HEIGHT, Vector2(0.08, 0.08),
			kit.metal, true)
	var posts: int = maxi(1, ceili(a.distance_to(b) / 2.0))
	for k: int in posts + 1:
		var p: Vector3 = a.lerp(b, float(k) / posts)
		_beam(p, p + Vector3.UP * RooftopKit.RAIL_HEIGHT, Vector2(0.06, 0.06), kit.metal)


func _plain(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	return mat


func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var mat := _plain(color)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat
