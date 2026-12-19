class_name UpperCityPlan
extends RefCounted
## Dzielnica dwupoziomowa (GDD: Górne Miasto nad slumsami; koncepty J2–J4): płyta Górnego Miasta na
## wysokości `WorldPlan.UPPER_DECK` przykrywa całe slumsy. Siatka komórek co `CELL` od wschodniej
## i północnej krawędzi slumsów; na liniach siatki ulice na płycie, pod nimi dźwigary na filarach
## (skrzyżowania linii) i alejki slumsów. Komórka to wieża (przebija płytę: dolne piętra należą do slumsów,
## podest ze sklepami i szklane piętra do Górnego Miasta), plac albo dziura w płycie (widok na slumsy,
## światło w dół). Odnoga SW obwodnicy przechodzi pod płytą po przekątnej: wzdłuż niej nie ma wież ani
## filarów. Windy łączą slumsy z płytą (w dziurach i przy krawędziach od strony obwodnicy), kładki łączą
## sąsiednie wieże. Czyste dane (bez geometrii), losowania z osobnego ziarna (`random_seed + 1616`).

enum Kind { TOWER, PLAZA, HOLE }
## Wieża: prostopadłościan z węższym szczytem, krzyż (ramiona nad podestem, J1) albo uskoki.
enum Shape { BLOCK, CROSS, STEPPED }

## Grubość płyty (m) i krok siatki.
const THICKNESS: float = 2.4
const CELL: float = 48.0
## Ulica na płycie (oś na linii siatki): cała szerokość z chodnikami i sama jezdnia.
const STREET: float = 16.0
const ROAD: float = 9.0
## Krawędź dziury tyle metrów od linii siatki (za chodnikiem ulicy).
const HOLE_INSET: float = 9.0
## Filar (bok słupa) na skrzyżowaniu linii; dźwigar pod linią (szerokość, wysokość pod płytą).
const PILLAR: float = 5.0
const GIRDER := Vector2(3.0, 3.2)
## Alejka slumsów pod ulicą Górnego Miasta (szerokość, oś na linii siatki).
const LANE: float = 9.0
## Wieże: bok (m), wysokość całkowita, podest ze sklepami nad płytą i o ile wystaje poza wieżę.
const TOWER_SIDE := Vector2(20.0, 27.0)
const TOWER_HEIGHT := Vector2(100.0, 175.0)
const PODIUM: float = 9.0
const PODIUM_MARGIN: float = 2.5
## Pas wzdłuż odnóg wiaduktu (od osi): bez wież i filarów.
const SPUR_CLEAR: float = 12.0
## Windy: bok kabiny, odstęp od krawędzi płyty, najwięcej wind w dziurach, odstęp między windami.
const LIFT: float = 4.0
const LIFT_GAP: float = 0.4
const HOLE_LIFTS: int = 4
const LIFT_SPACING: float = 110.0
## Kładki między sąsiednimi wieżami: szerokość pomostu i szansa na parę wież.
const BRIDGE_WIDTH: float = 5.0
const BRIDGE_CHANCE: float = 0.55

var world: WorldPlan
## Linie siatki: x z zachodu na wschód, z z północy na południe.
var x_lines: Array[float] = []
var z_lines: Array[float] = []
## Komórki: {cell: Vector2i, rect: Rect2 (xz), kind: Kind, hole: Rect2 (otwór; dla HOLE), tower: Dictionary
## (dla TOWER: rect, cell_rect, height, shape, setback)}.
var cells: Array[Dictionary] = []
## Odcinki linii siatki z komórką z co najmniej jednej strony: {a, b: Vector2 (xz), normal: Vector2 (od
## komórki `before` do `after`), before, after: indeks komórki albo −1}. Obie strony = ulica na płycie,
## jedna = krawędź płyty.
var segments: Array[Dictionary] = []
## Filary (y = 0, środek słupa); przy krawędzi płyty cofnięte pod płytę.
var pillars: Array[Vector3] = []
## Windy: {foot: Vector3 (środek podłogi kabiny na dole), top: float (wierzch płyty), exit: Vector3 (wyjście
## na płytę), cell: indeks komórki, edge: Vector2 (normalna krawędzi płyty albo dziury przy windzie)}.
var lifts: Array[Dictionary] = []
## Kładki między wieżami: {a, b: Vector3 (środki końców na licach wież, y = podłoga), width}.
var bridges: Array[Dictionary] = []

var _index: Dictionary = {}
## Linia z północną krawędzią wschodniej części (wejścia od strony obwodnicy).
var _north: float = 0.0


func _init(world_plan: WorldPlan) -> void:
	world = world_plan
	var x: float = WorldPlan.RAIL_X - 22.0
	x_lines.append(x)
	while x - CELL >= -WorldPlan.HALF + 10.0:
		x -= CELL
		x_lines.push_front(x)
	_north = world.ring_outer() + WorldPlan.OPEN_BAND * 0.5 + 6.0
	var top: float = WorldPlan.SLUMS_NORTH + 2.0
	var z: float = _north
	z_lines.append(z)
	while z - CELL > top + CELL * 0.5:
		z -= CELL
		z_lines.push_front(z)
	z_lines.push_front(top)
	z = _north
	while z + CELL <= WorldPlan.HALF - 10.0:
		z += CELL
		z_lines.append(z)


func plan(rng: RandomNumberGenerator) -> void:
	_plan_cells(rng)
	_plan_segments()
	_plan_pillars()
	_plan_lifts(rng)
	_plan_bridges(rng)


## Indeks komórki (i, j) albo −1.
func cell_index(i: int, j: int) -> int:
	return int(_index.get(Vector2i(i, j), -1))


## Indeks komórki pod punktem (xz) albo −1.
func cell_index_at(pos: Vector3) -> int:
	var i: int = _find(x_lines, pos.x)
	var j: int = _find(z_lines, pos.z)
	if i < 0 or j < 0:
		return -1
	return cell_index(i, j)


## Obrys całej płyty (prostokąty komórek tworzą L).
func bounds() -> Rect2:
	var result := Rect2()
	for k: int in cells.size():
		result = (cells[k]["rect"] as Rect2) if k == 0 else result.merge(cells[k]["rect"] as Rect2)
	return result


## Płyta jako prostokąty: rzędy komórek scalone, a kolejne rzędy o tym samym zasięgu x w jeden prostokąt
## (płyta w kształcie L = dwa prostokąty).
func slab_rects() -> Array[Rect2]:
	var rows: Array[Rect2] = []
	for j: int in z_lines.size() - 1:
		var row := Rect2()
		var found: bool = false
		for cell: Dictionary in cells:
			if (cell["cell"] as Vector2i).y != j:
				continue
			row = (cell["rect"] as Rect2) if not found else row.merge(cell["rect"] as Rect2)
			found = true
		if found:
			rows.append(row)
	var result: Array[Rect2] = []
	for row: Rect2 in rows:
		var last: int = result.size() - 1
		if last >= 0 and is_equal_approx(result[last].position.x, row.position.x) \
				and is_equal_approx(result[last].end.x, row.end.x) and is_equal_approx(result[last].end.y, row.position.y):
			result[last] = result[last].merge(row)
		else:
			result.append(row)
	return result


## Czy punkt (xz) leży na płycie (w komórce i poza otworem dziury).
func on_slab(pos: Vector3) -> bool:
	var index: int = cell_index_at(pos)
	if index < 0:
		return false
	var cell: Dictionary = cells[index]
	return cell["kind"] != Kind.HOLE or not (cell["hole"] as Rect2).has_point(Vector2(pos.x, pos.z))


## Podest wieży: wieża poszerzona o `PODIUM_MARGIN`, ale bez wchodzenia na ulicę.
static func podium_rect(tower: Dictionary) -> Rect2:
	var block: Rect2 = (tower["cell_rect"] as Rect2).grow(-(STREET * 0.5 + 0.5))
	return (tower["rect"] as Rect2).grow(PODIUM_MARGIN).intersection(block)


## Bryły wieży od dołu: {rect, bottom, top, part}: &"base" (pod płytą, slumsy), &"podium" (sklepy na płycie),
## &"shaft" i &"top" (szklane piętra; krzyż = dwa ramiona na poziom).
static func tower_parts(tower: Dictionary) -> Array[Dictionary]:
	var rect: Rect2 = tower["rect"] as Rect2
	var height: float = tower["height"] as float
	var setback: float = tower["setback"] as float
	var deck: float = WorldPlan.UPPER_DECK
	var shaft: float = deck + PODIUM
	var parts: Array[Dictionary] = [
		{"rect": rect, "bottom": 0.0, "top": deck, "part": &"base"},
		{"rect": podium_rect(tower), "bottom": deck, "top": shaft, "part": &"podium"},
	]
	match tower["shape"] as Shape:
		Shape.CROSS:
			for arm: Rect2 in _cross(rect, 0.56):
				parts.append({"rect": arm, "bottom": shaft, "top": setback, "part": &"shaft"})
			for arm: Rect2 in _cross(rect.grow(-2.5), 0.5):
				parts.append({"rect": arm, "bottom": setback, "top": height, "part": &"top"})
		Shape.STEPPED:
			var mid: float = lerpf(shaft, setback, 0.55)
			parts.append({"rect": rect, "bottom": shaft, "top": mid, "part": &"shaft"})
			parts.append({"rect": rect.grow(-3.0), "bottom": mid, "top": setback, "part": &"shaft"})
			parts.append({"rect": rect.grow(-6.0), "bottom": setback, "top": height, "part": &"top"})
		_:
			parts.append({"rect": rect, "bottom": shaft, "top": setback, "part": &"shaft"})
			parts.append({"rect": rect.grow(-3.0), "bottom": setback, "top": height, "part": &"top"})
	return parts


## Obrysy wieży na wysokości `y` (puste nad dachem).
static func rects_at(tower: Dictionary, y: float) -> Array[Rect2]:
	var result: Array[Rect2] = []
	for part: Dictionary in tower_parts(tower):
		if y >= (part["bottom"] as float) and y < (part["top"] as float):
			result.append(part["rect"] as Rect2)
	return result


# --- plan -----------------------------------------------------------------------------------------

func _plan_cells(rng: RandomNumberGenerator) -> void:
	for j: int in z_lines.size() - 1:
		for i: int in x_lines.size() - 1:
			var rect := Rect2(x_lines[i], z_lines[j], x_lines[i + 1] - x_lines[i], z_lines[j + 1] - z_lines[j])
			var center := Vector3(rect.get_center().x, 0.0, rect.get_center().y)
			if world.district_at(center) != &"slums":
				continue
			var roll: float = rng.randf()
			var kind: Kind = Kind.TOWER if roll < 0.42 else (Kind.PLAZA if roll < 0.72 else Kind.HOLE)
			var tower: Dictionary = {}
			if kind == Kind.TOWER:
				tower = _tower(rect, rng)
				# Nad odnogą wiaduktu (po przekątnej) zamiast wieży plac albo dziura.
				if not _clear_of_spur(tower["rect"] as Rect2, SPUR_CLEAR):
					tower = {}
					kind = Kind.HOLE if rng.randf() < 0.45 else Kind.PLAZA
			_index[Vector2i(i, j)] = cells.size()
			cells.append({"cell": Vector2i(i, j), "rect": rect, "kind": kind, "hole": rect.grow(-HOLE_INSET),
					"tower": tower})


func _tower(cell_rect: Rect2, rng: RandomNumberGenerator) -> Dictionary:
	var sx: float = rng.randf_range(TOWER_SIDE.x, TOWER_SIDE.y)
	var sz: float = clampf(sx * rng.randf_range(0.85, 1.15), TOWER_SIDE.x, TOWER_SIDE.y)
	var center: Vector2 = cell_rect.get_center() + Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
	var rect := Rect2(center - Vector2(sx, sz) * 0.5, Vector2(sx, sz))
	rect = rect.intersection(cell_rect.grow(-(STREET * 0.5 + 1.0)))
	var height: float = rng.randf_range(TOWER_HEIGHT.x, TOWER_HEIGHT.y)
	var roll: float = rng.randf()
	var shape: Shape = Shape.BLOCK if roll < 0.5 else (Shape.CROSS if roll < 0.75 else Shape.STEPPED)
	var setback: float = height * (rng.randf_range(0.7, 0.8) if shape == Shape.STEPPED else rng.randf_range(0.74, 0.86))
	return {"rect": rect, "cell_rect": cell_rect, "height": height, "shape": shape, "setback": setback}


func _plan_segments() -> void:
	for j: int in z_lines.size():
		for i: int in x_lines.size() - 1:
			_segment(Vector2(x_lines[i], z_lines[j]), Vector2(x_lines[i + 1], z_lines[j]), Vector2(0.0, 1.0),
					cell_index(i, j - 1), cell_index(i, j))
	for i: int in x_lines.size():
		for j: int in z_lines.size() - 1:
			_segment(Vector2(x_lines[i], z_lines[j]), Vector2(x_lines[i], z_lines[j + 1]), Vector2(1.0, 0.0),
					cell_index(i - 1, j), cell_index(i, j))


func _segment(a: Vector2, b: Vector2, normal: Vector2, before: int, after: int) -> void:
	if before < 0 and after < 0:
		return
	segments.append({"a": a, "b": b, "normal": normal, "before": before, "after": after})


## Filary na skrzyżowaniach linii; przy krawędzi płyty cofnięte pod płytę, bez filarów przy odnogach.
func _plan_pillars() -> void:
	var push: float = PILLAR * 0.5 + 0.5
	for j: int in z_lines.size():
		for i: int in x_lines.size():
			var nw: bool = cell_index(i - 1, j - 1) >= 0
			var ne: bool = cell_index(i, j - 1) >= 0
			var sw: bool = cell_index(i - 1, j) >= 0
			var se: bool = cell_index(i, j) >= 0
			if not (nw or ne or sw or se):
				continue
			var p := Vector3(x_lines[i], 0.0, z_lines[j])
			if not nw and not sw:
				p.x += push
			if not ne and not se:
				p.x -= push
			if not nw and not ne:
				p.z += push
			if not sw and not se:
				p.z -= push
			if world.near_spur(p, SPUR_CLEAR + PILLAR * 0.5):
				continue
			pillars.append(p)


## Windy: dwie przy krawędziach płyty od strony obwodnicy (wejście z placu przy bazarze), reszta w dziurach.
func _plan_lifts(rng: RandomNumberGenerator) -> void:
	var north_row: int = z_lines.find(_north)
	if north_row >= 0:
		_edge_lift(cell_index(x_lines.size() - 2, north_row), Vector2(0.0, -1.0))
	if north_row >= 2:
		var row: int = north_row - 2
		for i: int in range(x_lines.size() - 2, -1, -1):
			if cell_index(i, row) >= 0:
				_edge_lift(cell_index(i, row), Vector2(1.0, 0.0))
				break
	var holes: Array[int] = []
	for k: int in cells.size():
		if cells[k]["kind"] == Kind.HOLE:
			holes.append(k)
	for k: int in range(holes.size() - 1, 0, -1):
		var swap: int = rng.randi() % (k + 1)
		var tmp: int = holes[k]
		holes[k] = holes[swap]
		holes[swap] = tmp
	var placed: int = 0
	for index: int in holes:
		if placed >= HOLE_LIFTS:
			break
		var hole: Rect2 = cells[index]["hole"] as Rect2
		var first: int = rng.randi() % 4
		for t: int in 4:
			var normal: Vector2 = [Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0), Vector2(0, 1)][(first + t) % 4] as Vector2
			# Winda stoi w otworze przy jego krawędzi `normal`, wysiada się na płytę (na zewnątrz otworu).
			var mid: Vector2 = hole.get_center() + normal * hole.size * 0.5
			var at2: Vector2 = mid - normal * (LIFT * 0.5 + LIFT_GAP)
			var foot := Vector3(at2.x, RoadKit.CURB, at2.y)
			if world.near_spur(foot, SPUR_CLEAR + LIFT) or not _lift_spaced(foot):
				continue
			lifts.append({"foot": foot, "top": WorldPlan.UPPER_DECK, "exit": Vector3(normal.x, 0.0, normal.y),
					"cell": index, "edge": -normal})
			placed += 1
			break


## Winda przed krawędzią płyty `normal` (na zewnątrz) komórki `index`, w połowie krawędzi.
func _edge_lift(index: int, normal: Vector2) -> void:
	if index < 0:
		return
	var rect: Rect2 = cells[index]["rect"] as Rect2
	var mid: Vector2 = rect.get_center() + normal * rect.size * 0.5
	var at2: Vector2 = mid + normal * (LIFT * 0.5 + LIFT_GAP)
	lifts.append({"foot": Vector3(at2.x, RoadKit.CURB, at2.y), "top": WorldPlan.UPPER_DECK,
			"exit": Vector3(-normal.x, 0.0, -normal.y), "cell": index, "edge": normal})


func _lift_spaced(foot: Vector3) -> bool:
	for lift: Dictionary in lifts:
		if (lift["foot"] as Vector3).distance_to(foot) < LIFT_SPACING:
			return false
	return true


## Kładki między sąsiednimi wieżami (na wschód i na południe), na wysokości nad podestami.
func _plan_bridges(rng: RandomNumberGenerator) -> void:
	for cell: Dictionary in cells:
		if cell["kind"] != Kind.TOWER:
			continue
		for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			var other_index: int = cell_index((cell["cell"] as Vector2i).x + step.x, (cell["cell"] as Vector2i).y + step.y)
			if other_index < 0 or cells[other_index]["kind"] != Kind.TOWER:
				continue
			if rng.randf() > BRIDGE_CHANCE:
				continue
			var a: Dictionary = cell["tower"] as Dictionary
			var b: Dictionary = cells[other_index]["tower"] as Dictionary
			var low: float = WorldPlan.UPPER_DECK + PODIUM + 8.0
			var high: float = minf(a["height"] as float, b["height"] as float) - 14.0
			if high < low + 4.0:
				continue
			var y: float = rng.randf_range(low, minf(high, low + 46.0))
			var bridge: Dictionary = _bridge(a, b, step.x == 1, y)
			if not bridge.is_empty():
				bridges.append(bridge)


## Pomost od lica wieży `a` do lica wieży `b` (b leży dalej wzdłuż osi x albo z) na wysokości `y`.
func _bridge(a: Dictionary, b: Dictionary, along_x: bool, y: float) -> Dictionary:
	var ra: Rect2 = a["rect"] as Rect2
	var rb: Rect2 = b["rect"] as Rect2
	var lateral: float
	if along_x:
		lateral = (maxf(ra.position.y, rb.position.y) + minf(ra.end.y, rb.end.y)) * 0.5
	else:
		lateral = (maxf(ra.position.x, rb.position.x) + minf(ra.end.x, rb.end.x)) * 0.5
	var half: float = BRIDGE_WIDTH * 0.5
	var face_a: float = -INF
	for rect: Rect2 in rects_at(a, y):
		var lo: float = rect.position.y if along_x else rect.position.x
		var hi: float = rect.end.y if along_x else rect.end.x
		if lateral - half >= lo and lateral + half <= hi:
			face_a = maxf(face_a, rect.end.x if along_x else rect.end.y)
	var face_b: float = INF
	for rect: Rect2 in rects_at(b, y):
		var lo: float = rect.position.y if along_x else rect.position.x
		var hi: float = rect.end.y if along_x else rect.end.x
		if lateral - half >= lo and lateral + half <= hi:
			face_b = minf(face_b, rect.position.x if along_x else rect.position.y)
	if not is_finite(face_a) or not is_finite(face_b) or face_b - face_a < 4.0:
		return {}
	var start := Vector3(face_a, y, lateral) if along_x else Vector3(lateral, y, face_a)
	var end := Vector3(face_b, y, lateral) if along_x else Vector3(lateral, y, face_b)
	return {"a": start, "b": end, "width": BRIDGE_WIDTH}


# --- pomocnicze -----------------------------------------------------------------------------------

## Czy prostokąt (narożniki i środek) leży dalej niż `margin` od osi odnóg wiaduktu.
func _clear_of_spur(rect: Rect2, margin: float) -> bool:
	var points: Array[Vector2] = [rect.position, rect.end, Vector2(rect.position.x, rect.end.y),
			Vector2(rect.end.x, rect.position.y), rect.get_center()]
	for p: Vector2 in points:
		if world.near_spur(Vector3(p.x, 0.0, p.y), margin):
			return false
	return true


## Ramiona krzyża w prostokącie: pas wzdłuż x i pas wzdłuż z o szerokości `ratio` krótszego boku.
static func _cross(rect: Rect2, ratio: float) -> Array[Rect2]:
	var w: float = minf(rect.size.x, rect.size.y) * ratio
	var c: Vector2 = rect.get_center()
	return [Rect2(rect.position.x, c.y - w * 0.5, rect.size.x, w), Rect2(c.x - w * 0.5, rect.position.y, w, rect.size.y)]


## Indeks przedziału między kolejnymi liniami, w którym leży `value`; −1 = poza siatką.
static func _find(lines: Array[float], value: float) -> int:
	for k: int in lines.size() - 1:
		if value >= lines[k] and value < lines[k + 1]:
			return k
	return -1
