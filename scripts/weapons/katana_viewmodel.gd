class_name KatanaViewmodel
extends WeaponViewmodel
## Katana w dłoniach (model z Blendera: `tools/blender/build_katana.py`, koncepty E6 i storyboard E6c).
## Ostrze animują pozy z kluczami (położenie chwytu prawej dłoni, kierunek ostrza, kierunek krawędzi tnącej
## w przestrzeni widoku), a ręce `FppArms` trzymają rękojeść przez IK: prawa przy tsubie, lewa przy kashirze
## (dłonie obracają się wokół osi rękojeści tak, żeby nadgarstek szedł za przedramieniem).
## `MeleeWeapon` co klatkę ustawia `mode` (+ `slash_index`, `progress`, `charge`, `returning`, `offset`),
## woła `animate()` i `drive_arms()`; rzut i złapanie ostrza to `on_thrown()` / `on_caught()`.
## Wszystko tu jest tylko wyglądem: trafienia, czasy i okna parady liczy `MeleeWeapon`.

enum Mode { IDLE, SLASH, AIR_SLASH, RIPOSTE, BLOCK, CHARGE, BOARD, THROWN }

const SCENE_PATH: String = "res://assets/models/weapons/katana.glb"
## Część postępu cięcia na zamach (ostrze dochodzi do pozycji startowej) w zwykłym cięciu i w locie.
const WINDUP: float = 0.25
const AIR_WINDUP: float = 0.1
## Pozy: [chwyt prawej dłoni (znacznik `grip_r`), kierunek ostrza, kierunek krawędzi], przestrzeń widoku.
## Gotowość (E6c, kadr 1): ostrze ukośnie z prawego dołu w górę i w lewo, krawędzią w lewo i do przodu.
const IDLE_POSE: Array[Vector3] = [Vector3(0.17, -0.27, -0.36), Vector3(-0.45, 0.8, -0.4), Vector3(-0.9, -0.2, -0.5)]
## Blok (kadr 5): głownia w poprzek widoku, krawędź do przodu i w górę, lewa dłoń wspiera grzbiet.
const BLOCK_POSE: Array[Vector3] = [Vector3(0.22, -0.24, -0.4), Vector3(-1.0, 0.16, -0.3), Vector3(0.0, 0.55, -1.0)]
## Ładowanie ciosu (kadr 6): obie dłonie nisko na rękojeści, ostrze uniesione w górę i w prawo.
const CHARGE_POSE: Array[Vector3] = [Vector3(0.0, -0.24, -0.38), Vector3(0.5, 0.82, -0.28), Vector3(-0.6, 0.1, -0.8)]
## Abordaż (lot na lince do wroga): ostrze wzniesione nad prawym barkiem, gotowe do cięcia z góry.
const BOARD_POSE: Array[Vector3] = [Vector3(0.18, -0.14, -0.32), Vector3(0.25, 0.9, 0.45), Vector3(0.0, 0.3, -1.0)]
## Złapanie (kadr 8): ostrze pionowo w górę i w prawo, obie dłonie na rękojeści, szarpnięcie.
const CATCH_POSE: Array[Vector3] = [Vector3(0.08, -0.27, -0.38), Vector3(0.38, 0.88, -0.25), Vector3(-0.8, 0.15, -0.6)]
## Klucze cięć: [postęp 0..1, chwyt, kierunek ostrza, krawędź (ZERO = z ruchu ostrza między kluczami)].
## Pierwszy klucz = koniec zamachu (do niego ostrze dochodzi w `WINDUP`), trafienie w połowie (`hit_moment`).
## Dłonie zostają po prawej, a ostrze obraca się wokół nich jak w storyboardzie.
const SLASH_KEYS: Array = [
	# 1: poziomo z prawej w lewo (kadr 2): zamach nad prawym barkiem, ostrze kończy w lewo.
	[[0.25, Vector3(0.28, -0.13, -0.32), Vector3(0.55, 0.75, 0.35), Vector3.ZERO],
		[0.4, Vector3(0.28, -0.17, -0.42), Vector3(0.6, 0.25, -0.75), Vector3.ZERO],
		[0.55, Vector3(0.21, -0.2, -0.47), Vector3(-0.35, 0.05, -0.95), Vector3.ZERO],
		[0.72, Vector3(0.12, -0.23, -0.45), Vector3(-0.95, -0.05, -0.35), Vector3.ZERO],
		[1.0, Vector3(0.0, -0.29, -0.38), Vector3(-0.9, -0.3, 0.25), Vector3.ZERO]],
	# 2: z lewego dołu w górę i w prawo (kadr 3): ostrze obraca się zgodnie ze wskazówkami zegara.
	[[0.25, Vector3(0.16, -0.28, -0.36), Vector3(-0.8, -0.45, -0.35), Vector3.ZERO],
		[0.4, Vector3(0.16, -0.26, -0.44), Vector3(-0.75, -0.05, -0.65), Vector3.ZERO],
		[0.55, Vector3(0.16, -0.23, -0.47), Vector3(-0.45, 0.45, -0.75), Vector3.ZERO],
		[0.72, Vector3(0.19, -0.2, -0.45), Vector3(0.1, 0.85, -0.5), Vector3.ZERO],
		[1.0, Vector3(0.24, -0.17, -0.38), Vector3(0.6, 0.75, 0.1), Vector3.ZERO]],
	# 3: z góry ukośnie w dół i w lewo (kadr 4); też cios ładowany i abordaż.
	[[0.25, Vector3(0.2, -0.12, -0.32), Vector3(0.4, 0.9, 0.15), Vector3.ZERO],
		[0.4, Vector3(0.17, -0.15, -0.42), Vector3(0.1, 0.8, -0.6), Vector3.ZERO],
		[0.55, Vector3(0.12, -0.19, -0.48), Vector3(-0.3, 0.25, -0.92), Vector3.ZERO],
		[0.72, Vector3(0.06, -0.24, -0.46), Vector3(-0.75, -0.25, -0.6), Vector3.ZERO],
		[1.0, Vector3(-0.02, -0.29, -0.4), Vector3(-0.75, -0.6, -0.2), Vector3.ZERO]],
]
## Cięcie w locie: szeroki zamach jedną ręką z prawej do lewej przez środek widoku.
const AIR_KEYS: Array = [
	[0.1, Vector3(0.36, -0.16, -0.3), Vector3(0.9, 0.25, 0.35), Vector3.ZERO],
	[0.3, Vector3(0.3, -0.18, -0.45), Vector3(0.7, 0.1, -0.7), Vector3.ZERO],
	[0.5, Vector3(0.12, -0.2, -0.52), Vector3(-0.15, 0.0, -1.0), Vector3.ZERO],
	[0.72, Vector3(-0.08, -0.23, -0.48), Vector3(-0.85, -0.05, -0.5), Vector3.ZERO],
	[1.0, Vector3(-0.18, -0.27, -0.38), Vector3(-1.0, -0.1, 0.2), Vector3.ZERO],
]
## Kontra po paradzie: z pozycji bloku krótkie, szybkie cięcie ukośnie w dół z prawej w lewo.
const RIPOSTE_KEYS: Array = [
	[0.25, Vector3(0.26, -0.16, -0.34), Vector3(0.45, 0.9, 0.0), Vector3.ZERO],
	[0.5, Vector3(0.14, -0.22, -0.52), Vector3(-0.2, 0.35, -1.0), Vector3.ZERO],
	[0.7, Vector3(0.0, -0.3, -0.54), Vector3(-0.7, -0.25, -0.7), Vector3.ZERO],
	[1.0, Vector3(-0.1, -0.36, -0.44), Vector3(-0.9, -0.55, -0.1), Vector3.ZERO],
]
## Tempo dochodzenia do pozy (1/s): spokój, zamach, cięcie, blok, ładowanie.
const RATE_IDLE: float = 12.0
const RATE_WINDUP: float = 34.0
const RATE_SWEEP: float = 60.0
const RATE_BLOCK: float = 22.0
const RATE_CHARGE: float = 12.0
## Środek dłoni od osi rękojeści (m) i przechył palców w stronę krawędzi (dłoń oplata rękojeść od grzbietu).
const PALM_FROM_AXIS: float = 0.026
const WRAP_BIAS: float = 0.7
## Lewa dłoń w bloku: na grzbiecie głowni tyle metrów od tsuby.
const SPINE_HOLD: float = 0.32
const SPINE_PALM: float = 0.03
## Dłonie bez katany: [środek dłoni, kierunek palców, grzbiet] w przestrzeni widoku.
## Lewa opuszczona poza kadr (rzut) i odrzucona w bok dla równowagi (cięcie w locie).
const LEFT_FREE := [Vector3(-0.2, -0.56, -0.24), Vector3(0.15, -0.25, -1.0), Vector3(-1.0, 0.2, 0.0)]
const LEFT_AIR := [Vector3(-0.42, -0.36, -0.22), Vector3(-1.0, 0.1, -0.35), Vector3(0.0, 1.0, 0.2)]
## Prawa po rzucie (kadr 7): wyciągnięta otwarta dłoń, wnętrzem do przodu; potem opuszczona; przy powrocie
## ostrza znów uniesiona i gotowa do złapania.
const THROW_RELEASE := [Vector3(0.12, -0.2, -0.56), Vector3(-0.1, 0.55, -1.0), Vector3(0.15, 0.6, 0.7)]
const THROW_LOWERED := [Vector3(0.26, -0.6, -0.26), Vector3(0.0, -0.3, -1.0), Vector3(1.0, 0.2, 0.0)]
const CATCH_READY := [Vector3(0.2, -0.24, -0.46), Vector3(-0.15, 1.0, -0.2), Vector3(0.2, 0.1, 1.0)]
## Rzut: ile trwa wyprost ręki i kiedy ręka zaczyna opadać (s).
const THROW_RELEASE_TIME: float = 0.07
const THROW_HOLD_TIME: float = 0.22
## Złapanie: czas pozy złapania, szarpnięcie (przesunięcie) i dołączenie lewej dłoni (s).
const CATCH_TIME: float = 0.42
const CATCH_JOLT := Vector3(0.02, -0.07, 0.09)
const CATCH_LEFT_DELAY: float = 0.12
## Tempo przejść dłoni (1/s): zmiana chwytu lewej, prawa na rękojeść przy złapaniu, dłonie bez katany.
const HAND_BLEND_RATE: float = 16.0
const GRAB_RATE: float = 30.0
const FREE_RATE: float = 14.0
## Krawędź jaśnieje z ładowaniem ciosu (mnożnik jasności z modelu przy pełnym ładowaniu).
const CHARGE_GLOW: float = 3.0
## Pełne naładowanie: ostrze drży (m).
const CHARGE_SHAKE: float = 0.005

var mode: Mode = Mode.IDLE
## Cięcie kombinacji (0..2) i postęp bieżącego cięcia (0..1).
var slash_index: int = 0
var progress: float = 0.0
## Ładowanie ciosu 0..1.
var charge: float = 0.0
## Rzucone ostrze wraca (prawa dłoń czeka na nie).
var returning: bool = false
## Przesunięcie całości (wyjęcie broni, kołysanie od rozglądania), przestrzeń widoku.
var offset: Vector3 = Vector3.ZERO

var _tip: Node3D
var _base: Node3D
## Znaczniki w układzie modelu (korzeń sceny).
var _grip_r_local: Transform3D
var _grip_l_local: Transform3D
var _base_local: Transform3D
## Klucze przeliczone na [postęp, chwyt, Quaternion].
var _slash_keys: Array[Array] = []
var _air_keys: Array = []
var _riposte_keys: Array = []
## Bieżąca (wygładzona) poza: chwyt prawej dłoni i obrót katany.
var _grip_pos: Vector3
var _grip_rot: Quaternion
var _glow_material: StandardMaterial3D
var _glow_energy: float = 1.0
## Rzut: czas od wypuszczenia (-1 = katana w dłoni); złapanie: czas od złapania (-1 = brak).
var _thrown_t: float = -1.0
var _catch_t: float = -1.0
## Udział prawej dłoni na rękojeści (0 = dłoń wolna) i wolna prawa dłoń (wygładzona).
var _w_right: float = 1.0
var _right_free := Transform3D.IDENTITY
var _right_last := Transform3D.IDENTITY
## Udział lewej dłoni: na rękojeści, na grzbiecie głowni, wolna; wolna lewa dłoń (wygładzona).
var _w_grip: float = 1.0
var _w_spine: float = 0.0
var _w_free: float = 0.0
var _left_free := Transform3D.IDENTITY
var _right_free_pose: StringName = &"katana_catch"


func _init() -> void:
	# Bez `_load_model()`: katana nie ma znaczników broni palnej (lufa, wyrzut, celownik).
	_scene_path = SCENE_PATH
	_root = instantiate_model()
	add_child(_root)
	_tip = _part("blade_tip")
	_base = _part("blade_base")
	_grip_r_local = _to_root(_part("grip_r"))
	_grip_l_local = _to_root(_part("grip_l"))
	_base_local = _to_root(_base)
	var mesh_node := _part("blade") as MeshInstance3D
	if mesh_node != null:
		for i: int in mesh_node.mesh.get_surface_count():
			var mat := mesh_node.mesh.surface_get_material(i) as StandardMaterial3D
			if mat != null and mat.emission_enabled:
				_glow_material = mat.duplicate() as StandardMaterial3D
				_glow_energy = mat.emission_energy_multiplier
				mesh_node.set_surface_override_material(i, _glow_material)
	for keys: Array in SLASH_KEYS:
		_slash_keys.append(_prepare_keys(keys))
	_air_keys = _prepare_keys(AIR_KEYS)
	_riposte_keys = _prepare_keys(RIPOSTE_KEYS)
	_grip_pos = IDLE_POSE[0]
	_grip_rot = _pose_quat(IDLE_POSE[1], IDLE_POSE[2])
	_left_free = _frame(LEFT_FREE)
	_right_free = _frame(THROW_LOWERED)
	_apply_root()


## Nowa instancja samego modelu katany (np. rzucone ostrze), przód = -Z, origin w tsubie.
static func instantiate_model() -> Node3D:
	return (load(SCENE_PATH) as PackedScene).instantiate() as Node3D


## Punkt znacznika `marker_name` w układzie korzenia instancji modelu (`instantiate_model`).
static func model_point(model: Node3D, marker_name: String) -> Vector3:
	var node := model.find_child(marker_name, true, false) as Node3D
	assert(node != null, "katana.glb: brak węzła " + marker_name)
	return _relative(node, model).origin


func get_blade_tip() -> Node3D:
	return _tip


func get_blade_base() -> Node3D:
	return _base


## Czy katana jest w dłoni (widoczna); po rzucie do złapania nie.
func is_blade_visible() -> bool:
	return _root.visible


## Obrót katany w przestrzeni widoku (testy: poza zmienia się w trakcie cięcia).
func get_sword_transform() -> Transform3D:
	return _root.transform


## Ostrze wypuszczone z dłoni (rzut): model znika, prawa dłoń kończy rzut i opada.
func on_thrown() -> void:
	_thrown_t = 0.0
	_catch_t = -1.0
	_right_free = _right_last
	_w_right = 0.0
	_root.visible = false


## Ostrze wróciło do dłoni: poza złapania ze szarpnięciem, prawa dłoń chwyta rękojeść.
func on_caught() -> void:
	_thrown_t = -1.0
	_catch_t = 0.0
	_root.visible = true
	_grip_pos = CATCH_POSE[0]
	_grip_rot = _pose_quat(CATCH_POSE[1], CATCH_POSE[2])


## Bez rzutu (np. reset przy wyjęciu broni): katana w dłoni.
func set_in_hand() -> void:
	if _thrown_t >= 0.0:
		_thrown_t = -1.0
		_root.visible = true
		_w_right = 1.0


func animate(delta: float) -> void:
	var target_pos: Vector3 = IDLE_POSE[0]
	var target_rot: Quaternion = _pose_quat(IDLE_POSE[1], IDLE_POSE[2])
	var rate: float = RATE_IDLE
	var left_mode: int = 0  # 0 = rękojeść, 1 = grzbiet głowni, 2 = wolna
	var left_free: Array = LEFT_FREE
	var extra := Vector3.ZERO
	if _catch_t >= 0.0:
		_catch_t += delta
		if _catch_t >= CATCH_TIME or mode != Mode.IDLE:
			_catch_t = -1.0
	match mode:
		Mode.SLASH, Mode.AIR_SLASH, Mode.RIPOSTE:
			var keys: Array = _air_keys if mode == Mode.AIR_SLASH else (_riposte_keys if mode == Mode.RIPOSTE
					else _slash_keys[clampi(slash_index, 0, _slash_keys.size() - 1)])
			var sample: Array = _sample(keys, progress)
			target_pos = sample[0]
			target_rot = sample[1]
			var windup: float = AIR_WINDUP if mode == Mode.AIR_SLASH else WINDUP
			rate = RATE_WINDUP if progress < windup else RATE_SWEEP
			if mode == Mode.AIR_SLASH:
				left_mode = 2
				left_free = LEFT_AIR
		Mode.BLOCK:
			target_pos = BLOCK_POSE[0]
			target_rot = _pose_quat(BLOCK_POSE[1], BLOCK_POSE[2])
			rate = RATE_BLOCK
			left_mode = 1
		Mode.CHARGE:
			target_pos = CHARGE_POSE[0]
			target_rot = _pose_quat(CHARGE_POSE[1], CHARGE_POSE[2])
			rate = RATE_CHARGE
			if charge >= 1.0:
				extra = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * CHARGE_SHAKE
		Mode.BOARD:
			target_pos = BOARD_POSE[0]
			target_rot = _pose_quat(BOARD_POSE[1], BOARD_POSE[2])
			rate = RATE_WINDUP
		Mode.THROWN:
			left_mode = 2
		_:
			if _catch_t >= 0.0:
				var f: float = _catch_t / CATCH_TIME
				target_pos = CATCH_POSE[0]
				target_rot = _pose_quat(CATCH_POSE[1], CATCH_POSE[2])
				extra = CATCH_JOLT * (1.0 - f) * (1.0 - f)
				rate = 6.0 + 20.0 * f
				if _catch_t < CATCH_LEFT_DELAY:
					left_mode = 2
	var k: float = 1.0 - exp(-rate * delta)
	_grip_pos = _grip_pos.lerp(target_pos, k)
	_grip_rot = _grip_rot.slerp(target_rot, k)
	_apply_root(extra)
	if _glow_material != null:
		_glow_material.emission_energy_multiplier = _glow_energy * (1.0 + CHARGE_GLOW * charge)
	_update_hands(delta, left_mode, left_free)


## Ustawia ramiona: dłonie na rękojeści (albo wolne przy rzucie, bloku, cięciu w locie).
func drive_arms(arms: FppArms, space: Node3D, delta: float) -> void:
	var to_space: Transform3D = space.global_transform.affine_inverse() * global_transform
	var sword: Transform3D = to_space * _root.transform
	var right_grip: Transform3D = _hand_on_handle(sword * _grip_r_local, &"r")
	var left_grip: Transform3D = _hand_on_handle(sword * _grip_l_local, &"l")
	var right: Transform3D = right_grip
	if _w_right < 1.0:
		right = (to_space * _right_free).interpolate_with(right_grip, _w_right)
	_right_last = to_space.affine_inverse() * right
	var left: Transform3D = to_space * _left_free
	var total: float = _w_free
	if _w_grip > 0.001:
		total += _w_grip
		left = left.interpolate_with(left_grip, _w_grip / total)
	if _w_spine > 0.001:
		total += _w_spine
		left = left.interpolate_with(_hand_on_spine(sword), _w_spine / total)
	arms.set_pose(&"r", &"katana_r" if _w_right > 0.5 else _right_free_pose)
	var left_pose: StringName = &"katana_l"
	if _w_spine > _w_grip and _w_spine > _w_free:
		left_pose = &"katana_palm"
	elif _w_free > _w_grip:
		left_pose = &"relaxed"
	arms.set_pose(&"l", left_pose)
	arms.solve(right, left, delta)


func _update_hands(delta: float, left_mode: int, left_free: Array) -> void:
	var kh: float = 1.0 - exp(-HAND_BLEND_RATE * delta)
	_w_grip = lerpf(_w_grip, 1.0 if left_mode == 0 else 0.0, kh)
	_w_spine = lerpf(_w_spine, 1.0 if left_mode == 1 else 0.0, kh)
	_w_free = lerpf(_w_free, 1.0 if left_mode == 2 else 0.0, kh)
	var kf: float = 1.0 - exp(-FREE_RATE * delta)
	_left_free = _left_free.interpolate_with(_offset_frame(left_free), kf)
	if _thrown_t >= 0.0:
		_thrown_t += delta
		var target: Array = THROW_LOWERED
		_right_free_pose = &"relaxed"
		var rate: float = FREE_RATE
		if _thrown_t < THROW_HOLD_TIME:
			target = THROW_RELEASE
			_right_free_pose = &"katana_catch"
			rate = 1.0 / THROW_RELEASE_TIME * 3.0
		elif returning:
			target = CATCH_READY
			_right_free_pose = &"katana_catch"
		_right_free = _right_free.interpolate_with(_offset_frame(target), 1.0 - exp(-rate * delta))
		_w_right = 0.0
	else:
		_w_right = lerpf(_w_right, 1.0, 1.0 - exp(-GRAB_RATE * delta))


## Nadgarstek trzymający rękojeść w punkcie `marker` (oś rękojeści = +Z znacznika, w stronę kashiry):
## palce idą za przedramieniem (od barku do dłoni) z przechyłem ku krawędzi, kciuk i palec wskazujący
## od strony tsuby, środek dłoni odsunięty od osi w stronę grzbietu dłoni.
func _hand_on_handle(marker: Transform3D, side: StringName) -> Transform3D:
	var axis: Vector3 = marker.basis.z.normalized()
	var edge: Vector3 = -marker.basis.y.normalized()
	var shoulder: Vector3 = FppArms.SHOULDER_R if side == &"r" else FppArms.SHOULDER_L
	var reach: Vector3 = (marker.origin - shoulder).normalized() + edge * WRAP_BIAS
	var fingers: Vector3 = reach - axis * reach.dot(axis)
	if fingers.length_squared() < 1e-6:
		fingers = edge
	fingers = fingers.normalized()
	var back: Vector3 = axis.cross(fingers) if side == &"r" else fingers.cross(axis)
	return FppArms.wrist_from_palm(marker.origin + back * PALM_FROM_AXIS, fingers, back)


## Lewa dłoń w bloku: otwarta, wnętrzem na grzbiecie głowni, palce w górę widoku.
func _hand_on_spine(sword: Transform3D) -> Transform3D:
	var blade_dir: Vector3 = -sword.basis.z.normalized()
	var spine: Vector3 = sword.basis.y.normalized()
	var point: Vector3 = (sword * _base_local).origin + blade_dir * SPINE_HOLD
	var fingers: Vector3 = Vector3.UP - spine * Vector3.UP.dot(spine)
	fingers = (fingers - blade_dir * fingers.dot(blade_dir) * 0.5).normalized()
	return FppArms.wrist_from_palm(point + spine * SPINE_PALM, fingers, spine)


func _apply_root(extra: Vector3 = Vector3.ZERO) -> void:
	var basis := Basis(_grip_rot)
	_root.transform = Transform3D(basis, _grip_pos + offset + extra - basis * _grip_r_local.origin)


func _offset_frame(frame: Array) -> Transform3D:
	var t: Transform3D = _frame(frame)
	t.origin += offset
	return t


## Klucze cięcia z kierunkami → [postęp, chwyt, Quaternion]; krawędź ZERO = kierunek ruchu ostrza.
static func _prepare_keys(keys: Array) -> Array:
	var out: Array = []
	for i: int in keys.size():
		var key: Array = keys[i]
		var dir: Vector3 = (key[2] as Vector3).normalized()
		var edge: Vector3 = key[3]
		if edge == Vector3.ZERO:
			var prev: Vector3 = (keys[maxi(i - 1, 0)][2] as Vector3).normalized()
			var next: Vector3 = (keys[mini(i + 1, keys.size() - 1)][2] as Vector3).normalized()
			edge = next - prev
		out.append([key[0], key[1], _pose_quat(dir, edge)])
	return out


## Poza z kluczy w chwili `t` (przed pierwszym kluczem = pierwszy klucz).
static func _sample(keys: Array, t: float) -> Array:
	var first: Array = keys[0]
	if t <= float(first[0]):
		return [first[1], first[2]]
	for i: int in range(1, keys.size()):
		var b: Array = keys[i]
		if t <= float(b[0]):
			var a: Array = keys[i - 1]
			var f: float = (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 1e-4)
			return [(a[1] as Vector3).lerp(b[1] as Vector3, f), (a[2] as Quaternion).slerp(b[2] as Quaternion, f)]
	var last: Array = keys[keys.size() - 1]
	return [last[1], last[2]]


## Obrót katany: -Z modelu = kierunek ostrza, -Y = krawędź tnąca.
static func _pose_quat(dir: Vector3, edge: Vector3) -> Quaternion:
	var z: Vector3 = -dir.normalized()
	var e: Vector3 = edge - dir.normalized() * edge.dot(dir.normalized())
	if e.length_squared() < 1e-6:
		e = Vector3.FORWARD - z * Vector3.FORWARD.dot(z)
		if e.length_squared() < 1e-6:
			e = Vector3.DOWN
	var y: Vector3 = -e.normalized()
	var x: Vector3 = y.cross(z).normalized()
	return Basis(x, z.cross(x), z).get_rotation_quaternion()


## Transformacja węzła względem korzenia modelu (model jeszcze poza drzewem).
func _to_root(node: Node3D) -> Transform3D:
	return _relative(node, _root)


static func _relative(node: Node3D, root: Node) -> Transform3D:
	var t: Transform3D = node.transform
	var parent: Node = node.get_parent()
	while parent != null and parent != root:
		t = (parent as Node3D).transform * t
		parent = parent.get_parent()
	return t
