extends Node
## Test Górnego Miasta nad slumsami (GDD, J2–J4): komórki pokrywają slumsy (wieże, place, dziury), płyta na
## wysokości `WorldPlan.UPPER_DECK`, dziury otwarte do ziemi, kładki między wieżami, filary i wieże z dala
## od odnogi wiaduktu (pod płytą przejazd), budy z kolizją pod płytą, winda wozi gracza z ziemi na płytę,
## nazwa dzielnicy na HUD wg wysokości (Górne Miasto / slumsy), strażnicy i drony na górze, skrzynki z łupem
## na górze i w slumsach.
## Uruchamianie: tools/run_tests.sh

const DECK: float = WorldPlan.UPPER_DECK

var _failures: int = 0
var _player: Player
var _city: GrayboxCity


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	DevCheats.reset()
	DevCheats.god_mode = true
	_city = (load("res://scenes/levels/graybox_city.tscn") as PackedScene).instantiate() as GrayboxCity
	add_child(_city)
	_player = _city.get_node("%Player") as Player
	await _city.patrol_network_ready
	await _physics(3)
	var plan: WorldPlan = _city.get_world_plan()
	var upper: UpperCityPlan = _city.get_upper_city()

	# Komórki: wszystkie rodzaje, płyta nad całymi slumsami (poza pasem przy murze i torach).
	var kinds: Dictionary = {}
	for cell: Dictionary in upper.cells:
		kinds[cell["kind"]] = int(kinds.get(cell["kind"], 0)) + 1
	_check(kinds.size() == 3 and upper.cells.size() > 40, "komórki Górnego Miasta: %d (rodzaje %s)" % [upper.cells.size(), str(kinds)])
	var covered: int = 0
	var samples: int = 0
	for district: Dictionary in plan.districts:
		if district["id"] != &"slums":
			continue
		for rect: Rect2 in district["rects"] as Array:
			var inner: Rect2 = rect.grow(-14.0)
			var x: float = inner.position.x
			while x < inner.end.x:
				var z: float = inner.position.y
				while z < inner.end.y:
					samples += 1
					if upper.cell_index_at(Vector3(x, 0.0, z)) >= 0:
						covered += 1
					z += 10.0
				x += 10.0
	_check(samples > 0 and covered == samples, "płyta nad całymi slumsami (%d/%d punktów)" % [covered, samples])

	# Płyta: jezdnie ulic na wysokości płyty, pod płytą miejsce na slumsy.
	var streets: int = 0
	var flat: bool = true
	for segment: Dictionary in upper.segments:
		if (segment["before"] as int) < 0 or (segment["after"] as int) < 0:
			continue
		var mid: Vector2 = ((segment["a"] as Vector2) + (segment["b"] as Vector2)) * 0.5
		var normal: Vector2 = segment["normal"] as Vector2
		var p2: Vector2 = mid + normal * 2.0
		var y: float = _ground(Vector3(p2.x, 0.0, p2.y), DECK + 3.0)
		flat = flat and absf(y - DECK) < 0.05
		streets += 1
	_check(streets > 50 and flat, "ulice na płycie na wysokości %.0f m (%d odcinków)" % [DECK, streets])

	# Dziury: przez otwór widać ziemię (targ), dookoła barierka.
	var holes: int = 0
	var open: bool = true
	var railed: bool = true
	for cell: Dictionary in upper.cells:
		if cell["kind"] != UpperCityPlan.Kind.HOLE:
			continue
		holes += 1
		var hole: Rect2 = cell["hole"] as Rect2
		var center := Vector3(hole.get_center().x, 0.0, hole.get_center().y)
		open = open and _ground(center, DECK + 20.0) < 12.0
		# Na ćwierci boku (w połowie boku może stać winda z przerwą w barierce).
		railed = railed and _ray_side(Vector3(hole.position.x + hole.size.x * 0.25, DECK + 0.6, hole.position.y - 2.0),
				Vector3.BACK, 4.0)
	_check(holes > 0 and open, "dziury w płycie otwarte do ziemi (%d)" % holes)
	_check(railed, "barierki wokół dziur")

	# Kładki między wieżami: pomost na swojej wysokości.
	var bridges_ok: bool = upper.bridges.size() > 0
	for bridge: Dictionary in upper.bridges:
		var mid: Vector3 = ((bridge["a"] as Vector3) + (bridge["b"] as Vector3)) * 0.5
		bridges_ok = bridges_ok and absf(_ground(mid, mid.y + 1.5) - mid.y) < 0.1
	_check(bridges_ok, "kładki między wieżami (%d)" % upper.bridges.size())

	# Wieże wyżej niż płyta; filary i wieże z dala od odnogi, a pod płytą wzdłuż odnogi przejazd.
	var towers_ok: bool = true
	for cell: Dictionary in upper.cells:
		if cell["kind"] != UpperCityPlan.Kind.TOWER:
			continue
		var rect: Rect2 = (cell["tower"] as Dictionary)["rect"] as Rect2
		var top: float = _ground(Vector3(rect.get_center().x, 0.0, rect.get_center().y), 400.0)
		towers_ok = towers_ok and top > DECK + 50.0
		towers_ok = towers_ok and not plan.near_spur(Vector3(rect.get_center().x, 0.0, rect.get_center().y),
				UpperCityPlan.SPUR_CLEAR)
	for pillar: Vector3 in upper.pillars:
		towers_ok = towers_ok and not plan.near_spur(pillar, UpperCityPlan.SPUR_CLEAR)
	_check(towers_ok, "wieże ponad płytą, filary i wieże z dala od odnogi")
	var spur_ok: bool = true
	var under: int = 0
	for spur: Dictionary in plan.spurs:
		var pts: Array[Vector3] = plan.spur_points(spur)
		var length: float = pts[0].distance_to(pts[2])
		var t: float = 1.0
		while t < length - 1.0:
			var p: Vector3 = pts[0] + (spur["dir"] as Vector3) * t
			t += 2.0
			if not upper.on_slab(p):
				continue
			under += 1
			var want: float = maxf(plan.spur_height(spur, t - 2.0), RoadKit.CURB)
			if absf(_ground(p, DECK - UpperCityPlan.THICKNESS - UpperCityPlan.GIRDER.y - 0.5) - want) > 0.3:
				spur_ok = false
				print("  odnoga %s pod płytą zablokowana %.0f m od obwodnicy" % [spur["name"], t - 2.0])
				break
	_check(under > 20 and spur_ok, "odnoga wiaduktu pod płytą bez przeszkód (%d próbek)" % under)

	# Slumsy: budy z kolizją w rzędach przy alejkach.
	var slums: SlumKit = _city.get_slum_kit()
	var roofs: int = 0
	for cell: Dictionary in upper.cells:
		var row: Rect2 = (cell["rect"] as Rect2).grow(-(UpperCityPlan.LANE * 0.5 + SlumKit.DEPTH * 0.6))
		var x: float = row.position.x
		while x < row.end.x:
			if _ground(Vector3(x, 0.0, row.position.y), 20.0) > 2.0:
				roofs += 1
			x += 2.0
	_check(slums.dressed > 300 and roofs > 150, "budy pod płytą (%d miejsc, %d próbek dachów)" % [slums.dressed, roofs])

	# Winda: gracz wjeżdża z ziemi na płytę i wychodzi na nią.
	_check(_city.lifts.size() == upper.lifts.size() and upper.lifts.size() >= 3, "windy (%d)" % _city.lifts.size())
	var lift: Lift = _city.lifts[0]
	lift.speed = 12.0
	lift.acceleration = 8.0
	lift.dwell_time = 3.0
	lift.position.y = lift.bottom
	lift.direction = 1.0
	lift.set("_dwell", 0.6)
	await _physics(2)
	_player.teleport_to(Transform3D(Basis.IDENTITY, lift.global_position + Vector3.UP * 0.4))
	await _physics(20)
	var on_floor: bool = _player.is_on_floor()
	for i: int in 600:
		await _physics(1)
		if lift.is_at_top():
			break
	await _physics(5)
	var rode: bool = lift.is_at_top() and absf(_player.global_position.y - DECK) < 0.3
	_check(on_floor and rode, "winda wiezie gracza na płytę (y %.2f, na górze %s)" % [_player.global_position.y, lift.is_at_top()])
	var exit: Vector3 = lift.get_exit()
	_player.set_view_angles(atan2(-exit.x, -exit.z), 0.0)
	Input.action_press("move_forward")
	await _physics(45)
	Input.action_release("move_forward")
	await _physics(10)
	var at: Vector3 = _player.global_position
	_check(upper.on_slab(at) and absf(at.y - DECK) < 0.3 and _player.is_on_floor(),
			"wyjście z windy na płytę (%.1f, %.2f, %.1f)" % [at.x, at.y, at.z])

	# Winda nie zjeżdża na gracza stojącego pod kabiną w szybie.
	var other: Lift = _city.lifts[1]
	other.speed = 12.0
	other.acceleration = 8.0
	other.position.y = other.top
	other.direction = -1.0
	other.set("_dwell", 0.0)
	var below: Vector3 = Vector3(other.global_position.x, other.bottom + 0.3, other.global_position.z)
	_player.teleport_to(Transform3D(Basis.IDENTITY, below))
	await _physics(240)
	var stopped: bool = other.waiting and other.position.y > other.bottom + 3.0
	var feet: float = _player.global_position.y
	_player.teleport_to(Transform3D(Basis.IDENTITY, at))
	await _physics(240)
	_check(stopped and feet < 1.0 and other.is_at_bottom(),
			"winda czeka nad graczem w szybie (kabina %.1f m), potem zjeżdża" % other.position.y)

	# HUD: Górne Miasto na płycie, slumsy pod nią.
	var hud: Node = _city.get_node("UI/Hud")
	await _physics(45)
	_check(hud.get("_district") == WorldPlan.district_name(&"upper"), "HUD na płycie: %s" % str(hud.get("_district")))
	var lane: Vector3 = Vector3.INF
	for segment: Dictionary in upper.segments:
		if (segment["before"] as int) >= 0 and (segment["after"] as int) >= 0:
			var mid: Vector2 = ((segment["a"] as Vector2) + (segment["b"] as Vector2)) * 0.5
			if not plan.near_spur(Vector3(mid.x, 0.0, mid.y), 30.0):
				lane = Vector3(mid.x, RoadKit.CURB, mid.y)
				break
	_player.teleport_to(Transform3D(Basis.IDENTITY, lane + Vector3.UP * 0.3))
	await _physics(45)
	_check(hud.get("_district") == WorldPlan.district_name(&"slums") and _player.global_position.y < 3.0,
			"HUD w alejce pod płytą: %s" % str(hud.get("_district")))

	# Wrogowie na górze i skrzynki na obu poziomach.
	var guards: int = 0
	var drones: int = 0
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or plan.district_at(enemy.global_position) != &"upper":
			continue
		if enemy is GuardEnemy and absf(enemy.global_position.y - DECK) < 1.5:
			guards += 1
		elif enemy is DroneEnemy:
			drones += 1
	_check(guards >= 4 and drones >= 2, "Górne Miasto: %d strażników na placach, %d dronów" % [guards, drones])
	var up_boxes: int = 0
	var down_boxes: int = 0
	for node: Node in get_tree().get_nodes_in_group("loot_container"):
		var box := node as Node3D
		var id: StringName = plan.district_at(box.global_position + Vector3.UP * 0.2)
		if id == &"upper":
			up_boxes += 1
		elif id == &"slums":
			down_boxes += 1
	_check(up_boxes >= 4 and down_boxes >= 5, "skrzynki: %d w Górnym Mieście, %d w slumsach" % [up_boxes, down_boxes])

	if _failures == 0:
		print("TESTS PASSED")
	else:
		print("TESTS FAILED: %d" % _failures)
	get_tree().quit(0 if _failures == 0 else 1)


## Wysokość pierwszej powierzchni pod punktem (xz z `pos`), szukając od `from` w dół; −100 = nic.
func _ground(pos: Vector3, from: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(pos.x, from, pos.z), Vector3(pos.x, -5.0, pos.z), 1)
	var hit: Dictionary = _city.get_world_3d().direct_space_state.intersect_ray(query)
	return (hit["position"] as Vector3).y if not hit.is_empty() else -100.0


## Czy poziomy promień z `from` w kierunku `dir` trafia w świat na długości `length`.
func _ray_side(from: Vector3, dir: Vector3, length: float) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * length, 1)
	return not _city.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _physics(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _check(ok: bool, label: String) -> void:
	if ok:
		print("  ✓ ", label)
	else:
		_failures += 1
		print("  ✗ FAIL: ", label)
