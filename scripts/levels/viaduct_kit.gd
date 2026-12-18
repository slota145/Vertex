class_name ViaductKit
extends RefCounted
## Wiadukty wg `WorldPlan` (koncept J11), cała geometria przez `CityMeshBuilder`, bez losowań:
## - drogowy: obwodnica nad zewnętrzną połową ulicy obwodowej Pustostanów (płyta z asfaltem i pasami,
##   bariery betonowe, latarnie, rury pod spodem, filary z oczepem „młotkowym”) i odnogi do dzielnic
##   (prosto albo po przekątnej z narożnika), na końcu zjazd na ziemię i dalej droga po ziemi;
## - kolejowy: płyta z torem na podsypce, chodnik służbowy z kraty, żółte barierki (z kolizją), słupy
##   trakcji z przewodem, dźwigary z boku, filary betonowe i co trzeci stalowy z krzyżulcami;
## - bazar pod obwodnicą (`StreetKit.dress_spot`): stragany, budy i beczki za rzędem filarów,
##   girlandy żarówek między filarami.
## Wszystko ma kolizję (płyty, bariery, filary): da się chodzić, zaczepiać linki i stać pod spodem.

## Bariera: szerokość, wysokość. Filary obwodnicy: bok słupa, wysokość oczepu.
const BARRIER := Vector2(0.45, 1.0)
const PIER: float = 2.2
const CAP_HEIGHT: float = 1.6
## Odnogi: odstęp filarów (m) i najniższa płyta, pod którą jeszcze stoi filar.
const SPUR_PIER_STEP: float = 30.0
const MIN_PIER_HEIGHT: float = 3.5
## Pasy na jezdni wiaduktu: kreska, przerwa, szerokość linii.
const DASH: float = 3.0
const DASH_GAP: float = 4.5
const LINE: float = 0.15
## Latarnie na wiadukcie: wysokość słupa i wysięg ramienia.
const LAMP_HEIGHT: float = 6.5
const LAMP_REACH: float = 2.2
## Kolej: przesunięcie osi toru od osi płyty, rozstaw szyn, odstęp podkładów, filarów i słupów trakcji.
const TRACK_OFFSET: float = -1.4
const GAUGE: float = 1.44
## Główka szyny nad wierzchem płyty (pociąg stoi na tej wysokości).
const RAIL_TOP: float = 0.49
const SLEEPER_STEP: float = 1.2
const RAIL_PIER_STEP: float = 30.0
const MAST_STEP: float = 36.0
const WIRE_HEIGHT: float = 5.8
## Bazar: odstęp miejsc wzdłuż obwodnicy, tył miejsc tyle za zewnętrzną krawędzią płyty.
const BAZAAR_STEP: float = 5.2
const BAZAAR_BACK: float = 0.6
const BAZAAR_SPOTS: Array[StreetKit.Spot] = [StreetKit.Spot.STALL, StreetKit.Spot.STALL, StreetKit.Spot.STALL,
		StreetKit.Spot.SHACK, StreetKit.Spot.SHACK, StreetKit.Spot.SHACK, StreetKit.Spot.FIRE, StreetKit.Spot.EMPTY]

var builder: CityMeshBuilder
var style: CityStyle
var plan: WorldPlan
## Położenia filarów obwodnicy wzdłuż boku (od środka), takie same na każdym boku (bez narożników).
var ring_piers: Array[float] = []
## Obrysy filarów i płyt nisko nad ziemią (przeszkody dla wystroju i makiet).
var footprints: Array[AABB] = []


func _init(target: CityMeshBuilder, city_style: CityStyle, world: WorldPlan) -> void:
	builder = target
	style = city_style
	plan = world


## Filary obwodnicy w połowie komórek siatki (nigdy na skrzyżowaniu z aleją) i w narożnikach.
func set_ring_piers(streets: StreetPlan) -> void:
	ring_piers.clear()
	for r: int in streets.size:
		ring_piers.append((streets.line_pos(r) + streets.line_pos(r + 1)) * 0.5)


func build_road() -> void:
	_ring()
	for spur: Dictionary in plan.spurs:
		_spur(spur)


func build_rail() -> void:
	var points: PackedVector3Array = plan.rail_points()
	var track: PackedVector3Array = track_points(points)
	var deck_mid: float = WorldPlan.RAIL_DECK - WorldPlan.RAIL_THICKNESS * 0.5
	var half: float = WorldPlan.RAIL_WIDTH * 0.5
	var walked: float = 0.0
	var next_pier: float = RAIL_PIER_STEP * 0.5
	var next_mast: float = MAST_STEP * 0.5
	var pier_index: int = 0
	for k: int in points.size() - 1:
		var a: Vector3 = points[k]
		var b: Vector3 = points[k + 1]
		var dir: Vector3 = (b - a).normalized()
		var side: Vector3 = _side(dir)
		var length: float = a.distance_to(b)
		# Zakładka na łukach: kawałki pod kątem bez szczelin na zewnętrznej krawędzi.
		var lap: Vector3 = dir * 0.3
		builder.add_beam(a - lap + Vector3.DOWN * WorldPlan.RAIL_THICKNESS * 0.5,
				b + lap + Vector3.DOWN * WorldPlan.RAIL_THICKNESS * 0.5,
				Vector2(WorldPlan.RAIL_WIDTH, WorldPlan.RAIL_THICKNESS), style.concrete)
		# Dźwigary stalowe po bokach, podsypka, szyny, chodnik służbowy i barierki.
		for s: float in [-1.0, 1.0]:
			var off: Vector3 = side * s * (half - 0.25)
			builder.add_beam(a - lap + off + Vector3.DOWN * (WorldPlan.RAIL_THICKNESS + 0.45),
					b + lap + off + Vector3.DOWN * (WorldPlan.RAIL_THICKNESS + 0.45), Vector2(0.5, 0.9), style.steel,
					false)
			var rail: Vector3 = off + side * s * -0.15 + Vector3.UP * 1.1
			builder.add_beam(a - lap + rail, b + lap + rail, Vector2(0.07, 0.07), style.crane_paint)
			var mid: Vector3 = off + side * s * -0.15 + Vector3.UP * 0.55
			builder.add_beam(a - lap + mid, b + lap + mid, Vector2(0.05, 0.05), style.crane_paint)
		var ta: Vector3 = track[k]
		var tb: Vector3 = track[k + 1]
		builder.add_beam(ta - lap + Vector3.UP * 0.15, tb + lap + Vector3.UP * 0.15, Vector2(3.2, 0.3), style.ballast)
		for s: float in [-1.0, 1.0]:
			var r: Vector3 = side * s * GAUGE * 0.5 + Vector3.UP * 0.42
			builder.add_beam(ta - lap * 0.5 + r, tb + lap * 0.5 + r, Vector2(0.08, 0.14), style.metal, false)
		var walk_center: Vector3 = side * (half - 2.0) + Vector3.UP * 0.1
		builder.add_beam(a - lap + walk_center, b + lap + walk_center, Vector2(2.9, 0.2), style.grating)
		# Podkłady, filary i słupy trakcji co stały odstęp po długości toru.
		var t: float = fmod(walked, SLEEPER_STEP)
		t = SLEEPER_STEP - t if t > 0.0 else 0.0
		while t < length:
			var p: Vector3 = ta.lerp(tb, t / length) + Vector3.UP * 0.32
			builder.add_box(Transform3D(_basis(dir), p), Vector3(2.5, 0.12, 0.26), style.dark, false, false)
			if roundi((walked + t) / SLEEPER_STEP) % 2 == 0:
				# Słupki barierek co drugi podkład.
				var deck_p: Vector3 = a.lerp(b, t / length)
				for s: float in [-1.0, 1.0]:
					builder.add_box(Transform3D(_basis(dir), deck_p + side * s * (half - 0.4) + Vector3.UP * 0.55),
							Vector3(0.07, 1.1, 0.07), style.crane_paint, false, false)
			t += SLEEPER_STEP
		while next_pier < walked + length:
			var p: Vector3 = a.lerp(b, (next_pier - walked) / length)
			if not plan.near_spur(p, WorldPlan.SPUR_WIDTH * 0.5 + 3.0) and absf(p.x) < WorldPlan.HALF - 3.0 \
					and absf(p.z) < WorldPlan.HALF - 3.0:
				_rail_pier(Vector3(p.x, 0.0, p.z), dir, pier_index % 3 == 2)
				pier_index += 1
			next_pier += RAIL_PIER_STEP
		while next_mast < walked + length:
			_mast(a.lerp(b, (next_mast - walked) / length), dir)
			next_mast += MAST_STEP
		# Przewód jezdny nad osią toru (bez kolizji).
		var wire := Vector3.UP * WIRE_HEIGHT
		builder.add_beam(ta + wire, tb + wire, Vector2(0.03, 0.03), style.cable, false, false)
		walked += length


## Oś toru: punkty osi płyty przesunięte w bok o `TRACK_OFFSET` (na łuku po średniej normalnej).
static func track_points(points: PackedVector3Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	for k: int in points.size():
		var dir := Vector3.ZERO
		if k > 0:
			dir += (points[k] - points[k - 1]).normalized()
		if k < points.size() - 1:
			dir += (points[k + 1] - points[k]).normalized()
		result.append(points[k] + _side(dir.normalized()) * TRACK_OFFSET)
	return result


## Bazar pod obwodnicą: miejsca za rzędem filarów przodem do ulicy obwodowej, girlandy między filarami.
func dress_bazaar(street: StreetKit) -> void:
	var back: float = plan.ring_outer() + BAZAAR_BACK
	var pier_line: float = (plan.ring_inner() + plan.ring_outer()) * 0.5
	for side: int in 4:
		var normal: Vector3 = _ring_normal(side)
		var along: Vector3 = Vector3(normal.z, 0.0, -normal.x)
		var u: float = -plan.ring_inner() + 4.0
		var previous: StreetKit.Spot = StreetKit.Spot.EMPTY
		while u < plan.ring_inner() - 4.0:
			var origin: Vector3 = normal * back + along * u + Vector3.UP * RoadKit.CURB
			u += BAZAAR_STEP
			if plan.near_spur(origin, WorldPlan.SPUR_WIDTH * 0.5 + 3.5):
				previous = StreetKit.Spot.EMPTY
				continue
			var h: int = CityStyle.spot_mix(Vector3(origin.x, 0.7, origin.z))
			var spot: StreetKit.Spot = BAZAAR_SPOTS[h % BAZAAR_SPOTS.size()]
			if spot == previous and spot != StreetKit.Spot.STALL:
				spot = StreetKit.Spot.STALL if spot != StreetKit.Spot.STALL else StreetKit.Spot.SHACK
			previous = spot
			street.dress_spot(origin, -normal, spot, h)
		# Girlandy między filarami pod płytą (bez przerw nad odnogami: filary stoją i tam).
		var y: float = WorldPlan.ROAD_DECK - WorldPlan.ROAD_THICKNESS - CAP_HEIGHT - 0.4
		for k: int in ring_piers.size() - 1:
			var a: Vector3 = normal * (pier_line + 1.4) + along * (ring_piers[k] + PIER * 0.6) + Vector3.UP * y
			var b: Vector3 = normal * (pier_line + 1.4) + along * (ring_piers[k + 1] - PIER * 0.6) + Vector3.UP * y
			street.festoon(a, b, 1.6, 1.1)
			if k % 2 == 0:
				street.light((a + b) * 0.5 + Vector3.DOWN * 1.8, StreetKit.LIGHT_COLOR, 2.2, 16.0)


# --- obwodnica -------------------------------------------------------------------------------------

func _ring() -> void:
	var inner: float = plan.ring_inner()
	var outer: float = plan.ring_outer()
	var mid: float = (inner + outer) * 0.5
	var deck_y: float = WorldPlan.ROAD_DECK - WorldPlan.ROAD_THICKNESS * 0.5
	for side: int in 4:
		var normal: Vector3 = _ring_normal(side)
		var along: Vector3 = Vector3(normal.z, 0.0, -normal.x)
		# Płyty boków N i S przez całą długość (z narożnikami), W i E między nimi.
		var reach: float = outer if side % 2 == 0 else inner
		var center: Vector3 = normal * mid + Vector3.UP * deck_y
		builder.add_box(Transform3D(_basis(along), center), Vector3(WorldPlan.RING_WIDTH, WorldPlan.ROAD_THICKNESS,
				reach * 2.0), style.asphalt)
		_pipes(normal * (inner + 2.5), along, reach)
		var top: float = WorldPlan.ROAD_DECK
		# Pasy (do narożników): podwójna żółta w osi, przerywane między pasami ruchu, krawędziowe przy barierach.
		var lanes: float = WorldPlan.RING_WIDTH * 0.25
		_paint_run(normal * (mid + 0.13) + Vector3.UP * top, along, inner, 0.12, style.paint_yellow, false)
		_paint_run(normal * (mid - 0.13) + Vector3.UP * top, along, inner, 0.12, style.paint_yellow, false)
		for s: float in [-1.0, 1.0]:
			_paint_run(normal * (mid + s * lanes) + Vector3.UP * top, along, inner, LINE, style.paint_white, true)
			_paint_run(normal * (mid + s * (WorldPlan.RING_WIDTH * 0.5 - 1.0)) + Vector3.UP * top, along, inner, LINE,
					style.paint_white, false)
		# Bariery: wewnętrzna między narożnikami, zewnętrzna przez narożniki z przerwami na odnogi.
		_barrier_run(normal * (inner + BARRIER.x * 0.5), along, -inner, inner, [])
		var cuts: Array[Vector2] = _spur_cuts(normal, along)
		_barrier_run(normal * (outer - BARRIER.x * 0.5), along, -outer, outer, cuts)
		for u: float in ring_piers:
			_ring_pier(normal * mid + along * u, along)
			var cut_here: bool = false
			for cut: Vector2 in cuts:
				cut_here = cut_here or (u > cut.x - 1.0 and u < cut.y + 1.0)
			if not cut_here:
				_road_lamp(normal * (outer - BARRIER.x * 0.5) + along * u, -normal)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_ring_pier(plan.ring_corner(sx, sz), Vector3.RIGHT)


## Przerwy w zewnętrznej barierze boku (`normal`) pod odnogi: [od, do] wzdłuż `along`.
func _spur_cuts(normal: Vector3, along: Vector3) -> Array[Vector2]:
	var cuts: Array[Vector2] = []
	var outer: float = plan.ring_outer()
	for spur: Dictionary in plan.spurs:
		var dir: Vector3 = spur["dir"] as Vector3
		var start: Vector3 = spur["start"] as Vector3
		if dir.dot(normal) > 0.99:
			var u: float = start.dot(along)
			cuts.append(Vector2(u - WorldPlan.SPUR_WIDTH * 0.5, u + WorldPlan.SPUR_WIDTH * 0.5))
		elif dir.dot(normal) > 0.5:
			# Przekątna z narożnika: przy rogu po stronie odnogi.
			var corner: float = signf(dir.dot(along)) * outer
			var span: float = WorldPlan.SPUR_WIDTH * 0.5 * sqrt(2.0) + 2.5
			cuts.append(Vector2(minf(corner, corner - signf(corner) * span), maxf(corner, corner - signf(corner) * span)))
	return cuts


func _ring_pier(center: Vector3, along: Vector3) -> void:
	var cap_top: float = WorldPlan.ROAD_DECK - WorldPlan.ROAD_THICKNESS
	_pier(center, along, cap_top, WorldPlan.RING_WIDTH - 2.0)


## Filar ze słupem `PIER` i oczepem szerokości `cap_width` w poprzek `along`, oczep pod `cap_top`.
func _pier(center: Vector3, along: Vector3, cap_top: float, cap_width: float) -> void:
	var column: float = cap_top - CAP_HEIGHT
	var basis: Basis = _basis(along)
	builder.add_box(Transform3D(basis, Vector3(center.x, column * 0.5, center.z)), Vector3(PIER, column, PIER),
			style.shell)
	builder.add_box(Transform3D(basis, Vector3(center.x, cap_top - CAP_HEIGHT * 0.5, center.z)),
			Vector3(cap_width, CAP_HEIGHT, PIER + 0.4), style.shell)
	# Skos pod oczepem (wygląd młotka), bez kolizji.
	builder.add_box(Transform3D(basis, Vector3(center.x, cap_top - CAP_HEIGHT - 0.4, center.z)),
			Vector3(PIER + 1.6, 0.8, PIER + 0.2), style.shell, false)
	footprints.append(AABB(Vector3(center.x - PIER, 0.0, center.z - PIER), Vector3(PIER * 2.0, cap_top, PIER * 2.0)))
	if CityStyle.spot_mix(Vector3(center.x, 1.0, center.z)) % 3 == 0:
		var out: Vector3 = _side(along)
		builder.add_quad(center + out * (PIER * 0.5 + CityStyle.DECAL) + Vector3.UP * 2.2, -along, Vector3.UP,
				Vector2(2.0, 2.0), style.graffiti, CityStyle.atlas_cell(CityStyle.GRAFFITI_TAG, CityStyle.GRAFFITI_CELLS))


## Dwie rury pod płytą wzdłuż `along` (od −`reach` do `reach`), na wspornikach co 6 m.
func _pipes(origin: Vector3, along: Vector3, reach: float) -> void:
	var y: float = WorldPlan.ROAD_DECK - WorldPlan.ROAD_THICKNESS - 0.45
	var across: Vector3 = _side(along)
	# Walec ma oś Y: Y = wzdłuż, X = w poprzek (poziomo), Z = pion.
	var basis := Basis(across, along, across.cross(along))
	for k: int in 2:
		var at: Vector3 = origin + across * float(k) * 0.8 + Vector3.UP * (y - float(k) * 0.15)
		builder.add_cylinder(Transform3D(basis, at), 0.28 - k * 0.08, reach * 2.0, style.steel, false)
	var u: float = -reach + 3.0
	while u < reach:
		var p: Vector3 = origin + along * u + Vector3.UP * (y + 0.1)
		builder.add_box(Transform3D(_basis(along), p + across * 0.4), Vector3(1.6, 0.12, 0.12), style.metal,
				false, false)
		u += 6.0


## Latarnia przy barierze: słup, ramię nad jezdnią (`toward`) i świecący klosz.
func _road_lamp(base: Vector3, toward: Vector3) -> void:
	var foot: Vector3 = base + Vector3.UP * (WorldPlan.ROAD_DECK + BARRIER.y)
	builder.add_cylinder(Transform3D(Basis.IDENTITY, foot + Vector3.UP * LAMP_HEIGHT * 0.5), 0.1, LAMP_HEIGHT,
			style.metal, true)
	var top: Vector3 = foot + Vector3.UP * (LAMP_HEIGHT - 0.1)
	var tip: Vector3 = top + toward * LAMP_REACH + Vector3.UP * 0.25
	builder.add_beam(top, tip, Vector2(0.09, 0.09), style.metal, false, false)
	builder.add_box(Transform3D(_basis(Vector3(toward.z, 0.0, -toward.x)), tip + toward * 0.3 + Vector3.DOWN * 0.04),
			Vector3(0.9, 0.12, 0.36), style.dark, false, false)
	builder.add_box(Transform3D(_basis(Vector3(toward.z, 0.0, -toward.x)), tip + toward * 0.3 + Vector3.DOWN * 0.11),
			Vector3(0.66, 0.02, 0.26), style.street_lamp, false, false)


# --- odnogi ----------------------------------------------------------------------------------------

func _spur(spur: Dictionary) -> void:
	var pts: Array[Vector3] = plan.spur_points(spur)
	var start: Vector3 = pts[0]
	var top: Vector3 = pts[1]
	var foot: Vector3 = pts[2]
	var dir: Vector3 = spur["dir"] as Vector3
	var side: Vector3 = _side(dir)
	var w: float = WorldPlan.SPUR_WIDTH
	var t: float = WorldPlan.ROAD_THICKNESS
	var high: float = WorldPlan.ROAD_DECK
	var low: float = RoadKit.CURB
	var deck_a: Vector3 = start + Vector3.UP * (high - t * 0.5)
	var deck_b: Vector3 = top + Vector3.UP * (high - t * 0.5)
	builder.add_beam(deck_a, deck_b, Vector2(w, t), style.asphalt)
	# Zjazd: płyta pochylona tak, że wierzch idzie od `high` przy końcu wiaduktu do `low` przy stopie.
	var ramp_top_a: Vector3 = top + Vector3.UP * high
	var ramp_top_b: Vector3 = foot + Vector3.UP * low
	var slope: Vector3 = (ramp_top_b - ramp_top_a).normalized()
	var normal: Vector3 = slope.cross(side).normalized()
	if normal.y < 0.0:
		normal = -normal
	builder.add_beam(ramp_top_a - normal * t * 0.5, ramp_top_b - normal * t * 0.5, Vector2(w, t), style.asphalt)
	# Narożnik obwodnicy przy odnodze po przekątnej: dwa trójkąty między płytą odnogi a krawędziami obwodnicy.
	if absf(dir.x) > 0.1 and absf(dir.z) > 0.1:
		var c := Vector2(signf(dir.x) * plan.ring_outer(), signf(dir.z) * plan.ring_outer())
		var n := Vector2(side.x, side.z) * w * 0.5
		var cut: float = w * 0.5 * sqrt(2.0)
		var on_x := Vector2(c.x - signf(dir.x) * cut, c.y)
		var on_z := Vector2(c.x, c.y - signf(dir.z) * cut)
		for on_edge: Vector2 in [on_x, on_z]:
			# Tylny róg płyty odnogi bliżej tego punktu krawędzi obwodnicy.
			var back: Vector2 = c + n if (c + n).distance_to(on_edge) < (c - n).distance_to(on_edge) else c - n
			builder.add_prism(PackedVector2Array([on_edge, c, back]), high - t, high, style.asphalt)
		# Bariery odnogi zaczynają się na krawędzi obwodnicy (przy trójkątach).
		start -= dir * w * 0.5
	_paint_run((pts[0] + top) * 0.5 + Vector3.UP * high, dir, pts[0].distance_to(top) * 0.5, 0.12,
			style.paint_yellow, false)
	for s: float in [-1.0, 1.0]:
		var off: Vector3 = side * s * (w * 0.5 - BARRIER.x * 0.5)
		_barrier_beam(start + off + Vector3.UP * high, top + off + Vector3.UP * high)
		_barrier_beam(ramp_top_a + off, ramp_top_b + off)
		_paint_slope(ramp_top_a + side * s * w * 0.25, ramp_top_b + side * s * w * 0.25, side, true)
	_paint_slope(ramp_top_a, ramp_top_b, side, false)
	# Filary pod częścią nad ziemią i pod zjazdem, dopóki jest pod nim dość miejsca.
	var length: float = pts[0].distance_to(foot)
	var d: float = SPUR_PIER_STEP
	while d < length:
		var h: float = plan.spur_height(spur, d)
		if h - t < MIN_PIER_HEIGHT:
			break
		var at: Vector3 = pts[0] + dir * d
		_spur_pier(at, dir, h - t)
		d += SPUR_PIER_STEP
	# Droga po ziemi od stopy zjazdu do brzegu mapy (sam wygląd: plac ma kolizję).
	var edge: float = _to_edge(foot, dir)
	var road_end: Vector3 = foot + dir * edge
	builder.add_box(Transform3D(_basis(dir), (foot + road_end) * 0.5 + Vector3.UP * (low + 0.01)),
			Vector3(w - 1.0, 0.02, edge), style.asphalt, false, false)
	_paint_run((foot + road_end) * 0.5 + Vector3.UP * (low + 0.025), dir, edge * 0.5, LINE, style.paint_white, true)
	for s: float in [-1.0, 1.0]:
		_paint_run((foot + road_end) * 0.5 + side * s * (w * 0.5 - 1.2) + Vector3.UP * (low + 0.025), dir, edge * 0.5,
				LINE, style.paint_white, false)
	footprints.append(_flat_box(pts[0], foot, w))


func _spur_pier(at: Vector3, dir: Vector3, cap_top: float) -> void:
	var column: float = cap_top - CAP_HEIGHT
	var basis: Basis = _basis(dir)
	builder.add_box(Transform3D(basis, Vector3(at.x, column * 0.5, at.z)), Vector3(PIER * 0.85, column, PIER * 0.85),
			style.shell)
	builder.add_box(Transform3D(basis, Vector3(at.x, cap_top - CAP_HEIGHT * 0.5, at.z)),
			Vector3(WorldPlan.SPUR_WIDTH - 1.5, CAP_HEIGHT, PIER), style.shell)
	footprints.append(AABB(Vector3(at.x - PIER, 0.0, at.z - PIER), Vector3(PIER * 2.0, cap_top, PIER * 2.0)))


## Odległość od `from` w kierunku `dir` do brzegu mapy.
func _to_edge(from: Vector3, dir: Vector3) -> float:
	var best: float = INF
	if absf(dir.x) > 0.01:
		best = minf(best, (signf(dir.x) * WorldPlan.HALF - from.x) / dir.x)
	if absf(dir.z) > 0.01:
		best = minf(best, (signf(dir.z) * WorldPlan.HALF - from.z) / dir.z)
	return maxf(0.0, best)


# --- kolej -----------------------------------------------------------------------------------------

## Filar wiaduktu kolejowego: betonowy słup z oczepem albo stalowa rama z krzyżulcami (J11).
func _rail_pier(at: Vector3, dir: Vector3, steel_frame: bool) -> void:
	var cap_top: float = WorldPlan.RAIL_DECK - WorldPlan.RAIL_THICKNESS - 0.9
	var basis: Basis = _basis(dir)
	var side: Vector3 = _side(dir)
	if steel_frame:
		var spread: float = WorldPlan.RAIL_WIDTH * 0.5 - 0.6
		for s: float in [-1.0, 1.0]:
			var leg: Vector3 = at + side * s * spread
			builder.add_box(Transform3D(basis, leg + Vector3.UP * cap_top * 0.5), Vector3(0.9, cap_top, 1.2),
					style.steel)
		var y: float = 0.0
		var step: float = cap_top / 3.0
		for k: int in 3:
			var a: Vector3 = at - side * spread + Vector3.UP * y
			var b: Vector3 = at + side * spread + Vector3.UP * (y + step)
			builder.add_beam(a, b, Vector2(0.3, 0.3), style.steel, false)
			builder.add_beam(a + side * spread * 2.0, b - side * spread * 2.0, Vector2(0.3, 0.3), style.steel, false)
			builder.add_beam(at - side * spread + Vector3.UP * (y + step), at + side * spread + Vector3.UP * (y + step),
					Vector2(0.4, 0.5), style.steel, false)
			y += step
	else:
		builder.add_box(Transform3D(basis, at + Vector3.UP * (cap_top - CAP_HEIGHT) * 0.5),
				Vector3(2.6, cap_top - CAP_HEIGHT, 2.6), style.shell)
		builder.add_box(Transform3D(basis, at + Vector3.UP * (cap_top - CAP_HEIGHT * 0.5)),
				Vector3(WorldPlan.RAIL_WIDTH - 0.6, CAP_HEIGHT, 3.0), style.shell)
	# Łożyska między oczepem a płytą.
	builder.add_box(Transform3D(basis, at + Vector3.UP * (cap_top + 0.45)), Vector3(WorldPlan.RAIL_WIDTH - 1.0, 0.9, 1.4),
			style.steel)
	footprints.append(AABB(at - Vector3(WorldPlan.RAIL_WIDTH * 0.5, 0.0, WorldPlan.RAIL_WIDTH * 0.5),
			Vector3(WorldPlan.RAIL_WIDTH, cap_top, WorldPlan.RAIL_WIDTH)))


## Słup trakcji przy krawędzi od strony toru, ramię nad tor, czerwona lampka na szczycie.
func _mast(at: Vector3, dir: Vector3) -> void:
	var side: Vector3 = _side(dir)
	var foot: Vector3 = at + side * -(WorldPlan.RAIL_WIDTH * 0.5 - 0.55)
	var height: float = WIRE_HEIGHT + 1.4
	builder.add_box(Transform3D(_basis(dir), foot + Vector3.UP * height * 0.5), Vector3(0.3, height, 0.3), style.metal)
	var arm_end: Vector3 = at + side * TRACK_OFFSET + Vector3.UP * (WIRE_HEIGHT + 0.6)
	builder.add_beam(foot + Vector3.UP * (WIRE_HEIGHT + 0.6), arm_end + side * 0.6, Vector2(0.14, 0.14), style.metal,
			false, false)
	builder.add_beam(arm_end, arm_end + Vector3.DOWN * 0.6, Vector2(0.05, 0.05), style.metal, false, false)
	builder.add_box(Transform3D(Basis.IDENTITY, foot + Vector3.UP * (height + 0.1)), Vector3(0.16, 0.16, 0.16),
			style.lamp_red, false, false)


# --- pomocnicze ------------------------------------------------------------------------------------

## Bariera betonowa wzdłuż `along` od `u0` do `u1` (punkt `origin` w osi), pomijając przedziały `cuts`.
func _barrier_run(origin: Vector3, along: Vector3, u0: float, u1: float, cuts: Array[Vector2]) -> void:
	var spans: Array[Vector2] = [Vector2(u0, u1)]
	for cut: Vector2 in cuts:
		var next: Array[Vector2] = []
		for span: Vector2 in spans:
			if cut.y <= span.x or cut.x >= span.y:
				next.append(span)
				continue
			if cut.x > span.x:
				next.append(Vector2(span.x, cut.x))
			if cut.y < span.y:
				next.append(Vector2(cut.y, span.y))
		spans = next
	for span: Vector2 in spans:
		if span.y - span.x < 0.5:
			continue
		var a: Vector3 = origin + along * span.x + Vector3.UP * WorldPlan.ROAD_DECK
		var b: Vector3 = origin + along * span.y + Vector3.UP * WorldPlan.ROAD_DECK
		_barrier_beam(a, b)


## Bariera od `a` do `b` (punkty na wierzchu jezdni): betonowy blok i metalowa poręcz.
func _barrier_beam(a: Vector3, b: Vector3) -> void:
	var up := Vector3.UP * BARRIER.y * 0.5
	builder.add_beam(a + up, b + up, BARRIER, style.concrete)
	builder.add_beam(a + up * 2.0 + Vector3.UP * 0.12, b + up * 2.0 + Vector3.UP * 0.12, Vector2(0.12, 0.1), style.metal,
			false, false)


## Linia farby na płaskiej jezdni: środek, kierunek, pół długości.
func _paint_run(center: Vector3, along: Vector3, reach: float, width: float, mat: Material, dashed: bool) -> void:
	var lift := Vector3.UP * RoadKit.PAINT_Y
	if not dashed:
		_paint(center + lift, along, reach * 2.0, width, mat)
		return
	var u: float = -reach + DASH_GAP * 0.5
	while u + DASH < reach:
		_paint(center + along * (u + DASH * 0.5) + lift, along, DASH, width, mat)
		u += DASH + DASH_GAP


## Linia na zjeździe (od `a` do `b` po wierzchu): przerywana albo ciągła (żółta w osi).
func _paint_slope(a: Vector3, b: Vector3, side: Vector3, dashed: bool) -> void:
	var dir: Vector3 = (b - a).normalized()
	var up: Vector3 = dir.cross(side).normalized()
	if up.y < 0.0:
		up = -up
	var lift: Vector3 = up * RoadKit.PAINT_Y
	var length: float = a.distance_to(b)
	var mat: Material = style.paint_white if dashed else style.paint_yellow
	if not dashed:
		builder.add_quad((a + b) * 0.5 + lift, dir, side if dir.cross(side).dot(up) > 0.0 else -side,
				Vector2(length, 0.12), mat, Rect2(0.0, 0.0, length / RoadKit.PAINT_TILE, 0.03))
		return
	var u: float = DASH_GAP * 0.5
	while u + DASH < length:
		builder.add_quad(a + dir * (u + DASH * 0.5) + lift, dir, side if dir.cross(side).dot(up) > 0.0 else -side,
				Vector2(DASH, LINE), mat, Rect2(float(int(u) % 7) * 0.13, 0.0, DASH / RoadKit.PAINT_TILE, 0.04))
		u += DASH + DASH_GAP


func _paint(center: Vector3, dir: Vector3, length: float, width: float, mat: Material) -> void:
	var h: int = CityStyle.spot_mix(center)
	var uv := Rect2(float(h % 97) / 97.0, float((h >> 8) % 89) / 89.0, length / RoadKit.PAINT_TILE,
			width / RoadKit.PAINT_TILE)
	builder.add_quad(center, dir, Vector3.UP.cross(dir), Vector2(length, width), mat, uv)


## Zewnętrzna normalna boku obwodnicy: 0 = N (−z), 1 = E, 2 = S, 3 = W.
static func _ring_normal(side: int) -> Vector3:
	return [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT][side] as Vector3


## Poziomy wektor w prawo od kierunku `dir`.
static func _side(dir: Vector3) -> Vector3:
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	return Vector3(-flat.z, 0.0, flat.x)


## Baza z osią z wzdłuż `dir` (poziomo): pudła „długością” w kierunku `dir`.
static func _basis(dir: Vector3) -> Basis:
	var fwd := Vector3(dir.x, 0.0, dir.z).normalized()
	var right: Vector3 = Vector3.UP.cross(fwd).normalized()
	return Basis(right, Vector3.UP, fwd)


## Płaski obrys pasa od `a` do `b` szerokości `w` (AABB osi świata).
static func _flat_box(a: Vector3, b: Vector3, w: float) -> AABB:
	var lo: Vector3 = a.min(b) - Vector3(w, 0.0, w) * 0.5
	var hi: Vector3 = a.max(b) + Vector3(w, 0.0, w) * 0.5
	return AABB(Vector3(lo.x, 0.0, lo.z), Vector3(hi.x - lo.x, WorldPlan.ROAD_DECK, hi.z - lo.z))
