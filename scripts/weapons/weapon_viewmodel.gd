class_name WeaponViewmodel
extends Node3D
## Wspólna baza modeli broni palnej w dłoni (`RifleViewmodel`, `ShotgunViewmodel`): instancja modelu z Blendera,
## znaczniki (`muzzle`, `ejector`, `sight_eye`), punkty chwytu dłoni dla `FppArms` i łuski lecące w przestrzeni
## widoku (rodzic modelu broni i ramion), więc nie zostają w tyle, gdy gracz biegnie, i mają ten sam FOV co broń.

## Prędkość gracza (świat), dodawana do przedmiotów wyrzucanych do świata (magazynek).
var carrier_velocity := Vector3.ZERO

var _root: Node3D
var _muzzle: Node3D
var _ejector: Node3D
var _sight: Node3D
## Punkty chwytu dłoni (`get_hand_anchor`).
var _anchors: Dictionary = {}
## Lecące łuski: [węzeł, prędkość, oś obrotu, prędkość obrotu, wiek].
var _casings: Array[Array] = []
var _scene_path: String = ""


func get_muzzle() -> Node3D:
	return _muzzle


func get_ejector() -> Node3D:
	return _ejector


## Punkt oka przy celowaniu (środek okienka kolimatora), we współrzędnych modelu.
func get_sight_offset() -> Vector3:
	return _sight.position


## Punkt chwytu dłoni (nadgarstek: -Z = palce, +Y = grzbiet).
func get_hand_anchor(anchor_name: StringName) -> Node3D:
	return _anchors[anchor_name]


## Usuwa lecące łuski (np. przy chowaniu broni).
func clear_casings() -> void:
	for c: Array in _casings:
		if is_instance_valid(c[0] as Node):
			(c[0] as Node).queue_free()
	_casings.clear()


## Liczba łusek w powietrzu (testy).
func get_casing_count() -> int:
	return _casings.size()


## Ładuje model (przed wejściem do drzewa) i bierze z niego znaczniki.
func _load_model(path: String) -> void:
	_scene_path = path
	_root = (load(path) as PackedScene).instantiate() as Node3D
	add_child(_root)
	_muzzle = _part("muzzle")
	_ejector = _part("ejector")
	_sight = _part("sight_eye")


## Łuska `node` (już w `space`, ustawiona) leci z prędkością i obrotem wokół osi (wszystko w układzie `space`).
func _launch_casing(node: Node3D, velocity: Vector3, axis: Vector3, spin: float) -> void:
	_casings.append([node, velocity, axis, spin, 0.0])


func _update_casings(delta: float, gravity: float, lifetime: float) -> void:
	for i: int in range(_casings.size() - 1, -1, -1):
		var c: Array = _casings[i]
		var node: Node3D = c[0]
		c[4] = float(c[4]) + delta
		if not is_instance_valid(node) or float(c[4]) >= lifetime:
			if is_instance_valid(node):
				node.queue_free()
			_casings.remove_at(i)
			continue
		var velocity: Vector3 = c[1]
		velocity.y -= gravity * delta
		c[1] = velocity
		node.position += velocity * delta
		node.basis = Basis(c[2] as Vector3, float(c[3]) * delta) * node.basis


static func _frame(frame: Array) -> Transform3D:
	return FppArms.wrist_from_palm(frame[0] as Vector3, frame[1] as Vector3, frame[2] as Vector3)


func _add_anchor(anchor_name: StringName, parent: Node3D, frame: Array) -> void:
	var anchor := Node3D.new()
	anchor.name = anchor_name
	anchor.transform = _frame(frame)
	parent.add_child(anchor)
	_anchors[anchor_name] = anchor


func _part(part_name: String) -> Node3D:
	var node := _root.find_child(part_name, true, false) as Node3D
	assert(node != null, _scene_path.get_file() + ": brak węzła " + part_name)
	return node


static func _ease_out(t: float) -> float:
	return 1.0 - (1.0 - t) * (1.0 - t)


static func _ease_in(t: float) -> float:
	return t * t
