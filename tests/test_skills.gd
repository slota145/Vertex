extends Node
## Test drzewka rozwoju: krzywa XP i poziomy, punkty, progi ścieżek, wykup i limity, reset za kredyty,
## zapis, źródła XP (zabicie, elita, zlecenie, dostawa) i perki etapu 1: Oszczędny magazynek,
## Szybka ręka, Zmysł łowcy, Dalszy doskok, Ściana stali, Kontra.
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")
const SAVE_PATH: String = "user://test_skills_save.json"

var _failures: int = 0
var _player: Player
var _hits: Array[HitResult] = []
var _ripostes: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	_test_curve()
	_test_points_and_tiers()
	_test_respec()
	_test_save()
	_test_xp_sources_simple()
	_build_floor()
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	await _physics_frames(5)
	_player.katana.hit_landed.connect(func(result: HitResult) -> void: _hits.append(result))
	_player.katana.riposte_landed.connect(func() -> void: _ripostes += 1)
	await _test_kill_xp()
	await _test_thrifty()
	await _test_quick_hand()
	await _test_hunter_sense()
	await _test_long_lunge()
	await _test_steel_wall()
	await _test_riposte()
	Inventory.reset()

	if _failures == 0:
		print("TESTS PASSED")
		get_tree().quit(0)
	else:
		print("TESTS FAILED: %d" % _failures)
		get_tree().quit(1)


func _test_curve() -> void:
	var tree: SkillTreeData = Inventory.get_skill_tree()
	_check(tree.get_level(0) == 1, "start: poziom 1")
	_check(tree.get_total_for(2) == tree.get_step(1) and tree.get_level(tree.get_step(1) - 1) == 1
			and tree.get_level(tree.get_step(1)) == 2, "próg poziomu 2 = %d XP" % tree.get_step(1))
	_check(tree.get_step(10) > tree.get_step(2), "kolejne poziomy wymagają więcej XP")
	_check(tree.get_level(10000000) == tree.max_level, "poziom ma limit %d" % tree.max_level)
	_check(tree.get_total_for(5) == tree.get_step(1) + tree.get_step(2) + tree.get_step(3) + tree.get_step(4),
			"łączne XP do poziomu = suma kroków")
	for path: StringName in SkillTreeData.PATHS:
		var count: int = 0
		for skill: SkillData in tree.get_path_skills(path):
			if skill.tier == 1:
				count += 1
		_check(count == 3, "ścieżka %s ma 3 perki progu I" % path)


func _test_points_and_tiers() -> void:
	Inventory.reset()
	var levels: Array[bool] = []
	var on_gain := func(_amount: int, level_up: bool) -> void: levels.append(level_up)
	Inventory.xp_gained.connect(on_gain)
	_check(Inventory.get_skill_points() == 0, "bez XP brak punktów")
	_check(not Inventory.buy_skill(&"gun_thrifty") and Inventory.skill_block_reason(&"gun_thrifty") == "brak punktów",
			"bez punktów nie da się kupić perku")
	var tree: SkillTreeData = Inventory.get_skill_tree()
	Inventory.add_xp(tree.get_total_for(4))
	_check(Inventory.get_level() == 4 and Inventory.get_skill_points() == 3, "poziom 4 = 3 punkty")
	_check(levels.size() == 1 and levels[0], "sygnał XP z awansem")
	Inventory.add_xp(1)
	_check(levels.size() == 2 and not levels[1], "sygnał XP bez awansu")
	Inventory.xp_gained.disconnect(on_gain)
	_check(Inventory.buy_skill(&"gun_thrifty") and Inventory.get_skill_level(&"gun_thrifty") == 1,
			"wykup perku zużywa punkt")
	_check(is_equal_approx(Inventory.get_skill_value(&"gun_thrifty"), 0.1), "wartość poziomu 1")
	Inventory.buy_skill(&"gun_thrifty")
	Inventory.buy_skill(&"gun_thrifty")
	_check(Inventory.get_skill_level(&"gun_thrifty") == 3 and Inventory.get_skill_points() == 0, "3 poziomy = 3 punkty")
	_check(is_equal_approx(Inventory.get_skill_value(&"gun_thrifty"), 0.3), "wartość poziomu 3")
	Inventory.add_xp(tree.get_total_for(8) - Inventory.xp)
	_check(Inventory.skill_block_reason(&"gun_thrifty") == "maksymalny poziom", "limit poziomu perku")
	_check(Inventory.skill_block_reason(&"psi_black_hole") == "wkrótce", "perki z kolejnych etapów: wkrótce")
	# Próg II ścieżki wymaga 5 wydanych w niej punktów.
	var piercing: SkillData = tree.get_skill(&"gun_piercing")
	piercing.available = true
	_check(Inventory.get_path_points(&"gun") == 3 and Inventory.skill_block_reason(&"gun_piercing") == "wymaga 5 pkt w ścieżce",
			"próg II zamknięty przy 3 punktach w ścieżce")
	Inventory.buy_skill(&"melee_riposte")
	_check(Inventory.get_path_points(&"gun") == 3, "punkty innej ścieżki się nie liczą")
	Inventory.buy_skill(&"gun_quick_hand")
	Inventory.buy_skill(&"gun_quick_hand")
	_check(Inventory.get_path_points(&"gun") == 5 and Inventory.skill_block_reason(&"gun_piercing") == "",
			"próg II otwarty po 5 punktach")
	piercing.available = false


func _test_respec() -> void:
	var spent: int = Inventory.get_spent_points()
	var price: int = Inventory.get_respec_price()
	_check(price == Inventory.get_skill_tree().respec_base + Inventory.get_skill_tree().respec_per_level * Inventory.get_level(),
			"cena resetu rośnie z poziomem (%d kr)" % price)
	Inventory.stash_credits = price - 1
	_check(not Inventory.respec() and Inventory.get_spent_points() == spent, "reset wymaga kredytów")
	Inventory.stash_credits = price + 5
	var points: int = Inventory.get_skill_points()
	_check(Inventory.respec(), "reset za kredyty")
	_check(Inventory.stash_credits == 5 and Inventory.get_spent_points() == 0 and Inventory.get_skill_points() == points + spent,
			"reset zwraca wszystkie punkty")
	_check(Inventory.respec_block_reason() == "brak wydanych punktów", "pusty reset niemożliwy")


func _test_save() -> void:
	var old_path: String = Inventory.save_path
	Inventory.save_path = SAVE_PATH
	Inventory.buy_skill(&"melee_steel_wall")
	Inventory.buy_skill(&"melee_steel_wall")
	var xp: int = Inventory.xp
	Inventory.save_game()
	Inventory.reset()
	_check(Inventory.xp == 0 and Inventory.get_skill_level(&"melee_steel_wall") == 0, "reset czyści XP i perki")
	Inventory.load_game()
	_check(Inventory.xp == xp and Inventory.get_skill_level(&"melee_steel_wall") == 2, "zapis: XP i poziomy perków")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	Inventory.save_path = old_path
	Inventory.reset()


func _test_xp_sources_simple() -> void:
	var tree: SkillTreeData = Inventory.get_skill_tree()
	EventBus.contract_completed.emit(RefCounted.new())
	_check(Inventory.xp == tree.contract_xp, "zlecenie: +%d XP" % tree.contract_xp)
	Inventory.carried_scrap = 50
	var before: int = Inventory.xp
	Inventory.deliver()
	_check(Inventory.xp - before == 50 / tree.scrap_per_xp, "dostawa złomu daje XP (%d)" % (Inventory.xp - before))
	Inventory.reset()


func _test_kill_xp() -> void:
	var guard: GuardEnemy = _spawn_guard(Vector3(20, 0, -10))
	var elite: GuardEnemy = _spawn_guard(Vector3(-20, 0, -10))
	elite.make_elite(2.0, 1.0)
	await _physics_frames(3)
	var base_xp: int = Inventory.get_kill_xp(guard)
	_check(base_xp > 0, "strażnik bez tabeli łupu daje domyślne XP (%d)" % base_xp)
	EventBus.enemy_killed.emit(guard, _player)
	_check(Inventory.xp == base_xp, "zabicie strażnika: +%d XP" % base_xp)
	EventBus.enemy_killed.emit(elite, _player)
	var elite_xp: int = roundi(base_xp * Inventory.get_skill_tree().elite_xp_mult)
	_check(Inventory.xp == base_xp + elite_xp, "elita daje więcej XP (+%d)" % elite_xp)
	guard.queue_free()
	elite.queue_free()
	Inventory.reset()
	await _physics_frames(5)


func _test_thrifty() -> void:
	await _press(&"weapon_slot_1")
	await _physics_frames(10)
	var rifle: HitscanWeapon = _player.rifle
	_player.set_view_angles(0.0, 0.6)
	seed(1234)
	var used: int = await _shots_used(rifle, 20)
	_check(used == 20, "bez perku każdy strzał zużywa nabój")
	_give_skill(&"gun_thrifty", 3)
	used = await _shots_used(rifle, 20)
	_check(used < 20 and used >= 8, "Oszczędny magazynek: 20 strzałów zużyło %d naboi" % used)
	Inventory.reset()


func _shots_used(rifle: HitscanWeapon, shots: int) -> int:
	rifle.ammo_in_magazine = rifle.data.magazine_size
	for i: int in shots:
		rifle.call(&"_fire")
	await _physics_frames(2)
	return rifle.data.magazine_size - rifle.ammo_in_magazine


func _test_quick_hand() -> void:
	var rifle: HitscanWeapon = _player.rifle
	Inventory.set_reserve(&"rifle", 100)
	_give_skill(&"gun_quick_hand", 1)
	rifle.ammo_in_magazine = 4
	var result := HitResult.new()
	result.killed = true
	rifle.call(&"_on_hit_confirmed", result)
	_check(rifle.ammo_in_magazine == rifle.data.magazine_size and rifle.reserve_ammo == 100 - (rifle.data.magazine_size - 4),
			"Szybka ręka: zabicie dopełnia magazynek z zapasu")
	# Poz. 2: ostatni nabój bije ×2.
	_give_skill(&"gun_quick_hand", 2)
	var full: float = await _rifle_damage(rifle.data.magazine_size)
	var last: float = await _rifle_damage(1)
	_check(full > 0.0 and is_equal_approx(last, full * HitscanWeapon.QUICK_HAND_DAMAGE_MULT),
			"Szybka ręka poz. 2: ostatni nabój ×2 (%.0f → %.0f)" % [full, last])
	var second: float = await _rifle_damage(2)
	_check(is_equal_approx(second, full), "przedostatni nabój bez premii na poz. 2")
	Inventory.reset()


## Obrażenia jednego strzału karabinu w tułów nieruchomego strażnika przy danym stanie magazynka.
func _rifle_damage(in_magazine: int) -> float:
	var rifle: HitscanWeapon = _player.rifle
	var guard: GuardEnemy = _spawn_guard(Vector3(0, 0, -5))
	await _physics_frames(3)
	guard.set_physics_process(false)
	_aim_at(guard.global_position + Vector3(0, 1.1, 0))
	rifle.current_spread_deg = 0.0
	rifle.ammo_in_magazine = in_magazine
	var before: float = guard.get_health_ratio()
	rifle.call(&"_fire")
	var lost: float = (before - guard.get_health_ratio()) * guard.max_health
	guard.queue_free()
	await _physics_frames(30)
	return lost


func _test_hunter_sense() -> void:
	var rifle: HitscanWeapon = _player.rifle
	Input.action_press(&"aim")
	await _physics_frames(3)
	_check(rifle.is_aiming and rifle.get_hunter_sense_range() == 0.0, "bez perku brak Zmysłu łowcy")
	_give_skill(&"gun_hunter_sense", 2)
	_check(is_equal_approx(rifle.get_hunter_sense_range(), 30.0), "Zmysł łowcy poz. 2: 30 m przy celowaniu")
	Input.action_release(&"aim")
	await _physics_frames(3)
	_check(rifle.get_hunter_sense_range() == 0.0, "Zmysł łowcy tylko przy celowaniu")
	Inventory.reset()


func _test_long_lunge() -> void:
	await _press(&"weapon_slot_2")
	await _physics_frames(15)
	_check(await _lunges_at(11.0) == false, "bez perku brak doskoku na 11 m")
	_give_skill(&"melee_long_lunge", 3)
	_check(await _lunges_at(11.0), "Dalszy doskok poz. 3: doskok na 11 m")
	Inventory.reset()


func _lunges_at(distance: float) -> bool:
	_player.global_position = Vector3(0, 0, 10)
	_player.velocity = Vector3.ZERO
	await _physics_frames(10)
	var guard: GuardEnemy = _spawn_guard(Vector3(0, 0, 10 - distance))
	await _physics_frames(3)
	guard.set_physics_process(false)
	_aim_at(guard.get_aim_point())
	await _physics_frames(15)
	Input.action_press(&"fire")
	await _physics_frames(3)
	Input.action_release(&"fire")
	var lunged: bool = _player.global_position.z < 9.5
	await _physics_frames(30)
	guard.queue_free()
	_player.global_position = Vector3(0, 0, 10)
	_player.velocity = Vector3.ZERO
	await _physics_frames(20)
	return lunged


func _test_steel_wall() -> void:
	_give_skill(&"melee_steel_wall", 1)
	_player.set_view_angles(0.0, 0.0)
	var from: Vector3 = _player.camera.global_position + Vector3(0, 0, -8)
	_check(is_equal_approx(await _blocked_loss(from), 10.0 * 0.12), "Ściana stali poz. 1: blok przepuszcza 12%")
	# Pod kątem 75° (poza łukiem 130°) blok nie działa; poz. 2 poszerza łuk.
	var side: Vector3 = _player.camera.global_position + Vector3(-8.0 * sin(deg_to_rad(75.0)), 0, -8.0 * cos(deg_to_rad(75.0)))
	_check(is_equal_approx(await _blocked_loss(side), 10.0), "poz. 1: trafienie z boku poza blokiem")
	_give_skill(&"melee_steel_wall", 2)
	_check(is_equal_approx(await _blocked_loss(side), 10.0 * 0.07), "poz. 2: szerszy łuk i 7%")
	Inventory.reset()


func _blocked_loss(from: Vector3) -> float:
	_player.health.reset()
	_player.shield.reset()
	Input.action_press(&"aim")
	await _physics_frames(int(_player.katana.data.parry_window * 60.0) + 4)
	var total: float = _player.health.health + _player.shield.shield
	_player.take_damage(10.0, from, null)
	var lost: float = total - _player.health.health - _player.shield.shield
	Input.action_release(&"aim")
	await _physics_frames(int(_player.katana.data.parry_cooldown * 60.0) + 4)
	return lost


func _test_riposte() -> void:
	var katana: MeleeWeapon = _player.katana
	_player.health.reset()
	_player.shield.reset()
	var normal: HitResult = await _cut_after_parry(false)
	_check(normal != null, "zwykłe cięcie trafia")
	_give_skill(&"melee_riposte", 1)
	var riposte: HitResult = await _cut_after_parry(true)
	_check(riposte != null and riposte.is_crit, "Kontra: cięcie po paradzie jest krytyczne")
	if normal != null and riposte != null:
		_check(is_equal_approx(riposte.damage, normal.damage * 2.0),
				"Kontra poz. 1: ×2 obrażeń (%.0f → %.0f)" % [normal.damage, riposte.damage])
	_check(_ripostes == 1 and not katana.has_riposte(), "kontra zużyta jednym cięciem")
	Inventory.reset()


## Parada strzału strażnika, potem cięcie; zwraca trafienie cięcia (null = brak w 3 klatkach).
func _cut_after_parry(expect_riposte: bool) -> HitResult:
	var katana: MeleeWeapon = _player.katana
	_player.global_position = Vector3(0, 0, 10)
	_player.velocity = Vector3.ZERO
	await _physics_frames(10)
	var guard: GuardEnemy = _spawn_guard(Vector3(0, 0, 8.2))
	guard.max_health = 100000.0
	await _physics_frames(3)
	guard.set_physics_process(false)
	_aim_at(guard.global_position + Vector3(0, 1.1, 0))
	Input.action_press(&"aim")
	await _physics_frames(2)
	_player.take_damage(5.0, guard.global_position + Vector3(0, 1.4, 0), guard)
	_check(katana.has_riposte() == expect_riposte, "kontra gotowa po paradzie: %s" % expect_riposte)
	Input.action_release(&"aim")
	await _physics_frames(40)
	_hits.clear()
	Input.action_press(&"fire")
	await _physics_frames(3)
	Input.action_release(&"fire")
	var hit: HitResult = _hits[0] if not _hits.is_empty() else null
	if not expect_riposte:
		# Zwykłe cięcie ma zamach — trafienie później.
		_check(hit == null, "zwykłe cięcie nie trafia od razu")
		await _physics_frames(20)
		hit = _hits[0] if not _hits.is_empty() else null
	await _physics_frames(40)
	guard.queue_free()
	await _physics_frames(5)
	return hit


func _give_skill(id: StringName, level: int) -> void:
	Inventory.skills[String(id)] = level


func _spawn_guard(pos: Vector3) -> GuardEnemy:
	var guard := GUARD_SCENE.instantiate() as GuardEnemy
	guard.position = pos
	guard.rotation.y = 0.0 if _player == null or pos.z < _player.global_position.z else PI
	guard.respawn_time = 0.0
	add_child(guard)
	return guard


func _aim_at(point: Vector3) -> void:
	var dir: Vector3 = point - _player.camera.global_position
	var yaw: float = atan2(-dir.x, -dir.z)
	var pitch: float = atan2(dir.y, Vector2(dir.x, dir.z).length())
	_player.set_view_angles(yaw, pitch)


func _press(action: StringName) -> void:
	Input.action_press(action)
	await _physics_frames(1)
	Input.action_release(action)


func _build_floor() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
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
