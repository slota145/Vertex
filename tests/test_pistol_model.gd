extends Node
## Test modelu pistoletu P-4 (bez rozgrywki): model i znaczniki, cykl zamka, zaczep zamka po ostatnim
## naboju, zwolnienie zaczepu w przeładowaniu z pustego, magazynek w dłoni, ręce na chwytach.

const DT := 1.0 / 60.0

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	_test_model()
	_test_slide_cycle()
	_test_slide_lock_and_reload()
	await _test_preview_arms()
	if _failures == 0:
		print("TESTS PASSED")
		get_tree().quit(0)
	else:
		print("TESTS FAILED: %d" % _failures)
		get_tree().quit(1)


func _check(cond: bool, message: String) -> void:
	if cond:
		print("  ok: ", message)
	else:
		_failures += 1
		push_error("FAIL: " + message)
		print("  FAIL: ", message)


func _test_model() -> void:
	print("model")
	var vm := PistolViewmodel.new()
	add_child(vm)
	_check(vm.get_muzzle() != null and vm.get_muzzle().position.z < -0.1, "wylot lufy z przodu (-Z)")
	_check(vm.get_ejector() != null and vm.get_ejector().position.x > 0.0, "okno wyrzutowe po prawej")
	_check(vm.get_sight_offset().y > 0.01, "oko nad osią lufy")
	_check(vm.get_magazine() != null and vm.get_trigger() != null, "magazynek i spust")
	_check(vm.get_hand_anchor(&"grip_r") != null and vm.get_hand_anchor(&"support_l") != null, "punkty chwytu")
	_check(is_zero_approx(vm.get_slide_offset()), "zamek w spoczynku z przodu")
	vm.queue_free()


func _test_slide_cycle() -> void:
	print("cykl zamka")
	var vm := PistolViewmodel.new()
	add_child(vm)
	vm.on_fired(0.16, false)
	var peak: float = 0.0
	var peak_tilt: float = 0.0
	for i: int in 6:
		vm.animate(DT, 14, true, -1.0)
		peak = maxf(peak, vm.get_slide_offset())
		peak_tilt = maxf(peak_tilt, vm.get_barrel_tilt_deg())
	_check(peak > 0.5, "zamek cofa się po strzale (%.2f)" % peak)
	_check(peak_tilt > 1.0, "lufa opada przy odryglowaniu (%.1f°)" % peak_tilt)
	_check(vm.get_trigger().rotation.x < -0.05, "spust wciśnięty")
	for i: int in 30:
		vm.animate(DT, 14, false, -1.0)
	_check(vm.get_slide_offset() < 0.01, "zamek wraca na miejsce (%.3f)" % vm.get_slide_offset())
	_check(not vm.slide_locked, "bez zaczepu z nabojami")
	vm.queue_free()


func _test_slide_lock_and_reload() -> void:
	print("zaczep zamka i przeładowanie z pustego")
	var vm := PistolViewmodel.new()
	add_child(vm)
	vm.on_fired(0.16, true)
	for i: int in 40:
		vm.animate(DT, 0, false, -1.0)
	_check(vm.slide_locked, "zamek na zaczepie po ostatnim naboju")
	_check(vm.get_slide_offset() > 0.95, "zamek zostaje z tyłu (%.2f)" % vm.get_slide_offset())
	_check(vm.get_slide_stop_up() > 0.9, "zatrzask zamka uniesiony")
	var kind := PistolReload.Kind.EMPTY
	var states: Dictionary = {}
	var t: float = 0.0
	var release_t: float = PistolReload.event_time(kind, &"slide_release")
	_check(release_t > 0.0 and release_t < 1.0, "przeładowanie z pustego zwalnia zamek")
	var locked_before: bool = true
	while t < release_t - 0.02:
		vm.animate(DT, 0, false, t, kind)
		states[vm.get_magazine_state()] = true
		locked_before = locked_before and vm.slide_locked
		t += 0.01
	_check(locked_before, "zaczep trzyma do zwolnienia")
	_check(states.has(&"hand") and states.has(&"hidden"), "magazynek wypada i wraca w dłoni (%s)" % str(states.keys()))
	while t < 1.0:
		vm.animate(DT, 0, false, t, kind)
		t += 0.01
	for i: int in 20:
		vm.animate(DT, 15, false, -1.0)
	_check(not vm.slide_locked, "zamek zwolniony po przeładowaniu")
	_check(vm.get_slide_offset() < 0.01, "zamek z przodu (%.3f)" % vm.get_slide_offset())
	_check(vm.get_magazine_state() == &"gun", "magazynek w gnieździe")
	_check(get_tree().get_nodes_in_group(&"dropped_magazine").size() == 1, "pusty magazynek upuszczony")
	# Zaczep zwalniają też naboje dodane bez przeładowania.
	vm.on_fired(0.16, true)
	for i: int in 30:
		vm.animate(DT, 0, false, -1.0)
	vm.animate(DT, 5, false, -1.0)
	_check(not vm.slide_locked, "naboje zwalniają zaczep")
	vm.queue_free()
	for node: Node in get_tree().get_nodes_in_group(&"dropped_magazine"):
		node.queue_free()


func _test_preview_arms() -> void:
	print("podgląd z rękami")
	var cam := Camera3D.new()
	cam.fov = 80.0
	cam.near = 0.05
	add_child(cam)
	var preview := PistolPreview.new()
	cam.add_child(preview)
	await get_tree().process_frame
	await get_tree().process_frame
	var arms: FppArms = preview.get_arms()
	var vm: PistolViewmodel = preview.get_viewmodel()
	_check(arms != null and arms.is_inside_tree(), "ręce w drzewie")
	_check(arms.get_pose(&"r") == &"pistol_grip" and arms.get_pose(&"l") == &"pistol_support", "pozy chwytu")
	var grip: Vector3 = vm.get_hand_anchor(&"grip_r").global_position
	var support: Vector3 = vm.get_hand_anchor(&"support_l").global_position
	var err_r: float = arms.get_wrist_global(&"r").origin.distance_to(grip)
	var err_l: float = arms.get_wrist_global(&"l").origin.distance_to(support)
	_check(err_r < 0.01, "prawy nadgarstek na chwycie (%.4f m)" % err_r)
	_check(err_l < 0.01, "lewy nadgarstek pod chwytem (%.4f m)" % err_l)
	preview.set_rounds(1)
	_check(preview.fire(), "strzał")
	_check(not preview.fire(), "brak naboi")
	for i: int in 20:
		await get_tree().process_frame
	_check(vm.slide_locked, "zaczep w podglądzie")
	preview.start_reload()
	_check(preview.get_reload_kind() == PistolReload.Kind.EMPTY, "przeładowanie z pustego")
	preview.set_reload_progress(0.4)
	await get_tree().process_frame
	_check(arms.get_pose(&"l") != &"pistol_support", "lewa dłoń w przeładowaniu (%s)" % arms.get_pose(&"l"))
	preview.set_reload_progress(1.0)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(preview.rounds == preview.magazine_size and not vm.slide_locked, "pełny magazynek, zamek zwolniony")
	vm.clear_casings()
	cam.queue_free()
	for node: Node in get_tree().get_nodes_in_group(&"dropped_magazine"):
		node.queue_free()
