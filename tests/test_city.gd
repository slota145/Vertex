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
	var sloped: int = 0
	var doors: int = 0
	for walkway: Dictionary in walkways:
		if int(walkway["from"]) == base_index or int(walkway["to"]) == base_index:
			from_base.append(walkway)
		if absf((walkway["start"] as Vector3).y - (walkway["end"] as Vector3).y) > 1.0:
			sloped += 1
		if walkway["kind"] == "door":
			doors += 1
	var rooms: int = 0
	var tunnels: Array[Dictionary] = []
	var room_list: Array[Dictionary] = []
	var annexes: int = 0
	var merged: int = 0
	for block: CityBlock in blocks:
		annexes += int(block.has_annex())
		merged += int(block.cells.size() > 1)
		for storey: InteriorFloor in block.floors:
			if storey.kind == InteriorFloor.Kind.TUNNEL:
				tunnels.append({"block": block, "floor": storey})
			else:
				rooms += 1
				room_list.append({"block": block, "floor": storey})
	print("  kładki %d (do drzwi %d), z bazy %d, pomieszczenia %d, tunele %d, przybudówki %d, duże dachy %d" \
			% [walkways.size(), doors, from_base.size(), rooms, tunnels.size(), annexes, merged])
	_check(walkways.size() >= 8, "kładki: %d" % walkways.size())
	_check(doors >= 3, "kładki do drzwi w wyższych budynkach: %d" % doors)
	_check(from_base.size() >= 3, "baza ma kładki do sąsiadów: %d" % from_base.size())
	_check(sloped > 0, "część kładek to pochylnie między różnymi wysokościami: %d" % sloped)
	_check(rooms >= 3, "pomieszczenia w budynkach: %d" % rooms)
	_check(tunnels.size() >= 2, "tunele przez budynki: %d" % tunnels.size())
	_check(annexes >= 2, "niższe przybudówki przy wysokich budynkach: %d" % annexes)
	_check(merged >= 2, "duże dachy na kilka komórek: %d" % merged)
	var bodies: int = 0
	for child: Node in _city.get_children():
		if child is StaticBody3D:
			bodies += 1
	_check(Merchant.find_near(_player) == null, "na starcie [F] otwiera warsztat, nie handlarza")
	_check(bodies < 80, "geometria scalona w kawałki (%d ciał statycznych)" % bodies)

	# Przejście pieszo z bazy kładką na sąsiedni dach (najbardziej stroma z kładek bazy).
	from_base.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return absf((a["start"] as Vector3).y - (a["end"] as Vector3).y) \
				> absf((b["start"] as Vector3).y - (b["end"] as Vector3).y))
	for walkway: Dictionary in from_base.slice(0, 2):
		await _walk_across(walkway, int(walkway["from"]) != base_index)

	# Najbardziej stroma kładka dachowa w mieście, pod górę.
	var steepest: Dictionary = {}
	for walkway: Dictionary in walkways:
		if walkway["kind"] == "roof" and (steepest.is_empty() or _rise(walkway) > _rise(steepest)):
			steepest = walkway
	await _walk_across(steepest, (steepest["start"] as Vector3).y > (steepest["end"] as Vector3).y)

	# Z dachu kładką do drzwi wyższego budynku.
	for walkway: Dictionary in walkways:
		if walkway["kind"] == "door" and (walkway["from_box"] as AABB).end.y - 0.01 <= (walkway["start"] as Vector3).y:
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

	print("TESTS %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _rise(walkway: Dictionary) -> float:
	return absf((walkway["start"] as Vector3).y - (walkway["end"] as Vector3).y)


## Przejście kładką pieszo; `reverse` = od końca `end` do `start`. Cel: gracz stoi na docelowym dachu
## albo w budynku na wysokości końca kładki.
func _walk_across(walkway: Dictionary, reverse: bool) -> void:
	var start: Vector3 = walkway["start"] as Vector3
	var end: Vector3 = walkway["end"] as Vector3
	var target: AABB = walkway["to_box"] as AABB
	if reverse:
		start = walkway["end"] as Vector3
		end = walkway["start"] as Vector3
		target = walkway["from_box"] as AABB
	var dir := Vector3(end.x - start.x, 0.0, end.z - start.z).normalized()
	var span: float = Vector2(end.x - start.x, end.z - start.z).length()
	await _walk(start - dir * 2.5, dir, span + 7.0)
	var p: Vector3 = _player.global_position
	var on_target: bool = _inside_xz(p, target) and absf(p.y - end.y) < 0.5
	_check(on_target and _player.is_on_floor(), "pieszo przez kładkę %s (%.0f m, różnica wysokości %.0f m)" \
			% [walkway["kind"], span, end.y - start.y])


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
		target_y = far.y
		distance = Vector2(far.x - entry.x, far.z - entry.z).length() + 5.0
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
		var used: bool = candidate == block.annex_edge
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
	var pos: Vector3 = CityBlock.edge_point(roof, edge, (span.x + span.y) * 0.5 + 5.0, roof.end.y - 1.2) + outward * 0.45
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


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   " + label)
	else:
		_failures += 1
		print("  FAIL " + label)
