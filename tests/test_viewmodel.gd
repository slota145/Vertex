extends Node
## Test modelu karabinu w dłoni (`RifleViewmodel`): znaczniki z modelu, cykl zamka przy strzale,
## zaczep zamka po ostatnim naboju i jego zwolnienie, pokrywa okna wyrzutowego, pasek amunicji,
## połączenie z `HitscanWeapon` gracza, ręce (IK) na chwytach.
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
	await _test_player_rifle()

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
	_step(vm, 5, 0.0, 0.5)
	_check(vm.bolt_locked, "w połowie przeładowania zamek dalej na zaczepie")
	_step(vm, 1, 0.0, 0.9)
	_check(not vm.bolt_locked, "koniec przeładowania zwalnia zamek")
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
	await _physics_frames(30)
	_check(rifle.ammo_in_magazine == 0 and vm.bolt_locked, "ostatni nabój gracza blokuje zamek z tyłu")
	rifle.start_reload()
	await get_tree().create_timer(rifle.data.reload_time + 0.3).timeout
	_check(rifle.ammo_in_magazine == rifle.data.magazine_size and not vm.bolt_locked,
			"przeładowanie gracza zwalnia zamek (%d naboi)" % rifle.ammo_in_magazine)


func _step(vm: RifleViewmodel, frames: int, ammo_ratio: float, reload: float = -1.0) -> void:
	for i: int in frames:
		vm.animate(STEP, ammo_ratio, false, reload)


func _physics_frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)
