class_name StreetPlan
extends RefCounted
## Układ ulic miasta jak na mapie w bazie (I6f): komórki siatki tworzą kwartały. Każda przerwa między
## sąsiednimi komórkami (i obwodnica wokół miasta) to jezdnia z chodnikami (`Gap.ROAD`), wąski zaułek
## (`ALLEY`) albo podwórko (`YARD`) w kwartale. Aleje dzielą miasto na kwartały 2–3 × 2–3 komórki, w kwartale
## o boku 3 komórek czasem biegnie ulica albo ślepa uliczka (skrzyżowania w kształcie T).
## Prostokąt komórki (`cell_rect`) sięga do przerw: od jezdni do linii zabudowy (za chodnikiem), w zaułki
## i podwórka do ich brzegu — budynki kwartału stoją ciasno, jezdnie biegną tylko między kwartałami.
## Odcinek przerwy adresują: oś (`X` = linia stałego x między kolumnami, `Z` = stałego z między wierszami),
## linia (0 = obwodnica po stronie min, `size` = po stronie max) i indeks komórki wzdłuż linii.

enum Gap { ROAD, ALLEY, YARD }
enum Road { NONE, STREET, AVENUE }

const X: int = 0
const Z: int = 1
## Szerokość całej drogi (jezdnia + 2 chodniki) i chodnika (m).
const AVENUE_WIDTH: float = 20.0
const AVENUE_SIDEWALK: float = 3.5
const STREET_WIDTH: float = 14.0
const STREET_SIDEWALK: float = 3.0
## Zakresy szerokości zaułków i podwórek (m).
const ALLEY_WIDTH := Vector2(4.0, 6.0)
const YARD_WIDTH := Vector2(9.0, 12.5)

var size: int
var step: float

## Na odcinek (`_index`): rodzaj (`Gap`) i szerokość (m).
var _type := PackedInt32Array()
var _width := PackedFloat32Array()
## Klasa drogi na linii (`Road`), indeks axis * (size + 1) + linia.
var _class := PackedInt32Array()


func _init(grid_size: int, cell_step: float) -> void:
	size = grid_size
	step = cell_step
	var count: int = 2 * (size + 1) * size
	_type.resize(count)
	_type.fill(Gap.ALLEY)
	_width.resize(count)
	_width.fill(ALLEY_WIDTH.x)
	_class.resize(2 * (size + 1))
	_class.fill(Road.NONE)


## Kwartały z ziarna: obwodnica, aleje między grupami 2–3 kolumn i wierszy, w kwartałach o boku 3 komórek
## z szansą `street_chance` ulica (przez cały kwartał albo ślepa, od jednej strony), reszta to zaułki
## i podwórka (`yard_chance`). Boki komórki `keep` (baza) nie dostają nowych ulic ani podwórek.
func plan(rng: RandomNumberGenerator, keep: Vector2i, street_chance: float, yard_chance: float) -> void:
	var decided := PackedByteArray()
	decided.resize(_type.size())
	var groups: Array[Array] = [_partition(rng), _partition(rng)]
	for axis: int in 2:
		for line: int in [0, size]:
			_set_road(axis, line, 0, size, Road.STREET, decided)
		for start: int in groups[axis]:
			if start > 0:
				_set_road(axis, start, 0, size, Road.AVENUE, decided)
	# Ulice w kwartałach: linia wewnątrz grupy 3 kolumn (wierszy), wzdłuż całej grupy drugiej osi albo jej części.
	for axis: int in 2:
		var across: Array = groups[1 - axis]
		for g: int in (groups[axis] as Array).size():
			var start: int = groups[axis][g] as int
			var count: int = _group_size(groups[axis] as Array, g)
			if count < 3:
				continue
			for h: int in across.size():
				var from: int = across[h] as int
				var length: int = _group_size(across, h)
				if rng.randf() >= street_chance:
					continue
				var line: int = start + 1 + rng.randi() % (count - 1)
				var run: int = length if rng.randf() < 0.5 or length < 2 else 1 + rng.randi() % (length - 1)
				var first: int = from if rng.randf() < 0.5 else from + length - run
				if _touches(axis, line, first, first + run, keep):
					continue
				_set_road(axis, line, first, first + run, Road.STREET, decided)
	for axis: int in 2:
		for line: int in range(1, size):
			for r: int in size:
				var index: int = _index(axis, line, r)
				if decided[index] != 0:
					continue
				var near_keep: bool = _touches(axis, line, r, r + 1, keep)
				if not near_keep and rng.randf() < yard_chance:
					_type[index] = Gap.YARD
					_width[index] = rng.randf_range(YARD_WIDTH.x, YARD_WIDTH.y)
				else:
					_type[index] = Gap.ALLEY
					_width[index] = rng.randf_range(ALLEY_WIDTH.x, ALLEY_WIDTH.y)


## Rodzaj odcinka (`Gap`).
func gap(axis: int, line: int, r: int) -> int:
	return _type[_index(axis, line, r)]


func width(axis: int, line: int, r: int) -> float:
	return _width[_index(axis, line, r)]


func is_road(axis: int, line: int, r: int) -> bool:
	return r >= 0 and r < size and line >= 0 and line <= size and gap(axis, line, r) == Gap.ROAD


## Klasa drogi linii (`Road`): szerokość wszystkich jej odcinków-jezdni.
func road_class(axis: int, line: int) -> int:
	return _class[axis * (size + 1) + line]


func road_width(axis: int, line: int) -> float:
	return AVENUE_WIDTH if road_class(axis, line) == Road.AVENUE else STREET_WIDTH


func sidewalk(axis: int, line: int) -> float:
	return AVENUE_SIDEWALK if road_class(axis, line) == Road.AVENUE else STREET_SIDEWALK


## Położenie osi linii (x dla osi X, z dla osi Z).
func line_pos(line: int) -> float:
	return (float(line) - size * 0.5) * step


## Odcinek przy krawędzi `edge` komórki: Vector3i(oś, linia, indeks wzdłuż linii).
func side(cell: Vector2i, edge: int) -> Vector3i:
	match edge:
		RooftopKit.Edge.MIN_X:
			return Vector3i(X, cell.x, cell.y)
		RooftopKit.Edge.MAX_X:
			return Vector3i(X, cell.x + 1, cell.y)
		RooftopKit.Edge.MIN_Z:
			return Vector3i(Z, cell.y, cell.x)
		_:
			return Vector3i(Z, cell.y + 1, cell.x)


func edge_gap(cell: Vector2i, edge: int) -> int:
	var s: Vector3i = side(cell, edge)
	return gap(s.x, s.y, s.z)


func edge_width(cell: Vector2i, edge: int) -> float:
	var s: Vector3i = side(cell, edge)
	return width(s.x, s.y, s.z)


## Miejsce na budynki komórki (xz): od osi linii po pół szerokości przerwy.
func cell_rect(cell: Vector2i) -> Rect2:
	var x0: float = line_pos(cell.x) + edge_width(cell, RooftopKit.Edge.MIN_X) * 0.5
	var x1: float = line_pos(cell.x + 1) - edge_width(cell, RooftopKit.Edge.MAX_X) * 0.5
	var z0: float = line_pos(cell.y) + edge_width(cell, RooftopKit.Edge.MIN_Z) * 0.5
	var z1: float = line_pos(cell.y + 1) - edge_width(cell, RooftopKit.Edge.MAX_Z) * 0.5
	return Rect2(x0, z0, x1 - x0, z1 - z0)


## Płyta kwartału pod komórką (xz): od jezdni chodnik do krawężnika, w zaułki i podwórka do ich osi —
## płyty sąsiednich komórek kwartału stykają się bez przerw.
func slab_rect(cell: Vector2i) -> Rect2:
	var rect: Rect2 = cell_rect(cell)
	var grow: Array[float] = []
	for edge: int in 4:
		var s: Vector3i = side(cell, edge)
		grow.append(sidewalk(s.x, s.y) if gap(s.x, s.y, s.z) == Gap.ROAD else width(s.x, s.y, s.z) * 0.5)
	return Rect2(rect.position.x - grow[0], rect.position.y - grow[2], rect.size.x + grow[0] + grow[1],
			rect.size.y + grow[2] + grow[3])


## Jezdnie (między krawężnikami) jako wysokie prostopadłościany, od środka skrzyżowania do środka następnego.
func carriageways() -> Array[AABB]:
	var result: Array[AABB] = []
	for axis: int in 2:
		for line: int in size + 1:
			for r: int in size:
				if not is_road(axis, line, r):
					continue
				var half: float = road_width(axis, line) * 0.5 - sidewalk(axis, line)
				var a: Vector3 = to_world(axis, line, line_pos(r), -half, -1.0)
				var b: Vector3 = to_world(axis, line, line_pos(r + 1), half, 12.0)
				result.append(AABB(a.min(b), (b - a).abs()))
	return result


## Punkt w układzie linii: `u` wzdłuż linii, `v` w poprzek od jej osi (+x dla osi X, +z dla osi Z).
func to_world(axis: int, line: int, u: float, v: float, y: float) -> Vector3:
	if axis == X:
		return Vector3(line_pos(line) + v, y, u)
	return Vector3(u, y, line_pos(line) + v)


## Kierunek wzdłuż linii (+u) i w poprzek (+v).
static func along(axis: int) -> Vector3:
	return Vector3.BACK if axis == X else Vector3.RIGHT


static func across(axis: int) -> Vector3:
	return Vector3.RIGHT if axis == X else Vector3.BACK


## Czy na węźle (przecięcie linii `line` osi `axis` z linią `node` drugiej osi) po stronie `-1`/`+1`
## dochodzi jezdnia drugiej osi.
func crossing(axis: int, line: int, node: int, sign: int) -> bool:
	var r: int = line - 1 if sign < 0 else line
	return is_road(1 - axis, node, r)


# --- pomocnicze ------------------------------------------------------------------------------------

func _index(axis: int, line: int, r: int) -> int:
	return (axis * (size + 1) + line) * size + r


func _set_road(axis: int, line: int, from: int, to: int, road: Road, decided: PackedByteArray) -> void:
	var key: int = axis * (size + 1) + line
	_class[key] = maxi(_class[key], road)
	for r: int in range(from, to):
		var index: int = _index(axis, line, r)
		_type[index] = Gap.ROAD
		decided[index] = 1
	# Klasa linii mogła wzrosnąć: wszystkie jej jezdnie mają tę samą szerokość.
	for r: int in size:
		var index: int = _index(axis, line, r)
		if _type[index] == Gap.ROAD:
			_width[index] = road_width(axis, line)


## Czy odcinki linii od `from` do `to` (bez `to`) leżą przy komórce `cell`.
func _touches(axis: int, line: int, from: int, to: int, cell: Vector2i) -> bool:
	var across_index: int = cell.y if axis == X else cell.x
	var along_index: int = cell.x if axis == X else cell.y
	return (line == along_index or line == along_index + 1) and across_index >= from and across_index < to


## Podział `size` kolumn (wierszy) na grupy po 2–3: indeksy pierwszych kolumn grup.
func _partition(rng: RandomNumberGenerator) -> Array[int]:
	var starts: Array[int] = []
	var at: int = 0
	while at < size:
		var left: int = size - at
		var options: Array[int] = []
		for count: int in [2, 3]:
			if count <= left and left - count != 1:
				options.append(count)
		starts.append(at)
		at += left if options.is_empty() else options[rng.randi() % options.size()]
	return starts


func _group_size(starts: Array, g: int) -> int:
	var next: int = (starts[g + 1] as int) if g + 1 < starts.size() else size
	return next - (starts[g] as int)
