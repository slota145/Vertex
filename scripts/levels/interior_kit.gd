class_name InteriorKit
extends RefCounted
## Bryły budynków z pustymi poziomami (`CityBlock.floors`): pełne odcinki między wnętrzami,
## pomieszczenia (ściany z oknami, drzwi, rdzeń do obejścia, zasłony w kątach, świetlówki)
## i tunele na wylot (korytarz ze skrzyniami przy ścianach). Balkony przed drzwiami z `balconies`.
## Graybox: same bryły i ścieżki, bez detalu.

const WALL: float = 0.6
const SILL: float = 1.0
const WINDOW_TOP: float = 2.4
const PIER: float = 1.0
## Szerokość korytarza wokół rdzenia w dużym pomieszczeniu.
const CORRIDOR: float = 5.0
const BALCONY_DEPTH: float = 2.4

var builder: CityMeshBuilder
var rng: RandomNumberGenerator
var light: StandardMaterial3D
var crate: StandardMaterial3D
var rail: StandardMaterial3D
var frame: StandardMaterial3D
var accent: StandardMaterial3D
## Budowany blok (ścięte narożniki przycinają ściany).
var _block: CityBlock


func _init(target: CityMeshBuilder, random: RandomNumberGenerator, lamp: StandardMaterial3D,
		cover: StandardMaterial3D, metal: StandardMaterial3D) -> void:
	builder = target
	rng = random
	light = lamp
	crate = cover
	rail = metal
	frame = StandardMaterial3D.new()
	frame.albedo_color = Color(0.3, 0.31, 0.33)
	frame.roughness = 0.8
	accent = StandardMaterial3D.new()
	accent.albedo_color = Color(0.2, 0.9, 1.0)
	accent.emission_enabled = true
	accent.emission = Color(0.2, 0.9, 1.0)
	accent.emission_energy_multiplier = 3.0


## Buduje bryłę bloku: pełne odcinki i puste poziomy w kolejności od dołu.
func build_mass(block: CityBlock) -> void:
	var box: AABB = block.mass
	_block = block
	var cursor: float = box.position.y
	for storey: InteriorFloor in block.floors:
		_solid(box, cursor, storey.y, block.material)
		if storey.kind == InteriorFloor.Kind.TUNNEL:
			_tunnel(box, storey, block.material)
		else:
			_room(box, storey, block.material, block.annex_edge if storey.y < block.annex.end.y - 0.01 else -1)
		for balcony: Vector3 in storey.balconies:
			_balcony(box, storey, balcony)
		for door: Vector3 in storey.doors:
			_portal(box, storey, door)
		cursor = storey.y + InteriorFloor.HEIGHT
	_solid(box, cursor, block.solid_top(), block.material)
	# Korona w kształcie L/T/U nad tarasami w wycięciach.
	if block.has_notches():
		for piece: PackedVector2Array in block.crown_pieces():
			builder.add_prism(piece, block.crown_floor, box.end.y, block.material)


func _solid(box: AABB, from: float, to: float, mat: StandardMaterial3D) -> void:
	if to - from < 0.01:
		return
	if _block.has_chamfers():
		builder.add_prism(_block.footprint(), from, to, mat)
		return
	var center: Vector3 = box.get_center()
	builder.add_box(Transform3D(Basis.IDENTITY, Vector3(center.x, (from + to) * 0.5, center.z)),
			Vector3(box.size.x, to - from, box.size.z), mat)


## Prostopadłościan w układzie „wzdłuż / w poprzek” osi X (`along_x`) albo Z.
func _axis_box(along_x: bool, along: float, lateral: float, y_center: float, size_along: float,
		size_lateral: float, height: float, mat: Material, collide: bool = true) -> void:
	if size_along < 0.01 or size_lateral < 0.01 or height < 0.01:
		return
	var pos := Vector3(along, y_center, lateral) if along_x else Vector3(lateral, y_center, along)
	var size := Vector3(size_along, height, size_lateral) if along_x else Vector3(size_lateral, height, size_along)
	if _block != null and _block.has_chamfers() and collide:
		# Przy ściętych narożnikach ściany tunelu przycinamy do obrysu bryły.
		var lo := Vector2(pos.x - size.x * 0.5, pos.z - size.z * 0.5)
		var hi := Vector2(pos.x + size.x * 0.5, pos.z + size.z * 0.5)
		var rect := PackedVector2Array([lo, Vector2(hi.x, lo.y), hi, Vector2(lo.x, hi.y)])
		for part: PackedVector2Array in _block.clip_to_footprint(rect):
			builder.add_prism(part, y_center - height * 0.5, y_center + height * 0.5, mat)
		return
	builder.add_box(Transform3D(Basis.IDENTITY, pos), size, mat, collide, collide)


# --- tunel -------------------------------------------------------------------------------------

func _tunnel(box: AABB, storey: InteriorFloor, mat: StandardMaterial3D) -> void:
	var door: Vector3 = storey.doors[0]
	var along_x: bool = int(door.x) <= RooftopKit.Edge.MAX_X
	var c: float = door.y
	var h: float = InteriorFloor.HEIGHT
	var y_mid: float = storey.y + h * 0.5
	var half: float = InteriorFloor.TUNNEL_WIDTH * 0.5
	var along_from: float = box.position.x if along_x else box.position.z
	var along_to: float = box.end.x if along_x else box.end.z
	var lat_from: float = box.position.z if along_x else box.position.x
	var lat_to: float = box.end.z if along_x else box.end.x
	var along_mid: float = (along_from + along_to) * 0.5
	var length: float = along_to - along_from
	# Ściany korytarza = reszta poziomu po obu stronach.
	_axis_box(along_x, along_mid, (lat_from + c - half) * 0.5, y_mid, length, c - half - lat_from, h, mat)
	_axis_box(along_x, along_mid, (c + half + lat_to) * 0.5, y_mid, length, lat_to - c - half, h, mat)
	# Świetlówka pod stropem.
	_axis_box(along_x, along_mid, c, storey.y + h - 0.05, length - 2.0, 0.4, 0.08, light, false)
	# Skrzynie przy ścianach na zmianę (zasłony), środek wolny.
	var side: float = 1.0 if rng.randf() < 0.5 else -1.0
	var pos: float = along_from + 5.0
	while pos < along_to - 5.0:
		_axis_box(along_x, pos, c + side * (half - 0.6), storey.y + 0.5, 1.4, 1.1, 1.0, crate)
		side = -side
		pos += rng.randf_range(6.0, 9.0)


# --- pomieszczenie -----------------------------------------------------------------------------

## `blind_edge`: ściana bez okien (za nią przybudówka).
func _room(box: AABB, storey: InteriorFloor, mat: StandardMaterial3D, blind_edge: int) -> void:
	for edge: int in 4:
		var span: Vector2 = _block.wall_range(edge)
		var cuts: Array[Vector2] = []
		for door: Vector3 in storey.doors:
			if int(door.x) == edge:
				cuts.append(Vector2(door.y - door.z * 0.5, door.y + door.z * 0.5))
				_wall_piece(box, edge, door.y - door.z * 0.5, door.y + door.z * 0.5,
						storey.y + InteriorFloor.DOOR_HEIGHT, storey.y + InteriorFloor.HEIGHT, mat)
		cuts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var cursor: float = span.x
		cuts.append(Vector2(span.y, span.y))
		for cut: Vector2 in cuts:
			if edge == blind_edge:
				_wall_piece(box, edge, cursor, cut.x, storey.y, storey.y + InteriorFloor.HEIGHT, mat)
			else:
				_window_wall(box, edge, cursor, cut.x, storey.y, mat)
			cursor = maxf(cursor, cut.y)

	_chamfer_walls(storey, mat)
	var center: Vector3 = box.get_center()
	var inner := Vector2(box.size.x - 2.0 * WALL, box.size.z - 2.0 * WALL)
	# Świetlówki krótsze o ścięcia, żeby nie wystawały przez ukośne ściany.
	var trim: float = 0.0
	for c: float in _block.chamfers:
		trim = maxf(trim, c)
	var h: float = InteriorFloor.HEIGHT
	var y_mid: float = storey.y + h * 0.5
	var lamp_y: float = storey.y + h - 0.05
	if inner.x > 2.0 * CORRIDOR + 6.0 and inner.y > 2.0 * CORRIDOR + 6.0:
		# Rdzeń (klatka schodowa, windy) — da się go obejść korytarzem dookoła.
		var core := Vector2(inner.x - 2.0 * CORRIDOR, inner.y - 2.0 * CORRIDOR)
		builder.add_box(Transform3D(Basis.IDENTITY, Vector3(center.x, y_mid, center.z)), Vector3(core.x, h, core.y), mat)
		var ring := Vector2(core.x * 0.5 + CORRIDOR * 0.5, core.y * 0.5 + CORRIDOR * 0.5)
		for s: float in [-1.0, 1.0]:
			builder.add_box(Transform3D(Basis.IDENTITY, Vector3(center.x, lamp_y, center.z + s * ring.y)),
					Vector3(inner.x - 2.0 - 2.0 * trim, 0.08, 0.4), light, false, false)
			builder.add_box(Transform3D(Basis.IDENTITY, Vector3(center.x + s * ring.x, lamp_y, center.z)),
					Vector3(0.4, 0.08, inner.y - 2.0 - 2.0 * trim), light, false, false)
	else:
		var long_x: bool = inner.x >= inner.y
		builder.add_box(Transform3D(Basis.IDENTITY, Vector3(center.x, lamp_y, center.z)),
				Vector3(inner.x - 2.0 - 2.0 * trim, 0.08, 0.4) if long_x else Vector3(0.4, 0.08, inner.y - 2.0 - 2.0 * trim),
				light, false, false)
		if minf(inner.x, inner.y) > 9.0:
			# Dwa filary na długiej osi.
			for s: float in [-1.0, 1.0]:
				var offset := Vector3(inner.x * 0.25 * s, 0.0, 0.0) if long_x else Vector3(0.0, 0.0, inner.y * 0.25 * s)
				builder.add_box(Transform3D(Basis.IDENTITY, Vector3(center.x, y_mid, center.z) + offset),
						Vector3(0.9, h, 0.9), mat)
	_room_cover(box, storey)


## Ukośne ściany w ściętych narożnikach (pełne, bez okien).
func _chamfer_walls(storey: InteriorFloor, mat: StandardMaterial3D) -> void:
	var thick: float = WALL * sqrt(2.0)
	for k: int in 4:
		var c: float = _block.chamfers[k]
		if c <= 0.0:
			continue
		var q: Vector2 = _block.corner_point(k)
		var dx := Vector2(-CityBlock.CORNERS[k].x, 0.0)
		var dz := Vector2(0.0, -CityBlock.CORNERS[k].y)
		var quad := PackedVector2Array([q + dx * c, q + dx * c + dz * thick, q + dx * thick + dz * c, q + dz * c])
		builder.add_prism(quad, storey.y, storey.y + InteriorFloor.HEIGHT, mat)


## Zasłony w kątach pomieszczenia, z dala od drzwi.
func _room_cover(box: AABB, storey: InteriorFloor) -> void:
	for k: int in 4:
		var corner: Vector2 = CityBlock.CORNERS[k]
		var center: Vector3 = box.get_center()
		var inset: float = WALL + 1.8 + _block.chamfers[k] * 0.8
		var pos := Vector3(center.x + corner.x * (box.size.x * 0.5 - inset), storey.y,
				center.z + corner.y * (box.size.z * 0.5 - inset))
		var blocked: bool = false
		for door: Vector3 in storey.doors:
			var door_point: Vector3 = CityBlock.edge_point(box, int(door.x), door.y, storey.y)
			blocked = blocked or Vector2(door_point.x - pos.x, door_point.z - pos.z).length() < 5.5
		if blocked or rng.randf() < 0.25:
			continue
		if rng.randf() < 0.5:
			# Biurko / stół warsztatowy.
			builder.add_box(Transform3D(Basis(Vector3.UP, rng.randf_range(-0.3, 0.3)), pos + Vector3(0, 0.5, 0)),
					Vector3(2.2, 1.0, 1.0), crate)
		else:
			builder.add_box(Transform3D(Basis.IDENTITY, pos + Vector3(0, 0.6, 0)), Vector3(1.3, 1.2, 1.3), crate)
			if rng.randf() < 0.5:
				builder.add_box(Transform3D(Basis.IDENTITY, pos + Vector3(0, 1.6, 0)), Vector3(1.0, 0.8, 1.0), crate)


## Ściana z oknami: filary, parapety i nadproża (okna od `SILL` do `WINDOW_TOP`).
func _window_wall(box: AABB, edge: int, from: float, to: float, level: float, mat: StandardMaterial3D) -> void:
	var length: float = to - from
	var top: float = level + InteriorFloor.HEIGHT
	if length < 0.05:
		return
	if length < 3.0:
		_wall_piece(box, edge, from, to, level, top, mat)
		return
	var windows: int = maxi(1, roundi((length - PIER) / 4.0))
	var window: float = (length - (windows + 1) * PIER) / windows
	var cursor: float = from
	for k: int in windows:
		_wall_piece(box, edge, cursor, cursor + PIER, level, top, mat)
		cursor += PIER
		_wall_piece(box, edge, cursor, cursor + window, level, level + SILL, mat)
		_wall_piece(box, edge, cursor, cursor + window, level + WINDOW_TOP, top, mat)
		cursor += window
	_wall_piece(box, edge, cursor, to, level, top, mat)


func _wall_piece(box: AABB, edge: int, from: float, to: float, bottom: float, top: float,
		mat: StandardMaterial3D) -> void:
	if to - from < 0.01 or top - bottom < 0.01:
		return
	var along_x: bool = edge >= RooftopKit.Edge.MIN_Z
	var wall_pos: float
	match edge:
		RooftopKit.Edge.MIN_X:
			wall_pos = box.position.x + WALL * 0.5
		RooftopKit.Edge.MAX_X:
			wall_pos = box.end.x - WALL * 0.5
		RooftopKit.Edge.MIN_Z:
			wall_pos = box.position.z + WALL * 0.5
		_:
			wall_pos = box.end.z - WALL * 0.5
	_axis_box(along_x, (from + to) * 0.5, wall_pos, (bottom + top) * 0.5, to - from, WALL, top - bottom, mat)


## Rama wejścia wystająca z fasady z cyjanowym światłem nad otworem (koncepty F4/F5).
func _portal(box: AABB, storey: InteriorFloor, door: Vector3) -> void:
	var edge: int = int(door.x)
	var tunnel: bool = storey.kind == InteriorFloor.Kind.TUNNEL
	var width: float = InteriorFloor.TUNNEL_WIDTH if tunnel else door.z
	var top: float = storey.y + (InteriorFloor.HEIGHT if tunnel else InteriorFloor.DOOR_HEIGHT)
	var out: Vector3 = CityBlock.outward(edge)
	var across := Vector3(out.z, 0.0, out.x).abs()
	var base: Vector3 = CityBlock.edge_point(box, edge, door.y, storey.y) + out * 0.175
	var depth: Vector3 = out.abs() * 0.35
	for s: float in [-1.0, 1.0]:
		var jamb: Vector3 = base + across * s * (width * 0.5 + 0.25)
		builder.add_box(Transform3D(Basis.IDENTITY, jamb + Vector3.UP * (top - storey.y + 0.5) * 0.5),
				across * 0.5 + depth + Vector3.UP * (top - storey.y + 0.5), frame)
	builder.add_box(Transform3D(Basis.IDENTITY, base + Vector3.UP * (top - storey.y + 0.25)),
			across * (width + 1.0) + depth + Vector3.UP * 0.5, frame)
	builder.add_box(Transform3D(Basis.IDENTITY, base + out * 0.18 + Vector3.UP * (top - storey.y + 0.05)),
			across * (width - 0.4) + out.abs() * 0.05 + Vector3.UP * 0.1, accent, false, false)


## Balkon przed drzwiami: płyta i barierki z trzech stron (wejście z linki przez barierkę).
func _balcony(box: AABB, storey: InteriorFloor, door: Vector3) -> void:
	var edge: int = int(door.x)
	var out: Vector3 = CityBlock.outward(edge)
	var base: Vector3 = CityBlock.edge_point(box, edge, door.y, storey.y)
	var across: Vector3 = Vector3(out.z, 0.0, out.x).abs()
	var width: float = door.z + 1.2
	var slab_center: Vector3 = base + out * BALCONY_DEPTH * 0.5 + Vector3.DOWN * 0.15
	var slab_size: Vector3 = across * width + out.abs() * BALCONY_DEPTH + Vector3.UP * 0.3
	builder.add_box(Transform3D(Basis.IDENTITY, slab_center), slab_size, rail)
	var front: Vector3 = base + out * (BALCONY_DEPTH - 0.06) + Vector3.UP * 1.1
	builder.add_beam(front - across * width * 0.5, front + across * width * 0.5, Vector2(0.12, 0.12), rail)
	for s: float in [-1.0, 1.0]:
		var side: Vector3 = base + across * s * (width * 0.5 - 0.06) + Vector3.UP * 1.1
		builder.add_beam(side, side + out * BALCONY_DEPTH, Vector2(0.12, 0.12), rail)
		builder.add_beam(side + out * (BALCONY_DEPTH - 0.06) + Vector3.DOWN * 1.1, side + out * (BALCONY_DEPTH - 0.06),
				Vector2(0.1, 0.1), rail, false)
