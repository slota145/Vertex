class_name PistolPreview
extends Node3D
## Samodzielny podgląd pistoletu P-4 w dłoniach (bez rozgrywki: bez `WeaponData`, slotu gracza i amunicji
## w `Inventory`). Wisi pod kamerą jak broń gracza (`%Rifle` w `player.tscn`) i kadruje model tak samo jak
## `HitscanWeapon._update_viewmodel()`: biodro / celowanie (`hip_position`, `hip_rotation_deg`, `ads_position`
## z y = −`sight_eye.y`), osobny FOV broni (`_view_space`: skala x/y = tan(fov kamery/2) / tan(vm/2)), kopnięcie
## przy strzale. Model = `PistolViewmodel`, ręce = `FppArms` (dziecko `_view_space`), łuski lecą w `_view_space`.
## Sterowanie: `fire()`, `set_rounds()`, `start_reload()` (postęp w `_process` albo ręcznie przez
## `set_reload_progress()`), `set_aiming()`, `set_trigger_held()`.
##
## Podłączenie do rozgrywki później (w `HitscanWeapon`, jak strzelba):
## - `kind = &"pistol"` + `resources/weapons/pistol_p4.tres` (`WeaponData`: `magazine_size`, `fire_rate`,
##   `reload_time`, `reload_empty_mult`, `ammo_type`), węzeł `Pistol` pod `Head/Camera` w `player.tscn`
##   z kadrem z eksportów tego węzła (wartości domyślne niżej) i slot w `Player.get_weapons()`;
## - `_build_model()`: `PistolViewmodel.new()`, `casing_space = _view_space`, znaczniki lufy i wyrzutu jak
##   w karabinie; `_fire()`: `on_fired(1 / fire_rate, ammo_in_magazine == 0)` + `eject_casing(_view_space)`;
## - `_update_viewmodel()`: `animate(delta, ammo_in_magazine (po &"mag_new" — to, co będzie w nowym
##   magazynku), trigger, reload_progress albo -1, rodzaj)` i `drive_arms(_arms, _view_space, delta)`;
## - `start_reload()`: rodzaj EMPTY, gdy magazynek pusty albo `slide_locked` (jak `bolt_locked` karabinu);
##   `_reload_kind` musi wtedy pomieścić `PistolReload.Kind` (osobne pole albo wspólny enum);
## - dźwięk strzału (`Fx.RIFLE_SHOT` z wyższą tonacją albo nowy `pistol_shot.wav`) i mniejszy błysk.

## Strzał: odstęp (s) = długość cyklu zamka.
@export var fire_interval: float = 0.16
@export var magazine_size: int = 15
## Czas przeładowania taktycznego (s); z pustego × `reload_empty_mult`.
@export var reload_time: float = 1.5
@export var reload_empty_mult: float = 1.3
@export var hip_position: Vector3 = Vector3(0.06, -0.075, -0.36)
## Obrót modelu przy biodrze (stopnie; y > 0 kieruje lufę w stronę środka ekranu).
@export var hip_rotation_deg: Vector3 = Vector3(2.0, 5.0, -3.0)
## Celowanie: linia muszka–szczerbinka (y = −`sight_eye.y` modelu) na środku ekranu.
@export var ads_position: Vector3 = Vector3(0.0, -0.0186, -0.36)
@export var model_scale: float = 1.0
## Osobny pionowy FOV broni (0 = jak kamera).
@export var viewmodel_fov: float = 55.0
## Postęp przeładowania liczony w `_process` (false = tylko `set_reload_progress`, np. w testach).
@export var auto_reload: bool = true

var rounds: int = 15
var is_aiming: bool = false
var is_reloading: bool = false
## 0..1 w trakcie przeładowania.
var reload_progress: float = 0.0

var _camera: Camera3D
var _view_space: Node3D
var _model: Node3D
var _viewmodel: PistolViewmodel
var _arms: FppArms
var _flash: MeshInstance3D
var _flash_time: float = 0.0
var _trigger_held: bool = false
var _cooldown: float = 0.0
var _reload_kind: PistolReload.Kind = PistolReload.Kind.TACTICAL
var _reload_duration: float = 1.0
var _base_position: Vector3 = Vector3.ZERO
var _base_rotation: Vector3 = Vector3.ZERO
var _kick: float = 0.0
var _kick_tilt: Vector2 = Vector2.ZERO


func _init() -> void:
	_view_space = Node3D.new()
	_view_space.name = &"ViewSpace"
	add_child(_view_space)
	_model = Node3D.new()
	_view_space.add_child(_model)
	_viewmodel = PistolViewmodel.new()
	_viewmodel.casing_space = _view_space
	_model.add_child(_viewmodel)
	_arms = FppArms.new()
	_view_space.add_child(_arms)
	_add_flash()


func _ready() -> void:
	rounds = magazine_size
	_camera = get_parent() as Camera3D
	_base_position = hip_position
	_base_rotation = hip_rotation_deg * (PI / 180.0)
	_model.scale = Vector3.ONE * model_scale
	_update_view(0.0, true)


func _process(delta: float) -> void:
	_cooldown -= delta
	if is_reloading and auto_reload:
		set_reload_progress(reload_progress + delta / _reload_duration)
	_update_view(delta, false)


func get_viewmodel() -> PistolViewmodel:
	return _viewmodel


func get_arms() -> FppArms:
	return _arms


func get_view_space() -> Node3D:
	return _view_space


func get_reload_kind() -> PistolReload.Kind:
	return _reload_kind


## Strzał (zamek, łuska, kopnięcie, błysk); false = brak naboju, przeładowanie albo jeszcze trwa cykl.
func fire() -> bool:
	if is_reloading or _cooldown > 0.0 or rounds <= 0:
		return false
	rounds -= 1
	_cooldown = fire_interval
	_viewmodel.on_fired(fire_interval, rounds == 0)
	_viewmodel.eject_casing(_view_space)
	_kick = 0.03 if not is_aiming else 0.018
	_kick_tilt = Vector2(randf_range(-0.03, 0.03), randf_range(-0.02, 0.02))
	_flash_time = 0.04
	_flash.visible = true
	_flash.rotation.z = randf() * TAU
	Fx.play_sound(Fx.RIFLE_SHOT, -8.0, 0.08)
	return true


## Naboje w magazynku (np. 1 przed pokazem zaczepu zamka). Bez naboi zamek zostaje tam, gdzie jest.
func set_rounds(count: int) -> void:
	rounds = clampi(count, 0, magazine_size)


func set_aiming(aiming: bool) -> void:
	is_aiming = aiming and not is_reloading


## Wciśnięty spust (tylko wygląd: spust się cofa).
func set_trigger_held(held: bool) -> void:
	_trigger_held = held


## Przeładowanie: z pustego (z zamkiem), gdy magazynek pusty albo zamek na zaczepie.
func start_reload(force_kind: int = -1) -> void:
	if is_reloading:
		return
	var empty: bool = rounds == 0 or _viewmodel.slide_locked
	if force_kind >= 0:
		empty = force_kind == PistolReload.Kind.EMPTY
	_reload_kind = PistolReload.Kind.EMPTY if empty else PistolReload.Kind.TACTICAL
	_reload_duration = reload_time * (reload_empty_mult if empty else 1.0)
	is_reloading = true
	is_aiming = false
	reload_progress = 0.0


## Postęp przeładowania 0..1 (≥ 1 kończy: pełny magazynek).
func set_reload_progress(progress: float) -> void:
	if not is_reloading:
		return
	reload_progress = clampf(progress, 0.0, 1.0)
	if progress >= 1.0:
		is_reloading = false
		reload_progress = 0.0
		rounds = magazine_size


func get_reload_duration() -> float:
	return _reload_duration


func _update_view(delta: float, snap: bool) -> void:
	var w: float = 1.0 if snap else 1.0 - exp(-14.0 * delta)
	var target: Vector3 = ads_position if is_aiming else hip_position
	var target_rotation: Vector3 = Vector3.ZERO if is_aiming else hip_rotation_deg * (PI / 180.0)
	_base_position = _base_position.lerp(target, w)
	_base_rotation = _base_rotation.lerp(target_rotation, w)
	if viewmodel_fov > 0.0 and _camera != null:
		var k: float = tan(deg_to_rad(_camera.fov) * 0.5) / tan(deg_to_rad(viewmodel_fov) * 0.5)
		_view_space.scale = Vector3(k, k, 1.0)
	else:
		_view_space.scale = Vector3.ONE
	_kick = lerpf(_kick, 0.0, 1.0 - exp(-16.0 * delta))
	_kick_tilt = _kick_tilt.lerp(Vector2.ZERO, 1.0 - exp(-12.0 * delta))
	_flash_time -= delta
	if _flash_time <= 0.0:
		_flash.visible = false
	_model.position = _base_position + Vector3(0.0, 0.0, _kick)
	_model.rotation = _base_rotation + Vector3(_kick * 3.0, _kick_tilt.y, _kick_tilt.x)
	_viewmodel.animate(delta, rounds, _trigger_held, reload_progress if is_reloading else -1.0, _reload_kind)
	if is_inside_tree():
		_viewmodel.drive_arms(_arms, _view_space, delta)


func _add_flash() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = Fx.get_flash_texture()
	mat.albedo_color = Color(1.0, 0.75, 0.35)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.16)
	quad.material = mat
	_flash = MeshInstance3D.new()
	_flash.mesh = quad
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	_viewmodel.get_muzzle().add_child(_flash)
