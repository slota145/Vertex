class_name TurretEnemy
extends Enemy
## Wieżyczka na dachu: stoi w miejscu i obraca głowicę za graczem z ograniczoną prędkością, więc szybki
## ruch (linki, bieg po ścianie) ją wyprzedza. Przed serią celuje laserem (ostrzeżenie), strzela wzdłuż lufy.
## Części: podstawa i obudowa (bez zniszczenia), tarcza z przodu (gruba, chroni sensor od frontu),
## lufa (odstrzelenie = rozbrojenie), sensor na grzbiecie (krytyk — zniszczenie zabija; łatwo od tyłu
## i z góry). Model z Blendera (`tools/blender/build_turret.py`): jarzmo obraca się z głowicą, obudowa,
## tarcza, sensor i lufy także pochylają; dwie lufy strzelają na zmianę z odrzutem, laser wychodzi z emitera.

const COLOR_LASER := Color(1.0, 0.3, 0.2)
const COLOR_GRAPHITE := Color(0.2, 0.21, 0.23)
const HEAD_HEIGHT: float = 1.15
const MODEL_PATH: String = "res://assets/models/enemies/turret.glb"
## Odrzut lufy po strzale: przesunięcie do tyłu (m) i czas powrotu (s).
const RECOIL_DISTANCE: float = 0.07
const RECOIL_RETURN: float = 0.11
const GUN_NODES: Array[String] = ["gun_top", "gun_bottom"]
const MUZZLE_NODES: Array[String] = ["muzzle", "muzzle_2"]

@export_group("Parts")
@export var sensor_health: float = 35.0
@export var barrel_health: float = 45.0
@export var shield_health: float = 110.0

@export_group("Aim")
## Prędkość obrotu głowicy (rad/s) w poziomie i w pionie.
@export var yaw_speed: float = 1.6
@export var pitch_speed: float = 1.2
@export var min_pitch_deg: float = -60.0
@export var max_pitch_deg: float = 75.0
## Seria rusza tylko, gdy lufa jest tak blisko kierunku na gracza.
@export var fire_cone_deg: float = 7.0
## Po rozbrojeniu albo utracie gracza głowica wraca powoli do skanowania okolicy.
@export var scan_speed: float = 0.4

var _head: Node3D
var _barrel_pivot: Node3D
var _laser: MeshInstance3D
## Wylot emitera lasera (pod lufami).
var _laser_origin: Node3D
## Jarzmo (obraca się z głowicą, nie jest częścią do odstrzelenia).
var _yoke: Node3D
var _guns: Array[Node3D] = []
var _gun_rest: Array[Vector3] = []
## Wyloty luf w układzie `barrel.visual`; `_muzzle` skacze między nimi (strzały na zmianę).
var _muzzle_points: Array[Vector3] = []
var _recoil: Array[float] = [0.0, 0.0]
var _next_gun: int = 0
var _laser_material: StandardMaterial3D
var _yaw: float = 0.0
var _pitch: float = 0.0
var _scan_time: float = 0.0


func _ready() -> void:
	# Przykręcona do dachu: psi-pchnięcie tylko rani.
	knockback_resist = 1.0
	# Obrót z miasta to kierunek głowicy; korpus stoi prosto (podstawa jest symetryczna).
	_yaw = rotation.y
	rotation.y = 0.0
	_scan_time = randf() * 10.0
	super._ready()


func _physics_process(delta: float) -> void:
	if _dead or not _find_player():
		return
	_update_recoil(delta)
	_update_sight(delta)
	if is_alert and _sees_player:
		_track(_target_pos() + Vector3(0, 1.1, 0), delta)
	elif not is_alert:
		_scan_time += delta
		_turn_to(_yaw + scan_speed * delta * signf(sin(_scan_time * 0.3)), 0.0, delta)
	if is_alert:
		_update_weapon(delta)
	_update_laser()


func get_aim_point() -> Vector3:
	return global_position + Vector3(0, HEAD_HEIGHT, 0)


## Kierunek lufy (do testów i strzału).
func get_barrel_direction() -> Vector3:
	if _barrel_pivot == null:
		return Vector3.FORWARD
	return -_barrel_pivot.global_basis.z


func _create_collision() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 1.5, 1.0)
	shape.shape = box
	shape.position.y = 0.75
	add_child(shape)


func _get_eye_position() -> Vector3:
	var sensor: EnemyPart = get_part(&"sensor")
	if sensor != null and not sensor.destroyed:
		return sensor.global_position
	return get_aim_point()


func _can_fire() -> bool:
	if not super._can_fire():
		return false
	var to_player: Vector3 = (_target_pos() + Vector3(0, 1.1, 0) - _muzzle.global_position).normalized()
	return get_barrel_direction().angle_to(to_player) < deg_to_rad(fire_cone_deg)


func _shot_direction(_from: Vector3) -> Vector3:
	return get_barrel_direction()


func can_be_hijacked() -> bool:
	return is_alive() and is_armed


func _part_kills(part: EnemyPart) -> bool:
	return part.part_name == &"sensor"


func _on_part_broken(part: EnemyPart) -> void:
	if part.part_name == &"barrel":
		is_armed = false
		_stop_firing()


func _on_died() -> void:
	if is_instance_valid(_laser):
		_laser.visible = false
	# Jarzmo nie jest częścią: odpada razem z resztą wraku.
	if is_instance_valid(_yoke):
		Fx.debris(_yoke, Vector3(0.6, 0.6, 0.4), Vector3(randf_range(-1, 1), 4.0, randf_range(-1, 1)))
		_yoke = null


## Strzały na zmianę z obu luf: wylot przeskakuje na następną lufę, która cofa się z odrzutem.
func _shoot() -> void:
	_kick_barrel()
	super._shoot()


func _kick_barrel() -> void:
	if _guns.is_empty():
		return
	var i: int = _next_gun
	_next_gun = (_next_gun + 1) % _guns.size()
	_recoil[i] = 1.0
	if i < _muzzle_points.size() and is_instance_valid(_muzzle):
		_muzzle.position = _muzzle_points[i]
	_apply_recoil()


func _update_recoil(delta: float) -> void:
	for i: int in _recoil.size():
		_recoil[i] = move_toward(_recoil[i], 0.0, delta / RECOIL_RETURN)
	_apply_recoil()


func _apply_recoil() -> void:
	for i: int in _guns.size():
		if is_instance_valid(_guns[i]):
			# Szybki skok do tyłu, płynny powrót (krzywa łagodna przy zerze).
			var k: float = _recoil[i] * _recoil[i] * (3.0 - 2.0 * _recoil[i])
			_guns[i].position = _gun_rest[i] + Vector3(0, 0, RECOIL_DISTANCE * k)


## Obrót głowicy w stronę punktu, z ograniczoną prędkością.
func _track(point: Vector3, delta: float) -> void:
	var from: Vector3 = global_position + Vector3(0, HEAD_HEIGHT, 0)
	var to: Vector3 = point - from
	var yaw: float = atan2(-to.x, -to.z)
	var pitch: float = atan2(to.y, Vector2(to.x, to.z).length())
	_turn_to(yaw, pitch, delta)


func _turn_to(yaw: float, pitch: float, delta: float) -> void:
	var dy: float = wrapf(yaw - _yaw, -PI, PI)
	_yaw += clampf(dy, -yaw_speed * delta, yaw_speed * delta)
	pitch = clampf(pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	_pitch = move_toward(_pitch, pitch, pitch_speed * delta)
	if _head != null:
		_head.rotation.y = _yaw
		_barrel_pivot.rotation.x = _pitch


## Laser celownika: widoczny podczas ostrzeżenia przed serią, sięga do pierwszej przeszkody.
func _update_laser() -> void:
	if not is_instance_valid(_laser) or not is_instance_valid(_laser_origin):
		return
	var aiming: bool = _telegraph_left > 0.0 and is_armed
	_laser.visible = aiming
	if not aiming:
		return
	var from: Vector3 = _laser_origin.global_position
	var to: Vector3 = from + get_barrel_direction() * 80.0
	var query := PhysicsRayQueryParameters3D.create(from, to, 1 | 2, [get_rid()])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	var length: float = 80.0 if hit.is_empty() else from.distance_to(hit["position"] as Vector3)
	_laser.scale = Vector3(1.0, 1.0, length)
	_laser.position = Vector3(0, 0, -length * 0.5)
	var progress: float = 1.0 - _telegraph_left / telegraph_time
	_laser_material.albedo_color = Color(COLOR_LASER, lerpf(0.25, 0.8, progress))


func _build_body() -> void:
	_guns.clear()
	_gun_rest.clear()
	_muzzle_points.clear()
	_recoil = [0.0, 0.0]
	_next_gun = 0
	var dark: StandardMaterial3D = _material(COLOR_GRAPHITE)
	var model: Node3D = _load_model(MODEL_PATH)
	var head_offset := Vector3(0, HEAD_HEIGHT, 0)

	var base: EnemyPart = _add_part(&"base", Vector3(0, 0.4, 0), Vector3(0.9, 0.8, 0.9), 0.5, false, -1.0)
	_attach_model_node(model, "base", base, dark)

	# Głowica obraca się w poziomie, lufa z tarczą i sensorem — także w pionie.
	_head = Node3D.new()
	_head.position = head_offset
	_head.rotation.y = _yaw
	_rig.add_child(_head)
	_barrel_pivot = Node3D.new()
	_barrel_pivot.rotation.x = _pitch
	_head.add_child(_barrel_pivot)

	var housing: EnemyPart = _attach(_add_part(&"housing", Vector3.ZERO, Vector3(0.7, 0.45, 0.6), 0.7, false, -1.0))
	_attach_head_node(model, "housing", housing, dark)
	# Jarzmo: błyska razem z obudową, ale wisi na głowicy (bez pochylania).
	_yoke = _attach_model_node(model, "yoke", housing, dark)
	if _yoke != null:
		var rest: Transform3D = Transform3D(Basis.IDENTITY, housing.position) * _yoke.transform
		_yoke.reparent(_head, false)
		_yoke.transform = Transform3D(Basis.IDENTITY, -head_offset) * rest

	var sensor: EnemyPart = _attach(_add_part(&"sensor", Vector3(0, 0.3, 0.08), Vector3(0.26, 0.18, 0.26), 2.2,
			true, sensor_health))
	_attach_head_node(model, "sensor", sensor, dark)

	var shield: EnemyPart = _attach(_add_part(&"shield", Vector3(0, 0.05, -0.38), Vector3(0.95, 0.75, 0.1), 0.35,
			false, shield_health))
	_attach_head_node(model, "shield", shield, dark)

	var barrel: EnemyPart = _attach(_add_part(&"barrel", Vector3(0, -0.05, -0.7), Vector3(0.2, 0.2, 0.7), 0.8,
			false, barrel_health))
	# Znaczniki są dziećmi węzła lufy: odczytać je, zanim węzeł opuści model.
	var to_visual: Vector3 = -head_offset - barrel.position
	for marker: String in MUZZLE_NODES:
		_muzzle_points.append(_model_point(model, marker) + to_visual)
	var laser_point: Vector3 = _model_point(model, "laser") + to_visual
	var barrel_node: Node3D = _attach_head_node(model, "barrel", barrel, dark)
	for i: int in GUN_NODES.size():
		var gun: Node3D = barrel_node.find_child(GUN_NODES[i], true, false) as Node3D if barrel_node != null else null
		if gun != null:
			_guns.append(gun)
			_gun_rest.append(gun.position)
	_muzzle = Node3D.new()
	_muzzle.position = _muzzle_points[0]
	barrel.visual.add_child(_muzzle)
	_laser_origin = Node3D.new()
	_laser_origin.position = laser_point
	barrel.visual.add_child(_laser_origin)
	model.free()

	_laser_material = StandardMaterial3D.new()
	_laser_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_material.albedo_color = Color(COLOR_LASER, 0.5)
	var beam := BoxMesh.new()
	beam.size = Vector3(0.02, 0.02, 1.0)
	_laser = MeshInstance3D.new()
	_laser.mesh = beam
	_laser.material_override = _laser_material
	_laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_laser.visible = false
	_laser_origin.add_child(_laser)


## Węzeł modelu dla części na głowicy: siatki są w układzie wieżyczki, a część wisi na osi obrotu.
func _attach_head_node(model: Node3D, node_name: String, part: EnemyPart, dark: Material) -> Node3D:
	var node: Node3D = _attach_model_node(model, node_name, part, dark)
	if node != null:
		node.position -= Vector3(0, HEAD_HEIGHT, 0)
	return node


## Przenosi część z korpusu na obracaną lufę (pozycja względem osi obrotu głowicy).
func _attach(part: EnemyPart) -> EnemyPart:
	_rig.remove_child(part)
	_barrel_pivot.add_child(part)
	return part
