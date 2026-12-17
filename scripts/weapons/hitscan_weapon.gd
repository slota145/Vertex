class_name HitscanWeapon
extends Weapon
## Broń z natychmiastowym trafieniem (bez lecącego pocisku), przyczepiona do kamery gracza.
## Obsługuje ogień, amunicję, przeładowanie, celowanie (ADS), rozrzut i odrzut.
## Karabin (`kind` &"rifle") i strzelba (&"shotgun": śrut `pellets`, spadek obrażeń z odległością,
## przeładowanie po jednym naboju, odrzut gracza w powietrzu). Zapas amunicji wg `WeaponData.ammo_type`.
## Karabin w dłoni to model z Blendera z ruchomymi częściami (`RifleViewmodel`); strzelba jest na razie z brył.

signal fired
signal ammo_changed(in_magazine: int, reserve: int)
## Szybka ręka: zabicie dopełniło magazynek.
signal quick_reloaded

## Świat + strefy trafień wrogów.
const SHOT_MASK: int = 1 | 8
const COLOR_GRAPHITE := Color(0.13, 0.14, 0.15)
const COLOR_DARK := Color(0.07, 0.07, 0.08)
const COLOR_ORANGE := Color(1.0, 0.5, 0.12)
const COLOR_TRACER := Color(1.0, 0.72, 0.35)
const COLOR_METAL_SPARK := Color(1.0, 0.62, 0.2)
const COLOR_DUST := Color(0.75, 0.72, 0.68)
const COLOR_SHELL := Color(0.75, 0.16, 0.12)
## Najwyżej tyle dziur po śrucie na strzał (budżet naklejek).
const MAX_HOLES_PER_SHOT: int = 4
## Szybka ręka: mnożnik obrażeń ostatnich naboi w magazynku.
const QUICK_HAND_DAMAGE_MULT: float = 2.0
## Przebijające pociski: ile razy kula przechodzi dalej i jaka osłona jest „cienka” (m).
const PIERCE_MAX: int = 2
const PIERCE_WALL_THICKNESS: float = 0.45
## Rykoszet: obrażenia odbitej kuli i jej kolor.
const RICOCHET_DAMAGE_MULT: float = 0.7
const COLOR_RICOCHET := Color(1.0, 0.92, 0.55)

@export var data: WeaponData
## Rodzaj broni dla modułów i wygląd modelu: &"rifle" albo &"shotgun".
@export var kind: StringName = &"rifle"
@export var hip_position: Vector3 = Vector3(0.17, -0.17, -0.36)
## Pozycja przy celowaniu: kropka kolimatora (y = 0.1 w modelu) ląduje na środku ekranu.
@export var ads_position: Vector3 = Vector3(0.0, -0.075, -0.3)
@export var model_scale: float = 0.75
## Obrót modelu przy biodrze (stopnie; y > 0 kieruje lufę w stronę środka ekranu).
@export var hip_rotation_deg: Vector3 = Vector3.ZERO
## Osobny pionowy FOV broni w dłoni (0 = jak kamera): model nie rozciąga się przy szerokim
## i zmiennym FOV kamery (prędkość, celowanie). Skala x/y przestrzeni modelu = tan(fov/2) / tan(vm/2).
@export var viewmodel_fov: float = 0.0

var ammo_in_magazine: int = 0
## Zapas amunicji poza magazynkiem: trzyma go `Inventory` (zapisywany, kupowany u handlarza).
var reserve_ammo: int:
	get:
		return Inventory.get_reserve(_ammo_type())
	set(value):
		Inventory.set_reserve(_ammo_type(), value)
var current_spread_deg: float = 0.0
var is_reloading: bool = false
## 0..1 w trakcie przeładowania.
var reload_progress: float = 0.0

var _base_data: WeaponData
var _cooldown: float = 0.0
var _reload_left: float = 0.0
## Czas bieżącego przeładowania i jego rodzaj (z pustego = dłuższe, z zamkiem).
var _reload_duration: float = 1.0
var _reload_kind: RifleReload.Kind = RifleReload.Kind.TACTICAL
var _base_position: Vector3 = Vector3.ZERO
var _base_rotation: Vector3 = Vector3.ZERO
var _kick: float = 0.0
## Przechył i odchylenie modelu przy strzale (losowe, wygasają jak `_kick`).
var _kick_tilt: Vector2 = Vector2.ZERO
var _sway: Vector2 = Vector2.ZERO
var _bob_time: float = 0.0
var _flash_time: float = 0.0
## Przestrzeń modelu ze skalą osobnego FOV (`viewmodel_fov`), rodzic `_model`.
var _view_space: Node3D
var _model: Node3D
## Karabin: model z ruchomymi częściami (zamek, pokrywa, spust, magazynek).
var _viewmodel: RifleViewmodel
## Ręce w rękawicach trzymające karabin (IK w przestrzeni `_view_space`).
var _arms: FppArms
var _muzzle: Node3D
var _ejector: Node3D
var _flash: MeshInstance3D
var _flash_light: OmniLight3D
var _pump_node: Node3D
var _pump_time: float = 0.0
## Stan bieżącego strzału: dziury po kulach i czy rykoszet już był (jeden na strzał).
var _shot_holes: int = 0
var _shot_ricochet_done: bool = false


func _process(delta: float) -> void:
	if _model == null:
		return
	_update_viewmodel(delta * get_time_mult())


func setup(player: Player, camera: Camera3D) -> void:
	super.setup(player, camera)
	if data == null:
		var path: String = "res://resources/weapons/shotgun_sg12.tres" if kind == &"shotgun" \
				else "res://resources/weapons/rifle_ar7.tres"
		data = load(path) as WeaponData
	_base_data = data
	ammo_in_magazine = data.magazine_size
	current_spread_deg = data.base_spread_deg
	_base_position = hip_position
	_build_model()


## Wywoływane z pętli fizyki gracza.
func tick(delta: float) -> void:
	_cooldown -= delta
	is_aiming = Input.is_action_pressed("aim") and not is_reloading
	current_spread_deg = move_toward(current_spread_deg, data.base_spread_deg, data.spread_recovery_deg * delta)

	if is_reloading:
		# Strzelba: strzał przerywa ładowanie po jednym naboju.
		if data.reload_per_round and ammo_in_magazine > 0 and Input.is_action_just_pressed("fire"):
			_stop_reload()
		else:
			_reload_left -= delta
			reload_progress = 1.0 - _reload_left / _reload_duration
			if _reload_left <= 0.0:
				_finish_reload()
			return

	if Input.is_action_just_pressed("reload"):
		start_reload()
		return

	var wants_fire: bool = Input.is_action_pressed("fire") if data.automatic else Input.is_action_just_pressed("fire")
	if wants_fire and _cooldown <= 0.0:
		if ammo_in_magazine > 0:
			_fire()
		elif Input.is_action_just_pressed("fire"):
			Fx.play_sound(Fx.DRY_FIRE, -6.0)
			start_reload()


func equip() -> void:
	super.equip()
	# Broń wjeżdża od dołu ekranu.
	_base_position = hip_position + Vector3(0.0, -0.35, 0.1)


func unequip() -> void:
	super.unequip()
	is_reloading = false
	reload_progress = 0.0
	if _viewmodel != null:
		_viewmodel.clear_casings()


## Model karabinu z ruchomymi częściami (null dla strzelby).
func get_viewmodel() -> RifleViewmodel:
	return _viewmodel


## Ręce trzymające karabin (null dla strzelby).
func get_arms() -> FppArms:
	return _arms


func get_display_name() -> String:
	return data.display_name


func get_kind() -> StringName:
	return kind


func get_reserve_cap() -> int:
	return Inventory.get_reserve_cap(_ammo_type())


func apply_mods(mods: Array[ModItem]) -> void:
	data = ModGenerator.apply_mods(_base_data, mods) as WeaponData
	ammo_in_magazine = mini(ammo_in_magazine, data.magazine_size)
	ammo_changed.emit(ammo_in_magazine, reserve_ammo)


func get_fov_mult() -> float:
	return data.ads_fov_mult if is_aiming else 1.0


func get_sensitivity_mult() -> float:
	return data.ads_sensitivity_mult if is_aiming else 1.0


func get_spread_deg() -> float:
	return current_spread_deg * (data.ads_spread_mult if is_aiming else 1.0)


func start_reload() -> void:
	if is_reloading or ammo_in_magazine >= data.magazine_size or reserve_ammo <= 0:
		return
	is_reloading = true
	var empty: bool = not data.reload_per_round and (ammo_in_magazine == 0
			or (_viewmodel != null and _viewmodel.bolt_locked))
	_reload_kind = RifleReload.Kind.EMPTY if empty else RifleReload.Kind.TACTICAL
	_reload_duration = data.reload_time * (data.reload_empty_mult if empty else 1.0)
	_reload_left = _reload_duration
	reload_progress = 0.0
	# Karabin z modelem gra dźwięki zdarzeń przeładowania (magazynek, zamek) sam.
	if not data.reload_per_round and _viewmodel == null:
		Fx.play_sound(Fx.RELOAD, -4.0, 0.02)


## Czas trwania bieżącego (albo ostatniego) przeładowania w sekundach.
func get_reload_duration() -> float:
	return _reload_duration


## Bieżące przeładowanie jest z pustego magazynka (z zamkiem).
func is_empty_reload() -> bool:
	return is_reloading and _reload_kind == RifleReload.Kind.EMPTY


func _finish_reload() -> void:
	if data.reload_per_round:
		# Jeden nabój; ładowanie trwa dalej, dopóki jest miejsce i zapas.
		ammo_in_magazine += 1
		reserve_ammo -= 1
		Fx.play_sound(Fx.SHELL_INSERT, -6.0, 0.08)
		ammo_changed.emit(ammo_in_magazine, reserve_ammo)
		if ammo_in_magazine < data.magazine_size and reserve_ammo > 0:
			_reload_left = _reload_duration
			reload_progress = 0.0
			return
		_stop_reload()
		return
	var needed: int = data.magazine_size - ammo_in_magazine
	var taken: int = mini(needed, reserve_ammo)
	ammo_in_magazine += taken
	reserve_ammo -= taken
	_stop_reload()
	ammo_changed.emit(ammo_in_magazine, reserve_ammo)


func _stop_reload() -> void:
	is_reloading = false
	reload_progress = 0.0


func _ammo_type() -> StringName:
	return data.ammo_type if data != null else &"rifle"


func _fire() -> void:
	# Szybka ręka (poz. 2+): ostatnie naboje w magazynku biją mocniej.
	var damage_mult: float = QUICK_HAND_DAMAGE_MULT if ammo_in_magazine <= roundi(
			Inventory.get_skill_value(&"gun_quick_hand")) else 1.0
	# Oszczędny magazynek: część strzałów nie zużywa naboju.
	if randf() >= Inventory.get_skill_value(&"gun_thrifty"):
		ammo_in_magazine -= 1
	_cooldown = 60.0 / data.fire_rate_rpm
	if _viewmodel != null:
		_viewmodel.on_fired(_cooldown, ammo_in_magazine == 0)

	var from: Vector3 = _camera.global_position
	var forward: Vector3 = -_camera.global_basis.z
	var pellets: int = maxi(1, data.pellets)
	var best: HitResult
	_shot_holes = 0
	_shot_ricochet_done = false
	# Śrut: jedna zbiorcza liczba obrażeń zamiast kilkunastu.
	if pellets > 1:
		Fx.begin_number_batch()
	for i: int in pellets:
		var dir: Vector3 = Fx.random_in_cone(forward, deg_to_rad(get_spread_deg()))
		best = _better_hit(best, _trace(from, dir, damage_mult, pellets))
	if pellets > 1:
		Fx.end_number_batch()
	if best != null:
		_on_hit_confirmed(best)

	if kind == &"shotgun":
		Fx.play_sound(Fx.SHOTGUN_SHOT, -1.0, 0.06)
		get_tree().create_timer(0.32, false).timeout.connect(_pump)
	else:
		if _viewmodel != null:
			_viewmodel.eject_casing(_view_space)
		else:
			Fx.casing(_ejector.global_position, _camera.global_basis)
		Fx.play_sound(Fx.RIFLE_SHOT, -3.0, 0.07)
	_show_muzzle_flash()
	# Odrzut śrutu w powietrzu pcha gracza do tyłu (przedłużenie lotu, hamowanie przed krawędzią).
	if data.air_knockback > 0.0 and not _player.is_on_floor():
		_player.velocity -= forward * data.air_knockback

	current_spread_deg = minf(data.max_spread_deg, current_spread_deg + data.spread_per_shot_deg)
	var recoil_mult: float = data.ads_recoil_mult if is_aiming else 1.0
	_player.apply_recoil(data.recoil_pitch_deg * recoil_mult * randf_range(0.85, 1.15),
			data.recoil_yaw_deg * recoil_mult * randf_range(-1.0, 1.0), data.recoil_recovery)
	_player.add_trauma(data.shake_per_shot * (0.5 if is_aiming else 1.0))
	var kick_mult: float = 0.6 if is_aiming else 1.0
	_kick += data.viewmodel_kick * kick_mult
	_kick_tilt += Vector2(randf_range(-1.0, 1.0), randf_range(-0.5, 1.0)) * data.viewmodel_kick * 0.5 * kick_mult
	fired.emit()
	ammo_changed.emit(ammo_in_magazine, reserve_ammo)


## Strzał ultimate Znakowanie celów: kula prosto w oznaczoną część (bez zużycia naboju i bez rozrzutu),
## obrażenia całego strzału (wszystkie śruciny) × `damage_mult`.
func mark_shot(part: EnemyPart, damage_mult: float, interval: float) -> HitResult:
	var point: Vector3 = part.global_position
	var from: Vector3 = _muzzle.global_position
	var dir: Vector3 = (point - from).normalized()
	var damage: float = data.damage * maxi(1, data.pellets) * damage_mult
	var result: HitResult = part.apply_hit(damage, point, -dir, dir, data.impact_force)
	Fx.tracer(from, point, COLOR_RICOCHET, 0.014, 0.1)
	Fx.sparks(point, -dir, COLOR_METAL_SPARK, 16, 8.0)
	Fx.play_sound(Fx.SHOTGUN_SHOT if kind == &"shotgun" else Fx.RIFLE_SHOT, -3.0, 0.1)
	_show_muzzle_flash()
	if _viewmodel != null:
		_viewmodel.on_fired(interval, false)
	_kick += data.viewmodel_kick * 0.5
	_player.add_trauma(data.shake_per_shot)
	_on_hit_confirmed(result)
	return result


## Szybka ręka: zabicie od razu dopełnia magazynek z zapasu (bez animacji przeładowania).
func _quick_reload() -> void:
	var taken: int = mini(data.magazine_size - ammo_in_magazine, reserve_ammo)
	if taken <= 0:
		return
	if is_reloading:
		_stop_reload()
	ammo_in_magazine += taken
	reserve_ammo -= taken
	Fx.play_sound(Fx.SHELL_INSERT if data.reload_per_round else Fx.RELOAD, -8.0, 0.05)
	quick_reloaded.emit()
	ammo_changed.emit(ammo_in_magazine, reserve_ammo)


## Zmysł łowcy: zasięg podświetlania wrogów (0 = wyłączone, działa tylko przy celowaniu).
func get_hunter_sense_range() -> float:
	return Inventory.get_skill_value(&"gun_hunter_sense") if is_aiming and visible else 0.0


## Lot jednej kuli (albo śruciny): trafienia, przebicia (perk Przebijające pociski) i rykoszet.
## Zwraca najważniejsze trafienie (null = pudło).
func _trace(from: Vector3, dir: Vector3, damage_mult: float, pellets: int) -> HitResult:
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	var pierces: int = PIERCE_MAX if Inventory.get_skill_level(&"gun_piercing") > 0 else 0
	var retention: float = Inventory.get_skill_value(&"gun_piercing")
	var exclude: Array[RID] = [_player.get_rid()]
	var target: Vector3 = from + dir * data.max_range
	var start: Vector3 = from
	var end: Vector3 = target
	var tracer_from: Vector3 = _muzzle.global_position
	var best: HitResult
	for _step: int in PIERCE_MAX + 2:
		var query := PhysicsRayQueryParameters3D.create(start, target, SHOT_MASK, exclude)
		query.collide_with_areas = true
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			end = target
			break
		end = hit["position"] as Vector3
		var normal: Vector3 = hit["normal"] as Vector3
		var part := hit["collider"] as EnemyPart
		if part != null:
			var damage: float = data.damage * data.get_falloff_mult(from.distance_to(end)) * damage_mult
			var result: HitResult = part.apply_hit(damage, end, normal, dir, data.impact_force / pellets)
			Fx.sparks(end, normal, COLOR_METAL_SPARK, 16 if pellets == 1 else 5, 8.0)
			best = _better_hit(best, result)
			if pierces <= 0:
				break
			# Przebicie części: kula leci dalej, słabsza.
			pierces -= 1
			damage_mult *= retention
			exclude.append(part.get_rid())
			start = end
			continue
		Fx.sparks(end, normal, COLOR_DUST, 8 if pellets == 1 else 3, 5.0, 0.04, 0.3)
		_add_hole(end, normal)
		if pierces > 0:
			var exit: Vector3 = _wall_exit(space, end, dir)
			if exit.is_finite():
				# Cienka osłona: dziura po drugiej stronie i lot dalej.
				pierces -= 1
				damage_mult *= retention
				_add_hole(exit, dir)
				Fx.tracer(tracer_from, end, COLOR_TRACER, 0.01 if pellets == 1 else 0.006, 0.05)
				tracer_from = exit
				start = exit + dir * 0.02
				continue
		if not _shot_ricochet_done and Inventory.get_skill_level(&"gun_ricochet") > 0:
			best = _better_hit(best, _ricochet(space, end, normal, damage_mult, pellets))
		break
	Fx.tracer(tracer_from, end, COLOR_TRACER, 0.01 if pellets == 1 else 0.006, 0.05)
	return best


## Druga strona cienkiej przeszkody (do `PIERCE_WALL_THICKNESS`); INF = gruba ściana.
func _wall_exit(space: PhysicsDirectSpaceState3D, entry: Vector3, dir: Vector3) -> Vector3:
	var probe: Vector3 = entry + dir * PIERCE_WALL_THICKNESS
	var query := PhysicsRayQueryParameters3D.create(probe, entry - dir * 0.01, 1, [_player.get_rid()])
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return Vector3.INF
	var exit: Vector3 = hit["position"] as Vector3
	return exit if exit.distance_to(entry) > 0.005 else Vector3.INF


## Rykoszet: kula od ściany odbija się raz w najbliższego widocznego wroga w zasięgu perku.
func _ricochet(space: PhysicsDirectSpaceState3D, point: Vector3, normal: Vector3, damage_mult: float,
		pellets: int) -> HitResult:
	var reach: float = Inventory.get_skill_value(&"gun_ricochet")
	var origin: Vector3 = point + normal * 0.05
	var candidates: Array[Enemy] = []
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy != null and enemy.is_alive() and enemy.get_aim_point().distance_to(point) <= reach \
				and (enemy.get_aim_point() - point).dot(normal) > 0.0:
			candidates.append(enemy)
	candidates.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return a.get_aim_point().distance_squared_to(point) < b.get_aim_point().distance_squared_to(point))
	for enemy: Enemy in candidates.slice(0, 4):
		var aim: Vector3 = enemy.get_aim_point()
		var bounce: Vector3 = (aim - origin).normalized()
		var query := PhysicsRayQueryParameters3D.create(origin, aim + bounce, SHOT_MASK, [_player.get_rid()])
		query.collide_with_areas = true
		var hit: Dictionary = space.intersect_ray(query)
		var part := hit.get("collider") as EnemyPart
		if part == null or part.get_enemy() != enemy:
			continue
		_shot_ricochet_done = true
		var end: Vector3 = hit["position"] as Vector3
		Fx.tracer(origin, end, COLOR_RICOCHET, 0.012, 0.12)
		Fx.sparks(point, normal, COLOR_RICOCHET, 10, 7.0, 0.04, 0.25)
		Fx.sparks(end, -bounce, COLOR_METAL_SPARK, 12, 8.0)
		var damage: float = data.damage * damage_mult * RICOCHET_DAMAGE_MULT
		return part.apply_hit(damage, end, hit["normal"] as Vector3, bounce, data.impact_force / pellets)
	return null


func _add_hole(point: Vector3, normal: Vector3) -> void:
	if _shot_holes < MAX_HOLES_PER_SHOT:
		Fx.bullet_hole(point, normal)
		_shot_holes += 1


## Najważniejsze trafienie strzału (zabicie > krytyk > zwykłe) — jeden dźwięk i jeden znacznik.
func _better_hit(current: HitResult, candidate: HitResult) -> HitResult:
	if current == null:
		return candidate
	if candidate == null:
		return current
	if candidate.killed and not current.killed:
		return candidate
	if candidate.is_crit and not current.is_crit and not current.killed:
		return candidate
	return current


## Przeładowanie pompką po strzale: dźwięk, łuska i drgnięcie modelu.
func _pump() -> void:
	if not visible:
		return
	Fx.play_sound(Fx.SHOTGUN_PUMP, -6.0, 0.05)
	Fx.casing(_ejector.global_position, _camera.global_basis)
	_pump_time = 0.18


func _on_hit_confirmed(result: HitResult) -> void:
	if result.killed and Inventory.get_skill_level(&"gun_quick_hand") > 0:
		_quick_reload()
	if result.killed:
		Fx.play_sound(Fx.CRIT_PING, -2.0, 0.02)
		_player.add_trauma(0.3)
		Fx.hitstop(0.07, 0.05)
	elif result.is_crit:
		Fx.play_sound(Fx.CRIT_PING, -6.0, 0.04)
	else:
		Fx.play_sound(Fx.HIT_TICK, -8.0, 0.08)
	hit_landed.emit(result)


func _show_muzzle_flash() -> void:
	_flash_time = 0.04
	_flash.visible = true
	_flash.rotation.z = randf() * TAU
	var s: float = randf_range(0.8, 1.25)
	_flash.scale = Vector3(s, s, s)
	_flash_light.light_energy = 3.5


func _update_viewmodel(delta: float) -> void:
	_flash_time -= delta
	if _flash_time <= 0.0:
		_flash.visible = false
		_flash_light.light_energy = 0.0

	_kick = lerpf(_kick, 0.0, 1.0 - exp(-16.0 * delta))
	_kick_tilt = _kick_tilt.lerp(Vector2.ZERO, 1.0 - exp(-12.0 * delta))
	var target: Vector3 = ads_position if is_aiming else hip_position
	_base_position = _base_position.lerp(target, 1.0 - exp(-14.0 * delta))
	var target_rotation: Vector3 = Vector3.ZERO if is_aiming else hip_rotation_deg * (PI / 180.0)
	_base_rotation = _base_rotation.lerp(target_rotation, 1.0 - exp(-14.0 * delta))
	if viewmodel_fov > 0.0:
		var k: float = tan(deg_to_rad(_camera.fov) * 0.5) / tan(deg_to_rad(viewmodel_fov) * 0.5)
		_view_space.scale = Vector3(k, k, 1.0)

	var look: Vector2 = _player.consume_look_delta()
	var sway_strength: float = 0.25 if is_aiming else 1.0
	_sway = _sway.lerp((-look * 0.6).limit_length(0.06) * sway_strength, 1.0 - exp(-10.0 * delta))

	var bob := Vector3.ZERO
	var horizontal_speed: float = Vector2(_player.velocity.x, _player.velocity.z).length()
	if _player.is_on_floor() and horizontal_speed > 1.0:
		_bob_time += delta * horizontal_speed * 1.4
		var amount: float = 0.01 * (0.25 if is_aiming else 1.0)
		bob = Vector3(sin(_bob_time) * amount, -absf(cos(_bob_time)) * amount, 0.0)

	if _pump_node != null:
		_pump_time = maxf(0.0, _pump_time - delta)
		_pump_node.position.z = sin(_pump_time / 0.18 * PI) * 0.09
	# Karabin z modelem przechyla się w przeładowaniu sam (`RifleReload`); strzelba tylko się zanurza.
	var reload_dip: float = sin(reload_progress * PI) if is_reloading and _viewmodel == null else 0.0
	_model.position = _base_position + bob + Vector3(_sway.x, _sway.y - reload_dip * 0.08, _kick)
	_model.rotation = _base_rotation + Vector3(_kick * 2.2 - reload_dip * 0.6, _sway.x * 2.0 + _kick_tilt.y,
			-_sway.x * 1.5 + reload_dip * 0.5 + _kick_tilt.x)
	if _viewmodel != null:
		_viewmodel.carrier_velocity = _player.velocity
		_viewmodel.animate(delta, _magazine_display_ratio(), visible and Input.is_action_pressed("fire"),
				reload_progress if is_reloading else -1.0, _reload_kind)
		if _arms != null and is_inside_tree():
			_viewmodel.drive_arms(_arms, _view_space, delta)


## Pasek na magazynku: w trakcie przeładowania (po wsunięciu nowego) pokazuje to, co w nim będzie.
func _magazine_display_ratio() -> float:
	var rounds: int = ammo_in_magazine
	if is_reloading and reload_progress >= RifleReload.event_time(_reload_kind, &"mag_new"):
		rounds = mini(data.magazine_size, ammo_in_magazine + reserve_ammo)
	return float(rounds) / float(maxi(1, data.magazine_size))


func _build_model() -> void:
	_view_space = Node3D.new()
	add_child(_view_space)
	_model = Node3D.new()
	_model.scale = Vector3.ONE * model_scale
	_view_space.add_child(_model)
	var graphite: StandardMaterial3D = _mat(COLOR_GRAPHITE, 0.6)
	var dark: StandardMaterial3D = _mat(COLOR_DARK, 0.5)
	var orange: StandardMaterial3D = _mat(COLOR_ORANGE, 0.7)
	var core := StandardMaterial3D.new()
	core.albedo_color = COLOR_ORANGE
	core.emission_enabled = true
	core.emission = COLOR_ORANGE
	core.emission_energy_multiplier = 3.0

	if kind == &"shotgun":
		_build_shotgun(graphite, dark, orange, core)
		_add_flash()
		return
	_viewmodel = RifleViewmodel.new()
	_model.add_child(_viewmodel)
	_arms = FppArms.new()
	_view_space.add_child(_arms)
	_muzzle = _viewmodel.get_muzzle()
	_ejector = _viewmodel.get_ejector()
	_add_flash()


## Strzelba: krótka, gruba lufa nad rurą magazynka, pompka z pomarańczowym akcentem, muszka-kulka.
func _build_shotgun(graphite: Material, dark: Material, orange: Material, core: Material) -> void:
	_box(Vector3(0.085, 0.11, 0.36), Vector3(0, 0, -0.02), graphite)        # komora
	_box(Vector3(0.05, 0.05, 0.5), Vector3(0, 0.03, -0.42), dark)           # lufa
	_box(Vector3(0.04, 0.04, 0.42), Vector3(0, -0.03, -0.38), dark)         # rura magazynka
	_box(Vector3(0.06, 0.06, 0.05), Vector3(0, 0.03, -0.66), graphite)      # wylot
	_pump_node = Node3D.new()
	_pump_node.position = Vector3.ZERO
	_model.add_child(_pump_node)
	var pump := MeshInstance3D.new()
	var pump_mesh := BoxMesh.new()
	pump_mesh.size = Vector3(0.075, 0.065, 0.17)
	pump_mesh.material = graphite
	pump.mesh = pump_mesh
	pump.position = Vector3(0, -0.035, -0.36)
	pump.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pump_node.add_child(pump)
	var pump_stripe := MeshInstance3D.new()
	var stripe_mesh := BoxMesh.new()
	stripe_mesh.size = Vector3(0.077, 0.014, 0.1)
	stripe_mesh.material = orange
	pump_stripe.mesh = stripe_mesh
	pump_stripe.position = Vector3(0, -0.005, -0.36)
	pump_stripe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pump_node.add_child(pump_stripe)
	_box(Vector3(0.05, 0.12, 0.06), Vector3(0, -0.1, 0.1), dark, Vector3(-0.3, 0, 0))     # chwyt
	_box(Vector3(0.06, 0.09, 0.2), Vector3(0, -0.035, 0.27), graphite)      # kolba
	_box(Vector3(0.062, 0.016, 0.1), Vector3(0, -0.07, 0.3), orange)        # akcent kolby
	_box(Vector3(0.086, 0.028, 0.08), Vector3(0, -0.01, 0.06), core)        # rdzeń energii
	_box(Vector3(0.012, 0.012, 0.012), Vector3(0, 0.062, -0.64), core)      # muszka
	_box(Vector3(0.03, 0.012, 0.03), Vector3(0, 0.06, 0.1), dark)           # szczerbinka
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0, 0.03, -0.7)
	_model.add_child(_muzzle)
	_ejector = Node3D.new()
	_ejector.position = Vector3(0.06, 0.02, -0.02)
	_model.add_child(_ejector)


func _add_flash() -> void:
	var flash_mat := StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flash_mat.albedo_texture = Fx.get_flash_texture()
	flash_mat.albedo_color = Color(1.0, 0.75, 0.35)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.42, 0.42) if kind == &"shotgun" else Vector2(0.24, 0.24)
	quad.material = flash_mat
	_flash = MeshInstance3D.new()
	_flash.mesh = quad
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	_muzzle.add_child(_flash)

	_flash_light = OmniLight3D.new()
	_flash_light.light_color = Color(1.0, 0.65, 0.3)
	_flash_light.omni_range = 6.0
	_flash_light.light_energy = 0.0
	_muzzle.add_child(_flash_light)


func _box(size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.rotation = rot
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_model.add_child(node)


func _mat(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = 0.3
	return mat

