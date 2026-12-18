class_name CityBlock
extends RefCounted
## Budynek miasta: bryła główna (`mass`, w węźle = wieża), niższe skrzydła (`wings`) przyklejone do jej ścian
## albo stojące na sobie (kilka poziomów dachów połączonych schodami `wing_stairs`) i puste poziomy w bryle
## (`floors`: pomieszczenia i tunele). Blok może zajmować kilka komórek siatki (duży dach nad ulicą).
## Kształt (koncept F6): ścięte pionowo narożniki (`chamfers`) i wycięcia w koronie (`notches`) —
## niższe tarasy na wysokości `crown_floor`, przez które dach z góry ma kształt L, T albo U.

## Najniższa podłoga wnętrza nad ziemią i najmniejsza grubość stropu nad najwyższym wnętrzem.
const MIN_FLOOR_Y: float = 6.0
const MIN_ROOF_ABOVE: float = 2.5
## Odstęp pionowy między dwoma wnętrzami (mniejszy = przyciągamy do istniejącego).
const FLOOR_SPACING: float = InteriorFloor.HEIGHT + 3.0
## Identyfikator dachu bryły (`roof_box`, `roof_area`, `add_gap`); skrzydła mają identyfikatory 0, 1, 2…
const MASS: int = -1
## Narożniki bryły w kolejności indeksów `chamfers`: (-1, -1) = (min x, min z) itd.
const CORNERS: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]

var cells: Array[Vector2i] = []
var mass: AABB
var wings: Array[BuildingWing] = []
## Schody między dachami skrzydeł: {"top": punkt na krawędzi wyższego, "inward": w głąb niższego, "rise",
## "upper": skrzydło wyżej, "lower": skrzydło niżej}.
var wing_stairs: Array[Dictionary] = []
## Materiał fasady (`CityStyle`: ściany = fasada, dach, spód), ustawia `GrayboxCity._style_blocks`.
var material: Material
var floors: Array[InteriorFloor] = []
## Przerwy w attyce dachu bryły: Vector3(krawędź, środek, szerokość).
var mass_gaps: Array[Vector3] = []
## Ścięcie każdego narożnika (m, 0 = brak), kolejność jak `CORNERS`.
var chamfers: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
## Wycięcia w koronie: niższe tarasy (xz w obrysie bryły, od ziemi do `crown_floor`).
var notches: Array[AABB] = []
var crown_floor: float = 0.0
## Schody z korony na tarasy: {"top": punkt na krawędzi korony, "inward": w głąb tarasu, "notch": indeks}.
var notch_stairs: Array[Dictionary] = []

var _mass_area: RoofArea
var _notch_areas: Array[RoofArea] = []


func has_wings() -> bool:
	return not wings.is_empty()


## Węzeł: wieża z co najmniej dwoma skrzydłami.
func is_hub() -> bool:
	return wings.size() >= 2


## Krawędzie wieży z przyklejonym skrzydłem.
func wing_edges() -> Array[int]:
	var edges: Array[int] = []
	for wing: BuildingWing in wings:
		if wing.tower_edge >= 0 and not edges.has(wing.tower_edge):
			edges.append(wing.tower_edge)
	return edges


## Krawędzie wieży zasłonięte skrzydłem wyżej niż `level` (ściana bez okien).
func blind_edges(level: float) -> Array[int]:
	var edges: Array[int] = []
	for wing: BuildingWing in wings:
		if wing.tower_edge >= 0 and wing.top() > level + 0.01 and not edges.has(wing.tower_edge):
			edges.append(wing.tower_edge)
	return edges


## Czy drzwi w ścianie wieży `edge` na wysokości `level` w pozycji `center` otwierałyby się w skrzydło.
func wing_blocks_door(edge: int, center: float, level: float) -> bool:
	for wing: BuildingWing in wings:
		# Drzwi na wysokości dachu skrzydła (albo wyżej) wychodzą na ten dach.
		if wing.tower_edge != edge or wing.top() <= level + 0.01:
			continue
		var span: Vector2 = edge_range(wing.box, edge ^ 1)
		if center > span.x - InteriorFloor.DOOR_WIDTH and center < span.y + InteriorFloor.DOOR_WIDTH:
			return true
	return false


## Obrys całego bloku (wieża i skrzydła na ziemi).
func bounds() -> AABB:
	var result: AABB = mass
	for wing: BuildingWing in wings:
		result = result.merge(wing.box)
	return result


func roof_box(id: int) -> AABB:
	return mass if id == MASS else wings[id].box


func roof_area(id: int) -> RoofArea:
	return area() if id == MASS else wings[id].area()


func add_gap(id: int, gap: Vector3) -> void:
	if id == MASS:
		mass_gaps.append(gap)
	else:
		wings[id].gaps.append(gap)


## Dachy widoczne od strony krawędzi `edge` obrysu bloku: [{"roof": id, "box": AABB, "span": Vector2}].
func faces(edge: int) -> Array[Dictionary]:
	var outer: AABB = bounds()
	var line: Vector3 = edge_point(outer, edge, 0.0, 0.0)
	var result: Array[Dictionary] = []
	for id: int in range(MASS, wings.size()):
		if id != MASS and wings[id].parent >= 0:
			continue
		var box: AABB = roof_box(id)
		if edge_point(box, edge, 0.0, 0.0).distance_to(line) < 0.01:
			result.append({"roof": id, "box": box, "span": edge_range(box, edge)})
	return result


## Dach na krawędzi obrysu `edge` w pozycji `lateral` (pusty słownik = brak).
func face_at(edge: int, lateral: float) -> Dictionary:
	for face: Dictionary in faces(edge):
		var span: Vector2 = face["span"] as Vector2
		if lateral > span.x and lateral < span.y:
			return face
	return {}


func is_shaped() -> bool:
	return has_notches() or has_chamfers()


func has_notches() -> bool:
	return not notches.is_empty()


func has_chamfers() -> bool:
	for c: float in chamfers:
		if c > 0.0:
			return true
	return false


## Wierzch pełnej bryły (pod wycięciami korony).
func solid_top() -> float:
	return crown_floor if has_notches() else mass.end.y


## Zajętość dachu bryły (tworzona przy pierwszym użyciu — po ustaleniu kształtu bloku).
## Wycięcia i ścięte narożniki są zajęte, a `walk` to prostokąt na pewno pod nogami.
func area() -> RoofArea:
	if _mass_area == null:
		_mass_area = RoofArea.new(mass, walk_rect())
		for notch: AABB in notches:
			_mass_area.reserve(Rect2(notch.position.x, notch.position.z, notch.size.x, notch.size.z).grow(0.4))
		for k: int in 4:
			if chamfers[k] > 0.0:
				var q: Vector2 = corner_point(k)
				var side: float = chamfers[k] + 0.8
				var inward: Vector2 = -CORNERS[k]
				_mass_area.reserve(Rect2(q + Vector2(minf(inward.x * side, 0.0), minf(inward.y * side, 0.0)),
						Vector2(side, side)))
	return _mass_area


## Taras w wycięciu korony.
func notch_area(index: int) -> RoofArea:
	while _notch_areas.size() < notches.size():
		_notch_areas.append(RoofArea.new(notches[_notch_areas.size()]))
	return _notch_areas[index]


## Prostokąt dachu korony bez wycięć i ściętych narożników (cele zleceń, patrole strażników).
func walk_rect() -> AABB:
	var inset: float = 0.0
	for c: float in chamfers:
		inset = maxf(inset, c * 0.5)
	return walk_without(mass, notches, inset)


## Prostokąt dachu `box` bez prostokątów `holes` (każdy dotyka krawędzi dachu: odcinamy pas po stronie
## tej krawędzi, przy której zostaje najwięcej), pomniejszony o `inset` z każdej strony.
static func walk_without(box: AABB, holes: Array[AABB], inset: float) -> AABB:
	var lo := Vector2(box.position.x, box.position.z)
	var hi := Vector2(box.end.x, box.end.z)
	for hole: AABB in holes:
		var n_lo := Vector2(hole.position.x, hole.position.z)
		var n_hi := Vector2(hole.end.x, hole.end.z)
		var best_lo: Vector2 = lo
		var best_hi: Vector2 = hi
		var best: float = -1.0
		for axis: int in 2:
			for lower: bool in [true, false]:
				var c_lo: Vector2 = lo
				var c_hi: Vector2 = hi
				if lower and n_lo[axis] <= lo[axis] + 0.01 and n_hi[axis] < hi[axis]:
					c_lo[axis] = n_hi[axis]
				elif not lower and n_hi[axis] >= hi[axis] - 0.01 and n_lo[axis] > lo[axis]:
					c_hi[axis] = n_lo[axis]
				else:
					continue
				var size: Vector2 = c_hi - c_lo
				if size.x > 0.0 and size.y > 0.0 and size.x * size.y > best:
					best = size.x * size.y
					best_lo = c_lo
					best_hi = c_hi
		lo = best_lo
		hi = best_hi
	lo += Vector2(inset, inset)
	hi -= Vector2(inset, inset)
	return AABB(Vector3(lo.x, box.position.y, lo.y), Vector3(hi.x - lo.x, box.size.y, hi.y - lo.y))


func corner_point(index: int) -> Vector2:
	var corner: Vector2 = CORNERS[index]
	return Vector2(mass.position.x if corner.x < 0.0 else mass.end.x, mass.position.z if corner.y < 0.0 else mass.end.z)


## Obrys bryły ze ściętymi narożnikami (wypukły), poszerzony o `offset`.
func footprint(offset: float = 0.0) -> PackedVector2Array:
	var order: Array[int] = [0, 1, 3, 2]
	var result := PackedVector2Array()
	for k: int in 4:
		var index: int = order[k]
		var q: Vector2 = corner_point(index) + CORNERS[index] * offset
		var c: float = chamfers[index]
		if c <= 0.0:
			result.append(q)
			continue
		var prev: Vector2 = corner_point(order[(k + 3) % 4])
		var next: Vector2 = corner_point(order[(k + 1) % 4])
		var shift: float = c + offset * (2.0 - sqrt(2.0))
		result.append(q + (prev - q).normalized() * shift)
		result.append(q + (next - q).normalized() * shift)
	return result


## Wielokąt przycięty do obrysu bryły (puste = poza bryłą).
func clip_to_footprint(polygon: PackedVector2Array) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	if not has_chamfers():
		result.append(polygon)
		return result
	for part: PackedVector2Array in Geometry2D.intersect_polygons(polygon, footprint()):
		result.append(part)
	return result


## Odcinek ściany wzdłuż krawędzi `edge` bez ściętych narożników.
func wall_range(edge: int) -> Vector2:
	var span: Vector2 = edge_range(mass, edge)
	var ends: Array[int] = _edge_corners(edge)
	return Vector2(span.x + chamfers[ends[0]], span.y - chamfers[ends[1]])


## Czy krawędź `edge` bryły w pozycji `lateral` jest w wycięciu korony.
func edge_notched(edge: int, lateral: float, margin: float = 0.0) -> bool:
	for notch: AABB in notches:
		var span: Vector2 = edge_range(notch, edge)
		var on_edge: bool = edge_point(notch, edge, 0.0, 0.0).distance_to(edge_point(mass, edge, 0.0, 0.0)) < 0.01
		if on_edge and lateral > span.x - margin and lateral < span.y + margin:
			return true
	return false


## Kawałki korony (nad `crown_floor`): prostokąty siatki bez wycięć, przycięte do obrysu.
func crown_pieces() -> Array[PackedVector2Array]:
	var grid: Dictionary = _crown_grid()
	var xs: Array[float] = grid["xs"] as Array[float]
	var zs: Array[float] = grid["zs"] as Array[float]
	var kept: Array[bool] = grid["kept"] as Array[bool]
	var pieces: Array[PackedVector2Array] = []
	for i: int in xs.size() - 1:
		var j: int = 0
		while j < zs.size() - 1:
			if not kept[i * (zs.size() - 1) + j]:
				j += 1
				continue
			var start: int = j
			while j < zs.size() - 1 and kept[i * (zs.size() - 1) + j]:
				j += 1
			var rect := PackedVector2Array([Vector2(xs[i], zs[start]), Vector2(xs[i + 1], zs[start]),
					Vector2(xs[i + 1], zs[j]), Vector2(xs[i], zs[j])])
			pieces.append_array(clip_to_footprint(rect))
	return pieces


## Krawędzie dachu korony: [a: Vector2, b: Vector2, inward: Vector2] (attyki). Odcinki przy ściętych
## narożnikach są skrócone, a ścięcia dochodzą jako ukośne odcinki.
func crown_outline() -> Array[Array]:
	var grid: Dictionary = _crown_grid()
	var xs: Array[float] = grid["xs"] as Array[float]
	var zs: Array[float] = grid["zs"] as Array[float]
	var kept: Array[bool] = grid["kept"] as Array[bool]
	var rows: int = zs.size() - 1
	var cols: int = xs.size() - 1
	var is_kept := func(i: int, j: int) -> bool:
		return i >= 0 and j >= 0 and i < cols and j < rows and kept[i * rows + j]
	# Klucz linii -> lista przedziałów [od, do]; linia = (oś, współrzędna, zwrot do środka).
	var lines: Dictionary = {}
	for i: int in cols:
		for j: int in rows:
			if not (is_kept.call(i, j) as bool):
				continue
			if not (is_kept.call(i - 1, j) as bool):
				_add_span(lines, "x|%.3f|1" % xs[i], zs[j], zs[j + 1])
			if not (is_kept.call(i + 1, j) as bool):
				_add_span(lines, "x|%.3f|-1" % xs[i + 1], zs[j], zs[j + 1])
			if not (is_kept.call(i, j - 1) as bool):
				_add_span(lines, "z|%.3f|1" % zs[j], xs[i], xs[i + 1])
			if not (is_kept.call(i, j + 1) as bool):
				_add_span(lines, "z|%.3f|-1" % zs[j + 1], xs[i], xs[i + 1])
	var segments: Array[Array] = []
	for key: String in lines.keys():
		var parts: PackedStringArray = key.split("|")
		var on_x: bool = parts[0] == "x"
		var coord: float = parts[1].to_float()
		var sign: float = parts[2].to_float()
		var spans: Array[Vector2] = []
		spans.assign(lines[key] as Array)
		spans.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var merged: Array[Vector2] = []
		for span: Vector2 in spans:
			if not merged.is_empty() and absf(merged[-1].y - span.x) < 0.01:
				merged[-1] = Vector2(merged[-1].x, span.y)
			else:
				merged.append(span)
		for span: Vector2 in merged:
			var a := Vector2(coord, span.x) if on_x else Vector2(span.x, coord)
			var b := Vector2(coord, span.y) if on_x else Vector2(span.y, coord)
			var inward := Vector2(sign, 0.0) if on_x else Vector2(0.0, sign)
			segments.append([a, b, inward])
	for k: int in 4:
		var c: float = chamfers[k]
		if c <= 0.0:
			continue
		var q: Vector2 = corner_point(k)
		var dx := Vector2(-CORNERS[k].x, 0.0)
		var dz := Vector2(0.0, -CORNERS[k].y)
		for segment: Array in segments:
			for end: int in 2:
				var p: Vector2 = segment[end] as Vector2
				if p.distance_to(q) < 0.01:
					var other: Vector2 = segment[1 - end] as Vector2
					segment[end] = q + (other - q).normalized() * c
		segments.append([q + dx * c, q + dz * c, (dx + dz).normalized()])
	return segments


func _add_span(lines: Dictionary, key: String, from: float, to: float) -> void:
	if not lines.has(key):
		lines[key] = []
	(lines[key] as Array).append(Vector2(from, to))


## Siatka korony: granice wycięć dzielą obrys na komórki; `kept` = komórka należy do korony.
func _crown_grid() -> Dictionary:
	var xs: Array[float] = [mass.position.x, mass.end.x]
	var zs: Array[float] = [mass.position.z, mass.end.z]
	for notch: AABB in notches:
		xs.append_array([notch.position.x, notch.end.x])
		zs.append_array([notch.position.z, notch.end.z])
	xs = _unique_sorted(xs)
	zs = _unique_sorted(zs)
	var kept: Array[bool] = []
	for i: int in xs.size() - 1:
		for j: int in zs.size() - 1:
			var center := Vector3((xs[i] + xs[i + 1]) * 0.5, 0.0, (zs[j] + zs[j + 1]) * 0.5)
			var inside: bool = false
			for notch: AABB in notches:
				inside = inside or (center.x > notch.position.x and center.x < notch.end.x
						and center.z > notch.position.z and center.z < notch.end.z)
			kept.append(not inside)
	return {"xs": xs, "zs": zs, "kept": kept}


static func _unique_sorted(values: Array[float]) -> Array[float]:
	values.sort()
	var result: Array[float] = []
	for v: float in values:
		if result.is_empty() or v - result[-1] > 0.01:
			result.append(v)
	return result


## Narożniki na końcach krawędzi (od mniejszej współrzędnej).
static func _edge_corners(edge: int) -> Array[int]:
	match edge:
		RooftopKit.Edge.MIN_X:
			return [0, 2]
		RooftopKit.Edge.MAX_X:
			return [1, 3]
		RooftopKit.Edge.MIN_Z:
			return [0, 1]
		_:
			return [2, 3]


## Wysokość podłogi wnętrza najbliższa `y` (istniejąca albo nowa) albo NAN, jeśli bryła jej nie zmieści.
func fit_floor_y(level: float) -> float:
	for storey: InteriorFloor in floors:
		if absf(storey.y - level) < FLOOR_SPACING:
			return storey.y
	if level < MIN_FLOOR_Y or level + InteriorFloor.HEIGHT + MIN_ROOF_ABOVE > solid_top():
		return NAN
	return level


func get_floor(level: float) -> InteriorFloor:
	for storey: InteriorFloor in floors:
		if absf(storey.y - level) < 0.01:
			return storey
	var created := InteriorFloor.new(level)
	floors.append(created)
	floors.sort_custom(func(a: InteriorFloor, b: InteriorFloor) -> bool: return a.y < b.y)
	return created


## Punkt na ścianie bryły: krawędź `edge`, pozycja `lateral` wzdłuż niej, wysokość `level`.
static func edge_point(box: AABB, edge: int, lateral: float, level: float) -> Vector3:
	match edge:
		RooftopKit.Edge.MIN_X:
			return Vector3(box.position.x, level, lateral)
		RooftopKit.Edge.MAX_X:
			return Vector3(box.end.x, level, lateral)
		RooftopKit.Edge.MIN_Z:
			return Vector3(lateral, level, box.position.z)
		_:
			return Vector3(lateral, level, box.end.z)


## Zakres wzdłuż krawędzi (x dla krawędzi Z, z dla krawędzi X).
static func edge_range(box: AABB, edge: int) -> Vector2:
	if edge <= RooftopKit.Edge.MAX_X:
		return Vector2(box.position.z, box.end.z)
	return Vector2(box.position.x, box.end.x)


## Krawędź, której kierunek na zewnątrz to `dir` (poziomy, wzdłuż osi).
static func edge_of(dir: Vector3) -> int:
	if absf(dir.x) > absf(dir.z):
		return RooftopKit.Edge.MAX_X if dir.x > 0.0 else RooftopKit.Edge.MIN_X
	return RooftopKit.Edge.MAX_Z if dir.z > 0.0 else RooftopKit.Edge.MIN_Z


static func outward(edge: int) -> Vector3:
	return [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK][edge] as Vector3
