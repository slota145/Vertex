class_name Enemy
extends CharacterBody3D
## Wspólna baza maszyn z modułów: części (`EnemyPart`), zdrowie, wzrok, ostrzeżenie okiem
## i strzelanie seriami, eksplozja przy śmierci oraz odradzanie.
## Podklasy budują ciało w `_build_body()` i sterują ruchem w `_physics_process`.

signal died

const COLOR_BODY := Color(0.55, 0.57, 0.6)
const COLOR_DARK := Color(0.12, 0.13, 0.14)
const COLOR_CYAN := Color(0.2, 0.9, 1.0)
const COLOR_ELITE := Color(1.0, 0.78, 0.2)
const COLOR_ELITE_BODY := Color(0.72, 0.6, 0.32)
const COLOR_FIRE := Color(1.0, 0.6, 0.2)
const KNOCKBACK_GRAVITY: float = 22.0
## Odrzucony wróg, który spadnie tyle metrów poniżej miejsca odrzutu, rozbija się.
const KNOCKBACK_FALL_DEATH: float = 8.0
## Telekineza: jak szybko trzymany wróg dąży do punktu przed graczem i najwyższa prędkość.
const HOLD_FOLLOW: float = 12.0
const HOLD_MAX_SPEED: float = 25.0
## Rzucony wróg rani się (i to, w co uderzy) od tej prędkości uderzenia w górę (m/s).
const THROW_MIN_IMPACT_SPEED: float = 6.0
## Przejęcie (psionika): kolor oka i strzałów przejętej maszyny, odstęp szukania celu.
const COLOR_HIJACK := Color(0.78, 0.5, 1.0)
const HIJACK_RETARGET: float = 0.2

@export_group("Stats")
@export var max_health: float = 120.0
@export var respawn_time: float = 15.0
## Własna tabela łupu (puste = domyślna tabela `LootDropper`).
@export var loot_table: LootTable
## Odporność na odrzut (psi-pchnięcie): 0 = pełny odrzut, 1 = nieruchomy.
@export_range(0.0, 1.0) var knockback_resist: float = 0.0

@export_group("AI")
## Zasięg wykrycia spokojnego wroga.
@export var sight_range: float = 40.0
## Zaalarmowany wróg śledzi gracza dalej.
@export var track_range: float = 65.0
## Po tylu sekundach bez widzenia gracza wróg się uspokaja.
@export var forget_time: float = 10.0
## Czas reakcji po pierwszym zauważeniu gracza.
@export var reaction_time: float = 1.2

@export_group("Weapon")
@export var shot_damage: float = 5.0
@export var shots_per_burst: int = 3
@export var shot_interval: float = 0.11
@export var telegraph_time: float = 0.45
@export var burst_cooldown_min: float = 1.3
@export var burst_cooldown_max: float = 2.3
@export var base_spread_deg: float = 2.0
## Dodatkowy rozrzut za każdy m/s prędkości gracza (szybki gracz = trudny cel).
@export var spread_per_speed_deg: float = 0.12

## Wczytane modele `.glb` (ścieżka → PackedScene), wspólne dla wszystkich wrogów.
static var _model_cache: Dictionary = {}

var is_armed: bool = true
## Wróg zauważył gracza (albo oberwał) i walczy.
var is_alert: bool = false
## Wzmocniona wersja (zlecenie „Polowanie na elitę”): więcej pancerza, złota poświata.
var is_elite: bool = false

var _dead: bool = false
var _health: HealthComponent
var _player: Player
var _rig: Node3D
var _parts: Dictionary = {}
var _eye_material: StandardMaterial3D
var _muzzle: Node3D
var _spawn_transform: Transform3D
var _fire_cooldown: float = 1.0
var _telegraph_left: float = 0.0
var _burst_left: int = 0
var _shot_timer: float = 0.0
var _sees_player: bool = false
var _sight_timer: float = 0.0
var _unseen_time: float = 0.0
var _part_health_mult: float = 1.0
var _eye_color: Color = COLOR_CYAN
## Odrzut: pozostały czas oszołomienia, prędkość i wysokość, z której poleciał.
var _stun_left: float = 0.0
var _knock_velocity: Vector3 = Vector3.ZERO
var _knock_start_y: float = 0.0
## Telekineza: trzymany przez gracza (bez AI) albo rzucony (uderzenie rani).
var _held: bool = false
var _thrown: bool = false
var _hold_target: Vector3 = Vector3.ZERO
## Wabik, z którym wróg teraz walczy (null = gracz).
var _decoy: PsiDecoy
## Przejęcie: pozostały czas (0 = własna maszyna), wróg, w którego teraz celuje.
var _hijack_left: float = 0.0
var _hijack_duration: float = 0.0
var _ally_target: Enemy
## Jazda na maszynie: gracz wisi na lince zaczepionej o tego wroga (maszyna nie strzela, próbuje go zrzucić).
var _ridden: bool = false


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 1
	_create_collision()
	_health = HealthComponent.new()
	_health.max_health = max_health
	add_child(_health)
	_health.damaged.connect(func(amount: float, _from: Vector3) -> void: EventBus.enemy_damaged.emit(self, amount))
	_spawn_transform = global_transform
	_rebuild()


func is_alive() -> bool:
	return not _dead and _health.is_alive()


func get_health_ratio() -> float:
	return _health.get_ratio()


func get_health() -> float:
	return _health.health


## Egzekucja (perk katany): rozbrojony albo ledwo żywy (zdrowie ≤ `threshold`) wróg ginie od jednego cięcia.
func can_be_executed(threshold: float) -> bool:
	return is_alive() and (not is_armed or get_health_ratio() <= threshold)


func get_part(part_name: StringName) -> EnemyPart:
	return _parts.get(part_name) as EnemyPart


## Punkt, w który celują inni (doskok katany, łup).
## Zamienia wroga w elitę. Wołać przed dodaniem do drzewa.
func make_elite(health_mult: float, damage_mult: float) -> void:
	is_elite = true
	max_health *= health_mult
	shot_damage *= damage_mult
	_part_health_mult = maxf(1.0, health_mult * 0.6)
	_eye_color = COLOR_ELITE
	respawn_time = 0.0


func get_aim_point() -> Vector3:
	return global_position + Vector3(0, 1.2, 0)


## Wołane przez `EnemyPart.apply_hit`. Uzupełnia `result` o śmierć.
func on_part_hit(part: EnemyPart, result: HitResult, normal: Vector3, impulse: Vector3) -> void:
	_alert()
	Fx.damage_number(result.position, result.damage, result.is_crit)
	if result.part_destroyed:
		_break_part(part, normal, impulse)
		if _part_kills(part):
			result.killed = true
	if not result.killed:
		_health.take_damage(result.damage, result.position)
		result.killed = not _health.is_alive()
	if result.killed:
		_die(impulse)


# --- do nadpisania ----------------------------------------------------------

func _create_collision() -> void:
	pass


func _build_body() -> void:
	pass


## Czy zniszczenie tej części zabija (domyślnie: strefy krytyczne).
func _part_kills(part: EnemyPart) -> bool:
	return part.is_crit_zone


func _on_part_broken(_part: EnemyPart) -> void:
	pass


func _on_respawn() -> void:
	pass


func _on_died() -> void:
	pass


func _get_eye_position() -> Vector3:
	return global_position + Vector3(0, 1.66, 0)


func _can_fire() -> bool:
	return is_armed and _sees_player


## Kierunek strzału przed rozrzutem: domyślnie prosto w gracza (wieżyczka: wzdłuż lufy).
func _shot_direction(from: Vector3) -> Vector3:
	return (_target_pos() + Vector3(0, 1.1, 0) - from).normalized()


## Czy parada odbija ten atak z powrotem (strzał); pies gryzie, więc nie.
func parry_reflects() -> bool:
	return true


## Gracz sparował atak: przerwana seria i chwila przerwy przed następną.
func on_parried(stagger: float) -> void:
	_alert()
	_stop_firing()
	_fire_cooldown = maxf(_fire_cooldown, stagger)
	_set_eye_glow(1.0, Color(1.0, 0.5, 0.12))


## Odrzut i oszołomienie (psi-pchnięcie): wróg leci bez kontroli; z krawędzi dachu spada i się rozbija.
func apply_push(impulse: Vector3, stun: float, damage: float) -> void:
	if not is_alive():
		return
	_alert()
	if damage > 0.0:
		var point: Vector3 = get_aim_point()
		Fx.damage_number(point, damage, false)
		_health.take_damage(damage, point)
		if not _health.is_alive():
			_die(impulse)
			return
	if knockback_resist >= 1.0:
		return
	_stop_firing()
	_knock_velocity = impulse * (1.0 - knockback_resist)
	_stun_left = maxf(_stun_left, stun * (1.0 - knockback_resist * 0.5))
	_knock_start_y = global_position.y
	_set_eye_glow(1.0, Color(0.78, 0.5, 1.0))


## Czarna dziura: wróg leci z prędkością `pull` bez AI (jak po odrzucie); wołane co klatkę, nadpisuje lot.
## Wysokość upadku liczy się od miejsca, w którym pole go złapało. `damage` > 0 = obrażenia tej klatki.
func apply_pull(pull: Vector3, stun: float, damage: float = 0.0) -> void:
	if not is_alive() or _held:
		return
	_alert()
	if damage > 0.0:
		var point: Vector3 = get_aim_point()
		Fx.damage_number(point, damage, false)
		_health.take_damage(damage, point)
		if not _health.is_alive():
			_die(pull)
			return
	if knockback_resist >= 1.0:
		return
	_stop_firing()
	if _stun_left <= 0.0:
		_knock_start_y = global_position.y
	_knock_velocity = pull * (1.0 - knockback_resist)
	_stun_left = maxf(_stun_left, stun)


func is_stunned() -> bool:
	return _stun_left > 0.0


## Telekineza: chwyt (wróg wisi bez AI, aż `throw`).
func grab() -> void:
	if not is_alive():
		return
	_alert()
	_stop_firing()
	_held = true
	_thrown = false
	_stun_left = maxf(_stun_left, 0.1)
	_knock_velocity = Vector3.ZERO
	_hold_target = global_position
	_set_eye_glow(1.0, PsiAbilities.COLOR_PSI)


func is_held() -> bool:
	return _held


func is_thrown() -> bool:
	return _thrown


## Punkt, w którym ma wisieć środek trzymanego wroga (`get_aim_point`).
func set_hold_point(point: Vector3) -> void:
	_hold_target = point - (get_aim_point() - global_position)


## Rzut z telekinezy: lot jak po odrzucie, uderzenie w ścianę albo wroga rani (`_on_throw_impact`).
func throw(launch: Vector3, stun: float) -> void:
	if not _held:
		return
	_held = false
	if not is_alive():
		return
	_thrown = true
	_knock_velocity = launch
	_stun_left = maxf(stun, 0.2)
	_knock_start_y = global_position.y
	collision_mask = 1 | 4


## Wabik: czy wróg walczy teraz z iluzją.
func is_targeting_decoy() -> bool:
	return _decoy != null and is_instance_valid(_decoy) and _decoy.is_active()


## Stopy celu: przejęta maszyna celuje we wroga, inne w wabik albo gracza.
func _target_pos() -> Vector3:
	if _has_ally_target():
		return _ally_target.get_aim_point() - Vector3(0, 1.1, 0)
	return _decoy.global_position if is_targeting_decoy() else _player.global_position


## Oko celu (linia wzroku): wróg (przejęcie), wabik albo kamera gracza.
func _target_eye() -> Vector3:
	if _has_ally_target():
		return _ally_target.get_aim_point()
	return _decoy.get_eye() if is_targeting_decoy() else _player.camera.global_position


func _target_velocity() -> Vector3:
	if _has_ally_target():
		return _ally_target.velocity
	return Vector3.ZERO if is_targeting_decoy() else _player.velocity


# --- jazda na maszynie (perk mobilności) --------------------------------------

## Czy linka może się zaczepić o tę maszynę jak o ruchomą kotwicę (dron, mech).
func can_be_ridden() -> bool:
	return false


func is_ridden() -> bool:
	return _ridden and is_alive()


## Gracz zaczepił linkę (true) albo linka się zerwała (false).
func set_ridden(value: bool) -> void:
	_ridden = value
	if value and is_alive():
		_alert()
		_stop_firing()
	elif not value and is_alive():
		_set_eye_glow(0.0)


# --- przejęcie (psionika) -----------------------------------------------------

## Czy psionik może przejąć tę maszynę (wieżyczka, dron).
func can_be_hijacked() -> bool:
	return false


func is_hijacked() -> bool:
	return _hijack_left > 0.0 and is_alive()


func get_hijack_left() -> float:
	return _hijack_left if is_alive() else 0.0


func get_hijack_ratio() -> float:
	return clampf(_hijack_left / _hijack_duration, 0.0, 1.0) if _hijack_duration > 0.0 else 0.0


## Wróg, w którego celuje przejęta maszyna (null = nikt).
func get_ally_target() -> Enemy:
	return _ally_target if _has_ally_target() else null


## Maszyna przez `duration` s strzela do innych wrogów (nigdy do gracza), potem się przeciąża i wybucha.
func hijack(duration: float) -> void:
	if not is_alive():
		return
	_hijack_left = duration
	_hijack_duration = duration
	_ally_target = null
	_decoy = null
	_stop_firing()
	is_alert = true
	_unseen_time = 0.0
	_sees_player = false
	_sight_timer = 0.0
	_fire_cooldown = 0.3
	_eye_color = COLOR_HIJACK
	_set_eye_glow(0.6)


func _has_ally_target() -> bool:
	return _hijack_left > 0.0 and _ally_target != null and is_instance_valid(_ally_target) \
			and _ally_target.is_alive()


## Co klatkę zamiast zwykłego wzroku: odliczanie do przeciążenia i najbliższy widoczny wróg jako cel.
func _update_hijack(delta: float) -> void:
	_hijack_left -= delta
	if _hijack_left <= 0.0:
		_overload()
		return
	_sight_timer -= delta
	if _sight_timer > 0.0 and _has_ally_target():
		return
	_sight_timer = HIJACK_RETARGET
	_ally_target = _find_ally_target()
	_sees_player = _ally_target != null
	_unseen_time = 0.0
	is_alert = true


func _find_ally_target() -> Enemy:
	var eye: Vector3 = _get_eye_position()
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var best: Enemy = null
	var best_dist: float = track_range
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy == self or not enemy.is_alive() or enemy.is_hijacked():
			continue
		var dist: float = eye.distance_to(enemy.get_aim_point())
		if dist >= best_dist:
			continue
		var query := PhysicsRayQueryParameters3D.create(eye, enemy.get_aim_point(), 1, [get_rid(), enemy.get_rid()])
		if not space.intersect_ray(query).is_empty():
			continue
		best = enemy
		best_dist = dist
	return best


## Strzał przejętej maszyny: trafia części innych wrogów (× `hijack_damage_mult`), gracza nigdy.
func _shoot_ally() -> void:
	var from: Vector3 = _muzzle.global_position
	var dir: Vector3 = Fx.random_in_cone(_shot_direction(from), deg_to_rad(base_spread_deg))
	var end: Vector3 = from + dir * 150.0
	var exclude: Array[RID] = [get_rid()]
	for part: EnemyPart in _parts.values():
		exclude.append(part.get_rid())
	var query := PhysicsRayQueryParameters3D.create(from, end, 1 | 8, exclude)
	query.collide_with_areas = true
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		end = hit["position"] as Vector3
		var part := hit["collider"] as EnemyPart
		if part != null and part.get_enemy() != self:
			part.apply_hit(shot_damage * Inventory.get_psi_data().hijack_damage_mult, end, -dir, dir, 2.0)
		else:
			Fx.sparks(end, hit["normal"] as Vector3, COLOR_HIJACK, 6, 4.0, 0.035, 0.25)
	Fx.tracer(from, end, COLOR_HIJACK, 0.03, 0.1)
	Fx.flash_light(from, COLOR_HIJACK, 2.5, 5.0, 0.06)
	Fx.play_sound_3d(Fx.ENEMY_SHOT, from, -2.0, 0.06)


## Koniec przejęcia: maszyna się przeciąża i wybucha (rani i odrzuca wrogów obok; łup jak po zabiciu).
func _overload() -> void:
	var data: PsiData = Inventory.get_psi_data()
	var center: Vector3 = get_aim_point()
	_hijack_left = 0.0
	_ally_target = null
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy == self or not enemy.is_alive():
			continue
		var offset: Vector3 = enemy.get_aim_point() - center
		var dist: float = offset.length()
		if dist > data.hijack_blast_radius:
			continue
		var falloff: float = lerpf(1.0, 0.5, dist / data.hijack_blast_radius)
		var away := Vector3(offset.x, 0.0, offset.z)
		away = away.normalized() if away.length_squared() > 0.01 else Vector3.FORWARD
		enemy.apply_push(away * 9.0 + Vector3.UP * 4.0, 0.8, data.hijack_blast_damage * falloff)
	Fx.sparks(center, Vector3.UP, COLOR_HIJACK, 50, 14.0, 0.08, 0.6)
	Fx.flash_light(center, COLOR_HIJACK, 14.0, data.hijack_blast_radius * 3.0, 0.35)
	_die(Vector3.UP * 4.0)


## Alarm z zewnątrz (np. od towarzysza ze stada).
func alert() -> void:
	if is_alive():
		_alert()


## Przywraca martwego wroga w miejscu startu (posterunek odbity przez korporację).
func revive() -> void:
	if _dead:
		_respawn()


# --- Dev / cheats ------------------------------------------------------------

## Natychmiastowe zniszczenie (tryb deweloperski) zwykłą drogą obrażeń: łup, XP i ładunek ultimate jak zawsze.
func kill_instantly() -> void:
	if is_alive():
		apply_push(Vector3.ZERO, 0.0, get_health() + 1.0)


# --- wspólna logika ---------------------------------------------------------

func _find_player() -> bool:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Player
	return _player != null


func _alert() -> void:
	_unseen_time = 0.0
	if not is_alert:
		is_alert = true
		_fire_cooldown = maxf(_fire_cooldown, reaction_time)


## Gracz w bazie oporu albo martwy: maszyny go nie widzą i nie gonią (baza = bezpieczna strefa).
## Tryb deweloperski: `DevCheats.enemies_blind` = gracz niewidzialny wszędzie.
func _player_safe() -> bool:
	return Inventory.in_base or not _player.health.is_alive() or DevCheats.enemies_blind


## Wróg traci gracza: przestaje strzelać i wraca do zwykłego zachowania.
func _calm() -> void:
	is_alert = false
	_sees_player = false
	_unseen_time = 0.0
	_stop_firing()
	_on_calm()


## Haczyk dla podklas: wróg się uspokoił.
func _on_calm() -> void:
	pass


## Lot po odrzucie: podklasy wołają na początku `_physics_process` i kończą klatkę, gdy zwraca true.
func _update_knockback(delta: float) -> bool:
	if _held:
		var follow: Vector3 = (_hold_target - global_position) * HOLD_FOLLOW
		velocity = follow.limit_length(HOLD_MAX_SPEED)
		move_and_slide()
		return true
	if _stun_left <= 0.0:
		return false
	_stun_left -= delta
	var floating: bool = motion_mode == MOTION_MODE_FLOATING
	if floating:
		_knock_velocity *= exp(-2.5 * delta)
	elif is_on_floor() and _knock_velocity.y <= 0.0:
		_knock_velocity.y = 0.0
		var horizontal := Vector3(_knock_velocity.x, 0.0, _knock_velocity.z).move_toward(Vector3.ZERO, 16.0 * delta)
		_knock_velocity.x = horizontal.x
		_knock_velocity.z = horizontal.z
	else:
		_knock_velocity.y -= KNOCKBACK_GRAVITY * delta
	velocity = _knock_velocity
	var launch: Vector3 = _knock_velocity
	move_and_slide()
	if _thrown and _check_throw_impact(launch):
		return true
	if not floating:
		_knock_velocity.x = velocity.x
		_knock_velocity.z = velocity.z
	if global_position.y < _knock_start_y - KNOCKBACK_FALL_DEATH:
		_stun_left = 0.0
		_die(Vector3.DOWN * 5.0)
		return true
	if _stun_left <= 0.0:
		velocity = Vector3.ZERO
		_end_throw()
		_set_eye_glow(0.0)
	return true


## Rzucony wróg uderzył w coś: obrażenia z prędkości uderzenia (podłoga liczy się tylko pionowo).
func _check_throw_impact(launch: Vector3) -> bool:
	for i: int in get_slide_collision_count():
		var collision: KinematicCollision3D = get_slide_collision(i)
		var normal: Vector3 = collision.get_normal()
		var speed: float = -launch.y if normal.y > 0.7 else launch.dot(-normal)
		if speed < THROW_MIN_IMPACT_SPEED:
			continue
		var damage: float = speed * Inventory.get_psi_data().tk_impact_per_speed
		var point: Vector3 = collision.get_position()
		Fx.sparks(point, normal, PsiAbilities.COLOR_PSI, 24, 8.0, 0.05, 0.4)
		Fx.play_sound_3d(Fx.PART_BREAK, point, 2.0, 0.1)
		var other := collision.get_collider() as Enemy
		if other != null and other.is_alive():
			# Rzut we wroga: obaj obrywają, trafiony leci dalej.
			other.apply_push(launch * 0.6 + Vector3.UP * 3.0, 1.0, damage)
		_end_throw()
		_knock_velocity = launch * 0.15
		var center: Vector3 = get_aim_point()
		Fx.damage_number(center, damage, false)
		_health.take_damage(damage, center)
		if not _health.is_alive():
			_stun_left = 0.0
			_die(launch * 0.3)
			return true
		return false
	return false


func _end_throw() -> void:
	_thrown = false
	collision_mask = 1


## Zasięg wykrycia spokojnego wroga (Zakrzywienie światła gracza go skraca).
func get_sight_range() -> float:
	return sight_range * (1.0 - Inventory.get_skill_value(&"psi_light_bend"))


func _update_sight(delta: float) -> void:
	if _hijack_left > 0.0:
		_update_hijack(delta)
		return
	_sight_timer -= delta
	if _sight_timer > 0.0:
		return
	_sight_timer = 0.15
	if _player_safe():
		if is_alert:
			_calm()
		_sees_player = false
		return
	var eye: Vector3 = _get_eye_position()
	# Wabik w zasięgu i w polu widzenia ma pierwszeństwo przed graczem (`_sees_player` = widzi cel).
	_decoy = PsiDecoy.find_for(self, eye)
	if _decoy != null:
		_sees_player = true
		_alert()
		return
	var target: Vector3 = _player.camera.global_position
	_sees_player = false
	if eye.distance_to(target) <= (track_range if is_alert else get_sight_range()):
		var query := PhysicsRayQueryParameters3D.create(eye, target, 1, [get_rid()])
		_sees_player = get_world_3d().direct_space_state.intersect_ray(query).is_empty()
	if _sees_player:
		_alert()
	elif is_alert:
		_unseen_time += 0.15
		if _unseen_time > forget_time:
			_calm()


## Ostrzeżenie okiem, potem seria. Wołane co klatkę, gdy wróg walczy.
func _update_weapon(delta: float) -> void:
	if not is_armed or _ridden:
		return
	if _burst_left > 0:
		_shot_timer -= delta
		if _shot_timer <= 0.0:
			_shoot()
			_burst_left -= 1
			_shot_timer = shot_interval
			if _burst_left == 0:
				_fire_cooldown = randf_range(burst_cooldown_min, burst_cooldown_max)
				_set_eye_glow(0.0)
		return
	if _telegraph_left > 0.0:
		_telegraph_left -= delta
		_set_eye_glow(1.0 - _telegraph_left / telegraph_time)
		if _telegraph_left <= 0.0:
			_burst_left = shots_per_burst
			_shot_timer = 0.0
		return
	_fire_cooldown -= delta
	if _fire_cooldown <= 0.0 and _can_fire():
		_telegraph_left = telegraph_time


func _stop_firing() -> void:
	_burst_left = 0
	_telegraph_left = 0.0
	_set_eye_glow(0.0)


func _shoot() -> void:
	if is_hijacked():
		_shoot_ally()
		return
	var from: Vector3 = _muzzle.global_position
	var spread: float = base_spread_deg + spread_per_speed_deg * _target_velocity().length()
	var dir: Vector3 = Fx.random_in_cone(_shot_direction(from), deg_to_rad(spread))
	var end: Vector3 = from + dir * 150.0
	var query := PhysicsRayQueryParameters3D.create(from, end, 1 | 2, [get_rid()])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	var victim: Player = null
	var normal: Vector3 = -dir
	if not hit.is_empty():
		end = hit["position"] as Vector3
		victim = hit["collider"] as Player
		normal = hit["normal"] as Vector3
	# Wabik po drodze przyjmuje strzał; bariera kinetyczna gracza go zatrzymuje.
	var decoy_hit: Dictionary = PsiDecoy.segment_hit(get_tree(), from, end)
	var caught: Vector3 = Vector3.INF
	if not decoy_hit.is_empty():
		end = decoy_hit["point"] as Vector3
		(decoy_hit["decoy"] as PsiDecoy).take_hit(shot_damage)
		Fx.sparks(end, -dir, PsiDecoy.COLOR, 8, 4.0, 0.035, 0.25)
	else:
		caught = _player.psi.catch_shot(self, from, end, shot_damage)
	if caught.is_finite():
		end = caught
	elif not decoy_hit.is_empty():
		pass
	elif victim != null:
		victim.take_damage(shot_damage, from, self)
	elif not hit.is_empty():
		Fx.sparks(end, normal, COLOR_CYAN, 6, 4.0, 0.035, 0.25)
	Fx.tracer(from, end, COLOR_CYAN, 0.025, 0.09)
	Fx.flash_light(from, COLOR_CYAN, 2.5, 5.0, 0.06)
	Fx.play_sound_3d(Fx.ENEMY_SHOT, from, -2.0, 0.06)


## `color` przezroczysty = kolor oka tego wroga (cyjan, u elity złoty).
func _set_eye_glow(amount: float, color: Color = Color(0, 0, 0, 0)) -> void:
	if color.a == 0.0:
		color = _eye_color
	_eye_material.emission_energy_multiplier = lerpf(2.0, 9.0, amount)
	_eye_material.emission = color.lerp(Color(1, 1, 1), amount * 0.6)
	_eye_material.albedo_color = color


func _break_part(part: EnemyPart, normal: Vector3, impulse: Vector3) -> void:
	var fling: Vector3 = impulse + normal * 2.0 + Vector3.UP * 3.0
	Fx.sparks(part.global_position, normal, COLOR_FIRE, 30, 9.0, 0.06, 0.5)
	Fx.play_sound_3d(Fx.PART_BREAK, part.global_position, 2.0, 0.08)
	part.detach(fling)
	_on_part_broken(part)


func _die(impulse: Vector3) -> void:
	if _dead:
		return
	_dead = true
	_held = false
	_thrown = false
	_stop_firing()
	var center: Vector3 = get_aim_point()
	for part: EnemyPart in _parts.values():
		if part.destroyed:
			part.seal()
			continue
		var outward: Vector3 = (part.global_position - center).normalized()
		part.detach(impulse * 0.6 + outward * randf_range(3.0, 6.0) + Vector3.UP * randf_range(2.0, 5.0))
	Fx.sparks(center, Vector3.UP, COLOR_FIRE, 60, 12.0, 0.07, 0.7)
	Fx.sparks(center, Vector3.UP, COLOR_CYAN, 30, 8.0, 0.05, 0.5)
	Fx.flash_light(center, Color(1.0, 0.6, 0.3), 8.0, 12.0, 0.25)
	Fx.play_sound_3d(Fx.KILL_BOOM, center, 4.0, 0.06, 200.0)
	collision_layer = 0
	velocity = Vector3.ZERO
	_on_died()
	died.emit()
	EventBus.enemy_killed.emit(self, _player)
	if respawn_time > 0.0:
		get_tree().create_timer(respawn_time, false).timeout.connect(_respawn)


func _respawn() -> void:
	global_transform = _spawn_transform
	velocity = Vector3.ZERO
	_health.reset()
	_dead = false
	_stun_left = 0.0
	_held = false
	_thrown = false
	collision_mask = 1
	_decoy = null
	_hijack_left = 0.0
	_ally_target = null
	_ridden = false
	_eye_color = COLOR_ELITE if is_elite else COLOR_CYAN
	is_armed = true
	is_alert = false
	_fire_cooldown = 1.0
	_telegraph_left = 0.0
	_burst_left = 0
	collision_layer = 4
	_on_respawn()
	_rebuild()


func _rebuild() -> void:
	if _rig != null:
		_rig.queue_free()
	_parts.clear()
	_rig = Node3D.new()
	add_child(_rig)
	_eye_material = StandardMaterial3D.new()
	_eye_material.albedo_color = _eye_color
	_eye_material.emission_enabled = true
	_eye_material.emission = _eye_color
	_eye_material.emission_energy_multiplier = 2.0
	_build_body()
	if is_elite:
		var halo := OmniLight3D.new()
		halo.light_color = COLOR_ELITE
		halo.light_energy = 2.0
		halo.omni_range = 4.0
		halo.position = get_aim_point() - global_position if is_inside_tree() else Vector3.UP
		_rig.add_child(halo)


func _add_part(part_name: StringName, pos: Vector3, size: Vector3, mult: float, crit: bool,
		health: float) -> EnemyPart:
	var part := EnemyPart.new()
	part.position = pos
	_rig.add_child(part)
	part.setup(self, part_name, size, mult, crit, health * _part_health_mult if health > 0.0 else health)
	part.visual = Node3D.new()
	part.add_child(part.visual)
	part.flash_material = _material(COLOR_ELITE_BODY if is_elite else COLOR_BODY)
	_parts[part_name] = part
	return part


func _add_mesh(part: EnemyPart, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	part.visual.add_child(node)
	return node


## Model wroga z Blendera (`.glb`, wczytany raz i trzymany w pamięci podręcznej). Zwraca nową
## instancję poza drzewem: z niej `_attach_model_node` przenosi węzły do części. Konwencja modelu:
## jednostki = metry, początek w stopach wroga, przód = -Z, siatki w układzie wroga (w pozycji
## spoczynkowej), a każdy węzeł najwyższego poziomu nazywa się jak część (`head`, `arm_r`, `rotor_0`…).
func _load_model(path: String) -> Node3D:
	var scene: PackedScene = _model_cache.get(path) as PackedScene
	if scene == null:
		scene = load(path) as PackedScene
		_model_cache[path] = scene
	return scene.instantiate() as Node3D if scene != null else null


## Przenosi węzeł `node_name` modelu do `part.visual`, tak żeby w pozycji spoczynkowej części
## stał tam, gdzie w Blenderze (siatki są w układzie wroga, a `visual` siedzi w `part.position`).
## Materiały o nazwach `body` / `dark` / `glow` dostają odpowiednio materiał części (błysk trafienia,
## kolor elity), `dark` i materiał oka (ostrzeżenie, przejęcie); pozostałe zostają z modelu.
## Zwraca przeniesiony węzeł (null, gdy modelu albo węzła nie ma).
func _attach_model_node(model: Node3D, node_name: String, part: EnemyPart, dark: Material) -> Node3D:
	if model == null:
		return null
	var node: Node3D = model.find_child(node_name, true, false) as Node3D
	if node == null:
		push_warning("%s: brak węzła modelu „%s”" % [name, node_name])
		return null
	var rest: Transform3D = _model_transform(model, node)
	node.get_parent().remove_child(node)
	node.owner = null
	part.visual.add_child(node)
	node.transform = Transform3D(Basis.IDENTITY, -part.position) * rest
	for mesh_node: Node in [node] + node.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = mesh_node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i: int in mi.mesh.get_surface_count():
			var mat: Material = mi.mesh.surface_get_material(i)
			var mat_name: String = mat.resource_name if mat != null else ""
			if mat_name.begins_with("body"):
				mi.set_surface_override_material(i, part.flash_material)
			elif mat_name.begins_with("dark"):
				mi.set_surface_override_material(i, dark)
			elif mat_name.begins_with("glow"):
				mi.set_surface_override_material(i, _eye_material)
	return node


## Znacznik z modelu (pusty obiekt w Blenderze, np. `muzzle`) jako punkt w układzie wroga.
func _model_point(model: Node3D, node_name: String) -> Vector3:
	var node: Node3D = model.find_child(node_name, true, false) as Node3D if model != null else null
	return _model_transform(model, node).origin if node != null else Vector3.ZERO


func _model_transform(model: Node3D, node: Node3D) -> Transform3D:
	var t: Transform3D = Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != model:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.55
	mat.metallic = 0.4
	mat.emission_enabled = true
	mat.emission_energy_multiplier = 0.0
	return mat
