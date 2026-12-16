extends Node
## Test katany: idealna parada (odbicie strzału do strzelca, przerwana seria, pies odrzucony, okno
## i jego odnowienie, zwykły blok po oknie) i cięcie w locie (warunki, trafienie kilku wrogów naraz,
## każdego raz, odnowienie), cechy modułów.
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")
const HOUND_SCENE: PackedScene = preload("res://scenes/enemies/hound.tscn")

var _failures: int = 0
var _player: Player
var _katana: MeleeWeapon
var _parried: Array[Node3D] = []


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	_build_floor()
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	await _physics_frames(5)
	_katana = _player.katana
	_katana.parried.connect(func(source: Node3D) -> void: _parried.append(source))
	await _press(&"weapon_slot_2")
	await _physics_frames(10)
	_check(_player.current_weapon == _katana, "katana w dłoni")

	await _test_parry()
	await _test_parry_window()
	await _test_parry_hound()
	await _test_air_slash()
	_test_mods()

	if _failures == 0:
		print("TESTS PASSED")
		get_tree().quit(0)
	else:
		print("TESTS FAILED: %d" % _failures)
		get_tree().quit(1)


func _test_parry() -> void:
	var guard: GuardEnemy = _spawn_guard(Vector3(0, 0, -8))
	await _physics_frames(5)
	guard.set_physics_process(false)
	_player.set_view_angles(0.0, 0.0)
	Input.action_press(&"aim")
	await _physics_frames(2)
	_check(_katana.is_parrying(), "podniesienie bloku otwiera okno parady")
	var hp: float = _player.health.health
	var shield: float = _player.shield.shield
	_player.take_damage(guard.shot_damage, guard.global_position + Vector3(0, 1.4, 0), guard)
	_check(_player.health.health == hp and _player.shield.shield == shield, "parada: zero obrażeń")
	_check(_parried.size() == 1 and _parried[0] == guard, "sygnał parady ze strzelcem")
	_check(guard.get_health_ratio() < 1.0, "odbity pocisk rani strzelca (%.0f%%)" % (guard.get_health_ratio() * 100.0))
	_check((guard.get("_fire_cooldown") as float) >= 1.4, "strzelec traci rytm (%.1f s)" % (guard.get("_fire_cooldown") as float))
	Input.action_release(&"aim")
	guard.queue_free()
	await _physics_frames(40)


func _test_parry_window() -> void:
	_player.health.reset()
	_player.shield.reset()
	var guard: GuardEnemy = _spawn_guard(Vector3(4, 0, -8))
	await _physics_frames(5)
	guard.set_physics_process(false)
	_player.set_view_angles(0.0, 0.0)
	Input.action_press(&"aim")
	await _physics_frames(int(_katana.data.parry_window * 60.0) + 4)
	_check(not _katana.is_parrying() and _katana.is_aiming, "po oknie zostaje zwykły blok")
	var total: float = _player.health.health + _player.shield.shield
	var count: int = _parried.size()
	_player.take_damage(10.0, guard.global_position + Vector3(0, 1.4, 0), guard)
	var lost: float = total - _player.health.health - _player.shield.shield
	_check(_parried.size() == count and is_equal_approx(lost, 10.0 * _katana.data.block_damage_mult),
			"blok po oknie: zmniejszone obrażenia, bez parady (%.1f)" % lost)
	_check(is_equal_approx(guard.get_health_ratio(), 1.0), "zwykły blok nie odbija pocisku")
	# Ponowne podniesienie bloku zaraz po poprzednim nie otwiera okna (bez spamowania).
	Input.action_release(&"aim")
	await _physics_frames(2)
	Input.action_press(&"aim")
	await _physics_frames(2)
	_check(not _katana.is_parrying(), "okno parady ma odnowienie")
	Input.action_release(&"aim")
	await _physics_frames(int(_katana.data.parry_cooldown * 60.0) + 2)
	Input.action_press(&"aim")
	await _physics_frames(2)
	_check(_katana.is_parrying(), "po odnowieniu okno znów działa")
	# Wybuch (bez źródła) nie da się sparować.
	count = _parried.size()
	total = _player.health.health + _player.shield.shield
	_player.take_damage(10.0, guard.global_position, null)
	_check(_parried.size() == count and _player.health.health + _player.shield.shield < total, "wybuchu nie da się sparować")
	Input.action_release(&"aim")
	guard.queue_free()
	await _physics_frames(40)


func _test_parry_hound() -> void:
	var hound := HOUND_SCENE.instantiate() as HoundEnemy
	hound.position = Vector3(0, 0, -2.5)
	hound.respawn_time = 0.0
	add_child(hound)
	await _physics_frames(5)
	_player.set_view_angles(0.0, 0.0)
	Input.action_press(&"aim")
	await _physics_frames(2)
	var hp: float = _player.health.health + _player.shield.shield
	_player.take_damage(hound.bite_damage, hound.global_position, hound)
	_check(_player.health.health + _player.shield.shield == hp, "parada ugryzienia: zero obrażeń")
	_check(hound.state == HoundEnemy.State.RECOVER, "pies wytrącony z ataku")
	_check(hound.velocity.z < -5.0, "pies odrzucony od gracza (%.1f)" % hound.velocity.z)
	_check(is_equal_approx(hound.get_health_ratio(), 1.0), "ugryzienie nie wraca jako pocisk")
	Input.action_release(&"aim")
	hound.queue_free()
	await _physics_frames(40)


func _test_air_slash() -> void:
	_player.global_position = Vector3(0, 0, 10)
	_player.velocity = Vector3.ZERO
	_player.set_view_angles(0.0, 0.0)
	await _physics_frames(20)
	_check(not _katana.can_air_slash(), "na ziemi nie ma cięcia w locie")

	var near: GuardEnemy = _spawn_guard(Vector3(0.6, 0, 2))
	var next: GuardEnemy = _spawn_guard(Vector3(-0.6, 0, -1))
	await _physics_frames(5)
	near.set_physics_process(false)
	next.set_physics_process(false)
	_player.global_position = Vector3(0, 1.6, 6)
	_player.velocity = Vector3(0, 0, -16)
	await _physics_frames(1)
	_check(_katana.can_air_slash(), "szybki lot: cięcie w locie gotowe")
	await _press(&"fire")
	await _physics_frames(1)
	_check(_katana.is_air_slashing(), "ogień w locie = cięcie w locie")
	_check(not _katana.can_air_slash(), "cięcie w locie ma odnowienie")
	await _physics_frames(int(_katana.data.air_slash_time * 60.0) + 20)
	_check(not _katana.is_air_slashing(), "cięcie w locie się kończy")
	_check(near.get_health_ratio() < 1.0 or not near.is_alive(), "pierwszy wróg na trasie trafiony")
	_check(next.get_health_ratio() < 1.0 or not next.is_alive(), "drugi wróg na trasie trafiony")
	await _physics_frames(60)
	_check(_katana.get("_air_cooldown") as float <= 0.0, "odnowienie mija")
	near.queue_free()
	next.queue_free()

	# Pojedynczy wróg dostaje dokładnie jedno trafienie, choć ostrze mija go przez kilka klatek.
	var single: GuardEnemy = _spawn_guard(Vector3(10, 0, 0))
	await _physics_frames(5)
	single.set_physics_process(false)
	_player.global_position = Vector3(10, 1.6, 4.0)
	_player.velocity = Vector3(0, 0, -13)
	_player.set_view_angles(0.0, 0.0)
	_katana.set("_air_cooldown", 0.0)
	await _physics_frames(1)
	var hits: Array[HitResult] = []
	var count_hit: Callable = func(result: HitResult) -> void: hits.append(result)
	_katana.hit_landed.connect(count_hit)
	await _press(&"fire")
	await _physics_frames(int(_katana.data.air_slash_time * 60.0) + 10)
	_katana.hit_landed.disconnect(count_hit)
	_check(hits.size() == 1, "jedno trafienie na wroga, choć ostrze mija go przez kilka klatek (%d)" % hits.size())


func _test_mods() -> void:
	var catalog: LootCatalog = Inventory.get_catalog()
	for id: StringName in [&"katana_parry", &"katana_reflect", &"katana_air_slash"]:
		var affix: AffixData = catalog.get_affix(id)
		_check(affix != null and affix.weapon_kind == &"katana", "cecha %s dla katany" % id)
	var mod := ModItem.new()
	mod.weapon_kind = &"katana"
	mod.slot = &"hilt"
	mod.rarity = catalog.rarities[1]
	mod.affixes.append({"affix": catalog.get_affix(&"katana_parry"), "value": 40.0})
	Inventory.stash_mods.append(mod)
	Inventory.equip(mod)
	_check(is_equal_approx(_katana.data.parry_window, 0.28), "+40%% okna parady (%.2f s)" % _katana.data.parry_window)


func _spawn_guard(pos: Vector3) -> GuardEnemy:
	var guard := GUARD_SCENE.instantiate() as GuardEnemy
	guard.position = pos
	guard.rotation.y = 0.0 if pos.z < _player.global_position.z else PI
	guard.respawn_time = 0.0
	add_child(guard)
	return guard


func _press(action: StringName) -> void:
	Input.action_press(action)
	await _physics_frames(1)
	Input.action_release(action)


func _build_floor() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	shape.shape = box
	shape.position.y = -0.5
	body.add_child(shape)
	add_child(body)


func _physics_frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   " + label)
		return
	_failures += 1
	print("  FAIL " + label)
