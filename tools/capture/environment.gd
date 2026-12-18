extends Node
## Zrzuty otoczenia do porównań z konceptami (baza G1/G2, dachy A3/F4, wnętrza, ulica, panorama A1).
## Wrogowie stoją, HUD jest ukryty, broń widać tylko w widokach z perspektywy gracza.
## Użycie (Forward+ wymaga Vulkana; w kontenerze działa programowy lavapipe):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver vulkan --resolution 1280x720 \
##       res://tools/capture/environment.tscn -- --out=/katalog [--views=base_hall,roof,...]
## Bez Vulkana: --rendering-driver opengl3 (renderer Compatibility, bez SSAO/SSIL/mgły objętościowej).

const VIEWS: Array[String] = ["base_hall", "base_mezz", "base_gate", "base_outside", "roof", "roof_sun", "room",
		"tunnel", "street", "canyon", "alley", "overview", "overview_sun"]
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

func _view_street() -> void:
	var step: float = _level.block_size + _level.street_width
	var center: Vector3 = _base()["gate"] as Vector3
	var mid: int = _level.grid_size / 2
	var offset: float = (_level.grid_size - 1) * 0.5
	var cell := Vector3((mid - offset) * step, 0.0, (mid - offset) * step)
	var spot := Vector3(cell.x + step * 0.5, 0.0, cell.z + step * 1.0)
	if spot.distance_to(Vector3(center.x, 0.0, center.z)) < 1.0:
		spot.x += 1.0
	await _stand(spot, spot + Vector3(0.0, 55.0, -90.0), false)
	await _shot("street")


## Kanion ulicy z połowy wysokości (kable, rury, poziom ulicy), z dala od bazy.
func _view_canyon() -> void:
	var step: float = _level.block_size + _level.street_width
	var mid: int = _level.grid_size / 2
	var offset: float = (_level.grid_size - 1) * 0.5
	var x: float = (mid + 1.5 - offset) * step
	var z: float = (mid + 1.0 - offset) * step
	await _fly(Vector3(x, 20.0, z), Vector3(x, 6.0, z - step * 2.5))
	await _shot("canyon")


## Ulica z poziomu przechodnia, wzdłuż (stragany, światła, para).
func _view_alley() -> void:
	var step: float = _level.block_size + _level.street_width
	var mid: int = _level.grid_size / 2
	var offset: float = (_level.grid_size - 1) * 0.5
	var x: float = (mid + 1.5 - offset) * step
	var z: float = (mid + 1.0 - offset) * step
	await _stand(Vector3(x - 2.0, 0.0, z), Vector3(x, 4.0, z - step * 2.0), true)
	await _shot("alley")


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
