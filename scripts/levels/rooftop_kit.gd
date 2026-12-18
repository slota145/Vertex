class_name RooftopKit
extends RefCounted
## Klocki „średniego poziomu” miasta wg konceptów A3 (dachy i kładki) i D1 (kit budynków):
## kładki kratownicowe, attyki z przerwami na kładki, rekwizyty dachów jako zasłony
## (zbiorniki na wodę, klimatyzatory, wyjścia z klatek, rury, skrzynie), wystające belki,
## zwisające kable i dźwigi. Wszystko idzie przez `CityMeshBuilder`.

## Krawędzie dachu: indeksy w `gaps`.
enum Edge { MIN_X, MAX_X, MIN_Z, MAX_Z }
## Rodzaje kładek (koncept F3).
enum Style { TRUSS, CORRIDOR, PIPES, SUSPENSION, BOOM }

const WALKWAY_WIDTH: float = 3.0
const DECK_THICKNESS: float = 0.25
const RAIL_HEIGHT: float = 1.1
const PARAPET_HEIGHT: float = 1.0
const PARAPET_THICKNESS: float = 0.3
## Czapa attyki: wysokość i wysunięcie poza lico (m).
const CAP_HEIGHT: float = 0.1
const CAP_OVERHANG: float = 0.06
## Wolny pas przy krawędzi dachu (attyka + zapas), w którym nie stawiamy rekwizytów.
const EDGE_MARGIN: float = 0.7
## Nachylenie schodów (wysokość / długość), ok. 35°.
const STAIR_SLOPE: float = 0.7

var builder: CityMeshBuilder
var style: CityStyle
var concrete: Material
var metal: Material
var steel: Material
var grating: Material
var machinery: Material
var crane_paint: Material
var dark: Material
var lamp: Material
var cable: Material
var glass: Material
var lamp_cyan: Material
var rng: RandomNumberGenerator


func _init(target: CityMeshBuilder, random: RandomNumberGenerator, city_style: CityStyle) -> void:
	builder = target
	rng = random
	style = city_style
	concrete = style.concrete
	metal = style.metal
	steel = style.steel
	grating = style.grating
	machinery = style.machinery
	lamp = style.lamp_warm
	crane_paint = style.crane_paint
	dark = style.dark
	cable = style.cable
	glass = style.glass
	lamp_cyan = style.lamp_cyan


## Poziomy pomost kładki od `start` do `end` (punkty na osi pomostu, na jego wierzchu; wysokość z `start`).
## Różnicę wysokości pokonują schody na dachu (`stairs`), nie pochylnia.
func walkway(start: Vector3, end: Vector3, width: float = WALKWAY_WIDTH, style: Style = Style.TRUSS) -> void:
	end.y = start.y
	match style:
		Style.CORRIDOR:
			_corridor(start, end, width)
		Style.PIPES:
			_truss(start, end, width, metal)
			_pipe_bundle(start, end, width)
		Style.SUSPENSION:
			_suspension(start, end, width)
		Style.BOOM:
			_truss(start, end, width - 0.6, crane_paint)
		_:
			_truss(start, end, width, metal)


## Schody z krawędzi dachu w głąb (`inward`) o `rise` metrów w dół: `top` to punkt na krawędzi na wysokości
## pomostu. Stopnie mają kolizję, a po linii ich nosków biegnie niewidoczna pochylnia (gracz wchodzi płynnie).
## Zwraca prostokąt (xz) zajęty na dachu.
func stairs(top: Vector3, inward: Vector3, rise: float, width: float, mat: Material = null,
		rails: bool = true) -> Rect2:
	var material: Material = concrete if mat == null else mat
	var steps: int = maxi(1, ceili(rise / 0.25))
	var step_h: float = rise / steps
	var step_d: float = step_h / STAIR_SLOPE
	var base_y: float = top.y - rise
	var flat_top := Vector3(top.x, base_y, top.z)
	for k: int in steps:
		var h: float = rise - k * step_h
		var center: Vector3 = flat_top + inward * (k + 0.5) * step_d + Vector3.UP * h * 0.5
		builder.add_box(Transform3D(Basis.IDENTITY, center), _across(inward, width, step_d, h), material)
	# Pochylnia po noskach: od nosa najwyższego stopnia do dachu o stopień za ostatnim.
	var ramp_a: Vector3 = flat_top + inward * step_d + Vector3.UP * rise
	var ramp_b: Vector3 = flat_top + inward * (steps + 1) * step_d
	var xform: Transform3D = CityMeshBuilder.beam_transform(ramp_a, ramp_b)
	builder.add_collision_box(Transform3D(xform.basis, xform.origin - xform.basis.y * 0.05),
			Vector3(width, 0.1, ramp_a.distance_to(ramp_b)))
	# Poręcze po obu stronach.
	var side := Vector3(inward.z, 0.0, inward.x).abs()
	for s: float in ([-1.0, 1.0] if rails else []):
		var offset: Vector3 = side * s * (width * 0.5 - 0.05)
		var rail_a: Vector3 = flat_top + offset + Vector3.UP * (rise + RAIL_HEIGHT)
		var rail_b: Vector3 = flat_top + offset + inward * (steps + 1) * step_d + Vector3.UP * RAIL_HEIGHT
		builder.add_beam(rail_a, rail_b, Vector2(0.08, 0.08), metal)
		builder.add_beam(rail_b, rail_b + Vector3.DOWN * RAIL_HEIGHT, Vector2(0.08, 0.08), metal, false)
		builder.add_beam(rail_a + inward * step_d, rail_a + inward * step_d + Vector3.DOWN * RAIL_HEIGHT,
				Vector2(0.08, 0.08), metal, false)
	return RoofArea.rect_inward(top, inward, (steps + 1) * step_d, width + 0.4)


## Długość schodów o wysokości `rise` (z krawędzi w głąb dachu).
static func stairs_run(rise: float) -> float:
	var steps: int = maxi(1, ceili(rise / 0.25))
	return (steps + 1) * rise / steps / STAIR_SLOPE


## Drabina (tylko wygląd): dwa pionowe pręty i szczeble przy ścianie, `facing` = na zewnątrz ściany.
func ladder(bottom: Vector3, height: float, facing: Vector3) -> void:
	var side := Vector3(facing.z, 0.0, facing.x).abs() * 0.25
	var out: Vector3 = facing * 0.15
	for s: float in [-1.0, 1.0]:
		builder.add_beam(bottom + out + side * s, bottom + out + side * s + Vector3.UP * (height + 0.9),
				Vector2(0.06, 0.06), metal, false, false)
	for k: int in int(height / 0.35):
		var y: float = 0.3 + k * 0.35
		builder.add_beam(bottom + out - side + Vector3.UP * y, bottom + out + side + Vector3.UP * y,
				Vector2(0.04, 0.04), metal, false, false)


func _truss(start: Vector3, end: Vector3, width: float, frame: Material) -> void:
	var xform: Transform3D = CityMeshBuilder.beam_transform(start, end)
	var length: float = start.distance_to(end)
	var side: Vector3 = xform.basis.x
	builder.add_box(Transform3D(xform.basis, xform.origin + Vector3.DOWN * DECK_THICKNESS * 0.5),
			Vector3(width, DECK_THICKNESS, length), grating)
	var posts: int = maxi(1, ceili(length / 3.0))
	for s: float in [-1.0, 1.0]:
		var edge: Vector3 = side * s * (width * 0.5 - 0.06)
		var top_a: Vector3 = start + edge + Vector3.UP * RAIL_HEIGHT
		var top_b: Vector3 = end + edge + Vector3.UP * RAIL_HEIGHT
		# Pas górny: barierka i punkt zaczepienia.
		builder.add_beam(top_a, top_b, Vector2(0.14, 0.14), frame)
		builder.add_beam(start + edge + Vector3.UP * 0.5, end + edge + Vector3.UP * 0.5, Vector2(0.07, 0.07),
				frame, true, false)
		# Pas dolny pod pomostem.
		var low: Vector3 = Vector3.DOWN * 0.7
		builder.add_beam(start + edge + low, end + edge + low, Vector2(0.16, 0.2), steel, false)
		for k: int in posts + 1:
			var p: Vector3 = start.lerp(end, float(k) / posts) + edge
			builder.add_beam(p + low, p + Vector3.UP * RAIL_HEIGHT, Vector2(0.1, 0.1), frame, false)
			if k < posts:
				var q: Vector3 = start.lerp(end, float(k + 1) / posts) + edge
				# Krzyżulce „N” jak w kratownicy z konceptu.
				if k % 2 == 0:
					builder.add_beam(p + low, q + Vector3.UP * RAIL_HEIGHT, Vector2(0.08, 0.08), frame, false)
				else:
					builder.add_beam(p + Vector3.UP * RAIL_HEIGHT, q + low, Vector2(0.08, 0.08), frame, false)


## Zadaszony korytarz: niski murek, szyby i dach (F3: „enclosed corridor”).
func _corridor(start: Vector3, end: Vector3, width: float) -> void:
	var xform: Transform3D = CityMeshBuilder.beam_transform(start, end)
	var length: float = start.distance_to(end)
	var basis: Basis = xform.basis
	var mid: Vector3 = xform.origin
	builder.add_box(Transform3D(basis, mid + Vector3.DOWN * 0.2), Vector3(width, 0.4, length), concrete)
	builder.add_box(Transform3D(basis, mid + Vector3.UP * 2.95), Vector3(width + 0.3, 0.3, length), concrete)
	for s: float in [-1.0, 1.0]:
		var side: Vector3 = basis.x * s * (width * 0.5 - 0.1)
		builder.add_box(Transform3D(basis, mid + side + Vector3.UP * 0.5), Vector3(0.2, 1.0, length), concrete)
		builder.add_box(Transform3D(basis, mid + side + Vector3.UP * 1.9), Vector3(0.06, 1.8, length), glass)
		builder.add_box(Transform3D(basis, mid + side + Vector3.UP * 1.05), Vector3(0.24, 0.1, length), lamp_cyan,
				false, false)
		var frames: int = maxi(1, ceili(length / 3.5))
		for k: int in frames + 1:
			var p: Vector3 = start.lerp(end, float(k) / frames) + side
			builder.add_box(Transform3D(basis, p + Vector3.UP * 1.9), Vector3(0.22, 1.8, 0.22), steel, false)


## Wiązka rur nad pomostem na bramkach (punkty zaczepienia nad głową).
func _pipe_bundle(start: Vector3, end: Vector3, width: float) -> void:
	var xform: Transform3D = CityMeshBuilder.beam_transform(start, end)
	var side: Vector3 = xform.basis.x
	var length: float = start.distance_to(end)
	for k: int in 3:
		var offset: Vector3 = side * (k - 1) * 0.6 + Vector3.UP * (2.9 + (k % 2) * 0.25)
		builder.add_beam(start + offset, end + offset, Vector2(0.45, 0.45), steel)
	var frames: int = maxi(1, ceili(length / 4.0))
	for k: int in frames + 1:
		var p: Vector3 = start.lerp(end, float(k) / frames)
		for s: float in [-1.0, 1.0]:
			var post: Vector3 = p + side * s * (width * 0.5 - 0.06)
			builder.add_beam(post, post + Vector3.UP * 3.4, Vector2(0.12, 0.12), metal, false)
		builder.add_beam(p - side * (width * 0.5) + Vector3.UP * 3.4, p + side * (width * 0.5) + Vector3.UP * 3.4,
				Vector2(0.14, 0.14), metal, false)


## Most wiszący: pylony na końcach, zwisające liny nośne i wieszaki.
func _suspension(start: Vector3, end: Vector3, width: float) -> void:
	_truss(start, end, width, metal)
	var xform: Transform3D = CityMeshBuilder.beam_transform(start, end)
	var side: Vector3 = xform.basis.x
	var along: Vector3 = (end - start).normalized()
	var height: float = 4.5
	for s: float in [-1.0, 1.0]:
		var offset: Vector3 = side * s * (width * 0.5 + 0.15)
		var a: Vector3 = start + offset + along * 0.3
		var b: Vector3 = end + offset - along * 0.3
		builder.add_beam(a, a + Vector3.UP * height, Vector2(0.3, 0.3), crane_paint)
		builder.add_beam(b, b + Vector3.UP * height, Vector2(0.3, 0.3), crane_paint)
		var sag: float = height - 1.6
		sagging_cable(a + Vector3.UP * height, b + Vector3.UP * height, sag * 0.25)
		var hangers: int = maxi(2, int(a.distance_to(b) / 2.0))
		for k: int in range(1, hangers):
			var t: float = float(k) / hangers
			var top: Vector3 = a.lerp(b, t) + Vector3.UP * (height - sag * t * (1.0 - t))
			builder.add_beam(top, a.lerp(b, t) + Vector3.UP * RAIL_HEIGHT, Vector2(0.03, 0.03), cable, false, false)
	# Pylon z poprzeczką = punkt zaczepienia.
	for p: Vector3 in [start + along * 0.3, end - along * 0.3]:
		builder.add_beam(p - side * (width * 0.5 + 0.15) + Vector3.UP * height,
				p + side * (width * 0.5 + 0.15) + Vector3.UP * height, Vector2(0.3, 0.3), crane_paint)


func _across(inward: Vector3, width: float, depth: float, height: float) -> Vector3:
	if absf(inward.x) > 0.5:
		return Vector3(depth, height, width)
	return Vector3(width, height, depth)


## Attyka na krawędziach dachu (niska ściana = zasłona i krawędź do wejścia), z przerwami `gaps`:
## każda przerwa to Vector3(krawędź `Edge`, środek wzdłuż krawędzi, szerokość).
func parapet(roof: AABB, gaps: Array) -> void:
	var top: float = roof.end.y
	for edge: int in 4:
		var along_x: bool = edge >= Edge.MIN_Z
		var from: float = roof.position.x if along_x else roof.position.z
		var to: float = roof.end.x if along_x else roof.end.z
		var cuts: Array[Vector2] = []
		for gap: Vector3 in gaps:
			if int(gap.x) == edge:
				cuts.append(Vector2(gap.y - gap.z * 0.5, gap.y + gap.z * 0.5))
		cuts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var cursor: float = from
		for cut: Vector2 in cuts:
			_parapet_segment(roof, edge, cursor, cut.x, top)
			cursor = maxf(cursor, cut.y)
		_parapet_segment(roof, edge, cursor, to, top)


## Attyka wzdłuż obrysu dachu dowolnego kształtu: odcinki [a: Vector2, b: Vector2, inward: Vector2]
## (xz, `inward` = w głąb dachu). Odcinki równoległe do osi omijają prostokąty `openings` (przerwy).
func parapet_outline(segments: Array[Array], top: float, openings: Array[Rect2]) -> void:
	for segment: Array in segments:
		var a: Vector2 = segment[0] as Vector2
		var b: Vector2 = segment[1] as Vector2
		var inward: Vector2 = segment[2] as Vector2
		var axis: int = -1
		if absf(a.x - b.x) < 0.01:
			axis = 1
		elif absf(a.y - b.y) < 0.01:
			axis = 0
		var pieces: Array[Vector2] = []
		if axis >= 0:
			pieces.append(Vector2(minf(a[axis], b[axis]), maxf(a[axis], b[axis])))
		for opening: Rect2 in openings:
			if axis < 0:
				break
			var across: float = a[1 - axis]
			if across < opening.position[1 - axis] or across > opening.end[1 - axis]:
				continue
			var cut := Vector2(opening.position[axis], opening.end[axis])
			var rest: Array[Vector2] = []
			for piece: Vector2 in pieces:
				if cut.y <= piece.x or cut.x >= piece.y:
					rest.append(piece)
					continue
				if cut.x > piece.x:
					rest.append(Vector2(piece.x, cut.x))
				if cut.y < piece.y:
					rest.append(Vector2(cut.y, piece.y))
			pieces = rest
		var offset: Vector2 = inward * PARAPET_THICKNESS * 0.5
		var outward := Vector3(-inward.x, 0.0, -inward.y)
		if axis < 0:
			_parapet_beam(a + offset, b + offset, top)
			weather_parapet(Vector3(a.x, top, a.y), Vector3(b.x, top, b.y), outward)
			continue
		for piece: Vector2 in pieces:
			if piece.y - piece.x < 0.3:
				continue
			var p := Vector2.ZERO
			var q := Vector2.ZERO
			p[axis] = piece.x
			q[axis] = piece.y
			p[1 - axis] = a[1 - axis]
			q[1 - axis] = a[1 - axis]
			_parapet_beam(p + offset, q + offset, top)
			weather_parapet(Vector3(p.x, top, p.y), Vector3(q.x, top, q.y), outward)


## Zacieki spod czapy attyki na fasadę i rzadkie graffiti od strony dachu (koncept A3). `a`, `b` = zewnętrzne
## lico na wysokości dachu, `outward` = na zewnątrz budynku. Bez losowań: wybór z pozycji.
func weather_parapet(a: Vector3, b: Vector3, outward: Vector3) -> void:
	var length: float = a.distance_to(b)
	var count: int = int(length / 6.0)
	if count == 0:
		return
	var along: Vector3 = (b - a) / length
	var cells: Array[int] = [CityStyle.GRIME_LONG_DRIPS, CityStyle.GRIME_DRIPS, CityStyle.GRIME_RUST]
	for k: int in count:
		var p: Vector3 = a + along * (length * (k + 0.5) / count)
		var spot: int = CityStyle.spot_hash(p)
		if spot % 9 < 4:
			var cell: int = cells[spot % 3]
			var size := Vector2(0.9, 2.6) if cell == CityStyle.GRIME_RUST else Vector2(2.6, 3.2)
			var center: Vector3 = p + Vector3.UP * (PARAPET_HEIGHT - CAP_HEIGHT - size.y * 0.5) + outward * CityStyle.DECAL
			builder.add_quad(center, Vector3.UP.cross(outward), Vector3.UP, size, style.grime,
					CityStyle.atlas_cell(cell, CityStyle.GRIME_CELLS))
		elif spot % 9 == 4:
			var inner: Vector3 = p - outward * (PARAPET_THICKNESS + CityStyle.DECAL) + Vector3.UP * 0.5
			builder.add_quad(inner, Vector3.UP.cross(-outward), Vector3.UP, Vector2(0.85, 0.85), style.graffiti,
					CityStyle.atlas_cell(spot % 8, CityStyle.GRAFFITI_CELLS, 0.004))


## Oznaczenia lądowania kładki na dachu: taśma ostrzegawcza przy krawędzi i żółte linie w głąb (A3, F4).
## `edge_point` = środek krawędzi pod kładką na wysokości dachu, `inward` = w głąb dachu.
func landing_marks(edge_point: Vector3, inward: Vector3, width: float) -> void:
	var right: Vector3 = inward.cross(Vector3.UP)
	var lift := Vector3.UP * 0.02
	builder.add_quad(edge_point + inward * 0.5 + lift, right, inward, Vector2(width, 0.35), style.trim,
			CityStyle.trim_uv(CityStyle.TRIM_HAZARD_YELLOW, width))
	for s: float in [-1.0, 1.0]:
		var line: Vector3 = edge_point + inward * 1.9 + right * s * (width * 0.5 - 0.1) + lift
		builder.add_quad(line, right, inward, Vector2(0.1, 2.4), style.floor_paint, Rect2(0, 0, 0.1, 2.4))


## Przerwa w attyce (Vector3(krawędź, środek, szerokość)) jako prostokąt dla `parapet_outline`.
static func gap_rect(roof: AABB, gap: Vector3) -> Rect2:
	var edge: int = int(gap.x)
	var point: Vector3 = CityBlock.edge_point(roof, edge, gap.y, 0.0)
	var along_x: bool = edge >= Edge.MIN_Z
	var size := Vector2(gap.z, 2.0) if along_x else Vector2(2.0, gap.z)
	return RoofArea.rect_around(Vector2(point.x, point.z), size)


## Attyka z czapą szerszą o kilka cm (koncept A3); kolizję ma sama ściana na pełną wysokość.
func _parapet_beam(a: Vector2, b: Vector2, top: float) -> void:
	var y: float = top + PARAPET_HEIGHT * 0.5
	builder.add_beam(Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector2(PARAPET_THICKNESS, PARAPET_HEIGHT), concrete)
	var cap_y: float = top + PARAPET_HEIGHT - CAP_HEIGHT * 0.5 + 0.005
	var dir: Vector2 = (b - a).normalized() * CAP_OVERHANG
	builder.add_beam(Vector3(a.x - dir.x, cap_y, a.y - dir.y), Vector3(b.x + dir.x, cap_y, b.y + dir.y),
			Vector2(PARAPET_THICKNESS + 2.0 * CAP_OVERHANG, CAP_HEIGHT), concrete, false)


## Rekwizyty w wolnych narożnikach dachu (`area` pilnuje, żeby nie weszły na schody, lądowania kładek
## i nadbudówki). Zwraca narożniki, które zostały wolne (do dźwigu).
func roof_props(area: RoofArea, chance: float) -> Array[Vector2]:
	var roof: AABB = area.box
	var free: Array[Vector2] = []
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var spot: Vector3 = _corner_spot(roof, corner, Vector2(2.3, 2.3))
		var rect: Rect2 = RoofArea.rect_around(Vector2(spot.x, spot.z), Vector2(4.6, 4.6))
		if not area.is_free(rect):
			continue
		if rng.randf() > chance:
			free.append(corner)
			continue
		area.reserve(rect)
		var kind: int = rng.randi() % 6
		match kind:
			0:
				_water_tower(roof, corner)
			1:
				_ac_units(roof, corner)
			2:
				_stair_exit(roof, corner)
			3:
				_pipes(roof, corner)
			4:
				_crates(roof, corner)
			_:
				_antenna(roof, corner)
	return free


## Dwuteownik wystający z dachu nad ulicę (punkt zaczepienia, wąska kładka).
func cantilever(base: Vector3, outward: Vector3, length: float) -> void:
	var a: Vector3 = base - outward * 1.5
	var b: Vector3 = base + outward * length
	builder.add_beam(a + Vector3.UP * 0.2, b + Vector3.UP * 0.2, Vector2(0.4, 0.4), steel)
	# Kabel zwisający z końca belki.
	var hang: float = rng.randf_range(3.0, 8.0)
	builder.add_beam(b, b + Vector3.DOWN * hang, Vector2(0.05, 0.05), cable, false, false)


## Zwisający kabel z `a` do `b` (tylko wygląd, bez kolizji — nie łapie haka i nie blokuje lotu).
func sagging_cable(a: Vector3, b: Vector3, sag: float) -> void:
	var segments: int = 8
	var prev: Vector3 = a
	for k: int in range(1, segments + 1):
		var t: float = float(k) / segments
		var p: Vector3 = a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		builder.add_beam(prev, p, Vector2(0.05, 0.05), cable, false, false)
		prev = p


## Dźwig wieżowy na dachu: maszt, wysięgnik nad ulicę, przeciwwaga i wisząca platforma.
func crane(base: Vector3, toward: Vector3) -> void:
	var dir := Vector3(toward.x, 0.0, toward.z).normalized()
	var mast_h: float = rng.randf_range(20.0, 28.0)
	builder.add_box(Transform3D(Basis.IDENTITY, base + Vector3.UP * mast_h * 0.5), Vector3(1.6, mast_h, 1.6),
			crane_paint)
	# Kratownica masztu (tylko wygląd).
	for level: int in int(mast_h / 3.0):
		var y: float = 1.5 + level * 3.0
		for s: float in [-1.0, 1.0]:
			builder.add_beam(base + Vector3(0.85 * s, y, -0.85), base + Vector3(-0.85 * s, y + 3.0, -0.85),
					Vector2(0.08, 0.08), crane_paint, false, false)
			builder.add_beam(base + Vector3(0.85 * s, y, 0.85), base + Vector3(-0.85 * s, y + 3.0, 0.85),
					Vector2(0.08, 0.08), crane_paint, false, false)
	var top: Vector3 = base + Vector3.UP * mast_h
	builder.add_box(Transform3D(Basis.IDENTITY, top + Vector3(0, 1.1, 0)), Vector3(2.2, 2.2, 2.2), crane_paint)
	var jib_len: float = rng.randf_range(24.0, 32.0)
	var jib_end: Vector3 = top + dir * jib_len + Vector3.UP * 2.6
	builder.add_beam(top + Vector3.UP * 2.6 - dir * 9.0, jib_end, Vector2(1.0, 1.2), crane_paint)
	builder.add_box(Transform3D(Basis.IDENTITY, top - dir * 8.0 + Vector3.UP * 1.4), Vector3(2.4, 2.0, 2.4),
			concrete)
	# Odciągi od szczytu do końców wysięgnika.
	var peak: Vector3 = top + Vector3.UP * 7.5
	builder.add_beam(top + Vector3.UP * 2.2, peak, Vector2(0.4, 0.4), crane_paint)
	builder.add_beam(peak, jib_end, Vector2(0.06, 0.06), cable, false, false)
	builder.add_beam(peak, top - dir * 9.0 + Vector3.UP * 2.6, Vector2(0.06, 0.06), cable, false, false)
	# Wisząca platforma (jak w A3): punkt zaczepienia i miejsce do lądowania.
	var hook_point: Vector3 = top + dir * jib_len * 0.7 + Vector3.UP * 2.0
	var drop: float = rng.randf_range(8.0, 14.0)
	var platform: Vector3 = hook_point + Vector3.DOWN * drop
	builder.add_beam(hook_point, platform + Vector3.UP * 1.2, Vector2(0.06, 0.06), cable, false, false)
	builder.add_box(Transform3D(Basis.IDENTITY, platform), Vector3(3.2, 0.3, 2.2), steel)
	for s: float in [-1.0, 1.0]:
		builder.add_box(Transform3D(Basis.IDENTITY, platform + Vector3(1.5 * s, 0.6, 0)), Vector3(0.1, 0.9, 2.2),
				metal)


# --- rekwizyty dachów --------------------------------------------------------------------------

## Środek strefy narożnika o połowie rozmiaru `half` (dosunięty do attyki).
func _corner_spot(roof: AABB, corner: Vector2, half: Vector2) -> Vector3:
	var center: Vector3 = roof.get_center()
	var hx: float = roof.size.x * 0.5 - EDGE_MARGIN - half.x
	var hz: float = roof.size.z * 0.5 - EDGE_MARGIN - half.y
	return Vector3(center.x + corner.x * hx, roof.end.y, center.z + corner.y * hz)


func _water_tower(roof: AABB, corner: Vector2) -> void:
	var p: Vector3 = _corner_spot(roof, corner, Vector2(1.6, 1.6))
	var legs: float = rng.randf_range(2.2, 3.2)
	for lx: float in [-1.1, 1.1]:
		for lz: float in [-1.1, 1.1]:
			builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(lx, legs * 0.5, lz)), Vector3(0.25, legs, 0.25),
					steel)
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(0, legs + 0.1, 0)), Vector3(3.0, 0.2, 3.0), steel)
	var tank_h: float = rng.randf_range(2.6, 3.6)
	builder.add_cylinder(Transform3D(Basis.IDENTITY, p + Vector3(0, legs + 0.2 + tank_h * 0.5, 0)), 1.5, tank_h,
			metal)
	builder.add_cylinder(Transform3D(Basis.IDENTITY, p + Vector3(0, legs + 0.3 + tank_h, 0)), 1.2, 0.3, steel, false)


func _ac_units(roof: AABB, corner: Vector2) -> void:
	var p: Vector3 = _corner_spot(roof, corner, Vector2(1.6, 0.6))
	var count: int = rng.randi_range(2, 3)
	for k: int in count:
		var x: float = (k - (count - 1) * 0.5) * 1.5
		builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(x, 0.55, 0)), Vector3(1.35, 1.1, 1.0), machinery)
		builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(x, 0.6, -0.51 * corner.y)),
				Vector3(0.8, 0.8, 0.04), dark, false, false)


func _stair_exit(roof: AABB, corner: Vector2) -> void:
	var p: Vector3 = _corner_spot(roof, corner, Vector2(1.6, 1.8))
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(0, 1.4, 0)), Vector3(3.2, 2.8, 3.6), concrete)
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(0, 2.9, 0)), Vector3(3.5, 0.2, 3.9), metal)
	# Drzwi i lampa po stronie środka dachu.
	var face: float = -corner.x
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(1.61 * face, 1.05, 0)), Vector3(0.04, 2.1, 1.1), dark,
			false, false)
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(1.63 * face, 2.35, 0)), Vector3(0.08, 0.15, 0.4), lamp,
			false, false)
	# Plakat na boku od strony środka dachu, graffiti obok drzwi.
	var spot: int = CityStyle.spot_hash(p)
	var side := Vector3(0, 0, -corner.y)
	builder.add_quad(p + Vector3(0, 1.5, 0) + side * (1.8 + CityStyle.DECAL), Vector3.UP.cross(side), Vector3.UP,
			Vector2(0.75, 1.0), style.posters[spot % style.posters.size()])
	var front := Vector3(face, 0, 0)
	builder.add_quad(p + Vector3(0, 1.2, 1.15 * (1.0 if spot % 2 == 0 else -1.0)) + front * (1.6 + CityStyle.DECAL),
			Vector3.UP.cross(front), Vector3.UP, Vector2(0.9, 0.9), style.graffiti,
			CityStyle.atlas_cell((spot >> 3) % 8, CityStyle.GRAFFITI_CELLS, 0.004))


func _pipes(roof: AABB, corner: Vector2) -> void:
	var p: Vector3 = _corner_spot(roof, corner, Vector2(2.2, 0.6))
	for k: int in 2:
		var z: float = k * 0.7 - 0.35
		builder.add_beam(p + Vector3(-2.2, 0.45, z), p + Vector3(2.2, 0.45, z), Vector2(0.5, 0.5), steel)
		for x: float in [-1.6, 1.6]:
			builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(x, 0.1, z)), Vector3(0.2, 0.2, 0.6), metal,
					false)
	# Kolano rury w górę.
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(2.2, 1.0, -0.35)), Vector3(0.5, 1.6, 0.5), steel)


func _crates(roof: AABB, corner: Vector2) -> void:
	var p: Vector3 = _corner_spot(roof, corner, Vector2(1.4, 1.4))
	# Rodzaj skrzyni z pozycji (bez losowań: kolejne rekwizyty zostają na miejscu).
	var cells: Array[int] = [CityStyle.CRATE_MILITARY, CityStyle.CRATE_WOOD, CityStyle.CRATE_WHITE]
	var pick: int = CityStyle.spot_hash(p)
	builder.add_atlas_box(Transform3D(Basis.IDENTITY, p + Vector3(-0.6, 0.6, -0.5)), Vector3(1.2, 1.2, 1.2),
			style.crates, CityStyle.atlas_cell(cells[pick % 3], CityStyle.CRATE_CELLS, 0.004))
	builder.add_atlas_box(Transform3D(Basis.IDENTITY, p + Vector3(0.6, 0.5, 0.3)), Vector3(1.1, 1.0, 1.4),
			style.crates, CityStyle.atlas_cell(cells[(pick + 1) % 3], CityStyle.CRATE_CELLS, 0.004))
	if rng.randf() < 0.5:
		builder.add_atlas_box(Transform3D(Basis(Vector3.UP, rng.randf() * 0.6), p + Vector3(-0.5, 1.6, -0.4)),
				Vector3(1.0, 0.8, 1.0), style.crates, CityStyle.atlas_cell(CityStyle.CRATE_MILITARY,
				CityStyle.CRATE_CELLS, 0.004))


func _antenna(roof: AABB, corner: Vector2) -> void:
	var p: Vector3 = _corner_spot(roof, corner, Vector2(0.6, 0.6))
	var h: float = rng.randf_range(6.0, 14.0)
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(0, h * 0.5, 0)), Vector3(0.35, h, 0.35), metal)
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(0, 0.3, 0)), Vector3(1.2, 0.6, 1.2), steel)
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(0, h, 0)), Vector3(0.25, 0.25, 0.25), lamp, false, false)


func _parapet_segment(roof: AABB, edge: int, from: float, to: float, top: float) -> void:
	var length: float = to - from
	if length < 0.3:
		return
	var mid: float = (from + to) * 0.5
	var half: float = PARAPET_THICKNESS * 0.5
	var pos: Vector3
	var size: Vector3
	match edge:
		Edge.MIN_X:
			pos = Vector3(roof.position.x + half, top + PARAPET_HEIGHT * 0.5, mid)
			size = Vector3(PARAPET_THICKNESS, PARAPET_HEIGHT, length)
		Edge.MAX_X:
			pos = Vector3(roof.end.x - half, top + PARAPET_HEIGHT * 0.5, mid)
			size = Vector3(PARAPET_THICKNESS, PARAPET_HEIGHT, length)
		Edge.MIN_Z:
			pos = Vector3(mid, top + PARAPET_HEIGHT * 0.5, roof.position.z + half)
			size = Vector3(length, PARAPET_HEIGHT, PARAPET_THICKNESS)
		_:
			pos = Vector3(mid, top + PARAPET_HEIGHT * 0.5, roof.end.z - half)
			size = Vector3(length, PARAPET_HEIGHT, PARAPET_THICKNESS)
	builder.add_box(Transform3D(Basis.IDENTITY, pos), size, concrete)
	var cap: Vector3 = size + (Vector3(CAP_OVERHANG, 0.0, CAP_OVERHANG) * 2.0)
	cap.y = CAP_HEIGHT
	builder.add_box(Transform3D(Basis.IDENTITY, Vector3(pos.x, top + PARAPET_HEIGHT - CAP_HEIGHT * 0.5 + 0.005, pos.z)),
			cap, concrete, false)
	weather_parapet(CityBlock.edge_point(roof, edge, from, top), CityBlock.edge_point(roof, edge, to, top),
			CityBlock.outward(edge))
