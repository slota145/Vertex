class_name RooftopKit
extends RefCounted
## Klocki „średniego poziomu” miasta wg konceptów A3 (dachy i kładki) i D1 (kit budynków):
## kładki kratownicowe, attyki z przerwami na kładki, rekwizyty dachów jako zasłony
## (zbiorniki na wodę, klimatyzatory, wyjścia z klatek, rury, skrzynie), wystające belki,
## zwisające kable i dźwigi. Wszystko idzie przez `CityMeshBuilder`.

## Krawędzie dachu: indeksy w `gaps`.
enum Edge { MIN_X, MAX_X, MIN_Z, MAX_Z }

const WALKWAY_WIDTH: float = 3.0
const DECK_THICKNESS: float = 0.25
const RAIL_HEIGHT: float = 1.1
const PARAPET_HEIGHT: float = 1.0
const PARAPET_THICKNESS: float = 0.3
## Wolny pas przy krawędzi dachu (attyka + zapas), w którym nie stawiamy rekwizytów.
const EDGE_MARGIN: float = 0.7

var builder: CityMeshBuilder
var concrete: StandardMaterial3D
var metal: StandardMaterial3D
var steel: StandardMaterial3D
var crane_paint: StandardMaterial3D
var dark: StandardMaterial3D
var lamp: StandardMaterial3D
var cable: StandardMaterial3D
var rng: RandomNumberGenerator


func _init(target: CityMeshBuilder, random: RandomNumberGenerator, base_concrete: StandardMaterial3D,
		base_metal: StandardMaterial3D, warm_lamp: StandardMaterial3D) -> void:
	builder = target
	rng = random
	concrete = base_concrete
	metal = base_metal
	lamp = warm_lamp
	steel = _plain(Color(0.34, 0.31, 0.28), 0.6, 0.5)
	crane_paint = _plain(Color(0.86, 0.6, 0.16), 0.6, 0.2)
	dark = _plain(Color(0.12, 0.12, 0.13), 0.8, 0.2)
	cable = _plain(Color(0.08, 0.08, 0.09), 0.9, 0.0)


## Kładka kratownicowa od `start` do `end` (punkty na osi pomostu, na jego wierzchu).
## Różne wysokości końców = pochylnia. Barierki z pasem górnym (kolizja) i krzyżulcami.
func walkway(start: Vector3, end: Vector3, width: float = WALKWAY_WIDTH) -> void:
	var xform: Transform3D = CityMeshBuilder.beam_transform(start, end)
	var length: float = start.distance_to(end)
	var side: Vector3 = xform.basis.x
	var up: Vector3 = xform.basis.y
	builder.add_box(Transform3D(xform.basis, xform.origin - up * DECK_THICKNESS * 0.5),
			Vector3(width, DECK_THICKNESS, length), steel)
	var posts: int = maxi(1, ceili(length / 3.0))
	for s: float in [-1.0, 1.0]:
		var edge: Vector3 = side * s * (width * 0.5 - 0.06)
		var top_a: Vector3 = start + edge + Vector3.UP * RAIL_HEIGHT
		var top_b: Vector3 = end + edge + Vector3.UP * RAIL_HEIGHT
		# Pas górny: barierka i punkt zaczepienia.
		builder.add_beam(top_a, top_b, Vector2(0.14, 0.14), metal)
		builder.add_beam(start + edge + Vector3.UP * 0.5, end + edge + Vector3.UP * 0.5, Vector2(0.07, 0.07),
				metal, true, false)
		# Pas dolny pod pomostem.
		var low: Vector3 = Vector3.DOWN * 0.7
		builder.add_beam(start + edge + low, end + edge + low, Vector2(0.16, 0.2), steel, false)
		for k: int in posts + 1:
			var p: Vector3 = start.lerp(end, float(k) / posts) + edge
			builder.add_beam(p + low, p + Vector3.UP * RAIL_HEIGHT, Vector2(0.1, 0.1), metal, false)
			if k < posts:
				var q: Vector3 = start.lerp(end, float(k + 1) / posts) + edge
				# Krzyżulce „N” jak w kratownicy z konceptu.
				if k % 2 == 0:
					builder.add_beam(p + low, q + Vector3.UP * RAIL_HEIGHT, Vector2(0.08, 0.08), metal, false)
				else:
					builder.add_beam(p + Vector3.UP * RAIL_HEIGHT, q + low, Vector2(0.08, 0.08), metal, false)


## Attyka na krawędziach dachu (niska ściana = zasłona i krawędź do wejścia), z przerwami `gaps`:
## każda przerwa to Vector3(krawędź `Edge`, środek wzdłuż krawędzi, szerokość).
func parapet(roof: AABB, gaps: Array) -> void:
	var top: float = roof.end.y
	for edge: int in 4:
		var along_x: bool = edge >= Edge.MIN_Z
		var from: float = roof.position.x if along_x else roof.position.z
		var to: float = roof.end.x if along_x else roof.end.z
		var cuts: Array[Vector2] = []
		for gap: Vector3 in gaps:
			if int(gap.x) == edge:
				cuts.append(Vector2(gap.y - gap.z * 0.5, gap.y + gap.z * 0.5))
		cuts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var cursor: float = from
		for cut: Vector2 in cuts:
			_parapet_segment(roof, edge, cursor, cut.x, top)
			cursor = maxf(cursor, cut.y)
		_parapet_segment(roof, edge, cursor, to, top)


## 1–3 rekwizyty w narożnikach dachu (środek i środki krawędzi zostają wolne dla celów zleceń i strażników).
## Zwraca narożniki, które zostały wolne (do dźwigu).
func roof_props(roof: AABB, chance: float) -> Array[Vector2]:
	var free: Array[Vector2] = []
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		if rng.randf() > chance:
			free.append(corner)
			continue
		var kind: int = rng.randi() % 6
		match kind:
			0:
				_water_tower(roof, corner)
			1:
				_ac_units(roof, corner)
			2:
				_stair_exit(roof, corner)
			3:
				_pipes(roof, corner)
			4:
				_crates(roof, corner)
			_:
				_antenna(roof, corner)
	return free


## Dwuteownik wystający z dachu nad ulicę (punkt zaczepienia, wąska kładka).
func cantilever(base: Vector3, outward: Vector3, length: float) -> void:
	var a: Vector3 = base - outward * 1.5
	var b: Vector3 = base + outward * length
	builder.add_beam(a + Vector3.UP * 0.2, b + Vector3.UP * 0.2, Vector2(0.4, 0.4), steel)
	# Kabel zwisający z końca belki.
	var hang: float = rng.randf_range(3.0, 8.0)
	builder.add_beam(b, b + Vector3.DOWN * hang, Vector2(0.05, 0.05), cable, false, false)


## Zwisający kabel z `a` do `b` (tylko wygląd, bez kolizji — nie łapie haka i nie blokuje lotu).
func sagging_cable(a: Vector3, b: Vector3, sag: float) -> void:
	var segments: int = 8
	var prev: Vector3 = a
	for k: int in range(1, segments + 1):
		var t: float = float(k) / segments
		var p: Vector3 = a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		builder.add_beam(prev, p, Vector2(0.05, 0.05), cable, false, false)
		prev = p


## Dźwig wieżowy na dachu: maszt, wysięgnik nad ulicę, przeciwwaga i wisząca platforma.
func crane(base: Vector3, toward: Vector3) -> void:
	var dir := Vector3(toward.x, 0.0, toward.z).normalized()
	var mast_h: float = rng.randf_range(20.0, 28.0)
	builder.add_box(Transform3D(Basis.IDENTITY, base + Vector3.UP * mast_h * 0.5), Vector3(1.6, mast_h, 1.6),
			crane_paint)
	# Kratownica masztu (tylko wygląd).
	for level: int in int(mast_h / 3.0):
		var y: float = 1.5 + level * 3.0
		for s: float in [-1.0, 1.0]:
			builder.add_beam(base + Vector3(0.85 * s, y, -0.85), base + Vector3(-0.85 * s, y + 3.0, -0.85),
					Vector2(0.08, 0.08), crane_paint, false, false)
			builder.add_beam(base + Vector3(0.85 * s, y, 0.85), base + Vector3(-0.85 * s, y + 3.0, 0.85),
					Vector2(0.08, 0.08), crane_paint, false, false)
	var top: Vector3 = base + Vector3.UP * mast_h
	builder.add_box(Transform3D(Basis.IDENTITY, top + Vector3(0, 1.1, 0)), Vector3(2.2, 2.2, 2.2), crane_paint)
	var jib_len: float = rng.randf_range(24.0, 32.0)
	var jib_end: Vector3 = top + dir * jib_len + Vector3.UP * 2.6
	builder.add_beam(top + Vector3.UP * 2.6 - dir * 9.0, jib_end, Vector2(1.0, 1.2), crane_paint)
	builder.add_box(Transform3D(Basis.IDENTITY, top - dir * 8.0 + Vector3.UP * 1.4), Vector3(2.4, 2.0, 2.4),
			concrete)
	# Odciągi od szczytu do końców wysięgnika.
	var peak: Vector3 = top + Vector3.UP * 7.5
	builder.add_beam(top + Vector3.UP * 2.2, peak, Vector2(0.4, 0.4), crane_paint)
	builder.add_beam(peak, jib_end, Vector2(0.06, 0.06), cable, false, false)
	builder.add_beam(peak, top - dir * 9.0 + Vector3.UP * 2.6, Vector2(0.06, 0.06), cable, false, false)
	# Wisząca platforma (jak w A3): punkt zaczepienia i miejsce do lądowania.
	var hook_point: Vector3 = top + dir * jib_len * 0.7 + Vector3.UP * 2.0
	var drop: float = rng.randf_range(8.0, 14.0)
	var platform: Vector3 = hook_point + Vector3.DOWN * drop
	builder.add_beam(hook_point, platform + Vector3.UP * 1.2, Vector2(0.06, 0.06), cable, false, false)
	builder.add_box(Transform3D(Basis.IDENTITY, platform), Vector3(3.2, 0.3, 2.2), steel)
	for s: float in [-1.0, 1.0]:
		builder.add_box(Transform3D(Basis.IDENTITY, platform + Vector3(1.5 * s, 0.6, 0)), Vector3(0.1, 0.9, 2.2),
				metal)


# --- rekwizyty dachów --------------------------------------------------------------------------

## Środek strefy narożnika o połowie rozmiaru `half` (dosunięty do attyki).
func _corner_spot(roof: AABB, corner: Vector2, half: Vector2) -> Vector3:
	var center: Vector3 = roof.get_center()
	var hx: float = roof.size.x * 0.5 - EDGE_MARGIN - half.x
	var hz: float = roof.size.z * 0.5 - EDGE_MARGIN - half.y
	return Vector3(center.x + corner.x * hx, roof.end.y, center.z + corner.y * hz)


func _water_tower(roof: AABB, corner: Vector2) -> void:
	var p: Vector3 = _corner_spot(roof, corner, Vector2(1.6, 1.6))
	var legs: float = rng.randf_range(2.2, 3.2)
	for lx: float in [-1.1, 1.1]:
		for lz: float in [-1.1, 1.1]:
			builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(lx, legs * 0.5, lz)), Vector3(0.25, legs, 0.25),
					steel)
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(0, legs + 0.1, 0)), Vector3(3.0, 0.2, 3.0), steel)
	var tank_h: float = rng.randf_range(2.6, 3.6)
	builder.add_cylinder(Transform3D(Basis.IDENTITY, p + Vector3(0, legs + 0.2 + tank_h * 0.5, 0)), 1.5, tank_h,
			metal)
	builder.add_cylinder(Transform3D(Basis.IDENTITY, p + Vector3(0, legs + 0.3 + tank_h, 0)), 1.2, 0.3, steel, false)


func _ac_units(roof: AABB, corner: Vector2) -> void:
	var p: Vector3 = _corner_spot(roof, corner, Vector2(1.6, 0.6))
	var count: int = rng.randi_range(2, 3)
	for k: int in count:
		var x: float = (k - (count - 1) * 0.5) * 1.5
		builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(x, 0.55, 0)), Vector3(1.35, 1.1, 1.0), metal)
		builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(x, 0.6, -0.51 * corner.y)),
				Vector3(0.8, 0.8, 0.04), dark, false, false)


func _stair_exit(roof: AABB, corner: Vector2) -> void:
	var p: Vector3 = _corner_spot(roof, corner, Vector2(1.6, 1.8))
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(0, 1.4, 0)), Vector3(3.2, 2.8, 3.6), concrete)
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(0, 2.9, 0)), Vector3(3.5, 0.2, 3.9), metal)
	# Drzwi i lampa po stronie środka dachu.
	var face: float = -corner.x
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(1.61 * face, 1.05, 0)), Vector3(0.04, 2.1, 1.1), dark,
			false, false)
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(1.63 * face, 2.35, 0)), Vector3(0.08, 0.15, 0.4), lamp,
			false, false)


func _pipes(roof: AABB, corner: Vector2) -> void:
	var p: Vector3 = _corner_spot(roof, corner, Vector2(2.2, 0.6))
	for k: int in 2:
		var z: float = k * 0.7 - 0.35
		builder.add_beam(p + Vector3(-2.2, 0.45, z), p + Vector3(2.2, 0.45, z), Vector2(0.5, 0.5), steel)
		for x: float in [-1.6, 1.6]:
			builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(x, 0.1, z)), Vector3(0.2, 0.2, 0.6), metal,
					false)
	# Kolano rury w górę.
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(2.2, 1.0, -0.35)), Vector3(0.5, 1.6, 0.5), steel)


func _crates(roof: AABB, corner: Vector2) -> void:
	var p: Vector3 = _corner_spot(roof, corner, Vector2(1.4, 1.4))
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(-0.6, 0.6, -0.5)), Vector3(1.2, 1.2, 1.2), concrete)
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(0.6, 0.5, 0.3)), Vector3(1.1, 1.0, 1.4), steel)
	if rng.randf() < 0.5:
		builder.add_box(Transform3D(Basis(Vector3.UP, rng.randf() * 0.6), p + Vector3(-0.5, 1.6, -0.4)),
				Vector3(1.0, 0.8, 1.0), steel)


func _antenna(roof: AABB, corner: Vector2) -> void:
	var p: Vector3 = _corner_spot(roof, corner, Vector2(0.6, 0.6))
	var h: float = rng.randf_range(6.0, 14.0)
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(0, h * 0.5, 0)), Vector3(0.35, h, 0.35), metal)
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(0, 0.3, 0)), Vector3(1.2, 0.6, 1.2), steel)
	builder.add_box(Transform3D(Basis.IDENTITY, p + Vector3(0, h, 0)), Vector3(0.25, 0.25, 0.25), lamp, false, false)


func _parapet_segment(roof: AABB, edge: int, from: float, to: float, top: float) -> void:
	var length: float = to - from
	if length < 0.3:
		return
	var mid: float = (from + to) * 0.5
	var half: float = PARAPET_THICKNESS * 0.5
	var pos: Vector3
	var size: Vector3
	match edge:
		Edge.MIN_X:
			pos = Vector3(roof.position.x + half, top + PARAPET_HEIGHT * 0.5, mid)
			size = Vector3(PARAPET_THICKNESS, PARAPET_HEIGHT, length)
		Edge.MAX_X:
			pos = Vector3(roof.end.x - half, top + PARAPET_HEIGHT * 0.5, mid)
			size = Vector3(PARAPET_THICKNESS, PARAPET_HEIGHT, length)
		Edge.MIN_Z:
			pos = Vector3(mid, top + PARAPET_HEIGHT * 0.5, roof.position.z + half)
			size = Vector3(length, PARAPET_HEIGHT, PARAPET_THICKNESS)
		_:
			pos = Vector3(mid, top + PARAPET_HEIGHT * 0.5, roof.end.z - half)
			size = Vector3(length, PARAPET_HEIGHT, PARAPET_THICKNESS)
	builder.add_box(Transform3D(Basis.IDENTITY, pos), size, concrete)


func _plain(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat
