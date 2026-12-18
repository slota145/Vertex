class_name BattleViewmodel
extends DmrViewmodel
## Model karabinu bojowego BR-4 w dłoni (z Blendera: `tools/blender/build_br4.py`, koncepty E16/E16b). Mechanika
## jak w DM-5 (rodzina AR, `DmrViewmodel`): ogień pojedynczy, suwadło cofa się przy każdym strzale i wyrzuca łuskę,
## po ostatnim naboju zostaje z tyłu (zaczep zamka), pokrywa okna wyrzutowego odskakuje przy pierwszym strzale,
## rdzeń błyska. Zamiast lunety zamknięty kolimator: przy celowaniu model zostaje widoczny, oko (`sight_eye`) stoi
## na osi okienka, a świecąca czerwona kropka (`red_dot`) wypada na środku ekranu; lekkie powiększenie
## (`get_ads_fov_mult`). Przeładowanie (`ReloadTrack`) krótsze niż w DM-5: taktyczne = wymiana magazynka;
## z pustego = nowy magazynek i dociągnięcie rączki napinającej „T”.

const BR_SCENE_PATH: String = "res://assets/models/weapons/battle_br4.glb"
## Skok suwadła i rączki napinającej (m), jak BOLT_TRAVEL w build_br4.py. Do tyłu = +Z.
const BR_BOLT_TRAVEL: float = 0.08
## Kadr: biodro i FOV broni (przy celowaniu mniejszy: okienko kolimatora jest większe).
const BR_HIP_POSITION := Vector3(0.15, -0.14, -0.37)
const BR_HIP_ROTATION_DEG := Vector3(3.0, 6.0, -4.0)
const BR_VIEWMODEL_FOV: float = 55.0
const BR_ADS_VIEWMODEL_FOV: float = 40.0
## Kolimator: lekkie powiększenie kamery przy celowaniu.
const BR_ADS_FOV_MULT: float = 0.8
## Odrzut w dłoni: między AR-7 a DM-5.
const BR_KICK: float = 0.058
const BR_KICK_RECOVERY: float = 14.0
## Łuska karabinowa (trochę większa niż prawdziwa, żeby była czytelna w ruchu).
const BR_CASING_RADIUS: float = 0.0058
const BR_CASING_LENGTH: float = 0.05
## Chwyty dłoni w układzie modelu: [środek dłoni, kierunek palców, grzbiet dłoni].
## Prawa: na prawym boku rękojeści.
const BR_GRIP_R := [Vector3(0.032, -0.106, 0.074), Vector3(0.0, -0.37, -0.93), Vector3(1.0, 0.1, 0.0)]
## Lewa: od spodu łoża (za szyną boczną), palce oplatają prawy bok, kciuk wzdłuż lewego boku.
const BR_HANDGUARD_L := [Vector3(-0.012, -0.058, -0.27), Vector3(0.75, 0.25, -0.6), Vector3(-0.25, -1.0, 0.05)]
## Lewa na magazynku (układ magazynka: początek = środek górnej krawędzi gniazda, dół = -Y, przód = -Z).
const BR_MAG_HAND_L := [Vector3(-0.03, -0.095, -0.01), Vector3(0.15, -0.3, -1.0), Vector3(-1.0, 0.05, 0.0)]
## Lewa na rączce napinającej (układ modelu, rączka w spoczynku): od góry z tyłu, dwa palce za lewym skrzydełkiem.
const BR_CHARGING_L := [Vector3(-0.03, 0.049, 0.103), Vector3(0.45, -0.55, -0.7), Vector3(-0.35, 0.75, -0.55)]
## Ładownica na lewym boku kamizelki (przestrzeń widoku, poza kadrem).
const BR_POUCH_L := [Vector3(-0.12, -0.5, -0.16), Vector3(0.1, -1.0, -0.25), Vector3(-1.0, 0.0, 0.1)]
## Przechył broni do wymiany magazynka i do rączki napinającej.
const BR_TILT_POS := Vector3(-0.07, 0.11, -0.1)
const BR_TILT_ROT := Vector3(6.0, 28.0, -30.0)
const BR_TILT_CH_POS := Vector3(-0.06, 0.0, -0.1)
const BR_TILT_CH_ROT := Vector3(6.0, 28.0, 8.0)
## Magazynek pod gniazdem, przechylony do wsunięcia (najpierw przód).
const BR_MAG_BELOW := Vector3(0.0, -0.15, -0.015)
const BR_MAG_BELOW_ROT := Vector3(12.0, 0.0, 0.0)
## Klucze przeładowań (patrz `ReloadTrack`). Źródło &"charging" = rączka napinająca w spoczynku + przesunięcie.
const BR_TRACKS: Dictionary = {
	&"tactical": {
		&"hand": [
			[0.0, &"handguard", &"handguard"],
			[0.07, &"handguard", &"handguard"],
			[0.21, &"mag", &"magazine"],
			[0.27, &"mag", &"magazine", Vector3(0.0, -0.02, 0.0)],
			[0.39, &"mag", &"magazine", Vector3(0.0, -0.16, 0.02), Vector3(-10.0, 0.0, 0.0)],
			[0.46, &"mag", &"open", Vector3(-0.08, -0.3, 0.06), Vector3(-20.0, 0.0, 25.0)],
			[0.59, &"pouch", &"magazine"],
			[0.73, &"mag", &"magazine", BR_MAG_BELOW, BR_MAG_BELOW_ROT],
			[0.81, &"mag", &"magazine", Vector3(0.0, -0.012, 0.0)],
			[0.85, &"mag", &"magazine"],
			[0.88, &"mag", &"open"],
			[1.0, &"handguard", &"handguard"],
		],
		&"mag": [[0.0, &"gun"], [0.21, &"hand"], [0.45, &"hidden"], [0.59, &"hand"], [0.85, &"gun"]],
		&"gun": [
			[0.0, Vector3.ZERO, Vector3.ZERO],
			[0.13, BR_TILT_POS, BR_TILT_ROT],
			[0.83, BR_TILT_POS, BR_TILT_ROT],
			[0.87, BR_TILT_POS + Vector3(0.0, 0.012, 0.0), BR_TILT_ROT + Vector3(3.0, 0.0, 0.0)],
			[1.0, Vector3.ZERO, Vector3.ZERO],
		],
		&"events": [[0.26, &"mag_out"], [0.45, &"drop"], [0.59, &"mag_new"], [0.845, &"mag_in"]],
	},
	&"empty": {
		&"hand": [
			[0.0, &"handguard", &"handguard"],
			[0.05, &"handguard", &"handguard"],
			[0.16, &"mag", &"magazine"],
			[0.20, &"mag", &"magazine", Vector3(0.0, -0.02, 0.0)],
			[0.28, &"mag", &"open", Vector3(-0.06, -0.22, 0.04), Vector3(-15.0, 0.0, 20.0)],
			[0.38, &"pouch", &"magazine"],
			[0.48, &"mag", &"magazine", BR_MAG_BELOW, BR_MAG_BELOW_ROT],
			[0.53, &"mag", &"magazine", Vector3(0.0, -0.012, 0.0)],
			[0.56, &"mag", &"magazine"],
			[0.58, &"mag", &"open"],
			[0.67, &"charging", &"charging_hook"],
			[0.74, &"charging", &"charging_hook", Vector3(0.0, 0.0, BR_BOLT_TRAVEL * BOLT_OVERPULL)],
			[0.79, &"charging", &"open", Vector3(-0.02, 0.03, BR_BOLT_TRAVEL + 0.03)],
			[0.95, &"handguard", &"handguard"],
			[1.0, &"handguard", &"handguard"],
		],
		&"mag": [[0.0, &"gun"], [0.16, &"hand"], [0.27, &"hidden"], [0.38, &"hand"], [0.56, &"gun"]],
		&"gun": [
			[0.0, Vector3.ZERO, Vector3.ZERO],
			[0.09, BR_TILT_POS, BR_TILT_ROT],
			[0.54, BR_TILT_POS, BR_TILT_ROT],
			[0.57, BR_TILT_POS + Vector3(0.0, 0.012, 0.0), BR_TILT_ROT + Vector3(3.0, 0.0, 0.0)],
			[0.65, BR_TILT_CH_POS, BR_TILT_CH_ROT],
			[0.8, BR_TILT_CH_POS, BR_TILT_CH_ROT],
			[1.0, Vector3.ZERO, Vector3.ZERO],
		],
		## Położenie rączki napinającej i suwadła (0..1+) narzucone przez dłoń.
		&"charging": [[0.67, 0.0], [0.74, BOLT_OVERPULL]],
		&"bolt": [[0.67, 1.0], [0.74, BOLT_OVERPULL]],
		&"events": [[0.19, &"mag_out"], [0.27, &"drop"], [0.38, &"mag_new"], [0.555, &"mag_in"], [0.69, &"bolt_pull"],
			[0.745, &"bolt_release"]],
	},
}

var _red_dot: Node3D
var _lens: Node3D


func _on_model_ready() -> void:
	_red_dot = _part("red_dot")
	_lens = _part("optic_lens")


func get_hip_position() -> Vector3:
	return BR_HIP_POSITION


func get_hip_rotation_deg() -> Vector3:
	return BR_HIP_ROTATION_DEG


func get_viewmodel_fov() -> float:
	return BR_VIEWMODEL_FOV


func get_ads_viewmodel_fov() -> float:
	return BR_ADS_VIEWMODEL_FOV


func get_ads_fov_mult() -> float:
	return BR_ADS_FOV_MULT


func get_kick() -> float:
	return BR_KICK


func get_kick_recovery() -> float:
	return BR_KICK_RECOVERY


## Świecąca kropka kolimatora (węzeł modelu).
func get_red_dot() -> Node3D:
	return _red_dot


## Szybka kolimatora (węzeł modelu).
func get_lens() -> Node3D:
	return _lens


func _model_path() -> String:
	return BR_SCENE_PATH


## Bez lunety: brak maski i widoku przez okular.
func _model_eyepiece_radius() -> float:
	return 0.0


func _bolt_travel() -> float:
	return BR_BOLT_TRAVEL


func _model_casing() -> Array:
	return [BR_CASING_RADIUS, BR_CASING_LENGTH, Vector3(1.0, 0.7, -0.15), Vector2(1.5, 2.1)]


func _model_frames() -> Dictionary:
	return {&"grip_r": BR_GRIP_R, &"handguard_l": BR_HANDGUARD_L, &"mag_l": BR_MAG_HAND_L,
		&"charging_l": BR_CHARGING_L, &"pouch_l": BR_POUCH_L}


func _model_tracks() -> Dictionary:
	return BR_TRACKS
