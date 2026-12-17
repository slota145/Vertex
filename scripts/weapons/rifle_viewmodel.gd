class_name RifleViewmodel
extends Node3D
## Model AR-7 w dłoni (z Blendera: `tools/blender/build_ar7.py`) i jego mechanika:
## zamek cofa się przy każdym strzale (cykl = odstęp między strzałami), po ostatnim naboju zostaje
## z tyłu (zaczep zamka), pokrywa okna wyrzutowego odskakuje przy pierwszym strzale, spust się cofa,
## rdzeń nagrzewa się seriami, a pasek na magazynku pokazuje stan amunicji.
## Przeładowanie jest tu na razie proste (magazynek wypada i wraca, zamek zwalnia się na końcu);
## pełne animacje z dłońmi przyjdą osobno. `HitscanWeapon` woła `on_fired()` i co klatkę `animate()`.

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
## Przeładowanie (postęp 0..1): magazynek wypada, nowy wchodzi, zamek się zwalnia.
const RELOAD_MAG_OUT := Vector2(0.08, 0.3)
const RELOAD_MAG_IN := Vector2(0.45, 0.68)
const RELOAD_BOLT_RELEASE: float = 0.82
const MAG_DROP := Vector3(0.0, -0.32, 0.04)
## Chwyty dłoni w układzie modelu: [środek dłoni, kierunek palców, grzbiet dłoni].
## Prawa: dłoń na prawym boku rękojeści, palce w przód prostopadle do pochylonej rękojeści, kciuk u góry.
const GRIP_R := [Vector3(0.031, -0.108, 0.088), Vector3(0.0, -0.37, -0.93), Vector3(1.0, 0.1, 0.0)]
## Lewa: od spodu łoża, palce w prawo i w przód (oplatają prawy bok), kciuk wzdłuż lewego boku.
const HANDGUARD_L := [Vector3(-0.01, -0.056, -0.27), Vector3(0.75, 0.25, -0.6), Vector3(-0.25, -1.0, 0.05)]

## Zamek trzymany z tyłu po ostatnim naboju.
var bolt_locked: bool = false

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
var _mag_rest: Vector3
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
	_mag_rest = _magazine.position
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


## Ręce trzymające broń: nadgarstki z punktów chwytu, przeliczone do przestrzeni `space` (rodzic ramion).
func drive_arms(arms: FppArms, space: Node3D, delta: float) -> void:
	var to_space: Transform3D = space.global_transform.affine_inverse()
	arms.solve(to_space * (_anchors[&"grip_r"] as Node3D).global_transform,
			to_space * (_anchors[&"handguard_l"] as Node3D).global_transform, delta)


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
## (ujemny, gdy nie przeładowujemy).
func animate(delta: float, ammo_ratio: float, trigger_held: bool, reload: float) -> void:
	_update_bolt(delta, ammo_ratio, reload)
	_cover = move_toward(_cover, 1.0 if _cover_open else 0.0, delta / DUST_COVER_TIME)
	_dust_cover.rotation.z = -deg_to_rad(DUST_COVER_OPEN_DEG) * _ease_out(_cover)
	var pull: float = 1.0 if trigger_held and reload < 0.0 else 0.0
	_trigger.rotation.x = lerpf(_trigger.rotation.x, -deg_to_rad(TRIGGER_PULL_DEG) * pull, 1.0 - exp(-40.0 * delta))
	_update_core(delta)
	_update_magazine(ammo_ratio, reload)


func _update_bolt(delta: float, ammo_ratio: float, reload: float) -> void:
	# Zaczep zwalnia się przy przeładowaniu albo gdy magazynek dostał naboje inaczej (szybka ręka).
	if bolt_locked and ((reload >= RELOAD_BOLT_RELEASE) or (reload < 0.0 and ammo_ratio > 0.0)):
		bolt_locked = false
		_release_t = 0.0
		Fx.play_sound(Fx.BOLT_RELEASE, -6.0, 0.05)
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
		offset = 1.0 - _ease_in(_release_t)
	_bolt.position = _bolt_rest + Vector3(0.0, 0.0, BOLT_TRAVEL * offset)


func _update_core(delta: float) -> void:
	_heat = maxf(0.0, _heat - HEAT_COOL_RATE * delta)
	_core_flash = maxf(0.0, _core_flash - delta)
	if _core_material != null:
		var flash: float = _core_flash / CORE_FLASH_TIME
		_core_material.emission_energy_multiplier = _core_energy * (0.2 + _heat * HEAT_GLOW_MULT + flash * 0.25)


func _update_magazine(ammo_ratio: float, reload: float) -> void:
	# Wypadanie starego i wsuwanie nowego magazynka (bez dłoni: z dołu ekranu).
	var out: float = 0.0
	if reload >= 0.0:
		if reload < RELOAD_MAG_IN.x:
			out = _ease_in(clampf((reload - RELOAD_MAG_OUT.x) / (RELOAD_MAG_OUT.y - RELOAD_MAG_OUT.x), 0.0, 1.0))
		else:
			out = 1.0 - _ease_out(clampf((reload - RELOAD_MAG_IN.x) / (RELOAD_MAG_IN.y - RELOAD_MAG_IN.x), 0.0, 1.0))
	_magazine.position = _mag_rest + MAG_DROP * out
	_magazine.rotation.x = -0.35 * out
	_magazine.visible = out < 0.98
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


func _add_anchor(anchor_name: StringName, parent: Node3D, frame: Array) -> void:
	var anchor := Node3D.new()
	anchor.name = anchor_name
	anchor.transform = FppArms.wrist_from_palm(frame[0] as Vector3, frame[1] as Vector3, frame[2] as Vector3)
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
