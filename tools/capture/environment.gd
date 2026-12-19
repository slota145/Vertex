extends Node
## Zrzuty otoczenia do porównań z konceptami (baza G1/G2, dachy A3/F4, wnętrza, ulica, panorama A1).
## Wrogowie stoją, HUD jest ukryty, broń widać tylko w widokach z perspektywy gracza.
## Użycie (Forward+ wymaga Vulkana; w kontenerze działa programowy lavapipe):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver vulkan --resolution 1280x720 \
##       res://tools/capture/environment.tscn -- --out=/katalog [--views=base_hall,roof,...]
## Bez Vulkana: --rendering-driver opengl3 (renderer Compatibility, bez SSAO/SSIL/mgły objętościowej).

const VIEWS: Array[String] = ["base_hall", "base_mezz", "base_gate", "base_outside", "roof", "roof_sun", "room",
		"tunnel", "street", "canyon", "alley", "yard", "overview", "overview_sun", "plan", "plan_base", "outpost", "outpost_roof", "containers",
		"world", "viaduct", "bazaar", "train", "deck", "junction", "slums", "upper", "upper_aerial", "upper_plan", "lift"]
const SUN_DIR := Vector3(0.95, 0.0, 0.31)

var _out: String = "user://"
var _level: GrayboxCity
var _player: Player


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var views: Array[String] = VIEWS.duplicate()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
		elif arg.begins_with("--views="):
			views.clear()
			for view: String in arg.substr(8).split(",", false):
				views.append(view)
	Inventory.autosave = false
	Inventory.reset()
	_level = (load("res://scenes/levels/graybox_city.tscn") as PackedScene).instantiate() as GrayboxCity
	add_child(_level)
	_player = _level.get_node("%Player") as Player
	(_level.get_node("UI") as CanvasLayer).visible = false
	await _physics_frames(10)
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	for view: String in views:
		if has_method("_view_" + view):
			await call("_view_" + view)
		else:
			push_warning("Nieznany widok: " + view)
	get_tree().quit()


# --- baza ----------------------------------------------------------------------------------------

func _base() -> Dictionary:
	var kit := _level.get("_base_kit") as BaseKit
	var inward: Vector3 = kit.hall_center - kit.gate_point
	inward.y = 0.0
	var depth: float = inward.length() * 2.0
	inward = inward.normalized()
	var side: Vector3 = Vector3.UP.cross(inward)
	var width: float = absf(kit.hall_size.dot(side.abs())) + 2.0 * BaseKit.WALL
	return {"gate": kit.gate_point, "in": inward, "side": side, "w": width, "d": depth}


func _view_base_hall() -> void:
	var b: Dictionary = _base()
	var gate: Vector3 = b["gate"] as Vector3
	var inward: Vector3 = b["in"] as Vector3
	var side: Vector3 = b["side"] as Vector3
	await _stand(gate + inward * 7.5 - side * 1.0,
			gate + inward * (b["d"] as float) * 0.8 + side * (b["w"] as float) * 0.1 + Vector3.UP * 2.8, true)
	await _shot("base_hall")


func _view_base_mezz() -> void:
	var b: Dictionary = _base()
	var gate: Vector3 = b["gate"] as Vector3
	var inward: Vector3 = b["in"] as Vector3
	var side: Vector3 = b["side"] as Vector3
	var depth: float = b["d"] as float
	var spot: Vector3 = gate + inward * (depth - BaseKit.WALL - 2.6) - side * (b["w"] as float) * 0.22 \
			+ Vector3.UP * BaseKit.MEZZANINE_HEIGHT
	await _stand(spot, gate + inward * depth * 0.3 + side * (b["w"] as float) * 0.15 + Vector3.UP * 0.5, false)
	await _shot("base_mezz")


func _view_base_gate() -> void:
	var base_pos: Vector3 = (_base()["gate"] as Vector3)
	for walkway: Dictionary in _level.walkways:
		if walkway["kind"] != "door" or (walkway["to_box"] as AABB).get_center().distance_to(base_pos) > 40.0:
			continue
		var start: Vector3 = walkway["start"] as Vector3
		var end: Vector3 = walkway["end"] as Vector3
		var dir := Vector3(end.x - start.x, 0.0, end.z - start.z).normalized()
		await _stand(start - dir * 3.0, end + Vector3.UP * 2.5, true)
		await _shot("base_gate")
		return


func _view_base_outside() -> void:
	var b: Dictionary = _base()
	var gate: Vector3 = b["gate"] as Vector3
	var inward: Vector3 = b["in"] as Vector3
	var side: Vector3 = b["side"] as Vector3
	await _fly(gate - inward * 34.0 + side * 22.0 + Vector3.UP * 14.0, gate + inward * (b["d"] as float) * 0.5)
	await _shot("base_outside")


# --- dachy ---------------------------------------------------------------------------------------

func _roof_walkway() -> Dictionary:
	var base_pos: Vector3 = _base()["gate"] as Vector3
	var best: Dictionary = {}
	for walkway: Dictionary in _level.walkways:
		if walkway["kind"] != "roof" or (walkway["start"] as Vector3).distance_to(base_pos) > 110.0:
			continue
		if best.is_empty() or (walkway["start"] as Vector3).distance_to((walkway["end"] as Vector3)) \
				> (best["start"] as Vector3).distance_to(best["end"] as Vector3):
			best = walkway
	return best


func _view_roof() -> void:
	var walkway: Dictionary = _roof_walkway()
	if walkway.is_empty():
		return
	var start: Vector3 = walkway["start"] as Vector3
	var end: Vector3 = walkway["end"] as Vector3
	var dir := Vector3(end.x - start.x, 0.0, end.z - start.z).normalized()
	var from_y: float = walkway["from_y"] as float
	var spot := Vector3(start.x, from_y, start.z) - dir * 5.0
	await _stand(spot, end + Vector3.UP * 4.0, true)
	await _shot("roof")


func _view_roof_sun() -> void:
	var walkway: Dictionary = _roof_walkway()
	if walkway.is_empty():
		return
	var start: Vector3 = walkway["start"] as Vector3
	var end: Vector3 = walkway["end"] as Vector3
	var dir := Vector3(end.x - start.x, 0.0, end.z - start.z).normalized()
	var spot := Vector3(start.x, walkway["from_y"] as float, start.z) - dir * 5.0
	await _stand(spot, spot + SUN_DIR * 100.0 + Vector3.UP * 12.0, true)
	await _shot("roof_sun")


# --- wnętrza -------------------------------------------------------------------------------------

## Najbliższy bazie blok z piętrem danego rodzaju: [blok, piętro].
func _floor_of(kind: InteriorFloor.Kind) -> Array:
	var base_pos: Vector3 = _base()["gate"] as Vector3
	var best: Array = []
	var best_d: float = INF
	var blocks: Array[CityBlock] = _level.get("_blocks") as Array[CityBlock]
	for index: int in blocks.size():
		if index == (_level.get("_base_block") as int):
			continue
		var block: CityBlock = blocks[index]
		for storey: InteriorFloor in block.floors:
			var d: float = block.mass.get_center().distance_to(base_pos)
			if storey.kind == kind and d < best_d and block.mass.size.x > 20.0 and block.mass.size.z > 20.0:
				best = [block, storey]
				best_d = d
	return best


func _view_room() -> void:
	var found: Array = _floor_of(InteriorFloor.Kind.ROOM)
	if found.is_empty():
		return
	var box: AABB = (found[0] as CityBlock).mass
	var storey: InteriorFloor = found[1] as InteriorFloor
	var x: float = box.position.x + InteriorKit.WALL + 2.5
	await _stand(Vector3(x, storey.y, box.get_center().z - box.size.z * 0.15),
			Vector3(box.position.x + InteriorKit.WALL + 0.6, storey.y + 1.8, box.end.z - InteriorKit.WALL - 1.0), true)
	await _shot("room")


func _view_tunnel() -> void:
	var found: Array = _floor_of(InteriorFloor.Kind.TUNNEL)
	if found.is_empty():
		return
	var box: AABB = (found[0] as CityBlock).mass
	var storey: InteriorFloor = found[1] as InteriorFloor
	var door: Vector3 = storey.doors[0]
	var edge: int = int(door.x)
	var inward: Vector3 = -CityBlock.outward(edge)
	var entry: Vector3 = CityBlock.edge_point(box, edge, door.y, storey.y)
	await _stand(entry + inward * 2.5, entry + inward * 40.0 + Vector3.UP * 1.6, true)
	await _shot("tunnel")


# --- miasto --------------------------------------------------------------------------------------

## Chodnik alei najbliższej bazie, wzdłuż jezdni (oznakowanie, latarnie, budy kwartałów po bokach).
func _view_street() -> void:
	var road: Vector3i = _segment_near_base([StreetPlan.Gap.ROAD], true)
	if road.x < 0:
		return
	var plan: StreetPlan = _level.get_street_plan()
	var side: float = plan.road_width(road.x, road.y) * 0.5 - plan.sidewalk(road.x, road.y) * 0.5
	var u: float = plan.line_pos(road.z) + plan.step * 0.2
	var dir: float = _longer_run(road)
	var feet: Vector3 = plan.to_world(road.x, road.y, u, side, RoadKit.CURB)
	await _stand(feet, plan.to_world(road.x, road.y, u + dir * 60.0, 0.0, 9.0), true)
	await _shot("street")


## Kanion jezdni z wysokości 20 m (kable, rury, oznakowanie, poziom ulicy), wzdłuż drogi.
func _view_canyon() -> void:
	var road: Vector3i = _segment_near_base([StreetPlan.Gap.ROAD], true)
	if road.x < 0:
		return
	var plan: StreetPlan = _level.get_street_plan()
	var u: float = plan.line_pos(road.z) + plan.step * 0.15
	var dir: float = _longer_run(road)
	await _fly(plan.to_world(road.x, road.y, u - dir * 10.0, 0.0, 20.0),
			plan.to_world(road.x, road.y, u + dir * 90.0, 0.0, 4.0))
	await _shot("canyon")


## Wąski zaułek w kwartale z poziomu przechodnia.
func _view_alley() -> void:
	await _gap_view([StreetPlan.Gap.ALLEY], "alley")


## Podwórko w kwartale (budy, stragany, ogień).
func _view_yard() -> void:
	await _gap_view([StreetPlan.Gap.YARD], "yard")


## Mapa z góry (rzut prostokątny, bez mgły): układ kwartałów do porównania z mapą w bazie (I6f).
func _view_plan() -> void:
	var plan: StreetPlan = _level.get_street_plan()
	await _plan_shot(Vector3.ZERO, plan.step * (plan.size + 0.6), "plan")


## Kwartał bazy z góry: chodniki, zaułki, podwórka i budy.
func _view_plan_base() -> void:
	var plan: StreetPlan = _level.get_street_plan()
	var gate: Vector3 = _base()["gate"] as Vector3
	await _plan_shot(Vector3(gate.x, 0.0, gate.z), plan.step * 2.6, "plan_base")


func _plan_shot(center: Vector3, size: float, name: String) -> void:
	var env: Environment = _environment()
	var fog: bool = env.fog_enabled
	var volumetric: bool = env.volumetric_fog_enabled
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
	var camera: Camera3D = _player.camera
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = size
	var far: float = camera.far
	camera.far = 3000.0
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	_show_weapons(false)
	var local: Transform3D = camera.transform
	# Prosto w dół, północ (-Z) u góry kadru.
	camera.global_transform = Transform3D(Basis.looking_at(Vector3.DOWN, Vector3.FORWARD), center + Vector3.UP * 600.0)
	await _frames(1)
	await _shot(name)
	camera.transform = local
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.far = far
	env.fog_enabled = fog
	env.volumetric_fog_enabled = volumetric


func _gap_view(kinds: Array[int], name: String) -> void:
	var gap: Vector3i = _segment_near_base(kinds, false)
	if gap.x < 0:
		return
	var plan: StreetPlan = _level.get_street_plan()
	var dir: float = _longer_run(gap)
	var u: float = plan.line_pos(gap.z) + plan.step * (0.5 - dir * 0.35)
	var feet: Vector3 = plan.to_world(gap.x, gap.y, u, 0.0, RoadKit.CURB)
	await _stand(feet, plan.to_world(gap.x, gap.y, u + dir * 40.0, 0.0, 5.0), true)
	await _shot(name)


## Odcinek przerwy jednego z rodzajów `kinds` najbliższy bazie, ale nie przy samej bazie:
## Vector3i(oś, linia, indeks), x = -1 = brak. `avenue` = najpierw aleje.
func _segment_near_base(kinds: Array[int], avenue: bool) -> Vector3i:
	var plan: StreetPlan = _level.get_street_plan()
	var base: Vector3 = _base()["gate"] as Vector3
	base.y = 0.0
	var best := Vector3i(-1, 0, 0)
	var best_score: float = INF
	for axis: int in 2:
		for line: int in plan.size + 1:
			for r: int in plan.size:
				if not kinds.has(plan.gap(axis, line, r)):
					continue
				var mid: Vector3 = plan.to_world(axis, line, plan.line_pos(r) + plan.step * 0.5, 0.0, 0.0)
				var d: float = mid.distance_to(base)
				if d < 30.0:
					continue
				if avenue and plan.road_class(axis, line) != StreetPlan.Road.AVENUE:
					d += 1000.0
				if d < best_score:
					best_score = d
					best = Vector3i(axis, line, r)
	return best


## Kierunek (+1/-1 wzdłuż linii), w którym ten sam rodzaj przerwy ciągnie się dalej od odcinka.
func _longer_run(segment: Vector3i) -> float:
	var plan: StreetPlan = _level.get_street_plan()
	var kind: int = plan.gap(segment.x, segment.y, segment.z)
	var ahead: int = 0
	var behind: int = 0
	var r: int = segment.z + 1
	while r < plan.size and plan.gap(segment.x, segment.y, r) == kind:
		ahead += 1
		r += 1
	r = segment.z - 1
	while r >= 0 and plan.gap(segment.x, segment.y, r) == kind:
		behind += 1
		r -= 1
	return 1.0 if ahead >= behind else -1.0


func _environment() -> Environment:
	for child: Node in _level.get_children():
		if child is WorldEnvironment:
			return (child as WorldEnvironment).environment
	return null


# --- posterunki i skrzynki ---------------------------------------------------------------------

## Najbliższy bazie posterunek (bryła dachu w `Outpost.roof`).
func _outpost() -> Outpost:
	var base_pos: Vector3 = _base()["gate"] as Vector3
	var best: Outpost = null
	for outpost: Outpost in Outpost.find_all(get_tree()):
		if best == null or outpost.position.distance_to(base_pos) < best.position.distance_to(base_pos):
			best = outpost
	return best


func _view_outpost() -> void:
	var outpost: Outpost = _outpost()
	if outpost == null:
		return
	var base_pos: Vector3 = _base()["gate"] as Vector3
	var away: Vector3 = Vector3(outpost.position.x - base_pos.x, 0.0, outpost.position.z - base_pos.z).normalized()
	var side := Vector3(away.z, 0.0, -away.x)
	var eye: Vector3 = outpost.position - away * 26.0 + side * 14.0 + Vector3.UP * 16.0
	await _fly(eye, outpost.position + Vector3.UP * 2.0)
	await _shot("outpost")


func _view_outpost_roof() -> void:
	var outpost: Outpost = _outpost()
	if outpost == null:
		return
	var base_pos: Vector3 = _base()["gate"] as Vector3
	var away: Vector3 = Vector3(outpost.position.x - base_pos.x, 0.0, outpost.position.z - base_pos.z).normalized()
	var roof: AABB = outpost.roof
	var reach: float = absf(away.dot(roof.size)) * 0.5 - 2.0
	await _stand(outpost.position - away * reach, outpost.position + away * 10.0 + Vector3.UP * 2.0, true)
	await _shot("outpost_roof")


## Zbliżenie: kilka skrzynek posterunku (z boku, z góry).
func _view_containers() -> void:
	var outpost: Outpost = _outpost()
	if outpost == null:
		return
	var k: int = 0
	for node: Node3D in outpost.containers:
		var container := node as LootContainer
		var front: Vector3 = -container.global_basis.z
		var eye: Vector3 = container.get_center() + front * 2.4 + container.global_basis.x * 1.2 + Vector3.UP * 1.3
		await _fly(eye, container.get_center())
		await _shot("container_%d_%s" % [k, container.data.id])
		k += 1


## Cała mapa z góry (dzielnice, wiadukty, tor).
func _view_world() -> void:
	await _plan_shot(Vector3.ZERO, WorldPlan.HALF * 2.05, "world")


## Skrzyżowanie wiaduktów (J11): obwodnica, odnoga S pod torem kolejowym, z góry z ukosa.
func _view_viaduct() -> void:
	var plan: WorldPlan = _level.get_world_plan()
	var cross := Vector3(60.0, 14.0, WorldPlan.RAIL_Z)
	await _fly(cross + Vector3(55.0, 22.0, 40.0), cross + Vector3(-25.0, -6.0, -20.0))
	await _shot("viaduct")
	await _fly(Vector3(plan.ring_outer() + 40.0, 18.0, 60.0), Vector3(plan.ring_outer() - 5.0, 8.0, -40.0))
	await _shot("viaduct_ring")


## Bazar pod obwodnicą z poziomu przechodnia (stragany za rzędem filarów, girlandy).
func _view_bazaar() -> void:
	var plan: WorldPlan = _level.get_world_plan()
	var x: float = (plan.ring_inner() + plan.ring_outer()) * 0.5 - 4.0
	await _stand(Vector3(x, RoadKit.CURB, 95.0), Vector3(x + 3.0, 2.5, 40.0), true)
	await _shot("bazaar")


## Pociąg na wiadukcie, z boku i z góry.
func _view_train() -> void:
	var train: Train = _level.train
	train.set_physics_process(false)
	var car: Node3D = train.cars[0]
	var at: Vector3 = car.global_position
	var side: Vector3 = car.global_basis.x
	await _fly(at + side * 24.0 + Vector3.UP * 9.0 - car.global_basis.z * 10.0, at + car.global_basis.z * 14.0)
	await _shot("train")


## Narożnik obwodnicy z odnogą po przekątnej (NE) z góry i z jezdni.
func _view_junction() -> void:
	var plan: WorldPlan = _level.get_world_plan()
	var c: float = plan.ring_outer()
	await _plan_shot(Vector3(c, 0.0, -c), 70.0, "junction")
	await _stand(Vector3(c - 30.0, WorldPlan.ROAD_DECK, -c + 8.0), Vector3(c + 20.0, WorldPlan.ROAD_DECK, -c - 20.0), false)
	await _shot("junction_deck")


## Na jezdni obwodnicy, wzdłuż.
func _view_deck() -> void:
	var plan: WorldPlan = _level.get_world_plan()
	var x: float = (plan.ring_inner() + plan.ring_outer()) * 0.5 + 2.0
	await _stand(Vector3(x, WorldPlan.ROAD_DECK, 20.0), Vector3(x - 2.0, WorldPlan.ROAD_DECK + 2.0, -60.0), true)
	await _shot("deck")


## Slumsy pod płytą: alejka pod ulicą Górnego Miasta (wzdłuż), targ pod dziurą (w górę przez otwór).
func _view_slums() -> void:
	var upper: UpperCityPlan = _level.get_upper_city()
	var lane: Dictionary = _upper_segment(upper)
	var a := Vector3((lane["a"] as Vector2).x, RoadKit.CURB, (lane["a"] as Vector2).y)
	var b := Vector3((lane["b"] as Vector2).x, RoadKit.CURB, (lane["b"] as Vector2).y)
	var dir: Vector3 = (b - a).normalized()
	var normal := Vector3((lane["normal"] as Vector2).x, 0.0, (lane["normal"] as Vector2).y)
	var start: Vector3 = a + dir * 9.0 + normal * 1.2
	await _stand(start, start + dir * 40.0 + Vector3.UP * 4.0, true)
	await _shot("slums")
	await _fly(start + Vector3.UP * 14.0 - dir * 4.0, start + dir * 30.0 + Vector3.UP * 4.0)
	await _shot("slums_high")
	for cell: Dictionary in upper.cells:
		if cell["kind"] != UpperCityPlan.Kind.HOLE:
			continue
		var hole: Rect2 = cell["hole"] as Rect2
		var center := Vector3(hole.get_center().x, RoadKit.CURB, hole.get_center().y)
		var feet: Vector3 = center + Vector3(hole.size.x * 0.32, 0.0, hole.size.y * 0.3)
		await _stand(feet, center + Vector3(-hole.size.x * 0.2, 26.0, -hole.size.y * 0.25), false)
		await _shot("slums_market")
		await _fly(Vector3(hole.position.x - 4.0, WorldPlan.UPPER_DECK + 9.0, hole.end.y + 4.0),
				Vector3(hole.end.x, 0.0, hole.position.y))
		await _shot("upper_hole")
		break


## Ulica na płycie Górnego Miasta: z chodnika wzdłuż jezdni, wieże po bokach.
func _view_upper() -> void:
	var upper: UpperCityPlan = _level.get_upper_city()
	var street: Dictionary = _upper_segment(upper)
	var a := Vector3((street["a"] as Vector2).x, WorldPlan.UPPER_DECK, (street["a"] as Vector2).y)
	var b := Vector3((street["b"] as Vector2).x, WorldPlan.UPPER_DECK, (street["b"] as Vector2).y)
	var dir: Vector3 = (b - a).normalized()
	var normal := Vector3((street["normal"] as Vector2).x, 0.0, (street["normal"] as Vector2).y)
	var start: Vector3 = a + dir * 6.0 + normal * (UpperCityPlan.ROAD * 0.5 + 1.6)
	await _stand(start, start + dir * 60.0 + Vector3.UP * 10.0, true)
	await _shot("upper")
	await _fly(start + Vector3.UP * 22.0 - dir * 10.0, start + dir * 60.0 + Vector3.UP * 8.0)
	await _shot("upper_street")


## Górne Miasto z lotu ptaka: od wschodu (słońce za plecami) i od południa, pod słońce.
func _view_upper_aerial() -> void:
	var bounds: Rect2 = _level.get_upper_city().bounds()
	var center := Vector3(bounds.get_center().x, WorldPlan.UPPER_DECK, bounds.get_center().y)
	await _fly(Vector3(bounds.end.x + 120.0, 150.0, bounds.get_center().y + 60.0), center + Vector3(-30.0, 0.0, 0.0))
	await _shot("upper_aerial")
	await _fly(Vector3(bounds.get_center().x - 40.0, 90.0, bounds.end.y - 20.0), center + Vector3(60.0, 10.0, -60.0))
	await _shot("upper_aerial_sun")


## Rzut z góry na płytę (ulice, wieże, place, dziury, windy).
func _view_upper_plan() -> void:
	var bounds: Rect2 = _level.get_upper_city().bounds()
	await _plan_shot(Vector3(bounds.get_center().x, 0.0, bounds.get_center().y), maxf(bounds.size.x, bounds.size.y) + 20.0,
			"upper_plan")


## Szyb windy przy krawędzi płyty (od strony obwodnicy): z ziemi i z płyty.
func _view_lift() -> void:
	var upper: UpperCityPlan = _level.get_upper_city()
	var lift: Dictionary = upper.lifts[0]
	var foot: Vector3 = lift["foot"] as Vector3
	var edge := Vector3((lift["edge"] as Vector2).x, 0.0, (lift["edge"] as Vector2).y)
	var side: Vector3 = Vector3.UP.cross(edge)
	await _stand(foot + edge * 16.0 + side * 6.0, foot + Vector3.UP * 12.0, true)
	await _shot("lift")
	var exit: Vector3 = lift["exit"] as Vector3
	await _stand(foot + exit * 9.0 + side * 2.0 + Vector3.UP * WorldPlan.UPPER_DECK, foot + Vector3.UP * (WorldPlan.UPPER_DECK - 6.0), true)
	await _shot("lift_top")


## Odcinek siatki Górnego Miasta z komórkami po obu stronach (bez dziur), z dala od odnogi wiaduktu,
## najbliżej środka dużej części płyty.
func _upper_segment(upper: UpperCityPlan) -> Dictionary:
	var rects: Array[Rect2] = upper.slab_rects()
	var big: Rect2 = rects[0]
	for rect: Rect2 in rects:
		if rect.get_area() > big.get_area():
			big = rect
	var best: Dictionary = upper.segments[0]
	var best_distance: float = INF
	for segment: Dictionary in upper.segments:
		var before: int = segment["before"] as int
		var after: int = segment["after"] as int
		if before < 0 or after < 0 or upper.cells[before]["kind"] == UpperCityPlan.Kind.HOLE \
				or upper.cells[after]["kind"] == UpperCityPlan.Kind.HOLE:
			continue
		var mid: Vector2 = ((segment["a"] as Vector2) + (segment["b"] as Vector2)) * 0.5
		if upper.world.near_spur(Vector3(mid.x, 0.0, mid.y), UpperCityPlan.CELL * 0.6):
			continue
		var distance: float = mid.distance_to(big.get_center())
		if distance < best_distance:
			best_distance = distance
			best = segment
	return best


func _view_overview() -> void:
	var base_pos: Vector3 = _base()["gate"] as Vector3
	await _fly(base_pos + Vector3(-70.0, 60.0, 70.0), base_pos + Vector3(40.0, 0.0, -40.0))
	await _shot("overview")


func _view_overview_sun() -> void:
	var base_pos: Vector3 = _base()["gate"] as Vector3
	var eye: Vector3 = base_pos - SUN_DIR * 60.0 + Vector3.UP * 45.0
	await _fly(eye, eye + SUN_DIR * 100.0 + Vector3.DOWN * 18.0)
	await _shot("overview_sun")


# --- pomocnicze ----------------------------------------------------------------------------------

## Gracz stoi w `feet` i patrzy na `target`; `weapon` = pokaż broń w dłoni.
func _stand(feet: Vector3, target: Vector3, weapon: bool) -> void:
	_player.process_mode = Node.PROCESS_MODE_INHERIT
	_player.respawn()
	await _physics_frames(2)
	_player.global_position = feet + Vector3.UP * 0.1
	_player.velocity = Vector3.ZERO
	_show_weapons(weapon)
	await _physics_frames(4)
	_aim_at(target)
	await _physics_frames(2)


## Kamera w powietrzu, bez broni (gracz zatrzymany, żeby nie spadał, zanim mgła się ustali).
func _fly(eye: Vector3, target: Vector3) -> void:
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	_player.global_position = eye - (_player.camera.global_position - _player.global_position)
	_player.velocity = Vector3.ZERO
	_show_weapons(false)
	_aim_at(target)
	await _frames(1)


func _show_weapons(on: bool) -> void:
	for weapon: Weapon in _player.get_all_weapons():
		weapon.visible = on and weapon == _player.current_weapon


func _aim_at(point: Vector3) -> void:
	var dir: Vector3 = point - _player.camera.global_position
	_player.set_view_angles(atan2(-dir.x, -dir.z), atan2(dir.y, Vector2(dir.x, dir.z).length()))


func _physics_frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _shot(name: String) -> void:
	# Mgła wolumetryczna (Forward+) zbiera się przez kilka klatek po cięciu kamery (reprojekcja czasowa).
	await _frames(14)
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var path: String = _out + "/env_" + name + ".png"
	image.save_png(path)
	print("saved ", path)
