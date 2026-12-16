extends Node
## Test integracyjny prototypu ruchu: ładuje szare miasto i sprawdza, że gracz stoi,
## chodzi, a linka trafia w budynek, zaczepia się i przyciąga gracza.
## Uruchamianie: tools/run_tests.sh

var _failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	# Bez zapisu gracza: testy liczą na bazowe statystyki broni.
	Inventory.autosave = false
	Inventory.reset()
	var level: Node3D = (load("res://scenes/levels/graybox_city.tscn") as PackedScene).instantiate() as Node3D
	add_child(level)
	var player := level.get_node("%Player") as Player
	# Strażnicy nie biorą udziału w teście ruchu.
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(30)

	_check(player.is_on_floor(), "gracz stoi w hali bazy")

	# Chodzenie
	var start: Vector3 = player.global_position
	Input.action_press(&"move_forward")
	await _frames(30)
	Input.action_release(&"move_forward")
	_check(player.global_position.distance_to(start) > 1.0, "gracz idzie do przodu")
	# Linki i gaz testujemy na dachu budynku z bazą (start jest w hali bazy, pod stropem).
	var roof: Vector3 = level.call("get_base_roof_point") as Vector3
	player.set_spawn(Transform3D(Basis.IDENTITY, roof + Vector3.UP * 0.1))
	player.respawn()
	await _frames(5)

	# Linka: obracaj gracza, aż lewa linka będzie miała cel.
	var hook: GrappleHook = player.hook_left
	for step: int in 72:
		if hook.has_target and hook.target_distance > 8.0:
			break
		player.add_look_input(Vector2(deg_to_rad(5.0), 0.0))
		await _frames(1)
	_check(hook.has_target, "lewa linka ma cel w zasięgu (%.1f m)" % hook.target_distance)

	var anchor_guess: Vector3 = hook.target_point
	var dist_before: float = player.global_position.distance_to(anchor_guess)
	Input.action_press(&"grapple_left")
	await _frames(20)
	_check(hook.is_attached(), "lewa linka się zaczepiła")
	await _frames(60)
	var dist_after: float = player.global_position.distance_to(hook.anchor)
	_check(dist_after < dist_before - 2.0,
			"linka przyciąga gracza (%.1f m -> %.1f m)" % [dist_before, dist_after])
	_check(hook.get_hip_position().distance_to(hook.anchor) <= hook.rope_length + 0.5,
			"gracz nie jest dalej niż długość linki")
	Input.action_release(&"grapple_left")
	await _frames(30)
	_check(hook.state == GrappleHook.State.IDLE, "linka wraca po puszczeniu przycisku")

	# Gaz: doładowanie w powietrzu zużywa gaz.
	player.respawn()
	await _frames(5)
	Input.action_press(&"jump")
	await _frames(2)
	Input.action_release(&"jump")
	await _frames(5)
	var gas_before: float = player.gas
	Input.action_press(&"jump")
	await _frames(20)
	Input.action_release(&"jump")
	_check(player.gas < gas_before, "doładowanie zużywa gaz (%.0f -> %.0f)" % [gas_before, player.gas])

	# Gaz z zaczepioną linką: lot po prostej do kotwicy.
	player.respawn()
	await _frames(5)
	for step: int in 72:
		if hook.has_target and hook.target_distance > 15.0:
			break
		player.add_look_input(Vector2(deg_to_rad(5.0), 0.0))
		await _frames(1)
	Input.action_press(&"grapple_left")
	for i: int in 30:
		if hook.is_attached():
			break
		await _frames(1)
	_check(hook.is_attached(), "linka zaczepiona przed lotem po prostej")
	Input.action_press(&"jump")
	await _frames(2)
	Input.action_release(&"jump")
	await _frames(3)
	player.gas = player.gas_max
	Input.action_press(&"jump")
	await _frames(12)
	var to_anchor: Vector3 = (hook.anchor - hook.get_hip_position()).normalized()
	var along: float = player.velocity.normalized().dot(to_anchor)
	var zip_speed: float = player.velocity.length()
	var remaining: float = hook.get_hip_position().distance_to(hook.anchor)
	# Tuż przed kotwicą lot hamuje (prędkość ≤ 4 × odległość).
	_check(along > 0.95 and zip_speed > minf(15.0, remaining * 3.0),
			"gaz + linka = lot po prostej do kotwicy (%.0f m/s, %.0f m do kotwicy, zgodność %.2f)" % [
			zip_speed, remaining, along])
	Input.action_release(&"jump")
	Input.action_release(&"grapple_left")
	await _frames(10)

	print("TESTS %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _check(condition: bool, message: String) -> void:
	if condition:
		print("  ok   ", message)
	else:
		_failures += 1
		printerr("  FAIL ", message)
