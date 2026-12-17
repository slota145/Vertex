class_name Ultimate
extends Node
## Ultimate gracza (próg IV drzewka; tworzony w `Player._ready`, `Player.ultimate`). Jeden wybrany
## ultimate (`Inventory.ultimate`), wspólny pasek ładowany walką (obrażenia i zniszczone maszyny,
## `Inventory.add_ultimate_charge`), pełny pasek + akcja `ultimate` = użycie. Liczby: `resources/skills/ultimate.tres`.
## - Spowolnienie czasu (psionika): świat zwalnia, gracz nie (`Player` przelicza swoją deltę `get_player_time_mult`).
## - Znakowanie celów (broń palna): czas niemal staje, celownik znakuje części, puszczenie = seria w znaczniki.
## - Tysiąc cięć (katana): przeskoki do widocznych wrogów z cięciem, na koniec powrót na miejsce.
## - Meteor (mobilność): wybicie w górę, celowanie w zwolnionym czasie, pikowanie i fala przy uderzeniu.
## Tempo świata w czasie ultimate ustawia tylko ten węzeł (Martwe oko wtedy czeka, `controls_time`).

signal ultimate_used(id: StringName)
signal ultimate_failed(id: StringName, reason: String)
signal ultimate_ended(id: StringName)
## Znakowanie celów: seria poszła (liczba strzałów, zabite maszyny).
signal marks_fired(shots: int, kills: int)
## Tysiąc cięć: koniec przeskoków (liczba cięć, zabite maszyny).
signal cuts_finished(cuts: int, kills: int)
## Meteor: uderzenie (liczba trafionych wrogów).
signal meteor_landed(hits: int)

enum Phase { NONE, TIME_SLOW, MARKING, FIRING, CUTTING, RETURNING, METEOR_LAUNCH, METEOR_AIM, METEOR_DIVE }

const TIME_SLOW: StringName = &"psi_time_slow"
const MARK: StringName = &"gun_mark_targets"
const CUTS: StringName = &"melee_thousand_cuts"
const METEOR: StringName = &"mob_meteor"
const SHORT_NAMES: Dictionary = {&"psi_time_slow": "SPOWOLNIENIE", &"gun_mark_targets": "ZNAKOWANIE",
		&"melee_thousand_cuts": "TYSIĄC CIĘĆ", &"mob_meteor": "METEOR"}
const COLOR_ULT := Color(1.0, 0.8, 0.3)
const COLOR_MARK := Color(1.0, 0.35, 0.25)
## Znakowanie: puszczenie przycisku odpala serię dopiero po tylu sekundach trzymania (krótkie dotknięcie
## zostawia tryb znakowania do następnego wciśnięcia).
const MARK_MIN_HOLD: float = 0.3
const SHOT_MASK: int = 1 | 8
## Tysiąc cięć: kolejne cięcie tego samego celu (mniej celów niż cięć) bije słabiej.
const CUTS_REPEAT_MULT: float = 0.5
## Kąt (rad) między kolejnymi stanowiskami przy tym samym wrogu (przeskoki dookoła).
const CUTS_ANGLE_STEP: float = 2.4
## Meteor: dolot do celu bliżej niż to = uderzenie; pionowy zasięg fali.
const METEOR_ARRIVE: float = 1.3
const METEOR_HEIGHT_RANGE: float = 4.0
## Zmiana tempa świata: czas przejścia (s rzeczywiste).
const MARK_BLEND: float = 0.12
const METEOR_BLEND: float = 0.15

var _player: Player
var _phase: Phase = Phase.NONE
var _id: StringName = &""
## Pozostały czas fazy (s rzeczywiste) i pełny czas (pasek HUD).
var _time_left: float = 0.0
var _time_total: float = 1.0
var _prev_pressed: bool = false
var _prev_fire: bool = false
## Tempo świata: bieżące, docelowe, czas przejścia; `_controls_time` = tempo należy do ultimate.
var _scale: float = 1.0
var _target_scale: float = 1.0
var _blend: float = 0.25
var _controls_time: bool = false
## Spowolnienie czasu: gracz porusza się w tempie rzeczywistym (także przy wyjściu z efektu).
var _compensate: bool = false
## Znakowanie: {"part": EnemyPart, "enemy": Enemy}; części oznaczone samym celownikiem.
var _marks: Array[Dictionary] = []
var _auto_marked: Dictionary = {}
## Pierwszy znacznik każdego oznaczonego wroga (cel nadmiarowych strzałów serii).
var _marked_enemies: Array[Dictionary] = []
var _hold_time: float = 0.0
var _released_once: bool = false
var _shot_wait: float = 0.0
var _shots: int = 0
var _kills: int = 0
## Tysiąc cięć: cele, kolejka cięć (indeksy celów), miejsce i widok startu.
var _cut_targets: Array[Enemy] = []
var _cut_queue: Array[int] = []
var _cut_hit_once: Dictionary = {}
var _cut_wait: float = 0.0
var _start_position: Vector3
var _start_yaw: float = 0.0
var _start_pitch: float = 0.0
var _last_stand: Vector3
## Meteor: punkt celu (INF = brak), znacznik na ziemi.
var _meteor_target: Vector3 = Vector3.INF
var _meteor_ring: MeshInstance3D


func setup(player: Player) -> void:
	_player = player
	EventBus.enemy_damaged.connect(_on_enemy_damaged)
	EventBus.enemy_killed.connect(_on_enemy_killed)
	Inventory.ultimate_charged.connect(func(ready: bool) -> void:
		if ready:
			Fx.play_sound(Fx.ULT_READY, -4.0, 0.0))


func get_data() -> UltimateData:
	return Inventory.get_ultimate_data()


## Wołane na początku pętli fizyki gracza (przed bronią): przycisk, fazy, tempo świata.
func tick(delta: float) -> void:
	var real_delta: float = delta / maxf(Engine.time_scale, 0.01)
	var pressed: bool = Input.is_action_pressed("ultimate")
	var press_edge: bool = pressed and not _prev_pressed
	var release_edge: bool = not pressed and _prev_pressed
	_prev_pressed = pressed
	var fire: bool = Input.is_action_pressed("fire")
	var fire_edge: bool = fire and not _prev_fire
	_prev_fire = fire
	match _phase:
		Phase.NONE:
			if press_edge:
				use()
		Phase.TIME_SLOW:
			_time_left -= real_delta
			if _time_left <= 0.0 or not _player.health.is_alive():
				_finish()
		Phase.MARKING:
			_update_marking(real_delta, pressed, press_edge, release_edge, fire_edge)
		Phase.FIRING:
			_update_firing(real_delta)
		Phase.CUTTING, Phase.RETURNING:
			_update_cuts(real_delta)
		Phase.METEOR_LAUNCH, Phase.METEOR_AIM, Phase.METEOR_DIVE:
			_update_meteor(real_delta, press_edge or fire_edge)
	_update_time_scale(real_delta)


## Powód, dla którego nie da się teraz użyć ultimate ("" = można).
func get_block_reason(id: StringName = Inventory.get_ultimate()) -> String:
	if id == &"":
		return "brak ultimate"
	if _phase != Phase.NONE:
		return "trwa"
	if not _player.health.is_alive():
		return "nie żyjesz"
	if Inventory.in_base:
		return "w bazie"
	if not Inventory.is_ultimate_ready():
		return "pasek niepełny"
	match id:
		MARK:
			if not _player.current_weapon is HitscanWeapon:
				return "wymaga broni palnej"
		CUTS:
			if _player.current_weapon != _player.katana or _player.katana.is_thrown():
				return "wymaga katany"
			if _find_cut_targets().is_empty():
				return "brak celów"
	return ""


## Użycie wybranego ultimate (zużywa pełny pasek). Zwraca, czy się udało.
func use() -> bool:
	var id: StringName = Inventory.get_ultimate()
	var reason: String = get_block_reason(id)
	if reason != "":
		ultimate_failed.emit(id, reason)
		Fx.play_sound(Fx.DRY_FIRE, -8.0, 0.05)
		return false
	Inventory.consume_ultimate()
	_id = id
	Fx.play_sound(Fx.ULT_ACTIVATE, -2.0, 0.03)
	match id:
		TIME_SLOW:
			_start_time_slow()
		MARK:
			_start_marking()
		CUTS:
			_start_cuts()
		METEOR:
			_start_meteor()
	ultimate_used.emit(id)
	return true


func get_phase() -> Phase:
	return _phase


func is_active() -> bool:
	return _phase != Phase.NONE


## Ultimate w toku (&"" = żaden).
func get_active_id() -> StringName:
	return _id if _phase != Phase.NONE else &""


## Pozostały czas bieżącej fazy 0..1 (HUD).
func get_time_ratio() -> float:
	return clampf(_time_left / maxf(_time_total, 0.01), 0.0, 1.0)


## Tempo świata należy do ultimate (Martwe oko go wtedy nie zmienia).
func controls_time() -> bool:
	return _controls_time


## Mnożnik delty gracza: przy Spowolnieniu czasu gracz żyje w tempie rzeczywistym.
func get_player_time_mult() -> float:
	return 1.0 / maxf(_scale, 0.01) if _compensate else 1.0


## Gracza prowadzi ultimate (Tysiąc cięć): bez ruchu, fizyki i broni.
func controls_player() -> bool:
	return _phase == Phase.CUTTING or _phase == Phase.RETURNING


## Broń nie strzela (znakowanie, seria, cięcia).
func blocks_weapon() -> bool:
	return _phase == Phase.MARKING or _phase == Phase.FIRING or controls_player()


## Nic nie rani gracza (cięcia i meteor).
func is_invulnerable() -> bool:
	return controls_player() or _phase == Phase.METEOR_LAUNCH or _phase == Phase.METEOR_AIM \
			or _phase == Phase.METEOR_DIVE


func get_marks() -> Array[Dictionary]:
	return _marks


func get_max_marks() -> int:
	return roundi(Inventory.get_skill_value(MARK))


## Meteor: wskazany punkt uderzenia (INF = brak).
func get_meteor_target() -> Vector3:
	return _meteor_target if _phase == Phase.METEOR_AIM or _phase == Phase.METEOR_DIVE else Vector3.INF


## Śmierć, odrodzenie: wszystko przerwane bez efektu, tempo świata wraca od razu.
func reset() -> void:
	_phase = Phase.NONE
	_id = &""
	_marks.clear()
	_auto_marked.clear()
	_cut_targets.clear()
	_cut_queue.clear()
	_meteor_target = Vector3.INF
	_remove_ring()
	if _controls_time:
		_scale = 1.0
		_target_scale = 1.0
		Fx.set_slow_motion(1.0)
	_controls_time = false
	_compensate = false


# --- Tempo świata ---

func _set_time(scale: float, blend: float) -> void:
	_target_scale = scale
	_blend = blend
	if not _controls_time:
		_controls_time = true
		_scale = Fx.get_slow_motion()


func _update_time_scale(real_delta: float) -> void:
	if not _controls_time:
		return
	_scale = move_toward(_scale, _target_scale, real_delta / maxf(_blend, 0.01))
	if not is_equal_approx(Fx.get_slow_motion(), _scale):
		Fx.set_slow_motion(_scale)
	if _phase == Phase.NONE and is_equal_approx(_scale, 1.0):
		_controls_time = false
		_compensate = false


func _finish() -> void:
	var id: StringName = _id
	_phase = Phase.NONE
	_id = &""
	_set_time(1.0, get_data().time_slow_blend if id == TIME_SLOW else MARK_BLEND)
	ultimate_ended.emit(id)


# --- Spowolnienie czasu ---

func _start_time_slow() -> void:
	_phase = Phase.TIME_SLOW
	_time_total = Inventory.get_skill_value(TIME_SLOW)
	_time_left = _time_total
	_compensate = true
	_set_time(get_data().time_slow_scale, get_data().time_slow_blend)
	Fx.play_sound(Fx.DEAD_EYE_IN, 0.0, 0.03)
	_player.add_trauma(0.2)


# --- Znakowanie celów ---

func _start_marking() -> void:
	_phase = Phase.MARKING
	_time_total = get_data().mark_time
	_time_left = _time_total
	_hold_time = 0.0
	_released_once = false
	_marks.clear()
	_auto_marked.clear()
	_marked_enemies.clear()
	_shots = 0
	_kills = 0
	_set_time(get_data().mark_time_scale, MARK_BLEND)
	Fx.play_sound(Fx.DEAD_EYE_IN, 0.0, 0.03)


func _update_marking(real_delta: float, pressed: bool, press_edge: bool, release_edge: bool,
		fire_edge: bool) -> void:
	_time_left -= real_delta
	if pressed:
		_hold_time += real_delta
	var part: EnemyPart = _part_under_crosshair()
	if part != null and _marks.size() < get_max_marks():
		if not _auto_marked.has(part):
			_auto_marked[part] = true
			_add_mark(part)
		elif fire_edge:
			_add_mark(part)
	if release_edge:
		_released_once = true
	var done: bool = _time_left <= 0.0 or not _player.health.is_alive() \
			or (release_edge and _hold_time >= MARK_MIN_HOLD) or (press_edge and _released_once) \
			or not _player.current_weapon is HitscanWeapon
	if done:
		_phase = Phase.FIRING
		_shot_wait = 0.0
		_set_time(1.0, MARK_BLEND)


func _add_mark(part: EnemyPart) -> void:
	_marks.append({"part": part, "enemy": part.get_enemy()})
	for first: Dictionary in _marked_enemies:
		if first["enemy"] == part.get_enemy():
			return
	_marked_enemies.append({"part": part, "enemy": part.get_enemy()})
	Fx.play_sound(Fx.HIT_TICK, -2.0, 0.15)


func _part_under_crosshair() -> EnemyPart:
	var camera: Camera3D = _player.camera
	var from: Vector3 = camera.global_position
	var to: Vector3 = from - camera.global_basis.z * get_data().mark_range
	var query := PhysicsRayQueryParameters3D.create(from, to, SHOT_MASK, [_player.get_rid()])
	query.collide_with_areas = true
	var hit: Dictionary = _player.get_world_3d().direct_space_state.intersect_ray(query)
	var part := hit.get("collider") as EnemyPart
	if part == null or part.destroyed or part.get_enemy() == null or not part.get_enemy().is_alive():
		return null
	return part


func _update_firing(real_delta: float) -> void:
	_shot_wait -= real_delta
	var firearm := _player.current_weapon as HitscanWeapon
	while _shot_wait <= 0.0 and not _marks.is_empty():
		var mark: Dictionary = _marks.pop_front()
		var part: EnemyPart = _live_mark_part(mark)
		if part == null or firearm == null:
			continue
		var result: HitResult = firearm.mark_shot(part, get_data().mark_damage_mult, get_data().mark_shot_interval)
		_shots += 1
		if result != null and result.killed:
			_kills += 1
		_shot_wait += get_data().mark_shot_interval
	if _marks.is_empty():
		marks_fired.emit(_shots, _kills)
		_finish()


## Część ze znacznika; odstrzelona — inna żywa część tego samego wroga. Znacznik na już zniszczonym wrogu
## przechodzi na innego oznaczonego, który jeszcze żyje (null = nikt nie został).
func _live_mark_part(mark: Dictionary) -> EnemyPart:
	var enemy := mark["enemy"] as Enemy
	if enemy == null or not is_instance_valid(enemy) or not enemy.is_alive():
		for first: Dictionary in _marked_enemies:
			var other := first["enemy"] as Enemy
			if other != enemy and other != null and is_instance_valid(other) and other.is_alive():
				return _live_mark_part(first)
		return null
	var part := mark["part"] as EnemyPart
	if part != null and is_instance_valid(part) and not part.destroyed:
		return part
	for child: Node in enemy.find_children("*", "EnemyPart", true, false):
		var other := child as EnemyPart
		if not other.destroyed:
			return other
	return null


# --- Tysiąc cięć ---

func _start_cuts() -> void:
	_phase = Phase.CUTTING
	_cut_targets = _find_cut_targets()
	_cut_queue.clear()
	_cut_hit_once.clear()
	var cuts: int = roundi(Inventory.get_skill_value(CUTS))
	for i: int in cuts:
		_cut_queue.append(i % _cut_targets.size())
	_time_total = cuts * get_data().cuts_step_time
	_time_left = _time_total
	_shots = 0
	_kills = 0
	_cut_wait = 0.05
	_start_position = _player.global_position
	_last_stand = _start_position
	_start_yaw = _player.rotation.y
	_start_pitch = _player.get_pitch()
	for hook: GrappleHook in _player.get_hooks():
		hook.release()
	_player.velocity = Vector3.ZERO
	Fx.play_sound(Fx.DEAD_EYE_IN, 0.0, 0.03)
	Fx.sparks(_player.camera.global_position, Vector3.UP, MeleeWeapon.COLOR_EDGE, 30, 6.0, 0.04, 0.4)


## Widoczni żywi wrogowie w zasięgu, od najbliższego.
func _find_cut_targets() -> Array[Enemy]:
	var origin: Vector3 = _player.camera.global_position
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	var found: Array[Enemy] = []
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive():
			continue
		var aim: Vector3 = enemy.get_aim_point()
		if aim.distance_to(origin) > get_data().cuts_range:
			continue
		var query := PhysicsRayQueryParameters3D.create(origin, aim, 1, [_player.get_rid()])
		if not space.intersect_ray(query).is_empty():
			continue
		found.append(enemy)
	found.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return a.get_aim_point().distance_squared_to(origin) < b.get_aim_point().distance_squared_to(origin))
	return found


func _update_cuts(real_delta: float) -> void:
	_player.velocity = Vector3.ZERO
	_time_left = maxf(0.0, _time_left - real_delta)
	_cut_wait -= real_delta
	if _cut_wait > 0.0:
		return
	if _phase == Phase.RETURNING:
		cuts_finished.emit(_shots, _kills)
		_finish()
		return
	# Następny żywy cel z kolejki; gdy nikt nie został — powrót.
	var enemy: Enemy = null
	while not _cut_queue.is_empty() and enemy == null:
		var candidate: Enemy = _cut_targets[_cut_queue.pop_front()]
		if is_instance_valid(candidate) and candidate.is_alive():
			enemy = candidate
	if enemy == null or not _player.health.is_alive():
		_return_from_cuts()
		return
	_cut_at(enemy)
	_cut_wait = get_data().cuts_step_time


func _cut_at(enemy: Enemy) -> void:
	var from: Vector3 = _player.camera.global_position
	var stand: Vector3 = _stand_point(enemy, _shots)
	if stand.is_finite():
		_player.global_position = stand
		_last_stand = stand
	_face(enemy.get_aim_point())
	var to: Vector3 = _player.camera.global_position
	Fx.tracer(from, to, MeleeWeapon.COLOR_EDGE, 0.03, 0.18)
	var mult: float = get_data().cuts_damage_mult * (CUTS_REPEAT_MULT if _cut_hit_once.has(enemy) else 1.0)
	_cut_hit_once[enemy] = true
	var result: HitResult = _player.katana.ult_cut(enemy, mult)
	_shots += 1
	if result != null and result.killed:
		_kills += 1
	_player.add_trauma(0.18)


## Miejsce obok wroga, gdzie zmieści się kapsuła gracza (INF = nigdzie, gracz zostaje, gdzie był).
func _stand_point(enemy: Enemy, index: int) -> Vector3:
	var base: Vector3 = enemy.global_position
	var away := Vector3(_start_position.x - base.x, 0.0, _start_position.z - base.z)
	if away.length() < 0.1:
		away = Vector3.FORWARD
	away = away.normalized().rotated(Vector3.UP, index * CUTS_ANGLE_STEP)
	for attempt: int in 8:
		var dir: Vector3 = away.rotated(Vector3.UP, attempt * TAU / 8.0)
		var candidate: Vector3 = base + dir * get_data().cuts_stand_off
		if _player.fits_at(candidate):
			return candidate
	return Vector3.INF


func _face(point: Vector3) -> void:
	var dir: Vector3 = point - _player.camera.global_position
	if dir.length() < 0.05:
		return
	dir = dir.normalized()
	_player.set_view_angles(atan2(-dir.x, -dir.z), asin(clampf(dir.y, -1.0, 1.0)))


func _return_from_cuts() -> void:
	_phase = Phase.RETURNING
	var from: Vector3 = _player.camera.global_position
	_player.global_position = _start_position
	_player.set_view_angles(_start_yaw, _start_pitch)
	Fx.tracer(from, _player.camera.global_position, MeleeWeapon.COLOR_EDGE, 0.03, 0.2)
	Fx.play_sound(Fx.DEAD_EYE_OUT, -4.0, 0.03)
	_cut_wait = get_data().cuts_step_time


# --- Meteor ---

func _start_meteor() -> void:
	_phase = Phase.METEOR_LAUNCH
	_meteor_target = Vector3.INF
	_player.apply_lunge(Vector3.UP * get_data().meteor_launch_speed, get_data().meteor_launch_time,
			get_data().meteor_launch_time)
	Fx.play_sound(Fx.GAS_DASH, 0.0, 0.05)
	Fx.sparks(_player.global_position, Vector3.UP, COLOR_ULT, 30, 8.0, 0.05, 0.4)
	_player.add_trauma(0.3)


func _update_meteor(real_delta: float, confirm: bool) -> void:
	var data: UltimateData = get_data()
	if not _player.health.is_alive():
		_remove_ring()
		_finish()
		return
	match _phase:
		Phase.METEOR_LAUNCH:
			if not _player.is_lunging():
				_phase = Phase.METEOR_AIM
				_time_total = data.meteor_aim_time
				_time_left = _time_total
				_set_time(data.meteor_aim_scale, METEOR_BLEND)
				Fx.play_sound(Fx.DEAD_EYE_IN, -2.0, 0.03)
		Phase.METEOR_AIM:
			# Zawis w powietrzu (doskok z zerową prędkością), punkt pod celownikiem.
			_player.apply_lunge(Vector3.ZERO, 0.2, 0.2)
			_time_left -= real_delta
			_meteor_target = _aim_point()
			_update_ring()
			if confirm or _time_left <= 0.0:
				_start_dive()
		Phase.METEOR_DIVE:
			var to_target: Vector3 = _meteor_target - _player.global_position
			var arrived: bool = to_target.length() <= METEOR_ARRIVE or (_player.is_on_floor() and _time_left < 0.0)
			_time_left -= real_delta
			if arrived or not _player.is_lunging() or _player.get_slide_collision_count() > 0:
				_meteor_impact()
				return
			_player.set_lunge_velocity(to_target.normalized() * data.meteor_dive_speed)


## Punkt uderzenia: trafienie promienia spod celownika; bez trafienia — prosto w dół.
func _aim_point() -> Vector3:
	var camera: Camera3D = _player.camera
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	var from: Vector3 = camera.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from - camera.global_basis.z * get_data().meteor_range, 1,
			[_player.get_rid()])
	var hit: Dictionary = space.intersect_ray(query)
	if not hit.is_empty():
		return (hit["position"] as Vector3) + (hit["normal"] as Vector3) * 0.3
	var down := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 200.0, 1, [_player.get_rid()])
	var floor_hit: Dictionary = space.intersect_ray(down)
	return floor_hit["position"] as Vector3 if not floor_hit.is_empty() else from + Vector3.DOWN * 60.0


func _start_dive() -> void:
	_phase = Phase.METEOR_DIVE
	if not _meteor_target.is_finite():
		_meteor_target = _aim_point()
	var to_target: Vector3 = _meteor_target - _player.global_position
	var travel: float = to_target.length() / get_data().meteor_dive_speed
	_time_left = 0.15
	_player.apply_lunge(to_target.normalized() * get_data().meteor_dive_speed, travel + 0.4, travel + 0.6)
	_set_time(1.0, METEOR_BLEND)
	Fx.play_sound(Fx.GROUND_POUND, -6.0, 0.05)


func _meteor_impact() -> void:
	var data: UltimateData = get_data()
	_player.set_lunge_velocity(Vector3.ZERO)
	_player.end_lunge()
	_player.velocity = Vector3.ZERO
	var center: Vector3 = _player.global_position
	var damage: float = Inventory.get_skill_value(METEOR)
	var hits: int = 0
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive():
			continue
		var offset: Vector3 = enemy.global_position - center
		var flat := Vector3(offset.x, 0.0, offset.z)
		if flat.length() > data.meteor_radius or absf(offset.y) > METEOR_HEIGHT_RANGE:
			continue
		var away: Vector3 = flat.normalized() if flat.length() > 0.1 else Vector3.FORWARD
		var falloff: float = lerpf(1.0, 0.4, flat.length() / data.meteor_radius)
		enemy.apply_push(away * data.meteor_force * falloff + Vector3.UP * data.meteor_lift * falloff,
				data.meteor_stun, damage * falloff)
		hits += 1
	_remove_ring()
	_shockwave(center, data.meteor_radius)
	Fx.sparks(center + Vector3.UP * 0.2, Vector3.UP, COLOR_ULT, 70, 14.0, 0.07, 0.6)
	Fx.flash_light(center + Vector3.UP, COLOR_ULT, 10.0, data.meteor_radius * 2.0, 0.3)
	Fx.play_sound(Fx.GROUND_POUND, 4.0, 0.05)
	Fx.play_sound(Fx.KILL_BOOM, 0.0, 0.05)
	_player.add_trauma(0.9)
	meteor_landed.emit(hits)
	_finish()


func _update_ring() -> void:
	if not _meteor_target.is_finite():
		_remove_ring()
		return
	if _meteor_ring == null:
		var mesh := TorusMesh.new()
		mesh.inner_radius = 0.93
		mesh.outer_radius = 1.0
		mesh.rings = 48
		mesh.ring_segments = 4
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = Color(COLOR_ULT, 0.85)
		material.no_depth_test = true
		mesh.material = material
		_meteor_ring = MeshInstance3D.new()
		_meteor_ring.mesh = mesh
		_meteor_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Fx.container().add_child(_meteor_ring)
	var radius: float = get_data().meteor_radius
	_meteor_ring.global_position = _meteor_target + Vector3.UP * 0.1
	_meteor_ring.scale = Vector3(radius, 1.0, radius)


func _remove_ring() -> void:
	if _meteor_ring != null and is_instance_valid(_meteor_ring):
		_meteor_ring.queue_free()
	_meteor_ring = null


## Rozchodzący się pierścień fali uderzenia.
func _shockwave(center: Vector3, radius: float) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.85
	mesh.outer_radius = 1.0
	mesh.rings = 48
	mesh.ring_segments = 6
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(COLOR_ULT, 0.9)
	mesh.material = material
	var ring := MeshInstance3D.new()
	ring.mesh = mesh
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Fx.container().add_child(ring)
	ring.global_position = center + Vector3.UP * 0.15
	ring.scale = Vector3(0.5, 1.0, 0.5)
	var tween: Tween = ring.create_tween().set_parallel(true)
	tween.tween_property(ring, "scale", Vector3(radius, 1.5, radius), 0.4).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.5)
	tween.chain().tween_callback(ring.queue_free)


# --- Ładowanie paska ---

func _on_enemy_damaged(_enemy: Node3D, amount: float) -> void:
	if _phase == Phase.NONE:
		Inventory.add_ultimate_charge(amount * get_data().charge_per_damage)


func _on_enemy_killed(enemy: Node3D, _killer: Node) -> void:
	var machine := enemy as Enemy
	if machine != null and _phase == Phase.NONE:
		Inventory.add_ultimate_charge(Inventory.get_kill_xp(machine) * get_data().charge_per_kill_xp)
