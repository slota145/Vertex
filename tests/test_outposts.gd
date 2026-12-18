extends Node
## Test posterunków (J14) i skrzynek z łupem (J15): rozmieszczenie na dachach, załoga bez odradzania,
## wspólny alarm i posiłki dronów, zdobycie (nagroda, zamki CAPTURE), otwieranie skrzynek trzymaniem
## „interact”, sejf na przepustkę, odbicie posterunku przez korporację, mniej wrogów poza posterunkami.
## Uruchamianie: tools/run_tests.sh

var _failures: int = 0
var _player: Player
var _city: GrayboxCity
var _alarms: int = 0
var _reinforced: int = 0
var _captured: int = 0
var _opened: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Inventory.autosave = false
	Inventory.reset()
	DevCheats.reset()
	DevCheats.god_mode = true
	EventBus.outpost_alarmed.connect(func(_o: Node3D) -> void: _alarms += 1)
	EventBus.outpost_reinforced.connect(func(_o: Node3D, _f: Node3D) -> void: _reinforced += 1)
	EventBus.outpost_captured.connect(func(_o: Node3D) -> void: _captured += 1)
	EventBus.container_opened.connect(func(_c: Node3D) -> void: _opened += 1)
	_city = (load("res://scenes/levels/graybox_city.tscn") as PackedScene).instantiate() as GrayboxCity
	add_child(_city)
	_player = _city.get_node("%Player") as Player
	await _city.patrol_network_ready
	await _physics(3)

	# Rozmieszczenie: tyle posterunków, ile w mieście, z dala od bazy i od siebie, z pełną załogą.
	var outposts: Array[Outpost] = Outpost.find_all(get_tree())
	var base: Vector3 = _city.get_base_roof_point()
	var spread: bool = true
	var garrisons: bool = true
	var crates: bool = true
	for outpost: Outpost in outposts:
		var dist: float = Vector2(outpost.position.x - base.x, outpost.position.z - base.z).length()
		spread = spread and dist >= _city.outpost_min_distance - 0.1
		for other: Outpost in outposts:
			if other != outpost and Vector2(other.position.x - outpost.position.x,
					other.position.z - outpost.position.z).length() < _city.outpost_spacing - 0.1:
				spread = false
		var turrets: int = 0
		var guards: int = 0
		for member: Enemy in outpost.members:
			turrets += 1 if member is TurretEnemy else 0
			guards += 1 if member is GuardEnemy else 0
			garrisons = garrisons and member.respawn_time == 0.0
			if member is GuardEnemy:
				garrisons = garrisons and outpost.contains(member.global_position, 1.5)
		garrisons = garrisons and turrets >= 1 and guards >= outpost.data.guards.x
		var vault: bool = false
		for node: Node3D in outpost.containers:
			var container := node as LootContainer
			vault = vault or (container.data.lock == ContainerData.Lock.CAPTURE and container.locked)
		crates = crates and outpost.containers.size() >= 4 and vault
		print("  %s: %d m od bazy, maszyn %d (wieżyczki %d, strażnicy %d), skrzynki %d" % [
				outpost.get_display_name(), roundi(dist), outpost.members.size(), turrets, guards,
				outpost.containers.size()])
	_check(outposts.size() == _city.outpost_count, "posterunki w mieście: %d" % outposts.size())
	_check(spread, "posterunki z dala od bazy i od siebie")
	_check(garrisons, "załoga na dachu posterunku, bez odradzania, z wieżyczkami i strażnikami")
	_check(crates, "skrzynki posterunku z zamkniętą skrzynią korporacji")
	# Poza posterunkami: mniej strażników i żadnych wieżyczek; skrzynki także w mieście.
	var roaming_turrets: int = 0
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var owned: bool = false
		for outpost: Outpost in outposts:
			owned = owned or outpost.members.has(node)
		if not owned and node is TurretEnemy:
			roaming_turrets += 1
	var city_containers: int = LootContainer.find_all(get_tree()).size()
	for outpost: Outpost in outposts:
		city_containers -= outpost.containers.size()
	_check(roaming_turrets == _city.turret_count, "wieżyczki tylko na posterunkach (poza: %d)" % roaming_turrets)
	_check(city_containers >= 12, "skrzynki w mieście poza posterunkami: %d" % city_containers)

	# Alarm: jeden wróg zauważa gracza → cała załoga, sąsiedni posterunek wysyła drony.
	var target: Outpost = outposts[0]
	_player.teleport_to(Transform3D(Basis.IDENTITY, target.position + Vector3(0, 40.0, 0)))
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	var drones_before: int = _count_drones()
	target.members[target.members.size() - 1].alert()
	await _physics(2)
	var all_alert: bool = true
	for member: Enemy in target.members:
		all_alert = all_alert and member.is_alert
	_check(target.is_alarmed() and _alarms == 1 and all_alert, "alarm na posterunku: cała załoga w gotowości")
	var homed: int = 0
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var drone := node as DroneEnemy
		if drone != null and drone.patrol_home.is_finite() \
				and Vector2(drone.patrol_home.x - target.position.x, drone.patrol_home.z - target.position.z).length() \
				< Vector2(target.roof.size.x, target.roof.size.z).length() * 0.5 + 5.0:
			homed += 1
	print("  posiłki: zdarzenia %d, drony %d -> %d, nad posterunkiem %d" % [_reinforced, drones_before,
			_count_drones(), homed])
	_check(_reinforced == 1 and _count_drones() == drones_before + target.data.reinforce_drones
			and homed == target.data.reinforce_drones, "posiłki: drony lecą nad alarmujący posterunek")

	# Zdobycie: zniszczenie całej załogi = nagroda, zamki CAPTURE puszczają.
	var xp_before: int = Inventory.xp
	var credits_before: int = Inventory.carried_credits
	for member: Enemy in target.members:
		member.kill_instantly()
	await _physics(2)
	var unlocked: bool = true
	for node: Node3D in target.containers:
		unlocked = unlocked and not (node as LootContainer).locked
	_check(target.is_captured() and _captured == 1 and target.get_alive_count() == 0, "posterunek zdobyty")
	_check(Inventory.xp - xp_before >= target.data.capture_xp
			and Inventory.carried_credits - credits_before >= target.data.capture_credits,
			"nagroda za zdobycie: XP i kredyty")
	_check(unlocked, "skrzynie korporacji otwarte po zdobyciu")
	await _physics(30)
	var still_dead: bool = true
	for member: Enemy in target.members:
		still_dead = still_dead and not member.is_alive()
	_check(still_dead, "załoga posterunku nie odradza się sama")

	# Otwieranie: trzymanie „interact” przed skrzynią korporacji, łup wypada przed nią.
	_player.process_mode = Node.PROCESS_MODE_INHERIT
	var vault: LootContainer = _container(target, &"vault")
	await _face(vault)
	_check(LootContainer.find_target(get_tree()) == vault, "celownik na skrzyni korporacji")
	var pickups_before: int = _count_pickups()
	var scrap_before: int = Inventory.carried_scrap
	Input.action_press("interact")
	await _physics(10)
	_check(not vault.is_open and vault.get_progress() > 0.0, "skrzynia otwiera się dopiero po przytrzymaniu")
	await _physics(roundi(vault.data.open_time * 60.0) + 5)
	Input.action_release("interact")
	await _physics(30)
	# Łup wypada przed skrzynię; gracz stoi tuż obok, więc część od razu zbiera (magnes).
	_check(vault.is_open and _opened == 1 and (_count_pickups() > pickups_before
			or Inventory.carried_scrap > scrap_before), "skrzynia otwarta, łup wypadł")
	_check(not vault.get_block_reason().is_empty(), "pusta skrzynia nie otwiera się drugi raz")

	# Sejf na przepustkę: bez przepustki zamknięty, z przepustką otwiera się i ją zużywa.
	var safe: LootContainer = _container(target, &"floor_safe")
	if safe != null:
		Inventory.carried_keycards = 0
		Inventory.stash_keycards = 0
		await _face(safe)
		Input.action_press("interact")
		await _physics(roundi(safe.data.open_time * 60.0) + 10)
		Input.action_release("interact")
		await _physics(2)
		_check(not safe.is_open and not safe.get_block_reason().is_empty(), "sejf bez przepustki zamknięty")
		Inventory.add_keycards(1)
		Input.action_press("interact")
		await _physics(roundi(safe.data.open_time * 60.0) + 10)
		Input.action_release("interact")
		await _physics(2)
		_check(safe.is_open and Inventory.get_keycard_count() == 0, "sejf otwarty przepustką (zużyta)")

	# Odbicie: po czasie i z dala od gracza załoga wraca, skrzynie znów zamknięte i pełne.
	_player.teleport_to(Transform3D(Basis.IDENTITY, target.position
			+ Vector3(target.data.recapture_min_distance + 30.0, 60.0, 0.0)))
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	await _physics(2)
	target.set("_captured_time", target.data.recapture_time + 1.0)
	await _physics(3)
	var revived: bool = target.get_alive_count() == target.members.size()
	_check(not target.is_captured() and revived, "korporacja odbiła posterunek: załoga wróciła")
	_check(vault.locked and not vault.is_open, "skrzynia korporacji znów zamknięta i pełna")
	_finish()


func _container(outpost: Outpost, id: StringName) -> LootContainer:
	for node: Node3D in outpost.containers:
		if (node as LootContainer).data.id == id:
			return node as LootContainer
	return null


## Gracz staje przed skrzynką i patrzy na nią.
func _face(container: LootContainer) -> void:
	var front: Vector3 = -container.global_basis.z
	var feet: Vector3 = container.global_position + front * 1.6
	_player.teleport_to(Transform3D(Basis.IDENTITY, feet + Vector3.UP * 0.1))
	await _physics(3)
	var dir: Vector3 = container.get_center() - _player.camera.global_position
	_player.set_view_angles(atan2(-dir.x, -dir.z), atan2(dir.y, Vector2(dir.x, dir.z).length()))
	await _physics(2)


func _count_drones() -> int:
	var count: int = 0
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		count += 1 if node is DroneEnemy else 0
	return count


func _count_pickups() -> int:
	var count: int = 0
	for node: Node in get_tree().root.find_children("*", "RigidBody3D", true, false):
		count += 1 if node is LootPickup else 0
	return count


func _physics(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _check(ok: bool, label: String) -> void:
	if ok:
		print("  ok: ", label)
	else:
		_failures += 1
		print("  FAIL: ", label)


func _finish() -> void:
	DevCheats.reset()
	Input.action_release("interact")
	if _failures == 0:
		print("TESTS PASSED")
	else:
		print("TESTS FAILED: %d" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)
