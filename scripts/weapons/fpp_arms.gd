class_name FppArms
extends Node3D
## Ramiona w widoku FPP (model `assets/models/characters/fpp_arms.glb`, skrypt `tools/blender/build_arms.py`):
## sztywne człony bez skinningu. Co klatkę `solve(prawa, lewa)` dostaje nadgarstki (Transform3D w przestrzeni
## rodzica: -Z = kierunek palców, +Y = grzbiet dłoni) i liczy analityczne IK ramienia (bark → łokieć → nadgarstek,
## łokieć wg kierunku `POLE_*`). Palce zginają się wg nazwanych póz (`POSES`), płynnie przechodząc między nimi.

const SCENE_PATH: String = "res://assets/models/characters/fpp_arms.glb"
## Długości członów jak UPPER_LEN / FORE_LEN w build_arms.py.
const UPPER_LEN: float = 0.29
const FORE_LEN: float = 0.27
const FINGERS: Array[StringName] = [&"thumb", &"index", &"middle", &"ring", &"pinky"]
## Barki w przestrzeni widoku (oko = 0). Lewy bark jest wysunięty (ciało skręcone do broni).
const SHOULDER_R := Vector3(0.2, -0.3, 0.06)
const SHOULDER_L := Vector3(-0.14, -0.3, -0.06)
## Kierunki, w które uciekają łokcie (w dół i na zewnątrz).
const POLE_R := Vector3(0.8, -1.0, 0.25)
const POLE_L := Vector3(-0.6, -1.0, 0.1)
## Gdy nadgarstek jest dalej niż ramię sięga, bark przesuwa się za nim (do tej części zasięgu).
const MAX_REACH: float = 0.985
## Szybkość przejścia między pozami palców (1/s).
const POSE_BLEND_RATE: float = 14.0
## Środek dłoni względem nadgarstka (wzdłuż palców), jak palm w build_arms.py.
const PALM_OFFSET: float = 0.052
## Pozy dłoni: zgięcie członów 1..3 każdego palca (stopnie, + = do wnętrza dłoni) i opcjonalnie
## odwiedzenie członu 1 (stopnie, + = w stronę kciuka).
const POSES: Dictionary = {
	&"open": {&"thumb": [0.0, 5.0, 5.0], &"index": [5.0, 8.0, 5.0], &"middle": [6.0, 8.0, 5.0],
		&"ring": [8.0, 10.0, 6.0], &"pinky": [10.0, 12.0, 8.0]},
	&"relaxed": {&"thumb": [10.0, 15.0, 15.0], &"index": [25.0, 30.0, 20.0], &"middle": [30.0, 35.0, 22.0],
		&"ring": [35.0, 40.0, 25.0], &"pinky": [40.0, 42.0, 28.0]},
	## Rękojeść pistoletowa: palec wskazujący na spuście, reszta zaciśnięta, kciuk owinięty.
	&"grip": {&"thumb": [25.0, 40.0, 35.0], &"index": [18.0, 25.0, 15.0, 14.0], &"middle": [75.0, 85.0, 50.0],
		&"ring": [78.0, 85.0, 50.0], &"pinky": [80.0, 85.0, 50.0]},
	## Łoże: palce oplatają je od dołu do drugiej strony.
	&"handguard": {&"thumb": [20.0, 25.0, 20.0], &"index": [55.0, 55.0, 35.0], &"middle": [60.0, 60.0, 38.0],
		&"ring": [62.0, 62.0, 40.0], &"pinky": [65.0, 62.0, 40.0]},
	## Magazynek w garści.
	&"magazine": {&"thumb": [30.0, 30.0, 25.0], &"index": [45.0, 50.0, 30.0], &"middle": [50.0, 55.0, 32.0],
		&"ring": [52.0, 55.0, 34.0], &"pinky": [55.0, 55.0, 35.0]},
	## Szczypta: kciuk i palec wskazujący ściskają rączkę zamka.
	&"pinch": {&"thumb": [25.0, 25.0, 20.0], &"index": [40.0, 50.0, 35.0], &"middle": [70.0, 80.0, 50.0],
		&"ring": [75.0, 82.0, 50.0], &"pinky": [78.0, 82.0, 50.0]},
	## Nabój strzelby w palcach: kciuk naprzeciw wskazującego i środkowego, reszta podwinięta.
	&"shell": {&"thumb": [28.0, 22.0, 12.0], &"index": [38.0, 42.0, 28.0], &"middle": [42.0, 46.0, 30.0],
		&"ring": [72.0, 80.0, 50.0], &"pinky": [76.0, 80.0, 50.0]},
	## Kciuk wpycha nabój do okna ładowania: kciuk wyprostowany, palce luźno podwinięte.
	&"thumb_push": {&"thumb": [-5.0, 0.0, 0.0], &"index": [40.0, 45.0, 30.0], &"middle": [45.0, 50.0, 30.0],
		&"ring": [55.0, 60.0, 35.0], &"pinky": [60.0, 60.0, 35.0]},
	# katana
	## Rękojeść katany w prawej dłoni (przy tsubie): wszystkie palce zaciśnięte, kciuk owinięty.
	&"katana_r": {&"thumb": [28.0, 38.0, 32.0], &"index": [64.0, 74.0, 46.0], &"middle": [72.0, 80.0, 50.0],
		&"ring": [76.0, 82.0, 50.0], &"pinky": [80.0, 84.0, 50.0]},
	## Lewa przy kashirze: chwyt odrobinę luźniejszy, mały palec najmocniej (jak w kendo).
	&"katana_l": {&"thumb": [24.0, 32.0, 28.0], &"index": [56.0, 66.0, 40.0], &"middle": [66.0, 76.0, 46.0],
		&"ring": [74.0, 80.0, 50.0], &"pinky": [82.0, 84.0, 52.0]},
	## Otwarta dłoń wsparta o grzbiet głowni w bloku (E6c): palce proste, lekko rozłożone, kciuk odwiedziony.
	&"katana_palm": {&"thumb": [-8.0, 5.0, 5.0, 12.0], &"index": [4.0, 6.0, 4.0, 4.0], &"middle": [4.0, 6.0, 4.0],
		&"ring": [6.0, 8.0, 5.0, -4.0], &"pinky": [8.0, 10.0, 6.0, -8.0]},
	## Rozcapierzona dłoń po rzucie i przed złapaniem ostrza (E6c, kadr 7).
	&"katana_catch": {&"thumb": [-12.0, 0.0, 0.0, 18.0], &"index": [8.0, 10.0, 6.0, 8.0], &"middle": [10.0, 12.0, 8.0],
		&"ring": [12.0, 14.0, 8.0, -6.0], &"pinky": [14.0, 16.0, 10.0, -12.0]},
	# pistol
	## Rękojeść pistoletu: palec wskazujący wyprostowany na spuście, reszta zaciśnięta na przodzie rękojeści,
	## kciuk wyprostowany do przodu po lewym boku szkieletu (chwyt „kciuki do przodu”).
	&"pistol_grip": {&"thumb": [40.0, 10.0, 5.0, -10.0], &"index": [30.0, 45.0, 30.0], &"middle": [80.0, 80.0, 45.0],
		&"ring": [82.0, 82.0, 45.0], &"pinky": [84.0, 82.0, 45.0]},
	## Lewa dłoń obejmuje prawą na rękojeści: palce owijają palce prawej dłoni, kciuk do przodu pod zamkiem.
	&"pistol_support": {&"thumb": [0.0, 5.0, 5.0, -40.0], &"index": [48.0, 45.0, 25.0], &"middle": [52.0, 48.0, 26.0],
		&"ring": [55.0, 50.0, 28.0], &"pinky": [58.0, 52.0, 30.0]},
	## Chwyt nakładkowy zamka-suwadła: palce zagięte przez górę na prawy bok, kciuk przy lewym boku.
	&"overhand": {&"thumb": [30.0, 20.0, 15.0], &"index": [55.0, 60.0, 35.0], &"middle": [58.0, 62.0, 36.0],
		&"ring": [60.0, 64.0, 38.0], &"pinky": [62.0, 64.0, 38.0]},
	## Dobicie magazynka od spodu otwartą, lekko napiętą dłonią.
	&"mag_slap": {&"thumb": [5.0, 10.0, 8.0], &"index": [15.0, 18.0, 10.0], &"middle": [16.0, 18.0, 10.0],
		&"ring": [18.0, 20.0, 12.0], &"pinky": [20.0, 22.0, 14.0]},
	# long guns
	## Kulka rączki zamka (SR-9): palce obejmują kulkę od przodu, kciuk z tyłu.
	&"bolt_knob": {&"thumb": [30.0, 35.0, 25.0], &"index": [48.0, 55.0, 35.0], &"middle": [55.0, 60.0, 38.0],
		&"ring": [62.0, 66.0, 40.0], &"pinky": [66.0, 66.0, 40.0]},
	## Rączka napinająca „T” (DM-5): wskazujący i środkowy zahaczają skrzydełko, reszta podwinięta.
	&"charging_hook": {&"thumb": [15.0, 20.0, 15.0], &"index": [70.0, 80.0, 45.0], &"middle": [72.0, 82.0, 45.0],
		&"ring": [80.0, 85.0, 50.0], &"pinky": [82.0, 85.0, 50.0]},
}

var _root: Node3D
## Na stronę (&"r"/&"l"): ramię, przedramię, dłoń.
var _upper: Dictionary = {}
var _fore: Dictionary = {}
var _hand: Dictionary = {}
## Człony palców: strona -> palec -> [Node3D ×3] i ich spoczynkowe bazy.
var _segments: Dictionary = {}
var _rest: Dictionary = {}
## Bieżące i docelowe zgięcia: strona -> palec -> PackedFloat32Array(3).
var _curl: Dictionary = {}
var _target_pose: Dictionary = {&"r": &"grip", &"l": &"handguard"}


func _init() -> void:
	_root = (load(SCENE_PATH) as PackedScene).instantiate() as Node3D
	add_child(_root)
	for side: StringName in [&"r", &"l"]:
		_upper[side] = _part("upper_" + side)
		_fore[side] = _part("fore_" + side)
		_hand[side] = _part("hand_" + side)
		var fingers: Dictionary = {}
		var rests: Dictionary = {}
		var curls: Dictionary = {}
		for finger: StringName in FINGERS:
			var nodes: Array[Node3D] = []
			var bases: Array[Basis] = []
			for i: int in 3:
				var node: Node3D = _part("%s_%d_%s" % [finger, i + 1, side])
				nodes.append(node)
				bases.append(node.basis)
			fingers[finger] = nodes
			rests[finger] = bases
			var start := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
			curls[finger] = start
		_segments[side] = fingers
		_rest[side] = rests
		_curl[side] = curls
	# Węzły ramion są ustawiane w przestrzeni tego węzła: zdejmujemy pośredni korzeń sceny.
	for side: StringName in [&"r", &"l"]:
		for node: Node3D in [_upper[side] as Node3D, _fore[side] as Node3D, _hand[side] as Node3D]:
			node.owner = null
			node.reparent(self, false)
	_apply_curls(0.0, true)


## Poza palców (klucz `POSES`) dla strony &"r" albo &"l".
func set_pose(side: StringName, pose: StringName) -> void:
	assert(POSES.has(pose), "FppArms: brak pozy " + pose)
	_target_pose[side] = pose


func get_pose(side: StringName) -> StringName:
	return _target_pose[side]


## Ustawia ramiona tak, żeby nadgarstki trafiły w `right`/`left` (przestrzeń tego węzła).
func solve(right: Transform3D, left: Transform3D, delta: float) -> void:
	_solve_arm(&"r", SHOULDER_R, POLE_R, right)
	_solve_arm(&"l", SHOULDER_L, POLE_L, left)
	_apply_curls(delta, false)


## Położenie łokcia (do testów i podglądu).
func get_elbow(side: StringName) -> Vector3:
	return (_fore[side] as Node3D).position


func get_wrist(side: StringName) -> Transform3D:
	return (_hand[side] as Node3D).transform


func get_wrist_global(side: StringName) -> Transform3D:
	return (_hand[side] as Node3D).global_transform


func _solve_arm(side: StringName, shoulder: Vector3, pole: Vector3, wrist: Transform3D) -> void:
	var target: Vector3 = wrist.origin
	var to_target: Vector3 = target - shoulder
	var reach: float = (UPPER_LEN + FORE_LEN) * MAX_REACH
	var dist: float = to_target.length()
	if dist > reach:
		# Bark idzie za ręką (wysunięcie barku, skręt tułowia).
		shoulder = target - to_target / dist * reach
		to_target = target - shoulder
		dist = reach
	dist = maxf(dist, absf(UPPER_LEN - FORE_LEN) + 0.01)
	var dir: Vector3 = to_target / dist
	var cos_a: float = clampf((UPPER_LEN * UPPER_LEN + dist * dist - FORE_LEN * FORE_LEN) / (2.0 * UPPER_LEN * dist), -1.0, 1.0)
	var bend: Vector3 = (pole - dir * pole.dot(dir)).normalized()
	if bend.length_squared() < 0.5:
		bend = Vector3.DOWN
	var elbow: Vector3 = shoulder + (dir * cos_a + bend * sqrt(1.0 - cos_a * cos_a)) * UPPER_LEN
	var upper: Node3D = _upper[side]
	var fore: Node3D = _fore[side]
	var hand: Node3D = _hand[side]
	upper.transform = Transform3D(_look(elbow - shoulder, -bend), shoulder)
	# Przedramię obraca się razem z dłonią (pasek mankietu zostaje na grzbiecie).
	fore.transform = Transform3D(_look(target - elbow, wrist.basis.y), elbow)
	hand.transform = wrist.orthonormalized()


## Baza nadgarstka z kierunku palców i grzbietu dłoni (grzbiet jest prostowany do prostopadłego).
static func frame_basis(fingers: Vector3, back: Vector3) -> Basis:
	return _look(fingers, back)


## Nadgarstek, dla którego środek dłoni wypada w `palm` (palce w stronę `fingers`, grzbiet `back`).
static func wrist_from_palm(palm: Vector3, fingers: Vector3, back: Vector3) -> Transform3D:
	var basis: Basis = _look(fingers, back)
	return Transform3D(basis, palm + basis.z * PALM_OFFSET)


static func _look(forward: Vector3, up: Vector3) -> Basis:
	var z: Vector3 = -forward.normalized()
	var x: Vector3 = up.cross(z)
	if x.length_squared() < 1e-6:
		x = Vector3.UP.cross(z) if absf(z.y) < 0.9 else Vector3.RIGHT
	x = x.normalized()
	return Basis(x, z.cross(x), z)


func _apply_curls(delta: float, snap: bool) -> void:
	var t: float = 1.0 if snap else 1.0 - exp(-POSE_BLEND_RATE * delta)
	for side: StringName in [&"r", &"l"]:
		var pose: Dictionary = POSES[_target_pose[side]]
		for finger: StringName in FINGERS:
			var curl: PackedFloat32Array = _curl[side][finger]
			var goal: Array = pose[finger]
			var nodes: Array = _segments[side][finger]
			var rests: Array = _rest[side][finger]
			for i: int in curl.size():
				curl[i] = lerpf(curl[i], float(goal[i]) if i < goal.size() else 0.0, t)
			var spread: float = deg_to_rad(curl[3]) * (1.0 if side == &"r" else -1.0)
			for i: int in 3:
				var bend := Basis(Vector3.RIGHT, -deg_to_rad(curl[i]))
				if i == 0:
					bend = Basis(Vector3.UP, spread) * bend
				(nodes[i] as Node3D).basis = (rests[i] as Basis) * bend
			_curl[side][finger] = curl


func _part(part_name: String) -> Node3D:
	var node := _root.find_child(part_name, true, false) as Node3D
	assert(node != null, "fpp_arms.glb: brak węzła " + part_name)
	return node
