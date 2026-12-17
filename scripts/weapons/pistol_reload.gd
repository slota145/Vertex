class_name PistolReload
extends RefCounted
## Choreografia przeładowania P-4 (koncept E13b: magazynek w rękojeści, zamek na zaczepie) jako ścieżki
## kluczy w czasie 0..1 przeładowania (moduły skracające czas przyspieszają całość), jak `RifleReload`.
## Dwa rodzaje:
## - TACTICAL (w magazynku zostały naboje): kciuk wciska zatrzask, magazynek zsuwa się z rękojeści i spada,
##   lewa dłoń bierze nowy z ładownicy, wsuwa go i dobija od spodu.
## - EMPTY (zamek na zaczepie po ostatnim naboju): to samo, potem lewa dłoń chwyta zamek-suwadło od góry
##   (chwyt nakładkowy), dociąga go do tyłu za zaczep i puszcza: zamek idzie do przodu, zaczep opada.
## Klucze ręki: [czas, źródło, poza palców, przesunięcie, obrót°]. Źródła (`PistolViewmodel`):
## &"support" (lewa dłoń obejmuje prawą na rękojeści), &"pouch" (ładownica poza ekranem), &"mag" (chwyt
## magazynka stojącego w gnieździe przesuniętym o przesunięcie/obrót w układzie magazynka: -Y = w dół
## wzdłuż rękojeści), &"slide" (chwyt nakładkowy na tylnych szczelinach zamka, który stoi w położeniu
## spoczynkowym + przesunięcie; zamek jedzie wtedy pod dłonią, patrz &"slide" w torach).
## Ręka dociera do źródła klucza w jego czasie; pomiędzy kluczami płynnie przechodzi z poprzedniego.
## Dźwięki zdarzeń (istniejące sfx): &"mag_release" = MAG_OUT, &"drop" = MAG_DROP (uderzenie o ziemię),
## &"mag_in" = MAG_IN, &"slide_pull" = BOLT_PULL, &"slide_release" = BOLT_RELEASE.

enum Kind { TACTICAL, EMPTY }

## Skok zamka-suwadła (m), jak `PistolViewmodel.SLIDE_TRAVEL`.
const SLIDE_BACK: float = 0.032
## Dociągnięcie zamka za zaczep (ułamek skoku) przed puszczeniem.
const SLIDE_OVERPULL: float = 1.12
## Przechył broni do wymiany magazynka (broń uniesiona i przewrócona w prawo, lufą w lewo-górę: spód
## rękojeści w kadrze, w stronę lewej dłoni) i do przeładowania zamka (lewy bok i góra do lewej dłoni):
## przesunięcie modelu, obrót°.
const TILT_POS := Vector3(-0.04, 0.1, 0.04)
const TILT_ROT := Vector3(20.0, 25.0, -55.0)
const TILT_SLIDE_POS := Vector3(-0.03, 0.01, 0.0)
const TILT_SLIDE_ROT := Vector3(5.0, 20.0, 30.0)
## Magazynek pod gniazdem, przechylony do wsunięcia (najpierw tył), i zsunięty po zwolnieniu zatrzasku.
const MAG_BELOW := Vector3(0.0, -0.09, 0.0)
const MAG_BELOW_ROT := Vector3(-8.0, 0.0, 6.0)
const MAG_SLIDE_OUT: float = -0.05

const TRACKS: Dictionary = {
	Kind.TACTICAL: {
		&"hand": [
			[0.0, &"support", &"pistol_support"],
			[0.1, &"support", &"pistol_support"],
			[0.36, &"pouch", &"magazine"],
			[0.44, &"pouch", &"magazine"],
			[0.64, &"mag", &"magazine", MAG_BELOW, MAG_BELOW_ROT],
			[0.72, &"mag", &"magazine", Vector3(0.0, -0.022, 0.0)],
			[0.76, &"mag", &"magazine"],
			[0.8, &"mag", &"mag_slap", Vector3(0.0, -0.004, 0.0)],
			[0.86, &"mag", &"open", Vector3(-0.02, -0.05, 0.0)],
			[1.0, &"support", &"pistol_support"],
		],
		## Stan magazynka od danego czasu: &"gun" (w gnieździe), &"hand" (w dłoni), &"hidden".
		&"mag": [[0.0, &"gun"], [0.26, &"hidden"], [0.44, &"hand"], [0.76, &"gun"]],
		## Zsuwanie magazynka z gniazda po zwolnieniu zatrzasku (przesunięcie wzdłuż rękojeści).
		&"mag_slide": [[0.12, 0.0], [0.26, MAG_SLIDE_OUT]],
		## Wciśnięcie zatrzasku magazynka (0..1).
		&"release": [[0.08, 0.0], [0.11, 1.0], [0.2, 1.0], [0.24, 0.0]],
		&"gun": [
			[0.0, Vector3.ZERO, Vector3.ZERO],
			[0.12, TILT_POS, TILT_ROT],
			[0.75, TILT_POS, TILT_ROT],
			[0.79, TILT_POS + Vector3(0.0, 0.01, 0.0), TILT_ROT + Vector3(4.0, 0.0, 0.0)],
			[1.0, Vector3.ZERO, Vector3.ZERO],
		],
		&"slide": [],
		&"events": [[0.1, &"mag_release"], [0.26, &"drop"], [0.44, &"mag_new"], [0.755, &"mag_in"]],
	},
	Kind.EMPTY: {
		&"hand": [
			[0.0, &"support", &"pistol_support"],
			[0.07, &"support", &"pistol_support"],
			[0.28, &"pouch", &"magazine"],
			[0.34, &"pouch", &"magazine"],
			[0.5, &"mag", &"magazine", MAG_BELOW, MAG_BELOW_ROT],
			[0.56, &"mag", &"magazine", Vector3(0.0, -0.022, 0.0)],
			[0.59, &"mag", &"magazine"],
			[0.62, &"mag", &"mag_slap", Vector3(0.0, -0.004, 0.0)],
			[0.7, &"slide", &"overhand", Vector3(0.0, 0.015, SLIDE_BACK)],
			[0.74, &"slide", &"overhand", Vector3(0.0, 0.0, SLIDE_BACK)],
			[0.8, &"slide", &"overhand", Vector3(0.0, 0.0, SLIDE_BACK * SLIDE_OVERPULL)],
			[0.84, &"slide", &"open", Vector3(-0.03, 0.03, SLIDE_BACK + 0.05)],
			[1.0, &"support", &"pistol_support"],
		],
		&"mag": [[0.0, &"gun"], [0.2, &"hidden"], [0.34, &"hand"], [0.59, &"gun"]],
		&"mag_slide": [[0.07, 0.0], [0.2, MAG_SLIDE_OUT]],
		&"release": [[0.04, 0.0], [0.07, 1.0], [0.15, 1.0], [0.19, 0.0]],
		&"gun": [
			[0.0, Vector3.ZERO, Vector3.ZERO],
			[0.1, TILT_POS, TILT_ROT],
			[0.58, TILT_POS, TILT_ROT],
			[0.61, TILT_POS + Vector3(0.0, 0.01, 0.0), TILT_ROT + Vector3(4.0, 0.0, 0.0)],
			[0.7, TILT_SLIDE_POS, TILT_SLIDE_ROT],
			[0.82, TILT_SLIDE_POS, TILT_SLIDE_ROT],
			[1.0, Vector3.ZERO, Vector3.ZERO],
		],
		## Położenie zamka (0..1+) narzucone w czasie przeładowania: dłoń chwyta cofnięty zamek i dociąga go.
		&"slide": [[0.74, 1.0], [0.8, SLIDE_OVERPULL]],
		&"events": [[0.05, &"mag_release"], [0.2, &"drop"], [0.34, &"mag_new"], [0.585, &"mag_in"],
			[0.76, &"slide_pull"], [0.805, &"slide_release"]],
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


## Zsunięcie magazynka z gniazda (m wzdłuż rękojeści, ujemne = w dół) w chwili t; spada z przyspieszeniem.
static func mag_slide(kind: Kind, t: float) -> float:
	var keys: Array = TRACKS[kind][&"mag_slide"]
	var t0: float = keys[0][0]
	var t1: float = keys[1][0]
	if t <= t0 or mag_state(kind, t) != &"gun":
		return 0.0
	var w: float = clampf((t - t0) / (t1 - t0), 0.0, 1.0)
	return float(keys[1][1]) * w * w


## Wciśnięcie zatrzasku magazynka 0..1.
static func release_press(kind: Kind, t: float) -> float:
	return _scalar(TRACKS[kind][&"release"], t, 0.0)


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


## Narzucone położenie zamka-suwadła albo -1 (bez wpływu).
static func slide_override(kind: Kind, t: float) -> float:
	var keys: Array = TRACKS[kind][&"slide"]
	if keys.is_empty() or t < float(keys[0][0]) or t > float(keys[keys.size() - 1][0]) + 0.01:
		return -1.0
	return _scalar(keys, t, -1.0)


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


## Wartość toru [[czas, wartość], ...] w chwili t (płynnie między kluczami, poza nimi skrajne).
static func _scalar(keys: Array, t: float, fallback: float) -> float:
	if keys.is_empty():
		return fallback
	if t <= float(keys[0][0]):
		return float(keys[0][1])
	for i: int in range(1, keys.size()):
		if t <= float(keys[i][0]):
			var w: float = smoothstep(float(keys[i - 1][0]), float(keys[i][0]), t)
			return lerpf(float(keys[i - 1][1]), float(keys[i][1]), w)
	return float(keys[keys.size() - 1][1])
