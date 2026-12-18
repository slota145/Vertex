extends Node
## Test modelu katany w dłoniach (`KatanaViewmodel` + `FppArms`): model z Blendera wczytany (budżet
## trójkątów, znaczniki), ręce trzymają rękojeść, poza zmienia się w trakcie cięcia, smuga za ostrzem,
## blok (lewa dłoń na grzbiecie), rzut (puste dłonie, ten sam model w locie) i złapanie.
## Uruchamianie: tools/run_tests.sh

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const MAX_TRIANGLES: int = 4000

var _failures: int = 0
var _player: Player
var _katana: MeleeWeapon
var _vm: KatanaViewmodel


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
	_player.switch_weapon(1)
	_player.set_view_angles(0.0, 0.0)
	await _physics_frames(40)

	_test_model()
	_test_arms()
	await _test_slash()
	await _test_block()
	await _test_throw()

	if _failures == 0:
		print("TESTS PASSED")
		get_tree().quit(0)
	else:
		print("TESTS FAILED: %d" % _failures)
		get_tree().quit(1)


func _test_model() -> void:
	_vm = _katana.get_viewmodel()
	_check(_vm != null and _vm.is_blade_visible(), "model katany wczytany i widoczny")
	if _vm == null:
		return
	_check(_vm.get_blade_tip() != null and _vm.get_blade_base() != null, "znaczniki sztychu i nasady")
	var length: float = _vm.get_blade_tip().global_position.distance_to(_vm.get_blade_base().global_position)
	_check(length > 0.6 and length < 0.75, "głownia w prawdziwej skali (%.2f m)" % length)
	var model: Node3D = KatanaViewmodel.instantiate_model()
	var tris: int = 0
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (node as MeshInstance3D).mesh
		for i: int in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(i)
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			tris += indices.size() / 3 if indices.size() > 0 else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	model.free()
	_check(tris > 500 and tris < MAX_TRIANGLES, "budżet trójkątów (%d)" % tris)


func _test_arms() -> void:
	var arms: FppArms = _katana.get_arms()
	_check(arms != null and arms.is_inside_tree(), "ręce FPP przy katanie")
	if arms == null:
		return
	_check(arms.get_pose(&"r") == &"katana_r" and arms.get_pose(&"l") == &"katana_l", "chwyt oburącz (pozy palców)")
	var wrist_r: Vector3 = arms.get_wrist_global(&"r").origin
	var wrist_l: Vector3 = arms.get_wrist_global(&"l").origin
	var tip: Vector3 = _vm.get_blade_tip().global_position
	var base: Vector3 = _vm.get_blade_base().global_position
	_check(wrist_r.distance_to(base) < 0.2, "prawa dłoń przy tsubie (%.2f m)" % wrist_r.distance_to(base))
	_check(wrist_l.distance_to(base) > wrist_r.distance_to(base) and wrist_l.distance_to(tip) > wrist_r.distance_to(tip),
			"lewa dłoń dalej na rękojeści, przy kashirze")


func _test_slash() -> void:
	var idle: Transform3D = _vm.get_sword_transform()
	var tip_idle: Vector3 = _vm.get_blade_tip().global_position
	await _press(&"fire")
	var max_angle: float = 0.0
	var trail_seen: bool = false
	var modes: Array[KatanaViewmodel.Mode] = []
	while _katana.is_swinging():
		await _physics_frames(1)
		await get_tree().process_frame
		var now: Transform3D = _vm.get_sword_transform()
		max_angle = maxf(max_angle, rad_to_deg(idle.basis.get_rotation_quaternion().angle_to(now.basis.get_rotation_quaternion())))
		modes.append(_vm.mode)
		trail_seen = trail_seen or _katana._trail.visible
	_check(modes.has(KatanaViewmodel.Mode.SLASH), "tryb cięcia w modelu")
	_check(max_angle > 60.0, "ostrze obraca się w cięciu (%.0f°)" % max_angle)
	_check(trail_seen, "smuga za ostrzem przy trafieniu")
	await _physics_frames(60)
	var back: float = _vm.get_blade_tip().global_position.distance_to(tip_idle)
	_check(back < 0.05, "po cięciu powrót do gotowości (%.3f m)" % back)


func _test_block() -> void:
	Input.action_press(&"aim")
	await _physics_frames(30)
	_check(_vm.mode == KatanaViewmodel.Mode.BLOCK, "blok w modelu")
	_check(_katana.get_arms().get_pose(&"l") == &"katana_palm", "blok: lewa otwarta dłoń na grzbiecie")
	Input.action_release(&"aim")
	await _physics_frames(30)


func _test_throw() -> void:
	Inventory.skills["melee_throw"] = 1
	Inventory.skills_changed.emit()
	await _press(&"reload")
	await _physics_frames(2)
	_check(_katana.is_thrown(), "rzut kataną")
	_check(not _vm.is_blade_visible(), "po rzucie ostrza nie ma w dłoni")
	_check(_katana.get_arms().get_pose(&"r") != &"katana_r", "po rzucie prawa dłoń pusta")
	var blade: KatanaThrow = _katana.get_thrown_blade()
	_check(blade != null and blade.find_child("blade", true, false) != null, "w locie ten sam model katany")
	var frames: int = 0
	while _katana.is_thrown() and frames < 240:
		await _physics_frames(1)
		frames += 1
	_check(not _katana.is_thrown(), "ostrze wróciło")
	await _physics_frames(2)
	_check(_vm.is_blade_visible(), "po złapaniu katana w dłoni")
	await _physics_frames(30)
	_check(_katana.get_arms().get_pose(&"r") == &"katana_r", "po złapaniu prawa dłoń na rękojeści")


func _press(action: StringName) -> void:
	Input.action_press(action)
	await _physics_frames(2)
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
