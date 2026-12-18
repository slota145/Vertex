class_name RoadKit
extends RefCounted
## Ziemia miasta wg kwartałów `StreetPlan` (mapa w bazie, I6f): asfalt jezdni z oznakowaniem (przerywana oś
## ulic, podwójna żółta i pasy na alejach, linie krawędziowe, przejścia dla pieszych i linie stopu przed
## skrzyżowaniami, studzienki) oraz podniesione płyty kwartałów: chodniki z płyt z krawężnikiem przy jezdni,
## betonowe zaułki i podwórka w środku kwartału, za obwodnicą pusty plac. Przy krawężnikach latarnie.
## Bez losowań (warianty z `CityStyle.spot_mix`). Płyty mają jedną kolizję na komórkę; krawężnik `CURB`
## jest na tyle niski, że kapsuła gracza na niego wchodzi.

## Wysokość chodników i płyt kwartałów nad jezdnią (m).
const CURB: float = 0.1
## Szerokość krawężnika i jego wysunięcie ponad płyty (m).
const CURB_STONE: float = 0.3
const CURB_RISE: float = 0.012
## Grubość płyt pod powierzchnią jezdni (m): bez szczelin przy krawędziach.
const SLAB_DEPTH: float = 0.2
## Farba nad asfaltem i rozmiar tekstury przetarć (m na powtórzenie).
const PAINT_Y: float = 0.012
const PAINT_TILE: float = 4.0
## Linie: szerokość, kreska i przerwa osi, odsunięcie linii krawędziowej od krawężnika, rozstaw podwójnej żółtej.
const LINE: float = 0.15
const DASH: float = 3.0
const DASH_GAP: float = 4.5
const EDGE_LINE_INSET: float = 0.45
const DOUBLE_GAP: float = 0.14
## Przejście dla pieszych: szerokość pasów zebry, ich rozstaw i odstęp od krawężników; linia stopu.
const ZEBRA_STRIPE: float = 0.5
const ZEBRA_STEP: float = 1.0
const STOP_LINE: float = 0.4
const STOP_GAP: float = 0.9
## Odcinki osi tuż przed skrzyżowaniem i ślepym końcem bez oznakowania (m).
const JUNCTION_MARGIN: float = 1.4
const DEAD_END_MARGIN: float = 3.0
## Latarnie: odstęp wzdłuż chodnika, odsunięcie od krawężnika, wysokość, wysięg ramienia.
const LAMP_STEP: float = 24.0
const LAMP_INSET: float = 0.55
const LAMP_HEIGHT: float = 7.5
const LAMP_REACH: float = 1.9
## Latarnie nie stoją bliżej wylotu skrzyżowania niż tyle (m).
const LAMP_CLEARANCE: float = 2.5

var builder: CityMeshBuilder
var style: CityStyle
## Słupy latarń: przeszkody dla wystroju ulicy (`StreetKit`).
var props: Array[AABB] = []


func _init(target: CityMeshBuilder, city_style: CityStyle) -> void:
	builder = target
	style = city_style


## Cała ziemia: asfalt pod miastem (kwadrat `extent`), płyty komórek, plac za obwodnicą, oznakowanie i latarnie.
func build(plan: StreetPlan, extent: float) -> void:
	builder.add_box(Transform3D(Basis.IDENTITY, Vector3(0.0, -0.5, 0.0)), Vector3(extent, 1.0, extent), style.asphalt)
	for i: int in plan.size:
		for j: int in plan.size:
			_cell_slab(plan, Vector2i(i, j))
	_outskirts(plan, extent)
	for axis: int in 2:
		for line: int in plan.size + 1:
			var r: int = 0
			while r < plan.size:
				if not plan.is_road(axis, line, r):
					r += 1
					continue
				var first: int = r
				while r < plan.size and plan.is_road(axis, line, r):
					r += 1
				_road_run(plan, axis, line, first, r - 1)


# --- płyty kwartałów -------------------------------------------------------------------------------

## Płyta komórki: środek (pod budynkiem, zaułki, podwórka) z betonu, przy jezdniach chodnik i krawężnik.
func _cell_slab(plan: StreetPlan, cell: Vector2i) -> void:
	var slab: Rect2 = plan.slab_rect(cell)
	var rect: Rect2 = plan.cell_rect(cell)
	builder.add_collision_box(Transform3D(Basis.IDENTITY, _slab_center(slab, 0.0)),
			Vector3(slab.size.x, CURB + SLAB_DEPTH, slab.size.y))
	var road: Array[bool] = []
	for edge: int in 4:
		road.append(plan.edge_gap(cell, edge) == StreetPlan.Gap.ROAD)
	var x0: float = rect.position.x if road[RooftopKit.Edge.MIN_X] else slab.position.x
	var x1: float = rect.end.x if road[RooftopKit.Edge.MAX_X] else slab.end.x
	var z0: float = rect.position.y if road[RooftopKit.Edge.MIN_Z] else slab.position.y
	var z1: float = rect.end.y if road[RooftopKit.Edge.MAX_Z] else slab.end.y
	_top(Rect2(x0, z0, x1 - x0, z1 - z0), style.yard)
	_sidewalks(slab, Rect2(x0, z0, x1 - x0, z1 - z0), road)


## Chodniki płyty `slab` poza środkiem `inner` przy krawędziach z jezdnią (`road`): pasy X na całą długość
## płyty, pasy Z między nimi; krawężnik wzdłuż całej krawędzi płyty od strony jezdni.
func _sidewalks(slab: Rect2, inner: Rect2, road: Array[bool]) -> void:
	var cut_z0: float = CURB_STONE if road[RooftopKit.Edge.MIN_Z] else 0.0
	var cut_z1: float = CURB_STONE if road[RooftopKit.Edge.MAX_Z] else 0.0
	if road[RooftopKit.Edge.MIN_X]:
		_top(Rect2(slab.position.x + CURB_STONE, slab.position.y + cut_z0, inner.position.x - slab.position.x - CURB_STONE,
				slab.size.y - cut_z0 - cut_z1), style.sidewalk)
		_curb(Rect2(slab.position.x, slab.position.y, CURB_STONE, slab.size.y))
	if road[RooftopKit.Edge.MAX_X]:
		_top(Rect2(inner.end.x, slab.position.y + cut_z0, slab.end.x - inner.end.x - CURB_STONE,
				slab.size.y - cut_z0 - cut_z1), style.sidewalk)
		_curb(Rect2(slab.end.x - CURB_STONE, slab.position.y, CURB_STONE, slab.size.y))
	if road[RooftopKit.Edge.MIN_Z]:
		_top(Rect2(inner.position.x, slab.position.y + CURB_STONE, inner.size.x,
				inner.position.y - slab.position.y - CURB_STONE), style.sidewalk)
		_curb(Rect2(slab.position.x, slab.position.y, slab.size.x, CURB_STONE))
	if road[RooftopKit.Edge.MAX_Z]:
		_top(Rect2(inner.position.x, inner.end.y, inner.size.x, slab.end.y - inner.end.y - CURB_STONE), style.sidewalk)
		_curb(Rect2(slab.position.x, slab.end.y - CURB_STONE, slab.size.x, CURB_STONE))


## Plac za obwodnicą: po zewnętrznej stronie każdej z czterech dróg chodnik z krawężnikiem, dalej beton
## aż do brzegu `extent` (pasy X na całą głębokość, pasy Z między nimi).
func _outskirts(plan: StreetPlan, extent: float) -> void:
	var half: float = extent * 0.5
	var lo: float = plan.line_pos(0)
	var hi: float = plan.line_pos(plan.size)
	var curb_x0: float = lo - plan.road_width(StreetPlan.X, 0) * 0.5 + plan.sidewalk(StreetPlan.X, 0)
	var curb_x1: float = hi + plan.road_width(StreetPlan.X, plan.size) * 0.5 - plan.sidewalk(StreetPlan.X, plan.size)
	var curb_z0: float = lo - plan.road_width(StreetPlan.Z, 0) * 0.5 + plan.sidewalk(StreetPlan.Z, 0)
	var curb_z1: float = hi + plan.road_width(StreetPlan.Z, plan.size) * 0.5 - plan.sidewalk(StreetPlan.Z, plan.size)
	var walk_x0: float = curb_x0 - plan.sidewalk(StreetPlan.X, 0)
	var walk_x1: float = curb_x1 + plan.sidewalk(StreetPlan.X, plan.size)
	var walk_z0: float = curb_z0 - plan.sidewalk(StreetPlan.Z, 0)
	var walk_z1: float = curb_z1 + plan.sidewalk(StreetPlan.Z, plan.size)
	# [płyta, pas chodnika, krawężnik]
	var parts: Array[Array] = [
		[Rect2(-half, -half, curb_x0 + half, extent), Rect2(walk_x0, walk_z0, curb_x0 - walk_x0, walk_z1 - walk_z0),
				Rect2(curb_x0 - CURB_STONE, curb_z0 - CURB_STONE, CURB_STONE, curb_z1 - curb_z0 + CURB_STONE * 2.0)],
		[Rect2(curb_x1, -half, half - curb_x1, extent), Rect2(curb_x1, walk_z0, walk_x1 - curb_x1, walk_z1 - walk_z0),
				Rect2(curb_x1, curb_z0 - CURB_STONE, CURB_STONE, curb_z1 - curb_z0 + CURB_STONE * 2.0)],
		[Rect2(curb_x0, -half, curb_x1 - curb_x0, curb_z0 + half), Rect2(curb_x0, walk_z0, curb_x1 - curb_x0, curb_z0 - walk_z0),
				Rect2(curb_x0, curb_z0 - CURB_STONE, curb_x1 - curb_x0, CURB_STONE)],
		[Rect2(curb_x0, curb_z1, curb_x1 - curb_x0, half - curb_z1), Rect2(curb_x0, curb_z1, curb_x1 - curb_x0, walk_z1 - curb_z1),
				Rect2(curb_x0, curb_z1, curb_x1 - curb_x0, CURB_STONE)],
	]
	for part: Array in parts:
		var slab: Rect2 = part[0] as Rect2
		var walk: Rect2 = part[1] as Rect2
		builder.add_collision_box(Transform3D(Basis.IDENTITY, _slab_center(slab, 0.0)),
				Vector3(slab.size.x, CURB + SLAB_DEPTH, slab.size.y))
		_curb(part[2] as Rect2)
		# Beton placu wokół pasa chodnika (do czterech prostokątów).
		for piece: Rect2 in _around(slab, walk):
			_top(piece, style.yard)
		_top(walk.intersection(slab), style.sidewalk)


## Prostokąty `outer` poza `hole` (pasy po bokach na całą wysokość, góra i dół między nimi).
func _around(outer: Rect2, hole: Rect2) -> Array[Rect2]:
	var h: Rect2 = hole.intersection(outer)
	if not h.has_area():
		return [outer]
	var result: Array[Rect2] = []
	for piece: Rect2 in [Rect2(outer.position.x, outer.position.y, h.position.x - outer.position.x, outer.size.y),
			Rect2(h.end.x, outer.position.y, outer.end.x - h.end.x, outer.size.y),
			Rect2(h.position.x, outer.position.y, h.size.x, h.position.y - outer.position.y),
			Rect2(h.position.x, h.end.y, h.size.x, outer.end.y - h.end.y)]:
		if piece.size.x > 0.01 and piece.size.y > 0.01:
			result.append(piece)
	return result


# --- jezdnie ---------------------------------------------------------------------------------------

## Odcinek drogi z odcinkami `ra`..`rb` linii: oś, pasy, linie krawędziowe, przejścia i linie stopu przy
## skrzyżowaniach, studzienki, latarnie po obu stronach.
func _road_run(plan: StreetPlan, axis: int, line: int, ra: int, rb: int) -> void:
	var half: float = plan.road_width(axis, line) * 0.5 - plan.sidewalk(axis, line)
	var avenue: bool = plan.road_class(axis, line) == StreetPlan.Road.AVENUE
	var start: float = plan.line_pos(ra)
	var finish: float = plan.line_pos(rb + 1)
	var center_cuts: Array[Vector2] = []
	var side_cuts: Array[Array] = [[], []]
	var ends: Array[bool] = [false, false]
	for node: int in range(ra, rb + 2):
		var u: float = plan.line_pos(node)
		var left: bool = plan.crossing(axis, line, node, -1)
		var right: bool = plan.crossing(axis, line, node, 1)
		if not left and not right:
			continue
		if node == ra:
			ends[0] = true
		if node == rb + 1:
			ends[1] = true
		var cw: float = plan.road_width(1 - axis, node) * 0.5
		var cs: float = plan.sidewalk(1 - axis, node)
		center_cuts.append(Vector2(u - cw - JUNCTION_MARGIN, u + cw + JUNCTION_MARGIN))
		for k: int in 2:
			if [left, right][k]:
				(side_cuts[k] as Array).append(Vector2(u - (cw - cs) - 0.2, u + (cw - cs) + 0.2))
		for dir: int in [-1, 1]:
			if (dir < 0 and node > ra) or (dir > 0 and node <= rb):
				_crossing_marks(plan, axis, line, u + dir * (cw - cs * 0.5), half, cs, dir)
	var from: float = start + (0.0 if ends[0] else DEAD_END_MARGIN)
	var to: float = finish - (0.0 if ends[1] else DEAD_END_MARGIN)
	if avenue:
		for v: float in [-DOUBLE_GAP, DOUBLE_GAP]:
			_line(plan, axis, line, from, to, v, center_cuts, style.paint_yellow, false, 0.12)
		for v: float in [-half * 0.5, half * 0.5]:
			_line(plan, axis, line, from, to, v, center_cuts, style.paint_white, true)
	else:
		_line(plan, axis, line, from, to, 0.0, center_cuts, style.paint_white, true)
	# Linie krawędziowe kończą się przy przejściach (po obu stronach), latarnie omijają tylko wyloty dróg.
	var edge_from: float = start + (0.0 if ends[0] else 0.5)
	var edge_to: float = finish - (0.0 if ends[1] else 0.5)
	for k: int in 2:
		var side: float = -1.0 if k == 0 else 1.0
		var openings: Array[Vector2] = []
		openings.assign(side_cuts[k] as Array)
		_line(plan, axis, line, edge_from, edge_to, side * (half - EDGE_LINE_INSET), center_cuts, style.paint_white,
				false)
		_lamps(plan, axis, line, start, finish, side * (half + LAMP_INSET), -side, openings)
	_manholes(plan, axis, line, start, finish, half, center_cuts)


## Zebra w poprzek jezdni (środek `u`, szerokość chodnika drogi poprzecznej `width`) i linia stopu
## za nią na pasie wjeżdżającym na skrzyżowanie (ruch prawostronny). `dir` = strona węzła, z której jest dojazd.
func _crossing_marks(plan: StreetPlan, axis: int, line: int, u: float, half: float, width: float, dir: int) -> void:
	var along: Vector3 = StreetPlan.along(axis)
	var length: float = width - 0.4
	var v: float = -half + 0.35 + ZEBRA_STRIPE * 0.5
	while v < half - 0.35 - ZEBRA_STRIPE * 0.5 + 0.01:
		_paint(plan.to_world(axis, line, u, v, PAINT_Y), along, length, ZEBRA_STRIPE, style.paint_white)
		v += ZEBRA_STEP
	# Pas wjeżdżający: po prawej ręce jadącego w stronę węzła (w kierunku -dir wzdłuż u).
	var right: Vector3 = along.cross(Vector3.UP) * -float(dir)
	var lane: float = signf(right.dot(StreetPlan.across(axis)))
	var stop_u: float = u + float(dir) * (width * 0.5 + STOP_GAP)
	_paint(plan.to_world(axis, line, stop_u, lane * half * 0.5, PAINT_Y), StreetPlan.across(axis), half - 0.2,
			STOP_LINE, style.paint_white)


## Linia wzdłuż jezdni w odległości `v` od osi, od `from` do `to` bez przedziałów `cuts`; przerywana albo ciągła.
func _line(plan: StreetPlan, axis: int, line: int, from: float, to: float, v: float, cuts: Array[Vector2],
		mat: Material, dashed: bool, width: float = LINE) -> void:
	var along: Vector3 = StreetPlan.along(axis)
	for piece: Vector2 in _subtract(Vector2(from, to), cuts):
		if not dashed:
			if piece.y - piece.x > 0.3:
				_paint(plan.to_world(axis, line, (piece.x + piece.y) * 0.5, v, PAINT_Y), along, piece.y - piece.x,
						width, mat)
			continue
		# Kreski w rytmie od początku linii (z obu stron przerwy wyglądają tak samo).
		var period: float = DASH + DASH_GAP
		var a: float = from + ceilf((piece.x - from) / period) * period
		while a + DASH <= piece.y:
			_paint(plan.to_world(axis, line, a + DASH * 0.5, v, PAINT_Y), along, DASH, width, mat)
			a += period


## Latarnie po jednej stronie jezdni (na chodniku `v`), ramieniem w stronę `toward` (±1 w poprzek),
## co `LAMP_STEP` od przesunięcia z hasha linii; bez wylotów skrzyżowań (`cuts`).
func _lamps(plan: StreetPlan, axis: int, line: int, from: float, to: float, v: float, toward: float,
		cuts: Array[Vector2]) -> void:
	var phase: float = float(CityStyle.spot_mix(plan.to_world(axis, line, from, v, 0.0)) % 100) / 100.0 * LAMP_STEP
	var u: float = from + LAMP_CLEARANCE + phase
	while u < to - LAMP_CLEARANCE:
		var free: bool = true
		for cut: Vector2 in cuts:
			free = free and (u < cut.x - LAMP_CLEARANCE or u > cut.y + LAMP_CLEARANCE)
		if free:
			_lamp(plan.to_world(axis, line, u, v, CURB), StreetPlan.across(axis) * toward)
		u += LAMP_STEP


## Studzienki na jezdni (na co drugim pasie ruchu, z hasha) i kratki ściekowe przy krawężnikach.
func _manholes(plan: StreetPlan, axis: int, line: int, from: float, to: float, half: float,
		cuts: Array[Vector2]) -> void:
	var u: float = from + 6.0
	while u < to - 6.0:
		var p: Vector3 = plan.to_world(axis, line, u, 0.0, 0.0)
		var h: int = CityStyle.spot_mix(p)
		var inside: bool = false
		for cut: Vector2 in cuts:
			inside = inside or (u > cut.x - 1.0 and u < cut.y + 1.0)
		if not inside:
			if h % 3 == 0:
				var v: float = (half * 0.5) * (1.0 if (h >> 4) % 2 == 0 else -1.0)
				builder.add_cylinder(Transform3D(Basis.IDENTITY, plan.to_world(axis, line, u, v, 0.012)), 0.38, 0.024,
						style.metal, false)
			if (h >> 6) % 2 == 0:
				var side: float = 1.0 if (h >> 8) % 2 == 0 else -1.0
				var drain: Vector3 = plan.to_world(axis, line, u + 2.0, side * (half - 0.28), 0.008)
				builder.add_box(Transform3D(_flat_basis(StreetPlan.along(axis)), drain), Vector3(0.36, 0.016, 0.8),
						style.grating, false, false)
		u += 13.0


## Latarnia na chodniku: cokół, słup (kolizja), ramię nad jezdnią i klosz świecący od spodu.
func _lamp(base: Vector3, toward: Vector3) -> void:
	builder.add_box(Transform3D(Basis.IDENTITY, base + Vector3.UP * 0.25), Vector3(0.3, 0.5, 0.3), style.metal, false)
	builder.add_cylinder(Transform3D(Basis.IDENTITY, base + Vector3.UP * LAMP_HEIGHT * 0.5), 0.085, LAMP_HEIGHT,
			style.metal, true)
	var top: Vector3 = base + Vector3.UP * (LAMP_HEIGHT - 0.1)
	var tip: Vector3 = top + toward * LAMP_REACH + Vector3.UP * 0.3
	builder.add_beam(top, tip, Vector2(0.08, 0.08), style.metal, false, false)
	var basis: Basis = _flat_basis(toward)
	builder.add_box(Transform3D(basis, tip + toward * 0.3 + Vector3.DOWN * 0.02), Vector3(0.34, 0.12, 0.85),
			style.dark, false, false)
	builder.add_box(Transform3D(basis, tip + toward * 0.3 + Vector3.DOWN * 0.09), Vector3(0.26, 0.02, 0.62),
			style.street_lamp, false, false)
	props.append(AABB(base - Vector3(0.3, 0.0, 0.3), Vector3(0.6, LAMP_HEIGHT, 0.6)))


# --- pomocnicze ------------------------------------------------------------------------------------

## Pasek farby na ziemi: środek, kierunek dłuższego boku, długość, szerokość.
func _paint(center: Vector3, dir: Vector3, length: float, width: float, mat: Material) -> void:
	var h: int = CityStyle.spot_mix(center)
	var uv := Rect2(float(h % 97) / 97.0, float((h >> 8) % 89) / 89.0, length / PAINT_TILE, width / PAINT_TILE)
	builder.add_quad(center, dir, Vector3.UP.cross(dir), Vector2(length, width), mat, uv)


## Wierzch płyty (bez kolizji): prostopadłościan od `-SLAB_DEPTH` do `CURB`.
func _top(rect: Rect2, mat: Material) -> void:
	if rect.size.x < 0.01 or rect.size.y < 0.01:
		return
	builder.add_box(Transform3D(Basis.IDENTITY, _slab_center(rect, 0.0)), Vector3(rect.size.x, CURB + SLAB_DEPTH,
			rect.size.y), mat, false, false)


## Krawężnik: odrobinę wyższy od płyt (bez migotania wspólnych powierzchni).
func _curb(rect: Rect2) -> void:
	if rect.size.x < 0.01 or rect.size.y < 0.01:
		return
	builder.add_box(Transform3D(Basis.IDENTITY, _slab_center(rect, CURB_RISE)),
			Vector3(rect.size.x, CURB + CURB_RISE + SLAB_DEPTH, rect.size.y), style.curb, false, false)


func _slab_center(rect: Rect2, rise: float) -> Vector3:
	return Vector3(rect.get_center().x, (CURB + rise - SLAB_DEPTH) * 0.5, rect.get_center().y)


## Baza z osią z wzdłuż poziomego `dir` (y w górę).
func _flat_basis(dir: Vector3) -> Basis:
	return Basis(Vector3.UP.cross(dir), Vector3.UP, dir)


## Przedział `span` bez przedziałów `cuts` (posortowane kawałki).
func _subtract(span: Vector2, cuts: Array[Vector2]) -> Array[Vector2]:
	var pieces: Array[Vector2] = [span]
	for cut: Vector2 in cuts:
		var next: Array[Vector2] = []
		for piece: Vector2 in pieces:
			if cut.y <= piece.x or cut.x >= piece.y:
				next.append(piece)
				continue
			if cut.x > piece.x:
				next.append(Vector2(piece.x, cut.x))
			if cut.y < piece.y:
				next.append(Vector2(cut.y, piece.y))
		pieces = next
	return pieces
