class_name LongGunViewmodel
extends WeaponViewmodel
## Wspólna baza modeli broni długiej w dłoni (`DmrViewmodel` = DM-5, `SniperViewmodel` = SR-9, z lunetą;
## `BattleViewmodel` = BR-4, z kolimatorem, bez maski lunety):
## magazynek (stan w przeładowaniu, magazynek w lewej dłoni, zrzucony magazynek jako ciało fizyczne), spust,
## świecący rdzeń z błyskiem po strzale, przechył broni z kluczy `ReloadTrack`, lewa dłoń po kluczach
## przeładowania, prawa na chwycie (podklasy mogą ją zabrać, np. do zamka), łuski lecące w przestrzeni widoku
## i widok przez lunetę: przy pełnym celowaniu model chowa się, a zostaje czarny pierścień w płaszczyźnie okularu
## (otwór = szkło okularu) z krzyżem celowniczym na całą średnicę; przez otwór widać powiększony świat.
## Wołający (`HitscanWeapon`, `ViewmodelPreview`): `on_fired()` po strzale, co klatkę `animate()`,
## a po nim `drive_arms()`; `aiming` i `ads_amount` ustawia przed `animate()`.

## Maska lunety: od tego dojścia do celowania (0..1) i promień zewnętrzny pierścienia (m).
const SCOPE_MASK_FROM: float = 0.9
const SCOPE_MASK_OUTER: float = 0.4
const TRIGGER_PULL_DEG: float = 12.0
## Rdzeń: jasność w spoczynku (ułamek jasności z modelu), błysk po strzale i jego wygasanie (1/s).
const CORE_IDLE: float = 0.35
const CORE_FLASH: float = 1.3
const CORE_FLASH_DECAY: float = 4.0
## Zrzucony magazynek: prędkość startowa w układzie broni (odrzut dłonią) i czas, po którym znika.
const MAG_THROW := Vector3(-1.3, -0.5, 0.5)
const MAG_DROP_LIFETIME: float = 8.0
## Łuski: rozrzut kierunku, grawitacja, czas życia, obrót (rad/s).
const CASING_JITTER: float = 0.2
const CASING_GRAVITY: float = 7.0
const CASING_LIFETIME: float = 0.7
const CASING_SPIN := Vector2(14.0, 26.0)

## Gracz celuje (podklasy: klapki lunety) i dojście modelu do pozycji celowania 0..1 (maska lunety).
var aiming: bool = false
var ads_amount: float = 0.0
## Przestrzeń, w której lecą łuski (rodzic modelu broni i ramion); bez niej łuski lecą w układzie modelu.
var casing_space: Node3D

var _magazine: Node3D
var _mag_round: Node3D
var _trigger: Node3D
var _eyepiece: Node3D
var _scope_mask: MeshInstance3D
var _scope_view: Node3D
var _mag_rest: Transform3D
## Chwyt magazynka (nadgarstek w układzie magazynka) i ładownica (przestrzeń widoku).
var _mag_hand: Transform3D
var _pouch_hand: Transform3D
## Przeładowanie: postęp (-1 = brak), czy z pustego, stan magazynka (&"gun"/&"hand"/&"hidden").
var _reload_t: float = -1.0
var _reload_empty: bool = false
var _mag_state: StringName = &"gun"
var _core_material: StandardMaterial3D
var _core_energy: float = 1.0
var _core_flash: float = 0.0
var _casing_mesh: CylinderMesh
## Łuska podklasy: promień, długość, kierunek wyrzutu (układ broni), prędkość min/max.
var _casing_radius: float = 0.005
var _casing_length: float = 0.05
var _casing_dir := Vector3(1.0, 0.75, -0.2)
var _casing_speed := Vector2(1.4, 1.9)


## Model broni z wartościami domyślnymi kadru (podklasy nadpisują).
func get_hip_position() -> Vector3:
	return Vector3(0.15, -0.15, -0.38)


func get_hip_rotation_deg() -> Vector3:
	return Vector3(3.0, 6.0, -4.0)


func get_viewmodel_fov() -> float:
	return 55.0


## FOV broni przy pełnym celowaniu: mniejszy = luneta zajmuje większą część ekranu.
func get_ads_viewmodel_fov() -> float:
	return 55.0


## Mnożnik FOV kamery przy celowaniu (powiększenie lunety).
func get_ads_fov_mult() -> float:
	return 1.0


## Odrzut modelu w dłoni przy strzale (przesunięcie do tyłu w m; obrót w górę = ×2,2 rad/m) i jego wygasanie (1/s).
func get_kick() -> float:
	return 0.045


func get_kick_recovery() -> float:
	return 16.0


## Pozycja przy celowaniu: oko (`sight_eye`) na środku ekranu, w odległości oka od okularu.
func get_ads_position() -> Vector3:
	return Vector3(0.0, -_sight.position.y, -_sight.position.z)


## Czy broń teraz nie może strzelić (np. przeładowanie zamka ręką).
func is_busy() -> bool:
	return false


## Przeładowanie z pustego (dłuższe, z zamkiem): `ViewmodelPreview` pyta przy starcie przeładowania.
func wants_empty_reload(rounds: int) -> bool:
	return rounds <= 0


## Choreografia przeładowania (taktyczne albo z pustego).
func get_reload_track(_empty: bool) -> ReloadTrack:
	return null


## Stan magazynka w przeładowaniu: &"gun" (w gnieździe), &"hand" (w lewej dłoni), &"hidden".
func get_magazine_state() -> StringName:
	return _mag_state


func get_magazine() -> Node3D:
	return _magazine


func get_scope_mask() -> MeshInstance3D:
	return _scope_mask


func get_eyepiece() -> Node3D:
	return _eyepiece


## Strzał: `cycle_time` = odstęp między strzałami, `empty` = to był ostatni nabój.
func on_fired(_cycle_time: float, _empty: bool) -> void:
	_core_flash = 1.0


## Co klatkę. `ammo_ratio` = ułamek magazynka (do naboju na wierzchu), `reload` = postęp przeładowania
## (ujemny, gdy nie przeładowujemy), `empty_reload` = przeładowanie z pustego.
func animate(delta: float, ammo_ratio: float, trigger_held: bool, reload: float, empty_reload: bool = false) -> void:
	var prev: float = _reload_t
	_reload_t = reload
	_mag_state = &"gun"
	if reload >= 0.0:
		if prev < 0.0 or reload < prev or empty_reload != _reload_empty:
			prev = -1.0
		_reload_empty = empty_reload
		var track: ReloadTrack = get_reload_track(empty_reload)
		for event: StringName in track.events_between(prev, reload):
			_on_reload_event(event)
		_mag_state = track.mag_state(reload)
	_animate_action(delta, ammo_ratio, reload)
	var pull: float = 1.0 if trigger_held and reload < 0.0 else 0.0
	_trigger.rotation.x = lerpf(_trigger.rotation.x, -deg_to_rad(TRIGGER_PULL_DEG) * pull, 1.0 - exp(-40.0 * delta))
	_core_flash = maxf(0.0, _core_flash - CORE_FLASH_DECAY * delta)
	if _core_material != null:
		_core_material.emission_energy_multiplier = _core_energy * (CORE_IDLE + _core_flash * CORE_FLASH)
	_update_tilt(delta, reload)
	_update_casings(delta, CASING_GRAVITY, CASING_LIFETIME)
	if _mag_state == &"gun":
		_magazine.transform = _mag_rest
	_magazine.visible = _mag_state != &"hidden"
	_mag_round.visible = ammo_ratio > 0.0
	var scoped: bool = is_scoped(reload)
	if _scope_view != null:
		_scope_view.visible = scoped
	_root.visible = not scoped


## Czy widać widok przez lunetę (pełne celowanie poza przeładowaniem); model broni jest wtedy ukryty.
func is_scoped(reload: float = _reload_t) -> bool:
	return _scope_view != null and ads_amount >= SCOPE_MASK_FROM and reload < 0.0


## Ręce trzymające broń: nadgarstki z punktów chwytu, przeliczone do przestrzeni `space` (rodzic ramion).
## W przeładowaniu lewa dłoń idzie po kluczach `ReloadTrack`, a magazynek w dłoni jedzie razem z nią.
func drive_arms(arms: FppArms, space: Node3D, delta: float) -> void:
	var to_space: Transform3D = space.global_transform.affine_inverse()
	var left: Transform3D = to_space * (_anchors[&"handguard_l"] as Node3D).global_transform
	var pose: StringName = &"handguard"
	if _reload_t >= 0.0:
		var track: ReloadTrack = get_reload_track(_reload_empty)
		var keys: Array = track.hand_keys()
		var seg: Vector2 = track.hand_segment(_reload_t)
		var i: int = int(seg.x)
		left = _hand_source(keys[i - 1] as Array, to_space).interpolate_with(_hand_source(keys[i] as Array, to_space), seg.y)
		pose = keys[i][2]
	var right: Transform3D = _right_hand(to_space * (_anchors[&"grip_r"] as Node3D).global_transform, to_space)
	arms.set_pose(&"l", pose)
	arms.set_pose(&"r", _right_pose())
	arms.solve(right, left, delta)
	if _mag_state == &"hand":
		_magazine.global_transform = arms.get_wrist_global(&"l") * _mag_hand.affine_inverse()


## Ładuje model, bierze wspólne węzły i buduje maskę lunety (pierścień o promieniu wewnętrznym `eyepiece_radius`).
## `eyepiece_radius` <= 0 = broń bez lunety (BR-4: kolimator), model zostaje widoczny przy celowaniu.
func _setup(path: String, eyepiece_radius: float) -> void:
	_load_model(path)
	_magazine = _part("magazine")
	_mag_round = _part("mag_round")
	_trigger = _part("trigger")
	_mag_rest = _magazine.transform
	var core := _part("core") as MeshInstance3D
	for i: int in core.mesh.get_surface_count():
		var mat := core.mesh.surface_get_material(i) as StandardMaterial3D
		if mat != null and mat.emission_enabled:
			_core_material = mat.duplicate() as StandardMaterial3D
			_core_energy = mat.emission_energy_multiplier
			core.set_surface_override_material(i, _core_material)
	if eyepiece_radius <= 0.0:
		return
	_eyepiece = _part("scope_eyepiece")
	# Widok przez lunetę wisi pod samym modelem (nie pod `_root`, który się wtedy chowa), w miejscu okularu.
	_scope_view = Node3D.new()
	_scope_view.name = &"scope_view"
	var eye := Transform3D.IDENTITY
	var node: Node3D = _eyepiece
	while node != self:
		eye = node.transform * eye
		node = node.get_parent_node_3d()
	_scope_view.transform = eye
	_scope_view.visible = false
	add_child(_scope_view)
	_scope_mask = MeshInstance3D.new()
	_scope_mask.name = &"scope_mask"
	_scope_mask.mesh = _ring_mesh(eyepiece_radius, SCOPE_MASK_OUTER)
	_scope_mask.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scope_view.add_child(_scope_mask)
	var reticle := MeshInstance3D.new()
	reticle.name = &"scope_reticle"
	reticle.mesh = _reticle_mesh(eyepiece_radius)
	reticle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scope_view.add_child(reticle)


## Gun-specific: zamek, pokrywy itd. (po zdarzeniach przeładowania, przed resztą animacji).
func _animate_action(_delta: float, _ammo_ratio: float, _reload: float) -> void:
	pass


## Prawa dłoń: domyślnie na chwycie (`grip` = nadgarstek na chwycie w przestrzeni ramion).
func _right_hand(grip: Transform3D, _to_space: Transform3D) -> Transform3D:
	return grip


func _right_pose() -> StringName:
	return &"grip"


## Źródło klucza lewej dłoni spoza wspólnych (&"handguard", &"pouch", &"mag").
func _extra_source(_source: StringName, _offset: Vector3, to_space: Transform3D) -> Transform3D:
	return to_space * (_anchors[&"handguard_l"] as Node3D).global_transform


func _on_extra_event(_event: StringName) -> void:
	pass


func _on_reload_event(event: StringName) -> void:
	match event:
		&"mag_out":
			Fx.play_sound(Fx.MAG_OUT, -5.0, 0.05)
		&"drop":
			_drop_magazine(MAG_THROW)
		&"mag_in":
			Fx.play_sound(Fx.MAG_IN, -3.0, 0.04)
		_:
			_on_extra_event(event)


## Źródło klucza ręki (`ReloadTrack`) jako nadgarstek w przestrzeni ramion.
func _hand_source(key: Array, to_space: Transform3D) -> Transform3D:
	var offset: Vector3 = key[3] if key.size() > 3 else Vector3.ZERO
	var rot: Vector3 = key[4] if key.size() > 4 else Vector3.ZERO
	match key[1]:
		&"handguard":
			return to_space * (_anchors[&"handguard_l"] as Node3D).global_transform
		&"pouch":
			return _pouch_hand
		&"mag":
			var socket := Transform3D(Basis.from_euler(rot * (PI / 180.0)) * _mag_rest.basis, _mag_rest.origin + offset)
			return to_space * _magazine.get_parent_node_3d().global_transform * socket * _mag_hand
	return _extra_source(key[1] as StringName, offset, to_space)


## Przechył broni w przeładowaniu (wraca płynnie, gdy przeładowanie się skończy albo przerwie).
func _update_tilt(delta: float, reload: float) -> void:
	if reload >= 0.0:
		var offset: Array = get_reload_track(_reload_empty).gun_offset(reload)
		position = offset[0]
		rotation = (offset[1] as Vector3) * (PI / 180.0)
	else:
		var w: float = 1.0 - exp(-12.0 * delta)
		position = position.lerp(Vector3.ZERO, w)
		rotation = rotation.lerp(Vector3.ZERO, w)


## Łuska z okna wyrzutowego: leci w przestrzeni `casing_space` (jak broń), w prawo i w górę.
func _eject_casing() -> void:
	var space: Node3D = casing_space if casing_space != null else self
	var to_space: Transform3D = space.global_transform.affine_inverse() * _ejector.global_transform
	var basis: Basis = to_space.basis.orthonormalized()
	var dir: Vector3 = (_casing_dir.normalized() + Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0),
			randf_range(-1.0, 1.0)) * CASING_JITTER).normalized()
	var casing := MeshInstance3D.new()
	casing.mesh = _get_casing_mesh()
	casing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	space.add_child(casing)
	# Łuska leży wzdłuż lufy (cylinder ma oś Y).
	casing.transform = Transform3D(basis * Basis(Vector3.RIGHT, PI * 0.5), to_space.origin)
	var axis := Vector3(randf_range(-0.3, 0.3), 1.0, randf_range(-0.3, 0.3)).normalized()
	_launch_casing(casing, basis * dir * randf_range(_casing_speed.x, _casing_speed.y), basis * axis,
			randf_range(CASING_SPIN.x, CASING_SPIN.y))


func _get_casing_mesh() -> CylinderMesh:
	if _casing_mesh == null:
		_casing_mesh = CylinderMesh.new()
		_casing_mesh.top_radius = _casing_radius * 0.8
		_casing_mesh.bottom_radius = _casing_radius
		_casing_mesh.height = _casing_length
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


## Zrzucony magazynek: kopia modelu jako ciało fizyczne (koliduje tylko ze światem), znika po chwili.
func _drop_magazine(velocity: Vector3) -> void:
	if not is_inside_tree():
		return
	var body := RigidBody3D.new()
	body.add_to_group(&"dropped_magazine")
	body.collision_layer = 0
	body.collision_mask = 1
	body.mass = 0.4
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
	body.angular_velocity = global_basis.orthonormalized() * Vector3(randf_range(-6.0, 6.0), randf_range(-3.0, 3.0),
			randf_range(-4.0, 4.0))
	var landed: Array[bool] = [false]
	body.body_entered.connect(func(_other: Node) -> void:
		if not landed[0]:
			landed[0] = true
			Fx.play_sound_3d(Fx.MAG_DROP, body.global_position, -4.0, 0.1, 25.0))
	body.get_tree().create_timer(MAG_DROP_LIFETIME).timeout.connect(body.queue_free)


## Krzyż celowniczy w otworze o promieniu `r` (płaszczyzna XY): cienkie linie przez środek, grube słupki
## od 0,55 r do krawędzi (bez górnego), kropka w środku.
static func _reticle_mesh(r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var thin: float = r * 0.006
	var thick: float = r * 0.035
	_add_rect(st, Vector2(-r, -thin), Vector2(r, thin))
	_add_rect(st, Vector2(-thin, -r), Vector2(thin, r))
	_add_rect(st, Vector2(-r, -thick), Vector2(-0.55 * r, thick))
	_add_rect(st, Vector2(0.55 * r, -thick), Vector2(r, thick))
	_add_rect(st, Vector2(-thick, -r), Vector2(thick, -0.55 * r))
	_add_rect(st, Vector2(-r * 0.018, -r * 0.018), Vector2(r * 0.018, r * 0.018))
	for i: int in range(-4, 5):
		if i != 0:
			var x: float = r * 0.11 * float(i)
			_add_rect(st, Vector2(x - r * 0.004, -r * 0.03), Vector2(x + r * 0.004, r * 0.03))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.02, 0.02, 0.02)
	st.set_material(mat)
	return st.commit()


static func _add_rect(st: SurfaceTool, a: Vector2, b: Vector2) -> void:
	st.add_vertex(Vector3(a.x, a.y, 0.0))
	st.add_vertex(Vector3(b.x, a.y, 0.0))
	st.add_vertex(Vector3(b.x, b.y, 0.0))
	st.add_vertex(Vector3(a.x, a.y, 0.0))
	st.add_vertex(Vector3(b.x, b.y, 0.0))
	st.add_vertex(Vector3(a.x, b.y, 0.0))


## Płaski pierścień w płaszczyźnie XY (oś lunety = Z), czarny, bez cieniowania.
static func _ring_mesh(inner: float, outer: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 48
	for i: int in segs:
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var p0 := Vector3(cos(a0), sin(a0), 0.0)
		var p1 := Vector3(cos(a1), sin(a1), 0.0)
		st.add_vertex(p0 * inner)
		st.add_vertex(p0 * outer)
		st.add_vertex(p1 * outer)
		st.add_vertex(p0 * inner)
		st.add_vertex(p1 * outer)
		st.add_vertex(p1 * inner)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.01, 0.01, 0.012)
	st.set_material(mat)
	return st.commit()
