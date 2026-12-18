class_name OutpostKit
extends RefCounted
## Posterunek wrogów na dachu (koncept J14): wieża strażnicza z reflektorem, prefabrykowane moduły
## (jasne panele, cyjanowe listwy, emblemat korporacji), lądowisko dronów z ładowarką, maszt łączności,
## otwarty kontener zaopatrzenia, betonowe zapory i worki z piaskiem jako niskie osłony, maszty z reflektorami.
## Wszystko przez `CityMeshBuilder`; miejsce zajmuje w `RoofArea` dachu (przed modułami i rekwizytami).
## Układ lokalny: początek na środku dachu, +z = tył (od bazy), -z = przód (od strony, z której zwykle
## nadlatuje gracz), x w bok. Losowania z osobnego generatora posterunku (miasto się nie przesuwa).
## Zwraca miejsca dla wieżyczek, dronów, skrzynek i świateł (`build`).

const MIN_ROOF: float = 16.0
## Wolny pas między attyką a wystrojem (wejście na krawędź, przejście dookoła).
const EDGE_CLEAR: float = 0.9
const TOWER_FOOT: float = 3.6
const TOWER_FLOOR: float = 6.0
const CABIN := Vector3(3.0, 2.3, 3.0)
const MODULE := Vector3(5.2, 2.9, 3.2)
const PAD: float = 5.8
const CONTAINER := Vector3(2.8, 2.6, 6.2)
const MAST_HEIGHT: float = 10.0
const FLOOD_HEIGHT: float = 5.0
## Osłony: betonowa zapora (długość, wysokość, grubość) i ściana z worków.
const BARRIER := Vector3(2.2, 0.95, 0.7)
const SANDBAGS := Vector3(2.4, 0.9, 0.75)

var builder: CityMeshBuilder
var style: CityStyle
var kit: RooftopKit

var _area: RoofArea
var _xform: Transform3D
var _half: Vector2
var _rng: RandomNumberGenerator


func _init(rooftop: RooftopKit) -> void:
	kit = rooftop
	builder = rooftop.builder
	style = rooftop.style


## Dach nadaje się na posterunek (oba boki prostokąta pod nogami).
static func fits(area: RoofArea) -> bool:
	return minf(area.walk.size.x, area.walk.size.z) >= MIN_ROOF


## Buduje posterunek na dachu `area`; `toward_base` = kierunek (xz) do bazy gracza (przód posterunku).
## Zwraca {"center", "pad", "tower", "turrets": Array[Transform3D], "containers": Array[Dictionary]
## {"xform", "kind": &"supply"/&"safe"/&"vault"/&"locker"/&"wall_safe"/&"med_cabinet"}, "floods": Array[Transform3D]}. Brak elementu = Vector3.INF.
func build(area: RoofArea, toward_base: Vector3, rng: RandomNumberGenerator) -> Dictionary:
	_area = area
	_rng = rng
	var walk: AABB = area.walk
	var front: Vector3 = _axis(toward_base)
	var back: Vector3 = -front
	_xform = Transform3D(Basis(Vector3.UP.cross(back), Vector3.UP, back),
			Vector3(walk.get_center().x, walk.end.y, walk.get_center().z))
	var along_x: bool = absf(back.z) > 0.5
	_half = Vector2(walk.size.x if along_x else walk.size.z, walk.size.z if along_x else walk.size.x) * 0.5
	# Elementy liczone od krawędzi stoją ~1,5 m od attyki: miejsce na wejście na krawędź (mantle) i przejście.
	_half -= Vector2(EDGE_CLEAR, EDGE_CLEAR)
	var turrets: Array[Transform3D] = []
	var containers: Array[Dictionary] = []
	var floods: Array[Transform3D] = []
	var result: Dictionary = {"center": _xform.origin, "pad": Vector3.INF, "tower": Vector3.INF,
			"turrets": turrets, "containers": containers, "floods": floods}
	var corners: Array[Vector2] = [Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1)]
	if _rng.randf() < 0.5:
		corners = [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]
	# Wieża w tylnym narożniku, maszt w drugim.
	var free_corners: Array[Vector2] = corners.duplicate()
	for corner: Vector2 in corners:
		var at := Vector3(corner.x * (_half.x - TOWER_FOOT * 0.5 - 0.4), 0.0, corner.y * (_half.y - TOWER_FOOT * 0.5 - 0.4))
		if _reserve(at, Vector2(TOWER_FOOT, TOWER_FOOT)):
			result["tower"] = _tower(at, corner)
			var safe: Vector3 = at + Vector3(-corner.x * 2.5, 0.0, -corner.y * 0.6)
			if _reserve(safe, Vector2(1.2, 1.2)):
				containers.append({"xform": _facing(safe, Vector3(-corner.x, 0, 0)), "kind": &"safe"})
			free_corners.erase(corner)
			break
	for corner: Vector2 in free_corners:
		var at := Vector3(corner.x * (_half.x - 1.5), 0.0, corner.y * (_half.y - 1.5))
		if _reserve(at, Vector2(2.2, 2.2)):
			_mast(at)
			free_corners.erase(corner)
			break
	# Moduły w tylnym rzędzie (wolne miejsce szukane od środka na boki).
	var module_z: float = _half.y - MODULE.z * 0.5 - 0.5
	var modules: Array[Vector3] = []
	for step: int in 24:
		if modules.size() >= 2:
			break
		var offset: float = floorf((step + 1) * 0.5) * 0.6 * (1.0 if step % 2 == 0 else -1.0)
		var at := Vector3(offset, 0.0, module_z)
		var crowded: bool = false
		for other: Vector3 in modules:
			crowded = crowded or absf(other.x - at.x) < MODULE.x + 0.8
		if crowded or absf(offset) > _half.x - MODULE.x * 0.5 - 0.5:
			continue
		if _reserve(at, Vector2(MODULE.x + 0.2, MODULE.z + 0.2)):
			_module(at, modules.size())
			modules.append(at)
	if not modules.is_empty():
		var top: Vector3 = modules[0] + Vector3(-0.6, MODULE.y, 0.0)
		turrets.append(_facing(top, Vector3(0, 0, -1)))
		# Na licu modułu między drzwiami a oknem: sejf ścienny i apteczka.
		var wall_kinds: Array[StringName] = [&"wall_safe", &"med_cabinet"]
		for k: int in modules.size():
			var wall_spot: Vector3 = modules[k] + Vector3(-0.15 if k % 2 == 0 else 0.15, 0.0, -MODULE.z * 0.5)
			containers.append({"xform": _facing(wall_spot, Vector3(0, 0, -1)), "kind": wall_kinds[k]})
		for k: int in modules.size():
			var spot: Vector3 = modules[k] + Vector3((1.4 if k == 0 else -1.4), 0.0, -MODULE.z * 0.5 - 1.1)
			if _reserve(spot, Vector2(1.3, 1.0)):
				containers.append({"xform": _facing(spot, Vector3(0, 0, -1)), "kind": &"supply"})
	# Kontener zaopatrzenia przy bocznej krawędzi, otwarty do środka dachu.
	for side: float in [1.0, -1.0]:
		var at := Vector3(side * (_half.x - CONTAINER.x * 0.5 - 0.5), 0.0, 0.0)
		if _reserve(at, Vector2(CONTAINER.x + 0.2, CONTAINER.z + 0.2)):
			_container(at, side)
			containers.append({"xform": _facing(at + Vector3(side * 0.4, 0.0, 1.2), Vector3(-side, 0, 0)),
					"kind": &"vault"})
			containers.append({"xform": _facing(at + Vector3(0.0, 0.0, -CONTAINER.z * 0.5 + 0.45), Vector3(0, 0, 1)),
					"kind": &"locker"})
			break
	# Lądowisko dronów z przodu.
	for x: float in [0.0, _half.x * 0.4, -_half.x * 0.4]:
		var at := Vector3(x, 0.0, -_half.y + PAD * 0.5 + 0.6)
		if _reserve(at, Vector2(PAD, PAD)):
			result["pad"] = _pad(at)
			break
	# Wieżyczka na wolnym narożniku (albo na drugim module).
	for corner: Vector2 in free_corners:
		var at := Vector3(corner.x * (_half.x - 1.4), 0.0, corner.y * (_half.y - 1.4))
		if turrets.size() < 3 and _reserve(at, Vector2(1.8, 1.8)):
			turrets.append(_facing(at, Vector3(corner.x, 0, corner.y).normalized()))
			free_corners.erase(corner)
			break
	if modules.size() > 1:
		turrets.append(_facing(modules[1] + Vector3(0.6, MODULE.y, 0.0), Vector3(0, 0, -1)))
	# Maszty z reflektorami na pozostałych narożnikach.
	for corner: Vector2 in free_corners:
		var at := Vector3(corner.x * (_half.x - 0.9), 0.0, corner.y * (_half.y - 0.9))
		if _reserve(at, Vector2(0.9, 0.9)):
			floods.append(_flood(at))
	_cover()
	return result


# --- elementy -----------------------------------------------------------------------------------

## Wieża strażnicza: 4 nogi z zastrzałami, kabina z oknami, reflektor do przodu, drabina z tyłu.
## Zwraca punkt na reflektorze (świat).
func _tower(at: Vector3, corner: Vector2) -> Vector3:
	var leg: float = TOWER_FOOT * 0.5 - 0.35
	var top: float = CABIN.x * 0.5 - 0.25
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_beam(at + Vector3(sx * leg, 0, sz * leg), at + Vector3(sx * top, TOWER_FLOOR, sz * top),
					Vector2(0.24, 0.24), style.steel)
	for k: int in 2:
		var y0: float = 0.4 + k * 2.8
		var y1: float = y0 + 2.6
		var w0: float = lerpf(leg, top, y0 / TOWER_FLOOR)
		var w1: float = lerpf(leg, top, y1 / TOWER_FLOOR)
		for s: float in [-1.0, 1.0]:
			_beam(at + Vector3(-w0, y0, s * w0), at + Vector3(w1, y1, s * w1), Vector2(0.08, 0.08), style.steel, false)
			_beam(at + Vector3(s * w0, y0, -w0), at + Vector3(s * w1, y1, w1), Vector2(0.08, 0.08), style.steel, false)
	_box(at + Vector3(0, TOWER_FLOOR, 0), Vector3(CABIN.x + 0.4, 0.2, CABIN.z + 0.4), style.grating)
	var cabin: Vector3 = at + Vector3(0, TOWER_FLOOR + 0.1 + CABIN.y * 0.5, 0)
	_box(cabin, CABIN, style.outpost_panel)
	_box(cabin + Vector3(0, CABIN.y * 0.5 + 0.08, 0), Vector3(CABIN.x + 0.5, 0.16, CABIN.z + 0.5), style.metal)
	for dir: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		var face: Vector3 = cabin + dir * (CABIN.x * 0.5 + 0.02) + Vector3.UP * 0.25
		_box(face, _flat(dir, Vector3(2.3, 0.75, 0.04)), style.dark, false)
		_box(cabin + dir * (CABIN.x * 0.5 + 0.03) + Vector3.UP * (CABIN.y * 0.5 - 0.12),
				_flat(dir, Vector3(CABIN.x - 0.1, 0.06, 0.04)), style.neon_cyan, false)
	# Reflektor przodem (w stronę bazy) i antena.
	var lamp: Vector3 = cabin + Vector3(0, CABIN.y * 0.5 + 0.45, -CABIN.z * 0.5 + 0.3)
	_box(lamp, Vector3(0.7, 0.5, 0.6), style.dark, false)
	_box(lamp + Vector3(0, 0, -0.31), Vector3(0.55, 0.38, 0.04), style.lamp_white, false)
	_beam(cabin + Vector3(0.9, CABIN.y * 0.5, 0.9), cabin + Vector3(0.9, CABIN.y * 0.5 + 2.4, 0.9),
			Vector2(0.06, 0.06), style.metal, false)
	_box(cabin + Vector3(0.9, CABIN.y * 0.5 + 2.45, 0.9), Vector3(0.14, 0.14, 0.14), style.lamp_cyan, false)
	var out := Vector3(corner.x, 0, 0)
	kit.ladder(_point(at + out * (TOWER_FOOT * 0.5 - 0.2)), TOWER_FLOOR, _dir(out))
	return _point(lamp)


## Prefabrykowany moduł: jasne panele, drzwi z cyjanową lampą, okno, listwa pod dachem, emblemat z boku.
func _module(at: Vector3, index: int) -> void:
	var center: Vector3 = at + Vector3(0, MODULE.y * 0.5, 0)
	_box(center, MODULE, style.outpost_panel)
	_box(at + Vector3(0, 0.08, 0), Vector3(MODULE.x + 0.12, 0.16, MODULE.z + 0.12), style.dark, false)
	var front: float = -MODULE.z * 0.5 - 0.03
	var door_x: float = -1.4 if index % 2 == 0 else 1.4
	_box(at + Vector3(door_x, 1.05, front), Vector3(1.0, 2.1, 0.06), style.dark, false)
	_box(at + Vector3(door_x, 2.25, front - 0.02), Vector3(1.0, 0.08, 0.08), style.lamp_cyan, false)
	_box(at + Vector3(-door_x, 1.7, front), Vector3(1.6, 0.65, 0.05), style.dark, false)
	_box(at + Vector3(0, MODULE.y - 0.12, front - 0.01), Vector3(MODULE.x - 0.2, 0.07, 0.05), style.neon_cyan, false)
	for k: int in 4:
		var x: float = -MODULE.x * 0.5 + 1.04 * (k + 1)
		if absf(x - door_x) > 0.7:
			_box(at + Vector3(x, MODULE.y * 0.5, front), Vector3(0.05, MODULE.y - 0.3, 0.04), style.metal, false)
	var side: float = MODULE.x * 0.5 + CityStyle.DECAL
	var side_dir: Vector3 = Vector3.RIGHT if index % 2 == 0 else Vector3.LEFT
	builder.add_quad(_point(at + side_dir * side + Vector3(0, 1.6, 0)), _dir(Vector3(0, 0, -side_dir.x)),
			Vector3.UP, Vector2(1.3, 1.3), style.corp_emblem)
	if index > 0:
		_box(at + Vector3(-1.5, MODULE.y + 0.3, 0.6), Vector3(1.1, 0.6, 0.9), style.metal)
	else:
		_box(at + Vector3(1.6, MODULE.y + 0.3, 0.7), Vector3(1.0, 0.6, 0.8), style.metal)


## Otwarty kontener zaopatrzenia: ściana od krawędzi dachu, dwie ściany szczytowe, dach; środek widać z dachu.
func _container(at: Vector3, side: float) -> void:
	var half := CONTAINER * 0.5
	var wall: float = 0.1
	_box(at + Vector3(side * (half.x - wall * 0.5), half.y, 0), Vector3(wall, CONTAINER.y, CONTAINER.z),
			style.outpost_container)
	for s: float in [-1.0, 1.0]:
		_box(at + Vector3(0, half.y, s * (half.z - wall * 0.5)), Vector3(CONTAINER.x, CONTAINER.y, wall),
				style.outpost_container)
	_box(at + Vector3(0, CONTAINER.y - wall * 0.5, 0), Vector3(CONTAINER.x, wall, CONTAINER.z), style.outpost_container)
	_box(at + Vector3(0, 0.05, 0), Vector3(CONTAINER.x, 0.1, CONTAINER.z), style.grating, false)
	for s: float in [-1.0, 1.0]:
		_box(at + Vector3(-side * (half.x - 0.08), half.y, s * (half.z - 0.08)), Vector3(0.16, CONTAINER.y, 0.16),
				style.dark)
	_box(at + Vector3(-side * (half.x - 0.1), CONTAINER.y - 0.2, 0), Vector3(0.06, 0.06, CONTAINER.z - 0.4),
			style.lamp_cyan, false)


## Lądowisko dronów: płyta, cyjanowy pierścień, krzyż, ładowarka w rogu. Zwraca środek płyty (świat).
func _pad(at: Vector3) -> Vector3:
	_box(at + Vector3(0, 0.03, 0), Vector3(PAD, 0.06, PAD), style.dark, false)
	var radius: float = PAD * 0.4
	var segments: int = 16
	for k: int in segments:
		var a: float = TAU * k / segments
		var b: float = TAU * (k + 1) / segments
		_beam(at + Vector3(cos(a), 0.07, sin(a)) * radius, at + Vector3(cos(b), 0.07, sin(b)) * radius,
				Vector2(0.16, 0.03), style.lamp_cyan, false)
	_box(at + Vector3(-0.7, 0.07, 0), Vector3(0.22, 0.03, 1.8), style.lamp_cyan, false)
	_box(at + Vector3(0.7, 0.07, 0), Vector3(0.22, 0.03, 1.8), style.lamp_cyan, false)
	_box(at + Vector3(0, 0.07, 0), Vector3(1.4, 0.03, 0.22), style.lamp_cyan, false)
	var post: Vector3 = at + Vector3(PAD * 0.5 - 0.4, 0, PAD * 0.5 - 0.4)
	_box(post + Vector3(0, 0.75, 0), Vector3(0.5, 1.5, 0.5), style.outpost_panel)
	_box(post + Vector3(0, 1.1, -0.26), Vector3(0.3, 0.5, 0.03), style.lamp_cyan, false)
	return _point(at)


## Kratowy maszt łączności z antenami i światłem na szczycie, emblemat na tablicy.
func _mast(at: Vector3) -> void:
	builder.add_collision_box(Transform3D(_xform.basis, _point(at + Vector3(0, MAST_HEIGHT * 0.5, 0))),
			Vector3(0.7, MAST_HEIGHT, 0.7))
	var foot: float = 0.55
	var head: float = 0.2
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_beam(at + Vector3(sx * foot, 0, sz * foot), at + Vector3(sx * head, MAST_HEIGHT, sz * head),
					Vector2(0.08, 0.08), style.metal, false)
	for k: int in int(MAST_HEIGHT / 1.4):
		var y0: float = 0.3 + k * 1.4
		var y1: float = y0 + 1.4
		var w0: float = lerpf(foot, head, y0 / MAST_HEIGHT)
		var w1: float = lerpf(foot, head, y1 / MAST_HEIGHT)
		_beam(at + Vector3(-w0, y0, w0), at + Vector3(w1, y1, w1), Vector2(0.04, 0.04), style.metal, false)
		_beam(at + Vector3(w0, y0, -w0), at + Vector3(-w1, y1, -w1), Vector2(0.04, 0.04), style.metal, false)
	_box(at + Vector3(0, MAST_HEIGHT + 0.1, 0), Vector3(0.2, 0.2, 0.2), style.lamp_cyan, false)
	var dirs: Array[Vector3] = [Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT]
	for k: int in dirs.size():
		var y: float = MAST_HEIGHT - 1.2 - k * 1.6
		var dir: Vector3 = dirs[k]
		_box(at + Vector3(0, y, 0) + dir * 0.35, _flat(dir, Vector3(0.3, 1.0, 0.12)), style.outpost_panel, false)
	_box(at + Vector3(0, 2.6, -0.32), Vector3(1.1, 1.1, 0.06), style.outpost_panel, false)
	builder.add_quad(_point(at + Vector3(0, 2.6, -0.36)), _dir(Vector3.LEFT), Vector3.UP, Vector2(0.9, 0.9),
			style.corp_emblem)


## Maszt z reflektorem skierowanym na środek dachu. Zwraca transformację światła (−Z = kierunek świecenia).
func _flood(at: Vector3) -> Transform3D:
	_beam(at, at + Vector3(0, FLOOD_HEIGHT, 0), Vector2(0.16, 0.16), style.metal)
	_box(at + Vector3(0, 0.1, 0), Vector3(0.5, 0.2, 0.5), style.concrete)
	var head: Vector3 = at + Vector3(0, FLOOD_HEIGHT + 0.2, 0)
	var to_center: Vector3 = (-at).normalized()
	_box(head, Vector3(0.6, 0.4, 0.6), style.dark, false)
	_box(head + to_center * 0.31, _flat(to_center, Vector3(0.48, 0.3, 0.03)), style.lamp_white, false)
	var origin: Vector3 = _point(head + to_center * 0.4)
	var target: Vector3 = _point(Vector3(0, 0, 0))
	return Transform3D.IDENTITY.looking_at(target - origin, Vector3.UP).translated(origin)


## Niskie osłony (zapory i worki) w pierścieniu wokół środka dachu i przy przedniej krawędzi.
func _cover() -> void:
	var radius: float = minf(_half.x, _half.y) * 0.5
	var start: float = _rng.randf() * TAU
	var placed: int = 0
	for k: int in 10:
		if placed >= 7:
			break
		var angle: float = start + TAU * k / 10.0
		var at := Vector3(cos(angle) * radius * 1.15, 0, sin(angle) * radius)
		var along_x: bool = absf(sin(angle)) > absf(cos(angle))
		var sandbags: bool = (k + placed) % 3 == 0
		var size: Vector3 = SANDBAGS if sandbags else BARRIER
		var rect := Vector2(size.x, size.z) if along_x else Vector2(size.z, size.x)
		if not _reserve(at, rect + Vector2(0.3, 0.3)):
			continue
		if sandbags:
			_sandbags(at, along_x)
		else:
			_barrier(at, along_x)
		placed += 1
	for x: float in [-_half.x * 0.6, _half.x * 0.6]:
		var at := Vector3(x, 0, -_half.y + 0.9)
		if _reserve(at, Vector2(BARRIER.x + 0.3, BARRIER.z + 0.3)):
			_barrier(at, true)


## Betonowa zapora (dwa stopnie) z żółto-czarnymi pasami.
func _barrier(at: Vector3, along_x: bool) -> void:
	var lx: Vector3 = Vector3.RIGHT if along_x else Vector3.BACK
	var lz: Vector3 = Vector3.BACK if along_x else Vector3.LEFT
	var basis := Basis(lx, Vector3.UP, lz)
	builder.add_box(Transform3D(_xform.basis * basis, _point(at + Vector3(0, 0.2, 0))),
			Vector3(BARRIER.x, 0.4, BARRIER.z), style.concrete, true, true)
	builder.add_box(Transform3D(_xform.basis * basis, _point(at + Vector3(0, 0.67, 0))),
			Vector3(BARRIER.x, 0.55, 0.36), style.concrete, true, true)
	for s: float in [-1.0, 1.0]:
		var n: Vector3 = _dir(lz * s)
		builder.add_quad(_point(at + lz * s * (0.18 + CityStyle.DECAL) + Vector3(0, 0.8, 0)),
				Vector3.UP.cross(n).normalized(), Vector3.UP, Vector2(BARRIER.x - 0.1, 0.16), style.trim,
				CityStyle.trim_uv(CityStyle.TRIM_HAZARD_YELLOW, BARRIER.x - 0.1))


## Ściana z worków z piaskiem: 3 rzędy przesuniętych worków, jedna kolizja.
func _sandbags(at: Vector3, along_x: bool) -> void:
	var lx: Vector3 = Vector3.RIGHT if along_x else Vector3.BACK
	var lz: Vector3 = Vector3.BACK if along_x else Vector3.LEFT
	var basis := Basis(lx, Vector3.UP, lz)
	builder.add_collision_box(Transform3D(_xform.basis * basis, _point(at + Vector3(0, SANDBAGS.y * 0.5, 0))),
			Vector3(SANDBAGS.x, SANDBAGS.y, SANDBAGS.z * 0.8))
	for row: int in 3:
		var count: int = 4 if row % 2 == 0 else 3
		var width: float = SANDBAGS.x / 4.0
		for k: int in count:
			var x: float = -SANDBAGS.x * 0.5 + width * (k + 0.5) + (width * 0.5 if row % 2 == 1 else 0.0)
			var depth: float = SANDBAGS.z * (0.8 - row * 0.12)
			var p: Vector3 = at + lx * x + Vector3.UP * (0.15 + row * 0.29)
			var yaw: float = float((k * 7 + row * 3) % 5 - 2) * 0.05
			builder.add_box(Transform3D(_xform.basis * basis * Basis(Vector3.UP, yaw), _point(p)),
					Vector3(width - 0.03, 0.3, depth), style.sandbag, false, true)


# --- pomocnicze ---------------------------------------------------------------------------------

## Najbliższa oś (xz) kierunku.
static func _axis(dir: Vector3) -> Vector3:
	if absf(dir.x) > absf(dir.z):
		return Vector3(signf(dir.x), 0, 0)
	return Vector3(0, 0, signf(dir.z) if dir.z != 0.0 else 1.0)


func _point(local: Vector3) -> Vector3:
	return _xform * local


func _dir(local: Vector3) -> Vector3:
	return _xform.basis * local


## Transformacja (świat) skrzynki albo wieżyczki w punkcie lokalnym `at`, przodem (−Z) w kierunku lokalnym `facing`.
func _facing(at: Vector3, facing: Vector3) -> Transform3D:
	var dir: Vector3 = _dir(facing)
	return Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), _point(at))


## Zajmuje lokalny prostokąt (środek `at`, rozmiar w osiach lokalnych) w `RoofArea`.
func _reserve(at: Vector3, size: Vector2) -> bool:
	var a: Vector3 = _point(at - Vector3(size.x, 0, size.y) * 0.5)
	var b: Vector3 = _point(at + Vector3(size.x, 0, size.y) * 0.5)
	var rect := Rect2(Vector2(minf(a.x, b.x), minf(a.z, b.z)), Vector2(absf(a.x - b.x), absf(a.z - b.z)))
	var walk: AABB = _area.walk
	var bounds := Rect2(walk.position.x + RoofArea.MARGIN, walk.position.z + RoofArea.MARGIN,
			walk.size.x - RoofArea.MARGIN * 2.0, walk.size.z - RoofArea.MARGIN * 2.0)
	if not bounds.encloses(rect):
		return false
	return _area.try_reserve(rect)


## Rozmiar płaskiego elementu na licu skierowanym w `dir` (x = szerokość, y = wysokość, z = grubość).
static func _flat(dir: Vector3, size: Vector3) -> Vector3:
	return Vector3(size.z, size.y, size.x) if absf(dir.x) > 0.5 else size


func _box(local: Vector3, size: Vector3, mat: Material, collide: bool = true) -> void:
	builder.add_box(Transform3D(_xform.basis, _point(local)), size, mat, collide, collide)


func _beam(a: Vector3, b: Vector3, thickness: Vector2, mat: Material, collide: bool = true) -> void:
	builder.add_beam(_point(a), _point(b), thickness, mat, collide, collide)
