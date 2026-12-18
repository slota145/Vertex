class_name PsiAbilities
extends Node
## Psi-energia gracza i aktywne zdolności psioniki (tworzona w `Player._ready`, `Player.psi`).
## Zdolności siedzą w slotach `Inventory.ability_slots` (akcje `ability_1`, `ability_2`).
## Energia odnawia się po chwili od użycia i rośnie za zniszczone maszyny. Liczby: `resources/skills/psi.tres`.
## Telekineza i Bariera kinetyczna działają, dopóki przycisk jest trzymany (`HELD`): zużywają energię na sekundę,
## a puszczenie (albo brak energii, limit czasu) kończy je efektem (`release_active`): rzut / odesłanie pocisków.

signal ability_used(id: StringName)
signal ability_failed(id: StringName, reason: String)
## Koniec trzymanej zdolności (puszczenie przycisku, brak energii albo limit czasu).
signal ability_released(id: StringName)

const COLOR_PSI := Color(0.78, 0.5, 1.0)
const PUSH: StringName = &"psi_push"
const JUMP: StringName = &"psi_antigrav_jump"
const TELEKINESIS: StringName = &"psi_telekinesis"
const DECOY: StringName = &"psi_decoy"
const BARRIER: StringName = &"psi_barrier"
const BLACK_HOLE: StringName = &"psi_black_hole"
const HIJACK: StringName = &"psi_hijack"
const GRAVITY: StringName = &"psi_gravity_walk"
## Zdolności, które już działają (reszta aktywnych jest „wkrótce”).
const ABILITIES: Array[StringName] = [&"psi_push", &"psi_antigrav_jump", &"psi_telekinesis", &"psi_decoy", &"psi_barrier",
		&"psi_black_hole", &"psi_hijack", &"psi_gravity_walk"]
## Zdolności trzymane przyciskiem.
const HELD: Array[StringName] = [&"psi_telekinesis", &"psi_barrier"]
const ACTIONS: Array[StringName] = [&"ability_1", &"ability_2"]
const SHORT_NAMES: Dictionary = {&"psi_push": "PCHNIĘCIE", &"psi_antigrav_jump": "ANTYGRAWITACJA",
		&"psi_telekinesis": "TELEKINEZA", &"psi_decoy": "WABIK", &"psi_barrier": "BARIERA",
		&"psi_black_hole": "CZARNA DZIURA", &"psi_hijack": "PRZEJĘCIE", &"psi_gravity_walk": "GRAWITACJA"}
## Telekineza: rzut lekko w górę (łuk), żeby wróg nie szorował po dachu.
const TK_THROW_LIFT: float = 2.5
## Bariera: cel odsyłanego pocisku, gdy strzelec już nie żyje (najbliższy wróg w tym zasięgu).
const BARRIER_RETARGET_RANGE: float = 40.0
## Czarna dziura: odstęp od trafionej ściany, wysokość nad podłogą i jak daleko w dół jej szukać.
const BLACK_HOLE_WALL_GAP: float = 1.5
const BLACK_HOLE_HEIGHT: float = 3.0
const BLACK_HOLE_FLOOR_PROBE: float = 12.0

var energy: float = 0.0

var _player: Player
## id zdolności -> pozostałe odnowienie (s)
var _cooldowns: Dictionary = {}
var _regen_wait: float = 0.0
## Trzymana zdolność (&"" = brak), slot, który ją trzyma (-1 = użyta z kodu), czas trwania.
var _active: StringName = &""
var _active_slot: int = -1
var _active_time: float = 0.0
var _prev_pressed: Array[bool] = [false, false]
var _tk_target: Enemy
var _tk_heavy: bool = false
var _tether: MeshInstance3D
var _barrier: Node3D
var _barrier_material: StandardMaterial3D
## Złapane pociski: {"source": Enemy, "damage": float, "orb": Node3D}
var _caught: Array[Dictionary] = []
var _decoy: PsiDecoy
var _black_hole: PsiBlackHole
var _hijacked: Enemy
## Przejęcie: pod celownikiem jest tylko maszyna, której nie da się przejąć.
var _hijack_wrong: bool = false
## Zakrzywienie grawitacji: pozostały czas (s) i pełny czas działania.
var _gravity_left: float = 0.0
var _gravity_time: float = 0.0


func setup(player: Player) -> void:
	_player = player
	energy = get_data().max_energy
	EventBus.enemy_killed.connect(_on_enemy_killed)


func get_data() -> PsiData:
	return Inventory.get_psi_data()


## Wołane w pętli fizyki gracza: odnowienia, energia i przyciski zdolności.
func tick(delta: float) -> void:
	if DevCheats.infinite_psi:
		energy = get_data().max_energy
	for id: Variant in _cooldowns.keys():
		_cooldowns[id] = maxf(0.0, (_cooldowns[id] as float) - delta)
	_regen_wait -= delta
	if _gravity_left > 0.0:
		_gravity_left = maxf(0.0, _gravity_left - delta)
		if _gravity_left <= 0.0 or not _player.health.is_alive():
			_end_gravity()
	if _regen_wait <= 0.0 and _active == &"":
		energy = minf(get_data().max_energy, energy + get_data().regen_rate * delta)
	# Zbocze wciśnięcia liczone z `is_action_pressed` (dotyk i testy wciskają poza klatką fizyki).
	for slot: int in ACTIONS.size():
		var pressed: bool = Input.is_action_pressed(ACTIONS[slot])
		if pressed and not _prev_pressed[slot]:
			use_slot(slot)
		_prev_pressed[slot] = pressed
	if _active != &"":
		_update_active(delta)


func get_ratio() -> float:
	return energy / get_data().max_energy


## Czy gracz ma jakąkolwiek aktywną zdolność w slotach (HUD pokazuje wtedy pasek psi).
func has_abilities() -> bool:
	for slot: int in Inventory.ABILITY_SLOTS:
		if Inventory.get_ability(slot) != &"":
			return true
	return false


func reset() -> void:
	_cancel_active()
	_end_gravity()
	energy = get_data().max_energy
	_cooldowns.clear()
	_regen_wait = 0.0


## Trzymana zdolność (&"" = żadna).
func get_active() -> StringName:
	return _active


## Pozostały czas trzymanej zdolności 0..1.
func get_active_ratio() -> float:
	if _active == &"":
		return 0.0
	return clampf(1.0 - _active_time / _get_max_time(_active), 0.0, 1.0)


func get_telekinesis_target() -> Enemy:
	return _tk_target if _active == TELEKINESIS else null


func get_caught_count() -> int:
	return _caught.size()


func get_decoy() -> PsiDecoy:
	return _decoy if _decoy != null and is_instance_valid(_decoy) and _decoy.is_active() else null


func get_black_hole() -> PsiBlackHole:
	return _black_hole if _black_hole != null and is_instance_valid(_black_hole) else null


## Przejęta maszyna (null = żadna albo już wybuchła).
func get_hijacked() -> Enemy:
	return _hijacked if _hijacked != null and is_instance_valid(_hijacked) and _hijacked.is_hijacked() else null


## Zakrzywienie grawitacji działa: gracz przykleja się do ścian (`Player._update_wall_walk`).
func is_gravity_walk() -> bool:
	return _gravity_left > 0.0


func get_gravity_left() -> float:
	return _gravity_left


func get_gravity_ratio() -> float:
	return clampf(_gravity_left / _gravity_time, 0.0, 1.0) if _gravity_time > 0.0 else 0.0


func use_slot(slot: int) -> bool:
	var id: StringName = Inventory.get_ability(slot)
	if id == &"":
		ability_failed.emit(id, "pusty slot — przypisz zdolność w bazie (ROZWÓJ)")
		return false
	if not use(id):
		return false
	if _active == id:
		_active_slot = slot
	return true


func use(id: StringName) -> bool:
	var reason: String = get_block_reason(id)
	if reason != "":
		ability_failed.emit(id, reason)
		return false
	match id:
		PUSH:
			_push()
		JUMP:
			_antigrav_jump()
		TELEKINESIS:
			_start_telekinesis()
		DECOY:
			_place_decoy()
		BARRIER:
			_start_barrier()
		BLACK_HOLE:
			_place_black_hole()
		HIJACK:
			_start_hijack()
		GRAVITY:
			_start_gravity()
	energy -= get_cost(id)
	if HELD.has(id):
		_active = id
		_active_slot = -1
		_active_time = 0.0
	else:
		_cooldowns[id] = get_cooldown(id)
	_regen_wait = get_data().regen_delay
	ability_used.emit(id)
	return true


## Kończy trzymaną zdolność jej efektem (rzut, odesłanie pocisków) i włącza odnowienie.
func release_active() -> void:
	if _active == &"":
		return
	var id: StringName = _active
	_active = &""
	_active_slot = -1
	match id:
		TELEKINESIS:
			_throw()
		BARRIER:
			_release_barrier()
	_cooldowns[id] = get_cooldown(id)
	_regen_wait = get_data().regen_delay
	ability_released.emit(id)


## Bariera: czy strzał wroga z `from` do `to` trafia w aktywną półkulę z przodu. Złapany pocisk zawisa
## w barierze (wróci przy puszczeniu); zwraca punkt zatrzymania albo `Vector3.INF`.
func catch_shot(source: Enemy, from: Vector3, to: Vector3, damage: float) -> Vector3:
	if _active != BARRIER or _barrier == null or _caught.size() >= get_data().barrier_max_shots:
		return Vector3.INF
	var data: PsiData = get_data()
	var center: Vector3 = _player.camera.global_position
	if from.distance_to(center) <= data.barrier_radius:
		return Vector3.INF
	var length: float = from.distance_to(to)
	if length < 0.01:
		return Vector3.INF
	var dir: Vector3 = (to - from) / length
	var offset: Vector3 = from - center
	var b: float = offset.dot(dir)
	var disc: float = b * b - (offset.length_squared() - data.barrier_radius * data.barrier_radius)
	if disc < 0.0:
		return Vector3.INF
	var t: float = -b - sqrt(disc)
	if t < 0.0 or t > length + 0.3:
		return Vector3.INF
	var point: Vector3 = from + dir * t
	var forward: Vector3 = -_player.camera.global_basis.z
	if rad_to_deg(forward.angle_to(point - center)) > data.barrier_arc_deg * 0.5:
		return Vector3.INF
	var orb := _make_orb()
	_barrier.add_child(orb)
	orb.global_position = point
	_caught.append({"source": source, "damage": damage, "orb": orb})
	Fx.sparks(point, -dir, COLOR_PSI, 10, 5.0, 0.04, 0.3)
	Fx.play_sound(Fx.SHIELD_HIT, -10.0, 0.15)
	return point


## Powód, dla którego zdolności nie da się teraz użyć ("" = można).
func get_block_reason(id: StringName) -> String:
	if not ABILITIES.has(id):
		return "wkrótce"
	if Inventory.get_skill_level(id) <= 0:
		return "nie masz tej zdolności"
	if not _player.health.is_alive():
		return "nie żyjesz"
	if _active == id or (id == GRAVITY and is_gravity_walk()) or (id == HIJACK and get_hijacked() != null):
		return "trwa"
	if HELD.has(id) and _active != &"":
		return "trwa inna zdolność"
	if get_cooldown_left(id) > 0.0:
		return "odnawia się"
	if energy < get_cost(id):
		return "za mało psi-energii"
	if id == TELEKINESIS and _find_tk_target() == null:
		return "za ciężki" if _tk_heavy else "brak celu pod celownikiem"
	if id == HIJACK and _find_hijack_target() == null:
		return "tylko wieżyczki i drony" if _hijack_wrong else "brak maszyny pod celownikiem"
	return ""


func get_cost(id: StringName) -> float:
	var data: PsiData = get_data()
	match id:
		PUSH:
			return data.push_cost
		JUMP:
			return data.jump_cost
		TELEKINESIS:
			return data.tk_cost
		DECOY:
			return data.decoy_cost
		BARRIER:
			return data.barrier_cost
		BLACK_HOLE:
			return data.bh_cost
		HIJACK:
			return data.hijack_cost
		GRAVITY:
			return data.gravity_cost
	return 0.0


func get_cooldown(id: StringName) -> float:
	var data: PsiData = get_data()
	match id:
		PUSH:
			return data.push_cooldown
		JUMP:
			return data.jump_cooldown
		TELEKINESIS:
			return data.tk_cooldown
		DECOY:
			return data.decoy_cooldown
		BARRIER:
			return data.barrier_cooldown
		BLACK_HOLE:
			return data.bh_cooldown
		HIJACK:
			return data.hijack_cooldown
		GRAVITY:
			return data.gravity_cooldown
	return 0.0


func get_cooldown_left(id: StringName) -> float:
	return _cooldowns.get(id, 0.0) as float


## Psi-pchnięcie: fala w stożku przed graczem odrzuca i oszałamia wrogów (z krawędzi dachu — w przepaść).
func _push() -> void:
	var data: PsiData = get_data()
	var mult: float = maxf(1.0, Inventory.get_skill_value(PUSH))
	var reach: float = data.push_range * mult
	var camera: Camera3D = _player.camera
	var origin: Vector3 = camera.global_position
	var forward: Vector3 = -camera.global_basis.z
	var flat := Vector3(forward.x, 0.0, forward.z)
	flat = flat.normalized() if flat.length_squared() > 0.001 else -_player.global_basis.z
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive():
			continue
		var to_enemy: Vector3 = enemy.get_aim_point() - origin
		var dist: float = to_enemy.length()
		if dist > reach + 0.5 or rad_to_deg(forward.angle_to(to_enemy)) > data.push_cone_deg * 0.5:
			continue
		var away := Vector3(to_enemy.x, 0.0, to_enemy.z)
		away = away.normalized() if away.length_squared() > 0.01 else flat
		var falloff: float = lerpf(1.0, 0.6, clampf(dist / reach, 0.0, 1.0))
		enemy.apply_push(away * data.push_force * mult * falloff + Vector3.UP * data.push_lift, data.push_stun,
				data.push_damage)
	_show_wave(origin + forward * 0.8, forward, reach)
	Fx.play_sound(Fx.PSI_PUSH, -1.0, 0.05)
	_player.add_trauma(0.25)


## Skok antygrawitacyjny: wybicie w górę (także w locie i na lince).
func _antigrav_jump() -> void:
	var lift: float = Inventory.get_skill_value(JUMP)
	_player.velocity.y = maxf(_player.velocity.y, lift)
	Fx.sparks(_player.global_position + Vector3.UP * 0.1, Vector3.UP, COLOR_PSI, 36, 7.0, 0.05, 0.45)
	Fx.flash_light(_player.global_position + Vector3.UP * 0.5, COLOR_PSI, 3.0, 6.0, 0.25)
	Fx.play_sound(Fx.PSI_JUMP, -2.0, 0.05)
	_player.add_trauma(0.12)


func _get_max_time(id: StringName) -> float:
	return get_data().tk_max_time if id == TELEKINESIS else get_data().barrier_max_time


func _get_drain(id: StringName) -> float:
	return get_data().tk_drain if id == TELEKINESIS else get_data().barrier_drain


func _update_active(delta: float) -> void:
	_active_time += delta
	energy = maxf(0.0, energy - _get_drain(_active) * delta)
	var released: bool = _active_slot >= 0 and not Input.is_action_pressed(ACTIONS[_active_slot])
	if released or energy <= 0.0 or _active_time >= _get_max_time(_active) or not _player.health.is_alive():
		release_active()
		return
	if _active == TELEKINESIS:
		_update_telekinesis()


## Przerwanie bez efektu (odrodzenie): trzymany wróg spada, złapane pociski znikają.
func _cancel_active() -> void:
	if _active == TELEKINESIS and _tk_target != null and is_instance_valid(_tk_target):
		_tk_target.throw(Vector3.ZERO, 0.3)
	_tk_target = null
	if _tether != null:
		_tether.visible = false
	for entry: Dictionary in _caught:
		var orb := entry["orb"] as Node3D
		if is_instance_valid(orb):
			orb.queue_free()
	_caught.clear()
	if _barrier != null:
		_barrier.visible = false
	_active = &""
	_active_slot = -1


# --- telekineza ---------------------------------------------------------------

## Wróg najbliżej celownika w stożku i zasięgu, widoczny; `_tk_heavy` = pod celownikiem jest tylko ciężki.
func _find_tk_target() -> Enemy:
	var data: PsiData = get_data()
	var camera: Camera3D = _player.camera
	var origin: Vector3 = camera.global_position
	var forward: Vector3 = -camera.global_basis.z
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	var best: Enemy = null
	var best_angle: float = INF
	_tk_heavy = false
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive() or enemy.is_held():
			continue
		var to_enemy: Vector3 = enemy.get_aim_point() - origin
		if to_enemy.length() > data.tk_range:
			continue
		var angle: float = rad_to_deg(forward.angle_to(to_enemy))
		if angle > data.tk_aim_cone_deg or angle >= best_angle:
			continue
		var query := PhysicsRayQueryParameters3D.create(origin, enemy.get_aim_point(), 1, [_player.get_rid()])
		if not space.intersect_ray(query).is_empty():
			continue
		if enemy.knockback_resist > data.tk_max_resist:
			_tk_heavy = true
			continue
		best = enemy
		best_angle = angle
	if best != null:
		_tk_heavy = false
	return best


func _start_telekinesis() -> void:
	_tk_target = _find_tk_target()
	if _tk_target == null:
		return
	_tk_target.grab()
	_update_telekinesis()
	Fx.sparks(_tk_target.get_aim_point(), Vector3.UP, COLOR_PSI, 24, 6.0, 0.05, 0.4)
	Fx.play_sound(Fx.PSI_JUMP, -4.0, 0.05)


## Trzymany wróg wisi przed graczem; fioletowa nić od dłoni.
func _update_telekinesis() -> void:
	if _tk_target == null or not is_instance_valid(_tk_target) or not _tk_target.is_alive() \
			or not _tk_target.is_held():
		_tk_target = null
		release_active()
		return
	var data: PsiData = get_data()
	var camera: Camera3D = _player.camera
	var forward: Vector3 = -camera.global_basis.z
	_tk_target.set_hold_point(camera.global_position + forward * data.tk_hold_distance + Vector3.UP * data.tk_hold_lift)
	var hand: Vector3 = camera.global_position + camera.global_basis * Vector3(0.25, -0.25, -0.5)
	_show_tether(hand, _tk_target.get_aim_point())


## Puszczenie telekinezy: rzut w kierunku patrzenia z prędkością z poziomu perku.
func _throw() -> void:
	if _tether != null:
		_tether.visible = false
	var target: Enemy = _tk_target
	_tk_target = null
	if target == null or not is_instance_valid(target) or not target.is_held():
		return
	var forward: Vector3 = -_player.camera.global_basis.z
	var speed: float = Inventory.get_skill_value(TELEKINESIS)
	target.throw(forward * speed + Vector3.UP * TK_THROW_LIFT, get_data().tk_stun)
	Fx.sparks(target.get_aim_point(), forward, COLOR_PSI, 30, 10.0, 0.05, 0.4)
	Fx.play_sound(Fx.PSI_PUSH, -3.0, 0.08)
	_player.add_trauma(0.15)


func _show_tether(from: Vector3, to: Vector3) -> void:
	if _tether == null:
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.025
		mesh.bottom_radius = 0.025
		mesh.height = 1.0
		mesh.radial_segments = 6
		mesh.rings = 1
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = Color(COLOR_PSI, 0.7)
		mesh.material = material
		_tether = MeshInstance3D.new()
		_tether.mesh = mesh
		_tether.top_level = true
		_tether.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_player.add_child(_tether)
	var length: float = from.distance_to(to)
	if length < 0.05:
		_tether.visible = false
		return
	var dir: Vector3 = (to - from) / length
	var up: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var basis := Basis.looking_at(dir, up) * Basis(Vector3.RIGHT, -PI * 0.5)
	_tether.global_transform = Transform3D(basis.scaled(Vector3(1.0, length, 1.0)), (from + to) * 0.5)
	_tether.visible = true


# --- wabik --------------------------------------------------------------------

## Wabik staje tam, gdzie patrzy gracz (na podłodze), najwyżej `decoy_place_range` m dalej; jeden naraz.
func _place_decoy() -> void:
	var data: PsiData = get_data()
	var camera: Camera3D = _player.camera
	var origin: Vector3 = camera.global_position
	var forward: Vector3 = -camera.global_basis.z
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	var point: Vector3 = origin + forward * data.decoy_place_range
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, point, 1, [_player.get_rid()]))
	if not hit.is_empty():
		point = (hit["position"] as Vector3) - forward * 0.7
	var floor_hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.5,
			point + Vector3.DOWN * 40.0, 1, [_player.get_rid()]))
	var spot: Vector3 = floor_hit["position"] as Vector3 if not floor_hit.is_empty() else _player.global_position
	if get_decoy() != null:
		_decoy.vanish()
	_decoy = PsiDecoy.new()
	_decoy.setup(Inventory.get_skill_value(DECOY), data.decoy_health, data.decoy_attract_range)
	_player.get_parent().add_child(_decoy)
	_decoy.global_position = spot
	var look := Vector3(_player.global_position.x, spot.y, _player.global_position.z)
	if look.distance_to(spot) > 0.1:
		_decoy.look_at(look)
	Fx.play_sound(Fx.PSI_JUMP, -3.0, 0.1)


# --- bariera kinetyczna -------------------------------------------------------

func _start_barrier() -> void:
	if _barrier == null:
		_build_barrier()
	_barrier.visible = true
	Fx.play_sound(Fx.SHIELD_RECHARGE, -4.0, 0.0)


## Puszczenie bariery: złapane pociski wracają do strzelców (× wartość perku).
func _release_barrier() -> void:
	var mult: float = maxf(1.0, Inventory.get_skill_value(BARRIER))
	for entry: Dictionary in _caught:
		var orb := entry["orb"] as Node3D
		if not is_instance_valid(orb):
			continue
		var from: Vector3 = orb.global_position
		orb.queue_free()
		var source := entry["source"] as Enemy
		if source == null or not is_instance_valid(source) or not source.is_alive():
			source = _nearest_enemy(from, BARRIER_RETARGET_RANGE)
		if source == null:
			Fx.tracer(from, from - _player.camera.global_basis.z * 30.0, COLOR_PSI, 0.02, 0.12)
			continue
		_return_shot(source, from, (entry["damage"] as float) * mult)
	if not _caught.is_empty():
		Fx.play_sound(Fx.PSI_PUSH, -2.0, 0.05)
		_player.add_trauma(0.12)
	_caught.clear()
	if _barrier != null:
		_barrier.visible = false


func _return_shot(enemy: Enemy, from: Vector3, damage: float) -> void:
	var target: Vector3 = enemy.get_aim_point()
	var dir: Vector3 = (target - from).normalized()
	var query := PhysicsRayQueryParameters3D.create(from, target + dir * 2.0, 1 | 8, [_player.get_rid()])
	query.collide_with_areas = true
	var hit: Dictionary = _player.get_world_3d().direct_space_state.intersect_ray(query)
	var part: EnemyPart = null
	var end: Vector3 = target
	if not hit.is_empty():
		part = hit["collider"] as EnemyPart
		end = hit["position"] as Vector3
	# Odesłany pocisk zawsze trafia strzelca: zasłona po drodze nie pomaga (jak przy paradzie).
	if part == null or part.get_enemy() != enemy:
		part = _closest_part(enemy, target)
		end = part.global_position if part != null else target
	Fx.tracer(from, end, COLOR_PSI, 0.025, 0.12)
	if part != null:
		part.apply_hit(damage, end, -dir, dir, 3.0)


func _closest_part(enemy: Enemy, point: Vector3) -> EnemyPart:
	var best: EnemyPart = null
	var best_dist: float = INF
	for child: Node in enemy.find_children("*", "EnemyPart", true, false):
		var part := child as EnemyPart
		if part.destroyed:
			continue
		var dist: float = part.global_position.distance_to(point)
		if dist < best_dist:
			best_dist = dist
			best = part
	return best


func _nearest_enemy(point: Vector3, max_range: float) -> Enemy:
	var best: Enemy = null
	var best_dist: float = max_range
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive():
			continue
		var dist: float = enemy.get_aim_point().distance_to(point)
		if dist < best_dist:
			best_dist = dist
			best = enemy
	return best


## Półprzezroczysta fioletowa półkula przed kamerą (podąża za wzrokiem).
func _build_barrier() -> void:
	var data: PsiData = get_data()
	_barrier = Node3D.new()
	_player.camera.add_child(_barrier)
	var mesh := SphereMesh.new()
	mesh.radius = data.barrier_radius
	mesh.height = data.barrier_radius
	mesh.is_hemisphere = true
	mesh.radial_segments = 32
	mesh.rings = 8
	_barrier_material = StandardMaterial3D.new()
	_barrier_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_barrier_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_barrier_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_barrier_material.albedo_color = Color(COLOR_PSI, 0.09)
	mesh.material = _barrier_material
	var shell := MeshInstance3D.new()
	shell.mesh = mesh
	# Czasza półkuli (oś +Y) obrócona do przodu kamery (-Z).
	shell.rotation.x = -PI * 0.5
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_barrier.add_child(shell)
	_barrier.visible = false


func _make_orb() -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 0.03
	mesh.height = 0.06
	mesh.radial_segments = 8
	mesh.rings = 4
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = COLOR_PSI.lightened(0.35)
	mesh.material = material
	var orb := MeshInstance3D.new()
	orb.mesh = mesh
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return orb


## Rozszerzający się fioletowy stożek fali.
func _show_wave(origin: Vector3, forward: Vector3, reach: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.15
	mesh.bottom_radius = tan(deg_to_rad(get_data().push_cone_deg * 0.5))
	mesh.height = 1.0
	mesh.radial_segments = 24
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(COLOR_PSI, 0.35)
	var wave := MeshInstance3D.new()
	wave.mesh = mesh
	wave.material_override = material
	wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Fx.container().add_child(wave)
	# Oś Y walca = kierunek fali; wierzchołek przy graczu.
	var up: Vector3 = Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var basis := Basis.looking_at(-forward, up) * Basis(Vector3.RIGHT, -PI * 0.5)
	wave.global_transform = Transform3D(basis.scaled(Vector3.ONE * 0.5), origin + forward * 0.25)
	var tween: Tween = wave.create_tween().set_parallel()
	tween.tween_method(func(t: float) -> void:
		if is_instance_valid(wave):
			wave.global_transform = Transform3D(basis.scaled(Vector3.ONE * t), origin + forward * t * 0.5),
			0.5, reach, 0.28)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.3)
	tween.chain().tween_callback(wave.queue_free)
	for i: int in 6:
		var dir: Vector3 = Fx.random_in_cone(forward, deg_to_rad(get_data().push_cone_deg * 0.4))
		Fx.sparks(origin + dir * reach * 0.5, dir, COLOR_PSI, 8, 9.0, 0.04, 0.3)


func _on_enemy_killed(_enemy: Node3D, _killer: Node) -> void:
	energy = minf(get_data().max_energy, energy + get_data().kill_bonus)


# --- czarna dziura ------------------------------------------------------------

## Pole staje tam, gdzie patrzy gracz (najwyżej `bh_range` m, odsunięte od ściany); nad dachem obniżone
## do `BLACK_HOLE_HEIGHT` nad podłogą, żeby wciągało wrogów stojących pod nim.
func _place_black_hole() -> void:
	var data: PsiData = get_data()
	var camera: Camera3D = _player.camera
	var origin: Vector3 = camera.global_position
	var forward: Vector3 = -camera.global_basis.z
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	var point: Vector3 = origin + forward * data.bh_range
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, point, 1, [_player.get_rid()]))
	if not hit.is_empty():
		point = (hit["position"] as Vector3) + (hit["normal"] as Vector3) * BLACK_HOLE_WALL_GAP
	var floor_hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(point,
			point + Vector3.DOWN * BLACK_HOLE_FLOOR_PROBE, 1, [_player.get_rid()]))
	if not floor_hit.is_empty():
		point.y = minf(point.y, (floor_hit["position"] as Vector3).y + BLACK_HOLE_HEIGHT)
		point.y = maxf(point.y, (floor_hit["position"] as Vector3).y + 1.2)
	if get_black_hole() != null:
		_black_hole.queue_free()
	_black_hole = PsiBlackHole.new()
	Fx.container().add_child(_black_hole)
	_black_hole.global_position = point
	_black_hole.setup(data, Inventory.get_skill_value(BLACK_HOLE))
	Fx.play_sound(Fx.PSI_PUSH, -4.0, 0.05)
	_player.add_trauma(0.1)


# --- przejęcie maszyny --------------------------------------------------------

## Maszyna najbliżej celownika w stożku i zasięgu, widoczna; `_hijack_wrong` = pod celownikiem jest
## tylko wróg, którego nie da się przejąć.
func _find_hijack_target() -> Enemy:
	var data: PsiData = get_data()
	var camera: Camera3D = _player.camera
	var origin: Vector3 = camera.global_position
	var forward: Vector3 = -camera.global_basis.z
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	var best: Enemy = null
	var best_angle: float = INF
	_hijack_wrong = false
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive() or enemy.is_hijacked():
			continue
		var to_enemy: Vector3 = enemy.get_aim_point() - origin
		if to_enemy.length() > data.hijack_range:
			continue
		var angle: float = rad_to_deg(forward.angle_to(to_enemy))
		if angle > data.hijack_aim_cone_deg or angle >= best_angle:
			continue
		var query := PhysicsRayQueryParameters3D.create(origin, enemy.get_aim_point(), 1,
				[_player.get_rid(), enemy.get_rid()])
		if not space.intersect_ray(query).is_empty():
			continue
		if not enemy.can_be_hijacked():
			_hijack_wrong = true
			continue
		best = enemy
		best_angle = angle
	if best != null:
		_hijack_wrong = false
	return best


func _start_hijack() -> void:
	_hijacked = _find_hijack_target()
	if _hijacked == null:
		return
	_hijacked.hijack(Inventory.get_skill_value(HIJACK))
	var hand: Vector3 = _player.camera.global_position + _player.camera.global_basis * Vector3(0.25, -0.25, -0.5)
	Fx.tracer(hand, _hijacked.get_aim_point(), COLOR_PSI, 0.03, 0.25)
	Fx.sparks(_hijacked.get_aim_point(), Vector3.UP, COLOR_PSI, 30, 6.0, 0.05, 0.45)
	Fx.play_sound(Fx.PSI_JUMP, -3.0, 0.05)


# --- zakrzywienie grawitacji --------------------------------------------------

func _start_gravity() -> void:
	_gravity_time = Inventory.get_skill_value(GRAVITY)
	_gravity_left = _gravity_time
	Fx.sparks(_player.global_position + Vector3.UP * 0.1, Vector3.UP, COLOR_PSI, 30, 5.0, 0.05, 0.4)
	Fx.play_sound(Fx.PSI_JUMP, -3.0, 0.05)


func _end_gravity() -> void:
	_gravity_left = 0.0
