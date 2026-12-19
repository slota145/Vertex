class_name UpperCityKit
extends RefCounted
## Geometria Górnego Miasta wg `UpperCityPlan` (koncepty J2–J4), cała przez `CityMeshBuilder` i bez losowań
## (warianty z `CityStyle.spot_mix`, więc układ reszty miasta i sieć patrolowa się nie przesuwają):
## - płyta: konstrukcja z kolizją, na niej jezdnie z asfaltu przy bokach komórek z ulicą (pasy, przejścia dla
##   pieszych, krawężniki, latarnie) i płyty chodników; szklane balustrady na krawędziach płyty i dziur
##   (przerwy na windy), cyjanowe listwy pod krawędziami (widać je ze slumsów i z daleka);
## - pod płytą: dźwigary pod liniami siatki, żebra pod placami, rury, filary z kapitelami, lampami sodowymi,
##   graffiti i plakatami (światła tylko w Forward+, `lights_parent`);
## - wieże: dół = blok mieszkalny slumsów (klimatyzatory, balkony), podest ze sklepami na płycie (witryny,
##   daszki z neonem, reklamy, donice na tarasie), szklane piętra korporacji z neonami i dach z attyką
##   (lądowisko, maszt albo ogród);
## - place: park (grządki z drzewami, ławki) albo skwer (fontanna, ławki, donice z drzewami, kiosk);
## - kładki między wieżami i szyby wind (kabina to osobny węzeł `Lift`).
## Przeszkody na płycie omija sieć patrolowa (mają kolizję); miejsca na skrzynki zbiera `spots`.

## Wierzch płyty i grubość warstwy wykończenia (jezdnie, płyty chodnika) na konstrukcji.
const DECK: float = WorldPlan.UPPER_DECK
const SURFACE: float = 0.1
## Chodnik przy jezdni i promenada przy krawędzi płyty bez ulicy (m).
const SIDEWALK: float = 3.5
const PROMENADE: float = 2.5
## Latarnie na płycie: wysokość i wysięg ramienia.
const LAMP_HEIGHT: float = 7.0
const LAMP_REACH: float = 1.8
## Balustrady: wysokość, odsunięcie od krawędzi, odstęp słupków.
const RAIL_HEIGHT: float = 1.1
const RAIL_INSET: float = 0.3
const POST_STEP: float = 2.4
## Krawężnik (szerokość, wysokość), linie na jezdni, pas przejścia dla pieszych (szerokość, długość).
const CURB := Vector2(0.2, 0.12)
const LINE: float = 0.15
const DASH: float = 3.0
const DASH_GAP: float = 4.0
const ZEBRA := Vector2(0.5, 3.0)
## Pod płytą: żebra (szerokość, wysokość), kapitel filara (bok, wysokość), lampy sodowe na filarach.
const RIB := Vector2(1.2, 1.8)
const CAPITAL: float = 6.0
const CAPITAL_HEIGHT: float = 2.0
const PILLAR_LAMP_Y: float = 7.5
const SODIUM := Color(1.0, 0.56, 0.26)
## Podest wieży: wysokość witryn i wysięg daszka nad nimi.
const SHOP_HEIGHT: float = 4.2
const CANOPY: float = 1.6
## Attyka na dachach wież.
const PARAPET: float = 1.1
## Kładki: wysokość daszka nad pomostem.
const BRIDGE_ROOF: float = 3.2
## Światła zanikają dalej niż tyle metrów od kamery.
const LIGHT_FADE: float = 60.0

var builder: CityMeshBuilder
var style: CityStyle
var plan: UpperCityPlan
## Rodzic świateł pod płytą; null = bez świateł (renderer mobilny).
var lights_parent: Node3D
## Miejsca na skrzynki na płycie (−Z = przód): przy ławkach i kioskach.
var spots: Array[Transform3D] = []
## Komórki z placami (indeksy `plan.cells`): tam patrolują strażnicy.
var plazas: Array[int] = []


func _init(target: CityMeshBuilder, city_style: CityStyle, upper: UpperCityPlan, light_parent: Node3D) -> void:
	builder = target
	style = city_style
	plan = upper
	lights_parent = light_parent


func build() -> void:
	for index: int in plan.cells.size():
		var cell: Dictionary = plan.cells[index]
		_slab(cell)
		match int(cell["kind"]):
			UpperCityPlan.Kind.TOWER:
				_tower(cell)
			UpperCityPlan.Kind.PLAZA:
				plazas.append(index)
				_plaza(cell)
				_ribs(cell["rect"] as Rect2)
			_:
				_hole(cell)
	for segment: Dictionary in plan.segments:
		_segment(segment)
	for pillar: Vector3 in plan.pillars:
		_pillar(pillar)
	for bridge: Dictionary in plan.bridges:
		_bridge(bridge)
	for lift: Dictionary in plan.lifts:
		_lift_shaft(lift)


## Boki komórki (0 = W, 1 = E, 2 = N, 3 = S): true = ulica na płycie (z drugiej strony też jest komórka).
func street_sides(cell: Dictionary) -> Array[bool]:
	var c: Vector2i = cell["cell"] as Vector2i
	var sides: Array[bool] = [plan.cell_index(c.x - 1, c.y) >= 0, plan.cell_index(c.x + 1, c.y) >= 0,
			plan.cell_index(c.x, c.y - 1) >= 0, plan.cell_index(c.x, c.y + 1) >= 0]
	return sides


## Komórka bez jezdni: chodniki, place, podesty wież.
func inner_rect(cell: Dictionary) -> Rect2:
	return _shrink(cell["rect"] as Rect2, street_sides(cell), UpperCityPlan.ROAD * 0.5, 0.0)


## Plac: komórka bez jezdni i chodników, przy krawędzi płyty bez promenady.
func block_rect(cell: Dictionary) -> Rect2:
	return _shrink(cell["rect"] as Rect2, street_sides(cell), UpperCityPlan.ROAD * 0.5 + SIDEWALK, PROMENADE)


# --- płyta -----------------------------------------------------------------------------------------

## Płyta komórki: konstrukcja (kolizja do wierzchu), na niej jezdnie przy bokach z ulicą (pasy przez całą
## długość boku, narożniki się pokrywają) i płyty chodnika; w dziurze pierścień wokół otworu.
func _slab(cell: Dictionary) -> void:
	var rect: Rect2 = cell["rect"] as Rect2
	var inner: Rect2 = inner_rect(cell)
	var bottom: float = DECK - UpperCityPlan.THICKNESS
	var base: float = DECK - SURFACE
	var pieces: Array[Rect2] = [rect]
	var paving: Array[Rect2] = [inner]
	if int(cell["kind"]) == UpperCityPlan.Kind.HOLE:
		var hole: Rect2 = cell["hole"] as Rect2
		pieces = _ring(rect, hole)
		paving = _ring(inner, hole)
	for piece: Rect2 in pieces:
		_rect_box(piece, bottom, base, style.upper_paving, false)
		_rect_collision(piece, bottom, DECK)
	for piece: Rect2 in paving:
		_rect_box(piece, base, DECK, style.upper_paving, false, false)
	var sides: Array[bool] = street_sides(cell)
	var road: float = UpperCityPlan.ROAD * 0.5
	var strips: Array[Rect2] = [Rect2(rect.position.x, rect.position.y, road, rect.size.y),
			Rect2(rect.end.x - road, rect.position.y, road, rect.size.y),
			Rect2(rect.position.x, rect.position.y, rect.size.x, road),
			Rect2(rect.position.x, rect.end.y - road, rect.size.x, road)]
	for k: int in 4:
		if sides[k]:
			_rect_box(strips[k], base, DECK, style.asphalt, false, false)
	_curbs(inner, sides)


## Krawężniki wzdłuż boków z jezdnią (sam wygląd: płyta jest płaska, nie trzeba skakać).
func _curbs(inner: Rect2, sides: Array[bool]) -> void:
	var y: float = DECK + CURB.y * 0.5
	var nw := Vector3(inner.position.x, y, inner.position.y)
	var ne := Vector3(inner.end.x, y, inner.position.y)
	var sw := Vector3(inner.position.x, y, inner.end.y)
	var se := Vector3(inner.end.x, y, inner.end.y)
	var runs: Array[PackedVector3Array] = [PackedVector3Array([nw, sw]), PackedVector3Array([ne, se]),
			PackedVector3Array([nw, ne]), PackedVector3Array([sw, se])]
	for k: int in 4:
		if sides[k]:
			builder.add_beam(runs[k][0], runs[k][1], CURB, style.curb, false, false)


## Odcinek linii siatki: dźwigar pod spodem, a na wierzchu ulica (komórki z obu stron) albo krawędź płyty.
func _segment(segment: Dictionary) -> void:
	var a2: Vector2 = segment["a"] as Vector2
	var b2: Vector2 = segment["b"] as Vector2
	var n2: Vector2 = segment["normal"] as Vector2
	var before: int = segment["before"] as int
	var after: int = segment["after"] as int
	var a := Vector3(a2.x, 0.0, a2.y)
	var b := Vector3(b2.x, 0.0, b2.y)
	var normal := Vector3(n2.x, 0.0, n2.y)
	# Dźwigar pod linią; na krawędzi płyty cofnięty pod płytę.
	var y: float = DECK - UpperCityPlan.THICKNESS - UpperCityPlan.GIRDER.y * 0.5
	var inset := Vector3.ZERO
	if before < 0:
		inset = normal * (UpperCityPlan.GIRDER.x * 0.5 + 0.3)
	elif after < 0:
		inset = -normal * (UpperCityPlan.GIRDER.x * 0.5 + 0.3)
	builder.add_beam(a + inset + Vector3.UP * y, b + inset + Vector3.UP * y, UpperCityPlan.GIRDER, style.pillar)
	if before >= 0 and after >= 0:
		_street(a, b, normal)
		_pipes(a, b, normal)
	else:
		_edge(a, b, normal if after < 0 else -normal)


## Ulica na płycie: przerywana oś, linie krawędzi, przejścia dla pieszych przy skrzyżowaniach, latarnie
## po obu stronach na przemian.
func _street(a: Vector3, b: Vector3, normal: Vector3) -> void:
	var length: float = a.distance_to(b)
	var dir: Vector3 = (b - a) / length
	var half: float = UpperCityPlan.ROAD * 0.5
	var paint := Vector3.UP * (DECK + RoadKit.PAINT_Y)
	var cross_a: bool = _corner_cells(a) >= 3
	var cross_b: bool = _corner_cells(b) >= 3
	var zebra: float = half + 0.6
	var line_from: float = zebra if cross_a else 0.0
	var line_to: float = length - (zebra if cross_b else 0.0)
	_dashes(a + paint, dir, line_from + (ZEBRA.y + 1.0 if cross_a else 1.0),
			line_to - (ZEBRA.y + 1.0 if cross_b else 1.0))
	for s: float in [-1.0, 1.0]:
		var off: Vector3 = normal * s * (half - 0.45)
		_paint(a + paint + off + dir * (line_from + line_to) * 0.5, dir, line_to - line_from, LINE, style.paint_white)
	if cross_a:
		_zebra(a + paint + dir * (zebra + ZEBRA.y * 0.5), dir, normal)
	if cross_b:
		_zebra(b + paint - dir * (zebra + ZEBRA.y * 0.5), dir, normal)
	for k: int in 2:
		var s: float = -1.0 if k == 0 else 1.0
		var foot: Vector3 = a + dir * length * (0.3 + 0.4 * k) + normal * s * (half + 0.55) + Vector3.UP * DECK
		_lamp(foot, -normal * s)


## Krawędź płyty: balustrada (z przerwami na windy, w narożnikach domknięta), cyjanowa listwa pod spodem
## i ławki z widokiem na co trzecim odcinku.
func _edge(a: Vector3, b: Vector3, outward: Vector3) -> void:
	var length: float = a.distance_to(b)
	var dir: Vector3 = (b - a) / length
	var start: float = _rail_trim(a)
	var finish: float = length - _rail_trim(b)
	var line: Vector3 = a + dir * start
	var origin: Vector3 = line - outward * RAIL_INSET + Vector3.UP * DECK
	_balustrade(origin, origin + dir * (finish - start), _lift_gaps(line, dir, finish - start, outward))
	var y: float = DECK - UpperCityPlan.THICKNESS - 0.06
	builder.add_beam(a - outward * 0.2 + Vector3.UP * y, b - outward * 0.2 + Vector3.UP * y, Vector2(0.12, 0.12),
			style.neon_cyan, false, false)
	var mid: Vector3 = (a + b) * 0.5
	if CityStyle.spot_mix(mid + Vector3.UP * DECK) % 3 == 0:
		for s: float in [-1.0, 1.0]:
			_bench(mid + dir * s * 7.0 - outward * 1.5 + Vector3.UP * DECK, outward)


## Balustrada na krawędzi płyty przy końcu `p`: w narożniku wypukłym krótsza, we wklęsłym dłuższa o odsunięcie
## (sąsiednie balustrady się stykają).
func _rail_trim(p: Vector3) -> float:
	match _corner_cells(p):
		1:
			return RAIL_INSET
		3:
			return -RAIL_INSET
	return 0.0


## Liczba komórek wokół punktu siatki (4 = skrzyżowanie w środku płyty, 1 = narożnik płyty).
func _corner_cells(p: Vector3) -> int:
	var i: int = _line_index(plan.x_lines, p.x)
	var j: int = _line_index(plan.z_lines, p.z)
	var count: int = 0
	for c: Vector2i in [Vector2i(i - 1, j - 1), Vector2i(i, j - 1), Vector2i(i - 1, j), Vector2i(i, j)]:
		if plan.cell_index(c.x, c.y) >= 0:
			count += 1
	return count


## Przerwy w balustradzie od `origin` wzdłuż `dir` (długość `length`) na windy stojące w stronę `toward`.
func _lift_gaps(origin: Vector3, dir: Vector3, length: float, toward: Vector3) -> Array[Vector2]:
	var gaps: Array[Vector2] = []
	for lift: Dictionary in plan.lifts:
		var edge: Vector2 = lift["edge"] as Vector2
		if edge.dot(Vector2(toward.x, toward.z)) < 0.99:
			continue
		var foot: Vector3 = lift["foot"] as Vector3
		var rel := Vector3(foot.x - origin.x, 0.0, foot.z - origin.z)
		var u: float = rel.dot(dir)
		if absf(rel.dot(toward)) > UpperCityPlan.LIFT or u < 0.0 or u > length:
			continue
		var half: float = UpperCityPlan.LIFT * 0.5 + 0.15
		gaps.append(Vector2(u - half, u + half))
	return gaps


## Szklana balustrada od `a` do `b` (punkty na podłodze) bez przedziałów `gaps`: płyta kolizji, szyba,
## pochwyt, listwa przy podłodze i słupki.
func _balustrade(a: Vector3, b: Vector3, gaps: Array[Vector2]) -> void:
	var length: float = a.distance_to(b)
	if length < 0.3:
		return
	var dir: Vector3 = (b - a) / length
	var up := Vector3.UP
	for span: Vector2 in _spans(Vector2(0.0, length), gaps):
		var run: float = span.y - span.x
		if run < 0.4:
			continue
		var p0: Vector3 = a + dir * span.x
		var p1: Vector3 = a + dir * span.y
		builder.add_collision_box(CityMeshBuilder.beam_transform(p0 + up * RAIL_HEIGHT * 0.5,
				p1 + up * RAIL_HEIGHT * 0.5), Vector3(0.12, RAIL_HEIGHT, run))
		builder.add_beam(p0 + up * 0.55, p1 + up * 0.55, Vector2(0.04, 0.9), style.glass, false, false)
		builder.add_beam(p0 + up * RAIL_HEIGHT, p1 + up * RAIL_HEIGHT, Vector2(0.09, 0.06), style.steel_light,
				false, false)
		builder.add_beam(p0 + up * 0.06, p1 + up * 0.06, Vector2(0.07, 0.08), style.steel_light, false, false)
		var posts: int = maxi(1, ceili(run / POST_STEP))
		for k: int in posts + 1:
			var p: Vector3 = p0.lerp(p1, float(k) / posts)
			builder.add_box(Transform3D(Basis.IDENTITY, p + up * RAIL_HEIGHT * 0.5), Vector3(0.07, RAIL_HEIGHT, 0.07),
					style.steel_light, false, false)


## Dziura w płycie: balustrada wokół otworu (przerwy na windy w dziurze) i cyjanowa listwa pod krawędzią.
func _hole(cell: Dictionary) -> void:
	var hole: Rect2 = cell["hole"] as Rect2
	var y: float = DECK - UpperCityPlan.THICKNESS - 0.06
	for edge: int in 4:
		var face: Array[Vector3] = _face(hole, edge)
		var n: Vector3 = face[2]
		var dir: Vector3 = (face[1] - face[0]).normalized()
		var length: float = face[0].distance_to(face[1])
		# Balustrada na płycie przy otworze: prostokąt powiększony o odsunięcie (narożniki się stykają).
		var a: Vector3 = face[0] + n * RAIL_INSET - dir * RAIL_INSET
		_balustrade(a + Vector3.UP * DECK, a + dir * (length + RAIL_INSET * 2.0) + Vector3.UP * DECK,
				_lift_gaps(a, dir, length + RAIL_INSET * 2.0, -n))
		builder.add_beam(face[0] + n * 0.2 + Vector3.UP * y, face[1] + n * 0.2 + Vector3.UP * y, Vector2(0.12, 0.12),
				style.neon_cyan, false, false)


# --- jezdnia ---------------------------------------------------------------------------------------

func _dashes(origin: Vector3, dir: Vector3, from: float, to: float) -> void:
	var u: float = from
	while u + DASH <= to:
		_paint(origin + dir * (u + DASH * 0.5), dir, DASH, LINE, style.paint_white)
		u += DASH + DASH_GAP


## Przejście dla pieszych w poprzek jezdni (pasy wzdłuż ulicy).
func _zebra(center: Vector3, dir: Vector3, normal: Vector3) -> void:
	var reach: float = UpperCityPlan.ROAD * 0.5 - 0.8
	var lateral: float = -reach + ZEBRA.x * 0.5
	while lateral <= reach - ZEBRA.x * 0.5 + 0.01:
		_paint(center + normal * lateral, dir, ZEBRA.y, ZEBRA.x, style.paint_white)
		lateral += ZEBRA.x * 2.0


func _paint(center: Vector3, dir: Vector3, length: float, width: float, mat: Material) -> void:
	var h: int = CityStyle.spot_mix(center)
	var uv := Rect2(float(h % 97) / 97.0, float((h >> 8) % 89) / 89.0, length / RoadKit.PAINT_TILE,
			width / RoadKit.PAINT_TILE)
	builder.add_quad(center, dir, Vector3.UP.cross(dir), Vector2(length, width), mat, uv)


## Latarnia na chodniku: słup z kolizją, ramię nad jezdnię (`toward`) i biały klosz.
func _lamp(foot: Vector3, toward: Vector3) -> void:
	builder.add_cylinder(Transform3D(Basis.IDENTITY, foot + Vector3.UP * LAMP_HEIGHT * 0.5), 0.09, LAMP_HEIGHT,
			style.steel_light)
	var top: Vector3 = foot + Vector3.UP * (LAMP_HEIGHT - 0.15)
	var tip: Vector3 = top + toward * LAMP_REACH + Vector3.UP * 0.2
	builder.add_beam(top, tip, Vector2(0.08, 0.08), style.steel_light, false, false)
	var head: Basis = _basis(toward)
	builder.add_box(Transform3D(head, tip + toward * 0.3 + Vector3.DOWN * 0.04), Vector3(0.3, 0.1, 0.9),
			style.steel_light, false, false)
	builder.add_box(Transform3D(head, tip + toward * 0.3 + Vector3.DOWN * 0.1), Vector3(0.22, 0.02, 0.7),
			style.lamp_white, false, false)


# --- pod płytą -------------------------------------------------------------------------------------

## Dwie rury pod płytą obok dźwigara (na co drugiej ulicy), na wspornikach.
func _pipes(a: Vector3, b: Vector3, normal: Vector3) -> void:
	var mid: Vector3 = (a + b) * 0.5
	if CityStyle.spot_mix(mid + Vector3.UP * 30.0) % 2 != 0:
		return
	var dir: Vector3 = (b - a).normalized()
	var length: float = a.distance_to(b)
	var y: float = DECK - UpperCityPlan.THICKNESS - 0.55
	var off: Vector3 = normal * (UpperCityPlan.GIRDER.x * 0.5 + 1.2)
	# Walec ma oś Y: Y = wzdłuż ulicy, X = w poprzek (poziomo).
	var basis := Basis(normal, dir, normal.cross(dir))
	builder.add_cylinder(Transform3D(basis, mid + off + Vector3.UP * y), 0.35, length, style.steel, false)
	builder.add_cylinder(Transform3D(basis, mid + off + normal * 0.9 + Vector3.UP * (y + 0.12)), 0.2, length,
			style.metal, false)
	var u: float = 3.0
	while u < length:
		builder.add_box(Transform3D(_basis(dir), a + dir * u + off + normal * 0.45 + Vector3.UP * (y + 0.3)),
				Vector3(2.0, 0.12, 0.12), style.metal, false, false)
		u += 6.0


## Żebra pod placem (co trzecia część komórki w obu kierunkach).
func _ribs(rect: Rect2) -> void:
	var y: float = DECK - UpperCityPlan.THICKNESS - RIB.y * 0.5
	for t: float in [1.0 / 3.0, 2.0 / 3.0]:
		var x: float = lerpf(rect.position.x, rect.end.x, t)
		var z: float = lerpf(rect.position.y, rect.end.y, t)
		builder.add_beam(Vector3(x, y, rect.position.y), Vector3(x, y, rect.end.y), RIB, style.pillar)
		builder.add_beam(Vector3(rect.position.x, y, z), Vector3(rect.end.x, y, z), RIB, style.pillar)


## Filar: słup, skos i kapitel pod dźwigarami, cokół, lampy sodowe na licach (co drugi filar ze światłem),
## graffiti, plakaty i zacieki (wybór z hasha).
func _pillar(p: Vector3) -> void:
	var side: float = UpperCityPlan.PILLAR
	var cap_top: float = DECK - UpperCityPlan.THICKNESS - UpperCityPlan.GIRDER.y
	var cap_bottom: float = cap_top - CAPITAL_HEIGHT
	var shaft: float = cap_bottom - 1.0
	_box(Vector3(p.x, shaft * 0.5, p.z), Vector3(side, shaft, side), style.pillar)
	_box(Vector3(p.x, shaft + 0.5, p.z), Vector3(side + 0.5, 1.0, side + 0.5), style.pillar, false)
	_box(Vector3(p.x, cap_bottom + CAPITAL_HEIGHT * 0.5, p.z), Vector3(CAPITAL, CAPITAL_HEIGHT, CAPITAL), style.pillar)
	_box(Vector3(p.x, 0.35, p.z), Vector3(side + 0.6, 0.7, side + 0.6), style.concrete)
	var h: int = CityStyle.spot_mix(Vector3(p.x, 3.0, p.z))
	var faces: Array[Vector3] = [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]
	for k: int in 4:
		var n: Vector3 = faces[k]
		var right: Vector3 = Vector3.UP.cross(n)
		var face: Vector3 = p + n * (side * 0.5 + CityStyle.DECAL)
		var hk: int = h >> (k * 4)
		match hk % 5:
			0:
				builder.add_quad(face + Vector3.UP * 2.7, right, Vector3.UP, Vector2(2.8, 2.8), style.graffiti,
						CityStyle.atlas_cell((hk >> 3) % 8, CityStyle.GRAFFITI_CELLS, 0.004))
			1:
				for m: int in 2:
					builder.add_quad(face + right * (float(m) - 0.5) * 0.9 + Vector3.UP * 1.9, right, Vector3.UP,
							Vector2(0.75, 1.0), style.posters[(hk + m) % style.posters.size()], Rect2(0, 0, 1, 1))
			2:
				builder.add_quad(face + Vector3.UP * 13.0, right, Vector3.UP, Vector2(3.0, 6.0), style.grime,
						CityStyle.atlas_cell(CityStyle.GRIME_LONG_DRIPS, CityStyle.GRIME_CELLS))
		var lamp: Vector3 = p + n * (side * 0.5 + 0.22) + Vector3.UP * PILLAR_LAMP_Y
		builder.add_box(Transform3D(_basis(n), lamp), Vector3(0.7, 0.2, 0.44), style.dark, false, false)
		builder.add_box(Transform3D(_basis(n), lamp + Vector3.DOWN * 0.11), Vector3(0.55, 0.03, 0.32), style.lamp_warm,
				false, false)
	if h % 2 == 0:
		var n: Vector3 = faces[(h >> 17) % 4]
		_light(p + n * (side * 0.5 + 1.5) + Vector3.UP * (PILLAR_LAMP_Y - 0.6), SODIUM, 2.4, 18.0)


# --- wieże -----------------------------------------------------------------------------------------

## Wieża: dół w slumsach (blok mieszkalny), podest ze sklepami na płycie, szklane piętra i dach.
func _tower(cell: Dictionary) -> void:
	var tower: Dictionary = cell["tower"] as Dictionary
	var rect: Rect2 = tower["rect"] as Rect2
	var height: float = tower["height"] as float
	var h: int = CityStyle.spot_mix(Vector3(rect.get_center().x, 9.0, rect.get_center().y))
	var homes: Array = style.facades[CityStyle.Facade.APARTMENT] as Array
	var offices: Array = style.facades[CityStyle.Facade.CORPORATE] as Array
	var glass: Material = offices[(h >> 4) % offices.size()] as Material
	var roof: Array[Rect2] = []
	for part: Dictionary in UpperCityPlan.tower_parts(tower):
		var r: Rect2 = part["rect"] as Rect2
		var bottom: float = part["bottom"] as float
		var top: float = part["top"] as float
		match part["part"] as StringName:
			&"base":
				_rect_box(r, bottom, top, homes[h % homes.size()] as Material)
				_base_dressing(r, top - UpperCityPlan.THICKNESS - UpperCityPlan.GIRDER.y)
			&"podium":
				_podium(r, bottom, top, h)
			_:
				_rect_box(r, bottom, top, glass)
				_neon(r, bottom, top)
				if top >= height - 0.01:
					roof.append(r)
	_crown(roof, height, h)


## Klimatyzatory i balkony na licach dolnej części wieży (pod płytą), co okno wg hasha.
func _base_dressing(r: Rect2, top: float) -> void:
	for edge: int in 4:
		var face: Array[Vector3] = _face(r, edge)
		var n: Vector3 = face[2]
		var length: float = face[0].distance_to(face[1])
		var dir: Vector3 = (face[1] - face[0]) / length
		var right: Vector3 = Vector3.UP.cross(n)
		var basis: Basis = _basis(n)
		var columns: int = floori((length - 2.0) / 3.4)
		var first: float = (length - columns * 3.4) * 0.5 + 1.7
		for c: int in columns:
			var y: float = CityStyle.STOREY + 1.2
			while y < top - 2.0:
				var at: Vector3 = face[0] + dir * (first + c * 3.4) + Vector3.UP * y
				var hk: int = CityStyle.spot_mix(at)
				if hk % 5 == 0:
					builder.add_box(Transform3D(basis, at + n * 0.25 + Vector3.DOWN * 0.95), Vector3(0.9, 0.6, 0.5),
							style.metal, false)
				elif hk % 9 == 4:
					builder.add_box(Transform3D(basis, at + n * 0.6 + Vector3.DOWN * 1.3), Vector3(2.6, 0.15, 1.2),
							style.concrete, false)
					var rail: Vector3 = at + n * 1.15 + Vector3.DOWN * 0.25
					builder.add_beam(rail - right * 1.25, rail + right * 1.25, Vector2(0.05, 0.05), style.metal, false,
							false)
					for s: float in [-1.0, 1.0]:
						builder.add_beam(at + n * 0.05 + right * s * 1.25 + Vector3.DOWN * 0.25, rail + right * s * 1.25,
								Vector2(0.05, 0.05), style.metal, false, false)
				y += CityStyle.STOREY


## Podest ze sklepami: witryny z podświetlonym pasem, słupki, daszki z cyjanowym brzegiem, reklamy
## i donice z krzewami na tarasie.
func _podium(r: Rect2, bottom: float, top: float, h: int) -> void:
	_rect_box(r, bottom, top, style.concrete)
	var lit: Material = style.shop_lights[h % style.shop_lights.size()]
	for edge: int in 4:
		var face: Array[Vector3] = _face(r, edge)
		var n: Vector3 = face[2]
		var length: float = face[0].distance_to(face[1])
		var width: float = length - 1.4
		if width < 3.0:
			continue
		var dir: Vector3 = (face[1] - face[0]) / length
		var right: Vector3 = Vector3.UP.cross(n)
		var mid: Vector3 = (face[0] + face[1]) * 0.5
		builder.add_quad(mid + n * CityStyle.DECAL + Vector3.UP * (bottom + 1.9), right, Vector3.UP, Vector2(width, 3.2),
				style.shop_glass)
		builder.add_quad(mid + n * CityStyle.DECAL + Vector3.UP * (bottom + 3.8), right, Vector3.UP, Vector2(width, 0.4),
				lit)
		var posts: int = maxi(1, roundi(width / 4.0))
		for k: int in posts + 1:
			var p: Vector3 = mid + dir * (float(k) / posts - 0.5) * width + n * 0.06 + Vector3.UP * (bottom + 1.95)
			builder.add_box(Transform3D(Basis.IDENTITY, p), Vector3(0.14, 3.3, 0.14), style.steel_light, false, false)
		var canopy: Vector3 = mid + n * (CANOPY * 0.5) + Vector3.UP * (bottom + SHOP_HEIGHT + 0.1)
		builder.add_box(Transform3D(_basis(n), canopy), Vector3(width, 0.18, CANOPY), style.steel_light)
		var lip: Vector3 = mid + n * CANOPY + Vector3.UP * (bottom + SHOP_HEIGHT + 0.1)
		builder.add_beam(lip - dir * width * 0.5, lip + dir * width * 0.5, Vector2(0.08, 0.14), style.neon_cyan, false,
				false)
		if (h >> (edge + 3)) % 2 == 0 and width >= 8.0:
			var ad: StandardMaterial3D = style.billboards[(h >> (edge * 2 + 8)) % style.billboards.size()]
			var ad_h: float = 3.0
			var center: Vector3 = mid + n * (CityStyle.DECAL * 2.0) + Vector3.UP * (bottom + 6.6)
			builder.add_box(Transform3D(_basis(n), center - n * 0.02), Vector3(ad_h * 16.0 / 9.0 + 0.3, ad_h + 0.3, 0.1),
					style.dark, false, false)
			builder.add_quad(center + n * 0.04, right, Vector3.UP, Vector2(ad_h * 16.0 / 9.0, ad_h), ad, Rect2(0, 0, 1, 1))
	_terrace(r, top)


## Donice wzdłuż krawędzi tarasu na dachu podestu (kolizja = niska osłona) z krzewami.
func _terrace(r: Rect2, top: float) -> void:
	var inner: Rect2 = r.grow(-0.6)
	var y: float = top + 0.35
	var corners: Array[Vector3] = [Vector3(inner.position.x, y, inner.position.y), Vector3(inner.end.x, y, inner.position.y),
			Vector3(inner.end.x, y, inner.end.y), Vector3(inner.position.x, y, inner.end.y)]
	for k: int in 4:
		var a: Vector3 = corners[k]
		var b: Vector3 = corners[(k + 1) % 4]
		var dir: Vector3 = (b - a).normalized()
		builder.add_beam(a - dir * 0.45, b + dir * 0.45, Vector2(0.9, 0.7), style.planter)
		builder.add_beam(a + Vector3.UP * 0.36, b + Vector3.UP * 0.36, Vector2(0.7, 0.04), style.soil, false, false)
		var count: int = floori(a.distance_to(b) / 2.5)
		for m: int in count:
			var p: Vector3 = a.lerp(b, (m + 0.5) / count) + Vector3.UP * 0.37
			var hk: int = CityStyle.spot_mix(p)
			builder.add_prism(_polygon(p, 0.45 + float(hk % 3) * 0.08, 6, float(hk % 10) * 0.3), p.y,
					p.y + 0.5 + float((hk >> 3) % 4) * 0.12, style.foliage[hk % style.foliage.size()], false)


## Cyjanowe listwy wieży (A1): pas pod górną krawędzią części i pionowe na części narożników.
func _neon(r: Rect2, bottom: float, top: float) -> void:
	var o: Rect2 = r.grow(FacadeKit.NEON_OFFSET)
	var band: float = top - 1.0
	var corners: Array[Vector2] = [o.position, Vector2(o.end.x, o.position.y), o.end, Vector2(o.position.x, o.end.y)]
	for k: int in 4:
		var a: Vector2 = corners[k]
		var b: Vector2 = corners[(k + 1) % 4]
		builder.add_beam(Vector3(a.x, band, a.y), Vector3(b.x, band, b.y), Vector2(FacadeKit.NEON, FacadeKit.NEON * 1.4),
				style.neon_cyan, false, false)
		var spot: int = CityStyle.spot_mix(Vector3(a.x, top, a.y))
		if spot % 4 == 0 or band - bottom < 6.0:
			continue
		var from: float = bottom + 1.5 + float(spot % 3) * (band - bottom) * 0.12
		builder.add_beam(Vector3(a.x, from, a.y), Vector3(a.x, band, a.y), Vector2(FacadeKit.NEON, FacadeKit.NEON),
				style.neon_cyan, false, false)


## Dach wieży: attyka po obrysie (krzyż: bez ścian w środku), na środku lądowisko, ogród albo maszt.
func _crown(rects: Array[Rect2], height: float, h: int) -> void:
	if rects.is_empty():
		return
	for edge: Dictionary in _union_edges(rects):
		var a: Vector2 = edge["a"] as Vector2
		var b: Vector2 = edge["b"] as Vector2
		var n: Vector2 = edge["normal"] as Vector2
		var dir: Vector2 = (b - a).normalized()
		var pa: Vector2 = a - n * 0.15 - dir * (0.3 if edge["cut_a"] else 0.0)
		var pb: Vector2 = b - n * 0.15 + dir * (0.3 if edge["cut_b"] else 0.0)
		var y: float = height + PARAPET * 0.5
		builder.add_beam(Vector3(pa.x, y, pa.y), Vector3(pb.x, y, pb.y), Vector2(0.3, PARAPET), style.concrete)
	var roof: Rect2 = rects[0]
	for k: int in range(1, rects.size()):
		var common: Rect2 = roof.intersection(rects[k])
		if common.has_area():
			roof = common
	var center := Vector3(roof.get_center().x, height, roof.get_center().y)
	var side: float = minf(roof.size.x, roof.size.y)
	var variant: int = (h >> 7) % 3
	if variant == 0 and side >= 11.0:
		_helipad(center, side - 3.0)
		return
	if variant == 2 and side >= 9.0:
		_roof_garden(roof, height, h)
		return
	_antenna(center, h)
	if side >= 9.0:
		for s: float in [-1.0, 1.0]:
			var unit: Vector3 = center + Vector3(s * (roof.size.x * 0.5 - 2.2), 0.8, (roof.size.y * 0.5 - 2.6) * -s)
			builder.add_box(Transform3D(Basis.IDENTITY, unit), Vector3(2.2, 1.6, 3.0), style.machinery)


func _helipad(center: Vector3, size: float) -> void:
	builder.add_box(Transform3D(Basis.IDENTITY, center + Vector3.UP * 0.08), Vector3(size, 0.16, size), style.dark)
	var c: Vector3 = center + Vector3.UP * (0.16 + RoadKit.PAINT_Y)
	_paint(c + Vector3.LEFT * size * 0.15, Vector3.FORWARD, size * 0.4, 0.5, style.paint_white)
	_paint(c + Vector3.RIGHT * size * 0.15, Vector3.FORWARD, size * 0.4, 0.5, style.paint_white)
	_paint(c, Vector3.RIGHT, size * 0.3, 0.45, style.paint_white)
	var radius: float = size * 0.4
	var count: int = 24
	for k: int in count:
		var a0: float = TAU * k / count
		var a1: float = TAU * (k + 0.65) / count
		var p0: Vector3 = c + Vector3(cos(a0), 0.0, sin(a0)) * radius
		var p1: Vector3 = c + Vector3(cos(a1), 0.0, sin(a1)) * radius
		_paint((p0 + p1) * 0.5, (p1 - p0).normalized(), p0.distance_to(p1), 0.35, style.paint_yellow)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			builder.add_box(Transform3D(Basis.IDENTITY, center + Vector3(sx, 0.0, sz) * (size * 0.5 - 0.3) + Vector3.UP * 0.3),
					Vector3(0.25, 0.25, 0.25), style.lamp_red, false, false)


## Maszt z odciągami, talerzami i czerwonymi lampkami.
func _antenna(center: Vector3, h: int) -> void:
	var height: float = 14.0 + float(h % 9)
	builder.add_box(Transform3D(Basis.IDENTITY, center + Vector3.UP * height * 0.5), Vector3(0.5, height, 0.5), style.steel)
	for k: int in 3:
		var angle: float = TAU * k / 3.0 + float(h % 7)
		var anchor: Vector3 = center + Vector3(cos(angle), 0.0, sin(angle)) * 3.8
		builder.add_beam(anchor, center + Vector3.UP * height * 0.6, Vector2(0.04, 0.04), style.cable, false, false)
		builder.add_box(Transform3D(Basis(Vector3.UP, -angle), center + Vector3(cos(angle), 0.0, sin(angle)) * 0.6
				+ Vector3.UP * (height * 0.45 + k * 1.6)), Vector3(0.9, 0.9, 0.12), style.steel_light, false, false)
	for y: float in [height * 0.5, height + 0.2]:
		builder.add_box(Transform3D(Basis.IDENTITY, center + Vector3.UP * y), Vector3(0.3, 0.3, 0.3), style.lamp_red,
				false, false)


func _roof_garden(roof: Rect2, height: float, h: int) -> void:
	var lawn: Rect2 = roof.grow(-1.5)
	_rect_box(lawn, height, height + 0.35, style.planter)
	_rect_box(lawn.grow(-0.25), height + 0.35, height + 0.4, style.foliage[1], false, false)
	for k: int in 2 + h % 2:
		var uv := Vector2(0.3 + 0.4 * float(k % 2), 0.3 + 0.4 * float(k >= 2))
		_tree(Vector3(lawn.position.x + lawn.size.x * uv.x, height + 0.4, lawn.position.y + lawn.size.y * uv.y), 0.8,
				h >> k)


# --- place -----------------------------------------------------------------------------------------

func _plaza(cell: Dictionary) -> void:
	var block: Rect2 = block_rect(cell)
	var h: int = CityStyle.spot_mix(Vector3(block.get_center().x, DECK + 5.0, block.get_center().y))
	if h % 2 == 0:
		_park(block, h)
	else:
		_square(block, h)


## Park: cztery podniesione grządki z drzewami, ścieżki na krzyż, ławki przy ścieżkach.
func _park(block: Rect2, h: int) -> void:
	var path: float = 3.5
	var margin: float = 1.0
	var bed := Vector2((block.size.x - path) * 0.5 - margin, (block.size.y - path) * 0.5 - margin)
	var center := Vector3(block.get_center().x, DECK, block.get_center().y)
	for i: int in 2:
		for j: int in 2:
			var pos := Vector2(block.position.x + margin + i * (bed.x + path), block.position.y + margin + j * (bed.y + path))
			_bed(Rect2(pos, bed), h >> (i * 2 + j))
	var dirs: Array[Vector3] = [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]
	for k: int in 4:
		var d: Vector3 = dirs[k]
		var side: Vector3 = Vector3.UP.cross(d)
		var pos: Vector3 = center + d * (path * 0.5 + 4.0) + side * (path * 0.5 - 0.35)
		_bench(pos, -side)
		if (h >> (k + 5)) % 2 == 0:
			_spot(pos + d * 1.7, -side)


## Podniesiona grządka (kolizja) z trawą i 2–3 drzewami.
func _bed(r: Rect2, h: int) -> void:
	_rect_box(r, DECK, DECK + 0.45, style.planter)
	_rect_box(r.grow(-0.25), DECK + 0.45, DECK + 0.5, style.foliage[1], false, false)
	var places: Array[Vector2] = [Vector2(0.3, 0.32), Vector2(0.7, 0.66), Vector2(0.34, 0.74)]
	for k: int in 2 + h % 2:
		var uv: Vector2 = places[k] + Vector2(float((h >> (k + 3)) % 3 - 1), float((h >> (k + 6)) % 3 - 1)) * 0.05
		_tree(Vector3(r.position.x + r.size.x * uv.x, DECK + 0.5, r.position.y + r.size.y * uv.y),
				1.0 + float((h >> (k + 9)) % 3) * 0.15, h >> k)


## Skwer: fontanna, ławki dookoła, donice z drzewami w narożnikach, w jednym narożniku kiosk.
func _square(block: Rect2, h: int) -> void:
	var center := Vector3(block.get_center().x, DECK, block.get_center().y)
	_fountain(center)
	var dirs: Array[Vector3] = [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]
	for k: int in 4:
		_bench(center + dirs[k] * 6.2, -dirs[k])
	var d: Vector3 = dirs[(h >> 6) % 4]
	_spot(center + d * 6.2 + Vector3.UP.cross(d) * 1.8, -d)
	var corners: Array[Vector2] = [block.position + Vector2(3.0, 3.0), Vector2(block.end.x - 3.0, block.position.y + 3.0),
			block.end - Vector2(3.0, 3.0), Vector2(block.position.x + 3.0, block.end.y - 3.0)]
	var kiosk: int = (h >> 3) % 4
	for k: int in 4:
		var c := Vector3(corners[k].x, DECK, corners[k].y)
		if k != kiosk:
			_planter_tree(c, h >> (k * 2))
			continue
		var facing: Vector3 = Vector3(center.x - c.x, 0.0, center.z - c.z).normalized()
		_kiosk(c, facing, h)
		_spot(c + Vector3.UP.cross(facing) * 2.6 + facing * 0.6, facing)


func _fountain(center: Vector3) -> void:
	builder.add_cylinder(Transform3D(Basis.IDENTITY, center + Vector3.UP * 0.3), 4.2, 0.6, style.planter)
	builder.add_cylinder(Transform3D(Basis.IDENTITY, center + Vector3.UP * 0.61), 3.9, 0.04, style.shop_glass, false)
	builder.add_cylinder(Transform3D(Basis.IDENTITY, center + Vector3.UP * 1.9), 0.45, 2.6, style.steel_light)
	builder.add_cylinder(Transform3D(Basis.IDENTITY, center + Vector3.UP * 2.6), 0.5, 0.12, style.neon_cyan, false)


## Donica z drzewem (kolizja: niska osłona).
func _planter_tree(c: Vector3, h: int) -> void:
	builder.add_box(Transform3D(Basis.IDENTITY, c + Vector3.UP * 0.4), Vector3(2.4, 0.8, 2.4), style.planter)
	builder.add_box(Transform3D(Basis.IDENTITY, c + Vector3.UP * 0.81), Vector3(2.0, 0.04, 2.0), style.soil, false, false)
	_tree(c + Vector3.UP * 0.8, 0.9 + float(h % 3) * 0.12, h)


## Kiosk ze szklanymi ścianami, ladą, podświetlonym pasem i daszkiem z neonem; przodem do `facing`.
func _kiosk(pos: Vector3, facing: Vector3, h: int) -> void:
	var basis: Basis = _basis(facing)
	builder.add_box(Transform3D(basis, pos + Vector3.UP * 1.3), Vector3(3.0, 2.6, 2.2), style.shop_glass)
	builder.add_box(Transform3D(basis, pos + Vector3.UP * 2.75), Vector3(3.6, 0.3, 2.8), style.steel_light)
	builder.add_box(Transform3D(basis, pos + Vector3.UP * 2.35 + facing * 1.12), Vector3(3.0, 0.3, 0.04),
			style.shop_lights[h % style.shop_lights.size()], false, false)
	builder.add_box(Transform3D(basis, pos + Vector3.UP * 2.95 + facing * 1.41), Vector3(3.6, 0.08, 0.04),
			style.neon_cyan, false, false)
	builder.add_box(Transform3D(basis, pos + Vector3.UP * 0.5 + facing * 1.25), Vector3(2.4, 1.0, 0.3), style.steel_light,
			false)


## Ławka przodem do `facing` (siedzisko, oparcie od strony −`facing`, nogi) z kolizją całej bryły.
func _bench(pos: Vector3, facing: Vector3) -> void:
	var basis: Basis = _basis(facing)
	builder.add_box(Transform3D(basis, pos + Vector3.UP * 0.45), Vector3(1.8, 0.08, 0.45), style.plywood, false)
	builder.add_box(Transform3D(basis, pos + Vector3.UP * 0.75 - facing * 0.22), Vector3(1.8, 0.42, 0.06), style.plywood,
			false)
	for s: float in [-0.75, 0.75]:
		builder.add_box(Transform3D(basis, pos + basis.x * s + Vector3.UP * 0.22), Vector3(0.08, 0.44, 0.42),
				style.steel_light, false, false)
	builder.add_collision_box(Transform3D(basis, pos + Vector3.UP * 0.5), Vector3(1.8, 1.0, 0.5))


## Drzewo: pień z kolizją i korona z trzech ośmiokątnych warstw (bez kolizji), obrót z hasha.
func _tree(foot: Vector3, size: float, h: int) -> void:
	var trunk: float = 2.8 * size
	builder.add_cylinder(Transform3D(Basis.IDENTITY, foot + Vector3.UP * trunk * 0.5), 0.18 * size, trunk, style.bark)
	var leaves: Material = style.foliage[h % style.foliage.size()]
	var angle: float = float(h % 16) * 0.2
	# Warstwy korony: promień, początek nad pniem, wysokość (× rozmiar drzewa).
	var layers: Array[Vector3] = [Vector3(1.6, -0.5, 0.7), Vector3(2.2, 0.2, 1.3), Vector3(1.5, 1.5, 0.9)]
	for layer: Vector3 in layers:
		var y: float = foot.y + trunk + layer.y * size
		builder.add_prism(_polygon(foot, layer.x * size, 8, angle), y, y + layer.z * size, leaves, false)
		angle += 0.4


func _spot(pos: Vector3, facing: Vector3) -> void:
	spots.append(Transform3D(_basis(-facing), pos))


# --- kładki i windy --------------------------------------------------------------------------------

## Kładka między wieżami: pomost z kolizją, szklane balustrady, daszek na ramach, neon pod krawędziami,
## drzwi na licach wież.
func _bridge(bridge: Dictionary) -> void:
	var a: Vector3 = bridge["a"] as Vector3
	var b: Vector3 = bridge["b"] as Vector3
	var width: float = bridge["width"] as float
	var length: float = a.distance_to(b)
	var dir: Vector3 = (b - a) / length
	var side: Vector3 = Vector3.UP.cross(dir)
	builder.add_beam(a - dir * 0.3 + Vector3.DOWN * 0.3, b + dir * 0.3 + Vector3.DOWN * 0.3, Vector2(width, 0.6),
			style.steel_light)
	for s: float in [-1.0, 1.0]:
		var off: Vector3 = side * s * (width * 0.5 - 0.15)
		_balustrade(a + off, b + off, [])
		var neon: Vector3 = side * s * (width * 0.5 + 0.02) + Vector3.DOWN * 0.5
		builder.add_beam(a + neon, b + neon, Vector2(0.08, 0.1), style.neon_cyan, false, false)
	builder.add_beam(a + Vector3.UP * BRIDGE_ROOF, b + Vector3.UP * BRIDGE_ROOF, Vector2(width, 0.05), style.glass, false,
			false)
	var frames: int = maxi(1, roundi(length / 3.0))
	for k: int in frames + 1:
		var p: Vector3 = a.lerp(b, float(k) / frames)
		for s: float in [-1.0, 1.0]:
			var post: Vector3 = p + side * s * (width * 0.5 - 0.08)
			builder.add_box(Transform3D(Basis.IDENTITY, post + Vector3.UP * BRIDGE_ROOF * 0.5),
					Vector3(0.12, BRIDGE_ROOF, 0.12), style.steel_light, false, false)
		builder.add_beam(p - side * width * 0.5 + Vector3.UP * BRIDGE_ROOF, p + side * width * 0.5 + Vector3.UP * BRIDGE_ROOF,
				Vector2(0.12, 0.16), style.steel_light, false, false)
	for end: int in 2:
		var at: Vector3 = a if end == 0 else b
		var n: Vector3 = dir if end == 0 else -dir
		builder.add_quad(at + n * CityStyle.DECAL + Vector3.UP * 1.4, Vector3.UP.cross(n), Vector3.UP, Vector2(2.4, 2.8),
				style.shop_glass)
		var lintel: Vector3 = at + n * 0.04 + Vector3.UP * 2.95
		builder.add_beam(lintel - Vector3.UP.cross(n) * 1.3, lintel + Vector3.UP.cross(n) * 1.3, Vector2(0.08, 0.1),
				style.neon_cyan, false, false)


## Szyb windy: żółte słupy z kolizją, stężenia z trzech stron (wyjście otwarte), maszynownia, podest nad
## szczeliną przy płycie, taśmy ostrzegawcze na dole i na górze, lampy na szczycie.
func _lift_shaft(lift: Dictionary) -> void:
	var foot: Vector3 = lift["foot"] as Vector3
	var exit: Vector3 = lift["exit"] as Vector3
	var side: Vector3 = Vector3.UP.cross(exit)
	var size: float = UpperCityPlan.LIFT
	var half: float = size * 0.5 + 0.3
	var top: float = DECK + 4.4
	var height: float = top - foot.y
	var posts: Array[Vector3] = []
	for e: float in [1.0, -1.0]:
		for s: float in [-1.0, 1.0]:
			posts.append(foot + exit * e * half + side * s * half)
	for p: Vector3 in posts:
		builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3.UP * height * 0.5), Vector3(0.35, height, 0.35),
				style.crane_paint)
	# Stężenia: z tyłu i po bokach (posty: 0/1 = przód, 2/3 = tył).
	var pairs: Array[Vector2i] = [Vector2i(2, 3), Vector2i(0, 2), Vector2i(1, 3)]
	var y: float = 2.6
	var flip: bool = false
	while y + 6.0 <= height:
		for pair: Vector2i in pairs:
			var p0: Vector3 = posts[pair.x] + Vector3.UP * (y if not flip else y + 6.0)
			var p1: Vector3 = posts[pair.y] + Vector3.UP * (y + 6.0 if not flip else y)
			builder.add_beam(p0, p1, Vector2(0.14, 0.14), style.crane_paint, false, false)
			builder.add_beam(posts[pair.x] + Vector3.UP * y, posts[pair.y] + Vector3.UP * y, Vector2(0.16, 0.16),
					style.crane_paint, false, false)
		y += 6.0
		flip = not flip
	builder.add_box(Transform3D(_basis(exit), foot + Vector3.UP * (height + 0.7)), Vector3(size + 1.0, 1.4, size + 1.0),
			style.steel)
	for k: int in 2:
		builder.add_box(Transform3D(Basis.IDENTITY, posts[k] + Vector3.UP * (height + 1.6)), Vector3(0.3, 0.3, 0.3),
				style.lamp_warm, false, false)
	var landing: Vector3 = foot + exit * (size * 0.5 + UpperCityPlan.LIFT_GAP * 0.5)
	builder.add_box(Transform3D(_basis(exit), Vector3(landing.x, DECK - 0.1, landing.z)),
			Vector3(size, 0.2, UpperCityPlan.LIFT_GAP), style.grating)
	var stripe := CityStyle.trim_uv(CityStyle.TRIM_HAZARD_YELLOW, size + 0.6)
	builder.add_quad(foot + exit * (half + 0.5) + Vector3.UP * CityStyle.DECAL, side, exit, Vector2(size + 0.6, 0.3),
			style.trim, stripe)
	var top_stripe: Vector3 = foot + exit * (size * 0.5 + UpperCityPlan.LIFT_GAP + 0.5)
	builder.add_quad(Vector3(top_stripe.x, DECK + CityStyle.DECAL, top_stripe.z), side, exit, Vector2(size + 0.6, 0.3),
			style.trim, stripe)
	_light(foot + exit * (half + 1.5) + Vector3.UP * 3.5, SODIUM, 1.8, 12.0)


# --- pomocnicze ------------------------------------------------------------------------------------

func _box(center: Vector3, size: Vector3, mat: Material, collide: bool = true, shadow: bool = true) -> void:
	builder.add_box(Transform3D(Basis.IDENTITY, center), size, mat, collide, shadow)


## Prostopadłościan nad prostokątem `rect` (xz) od `bottom` do `top`.
func _rect_box(rect: Rect2, bottom: float, top: float, mat: Material, collide: bool = true,
		shadow: bool = true) -> void:
	if rect.size.x < 0.01 or rect.size.y < 0.01 or top - bottom < 0.01:
		return
	var c: Vector2 = rect.get_center()
	builder.add_box(Transform3D(Basis.IDENTITY, Vector3(c.x, (bottom + top) * 0.5, c.y)),
			Vector3(rect.size.x, top - bottom, rect.size.y), mat, collide, shadow)


func _rect_collision(rect: Rect2, bottom: float, top: float) -> void:
	if rect.size.x < 0.01 or rect.size.y < 0.01:
		return
	var c: Vector2 = rect.get_center()
	builder.add_collision_box(Transform3D(Basis.IDENTITY, Vector3(c.x, (bottom + top) * 0.5, c.y)),
			Vector3(rect.size.x, top - bottom, rect.size.y))


## Ciepłe światło bez cieni, zanikające z odległością (tylko z rodzicem świateł).
func _light(pos: Vector3, color: Color, energy: float, light_range: float) -> void:
	if lights_parent == null:
		return
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = LIGHT_FADE
	light.distance_fade_length = 15.0
	light.position = pos
	lights_parent.add_child(light)


## Prostokąt pomniejszony z boków (0 = W, 1 = E, 2 = N, 3 = S) o `street` (bok z ulicą) albo `edge`.
static func _shrink(rect: Rect2, sides: Array[bool], street: float, edge: float) -> Rect2:
	var w: float = street if sides[0] else edge
	var e: float = street if sides[1] else edge
	var n: float = street if sides[2] else edge
	var s: float = street if sides[3] else edge
	return Rect2(rect.position.x + w, rect.position.y + n, rect.size.x - w - e, rect.size.y - n - s)


## Prostokąt `outer` bez leżącego w nim `hole`: cztery pasy.
static func _ring(outer: Rect2, hole: Rect2) -> Array[Rect2]:
	return [Rect2(outer.position.x, outer.position.y, outer.size.x, hole.position.y - outer.position.y),
			Rect2(outer.position.x, hole.end.y, outer.size.x, outer.end.y - hole.end.y),
			Rect2(outer.position.x, hole.position.y, hole.position.x - outer.position.x, hole.size.y),
			Rect2(hole.end.x, hole.position.y, outer.end.x - hole.end.x, hole.size.y)]


## Lico prostokąta (0 = W, 1 = E, 2 = N, 3 = S): początek i koniec (y = 0, rosnąco) i normalna na zewnątrz.
static func _face(r: Rect2, edge: int) -> Array[Vector3]:
	match edge:
		0:
			return [Vector3(r.position.x, 0.0, r.position.y), Vector3(r.position.x, 0.0, r.end.y), Vector3.LEFT]
		1:
			return [Vector3(r.end.x, 0.0, r.position.y), Vector3(r.end.x, 0.0, r.end.y), Vector3.RIGHT]
		2:
			return [Vector3(r.position.x, 0.0, r.position.y), Vector3(r.end.x, 0.0, r.position.y), Vector3.FORWARD]
	return [Vector3(r.position.x, 0.0, r.end.y), Vector3(r.end.x, 0.0, r.end.y), Vector3.BACK]


## Obrys sumy prostokątów: odcinki krawędzi poza innymi prostokątami {a, b, normal, cut_a, cut_b}
## (cut = koniec ucięty przez inny prostokąt, czyli narożnik wklęsły).
static func _union_edges(rects: Array[Rect2]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for k: int in rects.size():
		for edge: int in 4:
			var face: Array[Vector3] = _face(rects[k], edge)
			var along_x: bool = absf(face[2].z) > 0.5
			var fixed: float = face[0].z if along_x else face[0].x
			var lo: float = face[0].x if along_x else face[0].z
			var hi: float = face[1].x if along_x else face[1].z
			var cuts: Array[Vector2] = []
			for m: int in rects.size():
				if m == k:
					continue
				var o: Rect2 = rects[m]
				var c0: float = o.position.y if along_x else o.position.x
				var c1: float = o.end.y if along_x else o.end.x
				if fixed > c0 + 0.01 and fixed < c1 - 0.01:
					cuts.append(Vector2(o.position.x, o.end.x) if along_x else Vector2(o.position.y, o.end.y))
			for span: Vector2 in _spans(Vector2(lo, hi), cuts):
				if span.y - span.x < 0.05:
					continue
				var a := Vector2(span.x, fixed) if along_x else Vector2(fixed, span.x)
				var b := Vector2(span.y, fixed) if along_x else Vector2(fixed, span.y)
				result.append({"a": a, "b": b, "normal": Vector2(face[2].x, face[2].z), "cut_a": span.x > lo + 0.01,
						"cut_b": span.y < hi - 0.01})
	return result


## Przedział `whole` bez przedziałów `cuts`.
static func _spans(whole: Vector2, cuts: Array[Vector2]) -> Array[Vector2]:
	var spans: Array[Vector2] = [whole]
	for cut: Vector2 in cuts:
		var next: Array[Vector2] = []
		for span: Vector2 in spans:
			if cut.y <= span.x or cut.x >= span.y:
				next.append(span)
				continue
			if cut.x > span.x:
				next.append(Vector2(span.x, cut.x))
			if cut.y < span.y:
				next.append(Vector2(cut.y, span.y))
		spans = next
	return spans


static func _line_index(lines: Array[float], value: float) -> int:
	for k: int in lines.size():
		if absf(lines[k] - value) < 0.01:
			return k
	return -1


## Wielokąt foremny (xz) wokół `center`.
static func _polygon(center: Vector3, radius: float, sides: int, angle: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for k: int in sides:
		var a: float = angle + TAU * k / sides
		points.append(Vector2(center.x + cos(a) * radius, center.z + sin(a) * radius))
	return points


## Baza z osią z wzdłuż `dir` (poziomo).
static func _basis(dir: Vector3) -> Basis:
	var fwd := Vector3(dir.x, 0.0, dir.z).normalized()
	var right: Vector3 = Vector3.UP.cross(fwd).normalized()
	return Basis(right, Vector3.UP, fwd)
