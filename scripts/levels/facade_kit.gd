class_name FacadeKit
extends RefCounted
## Wystrój lic budynków: tylko wygląd (bez kolizji) i bez losowań — wybór wariantu z hasha pozycji
## (`CityStyle.spot_hash`), więc układ miasta i sieć patrolowa się nie przesuwają.
## Neony wież korporacji (koncept A1), kable, rury i girlandy żarówek nad ulicami (A3/A5) oraz rury
## na fasadach (A1/A3).

## Grubość listwy neonu i jej odsunięcie od lica (m).
const NEON: float = 0.14
const NEON_OFFSET: float = 0.07
## Najkrótsza listwa narożnika (m); niższe wieże dostają tylko pas pod koroną.
const NEON_MIN_RUN: float = 12.0
## Emblemat: najmniejszy i największy bok (m), odstęp od korony.
const EMBLEM_MIN: float = 4.0
const EMBLEM_MAX: float = 9.0
const EMBLEM_BELOW_TOP: float = 3.0
## Emblemat tylko na wieżach co najmniej tak wysokich (m) i na co trzeciej (hash).
const EMBLEM_MIN_TOP: float = 60.0
## Kable nad ulicą: najniższa wysokość (m), grubość, zwis na metr przęsła, odstęp od kładek.
const CABLE_MIN_Y: float = 7.0
const CABLE: float = 0.075
const CABLE_SAG: float = 0.09
const WALKWAY_CLEARANCE: float = 3.5
## Najszersza ulica, nad którą wieszamy kable (m).
const MAX_SPAN: float = 30.0
## Girlandy żarówek: najniższy zaczep (m, nad budami) i odstęp żarówek (m).
const BULB_MIN_Y: float = 6.0
const BULB_STEP: float = 0.9
## Przerwa węższa niż tyle metrów to zaułek (girlandy częściej).
const ALLEY_GAP: float = 9.0
## Rury na fasadach: promień głównej i bocznej, odstęp od lica, co ile obejma.
const PIPE: float = 0.16
const PIPE_THIN: float = 0.08
const PIPE_OFFSET: float = 0.3
const CLAMP_STEP: float = 3.5

var builder: CityMeshBuilder
var style: CityStyle


func _init(target: CityMeshBuilder, city_style: CityStyle) -> void:
	builder = target
	style = city_style


## Wieża korporacji (A1): cyjanowe listwy na części narożników (od wysokości ponad skrzydłami do korony,
## część zaczyna się wyżej — schodkowy rytm), pas pod koroną i świecący emblemat na licu zwróconym do `focus`.
func corporate_neon(block: CityBlock, focus: Vector3) -> void:
	var top: float = block.solid_top()
	var start: float = top * 0.3
	for wing: BuildingWing in block.wings:
		start = maxf(start, wing.top() + 1.5)
	var outline: PackedVector2Array = block.footprint(NEON_OFFSET)
	var band: float = top - 1.2
	for k: int in outline.size():
		var a: Vector2 = outline[k]
		var b: Vector2 = outline[(k + 1) % outline.size()]
		builder.add_beam(Vector3(a.x, band, a.y), Vector3(b.x, band, b.y), Vector2(NEON, NEON * 1.4),
				style.neon_cyan, false, false)
	if top - start < NEON_MIN_RUN:
		return
	for k: int in outline.size():
		var p: Vector2 = outline[k]
		var spot: int = CityStyle.spot_mix(Vector3(p.x, top, p.y))
		if spot % 4 == 0:
			continue
		var from: float = start + float(spot % 3) * (top - start) * 0.15
		builder.add_beam(Vector3(p.x, from, p.y), Vector3(p.x, band, p.y), Vector2(NEON, NEON), style.neon_cyan,
				false, false)
	if top >= EMBLEM_MIN_TOP and CityStyle.spot_mix(block.mass.get_center()) % 3 == 0:
		_emblem(block, top, focus)


## Emblemat korporacji na najszerszym z lic zwróconych do `focus` (nad skrzydłami, pod koroną).
func _emblem(block: CityBlock, top: float, focus: Vector3) -> void:
	var center: Vector3 = block.mass.get_center()
	var to_focus := Vector3(focus.x - center.x, 0.0, focus.z - center.z).normalized()
	var best_edge: int = -1
	var best_score: float = -INF
	for edge: int in 4:
		var span: Vector2 = block.wall_range(edge)
		var width: float = span.y - span.x
		if width < EMBLEM_MIN / 0.55:
			continue
		var score: float = CityBlock.outward(edge).dot(to_focus) * 10.0 + width * 0.1
		if score > best_score:
			best_score = score
			best_edge = edge
	if best_edge < 0:
		return
	var span: Vector2 = block.wall_range(best_edge)
	var size: float = minf((span.y - span.x) * 0.55, EMBLEM_MAX)
	var out: Vector3 = CityBlock.outward(best_edge)
	var y: float = top - EMBLEM_BELOW_TOP - size * 0.5
	var spot: Vector3 = CityBlock.edge_point(block.mass, best_edge, (span.x + span.y) * 0.5, y)
	builder.add_quad(spot + out * CityStyle.DECAL * 3.0, Vector3.UP.cross(out), Vector3.UP, Vector2(size, size),
			style.corp_emblem, Rect2(0.0, 0.0, 1.0, 1.0))


## Kable i rury nad ulicą między blokiem `a` a `b` (A3): `edge` = krawędź `a` zwrócona do `b` (po drugiej
## stronie ulicy). 2–4 wiązki po 1–3 kable na różnych wysokościach, czasem prosta rura z obejmami przy licach.
## Kable omijają kładki z `walkways` (słowniki jak `GrayboxCity.walkways`).
func street_crossing(a: CityBlock, b: CityBlock, edge: int, walkways: Array[Dictionary]) -> void:
	for face_a: Dictionary in a.faces(edge):
		for face_b: Dictionary in b.faces(edge ^ 1):
			var box_a: AABB = face_a["box"] as AABB
			var box_b: AABB = face_b["box"] as AABB
			var span_a: Vector2 = _face_span(a, face_a, edge)
			var span_b: Vector2 = _face_span(b, face_b, edge ^ 1)
			var lo: float = maxf(span_a.x, span_b.x) + 1.0
			var hi: float = minf(span_a.y, span_b.y) - 1.0
			var top: float = minf(_face_top(a, face_a), _face_top(b, face_b)) - 1.5
			var gap: float = CityBlock.edge_point(box_a, edge, 0.0, 0.0).distance_to(
					CityBlock.edge_point(box_b, edge ^ 1, 0.0, 0.0))
			if hi - lo < 3.0 or top < CABLE_MIN_Y + 4.0 or gap < 4.0 or gap > MAX_SPAN:
				continue
			_crossing(box_a, box_b, edge, Vector2(lo, hi), top, gap, walkways)


## Rury na fasadzie bryły (A1/A3): na części ścian bez skrzydeł gruba rura z cieńszą obok, od ulicy
## ponad attykę (kolanko na dach), z obejmami. Omija drzwi, balkony i przerwy w attyce.
func facade_pipes(block: CityBlock) -> void:
	var blind: Array[int] = block.wing_edges()
	for edge: int in 4:
		if blind.has(edge):
			continue
		var span: Vector2 = block.wall_range(edge)
		if span.y - span.x < 8.0:
			continue
		var h: int = CityStyle.spot_mix(CityBlock.edge_point(block.mass, edge, span.x, float(edge) * 5.0))
		if h % 2 != 0:
			continue
		var inset: float = 0.9 + float((h >> 5) % 3) * 0.35
		var lateral: float = span.x + inset if (h >> 3) % 2 == 0 else span.y - inset
		if _blocked(block, edge, lateral):
			continue
		var out: Vector3 = CityBlock.outward(edge)
		var along: Vector3 = Vector3.UP.cross(out)
		var foot: Vector3 = CityBlock.edge_point(block.mass, edge, lateral, 0.0)
		var top: float = _roof_at(block, foot - out * 1.0)
		var base: Vector3 = foot + out * PIPE_OFFSET
		var rise: Vector3 = base + Vector3.UP * (top + 1.35)
		_pipe(base, rise, PIPE, style.steel)
		_pipe(rise, rise - out * (PIPE_OFFSET + 1.2), PIPE, style.steel)
		_pipe(rise - out * (PIPE_OFFSET + 1.2), rise - out * (PIPE_OFFSET + 1.2) + Vector3.DOWN * 1.35, PIPE,
				style.steel)
		var side: Vector3 = along * (0.42 if lateral < (span.x + span.y) * 0.5 else -0.42)
		_pipe(base + side - out * 0.1, base + side - out * 0.1 + Vector3.UP * (top - 0.5), PIPE_THIN, style.metal)
		var y: float = 2.5
		while y < top:
			var clamp_at: Vector3 = foot + Vector3.UP * y + out * (PIPE_OFFSET * 0.5) + side * 0.5
			builder.add_box(Transform3D(Basis(along, Vector3.UP, out), clamp_at),
					Vector3(0.95, 0.12, PIPE_OFFSET), style.metal, false, false)
			y += CLAMP_STEP


func _crossing(box_a: AABB, box_b: AABB, edge: int, lateral: Vector2, top: float, gap: float,
		walkways: Array[Dictionary]) -> void:
	var middle: Vector3 = (CityBlock.edge_point(box_a, edge, (lateral.x + lateral.y) * 0.5, 0.0)
			+ CityBlock.edge_point(box_b, edge ^ 1, (lateral.x + lateral.y) * 0.5, 0.0)) * 0.5
	var h: int = CityStyle.spot_mix(middle)
	var bundles: int = 2 + h % 3
	var width: float = lateral.y - lateral.x
	for k: int in bundles:
		var hk: int = CityStyle.spot_mix(middle + Vector3(float(k) * 3.1, 7.0, float(k) * 1.7))
		var along: float = lateral.x + width * (float(k) + 0.5 + (float(hk % 100) / 100.0 - 0.5) * 0.4) / bundles
		var y: float = lerpf(CABLE_MIN_Y, top, float((hk >> 8) % 100) / 100.0)
		var p: Vector3 = CityBlock.edge_point(box_a, edge, along, y)
		var q: Vector3 = CityBlock.edge_point(box_b, edge ^ 1, along + float((hk >> 4) % 5 - 2) * 0.6,
				y + float((hk >> 12) % 5 - 2) * 0.8)
		if _hits_walkway(p, q, walkways):
			continue
		var strands: int = 1 + (hk >> 16) % 3
		for s: int in strands:
			var shift: Vector3 = Vector3.UP.cross(CityBlock.outward(edge)) * (float(s) - (strands - 1) * 0.5) * 0.28
			_cable(p + shift + Vector3.UP * s * 0.1, q + shift * 0.7, gap * (CABLE_SAG + 0.02 * s))
		builder.add_box(Transform3D(Basis.IDENTITY, p), Vector3(0.3, 0.3, 0.3), style.metal, false, false)
		builder.add_box(Transform3D(Basis.IDENTITY, q), Vector3(0.3, 0.3, 0.3), style.metal, false, false)
	# Nad wąskimi zaułkami kwartałów girlandy częściej (A5: przejścia między budami).
	if (h >> 3) % 3 == 0 or (gap < ALLEY_GAP and (h >> 3) % 3 == 1):
		_bulb_strings(box_a, box_b, edge, lateral, middle, walkways)
	if h % 5 != 0:
		return
	# Prosta rura nad ulicą z obejmami przy licach.
	var along_pipe: float = lerpf(lateral.x, lateral.y, 0.2 + float((h >> 7) % 60) / 100.0)
	var pipe_y: float = lerpf(CABLE_MIN_Y + 2.0, top - 1.0, float((h >> 13) % 100) / 100.0)
	var a: Vector3 = CityBlock.edge_point(box_a, edge, along_pipe, pipe_y)
	var b: Vector3 = CityBlock.edge_point(box_b, edge ^ 1, along_pipe, pipe_y)
	if _hits_walkway(a, b, walkways):
		return
	_pipe(a, b, 0.28, style.steel)
	_pipe(a + Vector3.UP * 0.75, b + Vector3.UP * 0.75, 0.14, style.metal)
	var out: Vector3 = CityBlock.outward(edge)
	for end: Vector3 in [a + out * 0.6, b - out * 0.6]:
		builder.add_box(Transform3D(Basis.IDENTITY, end + Vector3.UP * 0.35), Vector3(0.9, 1.4, 0.9) * 0.5,
				style.metal, false, false)


## Girlandy żarówek nisko nad ulicą (A5): 1–2 po skosie, nad budami, ze zwisem ku środkowi ulicy.
func _bulb_strings(box_a: AABB, box_b: AABB, edge: int, lateral: Vector2, middle: Vector3,
		walkways: Array[Dictionary]) -> void:
	var h: int = CityStyle.spot_mix(middle + Vector3(0.0, 13.0, 0.0))
	var count: int = 1 + h % 2
	var width: float = lateral.y - lateral.x
	for k: int in count:
		var hk: int = CityStyle.spot_mix(middle + Vector3(float(k) * 4.3, 17.0, float(k) * 2.9))
		var along: float = lateral.x + width * (0.25 + 0.5 * (float(k) + float(hk % 100) / 100.0) / count)
		var skew: float = float((hk >> 7) % 7 - 3)
		var p: Vector3 = CityBlock.edge_point(box_a, edge, along, BULB_MIN_Y + float((hk >> 10) % 4) * 0.5)
		var q: Vector3 = CityBlock.edge_point(box_b, edge ^ 1, clampf(along + skew, lateral.x, lateral.y),
				BULB_MIN_Y + float((hk >> 13) % 4) * 0.5)
		if _hits_walkway(p, q, walkways):
			continue
		var sag: float = 0.8 + p.distance_to(q) * 0.03
		_cable(p, q, sag)
		var count_bulbs: int = floori(p.distance_to(q) / BULB_STEP)
		for b: int in range(1, count_bulbs):
			var t: float = float(b) / count_bulbs
			var at: Vector3 = p.lerp(q, t) + Vector3.DOWN * (sag * 4.0 * t * (1.0 - t) + 0.09)
			builder.add_box(Transform3D(Basis.IDENTITY, at), Vector3(0.1, 0.13, 0.1), style.bulb, false, false)
		for end: Vector3 in [p, q]:
			builder.add_box(Transform3D(Basis.IDENTITY, end), Vector3(0.18, 0.18, 0.18), style.metal, false, false)


## Lico bryły bez ściętych narożników; skrzydło bez zmian.
func _face_span(block: CityBlock, face: Dictionary, edge: int) -> Vector2:
	if int(face["roof"]) == CityBlock.MASS:
		return block.wall_range(edge)
	return face["span"] as Vector2


## Górna krawędź lica (bryła z wycięciami w koronie: poziom tarasów).
func _face_top(block: CityBlock, face: Dictionary) -> float:
	if int(face["roof"]) == CityBlock.MASS:
		return block.solid_top()
	return (face["box"] as AABB).end.y


## Wysokość dachu bryły w punkcie (taras w wycięciu korony albo pełna korona).
func _roof_at(block: CityBlock, point: Vector3) -> float:
	for notch: AABB in block.notches:
		if point.x > notch.position.x and point.x < notch.end.x and point.z > notch.position.z \
				and point.z < notch.end.z:
			return block.crown_floor
	return block.mass.end.y


## Drzwi (także balkonowe) albo przerwa w attyce przy `lateral` na ścianie `edge`.
func _blocked(block: CityBlock, edge: int, lateral: float) -> bool:
	for storey: InteriorFloor in block.floors:
		for door: Vector3 in storey.doors:
			if int(door.x) == edge and absf(door.y - lateral) < maxf(door.z, InteriorFloor.DOOR_WIDTH) * 0.5 + 1.0:
				return true
	for gap: Vector3 in block.mass_gaps:
		if int(gap.x) == edge and absf(gap.y - lateral) < gap.z * 0.5 + 1.5:
			return true
	return false


## Czy odcinek kabla przechodzi bliżej niż `WALKWAY_CLEARANCE` od pomostu kładki.
func _hits_walkway(p: Vector3, q: Vector3, walkways: Array[Dictionary]) -> bool:
	for walkway: Dictionary in walkways:
		var start: Vector3 = walkway["start"] as Vector3
		var end: Vector3 = walkway["end"] as Vector3
		end.y = start.y
		var deck: Vector3 = (start + end) * 0.5
		var pts: PackedVector3Array = Geometry3D.get_closest_points_between_segments(p, q, start, end)
		var near: Vector3 = pts[0] - pts[1]
		# Nad pomostem trzeba zmieścić barierki, dach korytarza i gracza.
		var reach: float = WALKWAY_CLEARANCE + (4.0 if near.y > 0.0 else 0.0)
		if Vector2(near.x, near.z).length() < WALKWAY_CLEARANCE + 1.5 and absf(near.y) < reach:
			return true
		if deck.distance_to((p + q) * 0.5) < 2.0:
			return true
	return false


## Zwisający kabel (parabola z 8 odcinków), bez kolizji.
func _cable(a: Vector3, b: Vector3, sag: float) -> void:
	var segments: int = 8
	var prev: Vector3 = a
	for k: int in range(1, segments + 1):
		var t: float = float(k) / segments
		var p: Vector3 = a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		builder.add_beam(prev, p, Vector2(CABLE, CABLE), style.cable, false, false)
		prev = p


## Rura (walec) z `a` do `b`, bez kolizji.
func _pipe(a: Vector3, b: Vector3, radius: float, mat: Material) -> void:
	var dir: Vector3 = b - a
	var length: float = dir.length()
	if length < 0.05:
		return
	dir /= length
	var side: Vector3 = (Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).cross(dir).normalized()
	builder.add_cylinder(Transform3D(Basis(side, dir, side.cross(dir)), (a + b) * 0.5), radius, length, mat, false)
