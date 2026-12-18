class_name DistrictKit
extends RefCounted
## Makiety pustych na razie dzielnic (`WorldPlan`, J1): proste bryły z kolizją w charakterze dzielnicy,
## żeby horyzont nie był pusty i dało się tam dolecieć: szklane wieże korporacji na północy, gęste
## średniej wysokości bloki neonów na północnym zachodzie, hale i kominy przemysłowej na wschodzie,
## stosy kontenerów w porcie, niskie budy slumsów. Pas wokół obwodnicy (`WorldPlan.OPEN_BAND`), odnogi
## wiaduktu i tor zostają wolne. Na brzegu mapy mur. Do wymiany, gdy dzielnica dostanie prawdziwy wygląd.
## Losowania z osobnego ziarna (`random_seed + 1515`): układ Pustostanów zostaje.

## Dzielnica → [krok działki (m), bok bryły min–max (m), wysokość min–max (m)].
const LOTS: Dictionary = {
	&"corporate": [64.0, Vector2(26.0, 38.0), Vector2(90.0, 210.0)],
	&"neon": [34.0, Vector2(18.0, 26.0), Vector2(22.0, 70.0)],
	&"industrial": [60.0, Vector2(28.0, 46.0), Vector2(10.0, 22.0)],
	&"port": [30.0, Vector2(12.0, 22.0), Vector2(3.0, 8.0)],
	&"slums": [16.0, Vector2(7.0, 12.0), Vector2(3.5, 10.0)],
}
## Mur na brzegu mapy: wysokość i grubość.
const WALL := Vector2(14.0, 3.0)

var builder: CityMeshBuilder
var style: CityStyle
var plan: WorldPlan
## Przeszkody (filary wiaduktów): makiety ich omijają.
var blockers: Array[AABB] = []
## Postawione bryły (testy, podgląd).
var placed: Array[AABB] = []


func _init(target: CityMeshBuilder, city_style: CityStyle, world: WorldPlan) -> void:
	builder = target
	style = city_style
	plan = world


func build(rng: RandomNumberGenerator) -> void:
	for district: Dictionary in plan.districts:
		var id: StringName = district["id"] as StringName
		if not LOTS.has(id):
			continue
		for rect: Rect2 in district["rects"] as Array:
			_fill(id, rect, rng)
	_edge_wall()


func _fill(id: StringName, rect: Rect2, rng: RandomNumberGenerator) -> void:
	var lot: Array = LOTS[id] as Array
	var step: float = lot[0] as float
	var side_range: Vector2 = lot[1] as Vector2
	var height_range: Vector2 = lot[2] as Vector2
	var free: float = plan.ring_outer() + WorldPlan.OPEN_BAND
	var x: float = rect.position.x + step * 0.5
	while x < rect.end.x:
		var z: float = rect.position.y + step * 0.5
		while z < rect.end.y:
			var center := Vector3(x + rng.randf_range(-0.12, 0.12) * step, 0.0, z + rng.randf_range(-0.12, 0.12) * step)
			var size := Vector3(rng.randf_range(side_range.x, side_range.y), rng.randf_range(height_range.x,
					height_range.y), rng.randf_range(side_range.x, side_range.y))
			z += step
			var reach: float = maxf(size.x, size.z) * 0.5
			if absf(center.x) < free and absf(center.z) < free:
				continue
			if absf(center.x) + reach > WorldPlan.HALF - WALL.y - 2.0 or absf(center.z) + reach > WorldPlan.HALF - WALL.y - 2.0:
				continue
			if plan.near_spur(center, WorldPlan.SPUR_WIDTH * 0.5 + reach + 6.0):
				continue
			if plan.near_rail(center, WorldPlan.RAIL_WIDTH * 0.5 + reach + 5.0):
				continue
			var box := AABB(center - Vector3(size.x, 0.0, size.z) * 0.5, size)
			var hit: bool = false
			for other: AABB in blockers:
				hit = hit or other.grow(2.0).intersects(box)
			if hit:
				continue
			_lot(id, box, rng)
		x += step


func _lot(id: StringName, box: AABB, rng: RandomNumberGenerator) -> void:
	var center: Vector3 = box.get_center()
	match id:
		&"corporate":
			builder.add_box(Transform3D(Basis.IDENTITY, center), box.size, style.pick(CityStyle.Facade.CORPORATE, rng))
			if rng.randf() < 0.5:
				# Wyższa, węższa część na szczycie.
				var top := Vector3(box.size.x * 0.6, box.size.y * 0.25, box.size.z * 0.6)
				builder.add_box(Transform3D(Basis.IDENTITY, Vector3(center.x, box.end.y + top.y * 0.5, center.z)), top,
						style.pick(CityStyle.Facade.CORPORATE, rng))
		&"neon":
			var kind: CityStyle.Facade = CityStyle.Facade.APARTMENT if rng.randf() < 0.6 else CityStyle.Facade.OFFICE
			builder.add_box(Transform3D(Basis.IDENTITY, center), box.size, style.pick(kind, rng))
			# Pionowe listwy neonu na dwóch narożnikach.
			for s: float in [-1.0, 1.0]:
				var edge := Vector3(center.x + s * box.size.x * 0.5, box.size.y * 0.55, center.z + box.size.z * 0.5)
				builder.add_box(Transform3D(Basis.IDENTITY, edge), Vector3(0.25, box.size.y * 0.7, 0.25),
						style.neon_cyan if rng.randf() < 0.5 else style.lamp_warm, false, false)
		&"industrial":
			builder.add_box(Transform3D(Basis.IDENTITY, center), box.size, style.corrugated)
			# Dach dwuspadowy jako płaska nadbudówka i czasem komin.
			builder.add_box(Transform3D(Basis.IDENTITY, Vector3(center.x, box.end.y + 1.0, center.z)),
					Vector3(box.size.x * 0.3, 2.0, box.size.z), style.corrugated)
			if rng.randf() < 0.4:
				var stack := Vector3(box.position.x + 4.0, 0.0, box.position.z + 4.0)
				var height: float = box.size.y + rng.randf_range(18.0, 34.0)
				builder.add_cylinder(Transform3D(Basis.IDENTITY, stack + Vector3.UP * height * 0.5), 1.8, height,
						style.shell)
		&"port":
			# Stos kontenerów 12 × 2,6 × 2,4 m.
			var rows: int = maxi(1, floori(box.size.z / 2.6))
			var levels: int = clampi(floori(box.size.y / 2.6), 1, 3)
			var yaw := Basis(Vector3.UP, PI * 0.5 if rng.randf() < 0.5 else 0.0)
			for r: int in rows:
				for l: int in levels - (r % 2):
					var at := Vector3(0.0, 1.3 + l * 2.6, (r - (rows - 1) * 0.5) * 2.6)
					builder.add_box(Transform3D(yaw, center + yaw * at), Vector3(12.0, 2.6, 2.4),
							style.outpost_container if (r + l) % 3 != 0 else style.crane_paint)
		_:
			builder.add_box(Transform3D(Basis(Vector3.UP, rng.randf_range(-0.2, 0.2)), center), box.size,
					style.shacks[rng.randi() % style.shacks.size()])
			if rng.randf() < 0.4:
				builder.add_box(Transform3D(Basis.IDENTITY, Vector3(center.x, box.end.y + 1.4, center.z)),
						Vector3(box.size.x * 0.6, 2.8, box.size.z * 0.6), style.shacks[rng.randi() % style.shacks.size()])
	placed.append(box)


## Mur dookoła mapy (z kolizją): nie da się z niej wyjść ani spaść z brzegu.
func _edge_wall() -> void:
	var h: float = WorldPlan.HALF
	for s: float in [-1.0, 1.0]:
		builder.add_box(Transform3D(Basis.IDENTITY, Vector3(s * (h - WALL.y * 0.5), WALL.x * 0.5, 0.0)),
				Vector3(WALL.y, WALL.x, h * 2.0), style.shell)
		builder.add_box(Transform3D(Basis.IDENTITY, Vector3(0.0, WALL.x * 0.5, s * (h - WALL.y * 0.5))),
				Vector3(h * 2.0 - WALL.y * 2.0, WALL.x, WALL.y), style.shell)
