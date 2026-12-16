class_name CityBlock
extends RefCounted
## Budynek miasta: bryła główna (`mass`), opcjonalne niższe skrzydło (`annex`) przyklejone do jednej
## ze ścian bryły i puste poziomy w bryle (`floors`: pomieszczenia i tunele). Blok może zajmować kilka
## komórek siatki (duży dach nad ulicą).

## Najniższa podłoga wnętrza nad ziemią i najmniejsza grubość stropu nad najwyższym wnętrzem.
const MIN_FLOOR_Y: float = 6.0
const MIN_ROOF_ABOVE: float = 2.5
## Odstęp pionowy między dwoma wnętrzami (mniejszy = przyciągamy do istniejącego).
const FLOOR_SPACING: float = InteriorFloor.HEIGHT + 3.0

var cells: Array[Vector2i] = []
var mass: AABB
var annex: AABB = AABB()
## Krawędź bryły (`RooftopKit.Edge`), do której przyklejone jest skrzydło; -1 = brak skrzydła.
var annex_edge: int = -1
var material: StandardMaterial3D
var floors: Array[InteriorFloor] = []
## Przerwy w attykach dachu bryły i skrzydła: Vector3(krawędź, środek, szerokość).
var mass_gaps: Array[Vector3] = []
var annex_gaps: Array[Vector3] = []

var _mass_area: RoofArea
var _annex_area: RoofArea


func has_annex() -> bool:
	return annex_edge >= 0


func get_roofs() -> Array[AABB]:
	var roofs: Array[AABB] = [mass]
	if has_annex():
		roofs.append(annex)
	return roofs


## Dach widoczny od strony `edge` (krawędź całego bloku): skrzydło, jeśli tam przyklejone.
func facing_is_annex(edge: int) -> bool:
	return has_annex() and annex_edge == edge


func facing_roof(edge: int) -> AABB:
	return annex if facing_is_annex(edge) else mass


## Zajętość dachu bryły albo przybudówki (tworzona przy pierwszym użyciu — po ustaleniu kształtu bloku).
func area(is_annex: bool) -> RoofArea:
	if is_annex:
		if _annex_area == null:
			_annex_area = RoofArea.new(annex)
		return _annex_area
	if _mass_area == null:
		_mass_area = RoofArea.new(mass)
	return _mass_area


func add_gap(is_annex: bool, gap: Vector3) -> void:
	if is_annex:
		annex_gaps.append(gap)
	else:
		mass_gaps.append(gap)


## Wysokość podłogi wnętrza najbliższa `y` (istniejąca albo nowa) albo NAN, jeśli bryła jej nie zmieści.
func fit_floor_y(level: float) -> float:
	for storey: InteriorFloor in floors:
		if absf(storey.y - level) < FLOOR_SPACING:
			return storey.y
	if level < MIN_FLOOR_Y or level + InteriorFloor.HEIGHT + MIN_ROOF_ABOVE > mass.end.y:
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


static func outward(edge: int) -> Vector3:
	return [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK][edge] as Vector3
