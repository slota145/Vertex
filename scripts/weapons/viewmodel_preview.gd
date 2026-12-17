class_name ViewmodelPreview
extends Node3D
## Samodzielny podgląd broni długiej w dłoni (DM-5 / SR-9) BEZ rozgrywki: bez `WeaponData`, slotów gracza,
## obrażeń i amunicji z `Inventory`. Węzeł wiesza się pod kamerą (jak broń gracza) i ma własną przestrzeń widoku
## `_view_space` z osobnym FOV broni (skala x/y = tan(fov kamery/2) / tan(fov broni/2), jak w `HitscanWeapon`),
## w niej model (`_model`: pozycja biodro/celowanie, odrzut) z `LongGunViewmodel` i ramiona `FppArms`.
## API: `fire()`, `set_rounds()`, `start_reload()` (postęp sam rośnie) albo `set_reload_progress()` (ręcznie),
## `set_aiming()`. Przy celowaniu oko trafia za okular lunety (`ads_position` = -`sight_eye`), FOV broni maleje
## do `ads_viewmodel_fov` (okular wypełnia ekran), FOV kamery do `ads_fov_mult` × bazowy (powiększenie), a po
## dojściu do celowania model pokazuje maskę lunety. Używa go `tools/capture/long_guns.gd` i test modeli.
##
## Podłączenie do rozgrywki (`HitscanWeapon`) wymagałoby:
## - `WeaponData` dla DM-5/SR-9 (`resources/weapons/`), `kind` (&"dmr"/&"sniper") i slotów w `Player.get_weapons()`;
## - w `HitscanWeapon._build_model()` gałęzi tworzącej `DmrViewmodel`/`SniperViewmodel` (z `casing_space =
##   _view_space`), w `_update_viewmodel()`: `aiming = is_aiming`, `ads_amount` (dojście do celowania, dziś
##   jest tylko `_base_position`), `animate(delta, _magazine_display_ratio(), spust, reload_progress, empty)`
##   i `drive_arms()`; w `_fire()`: `on_fired(_cooldown, ammo_in_magazine == 0)` (łuski wyrzuca model sam, bez
##   `eject_casing()`), blokada strzału przy `is_busy()` (zamek SR-9 w ruchu), a `_reload_kind`/czas przeładowania
##   z `wants_empty_reload()`; przy `is_scoped()` ukryć ręce (model chowa się sam);
## - celowania przez lunetę: zmiennego FOV broni przy celowaniu (`get_ads_viewmodel_fov()`; dziś `viewmodel_fov`
##   jest stały), `ads_position` = `get_ads_position()` (oko jest 6–6,5 cm za okularem, więc kamera gracza musi
##   mieć `near` ≤ 0,05 — ma dokładnie 0,05) i `data.ads_fov_mult` = `get_ads_fov_mult()`;
## - odrzutu modelu `get_kick()`/`get_kick_recovery()` zamiast `data.viewmodel_kick` i stałego wygasania 16/s.

enum Gun { DM5, SR9 }

@export var gun: Gun = Gun.DM5
## Kadr: wartości z modelu broni (`get_hip_position()` itd.), chyba że `use_gun_framing = false`.
@export var use_gun_framing: bool = true
@export var hip_position: Vector3 = Vector3(0.15, -0.15, -0.38)
## Obrót modelu przy biodrze (stopnie; y > 0 kieruje lufę w stronę środka ekranu).
@export var hip_rotation_deg: Vector3 = Vector3.ZERO
## Pozycja przy celowaniu: y = -`sight_eye.y` (oko na osi lunety), z = -`sight_eye.z` (oko za okularem).
@export var ads_position: Vector3 = Vector3(0.0, -0.08, -0.13)
## Osobny pionowy FOV broni (0 = jak kamera) i FOV broni przy pełnym celowaniu (0 = bez zmiany).
@export var viewmodel_fov: float = 55.0
@export var ads_viewmodel_fov: float = 0.0
## Powiększenie lunety: FOV kamery × ten mnożnik przy pełnym celowaniu (1 = bez zmiany).
@export var ads_fov_mult: float = 1.0
## Czy podgląd zmienia FOV kamery przy celowaniu.
@export var zoom_camera: bool = true
@export var model_scale: float = 1.0
## Broń bez danych: magazynek, odstęp strzałów, czas przeładowania i jego mnożnik z pustego.
@export var magazine_size: int = 10
@export var fire_interval: float = 0.3
@export var reload_time: float = 2.2
@export var reload_empty_mult: float = 1.35
## Kamera (FOV i powiększenie); bez niej = rodzic, jeśli to kamera.
@export var camera: Camera3D

var rounds: int = 0
var is_aiming: bool = false
var is_reloading: bool = false
## 0..1 w trakcie przeładowania.
var reload_progress: float = 0.0

var _view_space: Node3D
var _model: Node3D
var _viewmodel: LongGunViewmodel
var _arms: FppArms
var _flash: MeshInstance3D
var _flash_time: float = 0.0
var _cooldown: float = 0.0
var _reload_empty: bool = false
var _reload_manual: bool = false
var _ads_blend: float = 0.0
var _kick: float = 0.0
var _base_fov: float = 0.0
var _trigger_time: float = 0.0


func _ready() -> void:
	if camera == null:
		camera = get_parent() as Camera3D
	if camera != null:
		_base_fov = camera.fov
	_build()
	rounds = magazine_size


func _process(delta: float) -> void:
	_cooldown -= delta
	_trigger_time -= delta
	if is_reloading and not _reload_manual:
		reload_progress += delta / _reload_duration()
		if reload_progress >= 1.0:
			_finish_reload()
	_update(delta)


func get_viewmodel() -> LongGunViewmodel:
	return _viewmodel


func get_arms() -> FppArms:
	return _arms


## Przestrzeń widoku (rodzic modelu i ramion, w niej lecą łuski).
func get_view_space() -> Node3D:
	return _view_space


## Dojście do pozycji celowania 0..1.
func get_ads_blend() -> float:
	return _ads_blend


## Strzał (bez trafień): zwraca false, gdy nie da się strzelić (brak naboi, przeładowanie, zamek w ruchu).
func fire() -> bool:
	if rounds <= 0 or _cooldown > 0.0 or is_reloading or _viewmodel.is_busy():
		return false
	rounds -= 1
	_cooldown = fire_interval
	_trigger_time = 0.08
	_viewmodel.on_fired(fire_interval, rounds == 0)
	_kick += _viewmodel.get_kick()
	_flash_time = 0.045
	_flash.visible = true
	_flash.rotation.z = randf() * TAU
	if is_inside_tree():
		Fx.play_sound(Fx.SHOTGUN_SHOT if gun == Gun.SR9 else Fx.RIFLE_SHOT, 1.0, 0.04)
	return true


## Naboje w magazynku (bez przeładowania; zamek na zaczepie / łuska w komorze same się obsłużą).
func set_rounds(count: int) -> void:
	rounds = clampi(count, 0, magazine_size)


func set_aiming(on: bool) -> void:
	is_aiming = on


## Przeładowanie w czasie `reload_time` (z pustego × `reload_empty_mult`).
func start_reload() -> bool:
	if is_reloading or (rounds >= magazine_size and not _viewmodel.wants_empty_reload(rounds)):
		return false
	is_reloading = true
	_reload_manual = false
	_reload_empty = _viewmodel.wants_empty_reload(rounds)
	reload_progress = 0.0
	return true


## Ręczny postęp przeładowania (zrzuty, testy); `progress` < 0 kończy bez dokładania naboi, >= 1 kończy z nimi.
func set_reload_progress(progress: float, empty: bool) -> void:
	if progress < 0.0:
		is_reloading = false
		reload_progress = 0.0
		return
	if not is_reloading:
		_reload_empty = empty
	is_reloading = true
	_reload_manual = true
	reload_progress = minf(progress, 1.0)
	if progress >= 1.0:
		_finish_reload()


func is_empty_reload() -> bool:
	return _reload_empty


func _reload_duration() -> float:
	return reload_time * (reload_empty_mult if _reload_empty else 1.0)


func _finish_reload() -> void:
	is_reloading = false
	reload_progress = 0.0
	rounds = magazine_size


func _build() -> void:
	_view_space = Node3D.new()
	_view_space.name = &"ViewSpace"
	add_child(_view_space)
	_model = Node3D.new()
	_model.name = &"Model"
	_model.scale = Vector3.ONE * model_scale
	_view_space.add_child(_model)
	_viewmodel = SniperViewmodel.new() if gun == Gun.SR9 else DmrViewmodel.new()
	_viewmodel.casing_space = _view_space
	_model.add_child(_viewmodel)
	if use_gun_framing:
		hip_position = _viewmodel.get_hip_position()
		hip_rotation_deg = _viewmodel.get_hip_rotation_deg()
		ads_position = _viewmodel.get_ads_position()
		viewmodel_fov = _viewmodel.get_viewmodel_fov()
		ads_viewmodel_fov = _viewmodel.get_ads_viewmodel_fov()
		ads_fov_mult = _viewmodel.get_ads_fov_mult()
		magazine_size = 5 if gun == Gun.SR9 else 10
		fire_interval = 1.2 if gun == Gun.SR9 else 0.3
		reload_time = 2.8 if gun == Gun.SR9 else 2.2
	_model.position = hip_position
	_model.rotation = hip_rotation_deg * (PI / 180.0)
	_arms = FppArms.new()
	_view_space.add_child(_arms)
	_add_flash()


func _add_flash() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = Fx.get_flash_texture()
	mat.albedo_color = Color(1.0, 0.75, 0.35)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.34, 0.34) if gun == Gun.SR9 else Vector2(0.28, 0.28)
	quad.material = mat
	_flash = MeshInstance3D.new()
	_flash.mesh = quad
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	_viewmodel.get_muzzle().add_child(_flash)


func _update(delta: float) -> void:
	_flash_time -= delta
	if _flash_time <= 0.0:
		_flash.visible = false
	var aim: bool = is_aiming and not is_reloading
	_ads_blend = lerpf(_ads_blend, 1.0 if aim else 0.0, 1.0 - exp(-14.0 * delta))
	if absf(_ads_blend - (1.0 if aim else 0.0)) < 0.002:
		_ads_blend = 1.0 if aim else 0.0
	_kick = lerpf(_kick, 0.0, 1.0 - exp(-_viewmodel.get_kick_recovery() * delta))
	var vm_fov: float = viewmodel_fov
	if ads_viewmodel_fov > 0.0:
		vm_fov = lerpf(viewmodel_fov, ads_viewmodel_fov, _ads_blend)
	if camera != null:
		if zoom_camera and _base_fov > 0.0:
			camera.fov = lerpf(_base_fov, _base_fov * ads_fov_mult, _ads_blend)
		if vm_fov > 0.0:
			var k: float = tan(deg_to_rad(camera.fov) * 0.5) / tan(deg_to_rad(vm_fov) * 0.5)
			_view_space.scale = Vector3(k, k, 1.0)
	var kick_mult: float = 0.4 if aim else 1.0
	_model.position = hip_position.lerp(ads_position, _ads_blend) + Vector3(0.0, 0.0, _kick * kick_mult)
	_model.rotation = hip_rotation_deg * (PI / 180.0) * (1.0 - _ads_blend) + Vector3(_kick * 2.2 * kick_mult, 0.0, 0.0)
	_viewmodel.aiming = aim
	_viewmodel.ads_amount = _ads_blend
	var ratio: float = float(rounds) / float(maxi(1, magazine_size))
	var track: ReloadTrack = _viewmodel.get_reload_track(_reload_empty)
	var new_at: float = track.event_time(&"mag_new")
	if is_reloading and new_at >= 0.0 and reload_progress >= new_at:
		ratio = 1.0
	_viewmodel.animate(delta, ratio, _trigger_time > 0.0, reload_progress if is_reloading else -1.0, _reload_empty)
	# Widok przez lunetę: model jest ukryty, ręce też (inaczej lewa dłoń wchodzi w otwór okularu).
	_arms.visible = not _viewmodel.is_scoped()
	if is_inside_tree():
		_viewmodel.drive_arms(_arms, _view_space, delta)
