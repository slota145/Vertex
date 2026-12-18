class_name Outpost
extends Node3D
## Posterunek wrogów na dachu (koncept J14): załoga (strażnicy, wieżyczki, dron, czasem psy) bez
## odradzania, wspólny alarm, posiłki dronów z najbliższego niezdobytego posterunku, zdobycie (cała
## załoga zniszczona = nagroda, skrzynki z zamkiem CAPTURE otwarte) i powrót załogi po `recapture_time`,
## gdy gracz jest daleko. Wystrój buduje `OutpostKit`, stawia i obsadza go `GrayboxCity`.

signal alarmed
signal captured
signal recaptured

enum State { CALM, ALARM, CAPTURED }

const GROUP: StringName = &"outpost"
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")
const TURRET_SCENE: PackedScene = preload("res://scenes/enemies/turret.tscn")
const DRONE_SCENE: PackedScene = preload("res://scenes/enemies/drone.tscn")
const HOUND_SCENE: PackedScene = preload("res://scenes/enemies/hound.tscn")
const NAMES: Array[String] = ["ALFA", "BRAVO", "CHARLIE", "DELTA", "ECHO", "FOXTROT", "GOLF", "HOTEL"]
## Drony nad lądowiskiem i posiłki wiszą tyle nad dachem.
const DRONE_HOVER: float = 9.0
const COLOR_CALM := Color(0.85, 0.92, 1.0)
const COLOR_ALARM := Color(1.0, 0.2, 0.12)

var data: OutpostData
var index: int = 0
var state: State = State.CALM
## Prostokąt dachu pod nogami (patrol strażników, znacznik).
var roof: AABB
var pad: Vector3 = Vector3.INF
var members: Array[Enemy] = []
## Skrzynki posterunku (otwierają się po zdobyciu, wracają do zamknięcia po odbiciu).
var containers: Array[Node3D] = []

var _alarm_left: float = 0.0
var _reinforce_left: float = 0.0
var _captured_time: float = 0.0
var _lights: Array[SpotLight3D] = []


## `plan` = wynik `OutpostKit.build`.
func setup(outpost_data: OutpostData, outpost_index: int, roof_box: AABB, plan: Dictionary) -> void:
	data = outpost_data
	index = outpost_index
	roof = roof_box
	pad = plan.get("pad", Vector3.INF) as Vector3
	name = "Outpost%d" % index
	position = Vector3(roof.get_center().x, roof.end.y, roof.get_center().z)
	add_to_group(GROUP)
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		for xform: Transform3D in plan.get("floods", [] as Array[Transform3D]) as Array[Transform3D]:
			_add_light(xform, 26.0, 50.0, 5.0)
		var tower: Vector3 = plan.get("tower", Vector3.INF) as Vector3
		if tower.is_finite():
			var target: Vector3 = position + (position - tower) * Vector3(1, 0, 1) * 0.2
			_add_light(Transform3D.IDENTITY.looking_at(target - tower, Vector3.UP).translated(tower), 40.0, 28.0, 7.0)
	_set_light_color(COLOR_CALM)


static func find_all(tree: SceneTree) -> Array[Outpost]:
	var result: Array[Outpost] = []
	for node: Node in tree.get_nodes_in_group(GROUP):
		result.append(node as Outpost)
	return result


func get_display_name() -> String:
	return "POSTERUNEK " + NAMES[index % NAMES.size()]


func is_captured() -> bool:
	return state == State.CAPTURED


func is_alarmed() -> bool:
	return state == State.ALARM


func get_marker_position() -> Vector3:
	return position + Vector3.UP * 4.0


func get_alive_count() -> int:
	var alive: int = 0
	for member: Enemy in members:
		if is_instance_valid(member) and member.is_alive():
			alive += 1
	return alive


## Prostokąt dachu zawiera punkt (xz, ±`height` od poziomu dachu).
func contains(point: Vector3, height: float = 6.0) -> bool:
	return point.x >= roof.position.x and point.x <= roof.end.x and point.z >= roof.position.z \
			and point.z <= roof.end.z and absf(point.y - roof.end.y) < height


## Obsadza posterunek: wieżyczki w miejscach z planu, strażnicy na punktach sieci na dachu, drony nad
## lądowiskiem, czasem stado psów. Węzły wrogów idą do rodzica (miasta), jak reszta wrogów.
func spawn_garrison(plan: Dictionary, network: PatrolNetwork, rng: RandomNumberGenerator) -> void:
	var host: Node = get_parent()
	var turret_spots: Array[Transform3D] = plan.get("turrets", [] as Array[Transform3D]) as Array[Transform3D]
	for k: int in mini(data.turrets, turret_spots.size()):
		var turret := TURRET_SCENE.instantiate() as TurretEnemy
		turret.transform = turret_spots[k]
		_add_member(host, turret)
	var points: Array[int] = []
	if network != null:
		for id: int in network.points_near(position, roof.size.length() * 0.5 + 1.0):
			if not network.is_link(id) and contains(network.get_point(id), 0.6):
				points.append(id)
	for k: int in range(points.size() - 1, 0, -1):
		var swap: int = rng.randi() % (k + 1)
		var tmp: int = points[k]
		points[k] = points[swap]
		points[swap] = tmp
	var taken: Array[Vector3] = []
	var guards: int = rng.randi_range(data.guards.x, data.guards.y)
	for id: int in points:
		if taken.size() >= guards:
			break
		var p: Vector3 = network.get_point(id)
		var crowded: bool = false
		for other: Vector3 in taken:
			crowded = crowded or other.distance_to(p) < 3.5
		if crowded:
			continue
		taken.append(p)
		var guard := GUARD_SCENE.instantiate() as GuardEnemy
		guard.position = p + Vector3.UP * 0.05
		guard.rotation.y = rng.randf() * TAU
		guard.patrol_zone = AABB(Vector3(roof.position.x, roof.end.y - 0.5, roof.position.z),
				Vector3(roof.size.x, 4.0, roof.size.z))
		_add_member(host, guard)
		guard.set_network(network)
	var hover: Vector3 = pad if pad.is_finite() else position
	for k: int in data.drones:
		var drone := DRONE_SCENE.instantiate() as DroneEnemy
		drone.position = hover + Vector3(k * 3.0, DRONE_HOVER + k * 1.5, 0.0)
		_add_member(host, drone)
	if network != null and rng.randf() < data.hound_chance:
		var spots: Array[int] = []
		for id: int in points:
			if spots.size() >= data.hound_pack_size:
				break
			var p: Vector3 = network.get_point(id)
			var free: bool = true
			for other: Vector3 in taken:
				free = free and other.distance_to(p) > 2.0
			if free:
				spots.append(id)
				taken.append(p)
		for id: int in spots:
			var hound := HOUND_SCENE.instantiate() as HoundEnemy
			hound.position = network.get_point(id) + Vector3.UP * 0.05
			hound.rotation.y = rng.randf() * TAU
			_add_member(host, hound)
			hound.set_network(network)


## Wysyła drony posiłków nad posterunek `target` (start nad własnym lądowiskiem).
func send_reinforcements(target: Outpost, count: int) -> void:
	var start: Vector3 = (pad if pad.is_finite() else position) + Vector3.UP * (DRONE_HOVER + 4.0)
	var home: Vector3 = (target.pad if target.pad.is_finite() else target.position) + Vector3.UP * DRONE_HOVER
	for k: int in count:
		var drone := DRONE_SCENE.instantiate() as DroneEnemy
		drone.position = start + Vector3(k * 3.0, k * 1.5, 0.0)
		drone.respawn_time = 0.0
		drone.patrol_home = home + Vector3(k * 4.0, 0.0, 0.0)
		get_parent().add_child(drone)


func _physics_process(delta: float) -> void:
	if data == null:
		return
	_reinforce_left = maxf(0.0, _reinforce_left - delta)
	match state:
		State.CALM:
			if _any_alert():
				_raise_alarm()
		State.ALARM:
			if _any_alert():
				_alarm_left = data.calm_time
			else:
				_alarm_left -= delta
				if _alarm_left <= 0.0:
					state = State.CALM
					_set_light_color(COLOR_CALM)
		State.CAPTURED:
			_captured_time += delta
			if _captured_time >= data.recapture_time and _player_far():
				_recapture()


func _add_member(host: Node, enemy: Enemy) -> void:
	enemy.respawn_time = 0.0
	host.add_child(enemy)
	members.append(enemy)
	enemy.died.connect(_on_member_died)


func _any_alert() -> bool:
	for member: Enemy in members:
		if is_instance_valid(member) and member.is_alive() and member.is_alert:
			return true
	return false


func _raise_alarm() -> void:
	state = State.ALARM
	_alarm_left = data.calm_time
	for member: Enemy in members:
		if is_instance_valid(member):
			member.alert()
	_set_light_color(COLOR_ALARM)
	alarmed.emit()
	EventBus.outpost_alarmed.emit(self)
	_call_reinforcements()


## Najbliższy niezdobyty posterunek w zasięgu wysyła drony (najwyżej raz na `reinforce_cooldown`).
func _call_reinforcements() -> void:
	if _reinforce_left > 0.0 or data.reinforce_drones <= 0:
		return
	var best: Outpost = null
	var best_dist: float = data.reinforce_range
	for other: Outpost in find_all(get_tree()):
		if other == self or other.is_captured():
			continue
		var dist: float = other.position.distance_to(position)
		if dist < best_dist:
			best_dist = dist
			best = other
	if best == null:
		return
	_reinforce_left = data.reinforce_cooldown
	best.send_reinforcements(self, data.reinforce_drones)
	EventBus.outpost_reinforced.emit(self, best)


func _on_member_died() -> void:
	if state != State.CAPTURED and get_alive_count() == 0:
		_capture()


func _capture() -> void:
	state = State.CAPTURED
	_captured_time = 0.0
	_set_light_color(Color.BLACK)
	Inventory.add_xp(data.capture_xp)
	Inventory.add_influence(data.capture_influence)
	Inventory.add_credits(data.capture_credits)
	for container: Node3D in containers:
		if is_instance_valid(container) and container.has_method(&"unlock"):
			container.call(&"unlock")
	captured.emit()
	EventBus.outpost_captured.emit(self)


## Korporacja odbija posterunek: załoga wraca, skrzynki znów zamknięte i pełne.
func _recapture() -> void:
	state = State.CALM
	for member: Enemy in members:
		if is_instance_valid(member):
			member.revive()
	for container: Node3D in containers:
		if is_instance_valid(container) and container.has_method(&"reset"):
			container.call(&"reset")
	_set_light_color(COLOR_CALM)
	recaptured.emit()
	EventBus.outpost_recaptured.emit(self)


func _player_far() -> bool:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	return player == null or player.global_position.distance_to(position) > data.recapture_min_distance


func _add_light(xform: Transform3D, angle: float, reach: float, energy: float) -> void:
	var light := SpotLight3D.new()
	light.spot_angle = angle
	light.spot_range = reach
	light.light_energy = energy
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 90.0
	light.distance_fade_length = 30.0
	add_child(light)
	light.global_transform = xform
	_lights.append(light)


## Czarny = światła zgaszone (posterunek zdobyty).
func _set_light_color(color: Color) -> void:
	for k: int in _lights.size():
		_lights[k].light_color = color
		_lights[k].visible = color != Color.BLACK
