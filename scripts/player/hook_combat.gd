class_name HookCombat
extends Node
## Perki progu III mobilności: hak w wroga (tworzony w `Player._ready`, `Player.hook_combat`).
## Linki łapią wrogów, gdy jakiś perk coś z nimi robi (`GrappleHook.enemy_filter` = `can_hook`):
## - Przyciąganie (`mob_hook_pull`): hak rani (wartość perku); z bronią palną lekkiego wroga ściąga pod nogi
##   (lot bez AI przez `Enemy.apply_pull`), na końcu oszołomiony; ciężkie maszyny tylko obrywają.
## - Abordaż (`mob_hook_board`): z kataną gracz leci do wroga (doskok goni cel), dolot = cięcie × wartość perku.
## - Jazda na maszynie (`mob_ride`): dron albo mech = ruchoma kotwica; maszyna nie strzela, szarpie,
##   a linka zrywa się po czasie z perku.

signal enemy_pulled(enemy: Enemy)
signal boarded(enemy: Enemy)
signal ride_started(enemy: Enemy)
signal ride_ended(enemy: Enemy, snapped: bool)

enum Mode { NONE, HIT, PULL, BOARD, RIDE }

const PULL: StringName = &"mob_hook_pull"
const BOARD: StringName = &"mob_hook_board"
const RIDE: StringName = &"mob_ride"
const MODE_LABELS: Dictionary = {Mode.HIT: "HAK", Mode.PULL: "PRZYCIĄGNIJ", Mode.BOARD: "ABORDAŻ", Mode.RIDE: "JAZDA"}
const COLOR_HOOK := Color(1.0, 0.45, 0.1)
## Wróg z odpornością na odrzut powyżej tej wartości jest ciężki (mech, wieżyczka, nadajnik).
const HEAVY_RESIST: float = 0.6
## Przyciąganie: prędkość, odległość od gracza, w której wróg się zatrzymuje, limit czasu i oszołomienie.
const PULL_SPEED: float = 18.0
const PULL_STOP_DISTANCE: float = 2.4
const PULL_MAX_TIME: float = 1.5
const PULL_STUN: float = 1.2
## Abordaż: prędkość lotu, najdłuższy lot (s) i odległość dolotu od celu.
const BOARD_SPEED: float = 40.0
const BOARD_MAX_TIME: float = 1.4
const BOARD_ARRIVE: float = 1.6

var _player: Player
var _pulled: Enemy
var _pull_hook: GrappleHook
var _pull_time: float = 0.0
var _board_target: Enemy
var _ridden: Enemy
var _ride_hook: GrappleHook
var _ride_left: float = 0.0
var _ride_time: float = 0.0


func setup(player: Player) -> void:
	_player = player
	for hook: GrappleHook in player.get_hooks():
		hook.enemy_filter = can_hook
		hook.enemy_hooked.connect(_on_enemy_hooked.bind(hook))


## Co hak zrobi z tym wrogiem przy obecnej broni i perkach.
func get_mode(enemy: Enemy) -> Mode:
	if enemy == null or not enemy.is_alive():
		return Mode.NONE
	var katana: bool = _player.current_weapon == _player.katana
	if katana and Inventory.get_skill_level(BOARD) > 0 and not _player.katana.is_thrown():
		return Mode.BOARD
	if Inventory.get_skill_level(RIDE) > 0 and enemy.can_be_ridden():
		return Mode.RIDE
	if Inventory.get_skill_level(PULL) > 0:
		return Mode.PULL if not katana and not is_heavy(enemy) else Mode.HIT
	return Mode.NONE


func can_hook(enemy: Enemy) -> bool:
	return get_mode(enemy) != Mode.NONE


static func is_heavy(enemy: Enemy) -> bool:
	return enemy.knockback_resist > HEAVY_RESIST


func get_pulled() -> Enemy:
	return _pulled if _pulled != null and is_instance_valid(_pulled) else null


func get_ridden() -> Enemy:
	return _ridden if _ridden != null and is_instance_valid(_ridden) and _ridden.is_alive() else null


func get_ride_left() -> float:
	return _ride_left if get_ridden() != null else 0.0


func get_ride_ratio() -> float:
	return clampf(_ride_left / _ride_time, 0.0, 1.0) if _ride_time > 0.0 and get_ridden() != null else 0.0


func is_boarding() -> bool:
	return _board_target != null


## Wołane w pętli fizyki gracza po `GrappleHook.tick()`.
func tick(delta: float) -> void:
	_update_pull(delta)
	_update_board()
	_update_ride(delta)


func reset() -> void:
	_end_pull(false)
	_board_target = null
	_end_ride(false)


func _on_enemy_hooked(enemy: Enemy, part: EnemyPart, point: Vector3, hook: GrappleHook) -> void:
	var mode: Mode = get_mode(enemy)
	var dir: Vector3 = (point - hook.get_hip_position()).normalized()
	Fx.sparks(point, -dir, COLOR_HOOK, 14, 6.0, 0.04, 0.3)
	if Inventory.get_skill_level(PULL) > 0 and part != null and is_instance_valid(part) and not part.destroyed:
		var result: HitResult = part.apply_hit(Inventory.get_skill_value(PULL), point, -dir, dir, 3.0)
		Fx.play_sound(Fx.HIT_TICK, -4.0, 0.1)
		if result.killed:
			hook.release()
			return
	match mode:
		Mode.PULL:
			_end_pull(false)
			_pulled = enemy
			_pull_hook = hook
			_pull_time = 0.0
			hook.reel_locked = true
			Fx.play_sound(Fx.SLINGSHOT, -6.0, 0.1)
		Mode.BOARD:
			_start_board(enemy)
		Mode.RIDE:
			_start_ride(enemy, hook)
		_:
			hook.release()


# --- przyciąganie ---------------------------------------------------------------

func _update_pull(delta: float) -> void:
	if _pulled == null:
		return
	if not is_instance_valid(_pulled) or not _pulled.is_alive() or _pull_hook == null \
			or not _pull_hook.is_attached() or _pull_hook.anchor_enemy != _pulled:
		_end_pull(true)
		return
	_pull_time += delta
	var forward: Vector3 = -_player.global_basis.z
	var target: Vector3 = _player.global_position + forward * 1.5 + Vector3.UP * 1.0
	var to_target: Vector3 = target - _pulled.get_aim_point()
	var to_player: Vector3 = _player.global_position + Vector3.UP * 1.0 - _pulled.get_aim_point()
	if to_player.length() <= PULL_STOP_DISTANCE or _pull_time >= PULL_MAX_TIME:
		_end_pull(true)
		return
	var pull: Vector3 = to_target.normalized() * PULL_SPEED + Vector3.UP * Enemy.KNOCKBACK_GRAVITY * delta
	_pulled.apply_pull(pull, 0.3)


## Koniec przyciągania: wróg (jeśli żyje) zostaje oszołomiony pod nogami gracza, linka wraca.
func _end_pull(stun: bool) -> void:
	if _pulled == null:
		return
	var enemy: Enemy = _pulled
	_pulled = null
	if _pull_hook != null:
		_pull_hook.reel_locked = false
		if _pull_hook.anchor_enemy == enemy:
			_pull_hook.release()
	_pull_hook = null
	if stun and is_instance_valid(enemy) and enemy.is_alive():
		enemy.apply_push(Vector3.ZERO, PULL_STUN, 0.0)
		enemy_pulled.emit(enemy)


# --- abordaż ------------------------------------------------------------------

func _start_board(enemy: Enemy) -> void:
	var origin: Vector3 = _player.camera.global_position
	var to_enemy: Vector3 = enemy.get_aim_point() - origin
	var travel: float = maxf(0.0, to_enemy.length() - BOARD_ARRIVE)
	_board_target = enemy
	# `apply_lunge` puszcza linki: dalej leci gracz, a nie hak.
	_player.apply_lunge(to_enemy.normalized() * BOARD_SPEED, travel / BOARD_SPEED + 0.05, BOARD_MAX_TIME)
	_player.katana.board_strike(enemy, Inventory.get_skill_value(BOARD), BOARD_SPEED)
	Fx.play_sound(Fx.SLINGSHOT, -3.0, 0.08)
	_player.add_trauma(0.15)


## Doskok goni ruchomy cel i kończy się w odległości cięcia.
func _update_board() -> void:
	if _board_target == null:
		return
	if not is_instance_valid(_board_target) or not _board_target.is_alive() or not _player.is_lunging():
		_board_target = null
		return
	var to_enemy: Vector3 = _board_target.get_aim_point() - _player.camera.global_position
	if to_enemy.length() <= BOARD_ARRIVE:
		_player.end_lunge()
		var enemy: Enemy = _board_target
		_board_target = null
		boarded.emit(enemy)
		return
	_player.set_lunge_velocity(to_enemy.normalized() * BOARD_SPEED)


# --- jazda na maszynie --------------------------------------------------------

func _start_ride(enemy: Enemy, hook: GrappleHook) -> void:
	_end_ride(false)
	_ridden = enemy
	_ride_hook = hook
	_ride_time = Inventory.get_skill_value(RIDE)
	_ride_left = _ride_time
	enemy.set_ridden(true)
	ride_started.emit(enemy)


func _update_ride(delta: float) -> void:
	if _ridden == null:
		return
	if not is_instance_valid(_ridden) or not _ridden.is_alive() or _ride_hook == null \
			or not _ride_hook.is_attached() or _ride_hook.anchor_enemy != _ridden:
		_end_ride(false)
		return
	_ride_left -= delta
	if _ride_left <= 0.0:
		_end_ride(true)


## Koniec jazdy: maszyna wraca do walki; `snapped` = linka zerwana po czasie.
func _end_ride(snapped: bool) -> void:
	if _ridden == null:
		return
	var enemy: Enemy = _ridden
	_ridden = null
	_ride_left = 0.0
	if is_instance_valid(enemy):
		enemy.set_ridden(false)
	if _ride_hook != null and _ride_hook.anchor_enemy == enemy:
		_ride_hook.release()
		if snapped:
			Fx.sparks(_ride_hook.anchor, Vector3.DOWN, COLOR_HOOK, 20, 7.0, 0.04, 0.35)
			Fx.play_sound(Fx.PART_BREAK, -6.0, 0.1)
	_ride_hook = null
	ride_ended.emit(enemy if is_instance_valid(enemy) else null, snapped)
