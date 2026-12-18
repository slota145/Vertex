class_name PistolViewmodel
extends WeaponViewmodel
## Model P-4 w dłoni (z Blendera: `tools/blender/build_p4.py`, koncepty E13/E13b) i jego mechanika:
## po strzale zamek-suwadło cofa się i wraca (cykl = odstęp strzałów), lufa najpierw jedzie z nim kawałek,
## potem jej komora opada (ryglowanie Browninga), kurek odchyla się pod zamkiem, łuska wylatuje z okna
## wyrzutowego (w przestrzeni widoku, jak w karabinie), spust się cofa. Po ostatnim naboju zamek zostaje
## z tyłu, a zatrzask zamka unosi się (zaczep). Przeładowanie (`PistolReload`): zatrzask magazynka, pusty
## magazynek zsuwa się i spada, lewa dłoń wsuwa nowy z ładownicy, przy pustym dociąga zamek chwytem
## nakładkowym i puszcza go. Chwyt: prawa dłoń na rękojeści, lewa obejmuje prawą (kciuki do przodu).
## Wołanie jak w `RifleViewmodel`: `on_fired()` przy strzale, co klatkę `animate()`, a po nim `drive_arms()`.

const SCENE_PATH: String = "res://assets/models/weapons/pistol_p4.glb"
## Skok zamka-suwadła (m), jak SLIDE_TRAVEL w build_p4.py. Do tyłu = +Z.
const SLIDE_TRAVEL: float = 0.032
## Część cyklu, w której zamek jedzie do tyłu; reszta to powrót pod sprężyną.
const SLIDE_BACK_PART: float = 0.4
## Cykl zamka nie krótszy niż to (s), żeby ruch był widoczny przy 60 FPS.
const SLIDE_MIN_CYCLE: float = 0.09
## Zwolnienie zamka z zaczepu (s).
const SLIDE_RELEASE_TIME: float = 0.05
## Lufa jedzie z zamkiem o tyle (m), potem między tym a `BARREL_UNLOCK_END` komora opada o `BARREL_TILT_DEG`.
const BARREL_SET_BACK: float = 0.003
const BARREL_UNLOCK_END: float = 0.009
const BARREL_TILT_DEG: float = 3.0
## Kurek odchyla się do tyłu, gdy zamek go mija (pełne odchylenie przy tym cofnięciu zamka).
const HAMMER_BACK_DEG: float = 62.0
const HAMMER_FULL_AT: float = 0.016
const TRIGGER_PULL_DEG: float = 16.0
## Zatrzask zamka: uniesienie przodu (stopnie) przy zamku na zaczepie, szybkość ruchu (1/s).
const SLIDE_STOP_UP_DEG: float = 9.0
const SLIDE_STOP_RATE: float = 20.0
## Wciśnięcie przycisku zatrzasku magazynka (m, do środka = +X).
const MAG_RELEASE_TRAVEL: float = 0.0016
## Zrzucony magazynek: prędkość startowa w układzie magazynka (w dół wzdłuż rękojeści), czas do zniknięcia.
const MAG_FALL := Vector3(0.0, -0.9, 0.05)
const MAG_DROP_LIFETIME: float = 8.0
## Łuski 9 mm: lecą w przestrzeni widoku, z okna wyrzutowego w prawo, w górę i lekko do tyłu.
## Kierunek w układzie broni, prędkość (m/s), rozrzut, grawitacja, czas życia, obrót (rad/s).
const CASING_DIR := Vector3(1.0, 1.15, 0.3)
const CASING_SPEED := Vector2(1.3, 1.8)
const CASING_JITTER: float = 0.22
const CASING_GRAVITY: float = 7.0
const CASING_LIFETIME: float = 0.55
const CASING_SPIN := Vector2(16.0, 28.0)
## Trochę większa niż prawdziwa, żeby była czytelna w ruchu.
const CASING_RADIUS: float = 0.0052
const CASING_LENGTH: float = 0.02
## Chwyty dłoni w układzie modelu: [środek dłoni, kierunek palców, grzbiet dłoni].
## Prawa: dłoń na prawym boku rękojeści, wysoko pod bobrzym ogonem, palce prostopadle do pochylonej
## rękojeści (owijają przód), kciuk u góry.
const GRIP_R := [Vector3(0.026, -0.066, 0.072), Vector3(0.0, -0.27, -0.96), Vector3(1.0, 0.15, 0.45)]
## Lewa: wypełnia lewy bok rękojeści przed prawą dłonią, palce w przód, w dół i na prawy bok (owijają
## palce prawej), kciuk do przodu pod zamkiem.
const SUPPORT_L := [Vector3(-0.032, -0.074, 0.036), Vector3(0.3, -0.55, -0.78), Vector3(-0.95, -0.2, 0.1)]
## Lewa dłoń na magazynku (układ magazynka: początek = środek górnej krawędzi, dół = -Y, przód = -Z):
## dłoń trzyma dolną część od tyłu i z lewej, palce owijają przód, stopka w dłoni.
const MAG_HAND_L := [Vector3(-0.012, -0.088, 0.03), Vector3(0.3, 0.2, -0.93), Vector3(-0.85, -0.2, 0.45)]
## Chwyt zamka (układ zamka: początek = tył zamka na osi lufy, przód = -Z): dłoń z lewego boku na tylnych
## szczelinach, palce przez górę na prawy bok; przedramię idzie z dołu po lewej, więc nie zasłania kadru.
const SLIDE_L := [Vector3(-0.022, 0.006, -0.018), Vector3(0.35, 1.0, 0.05), Vector3(-1.0, 0.3, 0.0)]
## Ładownica na lewym boku (przestrzeń widoku, poza kadrem).
const POUCH_L := [Vector3(-0.12, -0.5, -0.16), Vector3(0.1, -1.0, -0.25), Vector3(-1.0, 0.0, 0.1)]

## Zamek-suwadło trzymany z tyłu po ostatnim naboju.
var slide_locked: bool = false
## Przestrzeń, w której lecą łuski (rodzic modelu broni i ramion); bez niej łuski lecą w układzie modelu.
var casing_space: Node3D

var _slide: Node3D
var _barrel: Node3D
var _hammer: Node3D
var _trigger: Node3D
var _slide_stop: Node3D
var _mag_release: Node3D
var _magazine: Node3D
var _mag_round: Node3D
var _slide_rest: Vector3
var _barrel_rest: Vector3
var _release_rest: Vector3
var _mag_rest: Transform3D
var _mag_hand: Transform3D
var _slide_hand: Transform3D
var _pouch_hand: Transform3D
## Przeładowanie: rodzaj, postęp (-1 = brak), stan magazynka (&"gun"/&"hand"/&"hidden").
var _reload_kind: PistolReload.Kind = PistolReload.Kind.TACTICAL
var _reload_t: float = -1.0
var _mag_state: StringName = &"gun"
## Faza cyklu zamka 0..1 (1 = spoczynek), długość cyklu, zwolnienie z zaczepu.
var _slide_t: float = 1.0
var _cycle: float = 0.15
var _release_t: float = 1.0
var _release_from: float = 1.0
var _stop_w: float = 0.0
static var _casing_mesh: CylinderMesh


## Model budowany od razu (przed wejściem do drzewa), żeby broń mogła wziąć znaczniki lufy i wyrzutu.
func _init() -> void:
	_load_model(SCENE_PATH)
	_slide = _part("slide")
	_barrel = _part("barrel")
	_hammer = _part("hammer")
	_trigger = _part("trigger")
	_slide_stop = _part("slide_stop")
	_mag_release = _part("mag_release")
	_magazine = _part("magazine")
	_mag_round = _part("mag_round")
	_slide_rest = _slide.position
	_barrel_rest = _barrel.position
	_release_rest = _mag_release.position
	_mag_rest = _magazine.transform
	_add_anchor(&"grip_r", _root, GRIP_R)
	_add_anchor(&"support_l", _root, SUPPORT_L)
	_mag_hand = _frame(MAG_HAND_L)
	_slide_hand = _frame(SLIDE_L)
	_pouch_hand = _frame(POUCH_L)


## Położenie zamka-suwadła: 0 = z przodu (zamknięty), 1 = w pełni cofnięty.
func get_slide_offset() -> float:
	return (_slide.position.z - _slide_rest.z) / SLIDE_TRAVEL


## Opadnięcie komory lufy (stopnie).
func get_barrel_tilt_deg() -> float:
	return rad_to_deg(_barrel.rotation.x)


## Uniesienie zatrzasku zamka 0..1.
func get_slide_stop_up() -> float:
	return _slide_stop.rotation.x / deg_to_rad(SLIDE_STOP_UP_DEG)


## Stan magazynka w przeładowaniu: &"gun" (w gnieździe), &"hand" (w lewej dłoni), &"hidden".
func get_magazine_state() -> StringName:
	return _mag_state


func get_magazine() -> Node3D:
	return _magazine


func get_trigger() -> Node3D:
	return _trigger


## Ręce trzymające broń: nadgarstki z punktów chwytu, przeliczone do przestrzeni `space` (rodzic ramion).
## W przeładowaniu lewa dłoń idzie po kluczach `PistolReload`, a magazynek w dłoni jedzie razem z nią.
func drive_arms(arms: FppArms, space: Node3D, delta: float) -> void:
	var to_space: Transform3D = space.global_transform.affine_inverse()
	var left: Transform3D = to_space * (_anchors[&"support_l"] as Node3D).global_transform
	var pose: StringName = &"pistol_support"
	if _reload_t >= 0.0:
		var keys: Array = PistolReload.hand_keys(_reload_kind)
		var seg: Vector2 = PistolReload.hand_segment(_reload_kind, _reload_t)
		var i: int = int(seg.x)
		left = _hand_source(keys[i - 1] as Array, to_space).interpolate_with(_hand_source(keys[i] as Array, to_space), seg.y)
		pose = keys[i][2]
	arms.set_pose(&"r", &"pistol_grip")
	arms.set_pose(&"l", pose)
	arms.solve(to_space * (_anchors[&"grip_r"] as Node3D).global_transform, left, delta)
	if _mag_state == &"hand":
		_magazine.global_transform = arms.get_wrist_global(&"l") * _mag_hand.affine_inverse()


## Strzał: cykl zamka trwa `cycle_time` (odstęp między strzałami); `empty` = to był ostatni nabój.
func on_fired(cycle_time: float, empty: bool) -> void:
	_cycle = maxf(cycle_time, SLIDE_MIN_CYCLE)
	_slide_t = 0.0
	_release_t = 1.0
	slide_locked = empty


## Wyrzuca łuskę z okna wyrzutowego; leci w przestrzeni `space` (rodzic modelu broni i ramion), więc nie
## zostaje w tyle, gdy gracz biegnie, i ma ten sam FOV co broń. Bez `space` bierze `casing_space`.
func eject_casing(space: Node3D = null) -> void:
	if space == null:
		space = casing_space if casing_space != null else self
	var to_space: Transform3D = space.global_transform.affine_inverse() * _ejector.global_transform
	var basis: Basis = to_space.basis.orthonormalized()
	var dir: Vector3 = (CASING_DIR.normalized() + Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0),
			randf_range(-1.0, 1.0)) * CASING_JITTER).normalized()
	var casing := MeshInstance3D.new()
	casing.mesh = _get_casing_mesh()
	casing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	space.add_child(casing)
	# Łuska leży wzdłuż lufy (cylinder ma oś Y).
	casing.transform = Transform3D(basis * Basis(Vector3.RIGHT, PI * 0.5), to_space.origin)
	var axis := Vector3(randf_range(-0.3, 0.3), 1.0, randf_range(-0.3, 0.3)).normalized()
	_launch_casing(casing, basis * dir * randf_range(CASING_SPEED.x, CASING_SPEED.y), basis * axis,
			randf_range(CASING_SPIN.x, CASING_SPIN.y))


## Co klatkę. `rounds` = naboje w magazynku (0 = pusty: nabój na wierzchu magazynka znika), `reload` =
## postęp przeładowania (ujemny, gdy nie przeładowujemy), `kind` = jego rodzaj.
func animate(delta: float, rounds: int, trigger_held: bool, reload: float,
		kind: PistolReload.Kind = PistolReload.Kind.TACTICAL) -> void:
	var prev: float = _reload_t
	_reload_t = reload
	_mag_state = &"gun"
	if reload >= 0.0:
		if prev < 0.0 or reload < prev or kind != _reload_kind:
			prev = -1.0
		_reload_kind = kind
		for event: StringName in PistolReload.events_between(kind, prev, reload):
			_on_reload_event(event)
		_mag_state = PistolReload.mag_state(kind, reload)
	_update_slide(delta, rounds, reload)
	var pull: float = 1.0 if trigger_held and reload < 0.0 else 0.0
	_trigger.rotation.x = lerpf(_trigger.rotation.x, -deg_to_rad(TRIGGER_PULL_DEG) * pull, 1.0 - exp(-40.0 * delta))
	var press: float = PistolReload.release_press(_reload_kind, reload) if reload >= 0.0 else 0.0
	_mag_release.position = _release_rest + Vector3(MAG_RELEASE_TRAVEL * press, 0.0, 0.0)
	_update_tilt(delta, reload)
	_update_casings(delta, CASING_GRAVITY, CASING_LIFETIME)
	_update_magazine(rounds, reload)


func _update_slide(delta: float, rounds: int, reload: float) -> void:
	# Zaczep zwalnia dłoń w przeładowaniu (zdarzenie &"slide_release") albo naboje dodane bez niego.
	if slide_locked and reload < 0.0 and rounds > 0:
		_release_slide()
	var offset: float = 0.0
	var override: float = PistolReload.slide_override(_reload_kind, reload) if reload >= 0.0 else -1.0
	if override >= 0.0:
		offset = override
	else:
		if _slide_t < 1.0:
			_slide_t = minf(1.0, _slide_t + delta / _cycle)
			if _slide_t < SLIDE_BACK_PART:
				offset = _ease_out(_slide_t / SLIDE_BACK_PART)
			elif slide_locked:
				offset = 1.0
			else:
				offset = 1.0 - _ease_in((_slide_t - SLIDE_BACK_PART) / (1.0 - SLIDE_BACK_PART))
		elif slide_locked:
			offset = 1.0
		if _release_t < 1.0:
			_release_t = minf(1.0, _release_t + delta / SLIDE_RELEASE_TIME)
			offset = _release_from * (1.0 - _ease_in(_release_t))
	_set_slide(offset)
	_stop_w = move_toward(_stop_w, 1.0 if slide_locked and offset > 0.9 else 0.0, delta * SLIDE_STOP_RATE)
	_slide_stop.rotation.x = deg_to_rad(SLIDE_STOP_UP_DEG) * _stop_w


## Zamek, lufa (ryglowanie) i kurek dla położenia zamka 0..1+.
func _set_slide(offset: float) -> void:
	var back: float = SLIDE_TRAVEL * offset
	_slide.position = _slide_rest + Vector3(0.0, 0.0, back)
	_barrel.position = _barrel_rest + Vector3(0.0, 0.0, clampf(back, 0.0, BARREL_SET_BACK))
	var unlock: float = clampf((back - BARREL_SET_BACK) / (BARREL_UNLOCK_END - BARREL_SET_BACK), 0.0, 1.0)
	_barrel.rotation.x = deg_to_rad(BARREL_TILT_DEG) * smoothstep(0.0, 1.0, unlock)
	_hammer.rotation.x = deg_to_rad(HAMMER_BACK_DEG) * _ease_out(clampf(back / HAMMER_FULL_AT, 0.0, 1.0))


static func _get_casing_mesh() -> CylinderMesh:
	if _casing_mesh == null:
		_casing_mesh = CylinderMesh.new()
		_casing_mesh.top_radius = CASING_RADIUS * 0.95
		_casing_mesh.bottom_radius = CASING_RADIUS
		_casing_mesh.height = CASING_LENGTH
		_casing_mesh.radial_segments = 10
		_casing_mesh.rings = 1
		var brass := StandardMaterial3D.new()
		brass.albedo_color = Color(0.86, 0.63, 0.3)
		brass.metallic = 0.7
		brass.roughness = 0.35
		# Lekka emisja, żeby łuska błyskała także w ciemnych wnętrzach.
		brass.emission_enabled = true
		brass.emission = Color(0.9, 0.62, 0.25)
		brass.emission_energy_multiplier = 0.25
		_casing_mesh.material = brass
	return _casing_mesh


func _update_magazine(rounds: int, reload: float) -> void:
	# W dłoni ustawia go `drive_arms()` (po rozwiązaniu ramion).
	if _mag_state == &"gun":
		var slide_out: float = PistolReload.mag_slide(_reload_kind, reload) if reload >= 0.0 else 0.0
		_magazine.transform = _mag_rest * Transform3D(Basis.IDENTITY, Vector3(0.0, slide_out, 0.0))
	_magazine.visible = _mag_state != &"hidden"
	# Nowy magazynek (w dłoni i po wsunięciu) jest pełny.
	var fresh: bool = reload >= 0.0 and reload >= PistolReload.event_time(_reload_kind, &"mag_new")
	_mag_round.visible = rounds > 0 or fresh


## Przechył broni w przeładowaniu (wraca płynnie, gdy przeładowanie się skończy albo przerwie).
func _update_tilt(delta: float, reload: float) -> void:
	if reload >= 0.0:
		var offset: Array = PistolReload.gun_offset(_reload_kind, reload)
		position = offset[0]
		rotation = (offset[1] as Vector3) * (PI / 180.0)
	else:
		var w: float = 1.0 - exp(-12.0 * delta)
		position = position.lerp(Vector3.ZERO, w)
		rotation = rotation.lerp(Vector3.ZERO, w)


func _on_reload_event(event: StringName) -> void:
	match event:
		&"mag_release":
			Fx.play_sound(Fx.MAG_OUT, -6.0, 0.05)
		&"drop":
			_drop_magazine()
		&"mag_in":
			Fx.play_sound(Fx.MAG_IN, -4.0, 0.04)
		&"slide_pull":
			Fx.play_sound(Fx.PISTOL_SLIDE_RACK, -5.0, 0.05)
		&"slide_release":
			if slide_locked or get_slide_offset() > 0.01:
				_release_slide()


func _release_slide() -> void:
	_release_from = clampf(get_slide_offset(), 0.0, PistolReload.SLIDE_OVERPULL)
	if _release_from < 0.01:
		_release_from = 1.0
	slide_locked = false
	_slide_t = 1.0
	_release_t = 0.0
	Fx.play_sound(Fx.PISTOL_SLIDE_RELEASE, -5.0, 0.05)


## Zrzucony magazynek: kopia modelu jako ciało fizyczne (koliduje tylko ze światem), znika po chwili.
func _drop_magazine() -> void:
	if not is_inside_tree():
		return
	var body := RigidBody3D.new()
	body.add_to_group(&"dropped_magazine")
	body.collision_layer = 0
	body.collision_mask = 1
	body.mass = 0.25
	body.contact_monitor = true
	body.max_contacts_reported = 1
	var copy := _magazine.duplicate() as Node3D
	copy.transform = Transform3D.IDENTITY
	copy.visible = true
	body.add_child(copy)
	var aabb: AABB = (_magazine as MeshInstance3D).get_aabb()
	var box := BoxShape3D.new()
	box.size = aabb.size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = aabb.get_center()
	body.add_child(shape)
	Fx.container().add_child(body)
	var mag_basis: Basis = _magazine.global_basis.orthonormalized()
	body.global_transform = Transform3D(mag_basis, _magazine.global_position)
	body.linear_velocity = carrier_velocity + mag_basis * MAG_FALL
	body.angular_velocity = mag_basis * Vector3(randf_range(-4.0, 4.0), randf_range(-2.0, 2.0), randf_range(-3.0, 3.0))
	var landed: Array[bool] = [false]
	body.body_entered.connect(func(_other: Node) -> void:
		if not landed[0]:
			landed[0] = true
			Fx.play_sound_3d(Fx.MAG_DROP, body.global_position, -6.0, 0.1, 25.0))
	body.get_tree().create_timer(MAG_DROP_LIFETIME).timeout.connect(body.queue_free)


## Źródło klucza ręki (`PistolReload`) jako nadgarstek w przestrzeni ramion.
func _hand_source(key: Array, to_space: Transform3D) -> Transform3D:
	var offset: Vector3 = key[3] if key.size() > 3 else Vector3.ZERO
	var rot: Vector3 = key[4] if key.size() > 4 else Vector3.ZERO
	match key[1]:
		&"pouch":
			return _pouch_hand
		&"mag":
			var socket: Transform3D = _mag_rest * Transform3D(Basis.from_euler(rot * (PI / 180.0)), offset)
			return to_space * _magazine.get_parent_node_3d().global_transform * socket * _mag_hand
		&"slide":
			# Zamek w położeniu spoczynkowym (przesunięcie w układzie zamka: +Z = do tyłu).
			var slide_rest := Transform3D(_slide.basis, _slide_rest)
			return to_space * _root.global_transform * slide_rest * Transform3D(Basis.IDENTITY, offset) * _slide_hand
	return to_space * (_anchors[&"support_l"] as Node3D).global_transform
