class_name LootContainer
extends StaticBody3D
## Skrzynka z łupem (koncept J15): trzymanie „interact” przed nią otwiera wieko (albo drzwi), łup
## wypada przez `LootDropper`, kredyty i zapasy idą prosto do gracza. Zamki: przepustka, włamanie
## (alarm), zdobycie posterunku. Część skrzynek się odnawia, gdy gracz jest daleko.
## Celuje się w nią wzrokiem: `find_target()` (jedna na klatkę fizyki, dla HUD i `ContractManager`).

signal opened

const GROUP: StringName = &"loot_container"
const MODEL_PATH: String = "res://assets/models/props/loot_containers.glb"
## Zasięg i stożek (cos kąta) celowania w skrzynkę.
const REACH: float = 2.8
const AIM_DOT: float = 0.8
const LID_TIME: float = 0.45
## Odnowa czeka, aż gracz odejdzie tak daleko (m).
const REFILL_DISTANCE: float = 40.0
## Włamanie: co tyle sekund sygnał i alarm wrogów w zasięgu.
const HACK_PING: float = 1.0

## Siatki modeli (nazwa węzła → [Mesh, Transform3D]), wczytywane raz.
static var _meshes: Dictionary = {}
static var _target_frame: int = -1
static var _target: LootContainer

var data: ContainerData
var is_open: bool = false
## Zamek CAPTURE: zamknięta, dopóki posterunek nie padnie.
var locked: bool = false

var _lids: Array[Node3D] = []
var _lid_angles: Array[float] = []
var _loot_point: Vector3 = Vector3.ZERO
var _progress: float = 0.0
var _ping: float = 0.0
var _refill_left: float = 0.0
var _rng := RandomNumberGenerator.new()
var _tween: Tween


## Ustawia rodzaj przed dodaniem do drzewa.
func setup(container_data: ContainerData, seed_value: int = 0) -> void:
	data = container_data
	locked = data.lock == ContainerData.Lock.CAPTURE
	if seed_value != 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()


func _ready() -> void:
	add_to_group(GROUP)
	collision_layer = 1 | 64
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = data.size
	shape.shape = box
	shape.position = _box_center()
	add_child(shape)
	_build_model()


static func find_all(tree: SceneTree) -> Array[LootContainer]:
	var result: Array[LootContainer] = []
	for node: Node in tree.get_nodes_in_group(GROUP):
		result.append(node as LootContainer)
	return result


## Skrzynka, w którą celuje gracz (najbliższa w zasięgu i stożku wzroku), albo null.
static func find_target(tree: SceneTree) -> LootContainer:
	var frame: int = Engine.get_physics_frames()
	if frame == _target_frame and (_target == null or is_instance_valid(_target)):
		return _target
	_target_frame = frame
	_target = null
	var player := tree.get_first_node_in_group("player") as Player
	if player == null or not player.health.is_alive():
		return null
	var eye: Vector3 = player.camera.global_position
	var forward: Vector3 = -player.camera.global_basis.z
	var best: float = REACH
	for container: LootContainer in find_all(tree):
		var to: Vector3 = container.get_center() - eye
		var dist: float = to.length()
		if dist < best and (dist < 0.9 or forward.dot(to / dist) > AIM_DOT):
			best = dist
			_target = container
	return _target


func get_center() -> Vector3:
	return global_transform * _box_center()


## 0..1 postęp trzymania „interact”.
func get_progress() -> float:
	return clampf(_progress / maxf(data.open_time, 0.01), 0.0, 1.0)


## Powód, dla którego nie da się otworzyć (pusty = można).
func get_block_reason() -> String:
	if is_open:
		return "PUSTA"
	if locked:
		return "ZAMKNIĘTA · zdobądź posterunek"
	if data.lock == ContainerData.Lock.KEYCARD and Inventory.get_keycard_count() <= 0:
		return "ZAMKNIĘTA · potrzebna przepustka"
	return ""


## Napis podpowiedzi na HUD.
func get_prompt() -> String:
	var reason: String = get_block_reason()
	if not reason.is_empty():
		return "%s · %s" % [data.title, reason]
	var key: String = "przytrzymaj OTWÓRZ" if Platform.is_mobile else "przytrzymaj [F]"
	var verb: String = "otwórz"
	match data.lock:
		ContainerData.Lock.KEYCARD:
			verb = "otwórz przepustką (masz %d)" % Inventory.get_keycard_count()
		ContainerData.Lock.HACK:
			verb = "włam się (hałas)"
	return "%s · %s: %s" % [data.title, key, verb]


## Zamek CAPTURE zwolniony (posterunek zdobyty).
func unlock() -> void:
	locked = false


## Pełna i zamknięta jak na starcie (odnowa albo odbity posterunek).
func reset() -> void:
	is_open = false
	locked = data.lock == ContainerData.Lock.CAPTURE
	_progress = 0.0
	_animate_lids(0.0)


func _physics_process(delta: float) -> void:
	if data == null:
		return
	if is_open:
		if data.refill_time > 0.0:
			_refill_left -= delta
			var player := get_tree().get_first_node_in_group("player") as Node3D
			if _refill_left <= 0.0 and (player == null or player.global_position.distance_to(global_position) > REFILL_DISTANCE):
				reset()
		return
	var holding: bool = Input.is_action_pressed("interact") and find_target(get_tree()) == self \
			and get_block_reason().is_empty()
	if not holding:
		_progress = 0.0
		_ping = 0.0
		return
	if _progress == 0.0:
		Fx.play_sound_3d(Fx.BOLT_OPEN, get_center(), -6.0, 0.05)
	_progress += delta
	if data.lock == ContainerData.Lock.HACK:
		_ping -= delta
		if _ping <= 0.0:
			_ping = HACK_PING
			Fx.play_sound_3d(Fx.DRONE_BEEP, get_center(), -4.0, 0.05)
			_alert_nearby()
	if _progress >= data.open_time:
		_open()


func _open() -> void:
	if data.lock == ContainerData.Lock.KEYCARD and not Inventory.spend_keycard():
		return
	is_open = true
	_progress = 0.0
	_refill_left = data.refill_time
	_animate_lids(1.0)
	Fx.play_sound_3d(Fx.LOOT_PICKUP, get_center(), -2.0, 0.05)
	var drop: Vector3 = global_transform * _loot_point
	var dropper: LootDropper = LootDropper.find(get_tree())
	if dropper != null and data.loot_table != null:
		dropper.drop_at(drop + Vector3.UP * 0.4, data.loot_table)
	if data.credits.y > 0:
		Inventory.add_credits(_rng.randi_range(data.credits.x, data.credits.y))
	var medkits: int = 1 if _rng.randf() < data.medkit_chance else 0
	var gas: int = 1 if _rng.randf() < data.gas_can_chance else 0
	if medkits + gas > 0:
		Inventory.add_consumables(medkits, gas)
	opened.emit()
	EventBus.container_opened.emit(self)


func _alert_nearby() -> void:
	if data.alert_radius <= 0.0:
		return
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy != null and enemy.global_position.distance_to(global_position) < data.alert_radius:
			enemy.alert()


func _animate_lids(amount: float) -> void:
	if _tween != null:
		_tween.kill()
	if _lids.is_empty():
		return
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for k: int in _lids.size():
		var angle: float = deg_to_rad(_lid_angles[k]) * amount
		var target := Basis(data.lid_axis.normalized(), angle)
		_tween.tween_property(_lids[k], "basis", target, LID_TIME if amount > 0.0 else 0.01)


## Środek bryły: skrzynie stoją środkiem na podłodze, sprzęt ścienny ma tył w z = 0 (na ścianie).
func _box_center() -> Vector3:
	var wall: bool = data.mount_height > 0.0
	return Vector3(0.0, data.mount_height + data.size.y * 0.5, -data.size.z * 0.5 if wall else 0.0)


func _build_model() -> void:
	if _meshes.is_empty():
		_load_meshes()
	var lift := Vector3(0.0, data.mount_height, 0.0)
	var prefix: String = String(data.model)
	var body: Array = _meshes.get(prefix + "_body", []) as Array
	if not body.is_empty():
		var mesh := MeshInstance3D.new()
		mesh.mesh = body[0] as Mesh
		mesh.transform = (body[1] as Transform3D).translated(lift)
		add_child(mesh)
	for k: int in 2:
		var part: Array = _meshes.get(prefix + ("_lid" if k == 0 else "_lid2"), []) as Array
		if part.is_empty():
			continue
		var hinge := Node3D.new()
		hinge.position = (part[1] as Transform3D).origin + lift
		add_child(hinge)
		var lid := MeshInstance3D.new()
		lid.mesh = part[0] as Mesh
		lid.basis = (part[1] as Transform3D).basis
		hinge.add_child(lid)
		_lids.append(hinge)
		_lid_angles.append(data.lid_angle if k == 0 else data.lid2_angle)
	var loot: Array = _meshes.get(prefix + "_loot", []) as Array
	_loot_point = (loot[1] as Transform3D).origin + lift if not loot.is_empty() \
			else Vector3(0.0, data.mount_height + data.size.y, 0.0)
	# Łup wypada przed skrzynką (nie zostaje w środku zamkniętego pudła).
	_loot_point += Vector3(0.0, 0.0, -data.size.z * 0.5 - 0.35)


static func _load_meshes() -> void:
	var scene := load(MODEL_PATH) as PackedScene
	if scene == null:
		return
	var root: Node = scene.instantiate()
	for child: Node in root.find_children("*", "Node3D", true, false):
		var node := child as Node3D
		var mesh := node as MeshInstance3D
		_meshes[String(node.name)] = [mesh.mesh if mesh != null else null, node.transform]
	root.free()
