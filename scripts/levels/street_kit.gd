class_name StreetKit
extends RefCounted
## Poziom ulicy jako dno miasta (koncept A5): budy z blachy przy ścianach (czasem piętrowe, z drabinką),
## stragany z plandekami, beczki z ogniem, skrzynie, plamy na płytach, graffiti na cokołach i ciepłe światła.
## Wariant miejsca wybiera hash pozycji (`CityStyle.spot_mix`), bez losowań generatora — układ miasta
## i sieć patrolowa zostają. Budy mają kolizję (da się na nie spaść i po nich chodzić), reszta to wygląd.
## Wystrój stoi na płycie kwartału (`ground`), nie wchodzi na jezdnię ani pod latarnie (`soft_blockers`)
## i zostawia przejście `PASSAGE` do innych budynków i do wystroju po drugiej stronie zaułka (`_placed`):
## za mało miejsca = mniejszy wariant (buda → stragan → beczka → puste).
## Światła (`OmniLight3D`) tylko w Forward+; na telefonie świecą same materiały.

enum Spot { EMPTY, SHACK, STALL, FIRE }

## Szerokość miejsca wzdłuż ściany i odstęp od narożnika (m).
const SLOT: float = 4.6
const CORNER_MARGIN: float = 1.2
## Głębokość (m od ściany) zajęta przez budę (z okapem i skrzynkami), stragan i beczkę z ogniem.
const SHACK_DEPTH: float = 3.9
const STALL_DEPTH: float = 2.9
const FIRE_DEPTH: float = 2.2
## Wolne przejście do innego budynku albo wystroju naprzeciwko (zaułki, podwórka) i odstęp od jezdni i latarni.
const PASSAGE: float = 2.2
const SOFT_MARGIN: float = 0.25
## Ściana bliżej innego budynku niż tyle metrów: bez wystroju (nawet graffiti).
const MIN_CLEARANCE: float = 1.0
const LIGHT_COLOR := Color(1.0, 0.62, 0.32)
const FIRE_COLOR := Color(1.0, 0.48, 0.18)
## Światła zanikają dalej niż tyle metrów od kamery; najwyżej tyle świateł (poza ogniem) na jedno lico.
const LIGHT_FADE: float = 55.0
const LIGHTS_PER_FACE: int = 2
## Rozkład miejsc (wybór `hash % size`): połowa to budy.
const SPOTS: Array[Spot] = [Spot.EMPTY, Spot.EMPTY, Spot.SHACK, Spot.SHACK, Spot.SHACK, Spot.SHACK, Spot.SHACK,
		Spot.STALL, Spot.STALL, Spot.FIRE]
## Girlanda pod daszkiem budy: odstęp żarówek (m).
const FESTOON_STEP: float = 0.45

var builder: CityMeshBuilder
var style: CityStyle
## Rodzic świateł; null = bez świateł (renderer mobilny).
var lights_parent: Node3D
## Wysokość płyty kwartału, na której stoi wystrój.
var ground: float = 0.0
## Jezdnie i latarnie: wystrój dochodzi do nich (bez przejścia), ale w nie nie wchodzi.
var soft_blockers: Array[AABB] = []

## Wolne miejsca przy ścianach (bez budy, straganu i beczki), przodem (−Z) do ulicy: skrzynki z łupem.
var empty_spots: Array[Transform3D] = []
var _frame: Transform3D
var _face_lights: int = 0
## Postawione budy, stragany i beczki (twarde przeszkody dla miejsc naprzeciwko).
var _placed: Array[AABB] = []


func _init(target: CityMeshBuilder, city_style: CityStyle, light_parent: Node3D) -> void:
	builder = target
	style = city_style
	lights_parent = light_parent


## Wystrój ulicy wzdłuż ścian bryły (bez ściętych narożników) i przybudówek stojących na ziemi, tam
## gdzie przed ścianą jest wolna ulica. `blockers` = obrysy innych bloków, `graffiti` = wolno malować po ścianach.
func dress_block(block: CityBlock, blockers: Array[AABB], graffiti: bool) -> void:
	var boxes: Array[AABB] = [block.mass]
	for wing: BuildingWing in block.wings:
		if wing.parent < 0 and wing.box.position.y < 0.5:
			boxes.append(wing.box)
	for index: int in boxes.size():
		var others: Array[AABB] = blockers.duplicate()
		for k: int in boxes.size():
			if k != index:
				others.append(boxes[k])
		for edge: int in 4:
			var span: Vector2 = block.wall_range(edge) if index == 0 else CityBlock.edge_range(boxes[index], edge)
			_dress_face(boxes[index], edge, span, others, graffiti)


## Jedno miejsce wystroju poza ścianą budynku (bazar pod wiaduktem, `ViaductKit`): tył w `origin`, przód
## w stronę `out`, wariant `spot`, hash `h`. Światło przy co drugim miejscu (ogień zawsze).
func dress_spot(origin: Vector3, out: Vector3, spot: Spot, h: int) -> void:
	_frame = Transform3D(Basis(Vector3.UP.cross(out).normalized(), Vector3.UP, out), origin)
	_face_lights = 0 if (h >> 18) % 2 == 0 else LIGHTS_PER_FACE
	_occupy(spot)
	match spot:
		Spot.SHACK:
			_shack(h)
		Spot.STALL:
			_stall(h)
		Spot.FIRE:
			_fire_barrel(Vector3(float((h >> 4) % 3 - 1) * 0.8, 0.0, 1.6), h)
		_:
			_ground_decal(Vector3(0.0, 0.0, 1.4), 2.4, CityStyle.GRIME_BLOB)


## Girlanda żarówek w świecie od `a` do `b` ze zwisem `sag`, żarówki co `step` m.
func festoon(a: Vector3, b: Vector3, sag: float, step: float = FESTOON_STEP) -> void:
	_frame = Transform3D.IDENTITY
	_festoon(a, b, sag, step)


## Ciepłe światło w świecie (zawsze, jeśli są światła).
func light(pos: Vector3, color: Color, energy: float, light_range: float) -> void:
	_frame = Transform3D.IDENTITY
	_light(pos, color, energy, light_range, true)


func _dress_face(face_box: AABB, edge: int, span: Vector2, blockers: Array[AABB], graffiti: bool) -> void:
	var out: Vector3 = CityBlock.outward(edge)
	var side: Vector3 = Vector3.UP.cross(out)
	var length: float = span.y - span.x - 2.0 * CORNER_MARGIN
	if length < SLOT:
		return
	var slots: int = floori(length / SLOT)
	var first: float = span.x + CORNER_MARGIN + (length - slots * SLOT) * 0.5 + SLOT * 0.5
	_face_lights = 0
	var previous: Spot = Spot.EMPTY
	for k: int in slots:
		var wall: Vector3 = CityBlock.edge_point(face_box, edge, first + k * SLOT, ground)
		var hard: float = minf(_clearance(wall, out, side, blockers, SHACK_DEPTH + PASSAGE),
				_clearance(wall, out, side, _placed, SHACK_DEPTH + PASSAGE))
		if hard < MIN_CLEARANCE:
			previous = Spot.EMPTY
			continue
		var room: float = minf(hard - PASSAGE,
				_clearance(wall, out, side, soft_blockers, SHACK_DEPTH + SOFT_MARGIN) - SOFT_MARGIN)
		_frame = Transform3D(Basis(side, Vector3.UP, out), wall)
		# Hash z wysokości 0,5 m nad ziemią (jak przed płytami kwartałów: te same warianty miejsc).
		var h: int = CityStyle.spot_mix(Vector3(wall.x, 0.5, wall.z))
		var spot: Spot = SPOTS[h % SPOTS.size()]
		# Bez dwóch takich samych straganów albo beczek obok siebie (rząd identycznych wygląda sztucznie).
		if spot == previous and spot == Spot.STALL:
			spot = Spot.SHACK
		elif spot == previous and spot == Spot.FIRE:
			spot = Spot.EMPTY
		spot = _fit(spot, room)
		if spot == previous and spot != Spot.SHACK:
			spot = Spot.EMPTY
		previous = spot
		_occupy(spot)
		match spot:
			Spot.EMPTY:
				if hard >= 1.6:
					var along: float = float((h >> 6) % 3 - 1) * 1.1
					empty_spots.append(Transform3D(Basis(-side, Vector3.UP, -out), _frame * Vector3(along, 0.0, 0.55)))
				if graffiti and (h >> 20) % 2 == 0:
					_graffiti(h >> 2, 2.2)
				else:
					_stains(h)
			Spot.SHACK:
				var top: float = _shack(h)
				if graffiti and top < 3.5 and (h >> 20) % 3 == 0:
					_graffiti(h >> 3, top + 0.5)
			Spot.STALL:
				_stall(h)
			Spot.FIRE:
				_fire_barrel(Vector3(float((h >> 4) % 3 - 1) * 0.8, 0.0, 1.6), h)


# --- elementy --------------------------------------------------------------------------------------

## Buda z blachy: drzwi, okno (zwykle świeci), dach ze spadem na ulicę, rura, skrzynie, czasem piętro.
## Zwraca wysokość dachu.
func _shack(h: int) -> float:
	var w: float = 3.0 + float(h % 3) * 0.4
	var d: float = 2.4 + float((h >> 2) % 3) * 0.3
	var height: float = 2.6 + float((h >> 4) % 3) * 0.25
	var metal: Material = style.shacks[(h >> 6) % style.shacks.size()]
	_box(Vector3(0.0, height * 0.5, d * 0.5), Vector3(w, height, d), metal, true)
	_tilted(Vector3(0.0, height + 0.12, d * 0.5 + 0.35), Vector3(w + 0.4, 0.05, d + 0.9), 0.14, style.steel)
	var door_x: float = -w * 0.25 if (h >> 8) % 2 == 0 else w * 0.25
	_box(Vector3(door_x, 1.0, d + 0.03), Vector3(0.9, 2.0, 0.06), style.dark)
	var lit: bool = (h >> 9) % 3 != 0
	var win_x: float = -door_x * 0.9
	_box(Vector3(win_x, 1.55, d + 0.03), Vector3(0.85, 0.6, 0.06), style.window_warm if lit else style.dark)
	_box(Vector3(win_x, 1.88, d + 0.08), Vector3(1.05, 0.07, 0.16), style.metal)
	_ground_decal(Vector3(door_x, 0.0, d + 0.8), 1.6, CityStyle.GRIME_BLOB)
	if (h >> 11) % 2 == 0:
		_pipe(Vector3(w * 0.35, height, d * 0.35), Vector3(w * 0.35, height + 1.3, d * 0.35), 0.11, style.steel)
	if (h >> 12) % 3 == 0:
		_crate(Vector3(door_x + (1.3 if door_x < 0.0 else -1.3), 0.3, d + 0.55), Vector3(0.8, 0.6, 0.6),
				CityStyle.CRATE_WOOD, 0.2)
	var top: float = height
	if (h >> 13) % 3 == 0 and height < 3.0:
		top = _upper_shack(w, d, height, h)
	if lit and (h >> 15) % 2 == 0:
		var y: float = height - 0.25
		_festoon(Vector3(-w * 0.5 - 0.1, y, d + 0.62), Vector3(w * 0.5 + 0.1, y, d + 0.62), 0.12)
	if lit and (h >> 14) % 2 == 0:
		_lamp(Vector3(door_x, 2.35, d + 0.25))
		_light(Vector3(door_x, 2.2, d + 1.3), LIGHT_COLOR, 1.5, 8.5)
	return top


## Druga buda na dachu pierwszej i drabinka z boku. Zwraca wysokość dachu.
func _upper_shack(w: float, d: float, height: float, h: int) -> float:
	var w2: float = w - 0.8
	var d2: float = d - 0.5
	var h2: float = 2.3
	var metal: Material = style.shacks[(h >> 7) % style.shacks.size()]
	var base: float = height + 0.18
	_box(Vector3(-0.2, base + h2 * 0.5, d2 * 0.5), Vector3(w2, h2, d2), metal, true)
	_tilted(Vector3(-0.2, base + h2 + 0.12, d2 * 0.5 + 0.3), Vector3(w2 + 0.3, 0.05, d2 + 0.7), 0.16, style.steel)
	_box(Vector3(-0.2 + w2 * 0.2, base + 1.4, d2 + 0.03), Vector3(0.8, 0.55, 0.06), style.window_warm)
	var x: float = w * 0.5 + 0.25
	for rail: float in [d - 0.3, d - 0.85]:
		_beam(Vector3(x, 0.0, rail), Vector3(x, base + 0.6, rail), Vector2(0.06, 0.06), style.metal)
	var rung: float = 0.4
	while rung < base + 0.4:
		_beam(Vector3(x, rung, d - 0.3), Vector3(x, rung, d - 0.85), Vector2(0.04, 0.04), style.metal)
		rung += 0.4
	return base + h2


## Stragan: słupki, plandeka ze spadem na ulicę, stół ze skrzynkami, żarówka.
func _stall(h: int) -> void:
	var w: float = 3.2
	var d: float = 2.6
	var tarp: Material = style.awnings[(h >> 4) % style.awnings.size()]
	for x: float in [-w * 0.5, w * 0.5]:
		_beam(Vector3(x, 0.0, d), Vector3(x, 2.3, d), Vector2(0.08, 0.08), style.metal)
	var back := Vector3(0.0, 2.75, 0.0)
	var front := Vector3(0.0, 2.25, d + 0.25)
	var up: Vector3 = _frame.basis * (back - front).normalized()
	builder.add_quad(_frame * ((back + front) * 0.5), _frame.basis.x, up, Vector2(w + 0.3, back.distance_to(front)),
			tarp, Rect2(0.0, 0.0, 1.2, 0.9))
	_box(Vector3(0.0, 0.95, d - 0.55), Vector3(w - 0.5, 0.06, 0.85), style.plywood)
	for x: float in [-w * 0.5 + 0.4, w * 0.5 - 0.4]:
		_box(Vector3(x, 0.46, d - 0.55), Vector3(0.06, 0.92, 0.7), style.metal)
	var cells: Array[int] = [CityStyle.CRATE_WOOD, CityStyle.CRATE_MILITARY, CityStyle.CRATE_WHITE]
	for k: int in 2 + (h >> 6) % 2:
		var x: float = -w * 0.3 + k * 0.75
		_crate(Vector3(x, 1.2, d - 0.55), Vector3(0.6, 0.45, 0.5), cells[(h >> (8 + k)) % 3], 0.1 * k, false)
	_crate(Vector3(w * 0.35, 0.3, 0.5), Vector3(0.9, 0.6, 0.7), CityStyle.CRATE_MILITARY, 0.0)
	_ground_decal(Vector3(-0.4, 0.0, d + 0.5), 2.2, CityStyle.GRIME_SPLATTER)
	_lamp(Vector3(0.0, 2.25, d * 0.5))
	if (h >> 14) % 2 == 0:
		_festoon(Vector3(-w * 0.5, 2.22, d + 0.2), Vector3(w * 0.5, 2.22, d + 0.2), 0.1)
	if (h >> 12) % 2 == 0:
		_light(Vector3(0.0, 1.9, d * 0.6), LIGHT_COLOR, 1.4, 8.0)


## Beczka z ogniem, skrzynia obok i sadza na asfalcie.
func _fire_barrel(local: Vector3, h: int) -> void:
	var at: Vector3 = _frame * local
	builder.add_cylinder(Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.43), 0.3, 0.86, style.steel, true)
	builder.add_cylinder(Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.87), 0.26, 0.05, style.fire, false)
	for k: int in 3:
		var angle: float = float(k) * TAU / 3.0 + float(h % 7)
		var lick := Vector3(cos(angle) * 0.1, 0.0, sin(angle) * 0.1)
		builder.add_box(Transform3D(Basis(Vector3.UP, angle), at + lick + Vector3.UP * (1.0 + 0.06 * k)),
				Vector3(0.1, 0.26 + 0.08 * k, 0.1), style.fire, false, false)
	_crate(local + Vector3(1.0, 0.3, -0.6), Vector3(0.7, 0.6, 0.7), CityStyle.CRATE_WOOD, 0.3)
	_ground_decal(local, 2.0, CityStyle.GRIME_SOOT)
	_light(local + Vector3(0.0, 1.4, 0.0), FIRE_COLOR, 2.2, 9.0, true)


## Plamy i zacieki przy ścianie (puste miejsce).
func _stains(h: int) -> void:
	var cells: Array[int] = [CityStyle.GRIME_BLOB, CityStyle.GRIME_SPLATTER, CityStyle.GRIME_SOOT]
	_ground_decal(Vector3(float((h >> 4) % 3 - 1), 0.0, 1.4), 2.4, cells[(h >> 6) % cells.size()])
	if (h >> 8) % 2 == 0:
		builder.add_quad(_frame * Vector3(0.0, 1.2, CityStyle.DECAL), _frame.basis.x, Vector3.UP, Vector2(2.4, 2.4),
				style.grime, CityStyle.atlas_cell(CityStyle.GRIME_DRIPS, CityStyle.GRIME_CELLS))


## Duże graffiti ruchu oporu na cokole, dolną krawędzią na wysokości `bottom`.
func _graffiti(h: int, bottom: float) -> void:
	var cells: Array[int] = [CityStyle.GRAFFITI_FIST, CityStyle.GRAFFITI_ARROWS, CityStyle.GRAFFITI_HOOD,
			CityStyle.GRAFFITI_TAG, CityStyle.GRAFFITI_TARGET, CityStyle.GRAFFITI_ANTI_CORP]
	var size: float = 2.4 + float(h % 3) * 0.4
	var center := Vector3(float((h >> 3) % 3 - 1) * 0.6, bottom + size * 0.5, CityStyle.DECAL)
	builder.add_quad(_frame * center, _frame.basis.x, Vector3.UP, Vector2(size, size), style.graffiti,
			CityStyle.atlas_cell(cells[(h >> 5) % cells.size()], CityStyle.GRAFFITI_CELLS))


## Girlanda żarówek (lokalnie od `a` do `b`) ze zwisem `sag` (m).
func _festoon(a: Vector3, b: Vector3, sag: float, step: float = FESTOON_STEP) -> void:
	var count: int = maxi(2, floori(a.distance_to(b) / step))
	var prev: Vector3 = _frame * a
	for k: int in range(1, count + 1):
		var t: float = float(k) / count
		var p: Vector3 = _frame * (a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t))
		builder.add_beam(prev, p, Vector2(0.025, 0.025), style.cable, false, false)
		if k < count:
			builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3.DOWN * 0.07), Vector3(0.07, 0.09, 0.07),
					style.bulb, false, false)
		prev = p


## Lampka: klosz i żarówka.
func _lamp(local: Vector3) -> void:
	_box(local + Vector3.UP * 0.1, Vector3(0.3, 0.08, 0.2), style.dark)
	_box(local, Vector3(0.12, 0.12, 0.12), style.bulb)


# --- pomocnicze ------------------------------------------------------------------------------------

## Odległość od ściany (wzdłuż `out`) do najbliższego pudła z `boxes` w pasie miejsca; `limit` = nic bliżej.
func _clearance(wall: Vector3, out: Vector3, side: Vector3, boxes: Array[AABB], limit: float) -> float:
	var a: Vector3 = wall + out * 0.2 - side * SLOT * 0.5
	var b: Vector3 = wall + out * limit + side * SLOT * 0.5 + Vector3.UP * 6.0
	var band := AABB(a.min(b), (b - a).abs())
	var best: float = limit
	for box: AABB in boxes:
		if not box.intersects(band):
			continue
		# `out` leży wzdłuż osi: bliższa ściance pudła płaszczyzna.
		var near: float
		if out.x > 0.5:
			near = box.position.x - wall.x
		elif out.x < -0.5:
			near = wall.x - box.end.x
		elif out.z > 0.5:
			near = box.position.z - wall.z
		else:
			near = wall.z - box.end.z
		best = minf(best, maxf(near, 0.0))
	return best


## Największy wariant miejsca, który mieści się w `room` metrach od ściany.
func _fit(spot: Spot, room: float) -> Spot:
	if spot == Spot.SHACK and room < SHACK_DEPTH:
		spot = Spot.STALL
	if spot == Spot.STALL and room < STALL_DEPTH:
		spot = Spot.FIRE
	if spot == Spot.FIRE and room < FIRE_DEPTH:
		spot = Spot.EMPTY
	return spot


## Zajmuje pas przed ścianą pod budę, stragan albo beczkę (przeszkoda dla wystroju naprzeciwko).
func _occupy(spot: Spot) -> void:
	var depth: float = 0.0
	match spot:
		Spot.SHACK:
			depth = SHACK_DEPTH
		Spot.STALL:
			depth = STALL_DEPTH
		Spot.FIRE:
			depth = FIRE_DEPTH
		_:
			return
	var a: Vector3 = _frame * Vector3(-SLOT * 0.5 + 0.2, 0.0, 0.0)
	var b: Vector3 = _frame * Vector3(SLOT * 0.5 - 0.2, 3.0, depth)
	_placed.append(AABB(a.min(b), (b - a).abs()))


func _box(local: Vector3, size: Vector3, mat: Material, collide: bool = false) -> void:
	builder.add_box(Transform3D(_frame.basis, _frame * local), size, mat, collide, true)


## Blacha pochylona w stronę ulicy o `angle` (rad), z kolizją (da się po niej chodzić).
func _tilted(local: Vector3, size: Vector3, angle: float, mat: Material) -> void:
	builder.add_box(Transform3D(_frame.basis * Basis(Vector3.RIGHT, angle), _frame * local), size, mat, true, true)


func _beam(a: Vector3, b: Vector3, thickness: Vector2, mat: Material) -> void:
	builder.add_beam(_frame * a, _frame * b, thickness, mat, false, false)


## Pionowa rura (walec) z `a` do `b` (lokalnie), bez kolizji.
func _pipe(a: Vector3, b: Vector3, radius: float, mat: Material) -> void:
	var from: Vector3 = _frame * a
	var to: Vector3 = _frame * b
	builder.add_cylinder(Transform3D(Basis.IDENTITY, (from + to) * 0.5), radius, from.distance_to(to), mat, false)


func _crate(local: Vector3, size: Vector3, cell: int, yaw: float, collide: bool = true) -> void:
	builder.add_atlas_box(Transform3D(_frame.basis * Basis(Vector3.UP, yaw), _frame * local), size, style.crates,
			CityStyle.atlas_cell(cell, CityStyle.CRATE_CELLS, 0.004), collide)


## Plama z atlasu `grime` leżąca na asfalcie.
func _ground_decal(local: Vector3, size: float, cell: int) -> void:
	builder.add_quad(_frame * (local + Vector3.UP * CityStyle.DECAL), _frame.basis.x, -_frame.basis.z,
			Vector2(size, size), style.grime, CityStyle.atlas_cell(cell, CityStyle.GRIME_CELLS))


## Ciepłe światło bez cieni, zanikające z odległością. Ogień świeci zawsze, reszta do `LIGHTS_PER_FACE` na lico.
func _light(local: Vector3, color: Color, energy: float, light_range: float, always: bool = false) -> void:
	if lights_parent == null or (_face_lights >= LIGHTS_PER_FACE and not always):
		return
	_face_lights += 1
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = LIGHT_FADE
	light.distance_fade_length = 15.0
	light.position = _frame * local
	lights_parent.add_child(light)
