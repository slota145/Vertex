class_name BuildingWing
extends RefCounted
## Skrzydło budynku (koncept „węzła”): niższa bryła przyklejona do wieży (`CityBlock.mass`) albo piętro
## stojące na innym skrzydle. Dach skrzydła to osobny poziom do walki, połączony z resztą schodami,
## drzwiami do wieży albo kładkami do sąsiadów.

var box: AABB
## Krawędź wieży (`RooftopKit.Edge`), do której przylega skrzydło; -1 = nie przylega.
var tower_edge: int = -1
## Skrzydło pod spodem (dla piętra), -1 = stoi na ziemi.
var parent: int = -1
## Przerwy w attyce: Vector3(krawędź, środek, szerokość).
var gaps: Array[Vector3] = []
## Prostokąty na dachu zajęte przez bryły stojące na nim (piętra) — do prostokąta `RoofArea.walk`.
var holes: Array[AABB] = []

var _area: RoofArea


func _init(wing_box: AABB, edge: int = -1, under: int = -1) -> void:
	box = wing_box
	tower_edge = edge
	parent = under


func top() -> float:
	return box.end.y


func area() -> RoofArea:
	if _area == null:
		_area = RoofArea.new(box, CityBlock.walk_without(box, holes, 0.0))
		for hole: AABB in holes:
			_area.reserve(Rect2(hole.position.x, hole.position.z, hole.size.x, hole.size.z).grow(0.4))
	return _area
