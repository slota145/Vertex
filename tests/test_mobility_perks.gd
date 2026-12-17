extends Node
## Test perków progu II mobilności: Proca (doładowanie po puszczeniu linki w dobrym momencie, bez perku
## i poza momentem nic), Podwójne linki (bez perku nowy strzał czeka na powrót haka, z perkiem leci od razu
## i szybciej), Parkour (bieg w górę ściany i wzdłuż ściany bez linki, raz na lot, odbicie skokiem) i Uderzenie
## z powietrza (za nisko nic, pikowanie, fala rani i oszałamia wrogów w promieniu, siła rośnie z wysokością).
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const GUARD_SCENE: PackedScene = preload("res://scenes/enemies/guard.tscn")
## Wysoka ściana na z = -40 (cel linek), druga na x = 60 (parkour).
const HOOK_WALL_Z: float = -40.0
const PARKOUR_X: float = 60.0

var _failures: int = 0
var _player: Player
var _slings: int = 0
var _pounds: Array[Vector2] = []


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	_build_box(Vector3(0, -0.5, 0), Vector3(400, 1, 400))
	_build_box(Vector3(0, 15, HOOK_WALL_Z - 0.5), Vector3(80, 30, 1))
	_build_box(Vector3(PARKOUR_X + 0.5, 15, 0), Vector3(1, 30, 80))
	_player = PLAYER_SCENE.instantiate() as Player
	add_child(_player)
	await _physics_frames(5)
	_player.health.max_health = 100000.0
	_player.health.reset()
	_player.slingshot_fired.connect(func() -> void: _slings += 1)
	_player.ground_pounded.connect(func(height: float, hits: int) -> void: _pounds.append(Vector2(height, hits)))

	await _test_slingshot()
	await _test_double_hooks()
	await _test_parkour_up()
	await _test_parkour_side()
	await _test_ground_pound()

	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	# Dźwięk fali musi wybrzmieć przed wyjściem.
	await _physics_frames(90)
	if _failures == 0:
		print("TESTS PASSED")
	else:
		print("TESTS FAILED: %d" % _failures)
	get_tree().quit(_failures)


func _test_slingshot() -> void:
	var hook: GrappleHook = _player.hook_left
	# Bez perku: puszczenie linki niczego nie dodaje.
	var v: Vector3 = await _swing_release(hook, Vector3(8, -8, 0))
	_check(_slings == 0 and v.x < 11.0, "Proca: bez perku puszczenie linki nic nie daje (v = %s)" % v)

	_give_skill(&"mob_slingshot", 1)
	var boost: float = Inventory.get_skill_value(&"mob_slingshot")
	v = await _swing_release(hook, Vector3(8, -8, 0), true)
	_check(_slings == 1 and v.x > 10.0 + boost - 1.0 and v.y > 2.0,
			"Proca: puszczenie w górnej części bujania doładowuje w przód i w górę (v = %s)" % v)

	# Prawie pod kotwicą (kąt od pionu za mały): nic.
	await _physics_frames(60)
	v = await _swing_release(hook, Vector3(1.5, -10, 0))
	_check(_slings == 1 and v.x < 11.0, "Proca: na dole wahadła bez doładowania (v = %s)" % v)
	# Lot w stronę kotwicy (bujanie dopiero schodzi w dół): nic.
	await _physics_frames(60)
	v = await _swing_release(hook, Vector3(-8, -8, 0))
	_check(_slings == 1, "Proca: przed kotwicą (lot do środka) bez doładowania")
	# Odnowienie: dwa puszczenia tuż po sobie.
	await _physics_frames(60)
	await _swing_release(hook, Vector3(8, -8, 0))
	v = await _swing_release(hook, Vector3(8, -8, 0))
	_check(_slings == 2 and v.x < 11.0, "Proca: odnowienie blokuje drugie doładowanie od razu")
	_give_skill(&"mob_slingshot", 0)


## Linka zaczepiona nad graczem, gracz w locie w +x z podanym przesunięciem od kotwicy; puszczenie linki.
func _swing_release(hook: GrappleHook, offset: Vector3, check_ready: bool = false) -> Vector3:
	var anchor := Vector3(0, 40, 0)
	_reset_player(anchor + offset - Vector3(0, 0.95, 0))
	Input.action_press(&"grapple_left")
	await _physics_frames(1)
	hook.state = GrappleHook.State.ATTACHED
	hook.anchor = anchor
	_player.global_position = anchor + offset - Vector3(0, 0.95, 0)
	hook.rope_length = hook.get_hip_position().distance_to(anchor) + 0.5
	_player.velocity = Vector3(10, 0, 0)
	if check_ready:
		_check(_player.is_slingshot_ready(), "Proca: HUD pokazuje gotowość (PROCA)")
	Input.action_release(&"grapple_left")
	await _physics_frames(1)
	var v: Vector3 = _player.velocity
	hook.state = GrappleHook.State.IDLE
	return v


func _test_double_hooks() -> void:
	var hook: GrappleHook = _player.hook_left
	_reset_player(Vector3.ZERO)
	_player.set_view_angles(deg_to_rad(hook.aim_angle_deg) * hook.side, deg_to_rad(10.0))
	await _physics_frames(3)
	_check(hook.has_target, "Podwójne linki: linka ma cel na ścianie")
	var base_frames: int = await _frames_to_attach(hook)
	# Bez perku: nowy strzał przy wracającym haku czeka, aż hak wróci.
	await _click_hook(hook)
	_check(hook.state == GrappleHook.State.RETRACTING and hook.is_fire_queued(),
			"bez perku nowy strzał czeka na powrót haka")
	var attached: bool = false
	for i: int in 60:
		await _physics_frames(1)
		if hook.is_attached():
			attached = true
			break
	_check(attached and not hook.is_fire_queued(), "zapamiętany strzał wylatuje po powrocie haka")

	_give_skill(&"mob_double_hooks", 1)
	await _physics_frames(2)
	_check(hook.instant_refire and hook.flight_mult > 1.0, "perk włącza natychmiastowy strzał i szybszy lot")
	await _click_hook(hook)
	_check(hook.state == GrappleHook.State.FLYING and not hook.is_fire_queued(),
			"z perkiem nowy hak wylatuje od razu z biodra")
	await _release_hook()
	var fast_frames: int = await _frames_to_attach(hook)
	_check(fast_frames < base_frames, "z perkiem hak leci szybciej (%d < %d klatek)" % [fast_frames, base_frames])
	await _release_hook()
	_give_skill(&"mob_double_hooks", 0)
	await _physics_frames(2)
	_check(not hook.instant_refire and is_equal_approx(hook.flight_mult, 1.0), "bez perku zwykła linka")


## Wciśnięcie linki (hak zaczepia się) → puszczenie → od razu ponowne wciśnięcie.
func _click_hook(hook: GrappleHook) -> void:
	Input.action_press(&"grapple_left")
	for i: int in 60:
		await _physics_frames(1)
		if hook.is_attached():
			break
	Input.action_release(&"grapple_left")
	await _physics_frames(1)
	Input.action_press(&"grapple_left")
	await _physics_frames(1)


func _frames_to_attach(hook: GrappleHook) -> int:
	await _release_hook()
	Input.action_press(&"grapple_left")
	var frames: int = 0
	for i: int in 120:
		await _physics_frames(1)
		frames += 1
		if hook.is_attached():
			break
	return frames


func _release_hook() -> void:
	Input.action_release(&"grapple_left")
	for i: int in 60:
		await _physics_frames(1)
		if _player.hook_left.state == GrappleHook.State.IDLE:
			break
	_reset_player(Vector3.ZERO)
	await _physics_frames(2)


func _test_parkour_up() -> void:
	# Bez perku: w powietrzu przy ścianie nic.
	_reset_player(Vector3(PARKOUR_X - 0.8, 3.0, 0))
	_player.set_view_angles(-PI * 0.5, 0.0)
	Input.action_press(&"move_forward")
	await _physics_frames(5)
	_check(not _player.is_parkouring(), "Parkour: bez perku brak biegu po ścianie")
	Input.action_release(&"move_forward")
	await _physics_frames(30)

	_give_skill(&"mob_parkour", 1)
	var duration: float = Inventory.get_skill_value(&"mob_parkour")
	_reset_player(Vector3(PARKOUR_X - 0.8, 3.0, 0))
	await _physics_frames(1)
	Input.action_press(&"move_forward")
	var start_y: float = _player.global_position.y
	var frames: int = 0
	var max_vy: float = 0.0
	await _physics_frames(1)
	_check(_player.is_parkouring(), "Parkour: „do przodu” przy ścianie w locie = bieg w górę")
	while _player.is_parkouring() and frames < 200:
		max_vy = maxf(max_vy, _player.velocity.y)
		frames += 1
		await _physics_frames(1)
	_check(absf(frames / 60.0 - duration) < 0.1 and max_vy > _player.parkour_up_speed - 0.5,
			"bieg w górę trwa czas perku (%.2f s, vy %.1f)" % [frames / 60.0, max_vy])
	_check(_player.global_position.y > start_y + 2.5, "gracz wbiegł wyżej (%.1f m)" % (_player.global_position.y - start_y))
	await _physics_frames(10)
	_check(not _player.is_parkouring(), "raz na lot: po końcu biegu nie zaczyna się drugi")
	Input.action_release(&"move_forward")
	for i: int in 200:
		if _player.is_on_floor():
			break
		await _physics_frames(1)

	# Skok w biegu = odbicie od ściany.
	_reset_player(Vector3(PARKOUR_X - 0.8, 3.0, 0))
	await _physics_frames(1)
	Input.action_press(&"move_forward")
	await _physics_frames(8)
	Input.action_press(&"jump")
	await _physics_frames(2)
	Input.action_release(&"jump")
	Input.action_release(&"move_forward")
	_check(not _player.is_parkouring() and _player.velocity.x < -4.0,
			"skok w biegu odbija od ściany (v = %s)" % _player.velocity)
	for i: int in 200:
		if _player.is_on_floor():
			break
		await _physics_frames(1)


func _test_parkour_side() -> void:
	# Szybki lot wzdłuż ściany (ściana po prawej): bieg w bok z łukiem w górę.
	_reset_player(Vector3(PARKOUR_X - 1.0, 4.0, 20))
	_player.set_view_angles(0.0, 0.0)
	await _physics_frames(1)
	_player.velocity = Vector3(0, 0, -11)
	Input.action_press(&"move_forward")
	await _physics_frames(2)
	_check(_player.is_parkouring(), "Parkour: szybki lot wzdłuż ściany = bieg w bok")
	_check(_player.velocity.z < -10.0 and _player.velocity.y > 0.5,
			"bieg w bok trzyma pęd i wznosi się na początku (v = %s)" % _player.velocity)
	var start_y: float = _player.global_position.y
	await _physics_frames(20)
	_check(_player.global_position.y > start_y - 0.3 and _player.global_position.z < 16.5,
			"bieg w bok nie spada (y %.1f, z %.1f)" % [_player.global_position.y, _player.global_position.z])
	Input.action_release(&"move_forward")
	# Za wolno: nic.
	for i: int in 200:
		if _player.is_on_floor():
			break
		await _physics_frames(1)
	_reset_player(Vector3(PARKOUR_X - 1.0, 4.0, 20))
	await _physics_frames(1)
	_player.velocity = Vector3(0, 0, -4)
	Input.action_press(&"move_forward")
	await _physics_frames(2)
	_check(not _player.is_parkouring(), "Parkour: za wolny lot wzdłuż ściany nie startuje biegu")
	Input.action_release(&"move_forward")
	_give_skill(&"mob_parkour", 0)
	for i: int in 200:
		if _player.is_on_floor():
			break
		await _physics_frames(1)


func _test_ground_pound() -> void:
	var center := Vector3(-40, 0, 30)
	var near: GuardEnemy = await _spawn_guard(center + Vector3(2, 0, 0))
	var far: GuardEnemy = await _spawn_guard(center + Vector3(9, 0, 0))
	near.set_physics_process(false)
	far.set_physics_process(false)
	# Bez perku: kucanie w locie nic nie robi.
	_reset_player(center + Vector3(0, 8, 0))
	await _crouch_click()
	_check(not _player.is_pounding(), "Uderzenie: bez perku kucanie w locie nic nie robi")
	await _land()

	_give_skill(&"mob_ground_pound", 1)
	var radius: float = Inventory.get_skill_value(&"mob_ground_pound")
	# Za nisko nad ziemią: nic.
	_reset_player(center + Vector3(0, 1.4, 0))
	await _physics_frames(1)
	await _crouch_click()
	_check(not _player.is_pounding(), "Uderzenie: za nisko nad ziemią nie startuje")
	await _land()

	var near_hp: float = near.get_health()
	var far_hp: float = far.get_health()
	_reset_player(center + Vector3(0, 6, 0))
	_player.velocity = Vector3(5, 0, 0)
	await _physics_frames(1)
	await _crouch_click()
	_check(_player.is_pounding() and _player.velocity.y <= -_player.pound_dive_speed + 0.5,
			"Uderzenie: pikowanie w dół (v = %s)" % _player.velocity)
	await _land()
	var low_damage: float = near_hp - near.get_health()
	_check(_pounds.size() == 1 and _pounds[0].y == 1.0, "fala trafia wroga w promieniu %.1f m (%s)" % [radius, _pounds])
	_check(low_damage > 0.0 and near.is_stunned(), "trafiony wróg traci zdrowie i jest oszołomiony (%.1f)" % low_damage)
	_check(is_equal_approx(far.get_health(), far_hp), "wróg poza promieniem bez obrażeń")
	_check(Vector2(_player.velocity.x, _player.velocity.z).length() < 1.0, "po lądowaniu bez poślizgu")

	near_hp = near.get_health()
	_reset_player(center + Vector3(0, 24, 0))
	await _physics_frames(1)
	await _crouch_click()
	await _land()
	var high_damage: float = near_hp - near.get_health()
	_check(_pounds.size() == 2 and _pounds[1].x > 20.0 and high_damage > low_damage * 1.5,
			"wyższy spadek = mocniejsza fala (%.1f m: %.1f vs %.1f)" % [_pounds[1].x, high_damage, low_damage])
	_give_skill(&"mob_ground_pound", 0)


func _crouch_click() -> void:
	Input.action_press(&"crouch")
	await _physics_frames(2)
	Input.action_release(&"crouch")


func _land() -> void:
	for i: int in 240:
		await _physics_frames(1)
		if _player.is_on_floor():
			break
	await _physics_frames(2)


func _spawn_guard(pos: Vector3) -> GuardEnemy:
	var guard := GUARD_SCENE.instantiate() as GuardEnemy
	guard.position = pos
	guard.respawn_time = 0.0
	guard.max_health = 400.0
	add_child(guard)
	await _physics_frames(3)
	guard.is_armed = false
	return guard


func _reset_player(pos: Vector3) -> void:
	_player.global_position = pos + Vector3(0, 0.05, 0)
	_player.velocity = Vector3.ZERO


func _give_skill(id: StringName, level: int) -> void:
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
