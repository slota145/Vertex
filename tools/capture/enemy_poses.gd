extends "res://tools/capture/enemy.gd"
## Zrzuty póz strażnika i psa (animacja proceduralna bez gracza: stan i prędkość ustawiane wprost,
## `_animate` wołane ręcznie). Każda poza z boku i z 3/4.
## Użycie:
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --resolution 1280x720 \
##     --fixed-fps 60 res://tools/capture/enemy_poses.tscn -- --enemy=guard|hound --out=/katalog [--frames]
## `--frames` = dodatkowo 6 klatek cyklu chodu/biegu z boku.

const STEP: float = 1.0 / 60.0

var _frames_mode: bool = false


func _run() -> void:
	var kind: String = "guard"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
		elif arg.begins_with("--enemy="):
			kind = arg.substr(8)
		elif arg == "--frames":
			_frames_mode = true
	Inventory.autosave = false
	Inventory.reset()
	_build_stage()
	var cover := CSGBox3D.new()
	cover.size = Vector3(1.6, 0.9, 0.3)
	cover.position = Vector3(0, 0.45, -0.75)
	cover.visible = false
	add_child(cover)
	var enemy: Enemy = _spawn(kind)
	await _frames(10)
	var bounds := AABB(Vector3(-0.6, 0.0, -0.8), Vector3(1.2, 1.9, 1.6)) if kind == "guard" \
			else AABB(Vector3(-0.5, 0.0, -1.0), Vector3(1.0, 1.2, 1.9))
	var poses: Array = _guard_poses() if kind == "guard" else _hound_poses()
	for pose: Array in poses:
		var pose_name: String = pose[0]
		var setup: Callable = pose[1]
		var steps: int = pose[2]
		cover.visible = pose_name == "crouch" or pose_name == "peek"
		enemy.free()
		enemy = _spawn(kind)
		await _frames(2)
		for i: int in steps:
			setup.call(enemy, i)
			_step(enemy)
		if pose_name in ["disarmed", "one_arm", "weak_point", "limp", "elite"]:
			# złom po odstrzeleniu musi odlecieć (fizyka), a poza trwa dalej
			for i: int in 50:
				await get_tree().physics_frame
				setup.call(enemy, steps + i)
				_step(enemy)
		var views: Array = [["side", [90.0, 0.5, 1.0]], ["three_quarter", [35.0, 0.6, 1.0]]]
		if _frames_mode and (pose_name == "walk" or pose_name == "run" or pose_name == "trot" or pose_name == "gallop"):
			var every: int = 3 if pose_name == "gallop" or pose_name == "run" else 6
			for f: int in 6:
				for i: int in every:
					setup.call(enemy, steps + f * every + i)
					_step(enemy)
				_aim(bounds, [90.0, 0.5, 1.0])
				await _frames(2)
				await _shot("%s_%s_frame%d" % [kind, pose_name, f])
		for view: Array in views:
			_aim(bounds, view[1] as Array)
			await _frames(2)
			await _shot("%s_%s_%s" % [kind, pose_name, view[0]])
	get_tree().quit()


## Klatka animacji; wróg stoi na podłodze (`is_on_floor`), chyba że ma lecieć (prędkość w górę).
func _step(enemy: Enemy) -> void:
	var v: Vector3 = enemy.velocity
	if v.y <= 0.0:
		enemy.velocity = Vector3.DOWN
		enemy.move_and_slide()
		enemy.global_position = Vector3.ZERO
		enemy.velocity = v
	enemy.call(&"_animate", STEP)


func _guard_poses() -> Array:
	return [["idle", _g_idle, 30], ["walk", _g_walk, 40], ["run", _g_run, 30], ["crouch", _g_crouch, 60],
		["peek", _g_peek, 40], ["fire", _g_fire, 40], ["stagger", _g_stagger, 8], ["disarmed", _g_disarmed, 40],
		["one_arm", _g_one_arm, 40], ["weak_point", _g_weak_point, 30], ["elite", _g_elite, 30]]


## Odstrzelenie części tak jak w grze (`_break_part`: złom, haczyki, odsłonięte wnętrze z perkiem).
func _break(enemy: Enemy, part_name: StringName) -> void:
	var part: EnemyPart = enemy.get_part(part_name)
	if part != null and not part.destroyed:
		enemy.call(&"_break_part", part, Vector3.UP, Vector3.ZERO)


func _g_disarmed(g: GuardEnemy, i: int) -> void:
	if i == 0:
		_break(g, &"arm_r")
	g.velocity = Vector3(0, 0, -g.walk_speed)


func _g_one_arm(g: GuardEnemy, i: int) -> void:
	if i == 0:
		_break(g, &"arm_l")
	_g_peek(g, i)


func _g_weak_point(g: GuardEnemy, i: int) -> void:
	if i == 0:
		Inventory.skills["gun_weak_points"] = 1
		_break(g, &"arm_l")
	g.velocity = Vector3.ZERO
	if i == 79:
		Inventory.skills.erase("gun_weak_points")


func _g_elite(g: GuardEnemy, i: int) -> void:
	if i == 0 and not g.is_elite:
		g.make_elite(2.0, 1.5)
		g.call(&"_rebuild")
	g.velocity = Vector3.ZERO


func _g_idle(g: GuardEnemy, _i: int) -> void:
	g.velocity = Vector3.ZERO


func _g_walk(g: GuardEnemy, _i: int) -> void:
	g.velocity = Vector3(0, 0, -g.walk_speed)


func _g_run(g: GuardEnemy, _i: int) -> void:
	_give_network(g)
	g.is_alert = true
	g.state = GuardEnemy.State.MOVE_TO_COVER
	g.velocity = Vector3(0, 0, -g.run_speed)


func _g_crouch(g: GuardEnemy, _i: int) -> void:
	_give_network(g)
	g.is_alert = true
	g.state = GuardEnemy.State.HIDE
	g.velocity = Vector3.ZERO
	g.set(&"_crouch_target", 1.0)
	g.call(&"_update_crouch", STEP)


func _g_peek(g: GuardEnemy, _i: int) -> void:
	_give_network(g)
	g.is_alert = true
	g.state = GuardEnemy.State.PEEK
	g.velocity = Vector3.ZERO
	g.set(&"_telegraph_left", 0.3)


func _g_fire(g: GuardEnemy, i: int) -> void:
	g.is_alert = true
	g.state = GuardEnemy.State.EXPOSED
	g.velocity = Vector3.ZERO
	g.set(&"_burst_left", 3 if i < 38 else 2)


func _g_stagger(g: GuardEnemy, i: int) -> void:
	g.velocity = Vector3.ZERO
	if i == 0:
		g.call(&"_add_flinch", Vector3(0.3, 0, 1), 1.0)


## Pusta sieć patrolowa: strażnik zachowuje się jak w mieście (bez sieci zawsze celuje).
func _give_network(g: GuardEnemy) -> void:
	if g.network == null:
		g.network = PatrolNetwork.new(g.get_world_3d().direct_space_state)


func _hound_poses() -> Array:
	return [["idle", _h_idle, 30], ["trot", _h_trot, 40], ["gallop", _h_gallop, 40], ["windup", _h_windup, 20],
		["leap", _h_leap, 12], ["bite", _h_bite, 6], ["recover", _h_recover, 18], ["knocked", _h_knocked, 20],
		["limp", _h_limp, 37]]


func _h_idle(h: HoundEnemy, _i: int) -> void:
	h.velocity = Vector3.ZERO


func _h_trot(h: HoundEnemy, _i: int) -> void:
	h.velocity = Vector3(0, 0, -h.walk_speed)


func _h_gallop(h: HoundEnemy, _i: int) -> void:
	h.is_alert = true
	h.state = HoundEnemy.State.CHASE
	h.velocity = Vector3(0, 0, -h.run_speed)


func _h_windup(h: HoundEnemy, i: int) -> void:
	h.is_alert = true
	h.state = HoundEnemy.State.WINDUP
	h.set(&"_state_time", i / 60.0)
	h.velocity = Vector3.ZERO


func _h_leap(h: HoundEnemy, _i: int) -> void:
	h.is_alert = true
	h.state = HoundEnemy.State.LEAP
	h.velocity = Vector3(0, 2.5, -7.0)


func _h_bite(h: HoundEnemy, i: int) -> void:
	h.is_alert = true
	h.state = HoundEnemy.State.LEAP if i < 3 else HoundEnemy.State.RECOVER
	h.set(&"_bitten", true)
	h.set(&"_state_time", 0.0 if i < 3 else (i - 3) / 60.0)
	h.velocity = Vector3.ZERO


func _h_recover(h: HoundEnemy, i: int) -> void:
	h.is_alert = true
	h.state = HoundEnemy.State.RECOVER
	h.set(&"_state_time", 0.15 + i / 60.0)
	h.velocity = Vector3.ZERO


func _h_knocked(h: HoundEnemy, i: int) -> void:
	if i == 0:
		h.apply_push(Vector3(4.0, 3.0, 0.0), 2.0, 0.0)
	h.velocity = Vector3.ZERO


func _h_limp(h: HoundEnemy, i: int) -> void:
	if i == 0:
		for leg: StringName in [&"leg_fl", &"leg_br"]:
			var part: EnemyPart = h.get_part(leg)
			part.part_health = 0.0
			h.call(&"_break_part", part, Vector3.UP, Vector3.ZERO)
	h.velocity = Vector3(0, 0, -h.walk_speed * h.get_speed_mult())
