class_name WorldPlan
extends RefCounted
## Plan całej mapy (koncept J1, ~1 km): Pustostany w środku, wokół puste na razie dzielnice, wiadukt
## drogowy (obwodnica nad ulicą obwodową Pustostanów i odnogi do dzielnic ze zjazdami) i wiadukt
## kolejowy (z przemysłowej na wschodzie wzdłuż południa Pustostanów, potem na południe między slumsami
## a portem; nad odnogą drogową przechodzi górą, J11). Czyste dane, bez losowań i bez geometrii.
## Północ = −Z, wschód = +X (brama bazy patrzy na północ).

## Dzielnice: id → nazwa na HUD.
const DISTRICT_NAMES: Dictionary = {
	&"pustostany": "PUSTOSTANY",
	&"neon": "DZIELNICA NEONÓW",
	&"corporate": "DZIELNICA KORPORACJI",
	&"industrial": "STREFA PRZEMYSŁOWA",
	&"port": "ZŁOMOWISKO I PORT",
	&"slums": "SLUMSY",
	&"upper": "GÓRNE MIASTO",
}
## Pół boku mapy (m).
const HALF: float = 500.0
## Wiadukt drogowy: wierzch jezdni (m), grubość płyty, szerokość obwodnicy i odnóg, spadek zjazdów.
const ROAD_DECK: float = 11.0
const ROAD_THICKNESS: float = 1.5
const RING_WIDTH: float = 16.0
const SPUR_WIDTH: float = 13.0
const RAMP_SLOPE: float = 0.08
## Obwodnica stoi nad zewnętrzną połową ulicy obwodowej: wewnętrzna krawędź tyle za osią ulicy (m).
const RING_INSET: float = 3.0
## Wiadukt kolejowy: wierzch torowiska (m), grubość, szerokość (tor + chodnik służbowy), promień łuku.
const RAIL_DECK: float = 19.0
const RAIL_THICKNESS: float = 1.6
const RAIL_WIDTH: float = 9.0
const RAIL_RADIUS: float = 60.0
## Tor: oś na odcinku wschodnim (z) i południowym (x); pociąg zawraca tyle przed brzegiem mapy.
const RAIL_Z: float = 184.0
const RAIL_X: float = -82.0
const TRAIN_MARGIN: float = 40.0
## Pas wokół obwodnicy bez zabudowy-makiet (m od zewnętrznej krawędzi): bazar i dojazdy.
const OPEN_BAND: float = 60.0
## Północna granica slumsów na zachodzie (z; dalej na północ dzielnica neonów).
const SLUMS_NORTH: float = 60.0
## Górne Miasto (GDD, J2): wierzch płyty nad całymi slumsami (m). Ponad nią (od 3 m niżej) to już
## Górne Miasto, a nie slumsy (`district_at`).
const UPPER_DECK: float = 36.0

## Dzielnice: [{id, rects: Array[Rect2] (xz)}].
var districts: Array[Dictionary] = []
## Ulica obwodowa Pustostanów: położenie osi (|x| = |z|).
var ring_line: float = 147.0
## Odnogi wiaduktu drogowego: [{name, start: Vector3 (na krawędzi obwodnicy, y = 0), dir: Vector3, elevated: długość
## nad ziemią (m), ramp: długość zjazdu}]. Za zjazdem droga ciągnie się po ziemi do brzegu mapy.
var spurs: Array[Dictionary] = []


func _init(ring_axis: float) -> void:
	ring_line = ring_axis
	var core: float = ring_outer() + OPEN_BAND * 0.5
	districts = [
		{"id": &"pustostany", "rects": [Rect2(-core, -core, core * 2.0, core * 2.0)]},
		{"id": &"corporate", "rects": [Rect2(-core, -HALF, core * 2.0, HALF - core)]},
		{"id": &"neon", "rects": [Rect2(-HALF, -HALF, HALF - core, HALF + SLUMS_NORTH)]},
		{"id": &"industrial", "rects": [Rect2(core, -HALF, HALF - core, HALF + RAIL_Z - 4.0)]},
		{"id": &"port", "rects": [Rect2(RAIL_X + 16.0, core, HALF - RAIL_X - 16.0, HALF - core),
				Rect2(core, RAIL_Z - 4.0, HALF - core, core - RAIL_Z + 4.0)]},
		{"id": &"slums", "rects": [Rect2(-HALF, core, HALF + RAIL_X - 16.0, HALF - core),
				Rect2(-HALF, SLUMS_NORTH, HALF - core, core - SLUMS_NORTH)]},
	]
	var ramp: float = ROAD_DECK / RAMP_SLOPE
	var o: float = ring_outer()
	var corner: float = o
	spurs = [
		{"name": "N", "start": Vector3(-60.0, 0.0, -o), "dir": Vector3.FORWARD, "elevated": 90.0, "ramp": ramp},
		{"name": "NE", "start": Vector3(corner, 0.0, -corner), "dir": Vector3(1.0, 0.0, -1.0).normalized(),
				"elevated": 110.0, "ramp": ramp},
		{"name": "E", "start": Vector3(o, 0.0, -40.0), "dir": Vector3.RIGHT, "elevated": 110.0, "ramp": ramp},
		{"name": "S", "start": Vector3(60.0, 0.0, o), "dir": Vector3.BACK, "elevated": 120.0, "ramp": ramp},
		{"name": "SW", "start": Vector3(-corner, 0.0, corner), "dir": Vector3(-1.0, 0.0, 1.0).normalized(),
				"elevated": 120.0, "ramp": ramp},
		{"name": "W", "start": Vector3(-o, 0.0, 40.0), "dir": Vector3.LEFT, "elevated": 100.0, "ramp": ramp},
	]


## Odległość (|x| albo |z|) wewnętrznej i zewnętrznej krawędzi obwodnicy od środka.
func ring_inner() -> float:
	return ring_line + RING_INSET


func ring_outer() -> float:
	return ring_line + RING_INSET + RING_WIDTH


## Środek kwadratu narożnika obwodnicy (znaki osi `sx`, `sz` = ±1).
func ring_corner(sx: float, sz: float) -> Vector3:
	var c: float = (ring_inner() + ring_outer()) * 0.5
	return Vector3(sx * c, 0.0, sz * c)


## Dzielnica w punkcie (pierwsza pasująca; Pustostany mają pierwszeństwo). Nad slumsami od wysokości
## płyty Górnego Miasta: &"upper".
func district_at(pos: Vector3) -> StringName:
	for district: Dictionary in districts:
		for rect: Rect2 in district["rects"] as Array:
			if rect.has_point(Vector2(pos.x, pos.z)):
				var id: StringName = district["id"] as StringName
				if id == &"slums" and pos.y > UPPER_DECK - 3.0:
					return &"upper"
				return id
	return &""


static func district_name(id: StringName) -> String:
	return DISTRICT_NAMES.get(id, "") as String


## Koniec części nad ziemią i stopa zjazdu odnogi (y = 0).
func spur_points(spur: Dictionary) -> Array[Vector3]:
	var start: Vector3 = spur["start"] as Vector3
	var dir: Vector3 = spur["dir"] as Vector3
	var top: Vector3 = start + dir * (spur["elevated"] as float)
	var foot: Vector3 = top + dir * (spur["ramp"] as float)
	return [start, top, foot]


## Wysokość wierzchu jezdni odnogi w odległości `t` od jej początku (m).
func spur_height(spur: Dictionary, t: float) -> float:
	var elevated: float = spur["elevated"] as float
	if t <= elevated:
		return ROAD_DECK
	return maxf(0.0, ROAD_DECK - (t - elevated) * RAMP_SLOPE)


## Oś toru (y = wierzch torowiska) od wschodniego brzegu mapy do południowego, łuk co ~3 m.
func rail_points() -> PackedVector3Array:
	var points := PackedVector3Array()
	var y: float = RAIL_DECK
	points.append(Vector3(HALF, y, RAIL_Z))
	var center := Vector3(RAIL_X + RAIL_RADIUS, y, RAIL_Z + RAIL_RADIUS)
	var steps: int = 32
	for k: int in steps + 1:
		var angle: float = -PI * 0.5 - float(k) / steps * PI * 0.5
		points.append(center + Vector3(cos(angle), 0.0, sin(angle)) * RAIL_RADIUS)
	points.append(Vector3(RAIL_X, y, HALF))
	return points


## Czy punkt (xz) leży w pasie `margin` wokół osi toru.
func near_rail(pos: Vector3, margin: float) -> bool:
	var points: PackedVector3Array = rail_points()
	var p := Vector2(pos.x, pos.z)
	for k: int in points.size() - 1:
		var a := Vector2(points[k].x, points[k].z)
		var b := Vector2(points[k + 1].x, points[k + 1].z)
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < margin:
			return true
	return false


## Czy punkt (xz) leży w pasie `margin` wokół osi odnogi (od obwodnicy do brzegu mapy).
func near_spur(pos: Vector3, margin: float) -> bool:
	var p := Vector2(pos.x, pos.z)
	for spur: Dictionary in spurs:
		var start: Vector3 = spur["start"] as Vector3
		var end: Vector3 = start + (spur["dir"] as Vector3) * HALF * 1.5
		var a := Vector2(start.x, start.z)
		var b := Vector2(end.x, end.z)
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < margin:
			return true
	return false
