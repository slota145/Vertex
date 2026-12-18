class_name ContractManager
extends Node3D
## Zlecenia ruchu oporu: tablica w bazie (3 oferty, więcej z siecią informatorów), sygnały pojawiające się w mieście
## i prowadzenie jednego aktywnego zlecenia (cele, wrogowie, nagroda, porażka).
## Węzeł poziomu (grupa `contracts`); poziom woła `setup()` z listą dachów i pozycją bazy.
## Nagroda trafia do niesionego łupu, więc trzeba ją jeszcze dowieźć do bazy.

const BOARD_SIZE: int = 3
const COLOR_CONTRACT := Color(1.0, 0.78, 0.2)
const REASON_DIED: String = "zginąłeś"
## Dalej niż tyle od gracza pozostali wrogowie zlecenia znikają.
const LEFTOVER_RANGE: float = 70.0
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")
const DRONE_SCENE: PackedScene = preload("res://scenes/enemies/drone.tscn")
const DEFAULT_TYPES: Array[String] = [
	"res://resources/contracts/elite_hunt.tres",
	"res://resources/contracts/sabotage.tres",
	"res://resources/contracts/data_recovery.tres",
	"res://resources/contracts/race.tres",
]

@export var types: Array[ContractTypeData] = []
## Co ile sekund (losowo z przedziału) w mieście pojawia się sygnał ze zleceniem.
@export var signal_interval_min: float = 60.0
@export var signal_interval_max: float = 120.0
## Jak długo sygnał czeka na przyjęcie.
@export var signal_lifetime: float = 20.0
@export var random_seed: int = 0

var offers: Array[Contract] = []
var active: Contract
var pending_signal: Contract
var signal_time_left: float = 0.0
## Odzysk danych: gracz niesie rdzeń.
var carrying_data: bool = false
## Wyścig: indeks następnego pierścienia, czy start już był, pozostały czas.
var race_index: int = 0
var race_started: bool = false
var race_time_left: float = 0.0

var _rng := RandomNumberGenerator.new()
var _roofs: Array[AABB] = []
var _base: Vector3 = Vector3.ZERO
var _player: Player
var _spawned: Array[Node] = []
## Wrogowie po zakończonym zleceniu, którzy jeszcze walczyli przy graczu: znikają, gdy gracz się oddali.
var _leftovers: Array[Enemy] = []
var _target: Enemy
var _hunters: Array[DroneEnemy] = []
var _checkpoints: Array[RaceCheckpoint] = []
var _signal_timer: float = 0.0
var _hunter_timer: float = 0.0


func _ready() -> void:
	add_to_group("contracts")
	if random_seed != 0:
		_rng.seed = random_seed
	else:
		_rng.randomize()
	if types.is_empty():
		for path: String in DEFAULT_TYPES:
			types.append(load(path) as ContractTypeData)
	_signal_timer = _rng.randf_range(signal_interval_min, signal_interval_max)
	EventBus.player_died.connect(_on_player_died)
	Inventory.resistance_changed.connect(func() -> void:
		if not _roofs.is_empty():
			refill_board())


func _process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Player
		if _player == null:
			return
	_update_signal(delta)
	_clean_leftovers()
	if active == null:
		return
	match active.type.kind:
		&"data":
			_update_data(delta)
		&"race":
			_update_race(delta)


## Lista dachów, na których mogą być cele, i pozycja bazy (środek dachu startowego).
func setup(roofs: Array[AABB], base_position: Vector3) -> void:
	_roofs = roofs.duplicate()
	_base = base_position
	refill_board()


## Liczba ofert na tablicy (sieć informatorów od poziomu 1 dokłada ofertę).
func get_board_size() -> int:
	var bonus: int = Inventory.get_resistance().informant_board_bonus \
			if Inventory.get_project_level(&"informants") >= 1 else 0
	return BOARD_SIZE + bonus


## Dolosowuje oferty na tablicy do `get_board_size()`, najpierw rodzaje, których jeszcze na niej nie ma.
func refill_board() -> void:
	while offers.size() < get_board_size():
		var kinds: Array[StringName] = []
		for type: ContractTypeData in types:
			if not kinds.has(type.kind) and offers.all(func(c: Contract) -> bool: return c.type.kind != type.kind):
				kinds.append(type.kind)
		var kind: StringName = kinds[_rng.randi() % kinds.size()] if not kinds.is_empty() else &""
		var contract: Contract = create_contract(kind, _base)
		if contract == null:
			return
		offers.append(contract)


## Losuje zlecenie danego rodzaju (puste = dowolne) względem punktu `origin`.
func create_contract(kind: StringName, origin: Vector3) -> Contract:
	var bonus: int = 1 if Inventory.get_project_level(&"informants") >= 4 else 0
	return ContractGenerator.make(_rng, types, _roofs, origin, Inventory.get_catalog(), kind, bonus)


func accept(contract: Contract) -> bool:
	if active != null or contract == null:
		return false
	offers.erase(contract)
	active = contract
	_start(contract)
	Fx.play_sound(Fx.WEAPON_SWITCH, -2.0, 0.0)
	EventBus.contract_started.emit(contract)
	return true


func abandon() -> void:
	if active != null:
		_fail("porzucone")


## Pojawia się sygnał ze zleceniem blisko gracza (zwykle samo, co jakiś czas).
func spawn_signal() -> void:
	if _player == null or active != null:
		return
	pending_signal = create_contract(&"", _player.global_position)
	if pending_signal == null:
		return
	pending_signal.from_signal = true
	signal_time_left = signal_lifetime
	Fx.play_sound(Fx.DRONE_BEEP, -4.0, 0.0)
	EventBus.contract_signal_changed.emit(pending_signal)


func accept_signal() -> bool:
	if pending_signal == null or active != null:
		return false
	var contract: Contract = pending_signal
	_clear_signal()
	return accept(contract)


func has_objective() -> bool:
	return active != null


func get_objective_position() -> Vector3:
	match active.type.kind:
		&"elite", &"sabotage":
			if _target != null and is_instance_valid(_target) and _target.is_alive():
				return _target.get_aim_point()
		&"data":
			if carrying_data:
				return _base + Vector3.UP * 2.0
		&"race":
			if race_index < active.checkpoints.size():
				return active.checkpoints[race_index]
	return active.site + Vector3.UP * 2.0


func get_objective_label() -> String:
	match active.type.kind:
		&"elite":
			return "ELITA"
		&"sabotage":
			return "NADAJNIK"
		&"data":
			return "BAZA" if carrying_data else "RDZEŃ"
		&"race":
			return "PIERŚCIEŃ %d" % (race_index + 1)
	return "CEL"


func get_status_text() -> String:
	match active.type.kind:
		&"elite":
			var ratio: float = _target.get_health_ratio() if _target != null and is_instance_valid(_target) else 0.0
			return "Zniszcz elitarną maszynę · pancerz %d%%" % roundi(ratio * 100.0)
		&"sabotage":
			var ratio: float = _target.get_health_ratio() if _target != null and is_instance_valid(_target) else 0.0
			return "Zniszcz nadajnik · %d%%" % roundi(ratio * 100.0)
		&"data":
			return "Dostarcz rdzeń danych do bazy · drony polują" if carrying_data else "Zabierz rdzeń danych z dachu"
		&"race":
			if not race_started:
				return "Wleć w pierwszy pierścień · limit %d s" % roundi(active.time_limit)
			return "Pierścień %d/%d · %.1f s" % [race_index + 1, active.checkpoints.size(), race_time_left]
	return ""


# --- przebieg ---------------------------------------------------------------

func _start(contract: Contract) -> void:
	var type: ContractTypeData = contract.type
	carrying_data = false
	race_index = 0
	race_started = false
	race_time_left = contract.time_limit
	match type.kind:
		&"elite":
			if _rng.randf() < 0.5:
				_target = _spawn_guard(contract.site, contract.roof, true)
			else:
				_target = _spawn_drone(contract.site + Vector3.UP * 10.0, false, true)
			_target.died.connect(_complete)
		&"sabotage":
			var transmitter := TransmitterEnemy.new()
			transmitter.max_health = type.target_health
			transmitter.position = contract.site
			_track(transmitter)
			_target = transmitter
			_target.died.connect(_complete)
		&"data":
			var core := DataCore.new()
			core.position = contract.site
			_track(core)
			core.picked_up.connect(_on_data_picked_up)
		&"race":
			for i: int in contract.checkpoints.size():
				var checkpoint := RaceCheckpoint.new()
				checkpoint.index = i
				checkpoint.position = contract.checkpoints[i]
				_track(checkpoint)
				var points: Array[Vector3] = contract.checkpoints
				if i + 1 < points.size():
					checkpoint.face(points[i + 1] - points[i])
				elif i > 0:
					checkpoint.face(points[i] - points[i - 1])
				checkpoint.reached.connect(_on_checkpoint_reached)
				_checkpoints.append(checkpoint)
			_update_checkpoints()
	for i: int in type.guard_count:
		var angle: float = TAU * float(i) / maxf(1.0, float(type.guard_count)) + _rng.randf_range(-0.4, 0.4)
		var offset := Vector3(cos(angle) * contract.roof.size.x, 0.0, sin(angle) * contract.roof.size.z) * 0.3
		_spawn_guard(contract.site + offset, contract.roof)
	for i: int in type.drone_count:
		var angle: float = _rng.randf() * TAU
		_spawn_drone(contract.site + Vector3(cos(angle) * 6.0, _rng.randf_range(10.0, 14.0), sin(angle) * 6.0),
				false, false)
	if type.kind != &"race":
		_track(_make_beacon(contract.site))


func _complete() -> void:
	if active == null:
		return
	var contract: Contract = active
	var catalog: LootCatalog = Inventory.get_catalog()
	Inventory.add_mod(ModGenerator.roll(_rng, catalog, &"", &"", contract.reward_rarity, Inventory.get_loot_kinds()))
	Inventory.add_scrap(contract.reward_scrap)
	Inventory.add_credits(contract.reward_credits)
	if contract.reward_keycards > 0:
		Inventory.add_keycards(contract.reward_keycards)
	Fx.play_sound(Fx.LOOT_DELIVER, -2.0, 0.0)
	EventBus.contract_completed.emit(contract)
	_finish()


func _fail(reason: String) -> void:
	if active == null:
		return
	var contract: Contract = active
	EventBus.contract_failed.emit(contract, reason)
	# Po śmierci gracza wrogowie zlecenia znikają od razu (nie gonią go na respawn).
	_finish(reason != REASON_DIED)


func _clean_leftovers() -> void:
	for i: int in range(_leftovers.size() - 1, -1, -1):
		var enemy: Enemy = _leftovers[i]
		if not is_instance_valid(enemy):
			_leftovers.remove_at(i)
		elif enemy.is_alive() and (Inventory.in_base
				or enemy.global_position.distance_to(_player.global_position) > LEFTOVER_RANGE):
			enemy.queue_free()
			_leftovers.remove_at(i)


func _finish(keep_nearby: bool = true) -> void:
	active = null
	carrying_data = false
	race_started = false
	_target = null
	_hunters.clear()
	_checkpoints.clear()
	for node: Node in _spawned:
		if not is_instance_valid(node):
			continue
		var enemy := node as Enemy
		if keep_nearby and enemy != null and enemy.is_alive() and _player != null \
				and enemy.global_position.distance_to(_player.global_position) < LEFTOVER_RANGE:
			# Walczący w pobliżu wróg nie znika graczowi sprzed oczu: zniknie po swojej śmierci
			# albo gdy gracz odleci daleko / wróci do bazy (`_clean_leftovers`).
			enemy.died.connect(func() -> void: get_tree().create_timer(3.0, false).timeout.connect(enemy.queue_free))
			_leftovers.append(enemy)
		else:
			node.queue_free()
	_spawned.clear()
	refill_board()


func _on_player_died() -> void:
	_clear_signal()
	if active != null:
		_fail(REASON_DIED)


func _update_signal(delta: float) -> void:
	if pending_signal != null:
		signal_time_left -= delta
		if signal_time_left <= 0.0 or active != null:
			_clear_signal()
		elif Input.is_action_just_pressed("interact") and not Inventory.in_base \
				and Safehouse.find_current(get_tree()) == null and LootContainer.find_target(get_tree()) == null:
			accept_signal()
		return
	if active != null or Inventory.in_base:
		return
	_signal_timer -= delta
	if _signal_timer <= 0.0:
		_signal_timer = _rng.randf_range(signal_interval_min, signal_interval_max) * _signal_mult()
		spawn_signal()


## Sieć informatorów od poziomu 2: sygnały częściej.
func _signal_mult() -> float:
	return Inventory.get_resistance().informant_signal_mult if Inventory.get_project_level(&"informants") >= 2 else 1.0


func _clear_signal() -> void:
	if pending_signal == null:
		return
	pending_signal = null
	EventBus.contract_signal_changed.emit(null)


func _on_data_picked_up() -> void:
	carrying_data = true
	_hunter_timer = active.type.hunter_interval * 0.4


func _update_data(delta: float) -> void:
	if not carrying_data:
		return
	if Inventory.in_base:
		_complete()
		return
	_hunter_timer -= delta
	if _hunter_timer > 0.0:
		return
	_hunter_timer = active.type.hunter_interval
	_hunters = _hunters.filter(func(d: DroneEnemy) -> bool: return is_instance_valid(d) and d.is_alive())
	if _hunters.size() >= active.type.hunter_max:
		return
	var angle: float = _rng.randf() * TAU
	var pos: Vector3 = _player.global_position + Vector3(cos(angle) * 40.0, 15.0, sin(angle) * 40.0)
	_hunters.append(_spawn_drone(pos, true, false))


func _on_checkpoint_reached(checkpoint: RaceCheckpoint) -> void:
	if active == null or checkpoint.index != race_index:
		return
	if race_index == 0:
		race_started = true
		race_time_left = active.time_limit
	Fx.play_sound(Fx.CRIT_PING, -2.0, 0.0)
	Fx.sparks(checkpoint.global_position, Vector3.UP, COLOR_CONTRACT, 30, 8.0, 0.06, 0.5)
	race_index += 1
	if race_index >= active.checkpoints.size():
		_complete()
		return
	_update_checkpoints()


func _update_race(delta: float) -> void:
	if not race_started:
		return
	race_time_left -= delta
	if race_time_left <= 0.0:
		_fail("koniec czasu")


func _update_checkpoints() -> void:
	for checkpoint: RaceCheckpoint in _checkpoints:
		checkpoint.set_state(checkpoint.index == race_index, checkpoint.index == race_index + 1)


# --- spawny -----------------------------------------------------------------

func _track(node: Node3D) -> void:
	add_child(node)
	_spawned.append(node)


func _spawn_guard(pos: Vector3, roof: AABB, elite: bool = false) -> GuardEnemy:
	var guard := GUARD_SCENE.instantiate() as GuardEnemy
	guard.respawn_time = 0.0
	guard.position = Vector3(pos.x, roof.end.y + 0.05, pos.z)
	guard.rotation.y = _rng.randf() * TAU
	var margin := Vector3(1.5, 0.0, 1.5)
	guard.patrol_bounds = AABB(Vector3(roof.position.x, roof.end.y, roof.position.z) + margin,
			Vector3(roof.size.x, 4.0, roof.size.z) - margin * 2.0)
	if elite:
		guard.make_elite(active.type.elite_health_mult, active.type.elite_damage_mult)
	_track(guard)
	return guard


func _spawn_drone(pos: Vector3, alerted: bool, elite: bool) -> DroneEnemy:
	var drone := DRONE_SCENE.instantiate() as DroneEnemy
	drone.respawn_time = 0.0
	drone.position = pos
	drone.is_alert = alerted
	if elite:
		drone.make_elite(active.type.elite_health_mult, active.type.elite_damage_mult)
	_track(drone)
	return drone


## Złoty słup światła nad celem (widoczny z daleka).
func _make_beacon(pos: Vector3) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(COLOR_CONTRACT, 0.3)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.5
	mesh.bottom_radius = 0.5
	mesh.height = 100.0
	mesh.radial_segments = 10
	mesh.cap_top = false
	mesh.cap_bottom = false
	mesh.material = mat
	var beam := MeshInstance3D.new()
	beam.mesh = mesh
	beam.position = pos + Vector3.UP * 50.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return beam
