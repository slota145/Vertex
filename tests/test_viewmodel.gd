extends Node
## Test modelu karabinu w dłoni (`RifleViewmodel`): znaczniki z modelu, cykl zamka przy strzale,
## zaczep zamka po ostatnim naboju i jego zwolnienie, pokrywa okna wyrzutowego, pasek amunicji,
## połączenie z `HitscanWeapon` gracza, ręce (IK) na chwytach, przeładowanie taktyczne i z pustego
## (magazynek w dłoni, zrzucony magazynek, dociągnięcie zamka), łuski.
## Strzelba (`ShotgunViewmodel`): pompka po strzale z wyrzutem łuski, otwarty zamek po ostatnim naboju
## i jego domknięcie, ładowanie po jednym naboju (nabój w dłoni, klapka okna ładowania), strzał przerywa ładowanie.
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const STEP: float = 1.0 / 60.0

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	_test_model()
	_test_bolt_cycle()
	_test_hold_open()
	_test_indicator()
	_test_reload_tracks()
	await _test_player_rifle()
	_test_shotgun_model()
	_test_shotgun_pump()
	_test_shotgun_open_action()
	_test_shotgun_reload_tracks()
	await _test_player_shotgun()

	if _failures == 0:
		print("TESTS PASSED")
		get_tree().quit(0)
	else:
		print("TESTS FAILED: %d" % _failures)
		get_tree().quit(1)


func _test_model() -> void:
	var vm := RifleViewmodel.new()
	add_child(vm)
	_check(vm.get_muzzle() != null and vm.get_muzzle().position.z < -0.45,
			"wylot lufy z modelu z przodu (z = %.3f)" % vm.get_muzzle().position.z)
	_check(vm.get_ejector() != null and vm.get_ejector().position.x > 0.0, "okno wyrzutowe po prawej")
	_check(vm.get_sight_offset().y > 0.05, "oko celownika nad osią lufy (%.3f)" % vm.get_sight_offset().y)
	_check(is_zero_approx(vm.get_bolt_offset()), "zamek na starcie z przodu")
	_check(is_zero_approx(vm.get_dust_cover_open()), "pokrywa na starcie zamknięta")
	vm.queue_free()


func _test_bolt_cycle() -> void:
	var vm := RifleViewmodel.new()
	add_child(vm)
	vm.on_fired(0.1, false)
	_step(vm, 2, 1.0)
	var back: float = vm.get_bolt_offset()
	_check(back > 0.6, "zamek cofa się zaraz po strzale (%.2f)" % back)
	_step(vm, 10, 1.0)
	_check(vm.get_bolt_offset() < 0.01, "zamek wraca przed następnym strzałem (%.3f)" % vm.get_bolt_offset())
	_check(vm.get_dust_cover_open() > 0.99, "pierwszy strzał otwiera pokrywę i zostaje otwarta")
	vm.queue_free()


func _test_hold_open() -> void:
	var vm := RifleViewmodel.new()
	add_child(vm)
	vm.on_fired(0.1, true)
	_step(vm, 30, 0.0)
	_check(vm.bolt_locked and vm.get_bolt_offset() > 0.99, "po ostatnim naboju zamek zostaje z tyłu")
	_step(vm, 5, 0.0, 0.5, RifleReload.Kind.EMPTY)
	_check(vm.bolt_locked, "w połowie przeładowania zamek dalej na zaczepie")
	_step(vm, 1, 0.0, 0.7, RifleReload.Kind.EMPTY)
	_check(vm.bolt_locked and vm.get_bolt_offset() > 0.99, "dłoń trzyma zamek z tyłu (%.2f)" % vm.get_bolt_offset())
	_step(vm, 1, 0.0, 0.72, RifleReload.Kind.EMPTY)
	_check(vm.get_bolt_offset() > 1.03, "zamek dociągnięty za zaczep (%.2f)" % vm.get_bolt_offset())
	_step(vm, 1, 0.0, 0.8, RifleReload.Kind.EMPTY)
	_check(not vm.bolt_locked, "puszczona rączka zwalnia zamek")
	_step(vm, 8, 1.0)
	_check(vm.get_bolt_offset() < 0.01, "zwolniony zamek wraca do przodu (%.3f)" % vm.get_bolt_offset())
	# Magazynek dopełniony bez przeładowania (szybka ręka) też zwalnia zaczep.
	vm.on_fired(0.1, true)
	_step(vm, 30, 0.0)
	_step(vm, 8, 0.5)
	_check(not vm.bolt_locked and vm.get_bolt_offset() < 0.01, "naboje bez przeładowania zwalniają zamek")
	vm.queue_free()


func _test_indicator() -> void:
	var vm := RifleViewmodel.new()
	add_child(vm)
	_step(vm, 1, 0.5)
	_check(is_equal_approx(vm.get_indicator_fill(), 0.5), "pasek amunicji w połowie (%.2f)" % vm.get_indicator_fill())
	_step(vm, 1, 0.0)
	_check(vm.get_indicator_fill() == 0.0, "pusty magazynek gasi pasek")
	vm.queue_free()


func _test_reload_tracks() -> void:
	var vm := RifleViewmodel.new()
	add_child(vm)
	var dropped: int = get_tree().get_nodes_in_group(&"dropped_magazine").size()
	var states: Array[StringName] = []
	for t: float in [0.1, 0.35, 0.5, 0.7, 0.95]:
		_step(vm, 1, 0.5, t, RifleReload.Kind.TACTICAL)
		states.append(vm.get_magazine_state())
	var expected: Array[StringName] = [&"gun", &"hand", &"hidden", &"hand", &"gun"]
	_check(states == expected,
			"taktyczne: magazynek w broni, w dłoni, odrzucony, nowy w dłoni, w broni (%s)" % [states])
	_check(get_tree().get_nodes_in_group(&"dropped_magazine").size() == dropped + 1, "taktyczne odrzuca stary magazynek")
	_check(not vm.get_magazine().visible or vm.get_magazine_state() == &"gun", "magazynek widoczny tylko w broni lub dłoni")
	_step(vm, 1, 0.5)
	_check(vm.get_magazine_state() == &"gun" and vm.get_magazine().visible, "po przeładowaniu magazynek w broni")
	_step(vm, 1, 0.0, 0.1, RifleReload.Kind.EMPTY)
	_check(vm.get_magazine_state() == &"hidden" and not vm.get_magazine().visible, "z pustego: stary magazynek od razu wypada")
	_check(get_tree().get_nodes_in_group(&"dropped_magazine").size() == dropped + 2, "pusty magazynek spada jako ciało")
	_check(vm.position.length() > 0.05, "broń przechyla się do wymiany magazynka")
	_step(vm, 30, 1.0)
	_check(vm.position.length() < 0.005, "po przeładowaniu broń wraca do chwytu")
	_check(RifleReload.event_time(RifleReload.Kind.EMPTY, &"bolt_release") > RifleReload.event_time(RifleReload.Kind.EMPTY, &"mag_in"),
			"zamek zwalniany po wsunięciu magazynka")
	vm.queue_free()


func _test_player_rifle() -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0, -0.5, 0)
	add_child(floor_body)
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	await _physics_frames(5)
	player.switch_weapon(0)
	var rifle: HitscanWeapon = player.get_firearm()
	var vm: RifleViewmodel = rifle.get_viewmodel()
	_check(vm != null, "karabin gracza ma model z ruchomymi częściami")
	_check((player.get_weapons()[2] as HitscanWeapon).get_viewmodel() == null, "strzelba bez modelu karabinu")
	_check((player.get_weapons()[2] as HitscanWeapon).get_shotgun_viewmodel() != null, "strzelba ma własny model")
	_check(rifle.get_shotgun_viewmodel() == null, "karabin bez modelu strzelby")
	if vm == null:
		return
	await _physics_frames(10)
	var arms: FppArms = rifle.get_arms()
	_check(arms != null, "karabin ma ręce")
	if arms != null:
		for pair: Array in [[&"r", &"grip_r"], [&"l", &"handguard_l"]]:
			var side: StringName = pair[0]
			var anchor: Transform3D = arms.get_parent_node_3d().global_transform.affine_inverse() \
					* vm.get_hand_anchor(pair[1] as StringName).global_transform
			var wrist: Transform3D = arms.get_wrist(side)
			_check(wrist.origin.distance_to(anchor.origin) < 0.002,
					"nadgarstek %s na chwycie (%.4f m)" % [side, wrist.origin.distance_to(anchor.origin)])
			var arm: float = arms.get_elbow(side).distance_to(wrist.origin)
			_check(is_equal_approx(snappedf(arm, 0.001), FppArms.FORE_LEN), "przedramię %s ma stałą długość (%.3f)" % [side, arm])
	rifle.ammo_in_magazine = 1
	Input.action_press(&"fire")
	await _physics_frames(2)
	Input.action_release(&"fire")
	_check(vm.get_casing_count() == 1, "strzał wyrzuca łuskę w przestrzeni broni (%d)" % vm.get_casing_count())
	await _physics_frames(45)
	_check(vm.get_casing_count() == 0, "łuska znika po wylocie z kadru")
	_check(rifle.ammo_in_magazine == 0 and vm.bolt_locked, "ostatni nabój gracza blokuje zamek z tyłu")
	rifle.start_reload()
	_check(rifle.is_empty_reload() and is_equal_approx(rifle.get_reload_duration(),
			rifle.data.reload_time * rifle.data.reload_empty_mult) and rifle.get_reload_duration() > rifle.data.reload_time,
			"przeładowanie z pustego trwa dłużej (%.2f s)" % rifle.get_reload_duration())
	while rifle.is_reloading and rifle.reload_progress < 0.38:
		await get_tree().physics_frame
	await get_tree().process_frame
	if arms != null:
		var mag_dist: float = vm.get_magazine().global_position.distance_to(arms.get_wrist_global(&"l").origin)
		_check(vm.get_magazine_state() == &"hand" and mag_dist < 0.2,
				"nowy magazynek jedzie w lewej dłoni (%.3f m od nadgarstka)" % mag_dist)
	_check(not get_tree().get_nodes_in_group(&"dropped_magazine").is_empty(), "pusty magazynek leży w świecie")
	await get_tree().create_timer(rifle.get_reload_duration() + 0.3).timeout
	_check(rifle.ammo_in_magazine == rifle.data.magazine_size and not vm.bolt_locked,
			"przeładowanie gracza zwalnia zamek (%d naboi)" % rifle.ammo_in_magazine)
	rifle.ammo_in_magazine = 10
	rifle.start_reload()
	_check(not rifle.is_empty_reload() and is_equal_approx(rifle.get_reload_duration(), rifle.data.reload_time),
			"taktyczne przeładowanie w zwykłym czasie")
	player.queue_free()
	await _physics_frames(2)


func _test_shotgun_model() -> void:
	var vm := ShotgunViewmodel.new()
	add_child(vm)
	_check(vm.get_muzzle() != null and vm.get_muzzle().position.z < -0.5,
			"wylot lufy strzelby z przodu (z = %.3f)" % vm.get_muzzle().position.z)
	_check(vm.get_ejector() != null and vm.get_ejector().position.x > 0.0, "okno wyrzutowe strzelby po prawej")
	_check(vm.get_sight_offset().y > 0.04, "oko celownika strzelby nad osią lufy (%.3f)" % vm.get_sight_offset().y)
	_check(vm.get_gate_mouth() != null and vm.get_gate_mouth().position.y < -0.03, "okno ładowania pod komorą")
	_check(is_zero_approx(vm.get_pump_offset()) and not vm.is_cycling(), "czółno na starcie z przodu")
	_check(not vm.get_hand_shell().visible and not vm.is_chambering(), "na starcie żaden nabój nie jest widoczny")
	vm.queue_free()


func _test_shotgun_pump() -> void:
	var vm := ShotgunViewmodel.new()
	add_child(vm)
	vm.on_fired(0.8, false)
	var peak: float = 0.0
	var peak_bolt: float = 0.0
	var hull: bool = false
	var chambered: bool = false
	for i: int in 30:
		vm.animate(STEP, 5, false, -1.0)
		peak = maxf(peak, vm.get_pump_offset())
		peak_bolt = maxf(peak_bolt, vm.get_bolt_offset())
		hull = hull or vm.get_casing_count() > 0
		chambered = chambered or vm.is_chambering()
	_check(peak > 0.99 and peak_bolt > 0.99, "pompka cofa czółno i zamek (%.2f / %.2f)" % [peak, peak_bolt])
	_check(hull, "pompka wyrzuca łuskę")
	_check(chambered, "w drodze do przodu widać nabój wchodzący do komory")
	_check(vm.get_pump_offset() < 0.01 and not vm.is_cycling() and not vm.action_open,
			"czółno wraca do przodu (%.3f)" % vm.get_pump_offset())
	_step_sg(vm, 60, 5)
	_check(vm.get_casing_count() == 0, "łuska strzelby znika po wylocie z kadru")
	# Szybsza broń = szybsza pompka.
	vm.on_fired(0.3, false)
	_step_sg(vm, 20, 5)
	_check(not vm.is_cycling(), "krótki odstęp strzałów skraca pompkę")
	vm.queue_free()


func _test_shotgun_open_action() -> void:
	var vm := ShotgunViewmodel.new()
	add_child(vm)
	vm.on_fired(0.8, true)
	_step_sg(vm, 40, 0)
	_check(vm.action_open and vm.get_pump_offset() > 0.99, "po ostatnim naboju czółno zostaje z tyłu")
	_check(vm.get_casing_count() == 1, "pusta łuska też wylatuje (%d)" % vm.get_casing_count())
	_step_sg(vm, 10, 1, 0.5)
	_check(vm.action_open, "w trakcie ładowania zamek dalej otwarty")
	_step_sg(vm, 30, 1)
	_check(not vm.action_open and vm.get_pump_offset() < 0.01, "po ładowaniu dłoń dosyła nabój i zamyka zamek")
	# Strzał przy otwartym zamku domyka go od razu.
	vm.on_fired(0.8, true)
	_step_sg(vm, 40, 0)
	vm.on_fired(0.8, false)
	_check(not vm.action_open, "strzał zamyka otwarty zamek")
	vm.queue_free()


func _test_shotgun_reload_tracks() -> void:
	_check(ShotgunReload.shell_state(0.1) == &"hidden" and ShotgunReload.shell_state(0.5) == &"hand"
			and ShotgunReload.shell_state(0.97) == &"hidden", "nabój: ładownica -> dłoń -> magazynek")
	_check(ShotgunReload.gate_open(0.5) < 0.01 and ShotgunReload.gate_open(0.9) > 0.99
			and ShotgunReload.gate_open(1.0) < 0.01, "klapka okna ładowania uchyla się przy wpychaniu")
	var vm := ShotgunViewmodel.new()
	add_child(vm)
	var states: Array[StringName] = []
	for round_i: int in 2:
		for i: int in 21:
			vm.animate(STEP, 3, false, i / 20.0 * 0.999)
			if states.is_empty() or states.back() != vm.get_shell_state():
				states.append(vm.get_shell_state())
		_check(absf(vm.rotation_degrees.z) > 20.0, "broń przechylona do ładowania (%.0f°)" % vm.rotation_degrees.z)
	_check(states == [&"hidden", &"hand", &"hidden", &"hand", &"hidden"],
			"dwa naboje po kolei w dłoni (%s)" % [states])
	_step_sg(vm, 40, 3)
	_check(vm.get_shell_state() == &"hidden" and absf(vm.rotation_degrees.z) < 1.0
			and vm.get_gate_open() < 0.01, "po ładowaniu broń wraca do pozycji")
	vm.queue_free()


func _test_player_shotgun() -> void:
	var player := PLAYER_SCENE.instantiate() as Player
	add_child(player)
	await _physics_frames(5)
	player.switch_weapon(2)
	var gun: HitscanWeapon = player.get_firearm()
	var vm: ShotgunViewmodel = gun.get_shotgun_viewmodel()
	_check(vm != null and gun.get_arms() != null, "strzelba gracza ma model i ręce")
	if vm == null:
		player.queue_free()
		return
	await _physics_frames(30)
	var arms: FppArms = gun.get_arms()
	var anchor: Transform3D = arms.get_parent_node_3d().global_transform.affine_inverse() \
			* vm.get_hand_anchor(&"pump_l").global_transform
	_check(arms.get_wrist(&"l").origin.distance_to(anchor.origin) < 0.002, "lewa dłoń na czółnie")
	gun.ammo_in_magazine = 3
	Input.action_press(&"fire")
	await _physics_frames(2)
	Input.action_release(&"fire")
	_check(gun.ammo_in_magazine == 2 and vm.is_cycling(), "strzał gracza uruchamia pompkę")
	var hull: bool = false
	for i: int in 50:
		await get_tree().physics_frame
		hull = hull or vm.get_casing_count() > 0
	_check(hull and not vm.is_cycling(), "pompka gracza wyrzuca łuskę i kończy się")
	Inventory.set_reserve(&"shells", 20)
	gun.start_reload()
	_check(gun.is_reloading, "strzelba ładuje po jednym naboju")
	while gun.is_reloading and gun.reload_progress < 0.5:
		await get_tree().physics_frame
	await get_tree().process_frame
	var dist: float = vm.get_hand_shell().global_position.distance_to(arms.get_wrist_global(&"l").origin)
	_check(vm.get_shell_state() == &"hand" and vm.get_hand_shell().visible and dist < 0.2,
			"nabój w lewej dłoni (%.3f m od nadgarstka)" % dist)
	while gun.is_reloading and gun.ammo_in_magazine < 3:
		await get_tree().physics_frame
	await _physics_frames(5)
	Input.action_press(&"fire")
	await _physics_frames(2)
	Input.action_release(&"fire")
	_check(not gun.is_reloading and vm.is_cycling(), "strzał przerywa ładowanie i pompuje")
	await _physics_frames(30)
	_check(vm.get_shell_state() == &"hidden" and not vm.get_hand_shell().visible, "po przerwaniu nie ma naboju w dłoni")
	player.queue_free()


func _step_sg(vm: ShotgunViewmodel, frames: int, rounds: int, reload: float = -1.0) -> void:
	for i: int in frames:
		vm.animate(STEP, rounds, false, reload)


func _step(vm: RifleViewmodel, frames: int, ammo_ratio: float, reload: float = -1.0,
		kind: RifleReload.Kind = RifleReload.Kind.TACTICAL) -> void:
	for i: int in frames:
		vm.animate(STEP, ammo_ratio, false, reload, kind)


func _physics_frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)
