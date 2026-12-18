class_name ShotgunViewmodel
extends WeaponViewmodel
## Model SG-12 w dłoni (z Blendera: `tools/blender/build_sg12.py`) i jego mechanika (storyboard E12d):
## po strzale chwila odrzutu, czółno do tyłu (zamek odsłania okno wyrzutowe, łuska wylatuje w przestrzeni
## widoku), do przodu (kolejny nabój widać w oknie, gdy wchodzi do komory). Po ostatnim naboju czółno
## zostaje z tyłu (`action_open`) i zamyka się dopiero, gdy w magazynku znów są naboje (po ładowaniu
## dłoń wraca na czółno i dosyła nabój). Ładowanie po jednym naboju (`ShotgunReload`): broń przechyla się
## oknem ładowania do gracza, lewa dłoń bierze nabój z pasa i kciukiem wpycha go pod komorę (klapka się
## uchyla), aż strzał albo pełny magazynek je przerwie. Prawa dłoń na szyjce kolby, lewa na czółnie.
## `HitscanWeapon` woła `on_fired()`, co klatkę `animate()`, a po nim `drive_arms()`.

const SCENE_PATH: String = "res://assets/models/weapons/shotgun_sg12.glb"
## Skok czółna i zamka (m), jak PUMP_TRAVEL w build_sg12.py. Do tyłu = +Z.
const PUMP_TRAVEL: float = 0.075
## Pompka po strzale (s) przy odstępie strzałów `PUMP_REFERENCE_CYCLE` (szybsza broń = proporcjonalnie
## krócej): odczekanie odrzutu, czółno do tyłu (łuska), chwila z tyłu, do przodu (nabój do komory).
const PUMP_DELAY: float = 0.2
const PUMP_BACK_TIME: float = 0.1
const PUMP_HOLD_TIME: float = 0.03
const PUMP_FORWARD_TIME: float = 0.1
const PUMP_REFERENCE_CYCLE: float = 0.8
const PUMP_MIN_SCALE: float = 0.35
## Zamknięcie otwartego zamka po załadowaniu: dłoń wraca na czółno, potem czółno do przodu (s).
const CHAMBER_DELAY: float = 0.18
const CHAMBER_TIME: float = 0.12
## Powrót lewej dłoni na czółno po ładowaniu (s) i tempo wejścia/wyjścia z przechyłu (1/s).
const RETURN_TIME: float = 0.18
const ROLL_RATE: float = 6.0
## Przechył broni do ładowania (przesunięcie, obrót°): okno ładowania pod komorą w stronę lewej dłoni i gracza.
const ROLL_POS := Vector3(-0.1, 0.09, 0.0)
const ROLL_ROT := Vector3(10.0, 32.0, -65.0)
## Szarpnięcie broni pompką przy pełnym skoku czółna (przesunięcie, obrót°).
const PUMP_JOLT_POS := Vector3(0.0, -0.004, 0.014)
const PUMP_JOLT_ROT := Vector3(-2.5, 0.0, 3.0)
const TRIGGER_PULL_DEG: float = 14.0
const GATE_OPEN_DEG: float = 55.0
## Rdzeń: jasność w spoczynku (ułamek jasności z modelu) i błysk po strzale.
const CORE_IDLE: float = 0.35
const CORE_FLASH: float = 1.2
const CORE_FLASH_DECAY: float = 3.0
## Łuski: lecą z okna wyrzutowego w prawo i w górę (układ broni), prędkość (m/s), rozrzut, grawitacja,
## czas życia, obrót (rad/s).
const HULL_DIR := Vector3(1.0, 0.8, 0.15)
const HULL_SPEED := Vector2(1.5, 2.0)
const HULL_JITTER: float = 0.2
const HULL_GRAVITY: float = 7.5
const HULL_LIFETIME: float = 0.7
const HULL_SPIN := Vector2(9.0, 16.0)
## Chwyty dłoni: [środek dłoni, kierunek palców, grzbiet dłoni].
## Prawa: dłoń na prawym boku szyjki kolby, palce w przód i w dół (prostopadle do pochylonej szyjki).
const GRIP_R := [Vector3(0.028, -0.05, 0.088), Vector3(0.0, -0.6, -0.8), Vector3(1.0, 0.1, 0.0)]
## Lewa na czółnie (układ czółna: początek = tył czółna na osi rury magazynka): od spodu, palce oplatają prawy bok.
const PUMP_L := [Vector3(-0.012, -0.05, -0.09), Vector3(0.75, 0.25, -0.6), Vector3(-0.25, -1.0, 0.05)]
## Ładownica z nabojami na pasie (przestrzeń widoku, poza kadrem).
const POUCH_L := [Vector3(-0.1, -0.5, -0.12), Vector3(0.1, -1.0, -0.25), Vector3(-1.0, 0.0, 0.1)]
## Nabój przy wlocie okna ładowania (układ wlotu `gate_mouth`, -Z = do przodu): nad wlotem, czubkiem do
## przodu i lekko w górę (położenie, obrót°).
const SHELL_AT_GATE := [Vector3(0.0, -0.002, 0.012), Vector3(10.0, 0.0, 0.0)]
## Dłoń trzymająca nabój (układ naboju: -Z = czubek, +X = prawa strona broni): pod nabojem i z lewej,
## palce wzdłuż naboju, kciuk za stopką.
const HAND_ON_SHELL := [Vector3(-0.01, -0.03, 0.055), Vector3(0.0, 0.25, -1.0), Vector3(-0.25, -1.0, 0.0)]

## Czółno zostało z tyłu po ostatnim naboju.
var action_open: bool = false
## Przestrzeń, w której lecą łuski (rodzic modelu broni i ramion); bez niej łuski lecą w układzie modelu.
var casing_space: Node3D

var _pump: Node3D
var _bolt: Node3D
var _gate: Node3D
var _trigger: Node3D
var _gate_mouth: Node3D
## Nabój z modelu: widoczny w oknie wyrzutowym, gdy wchodzi do komory; jego kopie to nabój w dłoni i łuski.
var _shell: Node3D
var _hand_shell: Node3D
var _pump_rest: Vector3
var _bolt_rest: Vector3
var _shell_rest: Vector3
var _pump_hand: Transform3D
var _pouch_hand: Transform3D
var _shell_gate: Transform3D
var _hand_on_shell: Transform3D
var _shell_in_hand: Transform3D
var _core_material: StandardMaterial3D
var _core_energy: float = 1.0
var _core_flash: float = 0.0
## Położenie czółna 0..1 (1 = z tyłu).
var _pump_offset: float = 0.0
## Pompka po strzale: czas od strzału (-1 = brak), skala czasu, czy dosłać nabój, czy łuska już wyleciała.
var _cycle_t: float = -1.0
var _cycle_k: float = 1.0
var _cycle_chamber: bool = true
var _cycle_ejected: bool = false
var _cycle_sound: bool = false
## Zamykanie otwartego zamka (czas od decyzji, -1 = brak).
var _chamber_t: float = -1.0
## Nabój jedzie do komory (widoczny w oknie wyrzutowym).
var _chambering: bool = false
## Ładowanie: postęp bieżącego naboju (-1 = brak), numer naboju w tym ładowaniu, stan naboju w dłoni.
var _reload_t: float = -1.0
var _round: int = 0
var _shell_state: StringName = &"hidden"
## Powrót lewej dłoni na czółno: ostatnia poza dłoni z ładowania i postęp 0..1.
var _hand_last := Transform3D.IDENTITY
var _return_w: float = 1.0
var _roll_w: float = 0.0
var _jolt: float = 0.0


## Model budowany od razu (przed wejściem do drzewa), żeby broń mogła wziąć znaczniki lufy i wyrzutu.
func _init() -> void:
	_load_model(SCENE_PATH)
	_pump = _part("pump")
	_bolt = _part("bolt")
	_gate = _part("loading_gate")
	_trigger = _part("trigger")
	_gate_mouth = _part("gate_mouth")
	_shell = _part("shell")
	_pump_rest = _pump.position
	_bolt_rest = _bolt.position
	_shell_rest = _shell.position
	_shell.visible = false
	_hand_shell = _shell.duplicate() as Node3D
	_hand_shell.name = &"hand_shell"
	_hand_shell.visible = false
	_root.add_child(_hand_shell)
	var core := _part("core") as MeshInstance3D
	for i: int in core.mesh.get_surface_count():
		var mat := core.mesh.surface_get_material(i) as StandardMaterial3D
		if mat != null and mat.emission_enabled:
			_core_material = mat.duplicate() as StandardMaterial3D
			_core_energy = mat.emission_energy_multiplier
			core.set_surface_override_material(i, _core_material)
	_add_anchor(&"grip_r", _root, GRIP_R)
	_add_anchor(&"pump_l", _pump, PUMP_L)
	_pouch_hand = _frame(POUCH_L)
	_shell_gate = Transform3D(Basis.from_euler((SHELL_AT_GATE[1] as Vector3) * (PI / 180.0)), SHELL_AT_GATE[0] as Vector3)
	_hand_on_shell = _frame(HAND_ON_SHELL)
	_shell_in_hand = _hand_on_shell.affine_inverse()


## Położenie czółna (i zamka): 0 = z przodu, 1 = z tyłu.
func get_pump_offset() -> float:
	return (_pump.position.z - _pump_rest.z) / PUMP_TRAVEL


func get_bolt_offset() -> float:
	return (_bolt.position.z - _bolt_rest.z) / PUMP_TRAVEL


## Pompka po strzale albo zamykanie zamka w toku.
func is_cycling() -> bool:
	return _cycle_t >= 0.0 or _chamber_t >= 0.0


## Nabój widoczny w oknie wyrzutowym (wchodzi do komory).
func is_chambering() -> bool:
	return _shell.visible


## Uchylenie klapki okna ładowania 0..1.
func get_gate_open() -> float:
	return _gate.rotation.x / deg_to_rad(GATE_OPEN_DEG)


## Nabój w ładowaniu: &"hand" (w lewej dłoni) albo &"hidden".
func get_shell_state() -> StringName:
	return _shell_state


func get_hand_shell() -> Node3D:
	return _hand_shell


## Wlot okna ładowania (testy, podgląd).
func get_gate_mouth() -> Node3D:
	return _gate_mouth


## Strzał: pompka trwa tym krócej, im krótszy `cycle_time` (odstęp strzałów); `empty` = to był ostatni
## nabój (czółno zostaje z tyłu).
func on_fired(cycle_time: float, empty: bool) -> void:
	if action_open or _chamber_t >= 0.0:
		# Strzał z otwartym zamkiem (np. przerwane ładowanie): zamek domyka się od razu.
		action_open = false
		_chamber_t = -1.0
		_set_pump(0.0)
	_cycle_t = 0.0
	_cycle_k = clampf(cycle_time / PUMP_REFERENCE_CYCLE, PUMP_MIN_SCALE, 1.0)
	_cycle_chamber = not empty
	_cycle_ejected = false
	_cycle_sound = false
	_core_flash = 1.0


## Co klatkę. `rounds` = naboje w magazynku, `reload` = postęp ładowania bieżącego naboju (ujemny, gdy
## nie ładujemy).
func animate(delta: float, rounds: int, trigger_held: bool, reload: float) -> void:
	var prev: float = _reload_t
	_reload_t = reload
	if reload >= 0.0:
		if prev < 0.0:
			_round = 0
		elif reload < prev:
			_round += 1
		_shell_state = ShotgunReload.shell_state(reload)
		_return_w = 0.0
	else:
		_shell_state = &"hidden"
		_return_w = minf(1.0, _return_w + delta / RETURN_TIME)
	_update_pump(delta, rounds, reload)
	_gate.rotation.x = deg_to_rad(GATE_OPEN_DEG) * (ShotgunReload.gate_open(reload) if reload >= 0.0 else 0.0)
	var pull: float = 1.0 if trigger_held and reload < 0.0 else 0.0
	_trigger.rotation.x = lerpf(_trigger.rotation.x, -deg_to_rad(TRIGGER_PULL_DEG) * pull, 1.0 - exp(-40.0 * delta))
	_core_flash = maxf(0.0, _core_flash - CORE_FLASH_DECAY * delta)
	if _core_material != null:
		_core_material.emission_energy_multiplier = _core_energy * (CORE_IDLE + _core_flash * CORE_FLASH)
	_update_pose(delta, reload)
	_update_casings(delta, HULL_GRAVITY, HULL_LIFETIME)
	_hand_shell.visible = _shell_state == &"hand"


## Ręce trzymające broń: nadgarstki z punktów chwytu, przeliczone do przestrzeni `space` (rodzic ramion).
## W ładowaniu lewa dłoń idzie po kluczach `ShotgunReload`, a nabój w dłoni jedzie razem z nią.
func drive_arms(arms: FppArms, space: Node3D, delta: float) -> void:
	var to_space: Transform3D = space.global_transform.affine_inverse()
	_pump_hand = to_space * (_anchors[&"pump_l"] as Node3D).global_transform
	var left: Transform3D = _pump_hand
	var pose: StringName = &"handguard"
	if _reload_t >= 0.0:
		var seg: Vector2 = ShotgunReload.hand_segment(_reload_t)
		var i: int = int(seg.x)
		var keys: Array = ShotgunReload.HAND
		left = _hand_source(keys[i - 1] as Array, to_space).interpolate_with(_hand_source(keys[i] as Array, to_space), seg.y)
		pose = keys[i][2]
		_hand_last = left
	elif _return_w < 1.0:
		left = _hand_last.interpolate_with(_pump_hand, smoothstep(0.0, 1.0, _return_w))
	arms.set_pose(&"l", pose)
	arms.solve(to_space * (_anchors[&"grip_r"] as Node3D).global_transform, left, delta)
	if _hand_shell.visible:
		_hand_shell.global_transform = arms.get_wrist_global(&"l") * _shell_in_hand


func _update_pump(delta: float, rounds: int, reload: float) -> void:
	var offset: float = _pump_offset
	var moving: bool = false
	_chambering = false
	if _cycle_t >= 0.0:
		moving = true
		_cycle_t += delta
		var t: float = (_cycle_t - PUMP_DELAY * _cycle_k) / _cycle_k
		offset = 0.0
		if t >= 0.0 and not _cycle_sound:
			_cycle_sound = true
			if _cycle_chamber:
				Fx.play_sound(Fx.SHOTGUN_PUMP, -5.0, 0.05)
			else:
				Fx.play_sound(Fx.BOLT_PULL, -5.0, 0.05)
		if t >= 0.0 and t < PUMP_BACK_TIME:
			offset = _ease_out(t / PUMP_BACK_TIME)
		elif t >= PUMP_BACK_TIME:
			if not _cycle_ejected:
				_cycle_ejected = true
				_eject_hull()
			var fwd: float = (t - PUMP_BACK_TIME - PUMP_HOLD_TIME) / PUMP_FORWARD_TIME
			if not _cycle_chamber:
				offset = 1.0
				action_open = true
				_cycle_t = -1.0
			elif fwd < 0.0:
				offset = 1.0
			elif fwd < 1.0:
				offset = 1.0 - _ease_in(fwd)
				_chambering = true
			else:
				offset = 0.0
				_cycle_t = -1.0
	elif action_open:
		offset = 1.0
		# Naboje w magazynku (po ładowaniu albo bez niego): dłoń wraca na czółno i dosyła nabój.
		if _chamber_t < 0.0 and reload < 0.0 and rounds > 0:
			_chamber_t = 0.0
		if _chamber_t >= 0.0:
			moving = true
			var before: float = _chamber_t
			_chamber_t += delta
			var t: float = (_chamber_t - CHAMBER_DELAY) / CHAMBER_TIME
			if before < CHAMBER_DELAY and _chamber_t >= CHAMBER_DELAY:
				Fx.play_sound(Fx.BOLT_RELEASE, -5.0, 0.05)
			if t >= 1.0:
				offset = 0.0
				action_open = false
				_chamber_t = -1.0
			elif t >= 0.0:
				offset = 1.0 - _ease_in(t)
				_chambering = true
	_set_pump(offset)
	_jolt = lerpf(_jolt, offset if moving else 0.0, 1.0 - exp(-25.0 * delta))


func _set_pump(offset: float) -> void:
	_pump_offset = offset
	var back := Vector3(0.0, 0.0, PUMP_TRAVEL * offset)
	_pump.position = _pump_rest + back
	_bolt.position = _bolt_rest + back
	# Nabój dosyłany do komory jedzie przed zamkiem (spoczynek = w komorze).
	_shell.position = _shell_rest + back
	_shell.visible = _chambering and offset > 0.05


## Przechył do ładowania (płynnie wchodzi i wychodzi), szarpnięcie pompką i przy wpychaniu naboju.
func _update_pose(delta: float, reload: float) -> void:
	_roll_w = move_toward(_roll_w, 1.0 if reload >= 0.0 else 0.0, delta * ROLL_RATE)
	var w: float = smoothstep(0.0, 1.0, _roll_w)
	var push: float = ShotgunReload.push_jolt(reload) if reload >= 0.0 else 0.0
	position = ROLL_POS * w + (ShotgunReload.PUSH_JOLT[0] as Vector3) * push + PUMP_JOLT_POS * _jolt
	rotation = (ROLL_ROT * w + (ShotgunReload.PUSH_JOLT[1] as Vector3) * push + PUMP_JOLT_ROT * _jolt) * (PI / 180.0)


## Łuska z okna wyrzutowego: kopia naboju z modelu, leci w przestrzeni `casing_space`.
func _eject_hull() -> void:
	var space: Node3D = casing_space if casing_space != null else self
	var to_space: Transform3D = space.global_transform.affine_inverse() * _ejector.global_transform
	var basis: Basis = to_space.basis.orthonormalized()
	var dir: Vector3 = (HULL_DIR.normalized() + Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0),
			randf_range(-1.0, 1.0)) * HULL_JITTER).normalized()
	var hull := _shell.duplicate() as Node3D
	hull.visible = true
	space.add_child(hull)
	hull.transform = Transform3D(basis, to_space.origin)
	var axis := Vector3(randf_range(-0.3, 0.3), 1.0, randf_range(-0.3, 0.3)).normalized()
	_launch_casing(hull, basis * dir * randf_range(HULL_SPEED.x, HULL_SPEED.y), basis * axis,
			randf_range(HULL_SPIN.x, HULL_SPIN.y))


## Źródło klucza ręki (`ShotgunReload.HAND`) jako nadgarstek w przestrzeni ramion.
func _hand_source(key: Array, to_space: Transform3D) -> Transform3D:
	var source: StringName = key[1]
	var offset: Vector3 = key[3] if key.size() > 3 else Vector3.ZERO
	if source == &"start":
		if _round == 0:
			return _pump_hand
		source = &"gate"
		offset = ShotgunReload.PUSHED
	if source == &"pouch":
		return _pouch_hand
	return to_space * _gate_mouth.global_transform * Transform3D(Basis.IDENTITY, offset) * _shell_gate * _hand_on_shell
