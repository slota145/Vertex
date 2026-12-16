extends Node
## Test strażników w mieście: sieć patrolowa na dachach (z kładkami i schodami), strefa bez wrogów wokół
## bazy, przejście strażnika po kładce na inny dach i walka zza osłony (chowanie się i wychylanie do serii).
## Uruchamianie: tools/run_tests.sh

const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")

var _failures: int = 0
var _player: Player
var _city: GrayboxCity


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	_city = (load("res://scenes/levels/graybox_city.tscn") as PackedScene).instantiate() as GrayboxCity
	add_child(_city)
	_player = _city.get_node("%Player") as Player
	var guards: Array[GuardEnemy] = []
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		if node is GuardEnemy:
			guards.append(node as GuardEnemy)
	await _frames(5)
	var network: PatrolNetwork = _city.patrol_network
	_check(network != null, "sieć patrolowa zbudowana")
	if network == null:
		_finish()
		return

	# Strefa bez wrogów wokół bazy.
	var in_zone: int = 0
	for guard: GuardEnemy in guards:
		if _city.in_safe_zone(guard.global_position):
			in_zone += 1
	_check(guards.size() >= 4 and in_zone == 0, "strażnicy (%d) poza strefą bazy" % guards.size())
	var zone_points: int = 0
	var low: int = 0
	var high: int = 0
	for id: int in network.point_count():
		if _city.in_safe_zone(network.get_point(id)):
			zone_points += 1
		if network.has_cover(id):
			for k: int in 8:
				var dir := Vector3(cos(k * PI / 4.0), 0.0, sin(k * PI / 4.0))
				match network.cover_from(id, dir):
					PatrolNetwork.Cover.LOW:
						low += 1
					PatrolNetwork.Cover.HIGH:
						high += 1
	print("  sieć: %d punktów, osłony niskie %d / wysokie %d (punkt×kierunek)" % [network.point_count(), low, high])
	_check(network.point_count() > 300 and zone_points == 0, "punkty sieci poza strefą bazy")
	_check(low > 100 and high > 50, "osłony niskie i wysokie")
	# Wieżyczki i psy: są w mieście, dalej od bazy niż strefa bez wrogów.
	var turrets: int = 0
	var hounds: int = 0
	var mechs: int = 0
	var mechs_on_arena: int = 0
	var heavy_near: int = 0
	var hounds_on_network: int = 0
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if not (enemy is TurretEnemy or enemy is HoundEnemy or enemy is MechEnemy):
			continue
		if enemy is TurretEnemy:
			turrets += 1
		elif enemy is MechEnemy:
			mechs += 1
			var mech := enemy as MechEnemy
			var arena: AABB = mech.arena
			var p: Vector3 = mech.global_position
			if mech.network == network and p.x > arena.position.x and p.x < arena.end.x \
					and p.z > arena.position.z and p.z < arena.end.z and absf(p.y - arena.end.y) < 0.5 \
					and arena.size.x >= _city.mech_min_roof and arena.size.z >= _city.mech_min_roof:
				mechs_on_arena += 1
		else:
			hounds += 1
			if (enemy as HoundEnemy).network == network and network.nearest(enemy.global_position, 2.0) >= 0:
				hounds_on_network += 1
		var base: Vector3 = _city.get_base_roof_point()
		if Vector2(enemy.global_position.x - base.x, enemy.global_position.z - base.z).length() \
				< _city.enemy_safe_radius + _city.heavy_enemy_margin:
			heavy_near += 1
	_check(turrets >= 4 and hounds >= 4 and heavy_near == 0,
			"wieżyczki (%d) i psy (%d) z dala od bazy" % [turrets, hounds])
	_check(hounds_on_network == hounds, "psy stoją na sieci patrolowej")
	_check(mechs == _city.mech_count and mechs_on_arena == mechs,
			"ciężkie mechy (%d) stoją na swoich dużych dachach z dala od bazy" % mechs)
	# Kryjówki ruchu oporu: w pomieszczeniach na sieci, coraz dalej od bazy, z dala od siebie.
	var safehouses: Array[Safehouse] = Safehouse.find_all(get_tree())
	var base_point: Vector3 = _city.get_base_roof_point()
	var ordered: bool = true
	var spaced: bool = true
	var on_network: bool = true
	var last: float = 0.0
	for k: int in safehouses.size():
		var house: Safehouse = safehouses[k]
		var d: float = Vector2(house.spawn_point.x - base_point.x, house.spawn_point.z - base_point.z).length()
		ordered = ordered and d >= last - 0.1 and house.index == k
		last = d
		on_network = on_network and network.nearest(house.spawn_point, 1.0) >= 0 \
				and house.terminal_point.distance_to(house.spawn_point) >= 2.0
		for other: Safehouse in safehouses:
			if other != house and Vector2(other.spawn_point.x - house.spawn_point.x,
					other.spawn_point.z - house.spawn_point.z).length() < _city.safehouse_spacing - 0.1:
				spaced = false
	print("  kryjówki: %d" % safehouses.size())
	_check(safehouses.size() == _city.safehouse_count, "kryjówki rozmieszczone (%d)" % safehouses.size())
	_check(ordered and spaced and on_network, "kryjówki coraz dalej od bazy, rozstawione, na sieci")
	for guard: GuardEnemy in guards:
		_check(guard.network == network, "strażnik %s dostał sieć" % guard.name)
		guard.queue_free()

	# Strażnicy w pomieszczeniach wież: stoją w środku bryły na podłodze piętra, z dala od bazy.
	var zones: Array[AABB] = []
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var guard := node as GuardEnemy
		if guard != null and not guards.has(guard) and guard.patrol_zone.size != Vector3.ZERO:
			if guard.patrol_zone.has_point(guard.global_position + Vector3.UP * 0.2) \
					and not _city.in_safe_zone(guard.global_position) and guard.network == network:
				zones.append(guard.patrol_zone)
	_check(zones.size() >= 3, "strażnicy w pomieszczeniach wież: %d" % zones.size())
	# Pod oknami są niskie osłony (parapet), od strony zewnątrz.
	var window_cover: int = 0
	for zone: AABB in zones:
		for id: int in network.points_near(zone.get_center(), zone.size.length() * 0.5):
			if zone.has_point(network.get_point(id) + Vector3.UP * 0.2) and network.has_cover(id):
				window_cover += 1
	_check(window_cover >= 10, "osłony w pomieszczeniach (okna, skrzynie): %d punktów" % window_cover)
	var guarded_house: int = 0
	for zone: AABB in zones:
		for house: Safehouse in safehouses:
			if zone.has_point(house.spawn_point + Vector3.UP * 0.2):
				guarded_house += 1
	_check(guarded_house == 0, "w kryjówkach nie ma strażników")
	# Otwarta kryjówka w mieście: gracz w środku jest bezpieczny (strefa bazy) i tam się odradza.
	if not safehouses.is_empty():
		var house: Safehouse = safehouses[0]
		Inventory.stash_credits = 5000
		Inventory.stash_keycards = 5
		_player.global_transform = house.get_spawn_transform()
		_player.velocity = Vector3.ZERO
		await _frames(4)
		_check(house.is_player_inside() and not Inventory.in_base, "zamknięta kryjówka nie jest bazą")
		_check(house.try_unlock(), "kryjówka otwiera się za kredyty i przepustkę")
		await _frames(2)
		_check(Inventory.in_base and Inventory.in_safehouse, "otwarta kryjówka = bezpieczna strefa z zaopatrzeniem")
		_player.global_position = house.spawn_point + Vector3(0, 0.1, 0) + (house.terminal_point - house.spawn_point) * 0.3
		await _frames(2)
		_player.respawn()
		await _frames(3)
		_check(_player.global_position.distance_to(house.spawn_point) < 0.5 and Inventory.in_safehouse,
				"odrodzenie w najbliższej otwartej kryjówce")
		Inventory.reset()
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		node.queue_free()

	# Gracz z dala od testów (na dachu bazy, bezpieczny).
	_player.global_position = _city.get_base_roof_point() + Vector3.UP * 0.2
	await _frames(5)

	# Strażnik przechodzi po kładce (ze schodami, jeśli są) na drugi dach.
	var walks: int = 0
	var stairs_walks: int = 0
	for walk: Dictionary in _city.walkways:
		if walk["kind"] != "roof" or walks >= 3:
			continue
		var stairs: bool = (walk["from_run"] as float) > 0.0 or (walk["to_run"] as float) > 0.0
		if walks >= 2 and stairs_walks == 0 and not stairs:
			continue
		var along: Vector3 = ((walk["end"] as Vector3) - (walk["start"] as Vector3)).normalized()
		var a: Vector3 = _roof_point(walk["start"] as Vector3, -along, walk["from_run"] as float, walk["from_y"] as float)
		var b: Vector3 = _roof_point(walk["end"] as Vector3, along, walk["to_run"] as float, walk["to_y"] as float)
		var ia: int = network.nearest(a, 3.0)
		var ib: int = network.nearest(b, 3.0)
		if ia < 0 or ib < 0 or network.find_path(ia, ib).size() < 2:
			continue
		var guard := _spawn_guard(network.get_point(ia))
		await _frames(3)
		guard.set_network(network)
		_check(guard.walk_to(network.get_point(ib)), "ścieżka przez kładkę")
		var arrived: bool = false
		for t: int in 60 * 40:
			await get_tree().physics_frame
			if guard.global_position.distance_to(network.get_point(ib)) < 1.0:
				arrived = true
				break
		_check(arrived, "strażnik przeszedł kładką (%.1f → %.1f m%s), jest w %s" % [walk["from_y"], walk["to_y"],
				", schody" if stairs else "", guard.global_position])
		guard.queue_free()
		walks += 1
		if stairs:
			stairs_walks += 1
	_check(walks >= 2 and stairs_walks >= 1, "przejścia kładkami: %d (ze schodami %d)" % [walks, stairs_walks])

	# Schody między poziomami dachu (skrzydła węzła albo taras w koronie).
	var stair_done: bool = false
	for block: CityBlock in _city.get("_blocks") as Array[CityBlock]:
		if stair_done:
			break
		for plan: Dictionary in block.wing_stairs + block.notch_stairs:
			var top: Vector3 = plan["top"] as Vector3
			var inward: Vector3 = plan["inward"] as Vector3
			var foot: Vector3 = top + inward * (RooftopKit.stairs_run(plan["rise"] as float) + 0.9)
			foot.y = top.y - (plan["rise"] as float)
			var it: int = network.nearest(top - inward * 1.2, 3.0)
			var ifoot: int = network.nearest(foot, 3.0)
			if it < 0 or ifoot < 0 or network.find_path(ifoot, it).size() < 2:
				continue
			var guard := _spawn_guard(network.get_point(ifoot))
			await _frames(3)
			guard.set_network(network)
			guard.walk_to(network.get_point(it))
			var up: bool = false
			for t: int in 60 * 20:
				await get_tree().physics_frame
				if guard.global_position.distance_to(network.get_point(it)) < 1.0:
					up = true
					break
			_check(up, "strażnik wszedł po schodach %.1f m w górę" % (plan["rise"] as float))
			guard.queue_free()
			stair_done = true
			break
	_check(stair_done, "schody między poziomami dachu w sieci")

	# Strażnik wchodzi z zewnątrz (dach albo kładka) drzwiami do pomieszczenia w wieży.
	var entered: int = 0
	for zone: AABB in zones:
		if entered >= 2:
			break
		var inside: int = network.nearest(zone.get_center() - Vector3(0, zone.size.y * 0.5 - 0.5, 0), 10.0, 0.6)
		if inside < 0:
			continue
		var outside: int = -1
		for id: int in network.points_near(zone.get_center(), 40.0):
			var p: Vector3 = network.get_point(id)
			if network.is_link(id) or zone.grow(1.0).has_point(p + Vector3.UP * 0.2) \
					or Vector2(p.x - zone.get_center().x, p.z - zone.get_center().z).length() < zone.size.x * 0.5 + 3.0:
				continue
			var path: PackedVector3Array = network.find_path(id, inside)
			if path.size() >= 2 and PatrolNetwork.path_length(path) < 50.0:
				outside = id
				break
		if outside < 0:
			continue
		var guard := _spawn_guard(network.get_point(outside))
		await _frames(3)
		guard.set_network(network)
		guard.walk_to(network.get_point(inside))
		var arrived: bool = false
		for t: int in 60 * 40:
			await get_tree().physics_frame
			if guard.global_position.distance_to(network.get_point(inside)) < 1.0:
				arrived = true
				break
		_check(arrived, "strażnik wszedł drzwiami do pomieszczenia (%.1f m), jest w %s" % [network.get_point(inside).y,
				guard.global_position])
		guard.queue_free()
		entered += 1
	_check(entered >= 2, "wejścia do wież: %d" % entered)

	await _test_cover(network)
	_finish()


## Strażnik widzi gracza na tym samym dachu: biegnie do osłony, chowa się i wychyla do serii.
func _test_cover(network: PatrolNetwork) -> void:
	var setup: Array[Vector3] = _cover_setup(network)
	_check(not setup.is_empty(), "miejsce na test osłony")
	if setup.is_empty():
		return
	_player.health.max_health = 100000.0
	_player.health.reset()
	_player.global_position = setup[1] + Vector3.UP * 0.1
	_player.velocity = Vector3.ZERO
	var guard := _spawn_guard(setup[0])
	await _frames(3)
	guard.set_network(network)
	var hid: bool = false
	var crouched: bool = false
	var peeked: bool = false
	var hits: Array[float] = []
	_player.health.damaged.connect(func(amount: float, _from: Vector3) -> void: hits.append(amount))
	for t: int in 60 * 14:
		await get_tree().physics_frame
		_player.global_position = setup[1] + Vector3.UP * 0.1
		_player.velocity = Vector3.ZERO
		if guard.state == GuardEnemy.State.HIDE and guard.cover_id >= 0:
			hid = true
		crouched = crouched or guard.is_crouching()
		if guard.state == GuardEnemy.State.PEEK:
			peeked = true
	var shot: bool = not hits.is_empty()
	print("  osłona: schował się %s, kucał %s, wychylił się %s, trafienia %d" % [hid, crouched, peeked, hits.size()])
	_check(hid and crouched, "strażnik schował się (kucając) za osłoną")
	_check(peeked and shot, "strażnik wychyla się i strzela zza osłony")
	guard.queue_free()


## [miejsce strażnika, miejsce gracza]: punkt sieci z niską osłoną od strony gracza, który stoi 14–22 m dalej
## na tym samym poziomie, w zasięgu wzroku stojącego strażnika.
func _cover_setup(network: PatrolNetwork) -> Array[Vector3]:
	var space: PhysicsDirectSpaceState3D = _city.get_world_3d().direct_space_state
	for id: int in network.point_count():
		if network.is_link(id) or not network.has_cover(id):
			continue
		var p: Vector3 = network.get_point(id)
		for other: int in network.points_near(p, 22.0):
			var q: Vector3 = network.get_point(other)
			var d: float = Vector2(q.x - p.x, q.z - p.z).length()
			if network.is_link(other) or d < 14.0 or absf(q.y - p.y) > 0.5:
				continue
			# Gracz widzi strażnika stojącego trochę obok osłony.
			var query := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.6, q + Vector3.UP * 1.6, 1)
			if not space.intersect_ray(query).is_empty():
				continue
			# Niska osłona (attyka) od strony gracza: strażnik kuca w miejscu.
			if network.cover_from(id, q - p) == PatrolNetwork.Cover.LOW:
				return [p, q]
	return []


func _roof_point(edge_point: Vector3, inward: Vector3, run: float, level: float) -> Vector3:
	var p: Vector3 = edge_point + inward * (run + 2.0)
	p.y = level
	return p


func _spawn_guard(pos: Vector3) -> GuardEnemy:
	var guard := GUARD_SCENE.instantiate() as GuardEnemy
	guard.position = pos + Vector3.UP * 0.05
	guard.respawn_time = 0.0
	_city.add_child(guard)
	return guard


func _frames(count: int) -> void:
	for k: int in count:
		await get_tree().physics_frame


func _check(ok: bool, label: String) -> void:
	if ok:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)


func _finish() -> void:
	if _failures == 0:
		print("TESTS PASSED (0 failures)")
	else:
		print("TESTS FAILED (%d failures)" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)
