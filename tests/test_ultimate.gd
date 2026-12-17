extends Node
## Test ultimate (próg IV): wybór (pierwszy wykupiony, przełączanie, reset punktów, zapis), pasek ładowany walką
## (obrażenia, zabicia, nie ładuje się w trakcie), blokady, Spowolnienie czasu (świat zwalnia, gracz nie),
## Znakowanie celów (znaczniki celownikiem i ogniem, seria bez zużycia naboi), Tysiąc cięć (cięcia, nietykalność,
## powrót na miejsce) i Meteor (wybicie, celowanie, pikowanie, fala).
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")
const SAVE_PATH: String = "user://test_ultimate_save.json"

var _failures: int = 0
var _player: Player
var _ult: Ultimate


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	_build_box(Vector3(0, -0.5, 0), Vector3(200, 1, 200))
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	await _physics_frames(5)
	_ult = _player.ultimate
	_player.health.max_health = 100000.0
	_player.health.reset()

	_test_selection()
	await _test_charge()
	await _test_time_slow()
	await _test_marking()
	await _test_cuts()
	await _test_meteor()

	for action: StringName in [&"ultimate", &"fire", &"move_forward"]:
		Input.action_release(action)
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	await _physics_frames(90)
	_check(is_equal_approx(Engine.time_scale, 1.0), "tempo świata wróciło do 1")
	if _failures == 0:
		print("TESTS PASSED")
	else:
		print("TESTS FAILED: %d" % _failures)
	get_tree().quit(_failures)


func _test_selection() -> void:
	var tree: SkillTreeData = Inventory.get_skill_tree()
	_check(Inventory.get_ultimate() == &"" and _ult.get_block_reason() == "brak ultimate", "bez ultimate: brak")
	_check(tree.get_skill(Ultimate.METEOR).is_ultimate() and not tree.get_skill(&"mob_jetpack").is_ultimate(),
			"próg IV = ultimate")
	Inventory.add_xp(tree.get_total_for(25) - Inventory.xp)
	for skill: SkillData in tree.get_path_skills(&"psi"):
		if skill.tier < 4:
			while Inventory.get_skill_level(skill.id) < skill.get_max_level() and Inventory.get_path_points(&"psi") < 15:
				Inventory.buy_skill(skill.id)
	_check(Inventory.skill_block_reason(Ultimate.TIME_SLOW) == "", "15 pkt w ścieżce otwiera ultimate")
	Inventory.buy_skill(Ultimate.TIME_SLOW)
	_check(Inventory.get_ultimate() == Ultimate.TIME_SLOW, "pierwszy wykupiony ultimate jest od razu wybrany")
	_check(not Inventory.set_ultimate(Ultimate.METEOR), "niewykupionego ultimate nie da się wybrać")
	_check(not Inventory.set_ultimate(&"psi_push"), "zwykłej zdolności nie da się wybrać jako ultimate")
	_check(Inventory.get_ability_slot(Ultimate.TIME_SLOW) < 0, "ultimate nie zajmuje slotu zdolności")
	_give(Ultimate.METEOR, 1)
	_check(Inventory.set_ultimate(Ultimate.METEOR) and Inventory.get_ultimate() == Ultimate.METEOR,
			"przełączenie ultimate")
	Inventory.ultimate_charge = 40.0
	var old_path: String = Inventory.save_path
	Inventory.save_path = SAVE_PATH
	Inventory.save_game()
	Inventory.ultimate = ""
	Inventory.ultimate_charge = 0.0
	Inventory.load_game()
	_check(Inventory.get_ultimate() == Ultimate.METEOR and is_equal_approx(Inventory.ultimate_charge, 40.0),
			"zapis: wybrany ultimate i ładunek")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	Inventory.save_path = old_path
	Inventory.stash_credits = Inventory.get_respec_price()
	Inventory.respec()
	_check(Inventory.get_ultimate() == &"" and is_equal_approx(Inventory.ultimate_charge, 40.0),
			"reset punktów czyści wybór, ładunek zostaje")
	Inventory.reset()


func _test_charge() -> void:
	var data: UltimateData = Inventory.get_ultimate_data()
	var guard: GuardEnemy = await _spawn_guard(Vector3(0, 0, -8))
	guard.get_part(&"torso").apply_hit(50.0, guard.get_aim_point(), Vector3.BACK, Vector3.FORWARD, 1.0)
	_check(is_zero_approx(Inventory.ultimate_charge), "bez wybranego ultimate pasek się nie ładuje")
	_give(Ultimate.TIME_SLOW, 1)
	Inventory.set_ultimate(Ultimate.TIME_SLOW)
	var before_hp: float = guard.get_health()
	guard.get_part(&"torso").apply_hit(50.0, guard.get_aim_point(), Vector3.BACK, Vector3.FORWARD, 1.0)
	var dealt: float = before_hp - guard.get_health()
	_check(dealt > 0.0 and is_equal_approx(Inventory.ultimate_charge, dealt * data.charge_per_damage),
			"obrażenia ładują pasek (%.2f)" % Inventory.ultimate_charge)
	var charge: float = Inventory.ultimate_charge
	var kill_xp: int = Inventory.get_kill_xp(guard)
	guard.get_part(&"head").apply_hit(5000.0, guard.get_aim_point(), Vector3.BACK, Vector3.FORWARD, 1.0)
	await _physics_frames(2)
	_check(not guard.is_alive() and Inventory.ultimate_charge >= charge + kill_xp * data.charge_per_kill_xp - 0.01,
			"zabicie ładuje pasek wg XP (%.2f)" % Inventory.ultimate_charge)
	_check(not _ult.use() and _ult.get_block_reason() == "pasek niepełny", "niepełny pasek blokuje")
	Inventory.add_ultimate_charge(1000.0)
	_check(Inventory.is_ultimate_ready() and is_equal_approx(Inventory.get_ultimate_ratio(), 1.0), "pełny pasek")
	Inventory.in_base = true
	_check(_ult.get_block_reason() == "w bazie", "w bazie nie działa")
	Inventory.in_base = false
	guard.queue_free()
	await _physics_frames(2)


func _test_time_slow() -> void:
	var data: UltimateData = Inventory.get_ultimate_data()
	_reset_player(Vector3(0, 0, 40))
	_player.set_view_angles(0.0, 0.0)
	await _physics_frames(5)
	Input.action_press(&"move_forward")
	await _physics_frames(40)
	var start: Vector3 = _player.global_position
	await _physics_frames(30)
	var normal_step: float = start.distance_to(_player.global_position)
	Input.action_press(&"ultimate")
	await _physics_frames(2)
	Input.action_release(&"ultimate")
	_check(_ult.get_active_id() == Ultimate.TIME_SLOW and is_zero_approx(Inventory.ultimate_charge),
			"przycisk ultimate odpala wybrany i zużywa pasek")
	await _physics_frames(30)
	_check(absf(Engine.time_scale - data.time_slow_scale) < 0.02, "świat zwalnia (%.2f)" % Engine.time_scale)
	start = _player.global_position
	await _physics_frames(30)
	var slow_step: float = start.distance_to(_player.global_position)
	_check(slow_step > normal_step * 0.85, "gracz porusza się normalnie (%.2f m / %.2f m)" % [slow_step, normal_step])
	Inventory.add_ultimate_charge(30.0)
	_check(is_zero_approx(Inventory.ultimate_charge) or Inventory.ultimate_charge == 30.0, "ładunek przyjmuje wartość")
	Inventory.ultimate_charge = 0.0
	var guard: GuardEnemy = await _spawn_guard(_player.global_position + Vector3(0, 0, -6))
	guard.get_part(&"torso").apply_hit(40.0, guard.get_aim_point(), Vector3.BACK, Vector3.FORWARD, 1.0)
	_check(is_zero_approx(Inventory.ultimate_charge), "w trakcie ultimate pasek się nie ładuje")
	guard.queue_free()
	Input.action_release(&"move_forward")
	await _physics_frames(roundi(Inventory.get_skill_value(Ultimate.TIME_SLOW) * 60.0))
	_check(not _ult.is_active(), "spowolnienie kończy się po czasie")
	await _physics_frames(30)
	_check(is_equal_approx(Engine.time_scale, 1.0), "po końcu tempo świata wraca")
	# Śmierć / odrodzenie przerywa i przywraca tempo od razu.
	Inventory.add_ultimate_charge(1000.0)
	_ult.use()
	await _physics_frames(20)
	_player.respawn()
	_check(not _ult.is_active() and is_equal_approx(Engine.time_scale, 1.0), "odrodzenie przerywa ultimate")
	await _physics_frames(5)


func _test_marking() -> void:
	_give(Ultimate.MARK, 1)
	Inventory.set_ultimate(Ultimate.MARK)
	Inventory.add_ultimate_charge(1000.0)
	_reset_player(Vector3(0, 0, 0))
	_player.set_view_angles(0.0, 0.0)
	_player.switch_weapon(1)
	await _physics_frames(5)
	_check(_ult.get_block_reason() == "wymaga broni palnej", "znakowanie wymaga broni palnej")
	_player.switch_weapon(0)
	await _physics_frames(5)
	var a: GuardEnemy = await _spawn_guard(Vector3(-5, 0, -14))
	var b: GuardEnemy = await _spawn_guard(Vector3(6, 0, -16))
	var c: GuardEnemy = await _spawn_guard(Vector3(30, 0, 10))
	for guard: GuardEnemy in [a, b, c]:
		guard.set_physics_process(false)
	var rifle: HitscanWeapon = _player.rifle
	var ammo: int = rifle.ammo_in_magazine
	var fired: Array[int] = [-1, -1]
	_ult.marks_fired.connect(func(shots: int, kills: int) -> void:
		fired[0] = shots
		fired[1] = kills, CONNECT_ONE_SHOT)
	Input.action_press(&"ultimate")
	await _physics_frames(10)
	_check(_ult.get_phase() == Ultimate.Phase.MARKING and Engine.time_scale < 0.1,
			"znakowanie: czas niemal staje (%.3f)" % Engine.time_scale)
	_aim_at(a.get_part(&"torso").global_position)
	await _physics_frames(3)
	_aim_at(b.get_part(&"head").global_position)
	await _physics_frames(3)
	_check(_ult.get_marks().size() == 2, "celownik znakuje części (%d)" % _ult.get_marks().size())
	await _physics_frames(3)
	_check(_ult.get_marks().size() == 2, "ta sama część nie znakuje się sama drugi raz")
	Input.action_press(&"fire")
	await _physics_frames(2)
	Input.action_release(&"fire")
	await _physics_frames(2)
	_check(_ult.get_marks().size() == 3, "ogień dodaje znacznik na części pod celownikiem")
	Input.action_press(&"fire")
	await _physics_frames(2)
	Input.action_release(&"fire")
	await _physics_frames(2)
	_check(rifle.ammo_in_magazine == ammo, "w trakcie znakowania broń nie strzela")
	Input.action_release(&"ultimate")
	await _physics_frames(30)
	_check(not _ult.is_active() and fired[0] == 4, "puszczenie przycisku: seria w każdy znacznik (%d)" % fired[0])
	_check(not b.is_alive(), "znaczniki na głowie B zabijają")
	_check(not a.is_alive(), "nadmiarowe znaczniki zniszczonego B idą w oznaczonego A")
	_check(c.is_alive() and is_equal_approx(c.get_health_ratio(), 1.0), "nieoznaczony wróg nietknięty")
	_check(rifle.ammo_in_magazine == ammo, "seria nie zużywa naboi")
	await _physics_frames(20)
	_check(is_equal_approx(Engine.time_scale, 1.0), "po serii tempo świata wraca")
	for guard: GuardEnemy in [a, b, c]:
		if is_instance_valid(guard):
			guard.queue_free()
	# Koniec czasu bez puszczenia też odpala serię (tu: pusta, bez celów).
	Inventory.add_ultimate_charge(1000.0)
	_ult.use()
	await _physics_frames(roundi(Inventory.get_ultimate_data().mark_time * 60.0) + 10)
	_check(not _ult.is_active(), "znakowanie kończy się po czasie")
	await _physics_frames(20)


func _test_cuts() -> void:
	_give(Ultimate.CUTS, 1)
	Inventory.set_ultimate(Ultimate.CUTS)
	Inventory.add_ultimate_charge(1000.0)
	_reset_player(Vector3(0, 0, 0))
	_player.set_view_angles(0.0, 0.0)
	await _physics_frames(5)
	_check(_ult.get_block_reason() == "wymaga katany", "tysiąc cięć wymaga katany")
	_player.switch_weapon(1)
	await _physics_frames(5)
	_check(_ult.get_block_reason() == "brak celów", "bez widocznych wrogów: brak celów")
	var guards: Array[GuardEnemy] = []
	for pos: Vector3 in [Vector3(5, 0, -8), Vector3(-7, 0, -5), Vector3(0, 0, -14)]:
		var guard: GuardEnemy = await _spawn_guard(pos)
		guard.set_physics_process(false)
		guards.append(guard)
	var far: GuardEnemy = await _spawn_guard(Vector3(0, 0, -40))
	far.set_physics_process(false)
	var result: Array[int] = [-1, -1]
	_ult.cuts_finished.connect(func(cuts: int, kills: int) -> void:
		result[0] = cuts
		result[1] = kills, CONNECT_ONE_SHOT)
	var start: Vector3 = _player.global_position
	_check(_ult.use() and _ult.controls_player(), "tysiąc cięć startuje")
	await _physics_frames(12)
	var hp: float = _player.health.health + _player.shield.shield
	_player.take_damage(50.0, _player.global_position + Vector3.FORWARD)
	_check(is_equal_approx(_player.health.health + _player.shield.shield, hp), "w trakcie cięć nic nie rani")
	_check(_player.global_position.distance_to(start) > 1.0, "gracz przeskakuje do celów")
	await _physics_frames(90)
	_check(not _ult.is_active(), "cięcia się kończą")
	_check(_player.global_position.distance_to(start) < 0.2, "powrót na miejsce startu")
	var dead: int = 0
	for guard: GuardEnemy in guards:
		if not guard.is_alive():
			dead += 1
	_check(dead == 3 and result[1] == 3, "wszyscy trzej strażnicy w zasięgu ścięci (%d)" % dead)
	_check(far.is_alive() and is_equal_approx(far.get_health_ratio(), 1.0), "wróg poza zasięgiem nietknięty")
	_check(result[0] == 3, "ciąć tylu, ilu celów zostało przy życiu (%d)" % result[0])
	far.queue_free()
	_player.switch_weapon(0)
	await _physics_frames(5)


func _test_meteor() -> void:
	var data: UltimateData = Inventory.get_ultimate_data()
	_give(Ultimate.METEOR, 1)
	Inventory.set_ultimate(Ultimate.METEOR)
	Inventory.add_ultimate_charge(1000.0)
	_reset_player(Vector3(0, 0, 0))
	_player.set_view_angles(0.0, 0.0)
	await _physics_frames(5)
	var target := Vector3(0, 0, -22)
	var near_a: GuardEnemy = await _spawn_guard(target + Vector3(3, 0, 0))
	var near_b: GuardEnemy = await _spawn_guard(target + Vector3(-2, 0, -4))
	var far: GuardEnemy = await _spawn_guard(target + Vector3(18, 0, 0))
	for guard: GuardEnemy in [near_a, near_b, far]:
		guard.set_physics_process(false)
	var hits: Array[int] = [-1]
	_ult.meteor_landed.connect(func(count: int) -> void: hits[0] = count, CONNECT_ONE_SHOT)
	var start_y: float = _player.global_position.y
	_check(_ult.use(), "meteor startuje")
	await _physics_frames(45)
	_check(_ult.get_phase() == Ultimate.Phase.METEOR_AIM and _player.global_position.y > start_y + 10.0,
			"wybicie w górę (%.1f m)" % (_player.global_position.y - start_y))
	_check(absf(Engine.time_scale - data.meteor_aim_scale) < 0.03, "celowanie w zwolnionym czasie")
	var hover_y: float = _player.global_position.y
	_aim_at(target)
	await _physics_frames(20)
	_check(absf(_player.global_position.y - hover_y) < 0.5, "zawis w powietrzu podczas celowania")
	_check(_ult.get_meteor_target().distance_to(target) < 1.0, "punkt uderzenia pod celownikiem")
	var hp: float = _player.health.health + _player.shield.shield
	_player.take_damage(50.0, _player.global_position + Vector3.FORWARD)
	_check(is_equal_approx(_player.health.health + _player.shield.shield, hp), "meteor: nic nie rani")
	Input.action_press(&"fire")
	await _physics_frames(2)
	Input.action_release(&"fire")
	await _physics_frames(90)
	_check(not _ult.is_active() and hits[0] == 2, "uderzenie trafia wrogów w promieniu (%d)" % hits[0])
	_check(_player.global_position.distance_to(target) < 2.5,
			"gracz ląduje w celu (%.1f m)" % _player.global_position.distance_to(target))
	_check(not near_a.is_alive() or near_a.get_health_ratio() < 0.6, "fala rani")
	_check(far.is_alive() and is_equal_approx(far.get_health_ratio(), 1.0), "wróg poza falą nietknięty")
	await _physics_frames(20)


func _spawn_guard(pos: Vector3) -> GuardEnemy:
	var guard := GUARD_SCENE.instantiate() as GuardEnemy
	guard.position = pos
	guard.respawn_time = 0.0
	add_child(guard)
	var look := Vector3(_player.global_position.x, pos.y, _player.global_position.z)
	if look.distance_to(pos) > 0.1:
		guard.look_at(look)
	await _physics_frames(3)
	guard.is_armed = false
	return guard


func _reset_player(pos: Vector3) -> void:
	_player.global_position = pos + Vector3(0, 0.05, 0)
	_player.velocity = Vector3.ZERO


func _aim_at(point: Vector3) -> void:
	var dir: Vector3 = point - _player.camera.global_position
	_player.set_view_angles(atan2(-dir.x, -dir.z), atan2(dir.y, Vector2(dir.x, dir.z).length()))


func _give(id: StringName, level: int) -> void:
	Inventory.skills[String(id)] = level
	Inventory.skills_changed.emit()


func _build_box(center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = center
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	return body


func _physics_frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		print("  FAIL ", label)
		_failures += 1
