class_name SlumKit
extends RefCounted
## Slumsy pod płytą Górnego Miasta (koncepty J2/J3): pod każdą linią siatki `UpperCityPlan` alejka szerokości
## `UpperCityPlan.LANE` (na skrzyżowaniach filary), między alejkami kwartały zabudowane budami z blachy:
## - komórka z wieżą: rzędy przodem do alejek, za nimi tylna uliczka przy ścianie wieży (graffiti, zacieki);
## - plac: rzędy przodem do alejek (z przejściami do środka) i w środku grzbiety bud plecami do siebie
##   z przejściami co kilka miejsc;
## - dziura: targ pod otworem (stragany przodem do środka, beczki z ogniem, girlandy nad placem).
## Miejsca: buda (`StreetKit.dress_spot`), piętrowy stos bud z balkonami i drabiną, stragan, beczka z ogniem
## albo puste (skrzynki z łupem: `empty_spots`). Nie stawia niczego na odnodze wiaduktu, przy filarach,
## przy szybach wind (z dojściem do wyjścia) ani na obrysach wiaduktów. Nad alejkami girlandy żarówek
## i sznury z praniem, kałuże; nieliczne ciepłe światła (`lights_parent`, tylko Forward+, limit `MAX_LIGHTS`).
## Bez losowań: warianty z `CityStyle.spot_mix`.

enum Kind { EMPTY, SHACK, STACK, STALL, FIRE }

## Głębokość miejsca od tylnej linii (buda z okapem) i szerokość wzdłuż rzędu.
const DEPTH: float = StreetKit.SHACK_DEPTH
const SLOT: float = StreetKit.SLOT
## Najwęższa uliczka między rzędami (m) i przejście co tyle miejsc w rzędzie.
const ALLEY_MIN: float = 2.6
const PASSAGE_EVERY: int = 4
const PASSAGE_AT: int = 2
## Pas wolny wokół odnogi wiaduktu (m od krawędzi jezdni).
const SPUR_MARGIN: float = 4.0
## Rozkład miejsc (wybór `hash % size`): prawie połowa to budy, co piąte stos bud.
const KINDS: Array[Kind] = [Kind.SHACK, Kind.SHACK, Kind.SHACK, Kind.SHACK, Kind.SHACK, Kind.SHACK, Kind.SHACK,
		Kind.SHACK, Kind.SHACK, Kind.STACK, Kind.STACK, Kind.STACK, Kind.STACK, Kind.STALL, Kind.STALL, Kind.STALL,
		Kind.FIRE, Kind.FIRE, Kind.EMPTY, Kind.EMPTY]
const MARKET: Array[Kind] = [Kind.STALL, Kind.STALL, Kind.STALL, Kind.STALL, Kind.STALL, Kind.FIRE, Kind.EMPTY]
## Najwięcej świateł w slumsach (alejki, ogień, targi).
const MAX_LIGHTS: int = 150
## Kondygnacja stosu bud.
const STACK_LEVEL: float = 2.5

var builder: CityMeshBuilder
var style: CityStyle
var plan: UpperCityPlan
## Budy, stragany i beczki (bez świateł: światła rozstawia `SlumKit`).
var street: StreetKit
## Rodzic świateł; null = bez świateł (renderer mobilny).
var lights_parent: Node3D
## Przeszkody: filary, szyby wind z dojściem, wiadukty.
var blockers: Array[AABB] = []
## Wolne miejsca (−Z = przód, w stronę alejki albo uliczki): skrzynki z łupem.
var empty_spots: Array[Transform3D] = []
## Liczba postawionych miejsc z budą, stosem, straganem albo ogniem (testy).
var dressed: int = 0
var _lights: int = 0
var _frame: Transform3D


func _init(target: CityMeshBuilder, city_style: CityStyle, upper: UpperCityPlan, footprints: Array[AABB],
		light_parent: Node3D) -> void:
	builder = target
	style = city_style
	plan = upper
	lights_parent = light_parent
	street = StreetKit.new(target, city_style, null)
	street.ground = RoadKit.CURB
	var r: float = UpperCityPlan.PILLAR * 0.5 + 0.9
	for p: Vector3 in plan.pillars:
		blockers.append(AABB(Vector3(p.x - r, 0.0, p.z - r), Vector3(r * 2.0, 8.0, r * 2.0)))
	for lift: Dictionary in plan.lifts:
		var foot: Vector3 = lift["foot"] as Vector3
		var exit: Vector3 = lift["exit"] as Vector3
		var side: Vector3 = Vector3.UP.cross(exit)
		var half: float = UpperCityPlan.LIFT * 0.5 + 0.8
		var a: Vector3 = foot - exit * half - side * half
		var b: Vector3 = foot + exit * (half + 5.0) + side * half + Vector3.UP * 8.0
		blockers.append(AABB(a.min(b), (b - a).abs()))
	blockers.append_array(footprints)


func build() -> void:
	for cell: Dictionary in plan.cells:
		var block: Rect2 = (cell["rect"] as Rect2).grow(-UpperCityPlan.LANE * 0.5)
		var h: int = CityStyle.spot_mix(Vector3(block.get_center().x, 1.5, block.get_center().y))
		match int(cell["kind"]):
			UpperCityPlan.Kind.TOWER:
				_lane_rows(block, false)
				_tower_walls(block.grow(-DEPTH), (cell["tower"] as Dictionary)["rect"] as Rect2)
			UpperCityPlan.Kind.PLAZA:
				_lane_rows(block, true)
				_spines(block.grow(-DEPTH), h)
			_:
				_lane_rows(block, true)
				_market(block.grow(-DEPTH))
	for segment: Dictionary in plan.segments:
		_lane(segment)


# --- kwartały --------------------------------------------------------------------------------------

## Rzędy przodem do alejek: tylna linia `DEPTH` od brzegu kwartału, przejścia do środka (`passages`).
func _lane_rows(block: Rect2, passages: bool) -> void:
	var inner: Rect2 = block.grow(-DEPTH)
	for edge: int in 4:
		var face: Array[Vector3] = _face(inner, edge)
		_row(face[0], face[1], face[2], KINDS, passages, DEPTH)


## Grzbiety w środku placu: dwa rzędy plecami do siebie wzdłuż dłuższej osi z hasha, uliczki między nimi.
func _spines(interior: Rect2, h: int) -> void:
	var along_x: bool = h % 2 == 0
	var across: float = interior.size.y if along_x else interior.size.x
	var count: int = 0
	if across >= 4.0 * DEPTH + 3.0 * ALLEY_MIN:
		count = 2
	elif across >= 2.0 * DEPTH + 2.0 * ALLEY_MIN:
		count = 1
	if count == 0:
		return
	var alley: float = (across - count * 2.0 * DEPTH) / (count + 1)
	var dir: Vector3 = Vector3.RIGHT if along_x else Vector3.BACK
	var normal: Vector3 = Vector3.BACK if along_x else Vector3.RIGHT
	var start := Vector3(interior.position.x, RoadKit.CURB, interior.position.y)
	var length: float = interior.size.x if along_x else interior.size.y
	for s: int in count:
		var line: Vector3 = start + normal * (alley * (s + 1) + DEPTH * (2 * s + 1))
		var a: Vector3 = line + dir * ALLEY_MIN
		var b: Vector3 = line + dir * (length - ALLEY_MIN)
		_row(a, b, normal, KINDS, true, DEPTH)
		_row(a, b, -normal, KINDS, true, DEPTH)


## Targ pod dziurą: stragany przodem do środka (plecami do rzędów przy alejkach), beczki z ogniem
## i skrzynie na środku, girlandy nad placem, światło.
func _market(interior: Rect2) -> void:
	var depth: float = StreetKit.STALL_DEPTH
	for edge: int in 4:
		var face: Array[Vector3] = _face(interior, edge)
		var dir: Vector3 = (face[1] - face[0]).normalized()
		_row(face[0] + dir * depth, face[1] - dir * depth, -face[2], MARKET, false, depth)
	var center := Vector3(interior.get_center().x, RoadKit.CURB, interior.get_center().y)
	var h: int = CityStyle.spot_mix(center + Vector3.UP * 0.7)
	for k: int in 2:
		var offset := Vector3(float(k * 2 - 1) * 4.5, 0.0, float((h >> k) % 3 - 1) * 2.0)
		var at: Vector3 = center + offset
		if not _blocked_box(AABB(at - Vector3(1.5, 0.0, 1.5), Vector3(3.0, 3.0, 3.0))):
			street.dress_spot(at - Vector3.BACK * 1.6, Vector3.BACK, StreetKit.Spot.FIRE, h >> (k + 2))
			_light(at + Vector3.UP * 1.4, StreetKit.FIRE_COLOR, 2.2, 10.0)
	# Girlandy w poprzek targu, od straganów po jednej stronie do drugiej.
	var reach: float = interior.size.y * 0.5 - depth
	for k: int in 3:
		var x: float = center.x + float(k - 1) * interior.size.x * 0.25
		street.festoon(Vector3(x, 2.9, center.z - reach), Vector3(x, 2.9, center.z + reach), 1.2, 0.8)
	_light(center + Vector3.UP * 3.5, StreetKit.LIGHT_COLOR, 2.4, 16.0)


## Tylna uliczka przy ścianie wieży: graffiti, plakaty i zacieki na cokole, wolne miejsca na skrzynki.
func _tower_walls(rows_back: Rect2, tower: Rect2) -> void:
	for edge: int in 4:
		var face: Array[Vector3] = _face(tower, edge)
		var n: Vector3 = face[2]
		var length: float = face[0].distance_to(face[1])
		var dir: Vector3 = (face[1] - face[0]) / length
		# Odległość od ściany do pleców rzędu przy alejce.
		var gap: float
		match edge:
			0:
				gap = tower.position.x - rows_back.position.x
			1:
				gap = rows_back.end.x - tower.end.x
			2:
				gap = tower.position.y - rows_back.position.y
			_:
				gap = rows_back.end.y - tower.end.y
		var right: Vector3 = Vector3.UP.cross(n)
		for k: int in 2:
			var at: Vector3 = face[0] + dir * length * (0.3 + 0.4 * k) + Vector3.UP * RoadKit.CURB
			var h: int = CityStyle.spot_mix(at + Vector3.UP * 2.0)
			var wall: Vector3 = at + n * CityStyle.DECAL
			match h % 4:
				0:
					builder.add_quad(wall + Vector3.UP * 2.0, right, Vector3.UP, Vector2(2.6, 2.6), style.graffiti,
							CityStyle.atlas_cell((h >> 3) % 8, CityStyle.GRAFFITI_CELLS, 0.004))
				1:
					builder.add_quad(wall + Vector3.UP * 1.7, right, Vector3.UP, Vector2(0.75, 1.0),
							style.posters[(h >> 3) % style.posters.size()], Rect2(0, 0, 1, 1))
				_:
					builder.add_quad(wall + Vector3.UP * 1.4, right, Vector3.UP, Vector2(2.4, 2.4), style.grime,
							CityStyle.atlas_cell(CityStyle.GRIME_DRIPS, CityStyle.GRIME_CELLS))
			if gap >= 2.2 and k == 0 and not _blocked_box(AABB(at - Vector3(1.0, 0.0, 1.0), Vector3(2.0, 2.0, 2.0))):
				empty_spots.append(Transform3D(_facing(-n), at + n * 0.9 + dir * 1.4))


## Rząd miejsc od `a` do `b` (tylna linia) przodem do `out`, wybór z `kinds` (hash pozycji), przejście
## co `PASSAGE_EVERY` miejsc, gdy `passages`; miejsce zajęte przez przeszkodę zostaje puste.
func _row(a: Vector3, b: Vector3, out: Vector3, kinds: Array[Kind], passages: bool, depth: float) -> void:
	var length: float = a.distance_to(b)
	var slots: int = floori((length - 0.4) / SLOT)
	if slots <= 0:
		return
	var dir: Vector3 = (b - a) / length
	var first: float = (length - slots * SLOT) * 0.5 + SLOT * 0.5
	var previous: Kind = Kind.EMPTY
	for k: int in slots:
		var origin: Vector3 = a + dir * (first + k * SLOT)
		origin.y = RoadKit.CURB
		if passages and k % PASSAGE_EVERY == PASSAGE_AT:
			previous = Kind.EMPTY
			continue
		if _blocked(origin, out, dir, depth):
			previous = Kind.EMPTY
			continue
		var h: int = CityStyle.spot_mix(Vector3(origin.x, 0.5, origin.z))
		var kind: Kind = kinds[h % kinds.size()]
		# Bez dwóch beczek albo stosów obok siebie (stragany na targu mogą stać rzędem).
		if kind == previous and (kind == Kind.FIRE or kind == Kind.STACK):
			kind = Kind.SHACK
		if depth < DEPTH and (kind == Kind.SHACK or kind == Kind.STACK):
			kind = Kind.STALL
		previous = kind
		_dress(origin, out, kind, h)


func _dress(origin: Vector3, out: Vector3, kind: Kind, h: int) -> void:
	match kind:
		Kind.SHACK:
			street.dress_spot(origin, out, StreetKit.Spot.SHACK, h)
		Kind.STALL:
			street.dress_spot(origin, out, StreetKit.Spot.STALL, h)
		Kind.FIRE:
			street.dress_spot(origin, out, StreetKit.Spot.FIRE, h)
			if h % 3 == 0:
				var side: Vector3 = Vector3.UP.cross(out).normalized()
				_light(origin + side * float((h >> 4) % 3 - 1) * 0.8 + out * 1.6 + Vector3.UP * 1.4, StreetKit.FIRE_COLOR,
						2.0, 9.0)
		Kind.STACK:
			_stack(origin, out, h)
		_:
			street.dress_spot(origin, out, StreetKit.Spot.EMPTY, h)
			empty_spots.append(Transform3D(_facing(-out), origin + out * 1.1))
			return
	dressed += 1


## Stos bud: 2–3 kondygnacje z blachy (coraz węższe, przesunięte), stropy wystające jak balkony
## z barierką, okna (zwykle świecą), drabina z boku, beczka na wodę albo antena na dachu.
func _stack(origin: Vector3, out: Vector3, h: int) -> void:
	_frame = Transform3D(Basis(Vector3.UP.cross(out).normalized(), Vector3.UP, out), origin)
	var levels: int = 2 + (h >> 3) % 2
	var w: float = 3.8
	var d: float = 3.0
	var y: float = 0.0
	var shift: float = 0.0
	for level: int in levels:
		var height: float = STACK_LEVEL - level * 0.15
		var metal: Material = style.shacks[(h >> (5 + level * 2)) % style.shacks.size()]
		_box(Vector3(shift, y + height * 0.5, d * 0.5), Vector3(w, height, d), metal, true)
		var lit: bool = (h >> (9 + level)) % 3 != 0
		if level == 0:
			_box(Vector3(shift - w * 0.24, 1.0, d + 0.03), Vector3(0.85, 1.9, 0.06), style.dark)
		_box(Vector3(shift + w * 0.22, y + 1.45, d + 0.03), Vector3(0.8, 0.55, 0.06),
				style.window_warm if lit else style.dark)
		y += height
		# Strop wystający do przodu = balkon następnej kondygnacji (kolizja), barierka na przodzie.
		_box(Vector3(shift, y + 0.07, d * 0.5 + 0.35), Vector3(w + 0.3, 0.14, d + 0.7), style.steel, true)
		y += 0.14
		if level < levels - 1:
			var front: float = d + 0.62
			_beam(Vector3(shift - w * 0.5, y + 0.9, front), Vector3(shift + w * 0.5, y + 0.9, front), Vector2(0.05, 0.05),
					style.metal)
			for x: float in [shift - w * 0.5, shift, shift + w * 0.5]:
				_beam(Vector3(x, y, front), Vector3(x, y + 0.9, front), Vector2(0.04, 0.04), style.metal)
		w -= 0.4
		d -= 0.3
		shift = 0.25 if (h >> (13 + level)) % 2 == 0 else -0.25
	# Drabina z boku do najwyższego stropu.
	var x: float = 2.15
	for rail: float in [0.4, 0.95]:
		_beam(Vector3(x, 0.0, rail), Vector3(x, y + 0.9, rail), Vector2(0.06, 0.06), style.metal)
	var rung: float = 0.4
	while rung < y + 0.6:
		_beam(Vector3(x, rung, 0.4), Vector3(x, rung, 0.95), Vector2(0.04, 0.04), style.metal)
		rung += 0.4
	if (h >> 16) % 2 == 0:
		var tank: Vector3 = _frame * Vector3(shift, y + 0.75, d * 0.45)
		builder.add_cylinder(Transform3D(Basis.IDENTITY, tank), 0.6, 1.5, style.steel, true)
	else:
		_beam(Vector3(shift - 0.6, y, d * 0.4), Vector3(shift - 0.6, y + 3.2, d * 0.4), Vector2(0.05, 0.05), style.metal)
		_beam(Vector3(shift - 1.2, y + 2.6, d * 0.4), Vector3(shift, y + 2.6, d * 0.4), Vector2(0.04, 0.04), style.metal)
	if (h >> 17) % 3 == 0:
		_light(_frame * Vector3(0.0, 2.3, d + 1.2), StreetKit.LIGHT_COLOR, 1.4, 8.0)


# --- alejki ----------------------------------------------------------------------------------------

## Alejka pod linią siatki: girlandy żarówek i sznury z praniem w poprzek (gdy z obu stron są kwartały),
## kałuże, co druga alejka z ciepłym światłem.
func _lane(segment: Dictionary) -> void:
	var a2: Vector2 = segment["a"] as Vector2
	var b2: Vector2 = segment["b"] as Vector2
	var n2: Vector2 = segment["normal"] as Vector2
	var a := Vector3(a2.x, RoadKit.CURB, a2.y)
	var b := Vector3(b2.x, RoadKit.CURB, b2.y)
	var normal := Vector3(n2.x, 0.0, n2.y)
	var dir: Vector3 = (b - a).normalized()
	var mid: Vector3 = (a + b) * 0.5
	if plan.world.near_spur(mid, WorldPlan.SPUR_WIDTH * 0.5 + SPUR_MARGIN):
		return
	var h: int = CityStyle.spot_mix(mid + Vector3.UP * 2.0)
	var both: bool = (segment["before"] as int) >= 0 and (segment["after"] as int) >= 0
	var reach: float = UpperCityPlan.LANE * 0.5 + 0.8
	var length: float = a.distance_to(b)
	if both:
		for k: int in 2:
			if (h >> k) % 3 == 0:
				continue
			var at: Vector3 = a + dir * length * (0.28 + 0.44 * k)
			street.festoon(at - normal * reach + Vector3.UP * 3.3, at + normal * reach + Vector3.UP * 3.1, 0.6, 0.7)
		if (h >> 4) % 2 == 0:
			var at: Vector3 = a + dir * length * (0.45 + float((h >> 5) % 3) * 0.05)
			_laundry(at - normal * reach + Vector3.UP * 3.8, at + normal * reach + Vector3.UP * 3.6, h >> 8)
	for k: int in 2:
		var at: Vector3 = a + dir * length * (0.2 + 0.6 * k + float((h >> (10 + k)) % 3) * 0.04)
		at += normal * float((h >> (12 + k)) % 3 - 1) * 1.6
		if not _blocked_box(AABB(at - Vector3(1.5, 0.0, 1.5), Vector3(3.0, 1.0, 3.0))):
			_ground_decal(at, dir, 2.6, CityStyle.GRIME_BLOB if k == 0 else CityStyle.GRIME_SPLATTER)
	if both and h % 2 == 0:
		_light(mid + normal * float((h >> 14) % 3 - 1) * 2.0 + Vector3.UP * 3.8, StreetKit.LIGHT_COLOR, 1.8, 14.0)


## Sznur z praniem od `a` do `b`: przewód i kilka kawałków materiału (plandeki straganów, widoczne z obu stron).
func _laundry(a: Vector3, b: Vector3, h: int) -> void:
	var count: int = 6
	var dir: Vector3 = (b - a).normalized()
	var prev: Vector3 = a
	for k: int in range(1, count + 1):
		var t: float = float(k) / count
		var p: Vector3 = a.lerp(b, t) + Vector3.DOWN * 0.5 * 4.0 * t * (1.0 - t)
		builder.add_beam(prev, p, Vector2(0.02, 0.02), style.cable, false, false)
		prev = p
	for k: int in 5:
		if (h >> k) % 4 == 0:
			continue
		var t: float = (float(k) + 0.8) / 6.0
		var size := Vector2(0.5 + float((h >> (k + 5)) % 3) * 0.2, 0.6 + float((h >> (k + 8)) % 3) * 0.2)
		var top: Vector3 = a.lerp(b, t) + Vector3.DOWN * 0.5 * 4.0 * t * (1.0 - t)
		builder.add_quad(top + Vector3.DOWN * size.y * 0.5, dir, Vector3.UP, size,
				style.awnings[(h >> (k * 2)) % style.awnings.size()], Rect2(float(k) * 0.17, 0.2, 0.25, 0.3))


# --- pomocnicze ------------------------------------------------------------------------------------

## Czy miejsce (tył `origin`, przód `out`, wzdłuż `side`, głębokość `depth`) zachodzi na przeszkodę,
## odnogę wiaduktu albo brzeg mapy.
func _blocked(origin: Vector3, out: Vector3, side: Vector3, depth: float) -> bool:
	var p0: Vector3 = origin - side * (SLOT * 0.5 - 0.2)
	var p1: Vector3 = origin + side * (SLOT * 0.5 - 0.2) + out * depth + Vector3.UP * 3.0
	return _blocked_box(AABB(p0.min(p1), (p1 - p0).abs()))


func _blocked_box(box: AABB) -> bool:
	for blocker: AABB in blockers:
		if blocker.intersects(box):
			return true
	var center: Vector3 = box.get_center()
	var reach: float = maxf(box.size.x, box.size.z) * 0.5
	if plan.world.near_spur(center, WorldPlan.SPUR_WIDTH * 0.5 + SPUR_MARGIN + reach):
		return true
	return absf(center.x) > WorldPlan.HALF - 5.0 or absf(center.z) > WorldPlan.HALF - 5.0


## Plama z atlasu `grime` na ziemi.
func _ground_decal(center: Vector3, dir: Vector3, size: float, cell: int) -> void:
	builder.add_quad(center + Vector3.UP * CityStyle.DECAL, Vector3.UP.cross(dir), -dir, Vector2(size, size), style.grime,
			CityStyle.atlas_cell(cell, CityStyle.GRIME_CELLS))


func _light(pos: Vector3, color: Color, energy: float, light_range: float) -> void:
	if lights_parent == null or _lights >= MAX_LIGHTS:
		return
	_lights += 1
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = StreetKit.LIGHT_FADE
	light.distance_fade_length = 15.0
	light.position = pos
	lights_parent.add_child(light)


func _box(local: Vector3, size: Vector3, mat: Material, collide: bool = false) -> void:
	builder.add_box(Transform3D(_frame.basis, _frame * local), size, mat, collide, true)


func _beam(a: Vector3, b: Vector3, thickness: Vector2, mat: Material) -> void:
	builder.add_beam(_frame * a, _frame * b, thickness, mat, false, false)


## Lico prostokąta (0 = W, 1 = E, 2 = N, 3 = S): początek, koniec (y = podłoże) i normalna na zewnątrz.
static func _face(r: Rect2, edge: int) -> Array[Vector3]:
	var y: float = RoadKit.CURB
	match edge:
		0:
			return [Vector3(r.position.x, y, r.position.y), Vector3(r.position.x, y, r.end.y), Vector3.LEFT]
		1:
			return [Vector3(r.end.x, y, r.position.y), Vector3(r.end.x, y, r.end.y), Vector3.RIGHT]
		2:
			return [Vector3(r.position.x, y, r.position.y), Vector3(r.end.x, y, r.position.y), Vector3.FORWARD]
	return [Vector3(r.position.x, y, r.end.y), Vector3(r.end.x, y, r.end.y), Vector3.BACK]


## Baza z osią z wzdłuż `dir` (poziomo): skrzynka z −Z = przodem do `−dir`.
static func _facing(dir: Vector3) -> Basis:
	var fwd := Vector3(dir.x, 0.0, dir.z).normalized()
	return Basis(Vector3.UP.cross(fwd).normalized(), Vector3.UP, fwd)
