class_name ShotgunReload
extends RefCounted
## Choreografia ładowania SG-12 po jednym naboju (storyboard E12d) jako ścieżki kluczy w czasie 0..1
## jednego naboju (`HitscanWeapon.reload_progress` zaczyna się od zera przy każdym naboju, więc moduły
## skracające `reload_time` przyspieszają całość). Broń jest przechylona przez cały czas ładowania
## (`ShotgunViewmodel` wchodzi i wychodzi z przechyłu płynnie, bez wpływu na czas ładowania).
## Jeden nabój: lewa dłoń sięga do ładownicy na pasie, wyjmuje nabój, przykłada go do okna ładowania
## pod komorą i kciukiem wpycha do rury magazynka (klapka się uchyla). Koniec = dźwięk wsunięcia naboju
## (`HitscanWeapon._finish_reload`). Następny nabój zaczyna się z dłonią przy oknie ładowania.
## Klucze ręki: [czas, źródło, poza palców, przesunięcie]. Źródła (`ShotgunViewmodel`): &"start" (czółno przy
## pierwszym naboju, okno ładowania przy kolejnych), &"pouch" (ładownica poza ekranem), &"gate" (nabój w
## palcach przy wlocie okna ładowania, przesunięty o przesunięcie w układzie wlotu: -Z = do przodu).

## Nabój pod oknem ładowania, za wlotem (przed wsunięciem) i wsunięty.
const BELOW_GATE := Vector3(0.0, -0.06, 0.06)
const AT_GATE := Vector3(0.0, -0.022, 0.04)
const PUSHED := Vector3(0.0, 0.0, -0.012)

const HAND: Array = [
	[0.0, &"start", &"open"],
	[0.36, &"pouch", &"shell"],
	[0.66, &"gate", &"shell", BELOW_GATE],
	[0.78, &"gate", &"shell", AT_GATE],
	[0.96, &"gate", &"shell", PUSHED],
	[1.0, &"gate", &"shell", PUSHED],
]
## Nabój w dłoni od chwili wyjęcia z ładownicy do wsunięcia (od tego czasu: &"hidden" / &"hand").
const SHELL: Array = [[0.0, &"hidden"], [0.34, &"hand"], [0.95, &"hidden"]]
## Uchylenie klapki okna ładowania (0..1).
const GATE: Array = [[0.0, 0.0], [0.8, 0.0], [0.86, 1.0], [0.94, 1.0], [1.0, 0.0]]
## Szarpnięcie broni przy wpychaniu naboju (przesunięcie w górę, obrót°).
const PUSH_JOLT := [Vector3(0.0, 0.006, -0.004), Vector3(2.0, 0.0, 0.0)]
const PUSH_JOLT_TIME := Vector2(0.84, 1.0)


## Indeks klucza, do którego ręka właśnie zmierza (pierwszy o czasie >= t), i waga przejścia 0..1.
static func hand_segment(t: float) -> Vector2:
	for i: int in range(1, HAND.size()):
		var t1: float = HAND[i][0]
		if t <= t1:
			var t0: float = HAND[i - 1][0]
			var w: float = 1.0 if t1 <= t0 else clampf((t - t0) / (t1 - t0), 0.0, 1.0)
			return Vector2(i, smoothstep(0.0, 1.0, w))
	return Vector2(HAND.size() - 1, 1.0)


static func shell_state(t: float) -> StringName:
	var state: StringName = &"hidden"
	for key: Array in SHELL:
		if t >= float(key[0]):
			state = key[1]
	return state


static func gate_open(t: float) -> float:
	for i: int in range(1, GATE.size()):
		if t <= float(GATE[i][0]):
			var w: float = smoothstep(float(GATE[i - 1][0]), float(GATE[i][0]), t)
			return lerpf(float(GATE[i - 1][1]), float(GATE[i][1]), w)
	return float(GATE[GATE.size() - 1][1])


## Waga szarpnięcia przy wpychaniu naboju (0..1..0).
static func push_jolt(t: float) -> float:
	if t < PUSH_JOLT_TIME.x or t > PUSH_JOLT_TIME.y:
		return 0.0
	return sin((t - PUSH_JOLT_TIME.x) / (PUSH_JOLT_TIME.y - PUSH_JOLT_TIME.x) * PI)
