extends Node
## Test planu świata (J1) i wiaduktów (J11): dzielnice wokół Pustostanów, obwodnica na wiadukcie,
## odnogi ze zjazdami bez dziur, wiadukt kolejowy nad odnogą drogową, makiety dzielnic, pociąg
## (zawracanie na końcu toru, jazda na dachu wagonu, linka zaczepiona o wagon), bazar pod obwodnicą,
## nazwa dzielnicy na HUD po wejściu do innej.
## Uruchamianie: tools/run_tests.sh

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

	# Dzielnice wg J1 (północ = −Z).
	var expected: Dictionary = {
		Vector3.ZERO: &"pustostany", Vector3(0.0, 0.0, -400.0): &"corporate", Vector3(-400.0, 0.0, -300.0): &"neon",
		Vector3(400.0, 0.0, -100.0): &"industrial", Vector3(300.0, 0.0, 400.0): &"port",
		Vector3(-300.0, 0.0, 400.0): &"slums", Vector3(-400.0, 0.0, 120.0): &"slums",
	}
	var districts_ok: bool = true
	for pos: Vector3 in expected:
		districts_ok = districts_ok and plan.district_at(pos) == expected[pos]
	_check(districts_ok, "dzielnice wokół Pustostanów jak na mapie J1")
	_check(plan.ring_line == _city.get_street_plan().line_pos(_city.grid_size), "obwodnica nad ulicą obwodową")

	# Obwodnica: płyta na wysokości ROAD_DECK na każdym boku, pod nią wolne przejście (bazar).
	var mid: float = (plan.ring_inner() + plan.ring_outer()) * 0.5
	var ring_ok: bool = true
	for normal: Vector3 in [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]:
		var along := Vector3(normal.z, 0.0, -normal.x)
		var at: Vector3 = normal * mid + along * 21.0
		ring_ok = ring_ok and absf(_ground(at, 40.0) - WorldPlan.ROAD_DECK) < 0.05
		ring_ok = ring_ok and _ground(at, WorldPlan.ROAD_DECK - WorldPlan.ROAD_THICKNESS - 0.2) < 0.5
	_check(ring_ok, "obwodnica na wiadukcie (%.0f m), pod spodem przejście" % WorldPlan.ROAD_DECK)

	# Odnogi: jezdnia bez dziur od obwodnicy przez zjazd do ziemi, wysokość zgodna z planem.
	var spurs_ok: bool = true
	for spur: Dictionary in plan.spurs:
		var pts: Array[Vector3] = plan.spur_points(spur)
		var length: float = pts[0].distance_to(pts[2])
		var t: float = 1.0
		while t < length - 1.0:
			var p: Vector3 = pts[0] + (spur["dir"] as Vector3) * t
			var want: float = maxf(plan.spur_height(spur, t), RoadKit.CURB)
			var y: float = _ground(p, want + 2.0)
			if absf(y - want) > 0.25:
				spurs_ok = false
				print("  odnoga %s: %.1f m od obwodnicy wysokość %.2f zamiast %.2f" % [spur["name"], t, y, want])
				break
			t += 1.0
	_check(spurs_ok, "odnogi i zjazdy bez dziur (%d)" % plan.spurs.size())

	# Kolej: torowisko na RAIL_DECK, pod nim odnoga S na wysokości obwodnicy (skrzyżowanie J11).
	var cross := Vector3(60.0, 0.0, WorldPlan.RAIL_Z)
	# Odcinek wschodni biegnie na zachód: chodnik służbowy (prawa strona jazdy) po stronie −z.
	var walk: Vector3 = cross - Vector3(0.0, 0.0, WorldPlan.RAIL_WIDTH * 0.5 - 2.0)
	_check(absf(_ground(walk, 40.0) - WorldPlan.RAIL_DECK - 0.2) < 0.1, "chodnik służbowy wiaduktu kolejowego")
	_check(absf(_ground(cross, WorldPlan.RAIL_DECK - WorldPlan.RAIL_THICKNESS - 1.2) - WorldPlan.ROAD_DECK) < 0.05,
			"tor nad odnogą drogową")

	# Makiety dzielnic i mur na brzegu mapy.
	var districts := _city.get("_districts") as DistrictKit
	var counts: Dictionary = {}
	var clear: bool = true
	for box: AABB in districts.placed:
		var id: StringName = plan.district_at(box.get_center())
		counts[id] = int(counts.get(id, 0)) + 1
		clear = clear and not plan.near_rail(box.get_center(), WorldPlan.RAIL_WIDTH * 0.5)
	var all_filled: bool = true
	for id: StringName in DistrictKit.LOTS:
		all_filled = all_filled and int(counts.get(id, 0)) > 0
	_check(all_filled and clear and not counts.has(&"pustostany"), "makiety we wszystkich dzielnicach poza Pustostanami %s" % str(counts))
	_check(_ground(Vector3(WorldPlan.HALF - 1.5, 0.0, 0.0), 40.0) > DistrictKit.WALL.x - 0.5, "mur na brzegu mapy")

	# Bazar pod obwodnicą: budy z kolizją za rzędem filarów.
	var stalls: int = 0
	var u: float = -plan.ring_inner() + 6.0
	while u < plan.ring_inner() - 6.0:
		var p := Vector3(u, 0.0, plan.ring_outer() - 1.5)
		if _ground(p, 6.0) > 2.0:
			stalls += 1
		u += 1.0
	_check(stalls > 5, "bazar pod obwodnicą (%d m bud z kolizją po stronie S)" % stalls)

	# Pociąg: zawraca na końcu toru po postoju.
	var train: Train = _city.train
	_check(train != null and train.cars.size() == train.car_count, "pociąg na torze")
	train.dwell_time = 0.3
	train.position_on_track = train.call("_max_front") as float - 3.0
	train.direction = 1.0
	train.speed = 4.0
	await _physics(90)
	_check(train.direction < 0.0, "pociąg zawraca na końcu toru")

	# Jazda na dachu: wagon na prostym odcinku, gracz na dachu jedzie razem z nim.
	train.set_physics_process(false)
	train.position_on_track = 300.0
	train.direction = 1.0
	train.speed = 0.0
	train.place_cars()
	var car: AnimatableBody3D = train.cars[1]
	await _physics(2)
	_player.teleport_to(Transform3D(Basis.IDENTITY, car.global_position + Vector3.UP * (Train.FLOOR + Train.CAR_HEIGHT + 0.3)))
	await _physics(30)
	var offset: Vector3 = car.global_transform.affine_inverse() * _player.global_position
	train.speed = train.max_speed
	train.set_physics_process(true)
	var start: Vector3 = _player.global_position
	await _physics(120)
	var drift: float = (car.global_transform.affine_inverse() * _player.global_position).distance_to(offset)
	var moved: float = Vector2(_player.global_position.x - start.x, _player.global_position.z - start.z).length()
	_check(_player.is_on_floor() and drift < 2.0 and moved > 20.0,
			"gracz jedzie na dachu wagonu (przejechał %.1f m, przesunięcie na dachu %.2f m)" % [moved, drift])

	# Linka zaczepiona o wagon jedzie razem z nim.
	train.set_physics_process(false)
	train.speed = 0.0
	var dir: Vector3 = (train.point_at(300.0) - train.point_at(290.0)).normalized()
	var side := Vector3(-dir.z, 0.0, dir.x)
	var deck: Vector3 = train.point_at(250.0) - side * ViaductKit.TRACK_OFFSET + Vector3.DOWN * ViaductKit.RAIL_TOP
	var hook: GrappleHook = _player.hook_left
	hook.release()
	_player.teleport_to(Transform3D(Basis.IDENTITY, deck + side * (WorldPlan.RAIL_WIDTH * 0.5 - 2.0) + Vector3.UP * 0.25))
	await _physics(10)
	var aim_angle: float = hook.aim_angle_deg
	hook.aim_angle_deg = 0.0
	car = train.cars[2]
	var target: Vector3 = car.global_position + Vector3.UP * 2.5
	var to: Vector3 = target - _player.camera.global_position
	_player.set_view_angles(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	await _physics(2)
	hook.fire()
	for i: int in 60:
		await _physics(1)
		if hook.is_attached():
			break
	var hooked: bool = hook.is_attached() and hook.anchor_body == car
	var before: Vector3 = hook.anchor
	train.position_on_track += 6.0
	train.place_cars()
	await _physics(2)
	_check(hooked and hook.anchor.distance_to(before) > 5.0,
			"linka zaczepiona o wagon jedzie z nim (%.1f m)" % hook.anchor.distance_to(before))
	hook.release()
	hook.aim_angle_deg = aim_angle
	train.set_physics_process(true)

	# HUD: nazwa dzielnicy po wejściu do innej.
	var hud: Node = _city.get_node("UI/Hud")
	_player.teleport_to(Transform3D(Basis.IDENTITY, Vector3(-60.0, 0.5, -450.0)))
	await _physics(45)
	_check(hud.get("_district") == WorldPlan.district_name(&"corporate"), "HUD: %s" % str(hud.get("_district")))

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


func _physics(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _check(ok: bool, label: String) -> void:
	if ok:
		print("  ✓ ", label)
	else:
		_failures += 1
		print("  ✗ FAIL: ", label)
