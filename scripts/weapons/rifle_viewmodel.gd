class_name RifleViewmodel
extends Node3D
## Model AR-7 w dłoni (z Blendera: `tools/blender/build_ar7.py`) i jego mechanika:
## zamek cofa się przy każdym strzale (cykl = odstęp między strzałami), po ostatnim naboju zostaje
## z tyłu (zaczep zamka), pokrywa okna wyrzutowego odskakuje przy pierwszym strzale, spust się cofa,
## rdzeń nagrzewa się seriami, a pasek na magazynku pokazuje stan amunicji.
## Przeładowanie (taktyczne i z pustego, `RifleReload`): lewa dłoń wyjmuje albo zrzuca magazynek (wypada
## jako ciało fizyczne), bierze nowy z ładownicy, wsuwa go i przy pustym dociąga zamek; broń się przechyla.
## `HitscanWeapon` woła `on_fired()`, co klatkę `animate()`, a po nim `drive_arms()`.

## Węzły modelu (nazwy obiektów z Blendera).
const SCENE_PATH: String = "res://assets/models/weapons/rifle_ar7.glb"
## Skok zamka (m), jak BOLT_TRAVEL w build_ar7.py. Zamek jedzie do tyłu = +Z.
const BOLT_TRAVEL: float = 0.085
## Część cyklu, w której zamek jedzie do tyłu; reszta to powrót pod sprężyną.
const BOLT_BACK_PART: float = 0.38
## Cykl zamka nie krótszy niż to (s), żeby ruch był widoczny przy 60 FPS.
const BOLT_MIN_CYCLE: float = 0.075
## Zwolnienie zamka z zaczepu (s).
const BOLT_RELEASE_TIME: float = 0.06
const TRIGGER_PULL_DEG: float = 13.0
## Pokrywa obraca się wokół osi wzdłuż broni (-Z); otwarta = odchylona w prawo i w dół.
const DUST_COVER_OPEN_DEG: float = 100.0
const DUST_COVER_TIME: float = 0.07
## Nagrzewanie rdzenia: przyrost na strzał, stygnięcie na sekundę, jasność przy pełnym nagrzaniu.
const HEAT_PER_SHOT: float = 0.055
const HEAT_COOL_RATE: float = 0.3
const HEAT_GLOW_MULT: float = 1.2
const CORE_FLASH_TIME: float = 0.05
## Pasek amunicji: poniżej tego ułamka świeci na czerwono.
const LOW_AMMO_RATIO: float = 0.25
const COLOR_LOW_AMMO := Color(1.0, 0.16, 0.1)
## Zrzucony magazynek: prędkość startowa w układzie broni (taktyczne = odrzut dłonią, pusty = wypada)
## i czas, po którym znika.
const MAG_THROW := Vector3(-1.3, -0.5, 0.5)
const MAG_FALL := Vector3(0.0, -0.7, 0.0)
const MAG_DROP_LIFETIME: float = 8.0
## Łuski: lecą w przestrzeni widoku (jak broń), z okna wyrzutowego w prawo i w górę.
## Kierunek w układzie broni, prędkość (m/s), rozrzut, grawitacja, czas życia, obrót (rad/s).
const CASING_DIR := Vector3(1.0, 0.75, -0.2)
const CASING_SPEED := Vector2(1.5, 2.0)
const CASING_JITTER: float = 0.25
const CASING_GRAVITY: float = 7.0
const CASING_LIFETIME: float = 0.55
const CASING_SPIN := Vector2(18.0, 30.0)
## Trochę większa niż prawdziwa (5,56 mm), żeby była czytelna w ruchu.
const CASING_RADIUS: float = 0.0055
const CASING_LENGTH: float = 0.046
## Chwyty dłoni w układzie modelu: [środek dłoni, kierunek palców, grzbiet dłoni].
## Prawa: dłoń na prawym boku rękojeści, palce w przód prostopadle do pochylonej rękojeści, kciuk u góry.
const GRIP_R := [Vector3(0.031, -0.108, 0.088), Vector3(0.0, -0.37, -0.93), Vector3(1.0, 0.1, 0.0)]
## Lewa: od spodu łoża, palce w prawo i w przód (oplatają prawy bok), kciuk wzdłuż lewego boku.
const HANDGUARD_L := [Vector3(-0.01, -0.056, -0.27), Vector3(0.75, 0.25, -0.6), Vector3(-0.25, -1.0, 0.05)]
## Lewa dłoń na magazynku (układ magazynka: początek = środek górnej krawędzi, dół = -Y, przód = -Z):
## dłoń nisko na lewym boku (górna połowa z paskiem zostaje widoczna), palce oplatają przód.
const MAG_HAND_L := [Vector3(-0.03, -0.105, -0.012), Vector3(0.15, -0.3, -1.0), Vector3(-1.0, 0.05, 0.0)]
## Lewa dłoń szczypiąca rączkę zamka (układ modelu, zamek z przodu): od dołu, palce w górę, grzbiet na zewnątrz.
const KNOB_L := [Vector3(-0.055, -0.04, -0.13), Vector3(0.3, 1.0, -0.15), Vector3(-1.0, 0.0, 0.25)]
## Ładownica na lewym boku kamizelki (przestrzeń widoku, poza kadrem).
const POUCH_L := [Vector3(-0.12, -0.5, -0.16), Vector3(0.1, -1.0, -0.25), Vector3(-1.0, 0.0, 0.1)]

## Zamek trzymany z tyłu po ostatnim naboju.
var bolt_locked: bool = false
## Prędkość gracza (świat), dodawana do zrzuconego magazynka.
var carrier_velocity := Vector3.ZERO

var _root: Node3D
var _bolt: Node3D
var _dust_cover: Node3D
var _magazine: Node3D
var _mag_round: Node3D
var _mag_indicator: MeshInstance3D
var _trigger: Node3D
var _muzzle: Node3D
var _ejector: Node3D
var _sight: Node3D
## Punkty chwytu dłoni (`get_hand_anchor`).
var _anchors: Dictionary = {}
var _bolt_rest: Vector3
var _mag_rest: Transform3D
## Chwyt magazynka (nadgarstek w układzie magazynka), rączka zamka (układ modelu), ładownica (widok).
var _mag_hand: Transform3D
var _knob_hand: Transform3D
var _pouch_hand: Transform3D
## Przeładowanie: rodzaj, postęp (-1 = brak), stan magazynka (&"gun"/&"hand"/&"hidden").
var _reload_kind: RifleReload.Kind = RifleReload.Kind.TACTICAL
var _reload_t: float = -1.0
var _mag_state: StringName = &"gun"
var _release_from: float = 1.0
var _indicator_rest: Vector3
var _indicator_bottom: float = 0.0
var _core_material: StandardMaterial3D
var _core_energy: float = 1.0
var _indicator_material: StandardMaterial3D
var _indicator_color := Color.WHITE
var _indicator_energy: float = 1.0
## Faza cyklu zamka 0..1 (1 = spoczynek), długość cyklu.
var _bolt_t: float = 1.0
var _cycle: float = 0.1
var _release_t: float = 1.0
var _cover: float = 0.0
var _cover_open: bool = false
var _heat: float = 0.0
var _core_flash: float = 0.0
## Lecące łuski: [węzeł, prędkość, oś obrotu, prędkość obrotu, wiek].
var _casings: Array[Array] = []
static var _casing_mesh: CylinderMesh


## Model budowany od razu (przed wejściem do drzewa), żeby broń mogła wziąć znaczniki lufy i wyrzutu.
func _init() -> void:
	_root = (load(SCENE_PATH) as PackedScene).instantiate() as Node3D
	add_child(_root)
	_bolt = _part("bolt")
	_dust_cover = _part("dust_cover")
	_magazine = _part("magazine")
	_mag_round = _part("mag_round")
	_mag_indicator = _part("mag_indicator") as MeshInstance3D
	_trigger = _part("trigger")
	_muzzle = _part("muzzle")
	_ejector = _part("ejector")
	_sight = _part("sight_eye")
	_bolt_rest = _bolt.position
	_mag_rest = _magazine.transform
	_indicator_rest = _mag_indicator.position
	_indicator_bottom = _mag_indicator.get_aabb().position.y
	# Własne kopie świecących materiałów (ten sam „glow” mają kropka celownika i paski korpusu).
	var core := _part("core") as MeshInstance3D
	for i: int in core.mesh.get_surface_count():
		var mat := core.mesh.surface_get_material(i) as StandardMaterial3D
		if mat != null and mat.emission_enabled:
			_core_material = mat.duplicate() as StandardMaterial3D
			_core_energy = mat.emission_energy_multiplier
			core.set_surface_override_material(i, _core_material)
	var glow := _mag_indicator.mesh.surface_get_material(0) as StandardMaterial3D
	_indicator_material = glow.duplicate() as StandardMaterial3D
	_indicator_color = glow.emission
	_indicator_energy = glow.emission_energy_multiplier
	_mag_indicator.set_surface_override_material(0, _indicator_material)
	_add_anchor(&"grip_r", _root, GRIP_R)
	_add_anchor(&"handguard_l", _root, HANDGUARD_L)
	_mag_hand = _frame(MAG_HAND_L)
	_knob_hand = _frame(KNOB_L)
	_pouch_hand = _frame(POUCH_L)


func get_muzzle() -> Node3D:
	return _muzzle


func get_ejector() -> Node3D:
	return _ejector


## Położenie zamka: 0 = z przodu (zamknięty), 1 = w pełni cofnięty.
func get_bolt_offset() -> float:
	return (_bolt.position.z - _bolt_rest.z) / BOLT_TRAVEL


## Otwarcie pokrywy okna wyrzutowego 0..1.
func get_dust_cover_open() -> float:
	return _cover


## Pasek amunicji: wysokość względem pełnego (0..1).
func get_indicator_fill() -> float:
	return _mag_indicator.scale.y if _mag_indicator.visible else 0.0


## Punkt chwytu dłoni (nadgarstek: -Z = palce, +Y = grzbiet).
func get_hand_anchor(anchor_name: StringName) -> Node3D:
	return _anchors[anchor_name]


## Stan magazynka w przeładowaniu: &"gun" (w gnieździe), &"hand" (w lewej dłoni), &"hidden".
func get_magazine_state() -> StringName:
	return _mag_state


func get_magazine() -> Node3D:
	return _magazine


## Ręce trzymające broń: nadgarstki z punktów chwytu, przeliczone do przestrzeni `space` (rodzic ramion).
## W przeładowaniu lewa dłoń idzie po kluczach `RifleReload`, a magazynek w dłoni jedzie razem z nią.
func drive_arms(arms: FppArms, space: Node3D, delta: float) -> void:
	var to_space: Transform3D = space.global_transform.affine_inverse()
	var left: Transform3D = to_space * (_anchors[&"handguard_l"] as Node3D).global_transform
	var pose: StringName = &"handguard"
	if _reload_t >= 0.0:
		var keys: Array = RifleReload.hand_keys(_reload_kind)
		var seg: Vector2 = RifleReload.hand_segment(_reload_kind, _reload_t)
		var i: int = int(seg.x)
		left = _hand_source(keys[i - 1] as Array, to_space).interpolate_with(_hand_source(keys[i] as Array, to_space), seg.y)
		pose = keys[i][2]
	arms.set_pose(&"l", pose)
	arms.solve(to_space * (_anchors[&"grip_r"] as Node3D).global_transform, left, delta)
	if _mag_state == &"hand":
		_magazine.global_transform = arms.get_wrist_global(&"l") * _mag_hand.affine_inverse()


## Punkt oka przy celowaniu (środek okienka kolimatora), we współrzędnych modelu.
func get_sight_offset() -> Vector3:
	return _sight.position


## Strzał: cykl zamka trwa `cycle_time` (odstęp między strzałami); `empty` = to był ostatni nabój.
func on_fired(cycle_time: float, empty: bool) -> void:
	_cycle = maxf(cycle_time, BOLT_MIN_CYCLE)
	_bolt_t = 0.0
	_release_t = 1.0
	bolt_locked = empty
	_cover_open = true
	_heat = minf(1.0, _heat + HEAT_PER_SHOT)
	_core_flash = CORE_FLASH_TIME


## Co klatkę. `ammo_ratio` = ułamek magazynka na pasku, `reload` = postęp przeładowania
## (ujemny, gdy nie przeładowujemy), `kind` = jego rodzaj.
## Wyrzuca łuskę z okna wyrzutowego; leci w przestrzeni `space` (rodzic modelu broni i ramion),
## więc nie zostaje w tyle, gdy gracz biegnie, i ma ten sam FOV co broń.
func eject_casing(space: Node3D) -> void:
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
	_casings.append([casing, basis * dir * randf_range(CASING_SPEED.x, CASING_SPEED.y), basis * axis,
			randf_range(CASING_SPIN.x, CASING_SPIN.y), 0.0])


## Usuwa lecące łuski (np. przy chowaniu broni).
func clear_casings() -> void:
	for c: Array in _casings:
		if is_instance_valid(c[0] as Node):
			(c[0] as Node).queue_free()
	_casings.clear()


## Liczba łusek w powietrzu (testy).
func get_casing_count() -> int:
	return _casings.size()


func animate(delta: float, ammo_ratio: float, trigger_held: bool, reload: float,
		kind: RifleReload.Kind = RifleReload.Kind.TACTICAL) -> void:
	var prev: float = _reload_t
	_reload_t = reload
	_mag_state = &"gun"
	if reload >= 0.0:
		if prev < 0.0 or reload < prev or kind != _reload_kind:
			prev = -1.0
		_reload_kind = kind
		for event: StringName in RifleReload.events_between(kind, prev, reload):
			_on_reload_event(event)
		_mag_state = RifleReload.mag_state(kind, reload)
	_update_bolt(delta, ammo_ratio, reload)
	_cover = move_toward(_cover, 1.0 if _cover_open else 0.0, delta / DUST_COVER_TIME)
	_dust_cover.rotation.z = -deg_to_rad(DUST_COVER_OPEN_DEG) * _ease_out(_cover)
	var pull: float = 1.0 if trigger_held and reload < 0.0 else 0.0
	_trigger.rotation.x = lerpf(_trigger.rotation.x, -deg_to_rad(TRIGGER_PULL_DEG) * pull, 1.0 - exp(-40.0 * delta))
	_update_core(delta)
	_update_tilt(delta, reload)
	_update_casings(delta)
	_update_magazine(ammo_ratio)


func _update_bolt(delta: float, ammo_ratio: float, reload: float) -> void:
	# Zaczep zwalnia dłoń w przeładowaniu (zdarzenie &"bolt_release") albo naboje dodane bez niego (szybka ręka).
	if bolt_locked and reload < 0.0 and ammo_ratio > 0.0:
		_release_bolt()
	var override: float = RifleReload.bolt_override(_reload_kind, reload) if reload >= 0.0 else -1.0
	if override >= 0.0:
		_bolt.position = _bolt_rest + Vector3(0.0, 0.0, BOLT_TRAVEL * override)
		return
	var offset: float = 0.0
	if _bolt_t < 1.0:
		_bolt_t = minf(1.0, _bolt_t + delta / _cycle)
		if _bolt_t < BOLT_BACK_PART:
			offset = _ease_out(_bolt_t / BOLT_BACK_PART)
		elif bolt_locked:
			offset = 1.0
		else:
			offset = 1.0 - _ease_in((_bolt_t - BOLT_BACK_PART) / (1.0 - BOLT_BACK_PART))
	elif bolt_locked:
		offset = 1.0
	if _release_t < 1.0:
		_release_t = minf(1.0, _release_t + delta / BOLT_RELEASE_TIME)
		offset = _release_from * (1.0 - _ease_in(_release_t))
	_bolt.position = _bolt_rest + Vector3(0.0, 0.0, BOLT_TRAVEL * offset)


func _update_casings(delta: float) -> void:
	for i: int in range(_casings.size() - 1, -1, -1):
		var c: Array = _casings[i]
		var node: MeshInstance3D = c[0]
		c[4] = float(c[4]) + delta
		if not is_instance_valid(node) or float(c[4]) >= CASING_LIFETIME:
			if is_instance_valid(node):
				node.queue_free()
			_casings.remove_at(i)
			continue
		var velocity: Vector3 = c[1]
		velocity.y -= CASING_GRAVITY * delta
		c[1] = velocity
		node.position += velocity * delta
		node.basis = Basis(c[2] as Vector3, float(c[3]) * delta) * node.basis


static func _get_casing_mesh() -> CylinderMesh:
	if _casing_mesh == null:
		_casing_mesh = CylinderMesh.new()
		_casing_mesh.top_radius = CASING_RADIUS * 0.85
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


func _update_core(delta: float) -> void:
	_heat = maxf(0.0, _heat - HEAT_COOL_RATE * delta)
	_core_flash = maxf(0.0, _core_flash - delta)
	if _core_material != null:
		var flash: float = _core_flash / CORE_FLASH_TIME
		_core_material.emission_energy_multiplier = _core_energy * (0.2 + _heat * HEAT_GLOW_MULT + flash * 0.25)


func _update_magazine(ammo_ratio: float) -> void:
	# W dłoni ustawia go `drive_arms()` (po rozwiązaniu ramion).
	if _mag_state == &"gun":
		_magazine.transform = _mag_rest
	_magazine.visible = _mag_state != &"hidden"
	_mag_round.visible = ammo_ratio > 0.0
	# Pasek rośnie od dołu.
	var ratio: float = clampf(ammo_ratio, 0.0, 1.0)
	_mag_indicator.visible = ratio > 0.0
	_mag_indicator.scale.y = maxf(ratio, 0.001)
	_mag_indicator.position.y = _indicator_rest.y + _indicator_bottom * (1.0 - ratio)
	var low: bool = ratio <= LOW_AMMO_RATIO
	_indicator_material.emission = COLOR_LOW_AMMO if low else _indicator_color
	_indicator_material.albedo_color = COLOR_LOW_AMMO if low else _indicator_color
	_indicator_material.emission_energy_multiplier = _indicator_energy * (0.4 if low else 0.5)


## Przechył broni w przeładowaniu (wraca płynnie, gdy przeładowanie się skończy albo przerwie).
func _update_tilt(delta: float, reload: float) -> void:
	if reload >= 0.0:
		var offset: Array = RifleReload.gun_offset(_reload_kind, reload)
		position = offset[0]
		rotation = (offset[1] as Vector3) * (PI / 180.0)
	else:
		var w: float = 1.0 - exp(-12.0 * delta)
		position = position.lerp(Vector3.ZERO, w)
		rotation = rotation.lerp(Vector3.ZERO, w)


func _on_reload_event(event: StringName) -> void:
	match event:
		&"mag_out":
			Fx.play_sound(Fx.MAG_OUT, -5.0, 0.05)
		&"drop":
			_drop_magazine(MAG_THROW if _reload_kind == RifleReload.Kind.TACTICAL else MAG_FALL)
		&"mag_in":
			Fx.play_sound(Fx.MAG_IN, -3.0, 0.04)
		&"bolt_pull":
			Fx.play_sound(Fx.BOLT_PULL, -6.0, 0.05)
		&"bolt_release":
			if bolt_locked or get_bolt_offset() > 0.01:
				_release_bolt()


func _release_bolt() -> void:
	_release_from = clampf(get_bolt_offset(), 0.0, RifleReload.BOLT_OVERPULL)
	if _release_from < 0.01:
		_release_from = 1.0
	bolt_locked = false
	_bolt_t = 1.0
	_release_t = 0.0
	Fx.play_sound(Fx.BOLT_RELEASE, -6.0, 0.05)


## Zrzucony magazynek: kopia modelu jako ciało fizyczne (koliduje tylko ze światem), znika po chwili.
func _drop_magazine(velocity: Vector3) -> void:
	if not is_inside_tree():
		return
	var body := RigidBody3D.new()
	body.add_to_group(&"dropped_magazine")
	body.collision_layer = 0
	body.collision_mask = 1
	body.mass = 0.35
	body.contact_monitor = true
	body.max_contacts_reported = 1
	var copy := _magazine.duplicate() as Node3D
	copy.transform = Transform3D.IDENTITY
	copy.visible = true
	body.add_child(copy)
	var box := BoxShape3D.new()
	var aabb: AABB = (_magazine as MeshInstance3D).get_aabb()
	box.size = aabb.size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = aabb.get_center()
	body.add_child(shape)
	Fx.container().add_child(body)
	body.global_transform = _magazine.global_transform.orthonormalized()
	body.linear_velocity = carrier_velocity + global_basis.orthonormalized() * velocity
	body.angular_velocity = global_basis.orthonormalized() * Vector3(randf_range(-6.0, 6.0), randf_range(-3.0, 3.0), randf_range(-4.0, 4.0))
	var landed: Array[bool] = [false]
	body.body_entered.connect(func(_other: Node) -> void:
		if not landed[0]:
			landed[0] = true
			Fx.play_sound_3d(Fx.MAG_DROP, body.global_position, -4.0, 0.1, 25.0))
	body.get_tree().create_timer(MAG_DROP_LIFETIME).timeout.connect(body.queue_free)


## Źródło klucza ręki (`RifleReload`) jako nadgarstek w przestrzeni ramion.
func _hand_source(key: Array, to_space: Transform3D) -> Transform3D:
	var offset: Vector3 = key[3] if key.size() > 3 else Vector3.ZERO
	var rot: Vector3 = key[4] if key.size() > 4 else Vector3.ZERO
	match key[1]:
		&"pouch":
			return _pouch_hand
		&"mag":
			var socket := Transform3D(Basis.from_euler(rot * (PI / 180.0)) * _mag_rest.basis, _mag_rest.origin + offset)
			return to_space * _magazine.get_parent_node_3d().global_transform * socket * _mag_hand
		&"knob":
			var knob := Transform3D(_knob_hand.basis, _knob_hand.origin + offset)
			return to_space * _root.global_transform * knob
	return to_space * (_anchors[&"handguard_l"] as Node3D).global_transform


static func _frame(frame: Array) -> Transform3D:
	return FppArms.wrist_from_palm(frame[0] as Vector3, frame[1] as Vector3, frame[2] as Vector3)


func _add_anchor(anchor_name: StringName, parent: Node3D, frame: Array) -> void:
	var anchor := Node3D.new()
	anchor.name = anchor_name
	anchor.transform = _frame(frame)
	parent.add_child(anchor)
	_anchors[anchor_name] = anchor


func _part(part_name: String) -> Node3D:
	var node := _root.find_child(part_name, true, false) as Node3D
	assert(node != null, "rifle_ar7.glb: brak węzła " + part_name)
	return node


static func _ease_out(t: float) -> float:
	return 1.0 - (1.0 - t) * (1.0 - t)


static func _ease_in(t: float) -> float:
	return t * t
