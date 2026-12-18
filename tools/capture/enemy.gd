extends Node3D
## Zrzuty jednego wroga na pustej scenie (bez gracza, wróg stoi spokojnie): przód, bok, tył, 3/4
## i zbliżenie z góry. Z `--damage` odstrzela po kolei części, które da się zniszczyć (zrzut po każdej).
## Użycie:
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --resolution 1280x720 \
##     --fixed-fps 60 res://tools/capture/enemy.tscn -- --enemy=guard --out=/katalog [--damage]
## Wrogowie: guard, hound, drone, turret, mech, transmitter.

const SCENES: Dictionary = {
	"guard": "res://scenes/enemies/guard.tscn",
	"hound": "res://scenes/enemies/hound.tscn",
	"drone": "res://scenes/enemies/drone.tscn",
	"turret": "res://scenes/enemies/turret.tscn",
	"mech": "res://scenes/enemies/mech.tscn",
}
## Kamera: [kąt wokół wroga w stopniach (0 = przód), wysokość jako ułamek rozmiaru, odległość × rozmiar].
const VIEWS: Dictionary = {
	"front": [0.0, 0.55, 1.0],
	"side": [90.0, 0.55, 1.0],
	"back": [180.0, 0.55, 1.0],
	"three_quarter": [35.0, 0.75, 1.0],
	"top_close": [-30.0, 1.3, 0.6],
}

var _out_dir: String = "user://"
var _camera: Camera3D


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var kind: String = "guard"
	var damage: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
		elif arg.begins_with("--enemy="):
			kind = arg.substr(8)
		elif arg == "--damage":
			damage = true
	Inventory.autosave = false
	Inventory.reset()
	_build_stage()
	var enemy: Enemy = _spawn(kind)
	if enemy == null:
		push_error("nieznany wróg: " + kind)
		get_tree().quit(1)
		return
	await _frames(30)
	var bounds: AABB = _bounds(enemy)
	for view: String in VIEWS:
		_aim(bounds, VIEWS[view] as Array)
		await _frames(3)
		await _shot("%s_%s" % [kind, view])
	if damage:
		_aim(bounds, VIEWS["three_quarter"] as Array)
		for part: EnemyPart in enemy.find_children("*", "EnemyPart", true, false):
			if part.part_health <= 0.0 or part.is_crit_zone or not enemy.is_alive():
				continue
			var hit := HitResult.new()
			hit.position = part.global_position
			hit.damage = 0.0
			hit.part_destroyed = true
			enemy.on_part_hit(part, hit, Vector3.UP, Vector3.ZERO)
			await _frames(20)
			await _shot("%s_damage_%s" % [kind, part.part_name])
	get_tree().quit()


func _spawn(kind: String) -> Enemy:
	var enemy: Enemy
	if kind == "transmitter":
		enemy = TransmitterEnemy.new()
	elif SCENES.has(kind):
		enemy = (load(SCENES[kind] as String) as PackedScene).instantiate() as Enemy
	if enemy == null:
		return null
	enemy.respawn_time = 0.0
	add_child(enemy)
	if enemy is DroneEnemy:
		enemy.global_position = Vector3(0, 0.8, 0)
	return enemy


func _bounds(enemy: Enemy) -> AABB:
	var box: AABB = AABB(enemy.global_position, Vector3.ZERO)
	for node: Node in enemy.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.is_visible_in_tree():
			box = box.merge(mi.global_transform * mi.get_aabb())
	return box


func _aim(bounds: AABB, view: Array) -> void:
	var size: float = maxf(bounds.size.length(), 0.5)
	var center: Vector3 = bounds.get_center()
	var angle: float = deg_to_rad(view[0] as float)
	var dir := Vector3(sin(angle), 0.0, -cos(angle))
	var dist: float = size * 1.25 * (view[2] as float)
	_camera.global_position = center + dir * dist + Vector3.UP * (size * (view[1] as float) - bounds.size.y * 0.5)
	_camera.look_at(center)


func _build_stage() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.42, 0.45, 0.5)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.58, 0.63)
	e.ambient_light_energy = 0.8
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	shape.shape = box
	floor_body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	mesh.mesh = bm
	floor_body.add_child(mesh)
	floor_body.position = Vector3(0, -0.5, 0)
	add_child(floor_body)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	add_child(_camera)
	_camera.make_current()


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out_dir + "/" + shot_name + ".png")
	print("saved ", shot_name)
