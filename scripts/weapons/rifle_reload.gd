class_name RifleReload
extends RefCounted
## Choreografia przeładowania AR-7 (storyboard E5d) jako ścieżki kluczy w czasie 0..1 przeładowania,
## więc moduły skracające `reload_time` przyspieszają całość. Dwa rodzaje:
## - TACTICAL (w magazynku zostały naboje): lewa ręka wyciąga magazynek, odrzuca go, bierze nowy
##   z ładownicy i wsuwa.
## - EMPTY (zamek na zaczepie): stary magazynek wypada sam, ręka wsuwa nowy, chwyta rączkę zamka,
##   dociąga ją i puszcza (zamek idzie do przodu).
## Klucze ręki: [czas, źródło, poza palców, przesunięcie, obrót°]. Źródła (`RifleViewmodel`):
## &"handguard" (łoże), &"pouch" (ładownica poza ekranem), &"mag" (chwyt magazynka, który stoi w gnieździe
## przesuniętym o przesunięcie/obrót), &"knob" (rączka zamka w położeniu spoczynkowym + przesunięcie).
## Ręka dociera do źródła klucza w jego czasie; pomiędzy kluczami płynnie przechodzi z poprzedniego.

enum Kind { TACTICAL, EMPTY }

const BOLT_BACK: float = 0.085
## Dociągnięcie zamka za zaczep (ułamek skoku) przed puszczeniem.
const BOLT_OVERPULL: float = 1.08
## Przechył broni do wymiany magazynka (lewy bok i spód do gracza) i do rączki zamka.
const TILT_POS := Vector3(-0.08, 0.13, -0.03)
const TILT_ROT := Vector3(6.0, 12.0, -32.0)
const TILT_KNOB_POS := Vector3(-0.07, 0.12, -0.02)
const TILT_KNOB_ROT := Vector3(4.0, 10.0, -42.0)
## Magazynek pod gniazdem, przechylony do wsunięcia (najpierw przód).
const MAG_BELOW := Vector3(0.0, -0.13, -0.015)
const MAG_BELOW_ROT := Vector3(12.0, 0.0, 0.0)

const TRACKS: Dictionary = {
	Kind.TACTICAL: {
		&"hand": [
			[0.0, &"handguard", &"handguard"],
			[0.07, &"handguard", &"handguard"],
			[0.22, &"mag", &"magazine"],
			[0.28, &"mag", &"magazine", Vector3(0.0, -0.02, 0.0)],
			[0.40, &"mag", &"magazine", Vector3(0.0, -0.16, 0.02), Vector3(-10.0, 0.0, 0.0)],
			[0.47, &"mag", &"open", Vector3(-0.08, -0.3, 0.06), Vector3(-20.0, 0.0, 25.0)],
			[0.60, &"pouch", &"magazine"],
			[0.74, &"mag", &"magazine", MAG_BELOW, MAG_BELOW_ROT],
			[0.82, &"mag", &"magazine", Vector3(0.0, -0.012, 0.0)],
			[0.86, &"mag", &"magazine"],
			[0.89, &"mag", &"open"],
			[1.0, &"handguard", &"handguard"],
		],
		## Stan magazynka od danego czasu: &"gun" (w gnieździe), &"hand" (w dłoni), &"hidden".
		&"mag": [[0.0, &"gun"], [0.22, &"hand"], [0.46, &"hidden"], [0.60, &"hand"], [0.86, &"gun"]],
		&"gun": [
			[0.0, Vector3.ZERO, Vector3.ZERO],
			[0.13, TILT_POS, TILT_ROT],
			[0.84, TILT_POS, TILT_ROT],
			[0.88, TILT_POS + Vector3(0.0, 0.012, 0.0), TILT_ROT + Vector3(3.0, 0.0, 0.0)],
			[1.0, Vector3.ZERO, Vector3.ZERO],
		],
		&"bolt": [],
		&"events": [[0.27, &"mag_out"], [0.46, &"drop"], [0.60, &"mag_new"], [0.855, &"mag_in"]],
	},
	Kind.EMPTY: {
		&"hand": [
			[0.0, &"handguard", &"handguard"],
			[0.05, &"handguard", &"open"],
			[0.27, &"pouch", &"magazine"],
			[0.42, &"mag", &"magazine", MAG_BELOW, MAG_BELOW_ROT],
			[0.48, &"mag", &"magazine", Vector3(0.0, -0.012, 0.0)],
			[0.52, &"mag", &"magazine"],
			[0.55, &"mag", &"open"],
			[0.66, &"knob", &"pinch", Vector3(0.0, 0.0, BOLT_BACK)],
			[0.72, &"knob", &"pinch", Vector3(0.0, 0.0, BOLT_BACK * BOLT_OVERPULL)],
			[0.77, &"knob", &"open", Vector3(-0.02, 0.01, BOLT_BACK + 0.03)],
			[0.95, &"handguard", &"handguard"],
			[1.0, &"handguard", &"handguard"],
		],
		&"mag": [[0.0, &"gun"], [0.05, &"hidden"], [0.27, &"hand"], [0.52, &"gun"]],
		&"gun": [
			[0.0, Vector3.ZERO, Vector3.ZERO],
			[0.10, TILT_POS, TILT_ROT],
			[0.50, TILT_POS, TILT_ROT],
			[0.53, TILT_POS + Vector3(0.0, 0.012, 0.0), TILT_ROT + Vector3(3.0, 0.0, 0.0)],
			[0.60, TILT_KNOB_POS, TILT_KNOB_ROT],
			[0.78, TILT_KNOB_POS, TILT_KNOB_ROT],
			[1.0, Vector3.ZERO, Vector3.ZERO],
		],
		## Położenie zamka (0..1+) narzucone w czasie przeładowania (dociągnięcie przed puszczeniem).
		&"bolt": [[0.66, 1.0], [0.72, BOLT_OVERPULL]],
		&"events": [[0.05, &"drop"], [0.27, &"mag_new"], [0.515, &"mag_in"], [0.68, &"bolt_pull"],
			[0.73, &"bolt_release"]],
	},
}


static func hand_keys(kind: Kind) -> Array:
	return TRACKS[kind][&"hand"]


## Indeks klucza, do którego ręka właśnie zmierza (pierwszy o czasie >= t), i waga przejścia 0..1.
static func hand_segment(kind: Kind, t: float) -> Vector2:
	var keys: Array = hand_keys(kind)
	for i: int in range(1, keys.size()):
		var t1: float = keys[i][0]
		if t <= t1:
			var t0: float = keys[i - 1][0]
			var w: float = 1.0 if t1 <= t0 else clampf((t - t0) / (t1 - t0), 0.0, 1.0)
			return Vector2(i, smoothstep(0.0, 1.0, w))
	return Vector2(keys.size() - 1, 1.0)


static func mag_state(kind: Kind, t: float) -> StringName:
	var state: StringName = &"gun"
	for key: Array in TRACKS[kind][&"mag"]:
		if t >= float(key[0]):
			state = key[1]
	return state


## Przesunięcie i obrót broni (stopnie) w chwili t.
static func gun_offset(kind: Kind, t: float) -> Array:
	var keys: Array = TRACKS[kind][&"gun"]
	for i: int in range(1, keys.size()):
		if t <= float(keys[i][0]):
			var a: Array = keys[i - 1]
			var b: Array = keys[i]
			var w: float = smoothstep(float(a[0]), float(b[0]), t)
			return [(a[1] as Vector3).lerp(b[1] as Vector3, w), (a[2] as Vector3).lerp(b[2] as Vector3, w)]
	var last: Array = keys[keys.size() - 1]
	return [last[1], last[2]]


## Narzucone położenie zamka albo -1 (bez wpływu).
static func bolt_override(kind: Kind, t: float) -> float:
	var keys: Array = TRACKS[kind][&"bolt"]
	if keys.is_empty() or t < float(keys[0][0]) or t > float(keys[keys.size() - 1][0]) + 0.01:
		return -1.0
	for i: int in range(1, keys.size()):
		if t <= float(keys[i][0]):
			var w: float = smoothstep(float(keys[i - 1][0]), float(keys[i][0]), t)
			return lerpf(float(keys[i - 1][1]), float(keys[i][1]), w)
	return float(keys[keys.size() - 1][1])


## Zdarzenia z przedziału (from, to].
static func events_between(kind: Kind, from: float, to: float) -> Array[StringName]:
	var out: Array[StringName] = []
	for key: Array in TRACKS[kind][&"events"]:
		var t: float = key[0]
		if t > from and t <= to:
			out.append(key[1])
	return out


## Czas pierwszego zdarzenia `event_name` albo -1.
static func event_time(kind: Kind, event_name: StringName) -> float:
	for key: Array in TRACKS[kind][&"events"]:
		if key[1] == event_name:
			return key[0]
	return -1.0
