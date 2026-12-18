class_name DmrViewmodel
extends LongGunViewmodel
## Model karabinu wyborowego DM-5 w dłoni (z Blendera: `tools/blender/build_dm5.py`, koncepty E14/E14b) i jego
## mechanika: ogień pojedynczy, przy każdym strzale suwadło cofa się szybko (krócej niż odstęp strzałów) i wyrzuca
## łuskę na końcu skoku, po ostatnim naboju zostaje z tyłu (zaczep zamka), pokrywa okna wyrzutowego odskakuje przy
## pierwszym strzale, rdzeń błyska. Odrzut w dłoni mocniejszy niż AR-7 (`get_kick`), luneta 4× (`get_ads_fov_mult`).
## Przeładowanie (`ReloadTrack`, jak AR-7): taktyczne = lewa dłoń wyjmuje magazynek, odrzuca go, bierze nowy
## z ładownicy i wsuwa; z pustego = nowy magazynek, potem dłoń sięga do rączki napinającej „T” z tyłu komory,
## dociąga ją (z suwadłem) i puszcza.

const SCENE_PATH: String = "res://assets/models/weapons/dmr_dm5.glb"
## Skok suwadła i rączki napinającej (m), jak BOLT_TRAVEL w build_dm5.py. Do tyłu = +Z.
const BOLT_TRAVEL: float = 0.09
## Cykl suwadła po strzale (s): niezależny od odstępu strzałów, w tych granicach.
const BOLT_CYCLE_MIN: float = 0.09
const BOLT_CYCLE_MAX: float = 0.13
## Część cyklu, w której suwadło jedzie do tyłu (łuska wylatuje na jej końcu).
const BOLT_BACK_PART: float = 0.4
const BOLT_RELEASE_TIME: float = 0.06
## Dociągnięcie rączki za zaczep (ułamek skoku) przed puszczeniem.
const BOLT_OVERPULL: float = 1.06
## Rączka napinająca wraca pod sprężyną (s).
const CHARGING_RETURN_TIME: float = 0.05
const DUST_COVER_OPEN_DEG: float = 100.0
const DUST_COVER_TIME: float = 0.07
## Promień szkła okularu (m), jak lens_r z build_dm5.py (maska lunety).
const EYEPIECE_RADIUS: float = 0.0099
## Kadr: biodro i FOV broni (przy celowaniu mniejszy: okular zajmuje ~2/3 wysokości ekranu).
const HIP_POSITION := Vector3(0.15, -0.135, -0.37)
const HIP_ROTATION_DEG := Vector3(3.0, 6.0, -4.0)
const VIEWMODEL_FOV: float = 55.0
const ADS_VIEWMODEL_FOV: float = 27.0
const ADS_FOV_MULT: float = 0.35
const KICK: float = 0.07
const KICK_RECOVERY: float = 13.0
## Łuska 7,62 (trochę większa niż prawdziwa, żeby była czytelna w ruchu).
const CASING_RADIUS: float = 0.0064
const CASING_LENGTH: float = 0.054
## Chwyty dłoni w układzie modelu: [środek dłoni, kierunek palców, grzbiet dłoni].
## Prawa: na prawym boku rękojeści (jak AR-7: rękojeść DM-5 jest w tym samym miejscu).
const GRIP_R := [Vector3(0.032, -0.108, 0.088), Vector3(0.0, -0.37, -0.93), Vector3(1.0, 0.1, 0.0)]
## Lewa: od spodu łoża, palce oplatają prawy bok, kciuk wzdłuż lewego boku.
const HANDGUARD_L := [Vector3(-0.012, -0.064, -0.3), Vector3(0.75, 0.25, -0.6), Vector3(-0.25, -1.0, 0.05)]
## Lewa na magazynku (układ magazynka: początek = środek górnej krawędzi gniazda, dół = -Y, przód = -Z).
const MAG_HAND_L := [Vector3(-0.032, -0.11, -0.012), Vector3(0.15, -0.3, -1.0), Vector3(-1.0, 0.05, 0.0)]
## Lewa na rączce napinającej (układ modelu, rączka w spoczynku): od góry z tyłu, dwa palce za lewym skrzydełkiem.
const CHARGING_L := [Vector3(-0.03, 0.058, 0.128), Vector3(0.45, -0.55, -0.7), Vector3(-0.35, 0.75, -0.55)]
## Ładownica na lewym boku kamizelki (przestrzeń widoku, poza kadrem).
const POUCH_L := [Vector3(-0.12, -0.5, -0.16), Vector3(0.1, -1.0, -0.25), Vector3(-1.0, 0.0, 0.1)]
## Przechył broni do wymiany magazynka (lewy bok i spód do gracza) i do rączki napinającej (broń dalej i niżej,
## lufa w górę, wierzch do lewej dłoni: przedramię nie zasłania kadru).
const TILT_POS := Vector3(-0.08, 0.12, -0.1)
const TILT_ROT := Vector3(6.0, 30.0, -32.0)
const TILT_CH_POS := Vector3(-0.06, 0.0, -0.1)
const TILT_CH_ROT := Vector3(6.0, 28.0, 8.0)
## Magazynek pod gniazdem, przechylony do wsunięcia (najpierw przód).
const MAG_BELOW := Vector3(0.0, -0.17, -0.015)
const MAG_BELOW_ROT := Vector3(12.0, 0.0, 0.0)
## Klucze przeładowań (patrz `ReloadTrack`). Źródło &"charging" = rączka napinająca w spoczynku + przesunięcie.
const TRACKS: Dictionary = {
	&"tactical": {
		&"hand": [
			[0.0, &"handguard", &"handguard"],
			[0.07, &"handguard", &"handguard"],
			[0.22, &"mag", &"magazine"],
			[0.28, &"mag", &"magazine", Vector3(0.0, -0.02, 0.0)],
			[0.40, &"mag", &"magazine", Vector3(0.0, -0.18, 0.02), Vector3(-10.0, 0.0, 0.0)],
			[0.47, &"mag", &"open", Vector3(-0.08, -0.32, 0.06), Vector3(-20.0, 0.0, 25.0)],
			[0.60, &"pouch", &"magazine"],
			[0.74, &"mag", &"magazine", MAG_BELOW, MAG_BELOW_ROT],
			[0.82, &"mag", &"magazine", Vector3(0.0, -0.012, 0.0)],
			[0.86, &"mag", &"magazine"],
			[0.89, &"mag", &"open"],
			[1.0, &"handguard", &"handguard"],
		],
		&"mag": [[0.0, &"gun"], [0.22, &"hand"], [0.46, &"hidden"], [0.60, &"hand"], [0.86, &"gun"]],
		&"gun": [
			[0.0, Vector3.ZERO, Vector3.ZERO],
			[0.13, TILT_POS, TILT_ROT],
			[0.84, TILT_POS, TILT_ROT],
			[0.88, TILT_POS + Vector3(0.0, 0.012, 0.0), TILT_ROT + Vector3(3.0, 0.0, 0.0)],
			[1.0, Vector3.ZERO, Vector3.ZERO],
		],
		&"events": [[0.27, &"mag_out"], [0.46, &"drop"], [0.60, &"mag_new"], [0.855, &"mag_in"]],
	},
	&"empty": {
		&"hand": [
			[0.0, &"handguard", &"handguard"],
			[0.05, &"handguard", &"handguard"],
			[0.16, &"mag", &"magazine"],
			[0.20, &"mag", &"magazine", Vector3(0.0, -0.02, 0.0)],
			[0.28, &"mag", &"open", Vector3(-0.06, -0.24, 0.04), Vector3(-15.0, 0.0, 20.0)],
			[0.38, &"pouch", &"magazine"],
			[0.48, &"mag", &"magazine", MAG_BELOW, MAG_BELOW_ROT],
			[0.53, &"mag", &"magazine", Vector3(0.0, -0.012, 0.0)],
			[0.56, &"mag", &"magazine"],
			[0.58, &"mag", &"open"],
			[0.67, &"charging", &"charging_hook"],
			[0.74, &"charging", &"charging_hook", Vector3(0.0, 0.0, BOLT_TRAVEL * BOLT_OVERPULL)],
			[0.79, &"charging", &"open", Vector3(-0.02, 0.03, BOLT_TRAVEL + 0.03)],
			[0.95, &"handguard", &"handguard"],
			[1.0, &"handguard", &"handguard"],
		],
		&"mag": [[0.0, &"gun"], [0.16, &"hand"], [0.27, &"hidden"], [0.38, &"hand"], [0.56, &"gun"]],
		&"gun": [
			[0.0, Vector3.ZERO, Vector3.ZERO],
			[0.09, TILT_POS, TILT_ROT],
			[0.54, TILT_POS, TILT_ROT],
			[0.57, TILT_POS + Vector3(0.0, 0.012, 0.0), TILT_ROT + Vector3(3.0, 0.0, 0.0)],
			[0.65, TILT_CH_POS, TILT_CH_ROT],
			[0.8, TILT_CH_POS, TILT_CH_ROT],
			[1.0, Vector3.ZERO, Vector3.ZERO],
		],
		## Położenie rączki napinającej i suwadła (0..1+) narzucone przez dłoń.
		&"charging": [[0.67, 0.0], [0.74, BOLT_OVERPULL]],
		&"bolt": [[0.67, 1.0], [0.74, BOLT_OVERPULL]],
		&"events": [[0.19, &"mag_out"], [0.27, &"drop"], [0.38, &"mag_new"], [0.555, &"mag_in"], [0.69, &"bolt_pull"],
			[0.745, &"bolt_release"]],
	},
}

## Suwadło trzymane z tyłu po ostatnim naboju.
var bolt_locked: bool = false

var _bolt: Node3D
var _charging: Node3D
var _dust_cover: Node3D
var _bolt_rest: Vector3
var _charging_rest: Vector3
var _charging_hand: Transform3D
var _tracks: Dictionary = {}
## Faza cyklu suwadła 0..1 (1 = spoczynek), jego długość, czy łuska już wyleciała.
var _bolt_t: float = 1.0
var _cycle: float = 0.1
var _ejected: bool = true
var _release_t: float = 1.0
var _release_from: float = 1.0
var _charging_offset: float = 0.0
var _cover: float = 0.0
var _cover_open: bool = false


## Model budowany od razu (przed wejściem do drzewa), żeby wołający mógł wziąć znaczniki lufy i wyrzutu.
## Podklasy (`BattleViewmodel`) podmieniają model, chwyty i choreografię przez metody `_model_*` (wołane stąd).
func _init() -> void:
	_setup(_model_path(), _model_eyepiece_radius())
	_bolt = _part("bolt")
	_charging = _part("charging_handle")
	_dust_cover = _part("dust_cover")
	_bolt_rest = _bolt.position
	_charging_rest = _charging.position
	var casing: Array = _model_casing()
	_casing_radius = casing[0]
	_casing_length = casing[1]
	_casing_dir = casing[2]
	_casing_speed = casing[3]
	var frames: Dictionary = _model_frames()
	_add_anchor(&"grip_r", _root, frames[&"grip_r"] as Array)
	_add_anchor(&"handguard_l", _root, frames[&"handguard_l"] as Array)
	_mag_hand = _frame(frames[&"mag_l"] as Array)
	_charging_hand = _frame(frames[&"charging_l"] as Array)
	_pouch_hand = _frame(frames[&"pouch_l"] as Array)
	_tracks[false] = ReloadTrack.new(_model_tracks()[&"tactical"] as Dictionary)
	_tracks[true] = ReloadTrack.new(_model_tracks()[&"empty"] as Dictionary)
	_on_model_ready()


## Model z Blendera i promień szkła okularu (0 = bez lunety).
func _model_path() -> String:
	return SCENE_PATH


func _model_eyepiece_radius() -> float:
	return EYEPIECE_RADIUS


## Skok suwadła i rączki napinającej (m).
func _bolt_travel() -> float:
	return BOLT_TRAVEL


## Łuska: [promień, długość, kierunek wyrzutu (układ broni), prędkość min/max].
func _model_casing() -> Array:
	return [CASING_RADIUS, CASING_LENGTH, Vector3(1.0, 0.7, -0.15), Vector2(1.6, 2.2)]


## Chwyty dłoni: grip_r, handguard_l, mag_l, charging_l, pouch_l ([środek dłoni, palce, grzbiet]).
func _model_frames() -> Dictionary:
	return {&"grip_r": GRIP_R, &"handguard_l": HANDGUARD_L, &"mag_l": MAG_HAND_L, &"charging_l": CHARGING_L,
		&"pouch_l": POUCH_L}


## Po zbudowaniu modelu (podklasy biorą swoje węzły; w `_init` podklasy model jeszcze nie istnieje).
func _on_model_ready() -> void:
	pass


## Choreografia przeładowań: {&"tactical": ścieżki, &"empty": ścieżki} (`ReloadTrack`).
func _model_tracks() -> Dictionary:
	return TRACKS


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


func is_busy() -> bool:
	return bolt_locked


func wants_empty_reload(rounds: int) -> bool:
	return rounds <= 0 or bolt_locked


func get_reload_track(empty: bool) -> ReloadTrack:
	return _tracks[empty]


## Położenie suwadła: 0 = z przodu (zamknięte), 1 = w pełni cofnięte.
func get_bolt_offset() -> float:
	return (_bolt.position.z - _bolt_rest.z) / _bolt_travel()


## Położenie rączki napinającej: 0 = spoczynek, 1 = pełny skok do tyłu.
func get_charging_offset() -> float:
	return (_charging.position.z - _charging_rest.z) / _bolt_travel()


## Otwarcie pokrywy okna wyrzutowego 0..1.
func get_dust_cover_open() -> float:
	return _cover


func get_charging_handle() -> Node3D:
	return _charging


func on_fired(cycle_time: float, empty: bool) -> void:
	super.on_fired(cycle_time, empty)
	_cycle = clampf(cycle_time, BOLT_CYCLE_MIN, BOLT_CYCLE_MAX)
	_bolt_t = 0.0
	_ejected = false
	_release_t = 1.0
	bolt_locked = empty
	_cover_open = true


func _animate_action(delta: float, ammo_ratio: float, reload: float) -> void:
	# Zaczep zwalnia dłoń w przeładowaniu (zdarzenie &"bolt_release") albo naboje dodane bez niego.
	if bolt_locked and reload < 0.0 and ammo_ratio > 0.0:
		_release_bolt()
	var track: ReloadTrack = _tracks[_reload_empty]
	var bolt_override: float = track.value(&"bolt", reload) if reload >= 0.0 else -1.0
	var charging: float = track.value(&"charging", reload) if reload >= 0.0 else -1.0
	if charging >= 0.0:
		_charging_offset = charging
	else:
		_charging_offset = move_toward(_charging_offset, 0.0, delta / CHARGING_RETURN_TIME)
	_charging.position = _charging_rest + Vector3(0.0, 0.0, _bolt_travel() * _charging_offset)
	if bolt_override >= 0.0:
		_bolt.position = _bolt_rest + Vector3(0.0, 0.0, _bolt_travel() * bolt_override)
	else:
		_update_bolt(delta)
	_cover = move_toward(_cover, 1.0 if _cover_open else 0.0, delta / DUST_COVER_TIME)
	_dust_cover.rotation.z = -deg_to_rad(DUST_COVER_OPEN_DEG) * _ease_out(_cover)


func _update_bolt(delta: float) -> void:
	var offset: float = 0.0
	if _bolt_t < 1.0:
		_bolt_t = minf(1.0, _bolt_t + delta / _cycle)
		if _bolt_t < BOLT_BACK_PART:
			offset = _ease_out(_bolt_t / BOLT_BACK_PART)
		else:
			if not _ejected:
				_ejected = true
				_eject_casing()
			offset = 1.0 if bolt_locked else 1.0 - _ease_in((_bolt_t - BOLT_BACK_PART) / (1.0 - BOLT_BACK_PART))
	elif bolt_locked:
		offset = 1.0
	if _release_t < 1.0:
		_release_t = minf(1.0, _release_t + delta / BOLT_RELEASE_TIME)
		offset = _release_from * (1.0 - _ease_in(_release_t))
	_bolt.position = _bolt_rest + Vector3(0.0, 0.0, _bolt_travel() * offset)


func _on_extra_event(event: StringName) -> void:
	match event:
		&"bolt_pull":
			Fx.play_sound(Fx.BOLT_PULL, -5.0, 0.05)
		&"bolt_release":
			if bolt_locked or get_bolt_offset() > 0.01:
				_release_bolt()


func _release_bolt() -> void:
	_release_from = clampf(get_bolt_offset(), 0.0, BOLT_OVERPULL)
	if _release_from < 0.01:
		_release_from = 1.0
	bolt_locked = false
	_bolt_t = 1.0
	_ejected = true
	_release_t = 0.0
	Fx.play_sound(Fx.BOLT_RELEASE, -5.0, 0.05)


func _extra_source(source: StringName, offset: Vector3, to_space: Transform3D) -> Transform3D:
	if source == &"charging":
		return to_space * _root.global_transform * Transform3D(_charging_hand.basis, _charging_hand.origin + offset)
	return super._extra_source(source, offset, to_space)
