class_name MeleeWeapon
extends Weapon
## Broń biała (katana): kombinacja trzech cięć, doskok do wroga pod celownikiem,
## premia do obrażeń za prędkość (cięcie z wahadła) i blok pod prawym przyciskiem.
## Idealna parada: blok wciśnięty tuż przed trafieniem odbija pocisk do strzelca (pies dostaje odrzut).
## Cięcie w locie: w powietrzu z linką albo w szybkim locie — szeroki zamach, który przez chwilę tnie
## wszystko wokół gracza, z premią za prędkość.
## Perki drzewka: Dalszy doskok (`melee_long_lunge`), Ściana stali (`melee_steel_wall`),
## Kontra (`melee_riposte`: po paradzie następne cięcie jest natychmiastowe i krytyczne),
## Kombinacja powstaje tylko z kolejnych kliknięć (trzymanie ognia nie powtarza cięć).
## Ładowany cios (`melee_charged`: trzymanie po cięciu ładuje potężny cios),
## Egzekucja (`melee_execute`: rozbrojony albo ledwo żywy wróg ginie od jednego cięcia)
## i Łańcuch (`melee_chain`: po zabiciu następne cięcie doskakuje daleko i obraca kamerę do celu).
## Rzut kataną (`melee_throw`): przeładowanie rzuca ostrze jak bumerang (`KatanaThrow`), ponowne przywołuje.
## Cięcie trafia w część wroga najbliższą celownikowi, więc da się celować w głowę
## albo odcinać ramiona. Model w dłoni złożony z brył (do czasu modelu z Blendera).

signal parried(source: Node3D)
signal air_slash_started()
## Kontra: cięcie po idealnej paradzie trafiło.
signal riposte_landed()
## Egzekucja: cięcie zabiło wroga od razu (zwrot gazu i tarczy).
signal executed(enemy: Enemy)
## Łańcuch: doskok do kolejnego wroga.
signal chain_started(target: Enemy)
## Ładowany cios: wypuszczony (moc = mnożnik obrażeń).
signal charged_strike(power: float)
## Rzut kataną: ostrze wyleciało / wróciło do dłoni.
signal thrown()
signal throw_caught()

const HIT_MASK: int = 8
const COLOR_STEEL := Color(0.78, 0.8, 0.83)
const COLOR_DARK := Color(0.08, 0.08, 0.09)
const COLOR_EDGE := Color(1.0, 0.5, 0.12)
const COLOR_SPARK := Color(1.0, 0.65, 0.25)
const WINDUP: float = 0.25
const TRAIL_FADE: float = 0.18
const MOBILE_LUNGE_CONE_MULT: float = 1.6
const COLOR_PARRY := Color(1.0, 0.85, 0.5)
## Kontra: tyle sekund po paradzie czeka natychmiastowe cięcie.
const RIPOSTE_WINDOW: float = 2.0
## Ściana stali od poz. 2: szerszy łuk bloku.
const STEEL_WALL_ARC_MULT: float = 1.35
## Ładowany cios: od `CHARGE_MIN` s trzymania puszczenie zadaje cios, pełna moc po `CHARGE_TIME` s.
const CHARGE_MIN: float = 0.3
const CHARGE_TIME: float = 1.0
const CHARGE_MOVE_MULT: float = 0.7
## Ładowany cios szybciej niszczy pancerz części i nie słabnie na płytach (mnożnik części co najmniej 1).
const CHARGE_PART_MULT: float = 3.0
const CHARGE_FORCE_MULT: float = 2.5
## Cięcie ładowanego ciosu (z góry) i poza ładowania: ostrze uniesione pionowo z prawej, krawędzią do środka.
const CHARGED_SLASH: int = 2
const CHARGE_POSE: Array[Vector3] = [Vector3(0.4, -0.4, -0.62), Vector3(-0.25, 0.9, -0.3), Vector3(-1.0, -0.2, -0.4)]
## Kliknięcie w trakcie cięcia czeka tyle sekund na następne (kombinacja z perkiem ładowanego ciosu).
const FIRE_BUFFER: float = 0.35
## Egzekucja: zwrot gazu i części pojemności tarczy.
const EXECUTE_GAS: float = 25.0
const EXECUTE_SHIELD_FRACTION: float = 0.3
const COLOR_EXECUTE := Color(1.0, 0.2, 0.15)
## Łańcuch: okno po zabiciu, stożek doskoku, przyspieszenie i obrót kamery do celu.
const CHAIN_WINDOW: float = 1.5
const CHAIN_CONE_DEG: float = 75.0
const CHAIN_SPEED_MULT: float = 1.3
const CHAIN_TURN_RATE: float = 18.0
## Najdłuższy czas doskoku (`Player.apply_lunge` ucina dłuższe).
const LUNGE_MAX_TIME: float = 0.38
## Rzut kataną: zasięg wg poziomu perku, prędkość lotu i powrotu, mnożnik obrażeń części (łatwo odcina),
## przerwa po złapaniu.
const THROW_RANGE: Array[float] = [0.0, 16.0, 20.0, 25.0]
const THROW_SPEED: float = 32.0
const THROW_RETURN_SPEED: float = 40.0
const THROW_PART_MULT: float = 2.5
const THROW_COOLDOWN: float = 0.35

## Pozy: pozycja dłoni, kierunek ostrza, kierunek, w który patrzy krawędź tnąca.
const IDLE_POSE: Array[Vector3] = [Vector3(0.3, -0.36, -0.5), Vector3(-0.3, 0.65, -0.7), Vector3(-0.2, 0.0, -1.0)]
const BLOCK_POSE: Array[Vector3] = [Vector3(0.22, -0.16, -0.45), Vector3(-1.0, 0.22, -0.25), Vector3(0.0, 0.3, -1.0)]
## Cięcia: start (dłoń, ostrze), koniec (dłoń, ostrze), obrót smugi (rad), odbicie smugi (±1).
const SLASHES: Array[Dictionary] = [
	{"from": Vector3(0.38, -0.12, -0.45), "from_dir": Vector3(1.0, 0.5, -0.6),
	"to": Vector3(-0.28, -0.32, -0.45), "to_dir": Vector3(-1.0, -0.25, -0.5), "roll": -0.25, "flip": 1.0},
	{"from": Vector3(-0.3, -0.32, -0.45), "from_dir": Vector3(-1.0, -0.3, -0.5),
	"to": Vector3(0.36, -0.1, -0.45), "to_dir": Vector3(1.0, 0.6, -0.5), "roll": 0.3, "flip": -1.0},
	{"from": Vector3(0.12, 0.02, -0.38), "from_dir": Vector3(0.1, 1.0, 0.35),
	"to": Vector3(0.04, -0.46, -0.5), "to_dir": Vector3(0.0, -0.6, -1.0), "roll": -1.45, "flip": 1.0},
]
## Cięcie w locie: szeroki poziomy zamach z prawej do lewej, ostrze daleko od ciała.
const AIR_SLASH: Dictionary = {"from": Vector3(0.5, -0.2, -0.3), "from_dir": Vector3(1.0, 0.1, 0.2),
	"to": Vector3(-0.45, -0.25, -0.35), "to_dir": Vector3(-1.0, 0.0, 0.1), "roll": 0.0, "flip": 1.0}

@export var data: MeleeData

## Indeks bieżącego cięcia w kombinacji (0..2).
var combo_index: int = 0

var _base_data: MeleeData

var _cooldown: float = 0.0
var _combo_timer: float = 0.0
## Postęp cięcia 0..1, -1 = brak cięcia.
var _swing_t: float = -1.0
var _swing_hit_done: bool = false
var _trail_alpha: float = 0.0
var _raise: float = 0.0
var _pivot: Node3D
var _trail: MeshInstance3D
var _trail_material: StandardMaterial3D
var _parry_left: float = 0.0
var _parry_cooldown: float = 0.0
## Postęp cięcia w locie 0..1, -1 = brak.
var _air_t: float = -1.0
var _air_cooldown: float = 0.0
## Wrogowie już trafieni bieżącym cięciem w locie (każdy raz).
var _air_hit: Array[Enemy] = []
## Kontra: pozostały czas na cięcie po paradzie i mnożnik bieżącego cięcia (1 = zwykłe).
var _riposte_left: float = 0.0
var _riposte_mult: float = 1.0
## Ładowany cios: czas ładowania (-1 = nie ładuje), mnożnik i flaga bieżącego cięcia.
var _charge_t: float = -1.0
var _strike_mult: float = 1.0
var _charged: bool = false
var _fire_queue: float = 0.0
## Stan ognia w poprzednim ticku (zbocze wciśnięcia także dla dotyku i testów, poza klatką fizyki).
var _fire_was_pressed: bool = false
## Łańcuch: pozostały czas na doskok i cel, do którego obraca się kamera.
var _chain_left: float = 0.0
var _chain_target: Enemy
var _edge_material: StandardMaterial3D
var _charge_sound: AudioStreamPlayer
var _thrown: KatanaThrow
var _throw_cooldown: float = 0.0
var _reload_was_pressed: bool = false
## Abordaż (hak w wroga): cel, mnożnik z perku i premia za prędkość lotu; cięcie po dolocie.
var _board_target: Enemy
var _board_mult: float = 1.0
var _board_speed_mult: float = 1.0


func _process(delta: float) -> void:
	if _pivot == null:
		return
	_update_viewmodel(delta * get_time_mult())


func setup(player: Player, camera: Camera3D) -> void:
	super.setup(player, camera)
	if data == null:
		data = load("res://resources/weapons/katana.tres") as MeleeData
	_base_data = data
	_build_model()
	_build_trail()
	_charge_sound = AudioStreamPlayer.new()
	_charge_sound.stream = Fx.KATANA_CHARGE
	_charge_sound.volume_db = -6.0
	_charge_sound.bus = &"Master"
	add_child(_charge_sound)


func tick(delta: float) -> void:
	_cooldown -= delta
	_combo_timer -= delta
	_parry_left -= delta
	_parry_cooldown -= delta
	_air_cooldown -= delta
	_riposte_left -= delta
	_chain_left -= delta
	_fire_queue -= delta
	_throw_cooldown -= delta
	var fire_pressed: bool = Input.is_action_pressed("fire")
	if fire_pressed and not _fire_was_pressed:
		_fire_queue = FIRE_BUFFER
	_fire_was_pressed = fire_pressed
	# Rzut kataną pod przeładowaniem (katana nie przeładowuje); ostrze w locie: R przywołuje, reszta czeka.
	var reload_pressed: bool = Input.is_action_pressed("reload")
	var reload_edge: bool = reload_pressed and not _reload_was_pressed
	_reload_was_pressed = reload_pressed
	if is_thrown():
		is_aiming = false
		_parry_left = 0.0
		_fire_queue = 0.0
		if reload_edge:
			_thrown.recall()
		return
	if reload_edge and can_throw():
		_throw()
		return
	if _board_target != null and not _player.is_lunging():
		_finish_board()
	if _charge_t >= 0.0 and Input.is_action_pressed("aim"):
		_cancel_charge()
	is_aiming = Input.is_action_pressed("aim") and _swing_t < 0.0 and _air_t < 0.0
	# Okno idealnej parady otwiera się w chwili podniesienia bloku.
	if is_aiming and Input.is_action_just_pressed("aim") and _parry_cooldown <= 0.0:
		_parry_left = data.parry_window
		_parry_cooldown = data.parry_cooldown
	if not is_aiming:
		_parry_left = 0.0
	_turn_to_chain_target(delta)

	if _air_t >= 0.0:
		_air_t += delta / data.air_slash_time
		_air_sweep()
		if _air_t >= 1.0:
			_air_t = -1.0
		return

	if _swing_t >= 0.0:
		_swing_t += delta / data.swing_time
		# Cięcie z doskokiem trafia dopiero po dolocie.
		if not _swing_hit_done and _player.is_lunging():
			_swing_t = minf(_swing_t, data.hit_moment * 0.99)
		if not _swing_hit_done and _swing_t >= data.hit_moment:
			_swing_hit_done = true
			_do_hit()
		if _swing_t >= 1.0:
			_swing_t = -1.0

	if _charge_t >= 0.0:
		_update_charge(delta)
		return
	_update_fire()


func equip() -> void:
	super.equip()
	_raise = 1.0
	_swing_t = -1.0
	_pivot.visible = not is_thrown()


func unequip() -> void:
	super.unequip()
	_swing_t = -1.0
	_air_t = -1.0
	_parry_left = 0.0
	_cancel_charge()
	_chain_target = null
	_board_target = null
	_trail_alpha = 0.0
	if _trail != null:
		_trail.visible = false


func get_display_name() -> String:
	return data.display_name


func get_kind() -> StringName:
	return &"katana"


func apply_mods(mods: Array[ModItem]) -> void:
	data = ModGenerator.apply_mods(_base_data, mods) as MeleeData


func is_swinging() -> bool:
	return _swing_t >= 0.0 or _air_t >= 0.0


## Czy czeka kontra (cięcie po idealnej paradzie).
func has_riposte() -> bool:
	return _riposte_left > 0.0


## Czy czeka doskok łańcucha (perk Łańcuch, po zabiciu cięciem).
func has_chain() -> bool:
	return _chain_left > 0.0 and Inventory.get_skill_level(&"melee_chain") > 0


func is_charging() -> bool:
	return _charge_t >= 0.0


## Postęp ładowania ciosu 0..1 (-1 = nie ładuje).
func get_charge_ratio() -> float:
	return clampf(_charge_t / CHARGE_TIME, 0.0, 1.0) if _charge_t >= 0.0 else -1.0


## Wrogowie, których Egzekucja zabije jednym cięciem (dla HUD-u): w zasięgu doskoku, przed graczem.
func get_execution_targets() -> Array[Enemy]:
	var targets: Array[Enemy] = []
	if not visible or Inventory.get_skill_level(&"melee_execute") <= 0:
		return targets
	var threshold: float = Inventory.get_skill_value(&"melee_execute")
	var reach: float = maxf(data.lunge_range * (1.0 + Inventory.get_skill_value(&"melee_long_lunge")),
			Inventory.get_skill_value(&"melee_chain") if has_chain() else 0.0)
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or not enemy.can_be_executed(threshold):
			continue
		var point: Vector3 = enemy.get_aim_point()
		if point.distance_to(_camera.global_position) <= reach and not _camera.is_position_behind(point):
			targets.append(enemy)
	return targets


## Rzut kataną: ostrze jest w locie (bez cięć i bloku, dopóki nie wróci).
func is_thrown() -> bool:
	return _thrown != null and is_instance_valid(_thrown)


func get_thrown_blade() -> KatanaThrow:
	return _thrown if is_thrown() else null


func can_throw() -> bool:
	return Inventory.get_skill_level(&"melee_throw") > 0 and not is_thrown() and _throw_cooldown <= 0.0 \
			and _swing_t < 0.0 and _air_t < 0.0 and _charge_t < 0.0


## Punkt, do którego wraca rzucone ostrze (dłoń przed kamerą).
func get_catch_point() -> Vector3:
	return _camera.global_position + _camera.global_basis * Vector3(0.3, -0.35, -0.4)


## Cięcie rzuconym ostrzem (woła `KatanaThrow`): pełne obrażenia × wartość perku, części odpadają łatwo.
func throw_hit(part: EnemyPart, point: Vector3, direction: Vector3) -> void:
	var damage: float = data.damage * maxf(1.0, Inventory.get_skill_value(&"melee_throw"))
	_cut(part, damage, point, -direction, direction, data.impact_force, data.part_damage_mult * THROW_PART_MULT)
	Fx.sparks(point, -direction, COLOR_SPARK, 26, 9.0, 0.05, 0.4)
	Fx.play_sound_3d(Fx.KATANA_HIT, point, -2.0, 0.08)


## Czy trwa okno idealnej parady.
func is_parrying() -> bool:
	return is_aiming and _parry_left > 0.0


func is_air_slashing() -> bool:
	return _air_t >= 0.0


## W powietrzu z zaczepioną linką albo w szybkim locie: „ogień” robi cięcie w locie.
func can_air_slash() -> bool:
	if _player == null or _player.is_on_floor() or _air_cooldown > 0.0:
		return false
	return _player.is_any_hook_attached() or _player.velocity.length() >= data.air_slash_min_speed


## Abordaż: gracz leci do wroga na lince, a dolot kończy się automatycznym cięciem × `mult`
## (premia jak za prędkość `speed`).
func board_strike(enemy: Enemy, mult: float, speed: float) -> void:
	_cancel_charge()
	_board_target = enemy
	_board_mult = mult
	_board_speed_mult = 1.0 + minf(data.max_speed_bonus, speed * data.speed_bonus_per_ms)


func is_boarding() -> bool:
	return _board_target != null


## Mnożnik obrażeń za prędkość gracza (cięcie w locie boli bardziej).
func get_speed_mult() -> float:
	return 1.0 + minf(data.max_speed_bonus, _player.velocity.length() * data.speed_bonus_per_ms)


func get_move_speed_mult() -> float:
	if _charge_t >= 0.0:
		return CHARGE_MOVE_MULT
	return data.block_move_mult if is_aiming else 1.0


func filter_damage(amount: float, from: Vector3, source: Node3D = null) -> float:
	if not is_aiming:
		return amount
	var to_source: Vector3 = from - _camera.global_position
	var forward: Vector3 = -_camera.global_basis.z
	var steel_wall: int = Inventory.get_skill_level(&"melee_steel_wall")
	var arc: float = data.block_arc_deg * (STEEL_WALL_ARC_MULT if steel_wall >= 2 else 1.0)
	if rad_to_deg(forward.angle_to(to_source)) > arc * 0.5:
		return amount
	var blade_point: Vector3 = _camera.global_position + forward * 0.6 + Vector3.DOWN * 0.1
	if _parry_left > 0.0 and source != null:
		_parry(source, blade_point, forward)
		return 0.0
	Fx.sparks(blade_point, -forward, COLOR_SPARK, 14, 6.0, 0.04, 0.3)
	Fx.play_sound(Fx.KATANA_BLOCK, -6.0, 0.1)
	_player.add_trauma(0.08)
	_raise = 0.15
	var mult: float = data.block_damage_mult
	if steel_wall > 0:
		mult = minf(mult, Inventory.get_skill_value(&"melee_steel_wall"))
	return amount * mult


## Idealna parada: zero obrażeń, odbity pocisk leci do strzelca, wróg traci rytm.
func _parry(source: Node3D, blade_point: Vector3, forward: Vector3) -> void:
	Fx.sparks(blade_point, -forward, COLOR_PARRY, 26, 9.0, 0.05, 0.4)
	Fx.sparks(blade_point, forward, Color(1, 1, 1), 12, 12.0, 0.03, 0.25)
	Fx.play_sound(Fx.KATANA_PARRY, -2.0, 0.05)
	Fx.hitstop(0.08, 0.05)
	_player.add_trauma(0.15)
	_raise = 0.25
	var enemy := source as Enemy
	if enemy != null and enemy.is_alive():
		if enemy.parry_reflects():
			_reflect_shot(enemy, blade_point)
		enemy.on_parried(data.parry_stagger)
	if Inventory.get_skill_level(&"melee_riposte") > 0:
		_riposte_left = RIPOSTE_WINDOW
		_cooldown = 0.0
	parried.emit(source)


func _reflect_shot(enemy: Enemy, blade_point: Vector3) -> void:
	var target: Vector3 = enemy.get_aim_point()
	var dir: Vector3 = (target - blade_point).normalized()
	var query := PhysicsRayQueryParameters3D.create(blade_point, target + dir * 2.0, 1 | HIT_MASK, [_player.get_rid()])
	query.collide_with_areas = true
	var hit: Dictionary = _player.get_world_3d().direct_space_state.intersect_ray(query)
	var end: Vector3 = target
	var part: EnemyPart = null
	if not hit.is_empty():
		end = hit["position"] as Vector3
		part = hit["collider"] as EnemyPart
	# Zasłona po drodze nie ratuje strzelca: odbity pocisk trafia w najbliższą celownikowi część.
	if part == null or part.get_enemy() != enemy:
		part = _closest_part(enemy, target)
		end = part.global_position if part != null else target
	Fx.tracer(blade_point, end, COLOR_PARRY, 0.03, 0.12)
	if part == null:
		return
	var result: HitResult = part.apply_hit(enemy.shot_damage * data.parry_reflect_mult, end, -dir, dir,
			data.impact_force)
	hit_landed.emit(result)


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


func _throw() -> void:
	var level: int = clampi(Inventory.get_skill_level(&"melee_throw"), 0, THROW_RANGE.size() - 1)
	var forward: Vector3 = -_camera.global_basis.z
	var origin: Vector3 = _camera.global_position + _camera.global_basis * Vector3(0.25, -0.2, -0.6)
	_thrown = KatanaThrow.new()
	Fx.container().add_child(_thrown)
	var exclude: Array[RID] = [_player.get_rid()]
	_thrown.setup(self, origin, forward, THROW_RANGE[level], THROW_SPEED, THROW_RETURN_SPEED, exclude)
	_thrown.caught.connect(_on_throw_caught)
	_pivot.visible = false
	_cancel_charge()
	_chain_target = null
	Fx.play_sound(Fx.KATANA_THROW, -2.0, 0.06)
	_player.add_trauma(0.1)
	thrown.emit()


func _on_throw_caught() -> void:
	_thrown = null
	_throw_cooldown = THROW_COOLDOWN
	_pivot.visible = true
	_raise = 0.6
	if visible:
		Fx.play_sound(Fx.KATANA_BLOCK, -10.0, 0.1)
	throw_caught.emit()


## Cięcie po dolocie abordażu: część wroga najbliższa graczowi, gdy jest w zasięgu (doskok mógł się skończyć
## wcześniej, np. na ścianie).
func _finish_board() -> void:
	var enemy: Enemy = _board_target
	_board_target = null
	combo_index = CHARGED_SLASH
	_swing_t = data.hit_moment
	_swing_hit_done = true
	_cooldown = data.attack_interval
	_show_trail(SLASHES[combo_index])
	Fx.play_sound(Fx.KATANA_SWING, -2.0, 0.1)
	if enemy == null or not is_instance_valid(enemy) or not enemy.is_alive():
		return
	var origin: Vector3 = _camera.global_position
	if origin.distance_to(enemy.get_aim_point()) > data.reach + 2.0:
		return
	var part: EnemyPart = _closest_part(enemy, origin)
	if part == null:
		return
	var point: Vector3 = part.global_position
	var dir: Vector3 = (point - origin).normalized()
	_cut(part, data.damage * _board_speed_mult * _board_mult, point, -dir, dir, data.impact_force * CHARGE_FORCE_MULT,
			data.part_damage_mult)
	Fx.sparks(point, -dir, COLOR_SPARK, 40, 12.0, 0.05, 0.45)
	Fx.play_sound(Fx.KATANA_HEAVY, 0.0, 0.08)
	_player.add_trauma(data.shake_on_hit * 2.0)
	Fx.hitstop(data.hitstop * 1.5, 0.05)


## Cięcie ultimate Tysiąc cięć: część wroga najbliższa kamerze, obrażenia cięcia × `damage_mult`,
## płyty pancerza nie osłabiają. Zwraca wynik (null = nie było czego ciąć).
func ult_cut(enemy: Enemy, damage_mult: float) -> HitResult:
	combo_index = (combo_index + 1) % SLASHES.size()
	_swing_t = data.hit_moment
	_swing_hit_done = true
	_show_trail(SLASHES[combo_index])
	Fx.play_sound(Fx.KATANA_SWING, -2.0, 0.12)
	if enemy == null or not is_instance_valid(enemy) or not enemy.is_alive():
		return null
	var origin: Vector3 = _camera.global_position
	var part: EnemyPart = _closest_part(enemy, origin)
	if part == null:
		return null
	var point: Vector3 = part.global_position
	var dir: Vector3 = (point - origin).normalized()
	var result: HitResult = _cut(part, data.damage * damage_mult, point, -dir, dir, data.impact_force,
			data.part_damage_mult, false, 1.0)
	Fx.sparks(point, -dir, COLOR_SPARK, 30, 11.0, 0.05, 0.4)
	Fx.play_sound(Fx.KATANA_HEAVY, -2.0, 0.1)
	return result


func _start_air_slash() -> void:
	_air_t = 0.0
	_air_hit.clear()
	_air_cooldown = data.air_slash_cooldown
	_cooldown = data.air_slash_time
	_combo_timer = 0.0
	var flat := Vector3(_player.velocity.x, 0.0, _player.velocity.z)
	var boost_dir: Vector3 = flat.normalized() if flat.length() > 1.0 else -_camera.global_basis.z
	_player.velocity += boost_dir * data.air_slash_boost
	_show_trail(AIR_SLASH)
	_trail.scale = Vector3(1.6, 1.0, 1.0)
	Fx.play_sound(Fx.KATANA_AIR_SLASH, -2.0, 0.08)
	_player.add_trauma(0.12)
	air_slash_started.emit()


## Co klatkę cięcia w locie: wszystko w promieniu wokół gracza, każdy wróg raz.
func _air_sweep() -> void:
	var center: Vector3 = _camera.global_position + Vector3.DOWN * 0.5
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = data.air_slash_radius
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, center)
	query.collision_mask = HIT_MASK
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var best_parts: Dictionary = {}
	var best_dist: Dictionary = {}
	for hit: Dictionary in space.intersect_shape(query, 32):
		var part := hit["collider"] as EnemyPart
		if part == null or part.destroyed:
			continue
		var enemy: Enemy = part.get_enemy()
		if enemy == null or not enemy.is_alive() or _air_hit.has(enemy):
			continue
		var dist: float = part.global_position.distance_to(center)
		if not best_dist.has(enemy) or dist < (best_dist[enemy] as float):
			best_dist[enemy] = dist
			best_parts[enemy] = part
	if best_parts.is_empty():
		return
	var damage: float = data.damage * data.air_slash_damage_mult * get_speed_mult()
	var cut_dir: Vector3 = _player.velocity.normalized() if _player.velocity.length() > 1.0 else -_camera.global_basis.z
	for enemy: Enemy in best_parts.keys():
		_air_hit.append(enemy)
		var part := best_parts[enemy] as EnemyPart
		var point: Vector3 = part.global_position
		var normal: Vector3 = (center - point).normalized()
		_cut(part, damage, point, normal, cut_dir, data.impact_force * 1.5, data.part_damage_mult)
		Fx.sparks(point, normal, COLOR_SPARK, 34, 10.0, 0.05, 0.45)
		Fx.sparks(point, cut_dir, Color(1, 1, 1), 14, 14.0, 0.03, 0.25)
	Fx.play_sound(Fx.KATANA_HIT, 0.0, 0.08)
	_player.add_trauma(data.shake_on_hit)
	Fx.hitstop(data.hitstop, 0.05)


func _start_swing() -> void:
	combo_index = (combo_index + 1) % SLASHES.size() if _combo_timer > 0.0 else 0
	_swing_t = 0.0
	_swing_hit_done = false
	_cooldown = data.attack_interval
	_combo_timer = data.attack_interval + data.combo_window
	_riposte_mult = 1.0
	_charged = false
	if _riposte_left > 0.0:
		# Kontra: cięcie od razu w chwili trafienia, bez zamachu.
		_riposte_left = 0.0
		_riposte_mult = maxf(1.0, Inventory.get_skill_value(&"melee_riposte"))
	Fx.play_sound(Fx.KATANA_SWING, -4.0, 0.12)
	# Z doskokiem cięcie czeka na dolot; wróg w zasięgu dostaje je od razu.
	if not _try_lunge() and _riposte_mult > 1.0:
		_swing_t = data.hit_moment


## Doskok do wroga pod celownikiem; true = gracz leci.
func _try_lunge() -> bool:
	var origin: Vector3 = _camera.global_position
	var forward: Vector3 = -_camera.global_basis.z
	var best_dist: float = INF
	var best_dir := Vector3.ZERO
	var best_enemy: Enemy = null
	# Dalszy doskok: większy zasięg i prędkość.
	var lunge_mult: float = 1.0 + Inventory.get_skill_value(&"melee_long_lunge")
	var lunge_range: float = data.lunge_range * lunge_mult
	var lunge_speed: float = data.lunge_speed * lunge_mult
	# Na telefonie celuje się trudniej, więc stożek doskoku jest szerszy.
	var cone: float = data.lunge_cone_deg * (MOBILE_LUNGE_CONE_MULT if Platform.is_mobile else 1.0)
	# Łańcuch: po zabiciu dalszy doskok w szerokim stożku (cel spoza zwykłego zasięgu musi być widoczny).
	var chain: bool = has_chain()
	var chain_range: float = maxf(lunge_range, Inventory.get_skill_value(&"melee_chain")) if chain else lunge_range
	var chain_cone: float = maxf(cone, CHAIN_CONE_DEG) if chain else cone
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive():
			continue
		var to_enemy: Vector3 = enemy.get_aim_point() - origin
		var dist: float = to_enemy.length()
		if dist < data.reach * 0.8 or dist > chain_range or dist >= best_dist:
			continue
		var angle: float = rad_to_deg(forward.angle_to(to_enemy))
		if angle > chain_cone:
			continue
		if (dist > lunge_range or angle > cone) and not space.intersect_ray(
				PhysicsRayQueryParameters3D.create(origin, enemy.get_aim_point(), 1, [_player.get_rid()])).is_empty():
			continue
		best_dist = dist
		best_dir = to_enemy / dist
		best_enemy = enemy
	if best_enemy == null:
		return false
	var travel: float = best_dist - data.reach * 0.6
	if chain:
		_chain_left = 0.0
		_chain_target = best_enemy
		lunge_speed = maxf(lunge_speed * CHAIN_SPEED_MULT, travel / LUNGE_MAX_TIME)
		chain_started.emit(best_enemy)
	_player.apply_lunge(best_dir * lunge_speed, travel / lunge_speed)
	return true


func _do_hit() -> void:
	var origin: Vector3 = _camera.global_position
	var forward: Vector3 = -_camera.global_basis.z
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = data.reach * 0.65
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, origin + forward * data.reach * 0.5)
	query.collision_mask = HIT_MASK
	query.collide_with_areas = true
	query.collide_with_bodies = false

	# Dla każdego wroga wybierz część najbliższą celownikowi.
	var best_parts: Dictionary = {}
	var best_angles: Dictionary = {}
	for hit: Dictionary in space.intersect_shape(query, 32):
		var part := hit["collider"] as EnemyPart
		if part == null or part.destroyed:
			continue
		var enemy: Enemy = part.get_enemy()
		if enemy == null or not enemy.is_alive():
			continue
		var to_part: Vector3 = part.global_position - origin
		var angle: float = rad_to_deg(forward.angle_to(to_part))
		if angle > data.arc_deg * 0.5 or to_part.length() > data.reach + 0.6:
			continue
		if not best_angles.has(enemy) or angle < (best_angles[enemy] as float):
			best_angles[enemy] = angle
			best_parts[enemy] = part

	var slash: Dictionary = SLASHES[combo_index]
	_show_trail(slash)
	if best_parts.is_empty():
		_hit_world(origin, forward, space)
		return

	var damage: float = data.damage * get_speed_mult() * _riposte_mult
	var riposte: bool = _riposte_mult > 1.0
	_riposte_mult = 1.0
	var charged: bool = _charged
	_charged = false
	if charged:
		damage *= _strike_mult
	elif combo_index == SLASHES.size() - 1:
		damage *= data.combo_finisher_mult
	var part_mult: float = data.part_damage_mult * (CHARGE_PART_MULT if charged else 1.0)
	var force: float = data.impact_force * (CHARGE_FORCE_MULT if charged else 1.0)
	var cut_dir: Vector3 = (_camera.global_basis * ((slash["to_dir"] as Vector3) - (slash["from_dir"] as Vector3))).normalized()
	for part: EnemyPart in best_parts.values():
		var point: Vector3 = part.global_position
		var normal: Vector3 = (origin - point).normalized()
		_cut(part, damage, point, normal, (forward + cut_dir).normalized(), force, part_mult, riposte,
				1.0 if charged else 0.0)
		Fx.sparks(point, normal, COLOR_SPARK, 46 if charged else 28, 12.0 if charged else 9.0, 0.05, 0.4)
		Fx.sparks(point, cut_dir, Color(1, 1, 1), 10, 12.0, 0.03, 0.2)
	Fx.play_sound(Fx.KATANA_HIT, 2.0 if charged else -1.0, 0.08)
	if riposte:
		Fx.play_sound(Fx.CRIT_PING, -2.0, 0.03)
		riposte_landed.emit()
	_player.add_trauma(data.shake_on_hit * (2.0 if charged else 1.0))
	Fx.hitstop(data.hitstop * (2.0 if charged else 1.0), 0.05)


## Jedno trafienie katany: Egzekucja (zabiera całe zdrowie), okno Łańcucha po zabiciu, sygnał trafienia.
func _cut(part: EnemyPart, damage: float, point: Vector3, normal: Vector3, direction: Vector3, force: float,
		part_mult: float, crit: bool = false, min_mult: float = 0.0) -> HitResult:
	var enemy: Enemy = part.get_enemy()
	var execute: bool = Inventory.get_skill_level(&"melee_execute") > 0 and enemy != null \
			and enemy.can_be_executed(Inventory.get_skill_value(&"melee_execute"))
	if execute:
		var mult: float = maxf(maxf(part.damage_mult, min_mult), 0.05)
		damage = maxf(damage, enemy.get_health() / mult + 1.0)
		crit = true
	var result: HitResult = part.apply_hit(damage, point, normal, direction, force, part_mult, crit, min_mult)
	if execute and result.killed:
		_on_executed(enemy, point)
	if result.killed and Inventory.get_skill_level(&"melee_chain") > 0:
		_chain_left = CHAIN_WINDOW
	hit_landed.emit(result)
	return result


func _on_executed(enemy: Enemy, point: Vector3) -> void:
	_player.gas = minf(_player.gas_max, _player.gas + EXECUTE_GAS)
	_player.shield.restore(_player.shield.data.capacity * EXECUTE_SHIELD_FRACTION)
	Fx.sparks(point, Vector3.UP, COLOR_EXECUTE, 36, 11.0, 0.05, 0.5)
	Fx.play_sound(Fx.KATANA_EXECUTE, 0.0, 0.04)
	Fx.hitstop(0.1, 0.05)
	executed.emit(enemy)


## Kliknięcie = cięcie (kombinacja tylko z kolejnych kliknięć, trzymanie nie powtarza cięć);
## z perkiem Ładowany cios trzymanie po cięciu ładuje cios.
func _update_fire() -> void:
	if is_aiming or _swing_t >= 0.0 or _cooldown > 0.0:
		return
	if _fire_queue > 0.0:
		_fire_queue = 0.0
		if can_air_slash():
			_start_air_slash()
		else:
			_start_swing()
	elif Input.is_action_pressed("fire") and not can_air_slash() and Inventory.get_skill_level(&"melee_charged") > 0:
		_charge_t = 0.0
		_charge_sound.play()


func _update_charge(delta: float) -> void:
	var was_full: bool = _charge_t >= CHARGE_TIME
	_charge_t += delta
	if not was_full and _charge_t >= CHARGE_TIME:
		Fx.play_sound(Fx.CRIT_PING, -10.0, 0.0)
	if Input.is_action_pressed("fire"):
		return
	if _charge_t >= CHARGE_MIN:
		_release_charge()
	else:
		_cancel_charge()


func _cancel_charge() -> void:
	_charge_t = -1.0
	if _charge_sound != null:
		_charge_sound.stop()


## Ładowany cios: cięcie z góry z doskokiem, obrażenia rosną z ładowaniem do wartości perku.
func _release_charge() -> void:
	var ratio: float = clampf((_charge_t - CHARGE_MIN) / (CHARGE_TIME - CHARGE_MIN), 0.0, 1.0)
	_cancel_charge()
	combo_index = CHARGED_SLASH
	_combo_timer = 0.0
	_swing_t = 0.0
	_swing_hit_done = false
	_cooldown = data.attack_interval
	_riposte_mult = 1.0
	_charged = true
	_strike_mult = lerpf(1.0, maxf(1.0, Inventory.get_skill_value(&"melee_charged")), ratio)
	Fx.play_sound(Fx.KATANA_HEAVY, 0.0, 0.05)
	_player.add_trauma(0.15 + 0.15 * ratio)
	_try_lunge()
	charged_strike.emit(_strike_mult)


## Łańcuch: kamera obraca się do celu doskoku, aż cięcie trafi.
func _turn_to_chain_target(delta: float) -> void:
	if _chain_target == null:
		return
	if not is_instance_valid(_chain_target) or not _chain_target.is_alive() or _swing_t < 0.0 or _swing_hit_done:
		_chain_target = null
		return
	var dir: Vector3 = _chain_target.get_aim_point() - _camera.global_position
	var yaw: float = atan2(-dir.x, -dir.z)
	var pitch: float = atan2(dir.y, Vector2(dir.x, dir.z).length())
	var k: float = 1.0 - exp(-CHAIN_TURN_RATE * delta)
	_player.set_view_angles(lerp_angle(_player.rotation.y, yaw, k), lerpf(_player.head.rotation.x, pitch, k))


func _hit_world(origin: Vector3, forward: Vector3, space: PhysicsDirectSpaceState3D) -> void:
	var query := PhysicsRayQueryParameters3D.create(origin, origin + forward * data.reach, 1, [_player.get_rid()])
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return
	Fx.sparks(hit["position"] as Vector3, hit["normal"] as Vector3, COLOR_SPARK, 12, 6.0, 0.04, 0.3)
	Fx.play_sound(Fx.KATANA_BLOCK, -10.0, 0.15)
	_player.add_trauma(0.1)


func _update_viewmodel(delta: float) -> void:
	_raise = lerpf(_raise, 0.0, 1.0 - exp(-10.0 * delta))
	var pos: Vector3
	var dir: Vector3
	var edge: Vector3
	var rate: float = 14.0
	if _swing_t >= 0.0 or _air_t >= 0.0:
		var air: bool = _air_t >= 0.0
		var slash: Dictionary = AIR_SLASH if air else SLASHES[combo_index]
		var progress: float = _air_t if air else _swing_t
		var sweep: float = clampf((progress - (0.1 if air else WINDUP)) / (1.0 - (0.1 if air else WINDUP)), 0.0, 1.0)
		var eased: float = 1.0 - pow(1.0 - sweep, 3.0)
		var from_dir: Vector3 = (slash["from_dir"] as Vector3).normalized()
		var to_dir: Vector3 = (slash["to_dir"] as Vector3).normalized()
		pos = (slash["from"] as Vector3).lerp(slash["to"] as Vector3, eased)
		dir = from_dir.slerp(to_dir, eased)
		edge = to_dir - from_dir
		rate = 45.0
	elif _charge_t >= 0.0:
		var charge: float = get_charge_ratio()
		pos = CHARGE_POSE[0]
		dir = CHARGE_POSE[1]
		edge = CHARGE_POSE[2]
		# Pełne naładowanie: ostrze drży w dłoni.
		if charge >= 1.0:
			pos += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * 0.006
		rate = 12.0
	elif is_aiming:
		pos = BLOCK_POSE[0]
		dir = BLOCK_POSE[1]
		edge = BLOCK_POSE[2]
		rate = 20.0
	else:
		pos = IDLE_POSE[0]
		dir = IDLE_POSE[1]
		edge = IDLE_POSE[2]
		var look: Vector2 = _player.consume_look_delta()
		pos += Vector3(-look.x, look.y, 0.0).limit_length(0.05) * 0.6
	pos += Vector3(0.0, -0.5, 0.15) * _raise
	var k: float = 1.0 - exp(-rate * delta)
	_pivot.position = _pivot.position.lerp(pos, k)
	_pivot.quaternion = _pivot.quaternion.slerp(_blade_basis(dir, edge).get_rotation_quaternion(), k)
	# Krawędź jaśnieje z ładowaniem ciosu.
	_edge_material.emission_energy_multiplier = 2.5 + 5.0 * maxf(0.0, get_charge_ratio())

	if _trail_alpha > 0.0:
		_trail_alpha = maxf(0.0, _trail_alpha - delta / TRAIL_FADE)
		_trail_material.albedo_color.a = _trail_alpha
		_trail.visible = _trail_alpha > 0.0


func _show_trail(slash: Dictionary) -> void:
	_trail.rotation = Vector3(0.0, 0.0, slash["roll"] as float)
	_trail.scale = Vector3(slash["flip"] as float, 1.0, 1.0)
	_trail_alpha = 1.0
	_trail_material.albedo_color.a = 1.0
	_trail.visible = true


## Baza, w której +Y to kierunek ostrza, a -Z to krawędź tnąca.
static func _blade_basis(dir: Vector3, edge: Vector3) -> Basis:
	var y: Vector3 = dir.normalized()
	var e: Vector3 = edge - y * edge.dot(y)
	if e.length_squared() < 1e-6:
		e = Vector3.FORWARD - y * Vector3.FORWARD.dot(y)
	var z: Vector3 = -e.normalized()
	var x: Vector3 = y.cross(z).normalized()
	return Basis(x, y, z)


func _build_model() -> void:
	_pivot = Node3D.new()
	_pivot.position = IDLE_POSE[0]
	add_child(_pivot)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = COLOR_STEEL
	steel.metallic = 0.9
	steel.roughness = 0.25
	var dark := StandardMaterial3D.new()
	dark.albedo_color = COLOR_DARK
	dark.roughness = 0.7
	var edge := StandardMaterial3D.new()
	edge.albedo_color = COLOR_EDGE
	edge.emission_enabled = true
	edge.emission = COLOR_EDGE
	edge.emission_energy_multiplier = 2.5
	_edge_material = edge

	_box(Vector3(0.034, 0.26, 0.04), Vector3(0, -0.05, 0), dark)        # rękojeść
	_box(Vector3(0.04, 0.03, 0.045), Vector3(0, -0.18, 0), dark)        # głowica
	_box(Vector3(0.1, 0.016, 0.075), Vector3(0, 0.09, 0), dark)         # tsuba
	_box(Vector3(0.012, 0.92, 0.042), Vector3(0, 0.56, 0), steel)       # głownia
	_box(Vector3(0.014, 0.9, 0.007), Vector3(0, 0.56, -0.022), edge)    # świecąca krawędź
	_box(Vector3(0.012, 0.08, 0.028), Vector3(0, 1.05, -0.006), steel)  # sztych


func _build_trail() -> void:
	# Cienki łuk: jasny środek, przezroczyste brzegi; jaśnieje ku końcowi ruchu.
	var segments: int = 28
	var radii: Array[float] = [0.5, 0.56, 0.6]
	var edge_alpha: Array[float] = [0.0, 1.0, 0.0]
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	for i: int in segments:
		for ring: int in 2:
			var quad: Array[Vector2i] = [Vector2i(i, ring), Vector2i(i + 1, ring), Vector2i(i + 1, ring + 1),
					Vector2i(i, ring), Vector2i(i + 1, ring + 1), Vector2i(i, ring + 1)]
			for corner: Vector2i in quad:
				var t: float = float(corner.x) / segments
				var angle: float = lerpf(deg_to_rad(15.0), deg_to_rad(165.0), t)
				vertices.append(Vector3(cos(angle), sin(angle), 0.0) * radii[corner.y])
				var alpha: float = pow(t, 1.4) * edge_alpha[corner.y]
				colors.append(Color(1.0, 0.62, 0.25, alpha))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	_trail_material = StandardMaterial3D.new()
	_trail_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_trail_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trail_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_trail_material.vertex_color_use_as_albedo = true
	_trail_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail_material.no_depth_test = true
	mesh.surface_set_material(0, _trail_material)

	var holder := Node3D.new()
	holder.position = Vector3(0.0, -0.42, -0.8)
	add_child(holder)
	_trail = MeshInstance3D.new()
	_trail.mesh = mesh
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.visible = false
	holder.add_child(_trail)


func _box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(node)
