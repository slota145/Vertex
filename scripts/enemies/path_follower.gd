class_name PathFollower
extends RefCounted
## Prowadzi wroga po punktach ścieżki z `PatrolNetwork`: daje poziomą prędkość do kolejnego punktu,
## przechodzi dalej po dojściu i porzuca ścieżkę, gdy wróg utknie (np. o innego wroga albo łup).

const REACH: float = 0.35
const REACH_DY: float = 1.5
const STUCK_CHECK: float = 1.5
const STUCK_DISTANCE: float = 0.4

var path: PackedVector3Array = PackedVector3Array()
var index: int = 0
var _progress_pos: Vector3 = Vector3.ZERO
var _progress_time: float = 0.0


## Nowa ścieżka; pierwszy punkt to zwykle miejsce startu, więc idziemy od drugiego.
func set_path(new_path: PackedVector3Array, from: Vector3) -> void:
	path = new_path
	index = 1 if new_path.size() > 1 else 0
	_progress_pos = from
	_progress_time = 0.0


func clear() -> void:
	path = PackedVector3Array()
	index = 0


func is_active() -> bool:
	return index < path.size()


## Ostatni punkt ścieżki (cel).
func goal() -> Vector3:
	return path[path.size() - 1] if not path.is_empty() else Vector3.INF


## Pozioma prędkość od `pos` do kolejnego punktu. Po dojściu do końca albo utknięciu ścieżka się kończy
## (`is_active()` = false) i wynik to zero.
func step(pos: Vector3, speed: float, delta: float) -> Vector3:
	if not is_active():
		return Vector3.ZERO
	var flat: Vector3 = _flat_to(pos, path[index])
	if flat.length() < REACH and absf(path[index].y - pos.y) < REACH_DY:
		index += 1
		if not is_active():
			return Vector3.ZERO
		flat = _flat_to(pos, path[index])
	_progress_time += delta
	if _progress_time > STUCK_CHECK:
		var moved: float = pos.distance_to(_progress_pos)
		_progress_pos = pos
		_progress_time = 0.0
		if moved < STUCK_DISTANCE:
			index = path.size()
			return Vector3.ZERO
	return flat.normalized() * minf(speed, flat.length() / maxf(delta, 0.001))


func _flat_to(pos: Vector3, target: Vector3) -> Vector3:
	return Vector3(target.x - pos.x, 0.0, target.z - pos.z)
