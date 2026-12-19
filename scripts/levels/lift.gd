class_name Lift
extends AnimatableBody3D
## Winda towarowa między slumsami a płytą Górnego Miasta (`UpperCityPlan.lifts`; szyb buduje
## `UpperCityKit`): otwarta platforma z barierkami z trzech stron (wyjście w stronę płyty = lokalne −Z),
## jeździ w górę i w dół z rozpędzaniem i hamowaniem, na każdym poziomie stoi `dwell_time`. Ciało
## synchronizuje się z fizyką, więc gracz stojący na platformie jedzie razem z nią, a linka zaczepia się
## w jej układzie (grupa `Train.MOVING_GROUP`). Nie zjeżdża na gracza ani wroga stojącego pod kabiną w szybie:
## czeka, aż zejdzie. Wygląd z prostych brył (`StandardMaterial3D`: jeździ).

const GROUP: StringName = &"lift"
## Grubość podłogi i wysokość barierek (m).
const FLOOR: float = 0.3
const RAIL: float = 1.1
## Najmniejsza prędkość tuż przed przystankiem (dojazd bez zawieszania się na hamowaniu).
const CREEP: float = 0.25
## Warstwy ciał, na które kabina nie zjeżdża (gracz, wrogowie), i wysokość sprawdzanej strefy pod podłogą (m).
const BELOW_MASK: int = 2 | 4
const BELOW_CHECK: float = 2.0

@export var speed: float = 4.0
@export var acceleration: float = 2.0
@export var dwell_time: float = 6.0

## Wierzch podłogi na dole i na górze (m).
var bottom: float = 0.0
var top: float = 0.0
## Kierunek następnego albo trwającego kursu: +1 = w górę, −1 = w dół.
var direction: float = 1.0
var travel_speed: float = 0.0
## Kabina stoi w drodze w dół, bo ktoś jest pod nią.
var waiting: bool = false
var _dwell: float = 0.0
var _below := PhysicsShapeQueryParameters3D.new()


## Szyb z planu: `foot` = środek podłogi na dole, `top_y` = poziom płyty, `exit` = wyjście (poziomo),
## `at_top` = startuje na górze. Wołać przed dodaniem do drzewa.
func setup(foot: Vector3, top_y: float, exit: Vector3, style: CityStyle, at_top: bool = false) -> void:
	bottom = foot.y
	top = top_y
	sync_to_physics = true
	collision_layer = 1
	collision_mask = 0
	add_to_group(GROUP)
	add_to_group(Train.MOVING_GROUP)
	var back: Vector3 = -Vector3(exit.x, 0.0, exit.z).normalized()
	transform = Transform3D(Basis(Vector3.UP.cross(back), Vector3.UP, back),
			Vector3(foot.x, top if at_top else bottom, foot.z))
	direction = -1.0 if at_top else 1.0
	_dwell = dwell_time
	var box := BoxShape3D.new()
	box.size = Vector3(UpperCityPlan.LIFT - 0.1, BELOW_CHECK, UpperCityPlan.LIFT - 0.1)
	_below.shape = box
	_below.collision_mask = BELOW_MASK
	_build(style)


func is_at_top() -> bool:
	return absf(position.y - top) < 0.01


func is_at_bottom() -> bool:
	return absf(position.y - bottom) < 0.01


func is_moving() -> bool:
	return _dwell <= 0.0


## Kierunek wyjścia z kabiny w świecie (poziomo).
func get_exit() -> Vector3:
	return -global_transform.basis.z


func _physics_process(delta: float) -> void:
	if _dwell > 0.0:
		_dwell -= delta
		return
	waiting = direction < 0.0 and _blocked_below()
	if waiting:
		travel_speed = 0.0
		return
	var target: float = top if direction > 0.0 else bottom
	var left: float = absf(target - position.y)
	# Hamowanie tak, by stanąć na poziomie: v² = 2·a·s.
	var want: float = minf(speed, sqrt(2.0 * acceleration * left))
	travel_speed = maxf(move_toward(travel_speed, want, acceleration * delta), CREEP)
	var step: float = minf(travel_speed * delta, left)
	position.y += step * direction
	if left - step <= 0.001:
		position.y = target
		travel_speed = 0.0
		direction = -direction
		_dwell = dwell_time


## Gracz albo wróg w szybie tuż pod podłogą kabiny.
func _blocked_below() -> bool:
	_below.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.DOWN * (FLOOR + BELOW_CHECK * 0.5 + 0.05))
	return not get_world_3d().direct_space_state.intersect_shape(_below, 1).is_empty()


## Podłoga, barierki z kolizją (tył i boki), listwy, pas ostrzegawczy przy wyjściu i skrzynka z lampką.
func _build(style: CityStyle) -> void:
	var size: float = UpperCityPlan.LIFT
	var half: float = size * 0.5
	_part(Vector3(0.0, -FLOOR * 0.5, 0.0), Vector3(size, FLOOR, size), style.lift_floor, true)
	var y: float = RAIL * 0.5
	_part(Vector3(0.0, y, half - 0.05), Vector3(size, RAIL, 0.1), null, true)
	for s: float in [-1.0, 1.0]:
		_part(Vector3(s * (half - 0.05), y, 0.0), Vector3(0.1, RAIL, size), null, true)
	# Pochwyty, poprzeczki i krawężniki barierek.
	for h: float in [RAIL, RAIL * 0.5, 0.08]:
		var thick: float = 0.08 if h > 0.1 else 0.16
		_part(Vector3(0.0, h, half - 0.05), Vector3(size, thick, 0.08), style.lift_paint)
		for s: float in [-1.0, 1.0]:
			_part(Vector3(s * (half - 0.05), h, 0.0), Vector3(0.08, thick, size), style.lift_paint)
	for x: float in [-half + 0.05, 0.0, half - 0.05]:
		_part(Vector3(x, y, half - 0.05), Vector3(0.08, RAIL, 0.08), style.lift_paint)
	for s: float in [-1.0, 1.0]:
		for z: float in [-half + 0.05, 0.0]:
			_part(Vector3(s * (half - 0.05), y, z), Vector3(0.08, RAIL, 0.08), style.lift_paint)
	_part(Vector3(0.0, 0.005, -half + 0.15), Vector3(size - 0.2, 0.02, 0.24), style.lift_paint)
	_part(Vector3(half - 0.35, 0.55, half - 0.3), Vector3(0.4, 1.1, 0.3), style.dark)
	_part(Vector3(half - 0.35, 1.0, half - 0.47), Vector3(0.12, 0.12, 0.04), style.lamp_warm)


## Bryła kabiny: siatka z materiałem (null = bez siatki) i opcjonalnie kształt kolizji.
func _part(pos: Vector3, size: Vector3, mat: Material, collide: bool = false) -> void:
	if collide:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		shape.position = pos
		add_child(shape)
	if mat == null:
		return
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	add_child(node)
