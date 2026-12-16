class_name RoofArea
extends RefCounted
## Płaszczyzna dachu i zajęte na niej prostokąty (xz): lądowania kładek, schody, nadbudówki, rekwizyty.
## Środek dachu jest zawsze zajęty — tam stają cele zleceń.

## Wolny pas przy krawędzi (attyka + zapas).
const MARGIN: float = 0.6
const CENTER_SIZE: float = 3.0

var box: AABB
## Prostokąt na pewno pod nogami (bez wycięć i ściętych narożników); domyślnie cały dach.
var walk: AABB
var reserved: Array[Rect2] = []


func _init(roof: AABB, walkable: AABB = AABB()) -> void:
	box = roof
	walk = roof if walkable.size == Vector3.ZERO else walkable
	var center: Vector3 = walk.get_center()
	reserve(rect_around(Vector2(center.x, center.z), Vector2(CENTER_SIZE, CENTER_SIZE)))


func top() -> float:
	return box.end.y


## Prostokąt mieści się na dachu i nie nachodzi na nic zajętego (moduły same trzymają `MARGIN` od krawędzi).
func is_free(rect: Rect2) -> bool:
	var bounds := Rect2(box.position.x - 0.01, box.position.z - 0.01, box.size.x + 0.02, box.size.z + 0.02)
	if not bounds.encloses(rect):
		return false
	for other: Rect2 in reserved:
		if other.intersects(rect):
			return false
	return true


func reserve(rect: Rect2) -> void:
	reserved.append(rect)


## Zajmuje prostokąt, jeśli wolny.
func try_reserve(rect: Rect2) -> bool:
	if not is_free(rect):
		return false
	reserve(rect)
	return true


static func rect_around(center: Vector2, size: Vector2) -> Rect2:
	return Rect2(center - size * 0.5, size)


## Prostokąt od punktu na krawędzi `edge_point` w głąb dachu (`inward`) na `depth`, szerokości `width`.
static func rect_inward(edge_point: Vector3, inward: Vector3, depth: float, width: float) -> Rect2:
	var a := Vector2(edge_point.x, edge_point.z)
	var b: Vector2 = a + Vector2(inward.x, inward.z) * depth
	var across := Vector2(absf(inward.z), absf(inward.x)) * width * 0.5
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - across
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + across
	return Rect2(lo, hi - lo)
