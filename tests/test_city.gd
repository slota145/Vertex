extends Node
## Test miasta „średniego poziomu”: kładki na poziomie dachów (także pochyłe) da się przejść pieszo
## z bazy na sąsiedni dach, attyki nie blokują wejścia na dach, a geometria jest scalona.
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
	var grid: int = _city.get("grid_size") as int
	var base_index: int = (grid / 2) * grid + grid / 2
	var from_base: Array[Dictionary] = []
	var sloped: int = 0
	for walkway: Dictionary in walkways:
		if int(walkway["from"]) == base_index or int(walkway["to"]) == base_index:
			from_base.append(walkway)
		if absf((walkway["start"] as Vector3).y - (walkway["end"] as Vector3).y) > 1.0:
			sloped += 1
	_check(walkways.size() >= 12, "kładki na poziomie dachów: %d" % walkways.size())
	_check(from_base.size() >= 3, "baza ma kładki do sąsiadów: %d" % from_base.size())
	_check(sloped > 0, "część kładek to pochylnie między różnymi wysokościami: %d" % sloped)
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
		await _walk_across(walkway, base_index)

	# Najbardziej stroma kładka w mieście, pod górę.
	var steepest: Dictionary = walkways[0]
	for walkway: Dictionary in walkways:
		if absf((walkway["start"] as Vector3).y - (walkway["end"] as Vector3).y) \
				> absf((steepest["start"] as Vector3).y - (steepest["end"] as Vector3).y):
			steepest = walkway
	var uphill_from: int = int(steepest["from"]) if (steepest["start"] as Vector3).y < (steepest["end"] as Vector3).y \
			else int(steepest["to"])
	await _walk_across(steepest, uphill_from)

	await _test_parapet_mantle(walkways[0])

	print("TESTS %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


## Przejście kładką z budynku `from_index` na drugi koniec.
func _walk_across(walkway: Dictionary, from_index: int) -> void:
	var buildings: Array[AABB] = _city.get("_buildings") as Array[AABB]
	var start: Vector3 = walkway["start"] as Vector3
	var end: Vector3 = walkway["end"] as Vector3
	var target: AABB = buildings[int(walkway["to"])]
	if int(walkway["to"]) == from_index:
		var swap: Vector3 = start
		start = end
		end = swap
		target = buildings[int(walkway["from"])]
	var dir := Vector3(end.x - start.x, 0.0, end.z - start.z).normalized()
	_player.respawn()
	await _frames(2)
	_player.global_position = start - dir * 2.5 + Vector3.UP * 0.1
	_player.velocity = Vector3.ZERO
	_player.set_view_angles(atan2(-dir.x, -dir.z), 0.0)
	await _frames(5)
	Input.action_press(&"move_forward")
	var span: float = Vector2(end.x - start.x, end.z - start.z).length()
	await _frames(int((span + 7.0) / _player.walk_speed * 60.0) + 30)
	Input.action_release(&"move_forward")
	await _frames(10)
	var p: Vector3 = _player.global_position
	var on_target: bool = p.x > target.position.x and p.x < target.end.x and p.z > target.position.z \
			and p.z < target.end.z and absf(p.y - target.end.y) < 0.5
	_check(on_target and _player.is_on_floor(),
			"pieszo przez kładkę (%.0f m, różnica wysokości %.0f m) na sąsiedni dach" % [span, end.y - start.y])


## Gracz wisi przy ścianie tuż pod krawędzią z attyką i trzyma „do przodu”: ląduje na dachu za attyką.
func _test_parapet_mantle(walkway: Dictionary) -> void:
	var buildings: Array[AABB] = _city.get("_buildings") as Array[AABB]
	var gaps: Dictionary = _city.get("_gaps") as Dictionary
	var index: int = int(walkway["to"])
	var roof: AABB = buildings[index]
	var edge: int = -1
	for candidate: int in 4:
		var used: bool = false
		for gap: Vector3 in gaps.get(index, []) as Array:
			used = used or int(gap.x) == candidate
		if not used:
			edge = candidate
			break
	_check(edge >= 0, "dach ma krawędź z attyką bez kładki")
	if edge < 0:
		return
	var center: Vector3 = roof.get_center()
	var outward: Vector3 = [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK][edge]
	var half: float = roof.size.x * 0.5 if edge <= 1 else roof.size.z * 0.5
	var lateral := Vector3(outward.z, 0.0, outward.x) * 5.0
	var pos: Vector3 = center + outward * (half + 0.45) + lateral
	pos.y = roof.end.y - 1.2
	_player.global_position = pos
	_player.velocity = Vector3.ZERO
	_player.set_view_angles(atan2(outward.x, outward.z), 0.0)
	Input.action_press(&"move_forward")
	await _frames(60)
	Input.action_release(&"move_forward")
	await _frames(10)
	var p: Vector3 = _player.global_position
	var inside: bool = p.x > roof.position.x + RooftopKit.PARAPET_THICKNESS and p.x < roof.end.x - RooftopKit.PARAPET_THICKNESS \
			and p.z > roof.position.z + RooftopKit.PARAPET_THICKNESS and p.z < roof.end.z - RooftopKit.PARAPET_THICKNESS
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
