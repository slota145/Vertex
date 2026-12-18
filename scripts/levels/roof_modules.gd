class_name RoofModules
extends RefCounted
## Duże moduły dachów wg katalogu F2: nadbudówka-maszynownia ze schodami na dach, podniesiony taras ze schodami,
## rama billboardu z pomostem, chłodnie z estakadą rur, anteny satelitarne, szklarnia, budowa z rusztowaniem
## i lądowisko. Każdy moduł stoi przy krawędzi dachu i zajmuje prostokąt w `RoofArea` (środek dachu zostaje
## wolny dla celów zleceń). Budowane w układzie lokalnym: x wzdłuż krawędzi, z w głąb dachu, y w górę.

enum Kind { PENTHOUSE, TERRACE, BILLBOARD, COOLING, DISHES, GREENHOUSE, SCAFFOLD, HELIPAD }

## Rozmiar (wzdłuż krawędzi, w głąb dachu) każdego rodzaju.
const SIZES: Dictionary = {
	Kind.PENTHOUSE: Vector2(7.0, 6.6),
	Kind.TERRACE: Vector2(11.0, 8.0),
	Kind.BILLBOARD: Vector2(9.0, 3.2),
	Kind.COOLING: Vector2(8.0, 4.6),
	Kind.DISHES: Vector2(6.0, 5.0),
	Kind.GREENHOUSE: Vector2(7.0, 6.0),
	Kind.SCAFFOLD: Vector2(6.5, 6.5),
	Kind.HELIPAD: Vector2(11.0, 11.0),
}

var kit: RooftopKit
var builder: CityMeshBuilder
var rng: RandomNumberGenerator
var style: CityStyle
var wood: Material
var plant: StandardMaterial3D
var board: StandardMaterial3D
var paint: StandardMaterial3D

var _xform: Transform3D


func _init(rooftop: RooftopKit) -> void:
	kit = rooftop
	builder = rooftop.builder
	rng = rooftop.rng
	style = rooftop.style
	wood = style.plywood
	plant = _plain(Color(0.25, 0.42, 0.2))
	board = _plain(Color(0.2, 0.21, 0.23))
	paint = _plain(Color(0.85, 0.72, 0.3))


## Ustawia na dachu do `count` modułów (losowych spośród pasujących do wielkości dachu).
## Zwraca liczbę postawionych.
func decorate(area: RoofArea, count: int, forbidden_edges: Array[int]) -> int:
	var kinds: Array[Kind] = [Kind.PENTHOUSE, Kind.TERRACE, Kind.BILLBOARD, Kind.COOLING, Kind.DISHES,
			Kind.GREENHOUSE, Kind.SCAFFOLD]
	if minf(area.box.size.x, area.box.size.z) >= 30.0:
		kinds.append(Kind.HELIPAD)
	_shuffle(kinds)
	var placed: int = 0
	for kind: Kind in kinds:
		if placed >= count:
			break
		if _try_place(area, kind, forbidden_edges):
			placed += 1
	return placed


func _try_place(area: RoofArea, kind: Kind, forbidden_edges: Array[int]) -> bool:
	var size: Vector2 = SIZES[kind] as Vector2
	var edges: Array[int] = [0, 1, 2, 3]
	_shuffle(edges)
	for edge: int in edges:
		if forbidden_edges.has(edge) and kind == Kind.TERRACE:
			continue
		var span: Vector2 = CityBlock.edge_range(area.box, edge)
		var half: float = size.x * 0.5
		var slots: Array[float] = [span.x + RoofArea.MARGIN + 0.1 + half, (span.x + span.y) * 0.5,
				span.y - RoofArea.MARGIN - 0.1 - half]
		_shuffle(slots)
		for lateral: float in slots:
			var inward: Vector3 = -CityBlock.outward(edge)
			var edge_point: Vector3 = CityBlock.edge_point(area.box, edge, lateral, area.top()) \
					+ inward * (RoofArea.MARGIN + 0.1)
			var rect: Rect2 = RoofArea.rect_inward(edge_point, inward, size.y, size.x)
			if not area.try_reserve(rect):
				continue
			var x_axis: Vector3 = Vector3.UP.cross(inward)
			_xform = Transform3D(Basis(x_axis, Vector3.UP, inward), edge_point)
			_build(kind, size)
			return true
	return false


func _build(kind: Kind, size: Vector2) -> void:
	match kind:
		Kind.PENTHOUSE:
			_penthouse(size)
		Kind.TERRACE:
			_terrace(size)
		Kind.BILLBOARD:
			_billboard(size)
		Kind.COOLING:
			_cooling(size)
		Kind.DISHES:
			_dishes(size)
		Kind.GREENHOUSE:
			_greenhouse(size)
		Kind.SCAFFOLD:
			_scaffold(size)
		_:
			_helipad(size)


# --- moduły (układ lokalny) ---------------------------------------------------------------------

## Maszynownia 3,2 m z drzwiami, stalowymi schodami wzdłuż frontu i barierką na dachu.
func _penthouse(size: Vector2) -> void:
	var depth: float = 4.6
	var h: float = 3.2
	_box(Vector3(0, h * 0.5, depth * 0.5), Vector3(size.x, h, depth), kit.concrete)
	_box(Vector3(0, h + 0.1, depth * 0.5), Vector3(size.x + 0.3, 0.2, depth + 0.3), kit.metal)
	# Drzwi i lampa na froncie.
	_box(Vector3(size.x * 0.25, 1.05, depth + 0.02), Vector3(1.1, 2.1, 0.04), kit.dark, false)
	_box(Vector3(size.x * 0.25, 2.4, depth + 0.05), Vector3(0.4, 0.15, 0.08), kit.lamp, false)
	# Schody wzdłuż frontu: na górze przy lewym brzegu, schodzą w prawo.
	var top: Vector3 = _point(Vector3(-size.x * 0.5 + 0.1, h + 0.2, depth + 0.9))
	kit.stairs(top, _dir(Vector3.RIGHT), h + 0.2, 1.4, kit.steel, false)
	var run: float = RooftopKit.stairs_run(h + 0.2)
	_rail(Vector3(-size.x * 0.5 + 0.1, h + 0.2, depth + 1.55), Vector3(-size.x * 0.5 + 0.1 + run, 0.0, depth + 1.55))
	# Barierka na dachu (od strony krawędzi budynku i z boku bez schodów).
	_rail(Vector3(-size.x * 0.5, h + 0.2, 0.15), Vector3(size.x * 0.5, h + 0.2, 0.15))
	_rail(Vector3(size.x * 0.5 - 0.15, h + 0.2, 0.0), Vector3(size.x * 0.5 - 0.15, h + 0.2, depth))
	# Klimatyzatory na dachu nadbudówki.
	_box(Vector3(size.x * 0.2, h + 0.75, depth * 0.4), Vector3(1.4, 1.1, 1.0), kit.metal)
	_box(Vector3(-size.x * 0.1, h + 0.75, depth * 0.4), Vector3(1.4, 1.1, 1.0), kit.metal)
	kit.ladder(_point(Vector3(size.x * 0.5, 0, depth * 0.5)), h, _dir(Vector3.RIGHT))
	# Plakat obok drzwi i graffiti na boku bez drabiny (wybór z pozycji, bez losowań).
	var spot: int = CityStyle.spot_hash(_point(Vector3.ZERO))
	var posters: Array[StandardMaterial3D] = style.posters
	_decal(Vector3(size.x * 0.25 + 1.25, 1.5, depth), Vector3.BACK, Vector2(0.75, 1.0), posters[spot % posters.size()],
			Rect2(0, 0, 1, 1))
	_decal(Vector3(-size.x * 0.5, 1.5, depth * 0.5), Vector3.LEFT, Vector2(1.6, 1.6), style.graffiti,
			CityStyle.atlas_cell((spot >> 3) % 8, CityStyle.GRAFFITI_CELLS, 0.004))


## Podniesiony taras (2,1 m) przy krawędzi, szerokie schody na środku i barierki.
func _terrace(size: Vector2) -> void:
	var depth: float = 4.4
	var h: float = 2.1
	_box(Vector3(0, h * 0.5, depth * 0.5), Vector3(size.x, h, depth), kit.concrete)
	var stair_w: float = 3.0
	var top: Vector3 = _point(Vector3(0, h, depth))
	kit.stairs(top, _dir(Vector3.BACK), h, stair_w)
	_rail(Vector3(-size.x * 0.5, h, 0.1), Vector3(size.x * 0.5, h, 0.1))
	for s: float in [-1.0, 1.0]:
		var inner: float = s * (stair_w * 0.5 + 0.1)
		_rail(Vector3(inner, h, depth - 0.1), Vector3(s * size.x * 0.5, h, depth - 0.1))
		_rail(Vector3(s * (size.x * 0.5 - 0.1), h, depth), Vector3(s * (size.x * 0.5 - 0.1), h, 0.0))
	# Donice i ławki na tarasie (zasłony do pasa).
	for x: float in [-size.x * 0.32, size.x * 0.32]:
		_box(Vector3(x, h + 0.4, depth * 0.45), Vector3(2.2, 0.8, 0.9), kit.concrete)
		_box(Vector3(x, h + 0.82, depth * 0.45), Vector3(2.0, 0.05, 0.7), plant, false)
	if rng.randf() < 0.6:
		_box(Vector3(0, h + 2.4, depth * 0.35), Vector3(size.x * 0.5, 0.08, 2.6), kit.crane_paint, false)
		for x: float in [-size.x * 0.24, size.x * 0.24]:
			_box(Vector3(x, h + 1.2, depth * 0.35 + 1.2), Vector3(0.1, 2.4, 0.1), kit.metal, false)


## Rama billboardu na nogach, tablica (zasłona i punkt zaczepienia) i pomost serwisowy za nią.
func _billboard(size: Vector2) -> void:
	var legs_h: float = 2.6
	var panel_h: float = 4.2
	for x: float in [-size.x * 0.4, size.x * 0.4]:
		for z: float in [0.4, 2.6]:
			_box(Vector3(x, (legs_h + panel_h) * 0.5, z), Vector3(0.3, legs_h + panel_h, 0.3), kit.steel)
	_box(Vector3(0, legs_h + panel_h * 0.5, 0.5), Vector3(size.x, panel_h, 0.25), board)
	# Reklama korporacji po obu stronach tablicy (świeci jak ekran), wariant z pozycji (bez losowań).
	var ad_h: float = panel_h - 0.5
	var ad: StandardMaterial3D = style.billboards[CityStyle.spot_hash(_point(Vector3.ZERO)) % style.billboards.size()]
	for side: float in [-1.0, 1.0]:
		var normal: Vector3 = _dir(Vector3(0, 0, side))
		var face: Vector3 = _point(Vector3(0, legs_h + panel_h * 0.5, 0.5 + side * 0.125)) + normal * 0.01
		builder.add_quad(face, Vector3.UP.cross(normal).normalized(), Vector3.UP, Vector2(ad_h * 16.0 / 9.0, ad_h), ad,
				Rect2(0, 0, 1, 1))
	var accent: Material = kit.lamp_cyan if rng.randf() < 0.6 else kit.lamp
	_box(Vector3(0, legs_h + panel_h - 0.3, 0.66), Vector3(size.x - 0.6, 0.15, 0.06), accent, false)
	_box(Vector3(0, legs_h + 0.3, 0.66), Vector3(size.x - 0.6, 0.15, 0.06), accent, false)
	# Pomost z barierką na wysokości 2,4 m.
	_box(Vector3(0, legs_h - 0.1, 1.6), Vector3(size.x, 0.2, 1.8), kit.steel)
	_rail(Vector3(-size.x * 0.5, legs_h, 2.45), Vector3(size.x * 0.5, legs_h, 2.45))
	kit.ladder(_point(Vector3(size.x * 0.4 - 0.6, 0, 2.6)), legs_h, _dir(Vector3.BACK))


## Dwie chłodnie z wentylatorami i estakada rur.
func _cooling(size: Vector2) -> void:
	for x: float in [-size.x * 0.25, size.x * 0.25]:
		var p: Vector3 = _point(Vector3(x, 1.5, 1.9))
		builder.add_cylinder(Transform3D(Basis.IDENTITY, p), 1.6, 3.0, kit.metal)
		builder.add_cylinder(Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.55), 1.3, 0.1, kit.dark, false)
	for y: float in [1.2, 2.0]:
		_beam(Vector3(-size.x * 0.5, y, 4.1), Vector3(size.x * 0.5, y, 4.1), Vector2(0.4, 0.4), kit.steel)
	for x: float in [-size.x * 0.4, 0.0, size.x * 0.4]:
		_box(Vector3(x, 1.2, 4.1), Vector3(0.15, 2.4, 0.15), kit.metal, false)


## Duża antena satelitarna na postumencie i dwie małe.
func _dishes(size: Vector2) -> void:
	_box(Vector3(0, 0.8, 2.4), Vector3(1.4, 1.6, 1.4), kit.concrete)
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(-40.0))
	builder.add_cylinder(Transform3D(_xform.basis * tilt, _point(Vector3(0, 2.6, 2.4))), 2.1, 0.25, kit.metal, true)
	_box(Vector3(0, 2.0, 2.4), Vector3(0.3, 1.0, 0.3), kit.steel)
	for x: float in [-size.x * 0.38, size.x * 0.38]:
		_box(Vector3(x, 0.6, 4.0), Vector3(0.2, 1.2, 0.2), kit.steel)
		builder.add_cylinder(Transform3D(_xform.basis * tilt, _point(Vector3(x, 1.3, 4.0))), 0.7, 0.12, kit.metal,
				false)
	_box(Vector3(size.x * 0.3, 0.5, 1.0), Vector3(1.2, 1.0, 0.8), kit.dark)


## Szklarnia (stalowa rama, szyby) z donicami przed wejściem.
func _greenhouse(size: Vector2) -> void:
	var depth: float = 3.8
	var h: float = 2.8
	var w: float = size.x
	for x: float in [-w * 0.5, -w * 0.17, w * 0.17, w * 0.5]:
		for z: float in [0.0, depth]:
			_box(Vector3(x, h * 0.5, z), Vector3(0.12, h, 0.12), kit.steel, false)
	_box(Vector3(0, h, depth * 0.5), Vector3(w, 0.08, depth), kit.glass)
	_box(Vector3(0, h * 0.5, 0.0), Vector3(w, h, 0.06), kit.glass)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(s * w * 0.5, h * 0.5, depth * 0.5), Vector3(0.06, h, depth), kit.glass)
		# Front z wejściem pośrodku.
		_box(Vector3(s * (w * 0.25 + 0.7), h * 0.5, depth), Vector3(w * 0.5 - 1.4, h, 0.06), kit.glass)
	for x: float in [-w * 0.3, w * 0.3]:
		_box(Vector3(x, 0.35, depth * 0.5), Vector3(1.6, 0.7, 2.4), wood)
		_box(Vector3(x, 0.72, depth * 0.5), Vector3(1.4, 0.06, 2.2), plant, false)
	for x: float in [-w * 0.35, w * 0.35]:
		_box(Vector3(x, 0.4, depth + 1.2), Vector3(1.8, 0.8, 0.8), wood)
		_box(Vector3(x, 0.82, depth + 1.2), Vector3(1.6, 0.05, 0.6), plant, false)


## Niedokończona nadbudowa: słupy z prętami, kawałek stropu na 4,5 m i rusztowanie z pomostem na 2,2 m.
func _scaffold(size: Vector2) -> void:
	var h: float = 4.5
	var half := Vector2(size.x * 0.5 - 0.4, size.y - 0.4)
	for x: float in [-half.x, half.x]:
		for z: float in [0.4, half.y]:
			_box(Vector3(x, h * 0.5, z), Vector3(0.5, h, 0.5), kit.concrete)
			_beam(Vector3(x, h, z), Vector3(x + 0.1, h + 1.4, z), Vector2(0.05, 0.05), kit.steel, false)
	_box(Vector3(-size.x * 0.2, h + 0.15, size.y * 0.3), Vector3(size.x * 0.6, 0.3, size.y * 0.55), kit.concrete)
	# Rusztowanie wzdłuż wewnętrznej strony i pomost.
	var z_front: float = size.y - 0.2
	for x: float in [-half.x, 0.0, half.x]:
		_beam(Vector3(x, 0, z_front), Vector3(x, h, z_front), Vector2(0.08, 0.08), kit.crane_paint, false)
	for y: float in [2.2, 4.0]:
		_beam(Vector3(-half.x, y, z_front), Vector3(half.x, y, z_front), Vector2(0.08, 0.08), kit.crane_paint, false)
	_box(Vector3(0, 2.15, z_front - 0.6), Vector3(half.x * 2.0, 0.1, 1.2), wood)
	kit.ladder(_point(Vector3(half.x - 0.8, 0, z_front)), 2.2, _dir(Vector3.BACK))
	_box(Vector3(size.x * 0.25, 0.5, size.y * 0.5), Vector3(1.6, 1.0, 1.2), wood)


## Lądowisko: malowany pierścień na płycie i budka kontrolna w rogu.
func _helipad(size: Vector2) -> void:
	var center := Vector3(0, 0.03, size.y * 0.5)
	_box(center, Vector3(size.x - 1.0, 0.04, size.y - 1.0), kit.dark, false)
	var radius: float = size.x * 0.36
	for k: int in 8:
		var a: float = TAU * k / 8.0
		var b: float = TAU * (k + 1) / 8.0
		_beam(center + Vector3(cos(a), 0.03, sin(a)) * radius, center + Vector3(cos(b), 0.03, sin(b)) * radius,
				Vector2(0.4, 0.04), paint, false)
	_box(center + Vector3(-1.0, 0.04, 0), Vector3(0.4, 0.04, 3.0), paint, false)
	_box(center + Vector3(1.0, 0.04, 0), Vector3(0.4, 0.04, 3.0), paint, false)
	_box(center + Vector3(0, 0.04, 0), Vector3(2.0, 0.04, 0.4), paint, false)
	_box(Vector3(size.x * 0.5 - 1.3, 1.3, 1.3), Vector3(2.2, 2.6, 2.2), kit.concrete)
	_box(Vector3(size.x * 0.5 - 1.3, 2.0, 2.42), Vector3(1.6, 0.6, 0.04), kit.glass, false)


# --- pomocnicze ---------------------------------------------------------------------------------

func _point(local: Vector3) -> Vector3:
	return _xform * local


func _dir(local: Vector3) -> Vector3:
	return _xform.basis * local


func _box(local: Vector3, size: Vector3, mat: Material, collide: bool = true) -> void:
	builder.add_box(Transform3D(_xform.basis, _point(local)), size, mat, collide, collide)


## Naklejka na licu modułu: `local` = punkt na licu, `normal` = lokalna normalna lica.
func _decal(local: Vector3, normal: Vector3, size: Vector2, mat: Material, uv: Rect2) -> void:
	var n: Vector3 = _dir(normal)
	builder.add_quad(_point(local) + n * CityStyle.DECAL, Vector3.UP.cross(n).normalized(), Vector3.UP, size, mat, uv)


func _beam(a: Vector3, b: Vector3, thickness: Vector2, mat: Material, collide: bool = true) -> void:
	builder.add_beam(_point(a), _point(b), thickness, mat, collide, collide)


func _rail(a: Vector3, b: Vector3) -> void:
	_beam(a + Vector3.UP * RooftopKit.RAIL_HEIGHT, b + Vector3.UP * RooftopKit.RAIL_HEIGHT, Vector2(0.08, 0.08),
			kit.metal)
	var posts: int = maxi(1, ceili(a.distance_to(b) / 2.0))
	for k: int in posts + 1:
		var p: Vector3 = a.lerp(b, float(k) / posts)
		_beam(p, p + Vector3.UP * RooftopKit.RAIL_HEIGHT, Vector2(0.06, 0.06), kit.metal, false)


func _shuffle(items: Array) -> void:
	for i: int in range(items.size() - 1, 0, -1):
		var j: int = rng.randi() % (i + 1)
		var tmp: Variant = items[i]
		items[i] = items[j]
		items[j] = tmp


func _plain(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	return mat
