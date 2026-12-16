class_name InteriorFloor
extends RefCounted
## Pusty poziom w bryle budynku: pomieszczenie albo tunel na wylot. Od `y` (podłoga) do `y + HEIGHT` (strop).

enum Kind { ROOM, TUNNEL }

const HEIGHT: float = 4.2
const DOOR_WIDTH: float = 4.0
const DOOR_HEIGHT: float = 3.2
const TUNNEL_WIDTH: float = 4.6

var y: float = 0.0
var kind: Kind = Kind.ROOM
## Otwory w ścianach: Vector3(krawędź `RooftopKit.Edge`, środek wzdłuż krawędzi, szerokość).
var doors: Array[Vector3] = []
## Drzwi z balkonem na zewnątrz (podzbiór `doors`, ta sama postać).
var balconies: Array[Vector3] = []


func _init(level: float) -> void:
	y = level


func add_door(edge: int, center: float, balcony: bool = false) -> Vector3:
	var door := Vector3(edge, center, DOOR_WIDTH)
	doors.append(door)
	if balcony:
		balconies.append(door)
	return door


func has_door_on(edge: int) -> bool:
	for door: Vector3 in doors:
		if int(door.x) == edge:
			return true
	return false


## Tunel: wszystkie drzwi na jednej osi i w jednej linii (np. wejście i wyjście naprzeciwko).
func is_straight() -> bool:
	if doors.is_empty():
		return false
	var axis: int = int(doors[0].x) / 2
	for door: Vector3 in doors:
		if int(door.x) / 2 != axis or absf(door.y - doors[0].y) > 0.5:
			return false
	return true
