class_name ReloadTrack
extends RefCounted
## Choreografia przeładowania jako ścieżki kluczy w czasie 0..1 (jak `RifleReload`, ale dane podaje wołający,
## więc ten sam kod obsługuje DM-5 i SR-9: `DmrViewmodel`, `SniperViewmodel`). Ścieżki w słowniku:
## - &"hand": klucze lewej dłoni [czas, źródło, poza palców, przesunięcie, obrót°] (źródła zna model broni);
## - &"mag": stan magazynka od danego czasu [[czas, &"gun"/&"hand"/&"hidden"], ...];
## - &"gun": przechył broni [[czas, przesunięcie, obrót°], ...];
## - &"events": zdarzenia [[czas, nazwa], ...];
## - dowolne ścieżki liczbowe [[czas, wartość], ...] czytane przez `value()` (np. narzucone położenie zamka,
##   rączki napinającej, waga prawej dłoni, postęp cyklu zamka).

var _tracks: Dictionary


func _init(tracks: Dictionary) -> void:
	_tracks = tracks


func hand_keys() -> Array:
	return _tracks[&"hand"]


## Indeks klucza, do którego ręka właśnie zmierza (pierwszy o czasie >= t), i waga przejścia 0..1.
func hand_segment(t: float) -> Vector2:
	var keys: Array = hand_keys()
	for i: int in range(1, keys.size()):
		var t1: float = keys[i][0]
		if t <= t1:
			var t0: float = keys[i - 1][0]
			var w: float = 1.0 if t1 <= t0 else clampf((t - t0) / (t1 - t0), 0.0, 1.0)
			return Vector2(i, smoothstep(0.0, 1.0, w))
	return Vector2(keys.size() - 1, 1.0)


func mag_state(t: float) -> StringName:
	var state: StringName = &"gun"
	for key: Array in _tracks.get(&"mag", []):
		if t >= float(key[0]):
			state = key[1]
	return state


## Przesunięcie i obrót broni (stopnie) w chwili t.
func gun_offset(t: float) -> Array:
	var keys: Array = _tracks.get(&"gun", [])
	if keys.is_empty():
		return [Vector3.ZERO, Vector3.ZERO]
	for i: int in range(1, keys.size()):
		if t <= float(keys[i][0]):
			var a: Array = keys[i - 1]
			var b: Array = keys[i]
			var w: float = smoothstep(float(a[0]), float(b[0]), t)
			return [(a[1] as Vector3).lerp(b[1] as Vector3, w), (a[2] as Vector3).lerp(b[2] as Vector3, w)]
	var last: Array = keys[keys.size() - 1]
	return [last[1], last[2]]


## Ścieżka liczbowa w chwili t (płynnie między kluczami) albo `outside` przed pierwszym i po ostatnim kluczu.
func value(track: StringName, t: float, outside: float = -1.0) -> float:
	var keys: Array = _tracks.get(track, [])
	if keys.is_empty() or t < float(keys[0][0]) or t > float(keys[keys.size() - 1][0]) + 0.01:
		return outside
	for i: int in range(1, keys.size()):
		if t <= float(keys[i][0]):
			var w: float = smoothstep(float(keys[i - 1][0]), float(keys[i][0]), t)
			return lerpf(float(keys[i - 1][1]), float(keys[i][1]), w)
	return float(keys[keys.size() - 1][1])


## Liniowo (bez wygładzania) między pierwszym a ostatnim kluczem ścieżki: 0..1, poza zakresem `outside`.
func progress(track: StringName, t: float, outside: float = -1.0) -> float:
	var keys: Array = _tracks.get(track, [])
	if keys.size() < 2 or t < float(keys[0][0]) or t > float(keys[keys.size() - 1][0]):
		return outside
	return inverse_lerp(float(keys[0][0]), float(keys[keys.size() - 1][0]), t)


## Zdarzenia z przedziału (from, to].
func events_between(from: float, to: float) -> Array[StringName]:
	var out: Array[StringName] = []
	for key: Array in _tracks.get(&"events", []):
		var t: float = key[0]
		if t > from and t <= to:
			out.append(key[1])
	return out


## Czas pierwszego zdarzenia `event_name` albo -1.
func event_time(event_name: StringName) -> float:
	for key: Array in _tracks.get(&"events", []):
		if key[1] == event_name:
			return key[0]
	return -1.0
