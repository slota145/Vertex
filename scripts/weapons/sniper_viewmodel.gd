class_name SniperViewmodel
extends LongGunViewmodel
## Model karabinu snajperskiego SR-9 w dłoni (z Blendera: `tools/blender/build_sr9.py`, koncepty E15/E15b) i jego
## mechanika. Po strzale (chwila odrzutu) prawa dłoń puszcza chwyt, łapie kulkę rączki zamka i przeładowuje go
## w 4 krokach (storyboard E15b): w górę (obrót zamka), do tyłu (łuska wylatuje z okna wyrzutowego), do przodu
## (nowy nabój widać, gdy wchodzi do komory), w dół; potem wraca na chwyt. Po ostatnim naboju zamek zostaje
## zamknięty z łuską w komorze (`needs_cycle`): przeładuje go dopiero przeładowanie z pustego (albo dodane
## naboje). Klapki lunety otwierają się przy celowaniu. Dwójnóg zostaje złożony (węzły `bipod_l/r`).
## Przeładowanie (`ReloadTrack`): taktyczne = wymiana magazynka lewą dłonią; z pustego = wymiana magazynka,
## potem prawa dłoń przeładowuje zamek (te same 4 kroki), żeby dosłać nabój.

enum Step { CLOSED, UP, BACK, FORWARD, DOWN }

const SCENE_PATH: String = "res://assets/models/weapons/sniper_sr9.glb"
## Skok zamka (m), jak BOLT_TRAVEL w build_sr9.py, i obrót rączki w górę. Do tyłu = +Z, w górę = +obrót wokół Z.
const BOLT_TRAVEL: float = 0.1
const BOLT_LIFT_DEG: float = 62.0
## Cykl po strzale (s) przy odstępie strzałów `CYCLE_REFERENCE` (szybsza broń = proporcjonalnie krócej):
## odrzut, dłoń do kulki, 4 kroki zamka (w górę, do tyłu, do przodu, w dół), dłoń wraca na chwyt.
const CYCLE_DELAY: float = 0.2
const HAND_REACH_TIME: float = 0.14
const STEP_TIMES: Array[float] = [0.1, 0.15, 0.13, 0.08]
const HAND_RETURN_TIME: float = 0.15
const CYCLE_REFERENCE: float = 1.2
const CYCLE_MIN_SCALE: float = 0.5
## Łuska wylatuje, gdy zamek przejdzie tę część skoku do tyłu.
const EJECT_AT: float = 0.85
## Klapki lunety: obrót przy otwarciu (wokół zawiasu u góry: przednia w przód, tylna do tyłu) i czas.
const CAP_OPEN_DEG: float = 125.0
const CAP_TIME: float = 0.14
## Promień szkła okularu (m), jak lens_r z build_sr9.py (maska lunety).
const EYEPIECE_RADIUS: float = 0.0181
## Kadr.
const HIP_POSITION := Vector3(0.15, -0.15, -0.36)
const HIP_ROTATION_DEG := Vector3(3.0, 6.0, -4.0)
const VIEWMODEL_FOV: float = 55.0
const ADS_VIEWMODEL_FOV: float = 42.0
const ADS_FOV_MULT: float = 0.18
const KICK: float = 0.11
const KICK_RECOVERY: float = 9.0
## Łuska .338.
const CASING_RADIUS: float = 0.0075
const CASING_LENGTH: float = 0.066
## Chwyty dłoni w układzie modelu: [środek dłoni, kierunek palców, grzbiet dłoni].
const GRIP_R := [Vector3(0.032, -0.112, 0.074), Vector3(0.0, -0.3, -0.95), Vector3(1.0, 0.1, 0.0)]
## Lewa pod łożem (przed magazynkiem, za dwójnogiem).
const HANDGUARD_L := [Vector3(-0.012, -0.094, -0.3), Vector3(0.75, 0.25, -0.6), Vector3(-0.25, -1.0, 0.05)]
## Lewa na magazynku (układ magazynka: początek = środek górnej krawędzi gniazda).
const MAG_HAND_L := [Vector3(-0.034, -0.07, -0.01), Vector3(0.15, -0.3, -1.0), Vector3(-1.0, 0.05, 0.0)]
## Prawa na kulce rączki zamka (układ węzła `bolt_knob` = środek kulki, rączka opuszczona): dłoń z prawej,
## palce obejmują kulkę od przodu i od dołu (jak na chwycie, więc przejście z chwytu jest płynne).
const KNOB_R := [Vector3(0.021, 0.006, 0.006), Vector3(0.0, -0.35, -0.94), Vector3(1.0, 0.15, 0.0)]
const POUCH_L := [Vector3(-0.12, -0.5, -0.16), Vector3(0.1, -1.0, -0.25), Vector3(-1.0, 0.0, 0.1)]
## Przechył broni do wymiany magazynka i do przeładowania zamka (prawy bok do gracza).
const TILT_POS := Vector3(-0.07, 0.1, -0.08)
const TILT_ROT := Vector3(6.0, 28.0, -30.0)
const TILT_BOLT_POS := Vector3(-0.03, 0.04, -0.02)
const TILT_BOLT_ROT := Vector3(4.0, -8.0, 16.0)
const MAG_BELOW := Vector3(0.0, -0.12, -0.012)
const MAG_BELOW_ROT := Vector3(10.0, 0.0, 0.0)
## Ścieżki przeładowań (patrz `ReloadTrack`): &"right" = waga prawej dłoni na kulce, &"cycle" = postęp 4 kroków.
const TRACKS: Dictionary = {
	&"tactical": {
		&"hand": [
			[0.0, &"handguard", &"handguard"],
			[0.08, &"handguard", &"handguard"],
			[0.24, &"mag", &"magazine"],
			[0.30, &"mag", &"magazine", Vector3(0.0, -0.02, 0.0)],
			[0.42, &"mag", &"magazine", Vector3(0.0, -0.14, 0.02), Vector3(-10.0, 0.0, 0.0)],
			[0.49, &"mag", &"open", Vector3(-0.08, -0.28, 0.06), Vector3(-20.0, 0.0, 25.0)],
			[0.62, &"pouch", &"magazine"],
			[0.76, &"mag", &"magazine", MAG_BELOW, MAG_BELOW_ROT],
			[0.84, &"mag", &"magazine", Vector3(0.0, -0.01, 0.0)],
			[0.88, &"mag", &"magazine"],
			[0.91, &"mag", &"open"],
			[1.0, &"handguard", &"handguard"],
		],
		&"mag": [[0.0, &"gun"], [0.24, &"hand"], [0.48, &"hidden"], [0.62, &"hand"], [0.88, &"gun"]],
		&"gun": [
			[0.0, Vector3.ZERO, Vector3.ZERO],
			[0.14, TILT_POS, TILT_ROT],
			[0.86, TILT_POS, TILT_ROT],
			[0.9, TILT_POS + Vector3(0.0, 0.012, 0.0), TILT_ROT + Vector3(3.0, 0.0, 0.0)],
			[1.0, Vector3.ZERO, Vector3.ZERO],
		],
		&"events": [[0.29, &"mag_out"], [0.48, &"drop"], [0.62, &"mag_new"], [0.875, &"mag_in"]],
	},
	&"empty": {
		&"hand": [
			[0.0, &"handguard", &"handguard"],
			[0.05, &"handguard", &"handguard"],
			[0.16, &"mag", &"magazine"],
			[0.2, &"mag", &"magazine", Vector3(0.0, -0.02, 0.0)],
			[0.28, &"mag", &"magazine", Vector3(0.0, -0.14, 0.02), Vector3(-10.0, 0.0, 0.0)],
			[0.33, &"mag", &"open", Vector3(-0.08, -0.28, 0.06), Vector3(-20.0, 0.0, 25.0)],
			[0.42, &"pouch", &"magazine"],
			[0.52, &"mag", &"magazine", MAG_BELOW, MAG_BELOW_ROT],
			[0.57, &"mag", &"magazine", Vector3(0.0, -0.01, 0.0)],
			[0.6, &"mag", &"magazine"],
			[0.63, &"mag", &"open"],
			[0.72, &"handguard", &"handguard"],
			[1.0, &"handguard", &"handguard"],
		],
		&"mag": [[0.0, &"gun"], [0.16, &"hand"], [0.32, &"hidden"], [0.42, &"hand"], [0.6, &"gun"]],
		&"gun": [
			[0.0, Vector3.ZERO, Vector3.ZERO],
			[0.09, TILT_POS, TILT_ROT],
			[0.58, TILT_POS, TILT_ROT],
			[0.61, TILT_POS + Vector3(0.0, 0.012, 0.0), TILT_ROT + Vector3(3.0, 0.0, 0.0)],
			[0.68, TILT_BOLT_POS, TILT_BOLT_ROT],
			[0.93, TILT_BOLT_POS, TILT_BOLT_ROT],
			[1.0, Vector3.ZERO, Vector3.ZERO],
		],
		&"right": [[0.6, 0.0], [0.68, 1.0], [0.92, 1.0], [1.0, 0.0]],
		&"cycle": [[0.68, 0.0], [0.92, 1.0]],
		&"events": [[0.19, &"mag_out"], [0.32, &"drop"], [0.42, &"mag_new"], [0.595, &"mag_in"]],
	},
}

## W komorze jest łuska po ostatnim naboju (zamek nie przeładowany).
var needs_cycle: bool = false

var _bolt: Node3D
var _handle: Node3D
var _knob: Node3D
var _chamber_round: Node3D
var _cap_front: Node3D
var _cap_rear: Node3D
var _bolt_rest: Vector3
var _chamber_rest: Vector3
var _knob_hand: Transform3D
var _tracks: Dictionary = {}
## Cykl po strzale: czas od strzału (-1 = brak), skala czasu, czy dosłać nabój.
var _cycle_t: float = -1.0
var _cycle_k: float = 1.0
var _cycle_chamber: bool = true
## Bieżący cykl zamka: postęp 4 kroków 0..1 (-1 = brak), krok, waga prawej dłoni na kulce.
var _phase: float = -1.0
var _step: Step = Step.CLOSED
var _hand_w: float = 0.0
## Łuska w komorze do wyrzucenia w tym cyklu, czy już wyleciała, czy dosyłamy nowy nabój.
var _spent: bool = false
var _ejected: bool = true
var _chambering: bool = false
var _prev_step: Step = Step.CLOSED
var _caps: float = 0.0
## Klapki mają się otwierać (dźwięk przy zmianie).
var _caps_open: bool = false


## Model budowany od razu (przed wejściem do drzewa), żeby wołający mógł wziąć znaczniki lufy i wyrzutu.
func _init() -> void:
	_setup(SCENE_PATH, EYEPIECE_RADIUS)
	_bolt = _part("bolt")
	_handle = _part("bolt_handle")
	_knob = _part("bolt_knob")
	_chamber_round = _part("chamber_round")
	_cap_front = _part("scope_cap_front")
	_cap_rear = _part("scope_cap_rear")
	_bolt_rest = _bolt.position
	_chamber_rest = _chamber_round.position
	_chamber_round.visible = false
	_casing_radius = CASING_RADIUS
	_casing_length = CASING_LENGTH
	_casing_dir = Vector3(1.0, 0.8, 0.1)
	_casing_speed = Vector2(1.3, 1.8)
	_add_anchor(&"grip_r", _root, GRIP_R)
	_add_anchor(&"handguard_l", _root, HANDGUARD_L)
	_add_anchor(&"knob_r", _knob, KNOB_R)
	_mag_hand = _frame(MAG_HAND_L)
	_pouch_hand = _frame(POUCH_L)
	_tracks[false] = ReloadTrack.new(TRACKS[&"tactical"])
	_tracks[true] = ReloadTrack.new(TRACKS[&"empty"])


func get_hip_position() -> Vector3:
	return HIP_POSITION


func get_hip_rotation_deg() -> Vector3:
	return HIP_ROTATION_DEG


func get_viewmodel_fov() -> float:
	return VIEWMODEL_FOV


func get_ads_viewmodel_fov() -> float:
	return ADS_VIEWMODEL_FOV


func get_ads_fov_mult() -> float:
	return ADS_FOV_MULT


func get_kick() -> float:
	return KICK


func get_kick_recovery() -> float:
	return KICK_RECOVERY


## Zamek w ruchu (po strzale albo dosyłanie po dodaniu naboi): nie da się strzelić.
func is_busy() -> bool:
	return _cycle_t >= 0.0


func wants_empty_reload(rounds: int) -> bool:
	return rounds <= 0 or needs_cycle


func get_reload_track(empty: bool) -> ReloadTrack:
	return _tracks[empty]


## Krok cyklu zamka (`Step`).
func get_bolt_step() -> Step:
	return _step


## Położenie zamka: 0 = z przodu, 1 = w pełni cofnięty.
func get_bolt_offset() -> float:
	return (_bolt.position.z - _bolt_rest.z) / BOLT_TRAVEL


## Obrót rączki: 0 = opuszczona (zaryglowany), 1 = w górze.
func get_bolt_lift() -> float:
	return _bolt.rotation.z / deg_to_rad(BOLT_LIFT_DEG)


## Waga prawej dłoni na kulce rączki (0 = na chwycie, 1 = na kulce).
func get_right_hand_on_bolt() -> float:
	return _hand_w


## Otwarcie klapek lunety 0..1.
func get_caps_open() -> float:
	return _caps


func get_bolt_knob() -> Node3D:
	return _knob


func get_scope_cap(front: bool) -> Node3D:
	return _cap_front if front else _cap_rear


func is_chambering() -> bool:
	return _chamber_round.visible


## Położenie zamka (x = obrót 0..1, y = skok 0..1) i krok dla postępu `p` 4 kroków (0..1).
static func bolt_pose(p: float) -> Vector3:
	var total: float = 0.0
	for t: float in STEP_TIMES:
		total += t
	var a: float = STEP_TIMES[0] / total
	var b: float = a + STEP_TIMES[1] / total
	var c: float = b + STEP_TIMES[2] / total
	if p < a:
		return Vector3(smoothstep(0.0, a, p), 0.0, Step.UP)
	if p < b:
		return Vector3(1.0, _ease_out(inverse_lerp(a, b, p)), Step.BACK)
	if p < c:
		return Vector3(1.0, 1.0 - _ease_in(inverse_lerp(b, c, p)), Step.FORWARD)
	if p < 1.0:
		return Vector3(1.0 - smoothstep(c, 1.0, p), 0.0, Step.DOWN)
	return Vector3(0.0, 0.0, Step.CLOSED)


func on_fired(cycle_time: float, empty: bool) -> void:
	super.on_fired(cycle_time, empty)
	_spent = true
	if empty:
		# Ostatni nabój: zamek zostaje zamknięty z łuską w komorze.
		needs_cycle = true
		_cycle_t = -1.0
		return
	_start_cycle(clampf(cycle_time / CYCLE_REFERENCE, CYCLE_MIN_SCALE, 1.0), true, 0.0)


func _start_cycle(k: float, chamber: bool, start: float) -> void:
	_cycle_t = start
	_cycle_k = k
	_cycle_chamber = chamber
	_ejected = false


func _animate_action(delta: float, ammo_ratio: float, reload: float) -> void:
	var phase: float = -1.0
	var hand: float = 0.0
	if reload >= 0.0:
		_cycle_t = -1.0
		if _reload_empty:
			var track: ReloadTrack = _tracks[true]
			phase = track.progress(&"cycle", reload)
			hand = track.value(&"right", reload, 0.0)
			if phase >= 0.0 and _phase < 0.0:
				# Początek przeładowania zamka: z komory wyleci łuska (jeśli jest), wejdzie nowy nabój.
				_ejected = false
				_cycle_chamber = true
			if reload > float(TRACKS[&"empty"][&"cycle"][1][0]):
				needs_cycle = false
	else:
		if _cycle_t < 0.0 and needs_cycle and ammo_ratio > 0.0:
			# Naboje dodane bez przeładowania: dłoń od razu przeładowuje zamek.
			_start_cycle(1.0, true, CYCLE_DELAY)
		if _cycle_t >= 0.0:
			_cycle_t += delta / _cycle_k
			var t: float = _cycle_t - CYCLE_DELAY
			var steps: float = 0.0
			for s: float in STEP_TIMES:
				steps += s
			if t >= 0.0:
				hand = smoothstep(0.0, HAND_REACH_TIME, t)
				var after: float = t - HAND_REACH_TIME - steps
				if t >= HAND_REACH_TIME:
					phase = minf(1.0, (t - HAND_REACH_TIME) / steps)
				if after > 0.0:
					phase = -1.0
					needs_cycle = false
					hand = 1.0 - smoothstep(0.0, HAND_RETURN_TIME, after)
					if after >= HAND_RETURN_TIME:
						_cycle_t = -1.0
						hand = 0.0
	_hand_w = hand
	_set_bolt(phase)
	if aiming != _caps_open:
		_caps_open = aiming
		Fx.play_sound(Fx.SCOPE_CAP_FLIP, -8.0, 0.08)
	_caps = move_toward(_caps, 1.0 if aiming else 0.0, delta / CAP_TIME)
	var open: float = deg_to_rad(CAP_OPEN_DEG) * _ease_out(_caps)
	_cap_front.rotation.x = open
	_cap_rear.rotation.x = -open


func _set_bolt(phase: float) -> void:
	_phase = phase
	var pose: Vector3 = bolt_pose(phase) if phase >= 0.0 else Vector3.ZERO
	_step = int(pose.z) as Step if phase >= 0.0 else Step.CLOSED
	_bolt.rotation.z = deg_to_rad(BOLT_LIFT_DEG) * pose.x
	_bolt.position = _bolt_rest + Vector3(0.0, 0.0, BOLT_TRAVEL * pose.y)
	if _step != _prev_step:
		match _step:
			# Otwarcie (rączka w górę i zamek do tyłu) i zamknięcie (do przodu i rączka w dół).
			Step.UP:
				Fx.play_sound(Fx.BOLT_OPEN, -5.0, 0.05)
			Step.FORWARD:
				Fx.play_sound(Fx.BOLT_CLOSE, -5.0, 0.05)
		_prev_step = _step
	if _step == Step.BACK and pose.y >= EJECT_AT and not _ejected:
		_ejected = true
		if _spent:
			_spent = false
			_eject_casing()
	# Nowy nabój jedzie przed czołem zamka do komory (widać go w oknie wyrzutowym).
	_chambering = _step == Step.FORWARD and _cycle_chamber
	_chamber_round.visible = _chambering and pose.y > 0.05
	_chamber_round.position = _chamber_rest + Vector3(0.0, -0.006 * pose.y, BOLT_TRAVEL * pose.y)


func _right_hand(grip: Transform3D, to_space: Transform3D) -> Transform3D:
	if _hand_w <= 0.0:
		return grip
	var knob: Transform3D = to_space * (_anchors[&"knob_r"] as Node3D).global_transform
	return grip.interpolate_with(knob, smoothstep(0.0, 1.0, _hand_w))


func _right_pose() -> StringName:
	return &"bolt_knob" if _hand_w > 0.5 else &"grip"

