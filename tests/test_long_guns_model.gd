extends Node
## Test modeli broni długich w dłoni (bez rozgrywki): DM-5 (`DmrViewmodel`), SR-9 (`SniperViewmodel`) i BR-4
## (`BattleViewmodel`: kolimator z czerwoną kropką, cykl zamka, zaczep zamka, przeładowania, celowanie bez maski).
## Modele: węzły, znaczniki i budżet trójkątów. DM-5: cykl zamka z wyrzutem łuski, zaczep zamka po ostatnim
## naboju i jego zwolnienie przeładowaniem z pustego (rączka napinająca). SR-9: 4 kroki zamka po strzale
## (w górę, w tył z wyrzutem łuski, w przód, w dół), dłoń na kulce, blokada strzału, łuska w komorze po
## ostatnim naboju i przeładowanie zamka w przeładowaniu z pustego, klapki lunety. `ViewmodelPreview`:
## ręce na chwytach, przeładowanie (magazynek w dłoni, zrzucony magazynek, pełny magazynek), widok przez lunetę.
## Uruchamianie: tools/run_tests.sh

const STEP: float = 1.0 / 60.0
const MAX_TRIANGLES: int = 8000
## BR-4: łoże z gniazdami M-LOK i szyną boczną, kolimator z pokrętłami.
const MAX_TRIANGLES_BR4: int = 10000

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	_test_models()
	_test_dmr_cycle()
	_test_dmr_lock()
	_test_dmr_reload()
	_test_sniper_cycle()
	_test_sniper_empty()
	_test_sniper_caps()
	_test_battle_model()
	_test_battle_cycle()
	_test_battle_reload()
	await _test_preview(ViewmodelPreview.Gun.DM5)
	await _test_preview(ViewmodelPreview.Gun.SR9)
	await _test_preview(ViewmodelPreview.Gun.BR4)

	if _failures == 0:
		print("TESTS PASSED")
		get_tree().quit(0)
	else:
		print("TESTS FAILED: %d" % _failures)
		get_tree().quit(1)


func _test_models() -> void:
	for entry: Array in [["res://assets/models/weapons/dmr_dm5.glb",
				["bolt", "charging_handle", "dust_cover", "magazine", "mag_round", "trigger", "core"]],
			["res://assets/models/weapons/sniper_sr9.glb",
				["bolt", "bolt_handle", "bolt_knob", "magazine", "mag_round", "bipod_l", "bipod_r",
				"scope_cap_front", "scope_cap_rear", "trigger", "chamber_round", "core"]],
			["res://assets/models/weapons/battle_br4.glb",
				["bolt", "charging_handle", "dust_cover", "magazine", "mag_round", "trigger", "selector", "core",
				"optic_lens", "red_dot"]]]:
		var path: String = entry[0]
		var scoped_model: bool = not path.ends_with("battle_br4.glb")
		var scene := load(path) as PackedScene
		_check(scene != null, "model się ładuje: " + path)
		if scene == null:
			continue
		var root := scene.instantiate() as Node3D
		for part: String in entry[1] as Array:
			_check(root.find_child(part, true, false) != null, "%s ma węzeł %s" % [path.get_file(), part])
		var markers: Array[String] = ["muzzle", "ejector", "sight_eye"]
		if scoped_model:
			markers.append("scope_eyepiece")
		for marker: String in markers:
			_check(root.find_child(marker, true, false) != null, "%s ma znacznik %s" % [path.get_file(), marker])
		var tris: int = _count_triangles(root)
		var limit: int = MAX_TRIANGLES if scoped_model else MAX_TRIANGLES_BR4
		_check(tris > 1000 and tris < limit, "%s ma %d trójkątów (< %d)" % [path.get_file(), tris, limit])
		root.free()
	var dmr := DmrViewmodel.new()
	add_child(dmr)
	_check(dmr.get_muzzle().position.z < -0.6, "DM-5: wylot lufy z przodu (z = %.3f)" % dmr.get_muzzle().position.z)
	_check(dmr.get_ejector().position.x > 0.0, "DM-5: okno wyrzutowe po prawej")
	_check(dmr.get_sight_offset().y > 0.05, "DM-5: oko lunety nad osią lufy (%.3f)" % dmr.get_sight_offset().y)
	_check(is_zero_approx(dmr.get_bolt_offset()) and not dmr.bolt_locked, "DM-5: zamek na starcie z przodu")
	dmr.queue_free()
	var sniper := SniperViewmodel.new()
	add_child(sniper)
	_check(sniper.get_muzzle().position.z < -0.7, "SR-9: wylot lufy z przodu (z = %.3f)" % sniper.get_muzzle().position.z)
	_check(sniper.get_ejector().position.x > 0.0, "SR-9: okno wyrzutowe po prawej")
	_check(sniper.get_bolt_step() == SniperViewmodel.Step.CLOSED, "SR-9: zamek na starcie zamknięty")
	_check(sniper.get_caps_open() == 0.0, "SR-9: klapki lunety na starcie zamknięte")
	sniper.queue_free()


func _test_battle_model() -> void:
	var vm := BattleViewmodel.new()
	add_child(vm)
	var dmr := DmrViewmodel.new()
	add_child(dmr)
	var rifle := RifleViewmodel.new()
	add_child(rifle)
	var length: float = vm.get_muzzle().position.z
	_check(length > dmr.get_muzzle().position.z and length < rifle.get_muzzle().position.z,
			"BR-4: lufa między AR-7 a DM-5 (wylot z = %.3f, AR-7 %.3f, DM-5 %.3f)" % [length,
			rifle.get_muzzle().position.z, dmr.get_muzzle().position.z])
	_check(vm.get_ejector().position.x > 0.0, "BR-4: okno wyrzutowe po prawej")
	var sight: Vector3 = vm.get_sight_offset()
	var dot: Vector3 = vm.get_red_dot().position
	_check(absf(sight.y - dot.y) < 0.0005 and absf(sight.x - dot.x) < 0.0005 and absf(dot.x) < 0.0005,
			"BR-4: oko na osi kropki kolimatora (oko %.4f, kropka %.4f)" % [sight.y, dot.y])
	_check(dot.z < sight.z - 0.15 and dot.y > 0.05, "BR-4: kropka przed okiem i nad osią lufy (%.3f m)" % (sight.z - dot.z))
	_check(vm.get_lens().position.z < dot.z, "BR-4: kropka za szybką od strony oka")
	_check(vm.get_scope_mask() == null and not vm.is_scoped(), "BR-4: bez maski lunety")
	_check(vm.get_ads_fov_mult() > 0.7 and vm.get_ads_fov_mult() < 0.9, "BR-4: lekkie powiększenie (%.2f)" % vm.get_ads_fov_mult())
	vm.ads_amount = 1.0
	_step(vm, 2, 1.0)
	_check(not vm.is_scoped(), "BR-4: przy pełnym celowaniu model zostaje")
	_check(is_zero_approx(vm.get_bolt_offset()) and not vm.bolt_locked, "BR-4: zamek na starcie z przodu")
	var dot_mat := (vm.get_red_dot() as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
	_check(dot_mat != null and dot_mat.emission_enabled and dot_mat.emission.r > dot_mat.emission.g * 4.0,
			"BR-4: kropka świeci na czerwono")
	vm.queue_free()
	dmr.queue_free()
	rifle.queue_free()


func _test_battle_cycle() -> void:
	var vm := BattleViewmodel.new()
	add_child(vm)
	vm.on_fired(60.0 / 360.0, false)
	var peak: float = 0.0
	for i: int in 6:
		_step(vm, 1, 0.9)
		peak = maxf(peak, vm.get_bolt_offset())
	_check(peak > 0.9, "BR-4: zamek cofa się po strzale (%.2f)" % peak)
	_check(vm.get_casing_count() == 1, "BR-4: strzał wyrzuca łuskę")
	_step(vm, 20, 0.9)
	_check(vm.get_bolt_offset() < 0.01 and not vm.is_busy(), "BR-4: zamek wraca do przodu")
	_check(vm.get_dust_cover_open() > 0.99, "BR-4: pokrywa okna otwarta po strzale")
	vm.on_fired(60.0 / 360.0, true)
	_step(vm, 30, 0.0)
	_check(vm.bolt_locked and vm.is_busy() and vm.get_bolt_offset() > 0.99, "BR-4: po ostatnim naboju zamek na zaczepie")
	_check(vm.wants_empty_reload(0), "BR-4: przeładowanie z pustego")
	vm.queue_free()


func _test_battle_reload() -> void:
	var vm := BattleViewmodel.new()
	add_child(vm)
	var dropped: int = get_tree().get_nodes_in_group(&"dropped_magazine").size()
	var states: Array[StringName] = []
	var t: float = 0.0
	while t <= 1.0:
		_step(vm, 1, 0.3, t, false)
		if states.is_empty() or states[-1] != vm.get_magazine_state():
			states.append(vm.get_magazine_state())
		t += 0.02
	var expected: Array[StringName] = [&"gun", &"hand", &"hidden", &"hand", &"gun"]
	_check(states == expected, "BR-4: magazynek w przeładowaniu taktycznym %s" % [states])
	_check(get_tree().get_nodes_in_group(&"dropped_magazine").size() == dropped + 1, "BR-4: stary magazynek spada")
	_check(vm.get_reload_track(false).event_time(&"bolt_pull") < 0.0, "BR-4: taktyczne bez rączki napinającej")
	# Z pustego: zaczep, rączka napinająca po wsunięciu magazynka, zamek zwolniony.
	vm.on_fired(0.17, true)
	_step(vm, 30, 0.0)
	var track: ReloadTrack = vm.get_reload_track(true)
	var pull: float = track.event_time(&"bolt_pull")
	var release: float = track.event_time(&"bolt_release")
	_check(pull > track.event_time(&"mag_in") and release > pull, "BR-4: rączka napinająca po wsunięciu magazynka")
	var charging: float = 0.0
	t = 0.0
	while t < release:
		_step(vm, 1, 0.0 if t < 0.5 else 1.0, t, true)
		charging = maxf(charging, vm.get_charging_offset())
		t += 0.01
	_check(charging > 0.9, "BR-4: rączka napinająca jedzie do tyłu (%.2f)" % charging)
	_step(vm, 1, 1.0, release + 0.02, true)
	_step(vm, 20, 1.0)
	_check(not vm.bolt_locked and vm.get_bolt_offset() < 0.01 and vm.get_charging_offset() < 0.01,
			"BR-4: po przeładowaniu zamek i rączka z przodu")
	_check(vm.position.length() < 0.005, "BR-4: po przeładowaniu broń wraca do chwytu")
	vm.queue_free()


func _test_dmr_cycle() -> void:
	var vm := DmrViewmodel.new()
	add_child(vm)
	vm.on_fired(0.3, false)
	var peak: float = 0.0
	for i: int in 6:
		_step(vm, 1, 0.9)
		peak = maxf(peak, vm.get_bolt_offset())
	_check(peak > 0.9, "DM-5: zamek cofa się po strzale (%.2f)" % peak)
	_check(vm.get_casing_count() == 1, "DM-5: strzał wyrzuca łuskę")
	_step(vm, 20, 0.9)
	_check(vm.get_bolt_offset() < 0.01, "DM-5: zamek wraca do przodu (%.3f)" % vm.get_bolt_offset())
	_check(vm.get_dust_cover_open() > 0.99, "DM-5: pokrywa okna otwarta po strzale")
	vm.queue_free()


func _test_dmr_lock() -> void:
	var vm := DmrViewmodel.new()
	add_child(vm)
	vm.on_fired(0.3, true)
	_step(vm, 30, 0.0)
	_check(vm.bolt_locked and vm.get_bolt_offset() > 0.99, "DM-5: po ostatnim naboju zamek na zaczepie (%.2f)" % vm.get_bolt_offset())
	_check(vm.wants_empty_reload(0), "DM-5: pusty magazynek = przeładowanie z pustego")
	var track: ReloadTrack = vm.get_reload_track(true)
	var pull: float = track.event_time(&"bolt_pull")
	var release: float = track.event_time(&"bolt_release")
	_check(pull > track.event_time(&"mag_in") and release > pull, "DM-5: rączka napinająca po wsunięciu magazynka")
	_step(vm, 1, 0.0, 0.5, true)
	_check(vm.bolt_locked, "DM-5: w połowie przeładowania zamek dalej na zaczepie")
	var charging: float = 0.0
	var t: float = pull
	while t < release:
		_step(vm, 1, 0.0, t, true)
		charging = maxf(charging, vm.get_charging_offset())
		t += 0.01
	_check(charging > 0.9, "DM-5: rączka napinająca jedzie do tyłu (%.2f)" % charging)
	_step(vm, 1, 1.0, release + 0.02, true)
	_check(not vm.bolt_locked, "DM-5: puszczona rączka zwalnia zamek")
	_step(vm, 20, 1.0)
	_check(vm.get_bolt_offset() < 0.01 and vm.get_charging_offset() < 0.01, "DM-5: zamek i rączka wracają do przodu")
	vm.queue_free()


func _test_dmr_reload() -> void:
	var vm := DmrViewmodel.new()
	add_child(vm)
	var dropped: int = get_tree().get_nodes_in_group(&"dropped_magazine").size()
	var states: Array[StringName] = []
	var t: float = 0.0
	while t <= 1.0:
		_step(vm, 1, 0.3, t, false)
		if states.is_empty() or states[-1] != vm.get_magazine_state():
			states.append(vm.get_magazine_state())
		t += 0.02
	var expected: Array[StringName] = [&"gun", &"hand", &"hidden", &"hand", &"gun"]
	_check(states == expected, "DM-5: magazynek w przeładowaniu taktycznym %s" % [states])
	_check(get_tree().get_nodes_in_group(&"dropped_magazine").size() == dropped + 1, "DM-5: stary magazynek spada")
	_step(vm, 30, 1.0)
	_check(vm.position.length() < 0.005, "DM-5: po przeładowaniu broń wraca do chwytu")
	vm.queue_free()


func _test_sniper_cycle() -> void:
	var vm := SniperViewmodel.new()
	add_child(vm)
	vm.on_fired(1.2, false)
	_check(vm.is_busy(), "SR-9: zamek po strzale zajęty (nie da się strzelić)")
	var steps: Array[SniperViewmodel.Step] = []
	var eject_step: int = -1
	var hand: float = 0.0
	var lift: float = 0.0
	var back: float = 0.0
	var frames: int = 0
	while vm.is_busy() and frames < 300:
		_step(vm, 1, 0.8)
		frames += 1
		var step: SniperViewmodel.Step = vm.get_bolt_step()
		if step != SniperViewmodel.Step.CLOSED and (steps.is_empty() or steps[-1] != step):
			steps.append(step)
		if eject_step < 0 and vm.get_casing_count() > 0:
			eject_step = step
		if step == SniperViewmodel.Step.BACK:
			hand = maxf(hand, vm.get_right_hand_on_bolt())
		lift = maxf(lift, vm.get_bolt_lift())
		back = maxf(back, vm.get_bolt_offset())
	var expected: Array[SniperViewmodel.Step] = [SniperViewmodel.Step.UP, SniperViewmodel.Step.BACK,
			SniperViewmodel.Step.FORWARD, SniperViewmodel.Step.DOWN]
	_check(steps == expected, "SR-9: zamek w 4 krokach (w górę, w tył, w przód, w dół) %s" % [steps])
	_check(eject_step == SniperViewmodel.Step.BACK, "SR-9: łuska wylatuje przy cofaniu zamka (krok %d)" % eject_step)
	_check(hand > 0.99, "SR-9: prawa dłoń na kulce rączki przy cofaniu (%.2f)" % hand)
	_check(lift > 0.99 and back > 0.99, "SR-9: rączka w pełni w górze (%.2f) i zamek w pełni z tyłu (%.2f)" % [lift, back])
	_check(frames < 120, "SR-9: cykl zamka kończy się (%d klatek)" % frames)
	_check(vm.get_right_hand_on_bolt() == 0.0 and vm.get_bolt_offset() < 0.001 and vm.get_bolt_lift() < 0.001,
			"SR-9: po cyklu zamek zamknięty, dłoń na chwycie")
	_check(vm.get_casing_count() == 1, "SR-9: jedna łuska na strzał")
	vm.queue_free()


func _test_sniper_empty() -> void:
	var vm := SniperViewmodel.new()
	add_child(vm)
	vm.on_fired(1.2, true)
	_step(vm, 60, 0.0)
	_check(vm.needs_cycle and not vm.is_busy() and vm.get_casing_count() == 0,
			"SR-9: po ostatnim naboju zamek zostaje zamknięty z łuską w komorze")
	_check(vm.wants_empty_reload(0), "SR-9: przeładowanie z pustego")
	var steps: Array[SniperViewmodel.Step] = []
	var ejected_on: int = -1
	var chambered: bool = false
	var t: float = 0.0
	while t <= 1.0:
		_step(vm, 1, 0.0 if t < 0.5 else 1.0, t, true)
		var step: SniperViewmodel.Step = vm.get_bolt_step()
		if step != SniperViewmodel.Step.CLOSED and (steps.is_empty() or steps[-1] != step):
			steps.append(step)
		if ejected_on < 0 and vm.get_casing_count() > 0:
			ejected_on = step
		chambered = chambered or vm.is_chambering()
		t += 0.01
	_check(steps.size() == 4, "SR-9: przeładowanie z pustego przeładowuje zamek (%s)" % [steps])
	_check(ejected_on == SniperViewmodel.Step.BACK, "SR-9: łuska z komory wylatuje przy cofaniu zamka")
	_check(chambered, "SR-9: nowy nabój jedzie do komory")
	_step(vm, 5, 1.0)
	_check(not vm.needs_cycle and vm.get_bolt_step() == SniperViewmodel.Step.CLOSED, "SR-9: po przeładowaniu zamek zamknięty")
	var tactical := vm.get_reload_track(false)
	_check(tactical.event_time(&"bolt_pull") < 0.0, "SR-9: przeładowanie taktyczne bez zamka")
	vm.queue_free()


func _test_sniper_caps() -> void:
	var vm := SniperViewmodel.new()
	add_child(vm)
	vm.aiming = true
	_step(vm, 20, 1.0)
	_check(vm.get_caps_open() > 0.99, "SR-9: klapki lunety otwarte przy celowaniu")
	_check(vm.get_scope_cap(true).rotation.x > 1.5 and vm.get_scope_cap(false).rotation.x < -1.5,
			"SR-9: klapki odchylone na zawiasach (%.2f / %.2f)" % [vm.get_scope_cap(true).rotation.x, vm.get_scope_cap(false).rotation.x])
	vm.aiming = false
	_step(vm, 20, 1.0)
	_check(vm.get_caps_open() < 0.01, "SR-9: klapki zamykają się po celowaniu")
	vm.queue_free()


func _test_preview(gun: ViewmodelPreview.Gun) -> void:
	var label: String = ["DM-5", "SR-9", "BR-4"][gun]
	var scoped_gun: bool = gun != ViewmodelPreview.Gun.BR4
	var cam := Camera3D.new()
	cam.fov = 75.0
	cam.near = 0.05
	add_child(cam)
	var preview := ViewmodelPreview.new()
	preview.gun = gun
	cam.add_child(preview)
	await _frames(20)
	var vm: LongGunViewmodel = preview.get_viewmodel()
	var arms: FppArms = preview.get_arms()
	_check(arms != null and arms.get_parent() == preview.get_view_space(), "%s: ręce w przestrzeni widoku" % label)
	_check(vm.get_parent().get_parent() == preview.get_view_space(), "%s: model w przestrzeni widoku" % label)
	_check(preview.rounds == [10, 5, 20][gun], "%s: pełny magazynek (%d)" % [label, preview.rounds])
	for pair: Array in [[&"r", &"grip_r"], [&"l", &"handguard_l"]]:
		var side: StringName = pair[0]
		var anchor: Transform3D = preview.get_view_space().global_transform.affine_inverse() \
				* vm.get_hand_anchor(pair[1] as StringName).global_transform
		var wrist: Transform3D = arms.get_wrist(side)
		_check(wrist.origin.distance_to(anchor.origin) < 0.003,
				"%s: nadgarstek %s na chwycie (%.4f m)" % [label, side, wrist.origin.distance_to(anchor.origin)])
		var fore: float = arms.get_elbow(side).distance_to(wrist.origin)
		_check(is_equal_approx(snappedf(fore, 0.001), FppArms.FORE_LEN), "%s: przedramię %s ma stałą długość" % [label, side])
	preview.set_aiming(true)
	await _seconds(0.8)
	if scoped_gun:
		# Celowanie przez lunetę: model i ręce chowają się, zostaje maska z krzyżem.
		_check(vm.is_scoped() and vm.get_scope_mask().is_visible_in_tree(), "%s: przy celowaniu widok przez lunetę" % label)
		_check(not arms.visible, "%s: ręce ukryte w widoku przez lunetę" % label)
		_check(cam.fov < 75.0 * 0.5, "%s: luneta powiększa (FOV %.1f)" % [label, cam.fov])
	else:
		# Kolimator: model i ręce zostają, czerwona kropka na środku ekranu, lekkie powiększenie.
		var battle := vm as BattleViewmodel
		_check(not vm.is_scoped() and vm.is_visible_in_tree() and arms.visible, "%s: przy celowaniu model i ręce widoczne" % label)
		_check(battle.get_red_dot().is_visible_in_tree() and battle.get_lens().is_visible_in_tree(),
				"%s: szybka i kropka kolimatora widoczne" % label)
		var dot: Vector2 = cam.unproject_position(battle.get_red_dot().global_position)
		var center: Vector2 = get_viewport().get_visible_rect().size * 0.5
		var off: float = dot.distance_to(center) / get_viewport().get_visible_rect().size.y
		_check(off < 0.01, "%s: kropka na środku ekranu (odchylenie %.4f wysokości)" % [label, off])
		_check(not cam.is_position_behind(battle.get_red_dot().global_position), "%s: kropka przed okiem" % label)
		_check(cam.fov < 75.0 * 0.9 and cam.fov > 75.0 * 0.7, "%s: kolimator lekko powiększa (FOV %.1f)" % [label, cam.fov])
	preview.set_aiming(false)
	await _seconds(0.8)
	_check(not vm.is_scoped() and arms.visible and is_equal_approx(cam.fov, 75.0), "%s: po celowaniu zwykły widok" % label)
	# Strzał i przeładowanie z pustego krok po kroku (postęp ręcznie).
	_check(preview.fire(), "%s: strzał" % label)
	await _seconds(1.5)
	preview.set_rounds(0)
	var dropped: int = get_tree().get_nodes_in_group(&"dropped_magazine").size()
	var in_hand: bool = false
	var t: float = 0.0
	while t < 1.0:
		preview.set_reload_progress(t, true)
		await _frames(1)
		if vm.get_magazine_state() == &"hand":
			var mag_dist: float = vm.get_magazine().global_position.distance_to(arms.get_wrist_global(&"l").origin)
			in_hand = in_hand or mag_dist < 0.2
		t += 0.02
	preview.set_reload_progress(1.0, true)
	await _frames(30)
	_check(in_hand, "%s: nowy magazynek jedzie w lewej dłoni" % label)
	_check(get_tree().get_nodes_in_group(&"dropped_magazine").size() > dropped, "%s: pusty magazynek spada" % label)
	_check(not preview.is_reloading and preview.rounds == preview.magazine_size, "%s: po przeładowaniu pełny magazynek" % label)
	_check(vm.get_magazine_state() == &"gun" and vm.get_magazine().visible, "%s: magazynek w broni" % label)
	# Przeładowanie w czasie (start_reload) też się kończy.
	preview.set_rounds(2)
	_check(preview.start_reload(), "%s: przeładowanie taktyczne startuje" % label)
	await _seconds(preview.reload_time + 0.3)
	_check(not preview.is_reloading and preview.rounds == preview.magazine_size, "%s: przeładowanie w czasie kończy się" % label)
	cam.queue_free()
	await _frames(2)


func _step(vm: LongGunViewmodel, frames: int, ratio: float, reload: float = -1.0, empty: bool = false) -> void:
	for i: int in frames:
		vm.animate(STEP, ratio, false, reload, empty)


func _count_triangles(node: Node) -> int:
	var total: int = 0
	var mesh_node := node as MeshInstance3D
	if mesh_node != null and mesh_node.mesh != null:
		for s: int in mesh_node.mesh.get_surface_count():
			var arrays: Array = mesh_node.mesh.surface_get_arrays(s)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			if indices.is_empty():
				total += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
			else:
				total += indices.size() / 3
	for child: Node in node.get_children():
		total += _count_triangles(child)
	return total


## Czas gry (w trybie headless klatki są dowolnie krótkie).
func _seconds(time: float) -> void:
	await get_tree().create_timer(time).timeout


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		print("  FAIL ", label)
		_failures += 1
