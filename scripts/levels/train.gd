class_name Train
extends Node3D
## Pociąg na wiadukcie kolejowym (J11): kilka wagonów (`AnimatableBody3D` na warstwie `world`, grupa
## `moving_platform`) jeździ tam i z powrotem po osi toru (`ViaductKit.track_points`): rozpędza się,
## hamuje przed końcem toru, stoi `dwell_time` i rusza w drugą stronę. Ciała synchronizują się z fizyką,
## więc gracz stojący na dachu jedzie razem z pociągiem, a linka zaczepiona o wagon jedzie za nim
## (`GrappleHook`: kotwica w układzie ruchomego ciała). Wygląd z prostych brył (nie jest geometrią miasta).

const GROUP: StringName = &"train"
## Grupa ruchomych ciał, o które linka zaczepia się w ich układzie.
const MOVING_GROUP: StringName = &"moving_platform"
const CAR_LENGTH: float = 17.0
const CAR_GAP: float = 1.4
const CAR_WIDTH: float = 3.1
const CAR_HEIGHT: float = 3.8
## Podłoga wagonu nad główką szyny (m).
const FLOOR: float = 0.55
## Rozstaw wózków (od środka wagonu): kierunek wagonu wyznacza cięciwa między nimi.
const BOGIE: float = 6.0

@export var car_count: int = 3
@export var max_speed: float = 16.0
@export var acceleration: float = 2.2
@export var dwell_time: float = 7.0
## Pociąg zawraca tyle metrów przed końcem toru.
@export var end_margin: float = 40.0

## Położenie środka czoła składu wzdłuż toru (m) i kierunek jazdy (+1 = od początku do końca toru).
var position_on_track: float = 0.0
var direction: float = 1.0
var speed: float = 0.0
var cars: Array[AnimatableBody3D] = []

var _points := PackedVector3Array()
var _lengths := PackedFloat32Array()
var _total: float = 0.0
var _dwell: float = 0.0


## Tor (punkty osi na wysokości główki szyny) i materiały. `start` = położenie czoła (m od początku toru).
func setup(track: PackedVector3Array, style: CityStyle, start: float = -1.0) -> void:
	_points = track
	_lengths.resize(track.size())
	_lengths[0] = 0.0
	for k: int in range(1, track.size()):
		_lengths[k] = _lengths[k - 1] + track[k - 1].distance_to(track[k])
	_total = _lengths[track.size() - 1]
	position_on_track = clampf(start if start >= 0.0 else _total * 0.4, _min_front(), _max_front())
	add_to_group(GROUP)
	for k: int in car_count:
		cars.append(_build_car(k, style))
	place_cars()


func get_length() -> float:
	return car_count * CAR_LENGTH + (car_count - 1) * CAR_GAP


## Prędkość składu w świecie (wzdłuż toru przy czole).
func get_velocity() -> Vector3:
	return _tangent(position_on_track) * speed * direction


## Punkt toru `s` metrów od początku (wysokość główki szyny).
func point_at(s: float) -> Vector3:
	s = clampf(s, 0.0, _total)
	var k: int = _segment(s)
	var t: float = (s - _lengths[k]) / maxf(0.001, _lengths[k + 1] - _lengths[k])
	return _points[k].lerp(_points[k + 1], t)


func _physics_process(delta: float) -> void:
	if _points.size() < 2:
		return
	if _dwell > 0.0:
		_dwell -= delta
		if _dwell <= 0.0:
			direction = -direction
		return
	var limit: float = _max_front() if direction > 0.0 else _min_front()
	var left: float = absf(limit - position_on_track)
	# Hamowanie tak, by stanąć na końcu: v² = 2·a·s.
	var target: float = minf(max_speed, sqrt(2.0 * acceleration * left))
	speed = move_toward(speed, target, acceleration * delta)
	position_on_track += speed * direction * delta
	if left <= 0.05 or (direction > 0.0 and position_on_track >= limit) or (direction < 0.0 and position_on_track <= limit):
		position_on_track = limit
		speed = 0.0
		_dwell = dwell_time
	place_cars()


## Czoło składu w kierunku +toru: ogon nie wychodzi przed `end_margin`, czoło nie dalej niż koniec − margines.
func _min_front() -> float:
	return end_margin + get_length()


func _max_front() -> float:
	return _total - end_margin


func place_cars() -> void:
	for k: int in cars.size():
		var center: float = position_on_track - CAR_LENGTH * 0.5 - k * (CAR_LENGTH + CAR_GAP)
		var front: Vector3 = point_at(center + BOGIE)
		var back: Vector3 = point_at(center - BOGIE)
		var forward: Vector3 = (front - back).normalized()
		var right: Vector3 = forward.cross(Vector3.UP).normalized()
		var basis := Basis(right, Vector3.UP, -forward)
		cars[k].global_transform = Transform3D(basis, (front + back) * 0.5)


func _segment(s: float) -> int:
	var lo: int = 0
	var hi: int = _points.size() - 2
	while lo < hi:
		var mid: int = (lo + hi + 1) / 2
		if _lengths[mid] <= s:
			lo = mid
		else:
			hi = mid - 1
	return lo


func _tangent(s: float) -> Vector3:
	var k: int = _segment(clampf(s, 0.0, _total))
	return (_points[k + 1] - _points[k]).normalized()


## Wagon: ciało z kolizją (pudło), pudło z oknami, cyjanowy pas (J11), dach z pantografem, wózki.
## Układ lokalny: −Z = przód (w stronę rosnącego `position_on_track`), y = 0 na główce szyny.
func _build_car(index: int, style: CityStyle) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.name = "Car%d" % index
	body.sync_to_physics = true
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_to_group(MOVING_GROUP)
	add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(CAR_WIDTH, CAR_HEIGHT, CAR_LENGTH)
	shape.shape = box
	shape.position = Vector3(0.0, FLOOR + CAR_HEIGHT * 0.5, 0.0)
	body.add_child(shape)
	var y: float = FLOOR + CAR_HEIGHT * 0.5
	_mesh(body, Vector3(0.0, y, 0.0), Vector3(CAR_WIDTH, CAR_HEIGHT, CAR_LENGTH), style.train_body)
	_mesh(body, Vector3(0.0, FLOOR + CAR_HEIGHT + 0.12, 0.0), Vector3(CAR_WIDTH - 0.6, 0.24, CAR_LENGTH - 2.0),
			style.metal)
	for s: float in [-1.0, 1.0]:
		var x: float = s * (CAR_WIDTH * 0.5 + 0.02)
		_mesh(body, Vector3(x, FLOOR + 2.3, 0.0), Vector3(0.04, 0.9, CAR_LENGTH - 3.0), style.window_warm)
		_mesh(body, Vector3(x, FLOOR + 1.25, 0.0), Vector3(0.05, 0.12, CAR_LENGTH - 1.0), style.neon_cyan)
		for d: float in [-1.0, 1.0]:
			_mesh(body, Vector3(x, FLOOR + 1.6, d * (CAR_LENGTH * 0.5 - 1.3)), Vector3(0.06, 2.6, 1.0), style.dark)
	for d: float in [-1.0, 1.0]:
		_mesh(body, Vector3(0.0, 0.35, d * BOGIE), Vector3(CAR_WIDTH - 0.6, 0.6, 3.0), style.dark)
	if index == 0:
		# Czoło: ciemna szyba, reflektory, skos nosa.
		_mesh(body, Vector3(0.0, FLOOR + 2.6, -CAR_LENGTH * 0.5 - 0.02), Vector3(CAR_WIDTH - 0.5, 1.0, 0.04), style.glass)
		for s: float in [-1.0, 1.0]:
			_mesh(body, Vector3(s * 1.0, FLOOR + 0.9, -CAR_LENGTH * 0.5 - 0.03), Vector3(0.4, 0.2, 0.05), style.lamp_white)
	if index == car_count - 1:
		for s: float in [-1.0, 1.0]:
			_mesh(body, Vector3(s * 1.0, FLOOR + 0.9, CAR_LENGTH * 0.5 + 0.03), Vector3(0.4, 0.2, 0.05), style.lamp_red)
	if index % 2 == 0:
		# Pantograf do przewodu jezdnego.
		var base := Vector3(0.0, FLOOR + CAR_HEIGHT + 0.3, CAR_LENGTH * 0.2)
		_mesh(body, base + Vector3(0.0, 0.5, 0.4), Vector3(0.08, 1.2, 0.08), style.metal, Vector3(0.6, 0.0, 0.0))
		_mesh(body, base + Vector3(0.0, 1.05, 0.0), Vector3(1.6, 0.06, 0.12), style.metal)
	return body


func _mesh(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	node.rotation = rot
	parent.add_child(node)
