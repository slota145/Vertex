extends Node
## Test miasta „średniego poziomu”: kładki na poziomie dachów (także pochyłe) i do drzwi wyższych budynków
## da się przejść pieszo, tunele przez budynki są drożne na wylot, do pomieszczeń da się wejść,
## attyki nie blokują wejścia na dach, a geometria jest scalona.
## Uruchamianie: tools/run_tests.sh

var _failures: int = 0
var _player: Player
var _city: Node3D


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	_city = (load("res://scenes/levels/graybox_city.tscn") as PackedScene).instantiate() as Node3D
	add_child(_city)
	_player = _city.get_node("%Player") as Player
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(20)

	var walkways: Array[Dictionary] = _city.get("walkways") as Array[Dictionary]
	var blocks: Array[CityBlock] = _city.get("_blocks") as Array[CityBlock]
	var base_index: int = _city.get("_base_block") as int
	var from_base: Array[Dictionary] = []
	var stairs: Array[Dictionary] = []
	var doors: int = 0
	var flat: bool = true
	for walkway: Dictionary in walkways:
		if int(walkway["from"]) == base_index or int(walkway["to"]) == base_index:
			from_base.append(walkway)
		if _rise(walkway) > 0.05:
			stairs.append(walkway)
		if walkway["kind"] == "door":
			doors += 1
		flat = flat and absf((walkway["start"] as Vector3).y - (walkway["end"] as Vector3).y) < 0.01
	var rooms: int = 0
	var tunnels: Array[Dictionary] = []
	var room_list: Array[Dictionary] = []
	var annexes: int = 0
	var merged: int = 0
	for block: CityBlock in blocks:
		annexes += int(block.has_wings())
		merged += int(block.cells.size() > 1)
		for storey: InteriorFloor in block.floors:
			if storey.kind == InteriorFloor.Kind.TUNNEL:
				tunnels.append({"block": block, "floor": storey})
			else:
				rooms += 1
				room_list.append({"block": block, "floor": storey})
	print("  kładki %d (do drzwi %d, ze schodami %d), pomieszczenia %d, tunele %d, przybudówki %d, duże dachy %d" \
			% [walkways.size(), doors, stairs.size(), rooms, tunnels.size(), annexes, merged])
	_check(walkways.size() >= 8, "kładki: %d" % walkways.size())
	_check(doors >= 3, "kładki do drzwi w wyższych budynkach: %d" % doors)
	_check(from_base.size() == 1, "do ukrytej bazy prowadzi jedna kładka (do bramy): %d" % from_base.size())
	_check(flat, "wszystkie pomosty kładek są poziome")
	_check(stairs.size() >= 3, "różnice wysokości pokonują schody na dachu: %d" % stairs.size())
	_check(rooms >= 3, "pomieszczenia w budynkach: %d" % rooms)
	_check(tunnels.size() >= 2, "tunele przez budynki: %d" % tunnels.size())
	_check(annexes >= 2, "niższe przybudówki przy wysokich budynkach: %d" % annexes)
	_check(merged >= 2, "duże dachy na kilka komórek: %d" % merged)
	var bodies: int = 0
	var containers: int = 0
	for child: Node in _city.get_children():
		if child.is_in_group("loot_container"):
			containers += 1
		elif child is StaticBody3D:
			bodies += 1
	_check(Merchant.find_near(_player) == null, "na starcie [F] otwiera warsztat, nie handlarza")
	# Jedno ciało na kawałek mapy (90 m) + handlarz i pojedyncze rekwizyty, nie ciało na każdą bryłę
	# (skrzynki z łupem to osobne ciała, liczone osobno).
	var chunks: int = ceili(WorldPlan.HALF * 2.0 / 90.0) ** 2
	_check(bodies < chunks + 30, "geometria scalona w kawałki (%d ciał statycznych bez %d skrzynek, kawałków %d)"
			% [bodies, containers, chunks])
	# Każdy wierzchołek scalonych siatek należy do trójkąta (inaczej geometria ma kolizję, ale jej nie widać).
	var unused: int = 0
	for child: Node in _city.get_children():
		var instance := child as MeshInstance3D
		if instance == null or instance.mesh == null:
			continue
		var arrays: Array = instance.mesh.surface_get_arrays(0)
		var vertex_count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		if indices == null or (indices as PackedInt32Array).is_empty():
			continue
		var used := PackedByteArray()
		used.resize(vertex_count)
		for index: int in indices as PackedInt32Array:
			used[index] = 1
		unused += vertex_count - used.count(1)
	_check(unused == 0, "cała scalona geometria jest rysowana (wierzchołki poza trójkątami: %d)" % unused)

	# Kształty dachów (koncept F6): korony L/T/U z tarasami i ścięte narożniki.
	var shapes: Dictionary = {"L": 0, "T": 0, "U": 0}
	var chamfered: Array[CityBlock] = []
	var notched: Array[CityBlock] = []
	for block: CityBlock in blocks:
		if block.has_chamfers():
			chamfered.append(block)
		if block.has_notches():
			notched.append(block)
			shapes[_shape_name(block)] = (shapes[_shape_name(block)] as int) + 1
	print("  kształty dachów: %s, ścięte narożniki: %d" % [shapes, chamfered.size()])
	_check(notched.size() >= 4, "dachy z uskokami (L/T/U): %d" % notched.size())
	var kinds: int = 0
	for key: String in shapes.keys():
		kinds += int((shapes[key] as int) > 0)
	_check(kinds >= 2, "co najmniej dwa rodzaje kształtów dachu: %s" % shapes)
	_check(chamfered.size() >= 3, "budynki ze ściętymi narożnikami: %d" % chamfered.size())
	var stairs_ok: bool = true
	for block: CityBlock in notched:
		stairs_ok = stairs_ok and block.notch_stairs.size() == block.notches.size()
	_check(stairs_ok, "każdy taras w wycięciu ma schody na koronę")
	# Środek każdego dachu (cele zleceń, strażnicy) ma pod sobą dach, a nie przepaść.
	var space: PhysicsDirectSpaceState3D = _city.get_world_3d().direct_space_state
	var holes: Array[String] = []
	var roofs: Array[AABB] = _city.call("get_roofs") as Array[AABB]
	for roof: AABB in roofs:
		for offset: Vector2 in [Vector2.ZERO, Vector2(0.45, 0.45), Vector2(-0.45, 0.45), Vector2(0.45, -0.45),
				Vector2(-0.45, -0.45)]:
			var c: Vector3 = roof.get_center() + Vector3(offset.x * (roof.size.x - 3.0), 0.0, offset.y * (roof.size.z - 3.0))
			var query := PhysicsRayQueryParameters3D.create(Vector3(c.x, roof.end.y + 0.5, c.z),
					Vector3(c.x, roof.end.y - 2.0, c.z), 1)
			var hit: Dictionary = space.intersect_ray(query)
			if hit.is_empty():
				holes.append("%s" % Vector3(c.x, roof.end.y, c.z))
	_check(holes.is_empty(), "dachy z listy celów są pod nogami (%d dachów, dziury: %s)" % [roofs.size(), holes])
	if not notched.is_empty():
		await _walk_notch_stairs(notched[0])
	if not chamfered.is_empty():
		await _test_chamfer_mantle(chamfered[0])

	# Węzły: wieża ze skrzydłami na kilku poziomach, schody między nimi i drzwi z dachów do wieży.
	var hubs: Array[CityBlock] = []
	var wing_stairs: Array[Dictionary] = []
	var wing_doors: Array[Dictionary] = []
	for block: CityBlock in blocks:
		if not block.is_hub():
			continue
		hubs.append(block)
		for plan: Dictionary in block.wing_stairs:
			wing_stairs.append({"block": block, "plan": plan})
		for wing: BuildingWing in block.wings:
			for storey: InteriorFloor in block.floors:
				if absf(storey.y - wing.top()) > 0.01:
					continue
				for door: Vector3 in storey.doors:
					if int(door.x) == wing.tower_edge:
						wing_doors.append({"block": block, "wing": wing, "floor": storey, "door": door})
	var levels: int = 0
	for block: CityBlock in hubs:
		var tops: Array[float] = []
		for wing: BuildingWing in block.wings:
			if not tops.has(snappedf(wing.top(), 0.1)):
				tops.append(snappedf(wing.top(), 0.1))
		levels = maxi(levels, tops.size())
	print("  węzły: %d, schody między skrzydłami: %d, drzwi ze skrzydeł do wieży: %d, najwięcej poziomów skrzydeł: %d" \
			% [hubs.size(), wing_stairs.size(), wing_doors.size(), levels])
	_check(hubs.size() >= 4, "węzły (wieża ze skrzydłami): %d" % hubs.size())
	# Kładki dach–dach, które startują albo kończą się na dachu skrzydła (nie bryły głównej).
	var wing_roof_walks: int = 0
	for walk: Dictionary in walkways:
		if walk["kind"] != "roof":
			continue
		for block: CityBlock in hubs:
			for wing: BuildingWing in block.wings:
				if wing.box == (walk["from_box"] as AABB) or wing.box == (walk["to_box"] as AABB):
					wing_roof_walks += 1
	_check(wing_roof_walks >= 4, "kładki dach–dach ze skrzydeł węzłów: %d" % wing_roof_walks)
	_check(wing_stairs.size() >= 4, "schody między poziomami skrzydeł: %d" % wing_stairs.size())
	_check(wing_doors.size() >= 4, "drzwi z dachów skrzydeł do wieży: %d" % wing_doors.size())
	_check(levels >= 3, "węzeł z co najmniej 3 poziomami dachów skrzydeł: %d" % levels)
	wing_stairs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return ((a["plan"] as Dictionary)["rise"] as float) > ((b["plan"] as Dictionary)["rise"] as float))
	for entry: Dictionary in wing_stairs.slice(0, 2):
		await _walk_wing_stairs(entry["block"] as CityBlock, entry["plan"] as Dictionary)
	if not wing_doors.is_empty():
		await _walk_wing_door(wing_doors[0])

	# Z hali bazy prosto przez punkt kontrolny i bramę, kładką na dach przed bazą.
	var gate_walkway: Dictionary = from_base[0]
	var gate_roof: AABB = gate_walkway["from_box"] as AABB
	_player.respawn()
	await _frames(5)
	var spawn: Vector3 = _player.global_position
	var to_gate := Vector3(0, 0, -1)
	var out_distance: float = absf(spawn.z - (gate_walkway["start"] as Vector3).z) + 6.0
	await _walk(spawn, to_gate, out_distance)
	var p: Vector3 = _player.global_position
	_check(_inside_xz(p, gate_roof) and absf(p.y - gate_roof.end.y) < 0.3 and not Inventory.in_base,
			"z bazy przez bramę i kładkę na dach przed bazą (pozycja %s)" % p)
	_player.respawn()
	await _frames(5)
	_check(Inventory.in_base, "start w hali bazy (strefa bazy)")

	# Kładki ze schodami: najbardziej stroma pod górę i w dół.
	stairs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _rise(a) > _rise(b))
	for walkway: Dictionary in stairs.slice(0, 2):
		var up_reverse: bool = (walkway["from_y"] as float) > (walkway["to_y"] as float)
		await _walk_across(walkway, up_reverse)
		await _walk_across(walkway, not up_reverse)

	# Z dachu kładką do drzwi wyższego budynku.
	for walkway: Dictionary in walkways:
		if walkway["kind"] == "door" and int(walkway["to"]) != base_index \
				and is_equal_approx((walkway["from_box"] as AABB).end.y, walkway["from_y"] as float):
			await _walk_across(walkway, false)
			break

	# Tunel na wylot: wejście jednymi drzwiami, wyjście drugimi, a jeśli za nimi jest kładka na dach — aż na dach.
	tunnels.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _exit_walkway(a, walkways).size() > _exit_walkway(b, walkways).size())
	for tunnel: Dictionary in tunnels.slice(0, 2):
		await _walk_tunnel(tunnel, walkways)
	if not room_list.is_empty():
		await _walk_into_room(room_list[0])

	var mantle_block: CityBlock = null
	for walkway: Dictionary in walkways:
		var block: CityBlock = blocks[int(walkway["to"])]
		if walkway["kind"] == "roof" and int(walkway["to"]) != base_index and (walkway["to_box"] as AABB) == block.mass:
			mantle_block = block
			break
	_check(mantle_block != null, "jest dach z kładką do testu attyki")
	if mantle_block != null:
		await _test_parapet_mantle(mantle_block)

	_test_quarters(blocks)
	await _test_curb()

	print("TESTS %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


## Kwartały (`StreetPlan`): aleje i ulice tylko między kwartałami, w kwartałach zaułki i podwórka,
## żaden budynek nie stoi na jezdni, duże dachy zabudowują tylko zaułki.
func _test_quarters(blocks: Array[CityBlock]) -> void:
	var plan: StreetPlan = (_city as GrayboxCity).get_street_plan()
	var counts: Array[int] = [0, 0, 0]
	var avenues: int = 0
	for axis: int in 2:
		for line: int in range(1, plan.size):
			avenues += int(plan.road_class(axis, line) == StreetPlan.Road.AVENUE)
			for r: int in plan.size:
				counts[plan.gap(axis, line, r)] += 1
	print("  kwartały: alei %d, odcinków jezdni %d, zaułków %d, podwórek %d" % [avenues, counts[0], counts[1], counts[2]])
	_check(avenues >= 2, "aleje dzielą miasto na kwartały: %d" % avenues)
	_check(counts[StreetPlan.Gap.ALLEY] + counts[StreetPlan.Gap.YARD] > counts[StreetPlan.Gap.ROAD],
			"przerw w kwartałach (zaułki, podwórka) więcej niż jezdni (%d / %d)" % [counts[1] + counts[2], counts[0]])
	_check(counts[StreetPlan.Gap.YARD] >= 2, "podwórka w kwartałach: %d" % counts[2])
	var on_road: int = 0
	for block: CityBlock in blocks:
		for road: AABB in plan.carriageways():
			on_road += int(road.intersects(block.bounds()))
	_check(on_road == 0, "żaden budynek nie wchodzi na jezdnię (%d kolizji)" % on_road)
	var merged_ok: bool = true
	for block: CityBlock in blocks:
		if block.cells.size() < 2:
			continue
		var a: Vector2i = block.cells[0]
		var b: Vector2i = block.cells[1]
		var edge: int = RooftopKit.Edge.MAX_X if b.x > a.x else RooftopKit.Edge.MAX_Z
		merged_ok = merged_ok and plan.edge_gap(a, edge) == StreetPlan.Gap.ALLEY
	_check(merged_ok, "duże dachy zabudowują tylko zaułki")


## Z jezdni na chodnik: krawężnik (`RoadKit.CURB`) przechodzi się bez skoku.
func _test_curb() -> void:
	var city := _city as GrayboxCity
	var plan: StreetPlan = city.get_street_plan()
	var props: Array[AABB] = (_city.get("_roads") as RoadKit).props
	var base: Vector3 = city.get_base_roof_point()
	base.y = 0.0
	var best: Array = []
	var best_d: float = INF
	for axis: int in 2:
		for line: int in range(1, plan.size):
			for r: int in plan.size:
				if not plan.is_road(axis, line, r):
					continue
				var curb_v: float = plan.road_width(axis, line) * 0.5 - plan.sidewalk(axis, line)
				for t: float in [0.35, 0.5, 0.65]:
					var u: float = plan.line_pos(r) + plan.step * t
					var at: Vector3 = plan.to_world(axis, line, u, curb_v, 0.0)
					var free: bool = true
					for lamp: AABB in props:
						free = free and Vector2(lamp.get_center().x - at.x, lamp.get_center().z - at.z).length() > 2.5
					if free and at.distance_to(base) < best_d:
						best_d = at.distance_to(base)
						best = [axis, line, u, curb_v]
	_check(not best.is_empty(), "jest krawężnik do testu")
	if best.is_empty():
		return
	var axis_b: int = best[0] as int
	var line_b: int = best[1] as int
	var u_b: float = best[2] as float
	var curb: float = best[3] as float
	var dir: Vector3 = StreetPlan.across(axis_b)
	var start: Vector3 = plan.to_world(axis_b, line_b, u_b, curb - 0.8, 0.0)
	_player.respawn()
	await _frames(2)
	_player.global_position = start + Vector3.UP * 0.05
	_player.velocity = Vector3.ZERO
	_player.set_view_angles(atan2(-dir.x, -dir.z), 0.0)
	await _frames(10)
	var road_y: float = _player.global_position.y
	Input.action_press(&"move_forward")
	var frames: int = 0
	while (_player.global_position - start).dot(dir) < 1.4 and frames < 120:
		await _frames(1)
		frames += 1
	Input.action_release(&"move_forward")
	await _frames(15)
	var p: Vector3 = _player.global_position
	var past: float = (p - start).dot(dir) - 0.8
	_check(absf(road_y) < 0.05 and past > 0.2 and absf(p.y - RoadKit.CURB) < 0.05 and _player.is_on_floor(),
			"z jezdni na chodnik bez skoku (jezdnia y %.2f, za krawężnikiem %.2f m, y %.2f)" % [road_y, past, p.y])


## Różnica wysokości końców kładki (pokonywana schodami).
func _rise(walkway: Dictionary) -> float:
	return absf((walkway["from_y"] as float) - (walkway["to_y"] as float))


## Przejście kładką pieszo (ze schodami na końcach); `reverse` = od końca `to` do `from`. Cel: gracz stoi
## na docelowym dachu albo w budynku na wysokości końca.
func _walk_across(walkway: Dictionary, reverse: bool) -> void:
	var start: Vector3 = walkway["start"] as Vector3
	var end: Vector3 = walkway["end"] as Vector3
	var target: AABB = walkway["to_box"] as AABB
	var start_y: float = walkway["from_y"] as float
	var end_y: float = walkway["to_y"] as float
	var start_run: float = walkway["from_run"] as float
	var end_run: float = walkway["to_run"] as float
	if reverse:
		start = walkway["end"] as Vector3
		end = walkway["start"] as Vector3
		target = walkway["from_box"] as AABB
		start_y = walkway["to_y"] as float
		end_y = walkway["from_y"] as float
		start_run = walkway["to_run"] as float
		end_run = walkway["from_run"] as float
	var dir := Vector3(end.x - start.x, 0.0, end.z - start.z).normalized()
	var span: float = Vector2(end.x - start.x, end.z - start.z).length()
	var from: Vector3 = start - dir * (start_run + 2.0)
	from.y = start_y
	await _walk(from, dir, span + start_run + end_run + 6.0)
	var p: Vector3 = _player.global_position
	var on_target: bool = _inside_xz(p, target) and absf(p.y - end_y) < 0.5
	_check(on_target and _player.is_on_floor(), "pieszo przez kładkę %s (%.0f m, schody %.1f m → %.1f m)" \
			% [walkway["kind"], span, start_y, end_y])


## Kładka zaczynająca się albo kończąca w drzwiach tunelu innych niż `door`.
func _exit_walkway(tunnel: Dictionary, walkways: Array[Dictionary]) -> Dictionary:
	var block: CityBlock = tunnel["block"] as CityBlock
	var storey: InteriorFloor = tunnel["floor"] as InteriorFloor
	for door: Vector3 in storey.doors:
		var point: Vector3 = CityBlock.edge_point(block.mass, int(door.x), door.y, storey.y)
		for walkway: Dictionary in walkways:
			if (walkway["start"] as Vector3).distance_to(point) < 0.5 or (walkway["end"] as Vector3).distance_to(point) < 0.5:
				return {"walkway": walkway, "door": door, "point": point}
	return {}


## Przejście tunelem od drzwi naprzeciwko kładki-wyjścia (albo od pierwszych drzwi) na drugą stronę.
func _walk_tunnel(tunnel: Dictionary, walkways: Array[Dictionary]) -> void:
	var block: CityBlock = tunnel["block"] as CityBlock
	var storey: InteriorFloor = tunnel["floor"] as InteriorFloor
	var exit: Dictionary = _exit_walkway(tunnel, walkways)
	var exit_door: Vector3 = exit["door"] as Vector3 if not exit.is_empty() else storey.doors[1]
	var entry_edge: int = int(exit_door.x) ^ 1
	var entry: Vector3 = CityBlock.edge_point(block.mass, entry_edge, exit_door.y, storey.y)
	var dir: Vector3 = CityBlock.outward(int(exit_door.x))
	var length: float = absf((CityBlock.edge_point(block.mass, int(exit_door.x), exit_door.y, storey.y) - entry).dot(dir))
	var target: AABB = block.mass
	var target_y: float = storey.y
	var label: String = "tunelem przez budynek (%.0f m) na balkon" % length
	var distance: float = length + 2.0
	if not exit.is_empty():
		var walkway: Dictionary = exit["walkway"] as Dictionary
		var at_start: bool = (walkway["start"] as Vector3).distance_to(exit["point"] as Vector3) < 0.5
		var far: Vector3 = walkway["end"] as Vector3 if at_start else walkway["start"] as Vector3
		target = walkway["to_box"] as AABB if at_start else walkway["from_box"] as AABB
		target_y = (walkway["to_y"] if at_start else walkway["from_y"]) as float
		var run: float = (walkway["to_run"] if at_start else walkway["from_run"]) as float
		distance = Vector2(far.x - entry.x, far.z - entry.z).length() + run + 5.0
		label = "tunelem przez budynek (%.0f m) i kładką dalej" % length
	await _walk(entry + dir * 1.0, dir, distance)
	var p: Vector3 = _player.global_position
	var ok: bool
	if exit.is_empty():
		ok = absf(p.y - storey.y) < 0.6 and not _inside_xz(p, block.mass.grow(-0.1))
	else:
		ok = _inside_xz(p, target) and absf(p.y - target_y) < 0.6
	_check(ok and _player.is_on_floor(), label + " (pozycja %s)" % p)


## Wejście drzwiami do pomieszczenia: gracz stoi w środku na podłodze.
func _walk_into_room(room: Dictionary) -> void:
	var block: CityBlock = room["block"] as CityBlock
	var storey: InteriorFloor = room["floor"] as InteriorFloor
	var door: Vector3 = storey.doors[0]
	var out: Vector3 = CityBlock.outward(int(door.x))
	var point: Vector3 = CityBlock.edge_point(block.mass, int(door.x), door.y, storey.y)
	await _walk(point + out * 0.8, -out, 4.5)
	var p: Vector3 = _player.global_position
	_check(_inside_xz(p, block.mass.grow(-0.7)) and absf(p.y - storey.y) < 0.3 and _player.is_on_floor(),
			"wejście drzwiami do pomieszczenia (podłoga %.1f m)" % storey.y)


## Gracz staje w `from` i idzie `distance` metrów w kierunku `dir`.
func _walk(from: Vector3, dir: Vector3, distance: float) -> void:
	_player.respawn()
	await _frames(2)
	_player.global_position = from + Vector3.UP * 0.1
	_player.velocity = Vector3.ZERO
	_player.set_view_angles(atan2(-dir.x, -dir.z), 0.0)
	await _frames(5)
	Input.action_press(&"move_forward")
	await _frames(int(distance / _player.walk_speed * 60.0) + 30)
	Input.action_release(&"move_forward")
	await _frames(10)


func _inside_xz(p: Vector3, box: AABB) -> bool:
	return p.x > box.position.x and p.x < box.end.x and p.z > box.position.z and p.z < box.end.z


## Gracz wisi przy ścianie tuż pod krawędzią z attyką i trzyma „do przodu”: ląduje na dachu za attyką.
func _test_parapet_mantle(block: CityBlock) -> void:
	var roof: AABB = block.mass
	var edge: int = -1
	for candidate: int in 4:
		var mid: float = (CityBlock.edge_range(roof, candidate).x + CityBlock.edge_range(roof, candidate).y) * 0.5
		var used: bool = block.wing_edges().has(candidate) or (block.edge_notched(candidate, mid + 5.0, 1.0)
				and block.edge_notched(candidate, mid - 5.0, 1.0))
		for gap: Vector3 in block.mass_gaps:
			used = used or int(gap.x) == candidate
		if not used:
			edge = candidate
			break
	_check(edge >= 0, "dach ma krawędź z attyką bez kładki")
	if edge < 0:
		return
	var span: Vector2 = CityBlock.edge_range(roof, edge)
	var outward: Vector3 = CityBlock.outward(edge)
	var lateral: float = (span.x + span.y) * 0.5 + 5.0
	if block.edge_notched(edge, lateral, 1.0):
		lateral = (span.x + span.y) * 0.5 - 5.0
	var pos: Vector3 = CityBlock.edge_point(roof, edge, lateral, roof.end.y - 1.2) + outward * 0.45
	_player.global_position = pos
	_player.velocity = Vector3.ZERO
	_player.set_view_angles(atan2(outward.x, outward.z), 0.0)
	Input.action_press(&"move_forward")
	await _frames(60)
	Input.action_release(&"move_forward")
	await _frames(10)
	var p: Vector3 = _player.global_position
	var inside: bool = _inside_xz(p, roof.grow(-RooftopKit.PARAPET_THICKNESS))
	_check(inside and absf(p.y - roof.end.y) < 0.3,
			"wejście na dach z attyką: gracz ląduje za murkiem (y %.1f, dach %.1f)" % [p.y, roof.end.y])


## L = jedno wycięcie w narożniku, T = dwa, U = wycięcie w środku krawędzi.
func _shape_name(block: CityBlock) -> String:
	if block.notches.size() > 1:
		return "T"
	var notch: AABB = block.notches[0]
	var touching: int = 0
	for edge: int in 4:
		touching += int(CityBlock.edge_point(notch, edge, 0.0, 0.0).distance_to(
				CityBlock.edge_point(block.mass, edge, 0.0, 0.0)) < 0.01)
	return "L" if touching >= 2 else "U"


## Z tarasu w wycięciu schodami na koronę i z powrotem.
func _walk_notch_stairs(block: CityBlock) -> void:
	var plan: Dictionary = block.notch_stairs[0]
	var top: Vector3 = plan["top"] as Vector3
	var inward: Vector3 = plan["inward"] as Vector3
	var run: float = RooftopKit.stairs_run(plan["rise"] as float)
	var bottom: Vector3 = top + inward * (run + 1.5)
	bottom.y = block.crown_floor
	await _walk(bottom, -inward, run + 4.5)
	var p: Vector3 = _player.global_position
	var notch: AABB = block.notches[int(plan["notch"])]
	_check(absf(p.y - block.mass.end.y) < 0.3 and _inside_xz(p, block.mass) and not _inside_xz(p, notch),
			"z tarasu (%.1f m) schodami na koronę %s (y %.1f, cel %.1f)" % [block.crown_floor, _shape_name(block),
			p.y, block.mass.end.y])
	await _walk(top - inward * 2.0 + Vector3.UP * 0.05, inward, run + 3.5)
	p = _player.global_position
	_check(absf(p.y - block.crown_floor) < 0.3 and _inside_xz(p, notch),
			"z korony schodami w dół na taras (y %.1f, cel %.1f)" % [p.y, block.crown_floor])


## Z niższego skrzydła schodami na wyższe (albo na piętro) i z powrotem.
func _walk_wing_stairs(block: CityBlock, plan: Dictionary) -> void:
	var top: Vector3 = plan["top"] as Vector3
	var inward: Vector3 = plan["inward"] as Vector3
	var rise: float = plan["rise"] as float
	var run: float = RooftopKit.stairs_run(rise)
	var lower: BuildingWing = block.wings[plan["lower"] as int]
	var upper: BuildingWing = block.wings[plan["upper"] as int]
	var bottom: Vector3 = top + inward * (run + 0.8)
	bottom.y = lower.top()
	await _walk(bottom, -inward, run + 3.0)
	var p: Vector3 = _player.global_position
	_check(absf(p.y - upper.top()) < 0.3 and _inside_xz(p, upper.box),
			"schodami ze skrzydła %.1f m na skrzydło %.1f m (y %.1f)" % [lower.top(), upper.top(), p.y])
	await _walk(top - inward * 1.5 + Vector3.UP * 0.05, inward, run + 2.5)
	p = _player.global_position
	_check(absf(p.y - lower.top()) < 0.3 and _inside_xz(p, lower.box),
			"schodami w dół na skrzydło %.1f m (y %.1f)" % [lower.top(), p.y])


## Z dachu skrzydła drzwiami do wieży.
func _walk_wing_door(entry: Dictionary) -> void:
	var block: CityBlock = entry["block"] as CityBlock
	var storey: InteriorFloor = entry["floor"] as InteriorFloor
	var door: Vector3 = entry["door"] as Vector3
	var out: Vector3 = CityBlock.outward(int(door.x))
	var point: Vector3 = CityBlock.edge_point(block.mass, int(door.x), door.y, storey.y)
	await _walk(point + out * 2.5, -out, 6.0)
	var p: Vector3 = _player.global_position
	_check(_inside_xz(p, block.mass.grow(-0.7)) and absf(p.y - storey.y) < 0.3,
			"z dachu skrzydła drzwiami do wieży (%s, podłoga %.1f m, y %.1f)" \
			% ["tunel" if storey.kind == InteriorFloor.Kind.TUNNEL else "pomieszczenie", storey.y, p.y])


## Wejście na dach przez ukośną attykę ściętego narożnika.
func _test_chamfer_mantle(block: CityBlock) -> void:
	var k: int = 0
	while block.chamfers[k] <= 0.0:
		k += 1
	var c: float = block.chamfers[k]
	var q: Vector2 = block.corner_point(k)
	var out: Vector2 = CityBlock.CORNERS[k].normalized()
	var face: Vector2 = q - CityBlock.CORNERS[k] * c * 0.5
	var top: float = block.mass.end.y
	_player.respawn()
	await _frames(2)
	_player.global_position = Vector3(face.x + out.x * 0.45, top - 1.2, face.y + out.y * 0.45)
	_player.velocity = Vector3.ZERO
	_player.set_view_angles(atan2(out.x, out.y), 0.0)
	Input.action_press(&"move_forward")
	await _frames(60)
	Input.action_release(&"move_forward")
	await _frames(10)
	var p: Vector3 = _player.global_position
	_check(absf(p.y - top) < 0.3 and _inside_xz(p, block.mass),
			"wejście na dach przez ściętą krawędź (y %.1f, dach %.1f)" % [p.y, top])


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
