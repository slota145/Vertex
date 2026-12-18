class_name BaseKit
extends RefCounted
## Ukryta baza oporu wewnątrz budynku (koncepty G1–G3). Z zewnątrz budynek wygląda na opuszczony
## (zabite deskami okna, rusztowanie i plandeki przy bramie), a jedyne wygodne wejście to kładka do bramy.
## W środku: punkt kontrolny za bramą, wysoka hala z kolumnami, handlarz w kontenerze, warsztat z robotem
## na podnośniku, stojak z bronią, klatka na łup, tablica zleceń, antresola z pryczami (schody), wyjście
## awaryjne na balkon i punkt obserwacyjny na dachu. Układ lokalny: x wzdłuż ściany z bramą, z w głąb hali.
## Wygląd wg G1/G2/A6: szary beton, posadzka z fugami i plamami, górne okna częściowo otwarte (światło
## dnia), pomarańczowe zasłony, graffiti i banery oporu, piktogramy, żółte linie i taśmy na posadzce,
## skrzynie z atlasu, zacieki pod oknami. Wystrój bez losowań (`CityStyle.spot_hash`), więc rekwizyty
## reszty miasta (wspólny generator `RooftopKit.rng`) zostają na miejscu.

const HALL_HEIGHT: float = 9.0
const SLAB: float = 0.6
const WALL: float = 0.6
const GATE_WIDTH: float = 4.0
const GATE_HEIGHT: float = 3.6
## Plandeka nad bramą (z napisem bazy): wysokość środka i odsunięcie przodu od ściany (m).
const GATE_BANNER_Y: float = 6.0
const GATE_BANNER_OUT: float = 1.58
const MEZZANINE_HEIGHT: float = 4.5
const MEZZANINE_DEPTH: float = 5.0
const DECAL: float = CityStyle.DECAL

var kit: RooftopKit
var builder: CityMeshBuilder
var rng: RandomNumberGenerator
var style: CityStyle
var concrete: Material
var floor_material: Material
## Fasada budynku z zewnątrz (cokół pod halą, strop = dach).
var facade: Material
var wood: Material
var tarp: StandardMaterial3D
var cloth: StandardMaterial3D
var rust: StandardMaterial3D
## Blacha kontenera z UV na licach (`add_atlas_box`).
var container: StandardMaterial3D
var fence: StandardMaterial3D
var sand: StandardMaterial3D
var white: StandardMaterial3D
var warm: StandardMaterial3D
var screen: StandardMaterial3D
var paper: StandardMaterial3D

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


func _init(rooftop: RooftopKit, city_style: CityStyle) -> void:
	kit = rooftop
	builder = rooftop.builder
	rng = rooftop.rng
	style = city_style
	concrete = style.base_concrete
	floor_material = style.base_floor
	facade = style.base_facade
	wood = style.plywood
	tarp = _plain(Color(0.85, 0.85, 0.8))
	GameTextures.apply_tile(tarp, "base/tarp", 3.0)
	# Pomarańczowa tkanina: oliwkowa plandeka × kolor > 1 (fałdy i szwy z tekstury).
	cloth = _plain(Color(1.8, 0.86, 0.46))
	GameTextures.apply_tile(cloth, "base/tarp", 2.0)
	rust = _plain(Color(0.85, 0.8, 0.78))
	GameTextures.apply_tile(rust, "base/container", 2.6)
	container = _plain(Color(0.85, 0.8, 0.78))
	container.albedo_texture = GameTextures.get_texture("base/container.jpg")
	container.normal_enabled = true
	container.normal_texture = GameTextures.get_texture("base/container_n.jpg")
	container.metallic = 0.3
	fence = _plain(Color(0.6, 0.62, 0.64))
	GameTextures.apply_tile(fence, "base/chainlink", 1.5, 0.0)
	fence.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	fence.cull_mode = BaseMaterial3D.CULL_DISABLED
	sand = _plain(Color(0.95, 0.92, 0.86))
	GameTextures.apply_tile(sand, "base/sandbags", 1.6)
	white = _plain(Color(0.88, 0.88, 0.86))
	warm = _glow(Color(1.0, 0.72, 0.4), 2.5)
	screen = _glow(Color(0.2, 0.9, 1.0), 2.0)
	paper = _plain(Color(0.9, 0.87, 0.78))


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

	# Pełny cokół pod halą i strop (z zewnątrz fasada z zabitymi oknami), posadzka hali z betonu.
	var center: Vector3 = box.get_center()
	builder.add_box(Transform3D(Basis.IDENTITY, Vector3(center.x, (box.position.y + floor_y) * 0.5, center.z)),
			Vector3(box.size.x, floor_y - box.position.y, box.size.z), facade)
	_box(Vector3(0, HALL_HEIGHT + SLAB * 0.5, d * 0.5), Vector3(w, SLAB, d), facade)
	var floor_outline := PackedVector2Array()
	for corner: Vector3 in [Vector3(-w * 0.5, 0, 0), Vector3(w * 0.5, 0, 0), Vector3(w * 0.5, 0, d), Vector3(-w * 0.5, 0, d)]:
		var p: Vector3 = _point(corner)
		floor_outline.append(Vector2(p.x, p.z))
	builder.add_polygon(floor_outline, floor_y + InteriorKit.SKIN, true, floor_material)
	builder.add_polygon(floor_outline, floor_y + HALL_HEIGHT - InteriorKit.SKIN, false, concrete)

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
	_dressing(w, d)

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
	var inward: Vector3 = Vector3.BACK if along_x else Vector3(-signf(a.x), 0, 0)
	if along_x and a.z > _depth * 0.5:
		inward = -inward
	for hole: Rect2 in holes:
		if hole.position.y < 0.5:
			continue
		var center: Vector3 = a + dir * hole.get_center().x
		var mid: Vector3 = center + Vector3.UP * hole.get_center().y
		var spot: int = CityStyle.spot_hash(_point(mid))
		var upper: bool = hole.position.y > HALL_HEIGHT * 0.5
		# Górne okna często otwarte (światło dnia, G2), dolne zabite deskami albo płytą z deską na krzyż.
		var open: bool = upper and spot % 5 < 3
		var sheet: bool = not upper and spot % 3 == 0
		if open:
			_window_frame(mid, dir, hole.size)
		elif sheet:
			_box(mid, _across(Vector3(hole.size.x + 0.2, hole.size.y + 0.2, 0.05), along_x), wood)
		var planks: int = 3
		var gap: float = 0.14
		var plank_h: float = (hole.size.y - gap * (planks - 1)) / planks
		for k: int in planks:
			# Losowanie zawsze, także bez deski (kolejność generatora dla rekwizytów reszty miasta).
			var tilt: float = rng.randf_range(-0.06, 0.06)
			if open or (sheet and k > 0):
				continue
			var y: float = hole.position.y + k * (plank_h + gap) + plank_h * 0.5
			var size: Vector3 = _across(Vector3(hole.size.x + 0.3, plank_h, 0.08), along_x)
			var spin := Basis(Vector3.FORWARD, tilt)
			var pos: Vector3 = center + Vector3.UP * y
			if sheet:
				size = _across(Vector3(hole.size.length() + 0.2, 0.22, 0.06), along_x)
				var slant: float = atan2(hole.size.y, hole.size.x) * (1.0 if spot % 2 == 0 else -1.0)
				spin = Basis(Vector3.BACK if along_x else Vector3.RIGHT, slant + tilt)
				pos = mid - inward * 0.06
			builder.add_box(Transform3D(_xform.basis * spin, _point(pos)), size, wood)
		if rng.randf() < 0.35:
			# Pomarańczowa zasłona od środka, zwisa z góry okna.
			var drop: float = hole.size.y * (0.6 if open else 0.85) + 0.3
			var curtain: Vector3 = _across(Vector3(hole.size.x + 0.5, drop, 0.03), along_x)
			_box(center + inward * 0.36 + Vector3.UP * (hole.end.y + 0.3 - drop * 0.5), curtain, cloth, false)
		# Zacieki pod oknem, od środka i z zewnątrz.
		if spot % 4 != 1:
			var cell: Rect2 = CityStyle.atlas_cell(CityStyle.GRIME_LONG_DRIPS if spot % 2 == 0 else CityStyle.GRIME_DRIPS,
					CityStyle.GRIME_CELLS)
			var stain := Vector2(hole.size.x * 0.9, 1.1)
			var below: Vector3 = center + Vector3.UP * (hole.position.y - stain.y * 0.5 + 0.05)
			_decal(below + inward * WALL * 0.5, inward, stain, style.grime, cell)
			_decal(below - inward * WALL * 0.5, -inward, stain, style.grime, cell)


## Rama otwartego okna: obramowanie, słupek i ślemię (bez kolizji). `mid` = środek otworu, `along` = wzdłuż ściany.
func _window_frame(mid: Vector3, along: Vector3, size: Vector2) -> void:
	var hw: float = size.x * 0.5
	var hh: float = size.y * 0.5
	var t: float = 0.07
	for s: float in [-1.0, 1.0]:
		var side: Vector3 = mid + along * s * (hw - t * 0.5)
		_beam(side + Vector3.DOWN * hh, side + Vector3.UP * hh, Vector2(t, t), kit.metal)
		var rail: Vector3 = mid + Vector3.UP * s * (hh - t * 0.5)
		_beam(rail - along * hw, rail + along * hw, Vector2(t, t), kit.metal)
	_beam(mid + Vector3.DOWN * hh, mid + Vector3.UP * hh, Vector2(0.05, 0.05), kit.metal)
	var transom: Vector3 = mid + Vector3.UP * hh * 0.4
	_beam(transom - along * hw, transom + along * hw, Vector2(0.05, 0.05), kit.metal)


## Rozmiar pudełka leżącego w ścianie: x wzdłuż ściany, z w poprzek (dla ścian wzdłuż z zamienione).
func _across(size: Vector3, along_x: bool) -> Vector3:
	return size if along_x else Vector3(size.z, size.y, size.x)


# --- brama i wejście ----------------------------------------------------------------------------

## Z zewnątrz: rozsunięte skrzydła bramy, rusztowanie, plandeki i siatka maskująca, kamera, znak oporu.
func _gate_outside(w: float) -> void:
	for s: float in [-1.0, 1.0]:
		_box(Vector3(s * (GATE_WIDTH * 0.5 + 1.15), GATE_HEIGHT * 0.5, -0.12), Vector3(2.2, GATE_HEIGHT, 0.12),
				kit.metal)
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
	_box(Vector3(0, GATE_BANNER_Y, -1.5), Vector3(GATE_WIDTH + 5.0, 2.2, 0.05), tarp, false)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(s * (GATE_WIDTH * 0.5 + 1.5), 3.4, -1.5), Vector3(2.0, 2.6, 0.05), tarp, false)
	builder.add_box(Transform3D(_xform.basis * Basis(Vector3.RIGHT, 0.5), _point(Vector3(0, 4.4, -0.8))),
			Vector3(GATE_WIDTH + 1.0, 0.04, 1.8), tarp, false, false)
	# Kamera owinięta szmatą, znak oporu na ścianie i kable spływające z dachu (G1).
	_box(Vector3(-GATE_WIDTH * 0.5 - 0.6, GATE_HEIGHT + 0.6, -0.3), Vector3(0.5, 0.3, 0.6), kit.dark, false)
	_graffiti(Vector3(GATE_WIDTH * 0.5 + 3.5, 4.1, 0.0), Vector3.FORWARD, 1.5, CityStyle.GRAFFITI_FIST)
	var top: float = HALL_HEIGHT + SLAB
	kit.sagging_cable(_point(Vector3(-7.5, top, -0.15)), _point(Vector3(-GATE_WIDTH * 0.5 - 0.6, GATE_HEIGHT + 0.8, -0.3)),
			0.9)
	kit.sagging_cable(_point(Vector3(6.0, top, -0.15)), _point(Vector3(0.6, GATE_HEIGHT + 0.3, -0.3)), 1.2)
	kit.sagging_cable(_point(Vector3(-10.0, top - 0.3, -0.1)), _point(Vector3(9.0, top - 0.2, -0.1)), 2.2)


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
	_box(Vector3((x0 + x1) * 0.5, y - 0.15, (z0 + z1) * 0.5), Vector3(x1 - x0, 0.3, z1 - z0), concrete)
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
	# Ściany i dach kontenera z UV na licach (tekstura z napisami nie odbija się lustrzanie).
	for s: float in [-1.0, 1.0]:
		builder.add_atlas_box(Transform3D(_xform.basis, _point(Vector3(x_wall + depth * 0.5, h * 0.5, z + s * length * 0.5))),
				Vector3(depth, h, 0.12), container, Rect2(0, 0, depth / 2.6, h / 2.6))
	builder.add_atlas_box(Transform3D(_xform.basis, _point(Vector3(x_wall + depth * 0.5, h + 0.06, z))),
			Vector3(depth + 0.2, 0.12, length + 0.2), container, Rect2(0, 0, (depth + 0.2) / 2.6, (length + 0.2) / 2.6))
	_box(Vector3(x_wall + 0.3, 1.2, z), Vector3(0.5, 2.4, length - 0.4), kit.steel)
	# Półki z pudłami, neon nad ladą.
	var cells: Array[int] = [CityStyle.CRATE_MILITARY, CityStyle.CRATE_WHITE_HANDLE, CityStyle.CRATE_WOOD]
	for k: int in 3:
		var shelf_y: float = 0.45 + k * 0.7
		_box(Vector3(x_wall + 0.35, shelf_y, z - 1.4), Vector3(0.5, 0.04, 2.0), kit.metal, false)
		for n: int in 3:
			_crate(Vector3(x_wall + 0.35, shelf_y + 0.17, z - 2.05 + n * 0.62), Vector3(0.42, 0.3, 0.5),
					cells[(k + n) % 3], 0.0, false)
	_box(Vector3(x_wall + depth + 0.04, h - 0.35, z), Vector3(0.06, 0.26, 2.0), kit.dark, false)
	_box(Vector3(x_wall + depth + 0.08, h - 0.35, z), Vector3(0.03, 0.12, 1.7), style.lamp_warm, false)
	# Skrzynie przed kontenerem i na jego dachu.
	_crate(Vector3(x_wall + depth + 0.6, 0.35, z + length * 0.5 + 0.6), Vector3(1.0, 0.7, 0.7), CityStyle.CRATE_MILITARY)
	_crate(Vector3(x_wall + depth + 0.55, 0.95, z + length * 0.5 + 0.6), Vector3(0.8, 0.5, 0.6),
			CityStyle.CRATE_WHITE_HANDLE, 0.2, false)
	_crate(Vector3(x_wall + depth + 0.5, 0.3, z - length * 0.5 - 0.5), Vector3(0.9, 0.6, 0.6), CityStyle.CRATE_WOOD)
	_crate(Vector3(x_wall + 1.0, h + 0.57, z - 1.6), Vector3(1.1, 0.9, 0.9), CityStyle.CRATE_MILITARY, 0.15, false)
	_crate(Vector3(x_wall + 1.2, h + 0.47, z + 1.2), Vector3(0.9, 0.7, 1.2), CityStyle.CRATE_WOOD, -0.1, false)
	merchant_position = _point(Vector3(x_wall + 1.0, 0, z))
	var front: Vector3 = _dir(Vector3.RIGHT)
	merchant_yaw = atan2(-front.z, front.x)


## Warsztat: stoły, robot na podnośniku, monitory i stojak z bronią przy tylnej ścianie.
func _workshop(w: float, d: float) -> void:
	var x: float = w * 0.18
	var z: float = d * 0.6
	_box(Vector3(x, 0.42, z), Vector3(3.0, 0.84, 1.0), kit.metal)
	_box(Vector3(x, 0.88, z), Vector3(3.2, 0.08, 1.2), wood)
	_box(Vector3(x - 0.8, 1.2, z - 0.3), Vector3(0.7, 0.45, 0.05), screen, false)
	_box(Vector3(x + 0.2, 1.2, z - 0.3), Vector3(0.7, 0.45, 0.05), screen, false)
	# Podnośnik nożycowy (kolizja: cała bryła) z przejętym robotem-strażnikiem; lewe ramię leży na stole.
	var lift := Vector3(x, 0, z - 2.4)
	builder.add_collision_box(Transform3D(_xform.basis, _point(lift + Vector3(0, 0.35, 0))), Vector3(1.8, 0.7, 1.2))
	_box(lift + Vector3(0, 0.06, 0), Vector3(1.8, 0.12, 1.2), kit.metal, false)
	_box(lift + Vector3(0, 0.65, 0), Vector3(1.8, 0.1, 1.2), style.grating, false)
	for s: float in [-0.5, 0.5]:
		_beam(lift + Vector3(-0.8, 0.12, s), lift + Vector3(0.8, 0.6, s), Vector2(0.07, 0.07), style.crane_paint)
		_beam(lift + Vector3(-0.8, 0.6, s), lift + Vector3(0.8, 0.12, s), Vector2(0.07, 0.07), style.crane_paint)
	var robot: Node3D = _load_model("res://assets/models/enemies/guard.glb")
	if robot != null:
		var eyes := {"glow": _glow(Color(0.2, 0.9, 1.0), 0.4), "body": style.robot_armor, "dark": kit.dark}
		# Wyłączony: głowa opadła na pierś, prawe ramię (bez karabinu) lekko wysunięte.
		_bend(robot, "head", 0.5)
		_bend(robot, "arm_r", 0.15)
		builder.add_model(robot, Transform3D(_xform.basis * Basis(Vector3.UP, PI * 0.85), _point(lift + Vector3.UP * 0.7)),
				eyes, ["rifle", "arm_l"] as Array[String])
		var arm: Node3D = robot.find_child("arm_l", false, false) as Node3D
		if arm != null:
			builder.add_model(arm, Transform3D(_xform.basis * Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.UP, 0.4),
					_point(Vector3(x + 0.5, 1.0, z + 0.1))), eyes)
		robot.free()
	else:
		_box(lift + Vector3(0, 1.3, 0), Vector3(0.7, 1.0, 0.45), white)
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
	var cells: Array[int] = [CityStyle.CRATE_MILITARY, CityStyle.CRATE_WOOD, CityStyle.CRATE_WHITE]
	for k: int in 6:
		var p := Vector3(rng.randf_range(-1.2, 1.2), 0.3 + rng.randf() * 0.5, rng.randf_range(-1.1, 1.1))
		var xform := Transform3D(_xform.basis * Basis(Vector3.UP, rng.randf() * TAU), _point(c + p))
		var box: Vector3 = Vector3(0.6, 0.6, 0.6) * rng.randf_range(0.6, 1.3)
		if k % 2 == 1:
			builder.add_atlas_box(xform, box, style.crates, CityStyle.atlas_cell(cells[k % 3], CityStyle.CRATE_CELLS,
					0.004), false)
		else:
			builder.add_box(xform, box, [kit.metal, rust, kit.steel][k % 3] as Material, false, true)


## Tablica zleceń z mapą miasta przy prawej ścianie, biurko z lampką.
func _mission_board(w: float, d: float) -> void:
	var x: float = w * 0.5 - WALL - 0.08
	var z: float = d * 0.78
	_box(Vector3(x, 1.9, z), Vector3(0.1, 2.3, 3.8), wood)
	_decal(Vector3(x - 0.05, 1.9, z), Vector3.LEFT, Vector2(3.6, 2.025), style.mission_board, Rect2(0, 0, 1, 1))
	# Losowania dawnych nitek na tablicy zostają (kolejność generatora dla rekwizytów reszty miasta).
	for k: int in 16:
		rng.randf()
	_box(Vector3(x - 1.2, 0.42, z), Vector3(0.9, 0.84, 2.0), kit.metal)
	_box(Vector3(x - 1.2, 0.88, z), Vector3(1.0, 0.08, 2.2), wood)
	_box(Vector3(x - 1.2, 1.25, z + 0.8), Vector3(0.25, 0.12, 0.25), warm, false)
	_box(Vector3(x - 1.25, 0.93, z - 0.3), Vector3(0.3, 0.01, 0.42), paper, false)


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
	# Rury pod stropem wzdłuż bocznych ścian, kable zwisające między belkami.
	var along := Basis(Vector3.RIGHT, PI * 0.5)
	for s: float in [-1.0, 1.0]:
		var x: float = s * (w * 0.5 - WALL - 0.35)
		builder.add_cylinder(Transform3D(_xform.basis * along, _point(Vector3(x, HALL_HEIGHT - 0.95, d * 0.5))), 0.13,
				d - 2.0 * WALL, kit.metal, false)
		builder.add_cylinder(Transform3D(_xform.basis * along, _point(Vector3(x - s * 0.35, HALL_HEIGHT - 0.8, d * 0.5))),
				0.07, d - 2.0 * WALL, kit.steel, false)
	for k: int in 3:
		var x: float = (k - 1) * w * 0.28
		kit.sagging_cable(_point(Vector3(x - 1.0, HALL_HEIGHT - 0.75, d * 0.38)),
				_point(Vector3(x + 1.5, HALL_HEIGHT - 0.75, d * 0.68)), 1.0 + k * 0.4)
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
		_omni(parent, Vector3(0, HALL_HEIGHT - 2.5, z), Color(1.0, 0.72, 0.45), 1.6, maxf(w, d) * 0.7)
		_lamp(Vector3(0, HALL_HEIGHT - 2.2, z))
	# Ciepłe plamy światła: lampa nad warsztatem, neon handlarza, lampka przy tablicy zleceń.
	_lamp(Vector3(w * 0.18, 3.6, d * 0.6 - 1.0))
	_omni(parent, Vector3(w * 0.18, 3.2, d * 0.6 - 1.0), Color(1.0, 0.78, 0.5), 1.3, 7.0)
	_omni(parent, Vector3(-w * 0.5 + WALL + 3.4, 2.3, d * 0.42), Color(1.0, 0.55, 0.25), 0.9, 6.0)
	_omni(parent, Vector3(w * 0.5 - WALL - 1.4, 1.8, d * 0.78 + 0.8), Color(1.0, 0.75, 0.45), 0.8, 4.5)


## Lampa wisząca na kablu od stropu: ciemny klosz i świecąca żarówka pod nim.
func _lamp(local: Vector3) -> void:
	_box(local, Vector3(0.7, 0.22, 0.7), kit.dark, false)
	_box(local + Vector3.DOWN * 0.17, Vector3(0.34, 0.12, 0.34), warm, false)
	_beam(local + Vector3.UP * 0.11, Vector3(local.x, HALL_HEIGHT, local.z), Vector2(0.03, 0.03), kit.cable, false)


func _omni(parent: Node3D, local: Vector3, color: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.shadow_enabled = false
	lamp.position = _point(local)
	parent.add_child(lamp)


# --- wystrój (bez losowań) ----------------------------------------------------------------------

## Graffiti i banery oporu, tabliczki z piktogramami, taśmy i linie na posadzce, plamy, skrzynie.
func _dressing(w: float, d: float) -> void:
	var half: float = w * 0.5 - WALL
	# Graffiti w pełnym pasie ścian między rzędami okien (2,8–5,4 m) i małe znaki na kolumnach.
	_graffiti(Vector3(-w * 0.3, 4.1, WALL), Vector3.BACK, 2.3, CityStyle.GRAFFITI_FIST)
	_graffiti(Vector3(w * 0.33, 4.0, WALL), Vector3.BACK, 1.5, CityStyle.GRAFFITI_ARROWS)
	_graffiti(Vector3(-half, 4.2, d * 0.42), Vector3.RIGHT, 2.0, CityStyle.GRAFFITI_HOOD)
	_graffiti(Vector3(-half, 4.0, d * 0.64), Vector3.RIGHT, 2.2, CityStyle.GRAFFITI_TAG)
	_graffiti(Vector3(half, 4.1, d * 0.3), Vector3.LEFT, 2.0, CityStyle.GRAFFITI_ANTI_CORP)
	_graffiti(Vector3(half, 4.0, d * 0.55), Vector3.LEFT, 1.4, CityStyle.GRAFFITI_TARGET)
	_graffiti(Vector3(half, 3.6, d * 0.78 + 2.5), Vector3.LEFT, 1.1, CityStyle.GRAFFITI_TALLY)
	_graffiti(Vector3(w * 0.4, 3.9, d - WALL), Vector3.FORWARD, 1.8, CityStyle.GRAFFITI_HOOK)
	_graffiti(Vector3(-w * 0.25, 2.2, d * 0.38 - 0.4), Vector3.FORWARD, 0.75, CityStyle.GRAFFITI_TARGET)
	_graffiti(Vector3(w * 0.25, 2.0, d * 0.68 - 0.4), Vector3.FORWARD, 0.75, CityStyle.GRAFFITI_TALLY)
	# Banery oporu zwisające z belek stropu, pięść z obu stron.
	for spot: Vector2 in [Vector2(-w * 0.13, d * 0.38), Vector2(w * 0.12, d * 0.68)]:
		var size := Vector2(1.5, 3.2)
		var center := Vector3(spot.x, HALL_HEIGHT - 0.7 - size.y * 0.5, spot.y)
		_decal(center, Vector3.FORWARD, size, style.banner, Rect2(0, 0, 0.55, 1.2))
		for side: Vector3 in [Vector3.FORWARD, Vector3.BACK]:
			_graffiti(center + side * DECAL + Vector3.UP * 0.5, side, 1.2, CityStyle.GRAFFITI_FIST)
	# Tabliczki: wyjście nad drzwiami awaryjnymi, apteczka przy pryczach, napięcie przy warsztacie,
	# oko i pięść na przegrodzie punktu kontrolnego.
	_sign(Vector3(w * 0.3, 3.1, d - WALL), Vector3.FORWARD, 0.6, CityStyle.PICTO_EXIT)
	_sign(Vector3(-7.3, MEZZANINE_HEIGHT + 2.0, d - WALL), Vector3.FORWARD, 0.5, CityStyle.PICTO_MEDIC)
	_sign(Vector3(w * 0.25 - 0.4, 1.8, d * 0.68), Vector3.LEFT, 0.45, CityStyle.PICTO_VOLTAGE)
	_sign(Vector3(-3.8, 2.2, 5.0), Vector3.FORWARD, 0.5, CityStyle.PICTO_EYE)
	_sign(Vector3(3.8, 2.2, 5.0), Vector3.FORWARD, 0.5, CityStyle.PICTO_FIST)
	# Taśmy ostrzegawcze za bramą i w przejściu punktu kontrolnego, linie przejścia i pole warsztatu.
	_floor_decal(Vector3(0, 0, WALL + 0.3), Vector2(GATE_WIDTH, 0.3), style.trim,
			CityStyle.trim_uv(CityStyle.TRIM_HAZARD_ORANGE, GATE_WIDTH))
	_floor_decal(Vector3(0, 0, 4.6), Vector2(4.4, 0.35), style.trim, CityStyle.trim_uv(CityStyle.TRIM_HAZARD_YELLOW, 4.4))
	for s: float in [-1.0, 1.0]:
		_floor_line(Vector3(s * 2.1, 0, 6.0), Vector3(s * 2.1, 0, d * 0.5))
	var shop := Rect2(w * 0.18 - 2.9, d * 0.6 - 3.8, 5.8, 5.2)
	var corners: Array[Vector3] = [Vector3(shop.position.x, 0, shop.position.y), Vector3(shop.end.x, 0, shop.position.y),
			Vector3(shop.end.x, 0, shop.end.y), Vector3(shop.position.x, 0, shop.end.y)]
	for k: int in 4:
		_floor_line(corners[k], corners[(k + 1) % 4])
	# Plamy oleju i sadzy na posadzce.
	var stains: Array[Vector4] = [Vector4(w * 0.18 + 0.5, d * 0.6 - 2.2, 2.0, CityStyle.GRIME_SPLATTER),
			Vector4(w * 0.18 - 1.6, d * 0.6 - 0.2, 1.4, CityStyle.GRIME_SOOT),
			Vector4(-half + 3.6, d * 0.42 + 1.8, 1.6, CityStyle.GRIME_SPLATTER),
			Vector4(-1.4, d * 0.3, 2.4, CityStyle.GRIME_SOOT), Vector4(w * 0.36, d * 0.4 + 2.4, 1.5, CityStyle.GRIME_BLOB)]
	for stain: Vector4 in stains:
		_floor_decal(Vector3(stain.x, 0, stain.y), Vector2(stain.z, stain.z), style.grime,
				CityStyle.atlas_cell(int(stain.w), CityStyle.GRIME_CELLS), stain.x + stain.y)
	# Skrzynie: pod antresolą, przy punkcie kontrolnym i przy warsztacie.
	var x0: float = -half
	_crate(Vector3(x0 + 1.0, 0.6, d - WALL - 0.8), Vector3(1.2, 1.2, 1.2), CityStyle.CRATE_MILITARY)
	_crate(Vector3(x0 + 1.0, 1.6, d - WALL - 0.8), Vector3(1.0, 0.8, 1.0), CityStyle.CRATE_WOOD, 0.3, false)
	_crate(Vector3(x0 + 2.4, 0.45, d - WALL - 0.7), Vector3(1.2, 0.9, 1.0), CityStyle.CRATE_WOOD, -0.1)
	_crate(Vector3(x0 + 5.2, 0.4, d - WALL - 0.6), Vector3(1.4, 0.8, 0.9), CityStyle.CRATE_WHITE_HANDLE)
	_crate(Vector3(-5.0, 0.4, 2.4), Vector3(0.9, 0.8, 0.8), CityStyle.CRATE_MILITARY, 0.2)
	_crate(Vector3(-5.1, 1.1, 2.4), Vector3(0.7, 0.6, 0.6), CityStyle.CRATE_WHITE, -0.15, false)
	_crate(Vector3(w * 0.18 + 2.3, 0.35, d * 0.6 + 0.3), Vector3(0.8, 0.7, 0.6), CityStyle.CRATE_MILITARY, 0.1)


# --- pomocnicze ---------------------------------------------------------------------------------

func _point(local: Vector3) -> Vector3:
	return _xform * local


func _dir(local: Vector3) -> Vector3:
	return _xform.basis * local


func _box(local: Vector3, size: Vector3, mat: Material, collide: bool = true) -> void:
	builder.add_box(Transform3D(_xform.basis, _point(local)), size, mat, collide, collide)


## Pochyla człon modelu `node_name` w przód (przód modelu = -Z) o `angle` (rad) wokół jego stawu.
func _bend(model: Node3D, node_name: String, angle: float) -> void:
	var node: Node3D = model.find_child(node_name, false, false) as Node3D
	if node != null:
		node.transform.basis = node.transform.basis * Basis(Vector3.RIGHT, -angle)


## Instancja modelu .glb (do przeniesienia siatek przez `builder.add_model`; potem `free()`).
func _load_model(path: String) -> Node3D:
	var scene: PackedScene = load(path) as PackedScene
	return scene.instantiate() as Node3D if scene != null else null


## Naklejka na licu: `local` = punkt na licu, `normal` = lokalna normalna lica (od lica na zewnątrz).
func _decal(local: Vector3, normal: Vector3, size: Vector2, mat: Material, uv: Rect2) -> void:
	var n: Vector3 = _dir(normal)
	builder.add_quad(_point(local) + n * DECAL, Vector3.UP.cross(n).normalized(), Vector3.UP, size, mat, uv)


func _graffiti(local: Vector3, normal: Vector3, size: float, cell: int) -> void:
	_decal(local, normal, Vector2(size, size), style.graffiti, CityStyle.atlas_cell(cell, CityStyle.GRAFFITI_CELLS, 0.004))


## Tabliczka z piktogramem (komórka atlasu ma własne ciemne tło).
func _sign(local: Vector3, normal: Vector3, size: float, cell: int) -> void:
	_decal(local, normal, Vector2(size, size), style.pictograms,
			CityStyle.atlas_cell(cell, CityStyle.PICTOGRAM_CELLS, 0.008))


## Prostokąt na posadzce hali: środek `local` (y = 0), `size` = (wzdłuż lokalnego x, wzdłuż z), obrót `yaw`.
func _floor_decal(local: Vector3, size: Vector2, mat: Material, uv: Rect2, yaw: float = 0.0) -> void:
	var b: Basis = _xform.basis * Basis(Vector3.UP, yaw)
	builder.add_quad(_point(local) + Vector3.UP * (InteriorKit.SKIN + DECAL), b.x, -b.z, size, mat, uv)


## Żółta linia namalowana na posadzce od `a` do `b` (lokalnie, y = 0).
func _floor_line(a: Vector3, b: Vector3, width: float = 0.1) -> void:
	var dir: Vector3 = b - a
	var length: float = dir.length() + width
	_floor_decal((a + b) * 0.5, Vector2(length, width), style.floor_paint, Rect2(Vector2.ZERO, Vector2(length, width)),
			atan2(-dir.z, dir.x))


## Skrzynia z atlasu `interior/crates` (`local` = środek), obrót `yaw` wokół pionu.
func _crate(local: Vector3, size: Vector3, cell: int, yaw: float = 0.0, collide: bool = true) -> void:
	builder.add_atlas_box(Transform3D(_xform.basis * Basis(Vector3.UP, yaw), _point(local)), size, style.crates,
			CityStyle.atlas_cell(cell, CityStyle.CRATE_CELLS, 0.004), collide)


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
