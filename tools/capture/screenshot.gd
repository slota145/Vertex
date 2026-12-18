extends Node
## Robi zrzuty ekranu szarego miasta (do podglądu bez otwierania edytora).
## Użycie: xvfb-run godot --rendering-driver opengl3 res://tools/capture/screenshot.tscn -- --out=/ścieżka
## Opcjonalnie: --mobile (pokazuje sterowanie dotykowe), --quick (tylko widoki miasta i nieba, bez scen z perkami),
## --pause-menu (tylko menu pauzy i panel trybu deweloperskiego).

func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var out_dir: String = "user://"
	var quick: bool = false
	var pause_menu: bool = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.substr(6)
		quick = quick or arg == "--quick"
		pause_menu = pause_menu or arg == "--pause-menu"
	Inventory.autosave = false
	Inventory.reset()
	var level: Node3D = (load("res://scenes/levels/graybox_city.tscn") as PackedScene).instantiate() as Node3D
	add_child(level)
	var player := level.get_node("%Player") as Player
	await _frames(20)
	await _shot(out_dir + "/shot_spawn.png")
	if pause_menu:
		await _pause_menu_shots(level, out_dir)
		get_tree().quit()
		return
	if not quick:
		await _feature_shots(level as GrayboxCity, player, out_dir)

	# Średni poziom miasta: widok z góry na dachy wokół bazy i z kładki.
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		enemy.process_mode = Node.PROCESS_MODE_DISABLED
	var base_pos: Vector3 = player.global_position
	player.global_position = base_pos + Vector3(-34, 26, 30)
	player.velocity = Vector3.ZERO
	_aim_at(player, base_pos + Vector3(10, 0, -10))
	await _frames(1)
	await _shot(out_dir + "/shot_city_overview.png")
	# Panorama nieba: w stronę słońca i od słońca, wysoko nad dachami.
	for k: int in 2:
		var dir: Vector3 = Vector3(0.95, 0.0, 0.31) * (1.0 if k == 0 else -1.0)
		player.global_position = base_pos + Vector3(0, 45, 0)
		player.velocity = Vector3.ZERO
		_aim_at(player, player.global_position + dir * 100.0 + Vector3(0, 8, 0))
		await _frames(2)
		await _shot(out_dir + ("/shot_sky_sun.png" if k == 0 else "/shot_sky_back.png"))
	if quick:
		get_tree().quit()
		return
	await _city_shots(level as GrayboxCity, player, out_dir, base_pos)


## Menu pauzy, panel trybu deweloperskiego i znacznik „DEV” w HUD po włączeniu kodów.
func _pause_menu_shots(level: Node3D, out_dir: String) -> void:
	var menu := level.get_node("%PauseMenu") as PauseMenu
	menu.open()
	await _frames(3)
	await _shot(out_dir + "/shot_pause_menu.png")
	menu.show_dev_page()
	var panel: DevPanel = menu.get_dev_panel()
	panel.set_cheat(&"god_mode", true)
	panel.set_cheat(&"infinite_gas", true)
	panel.select_mod_options(&"rifle", &"", &"legendary")
	panel.add_selected_mod()
	await _frames(3)
	await _shot(out_dir + "/shot_dev_panel.png")
	menu.close()
	await _frames(5)
	await _shot(out_dir + "/shot_dev_hud.png")


func _feature_shots(level: GrayboxCity, player: Player, out_dir: String) -> void:
	await _safehouse_shots(level as GrayboxCity, player, out_dir)
	await _guard_cover_shots(level as GrayboxCity, player, out_dir)
	await _weak_point_shot(player, out_dir)
	await _melee_perk_shot(player, out_dir)
	await _psi_perk_shots(player, out_dir)
	await _ground_pound_shot(player, out_dir)
	await _tier3_shots(player, out_dir)
	await _psi_tier3_shots(player, out_dir)
	await _mobility_tier3_shots(player, out_dir)
	await _ultimate_shots(level as GrayboxCity, player, out_dir)
	await _turret_hound_shots(level as GrayboxCity, player, out_dir)
	await _interior_guard_shot(level as GrayboxCity, player, out_dir)
	await _death_cache_shot(level as GrayboxCity, player, out_dir)
	await _mech_shots(level as GrayboxCity, player, out_dir)


func _city_shots(level: Node3D, player: Player, out_dir: String, base_pos: Vector3) -> void:
	var walkways: Array[Dictionary] = level.get("walkways") as Array[Dictionary]
	var featured: Dictionary = walkways[0]
	for walkway: Dictionary in walkways:
		if walkway["kind"] == "roof" and absf(float(walkway["from_y"]) - float(walkway["to_y"])) > 3.0 \
				and (walkway["start"] as Vector3).distance_to(base_pos) < 90.0:
			featured = walkway
			break
	# Brama bazy: kładka z dachu przed bramą, widok na wejście.
	for walkway: Dictionary in walkways:
		if walkway["kind"] != "door" or (walkway["to_box"] as AABB).get_center().distance_to(base_pos) > 40.0:
			continue
		var g_start: Vector3 = walkway["start"] as Vector3
		var g_end: Vector3 = walkway["end"] as Vector3
		var g_dir := Vector3(g_end.x - g_start.x, 0.0, g_end.z - g_start.z).normalized()
		player.global_position = g_start - g_dir * 3.0 + Vector3(0, 0.1, 0)
		player.velocity = Vector3.ZERO
		await _physics_frames(3)
		_aim_at(player, g_end + Vector3.UP * 2.5)
		await _physics_frames(2)
		await _shot(out_dir + "/shot_gate.png")
		break
	# Moduły dachów z góry, bliżej.
	player.global_position = base_pos + Vector3(40, 30, -40)
	player.velocity = Vector3.ZERO
	_aim_at(player, base_pos + Vector3(70, 0, -70))
	await _frames(1)
	await _shot(out_dir + "/shot_modules.png")
	# Węzeł: wieża ze skrzydłami na kilku poziomach.
	var hub: CityBlock = null
	for block: CityBlock in level.get("_blocks") as Array[CityBlock]:
		if block.wings.size() >= 3 and (hub == null or block.mass.get_center().distance_to(base_pos)
				< hub.mass.get_center().distance_to(base_pos)):
			hub = block
	if hub != null:
		var hub_center: Vector3 = hub.bounds().get_center()
		hub_center.y = hub.wings[0].top()
		var view_dir: Vector3 = (hub.bounds().get_center() - hub.mass.get_center()).normalized()
		view_dir.y = 0.0
		if view_dir.length() < 0.1:
			view_dir = Vector3(-1, 0, 1)
		player.global_position = hub_center + view_dir.normalized() * 34.0 + Vector3(0, 16, 0)
		player.velocity = Vector3.ZERO
		_aim_at(player, hub_center + Vector3(0, 10, 0))
		await _frames(1)
		await _shot(out_dir + "/shot_hub.png")
		player.respawn()
		await _physics_frames(2)
		var wing: BuildingWing = hub.wings[0]
		var stand: Vector3 = wing.area().walk.get_center()
		stand.y = wing.top()
		player.global_position = stand + Vector3.UP * 0.1
		player.velocity = Vector3.ZERO
		await _physics_frames(3)
		_aim_at(player, hub.mass.get_center() + Vector3(0, wing.top() + 6.0 - hub.mass.get_center().y, 0))
		await _physics_frames(2)
		await _shot(out_dir + "/shot_hub_fpp.png")
	# Dach w kształcie L/T/U z tarasem (koncept F6): z góry i z tarasu na schody.
	var nearest: CityBlock = null
	for block: CityBlock in level.get("_blocks") as Array[CityBlock]:
		if block.has_notches() and (nearest == null or block.mass.get_center().distance_to(base_pos)
				< nearest.mass.get_center().distance_to(base_pos)):
			nearest = block
	if nearest != null:
		var roof_center: Vector3 = nearest.mass.get_center()
		roof_center.y = nearest.mass.end.y
		player.global_position = roof_center + Vector3(-16, 22, 16)
		player.velocity = Vector3.ZERO
		_aim_at(player, roof_center)
		await _frames(1)
		await _shot(out_dir + "/shot_shaped_roof.png")
		var plan: Dictionary = nearest.notch_stairs[0]
		var inward: Vector3 = plan["inward"] as Vector3
		var top: Vector3 = plan["top"] as Vector3
		var foot: Vector3 = top + inward * (RooftopKit.stairs_run(plan["rise"] as float) + 0.6)
		foot.y = nearest.crown_floor
		player.respawn()
		await _physics_frames(2)
		player.global_position = foot + Vector3.UP * 0.1
		player.velocity = Vector3.ZERO
		await _physics_frames(3)
		_aim_at(player, top + Vector3.UP * 1.5)
		await _physics_frames(2)
		await _shot(out_dir + "/shot_terrace.png")
	var w_start: Vector3 = featured["start"] as Vector3
	var w_end: Vector3 = featured["end"] as Vector3
	var w_dir := Vector3(w_end.x - w_start.x, 0.0, w_end.z - w_start.z).normalized()
	player.respawn()
	await _physics_frames(2)
	player.global_position = w_start - w_dir * 5.0 + Vector3(0, 0.1, 1.2)
	player.velocity = Vector3.ZERO
	await _physics_frames(3)
	_aim_at(player, w_end + w_dir * 6.0 + Vector3.UP * 2.0)
	await _physics_frames(2)
	await _shot(out_dir + "/shot_walkway.png")
	# Kładka z niższego dachu do drzwi wyższego budynku i widok wzdłuż tunelu.
	for walkway: Dictionary in walkways:
		if walkway["kind"] != "door" or (walkway["start"] as Vector3).distance_to(base_pos) > 120.0 \
				or absf((walkway["from_box"] as AABB).end.y - (walkway["start"] as Vector3).y) > 0.01:
			continue
		var d_start: Vector3 = walkway["start"] as Vector3
		var d_end: Vector3 = walkway["end"] as Vector3
		var d_dir := Vector3(d_end.x - d_start.x, 0.0, d_end.z - d_start.z).normalized()
		player.respawn()
		await _physics_frames(2)
		player.global_position = d_start - d_dir * 4.0 + Vector3(0, 0.1, 0)
		player.velocity = Vector3.ZERO
		await _physics_frames(3)
		_aim_at(player, d_end + Vector3.UP * 1.6)
		await _physics_frames(2)
		await _shot(out_dir + "/shot_door_walkway.png")
		player.global_position = d_end + d_dir * 1.5 + Vector3(0, 0.1, 0)
		player.velocity = Vector3.ZERO
		await _physics_frames(3)
		_aim_at(player, d_end + d_dir * 20.0 + Vector3.UP * 1.6)
		await _physics_frames(2)
		await _shot(out_dir + "/shot_interior.png")
		break
	player.respawn()
	await _physics_frames(3)
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		enemy.process_mode = Node.PROCESS_MODE_INHERIT

	# Walka: wyceluj w najbliższego strażnika, przyceluj i strzelaj.
	var guard: GuardEnemy = _nearest_guard(player)
	if guard != null:
		_aim_at(player, guard.global_position + Vector3(0, 1.3, 0))
		Input.action_press(&"aim")
		await _physics_frames(20)
		_aim_at(player, guard.global_position + Vector3(0, 1.3, 0))
		await _shot(out_dir + "/shot_ads.png")
		Input.action_press(&"fire")
		for i: int in 6:
			_aim_at(player, guard.global_position + Vector3(0, 1.3, 0))
			await _physics_frames(1)
		await _shot(out_dir + "/shot_fire.png")
		Input.action_release(&"aim")
		for i: int in 120:
			if not guard.is_alive():
				break
			_aim_at(player, guard.global_position + Vector3(0, 1.67, 0))
			await _physics_frames(1)
		Input.action_release(&"fire")
		await _physics_frames(4)
		await _shot(out_dir + "/shot_kill.png")
		# Łup spada z wroga na jego dach.
		var dropper := level.get_node("LootDropper") as LootDropper
		dropper.drop_at(guard.global_position + Vector3(0, 1.2, 0))
		await _physics_frames(40)
		_aim_at(player, guard.global_position + Vector3(0, 0.5, 0))
		await _physics_frames(2)
		await _shot(out_dir + "/shot_loot.png")
		player.respawn()
		await _physics_frames(5)
	await _shotgun_shots(player, out_dir)

	# Dron: najpierw na swoim miejscu (przybliżenie), potem z bliska.
	var drone: DroneEnemy = _nearest_drone(player)
	if drone != null:
		_aim_at(player, drone.global_position)
		Input.action_press(&"aim")
		await _physics_frames(20)
		_aim_at(player, drone.global_position)
		await _shot(out_dir + "/shot_drone_far.png")
		Input.action_release(&"aim")
		drone.set_physics_process(false)
		var view: Transform3D = player.camera.global_transform
		drone.global_position = view.origin - view.basis.z * 6.0 + Vector3(1.2, 1.5, 0)
		drone.rotation.y = player.rotation.y
		await _physics_frames(10)
		_aim_at(player, drone.global_position)
		await _physics_frames(2)
		await _shot(out_dir + "/shot_drone.png")
		drone.set_physics_process(true)
		var rotor: EnemyPart = drone.get_part(&"rotor_1")
		rotor.apply_hit(40.0, rotor.global_position, Vector3.UP, Vector3.FORWARD, 2.0)
		await _physics_frames(12)
		await _shot(out_dir + "/shot_drone_crash.png")
		await _physics_frames(60)

	# Katana: w spoczynku, w bloku i w trakcie cięcia.
	player.switch_weapon(1)
	await _physics_frames(30)
	await _shot(out_dir + "/shot_katana.png")
	Input.action_press(&"aim")
	await _physics_frames(15)
	await _shot(out_dir + "/shot_block.png")
	Input.action_release(&"aim")
	await _physics_frames(15)
	Input.action_press(&"fire")
	await _physics_frames(8)
	await _shot(out_dir + "/shot_slash.png")
	Input.action_release(&"fire")
	await _physics_frames(30)
	player.switch_weapon(0)
	await _physics_frames(5)

	# Odwróć się, aż lewa linka złapie cel, zaczep obie i poleć.
	for step: int in 72:
		if player.hook_left.has_target and player.hook_right.has_target:
			break
		player.add_look_input(Vector2(deg_to_rad(5.0), 0.0))
		await _frames(1)
	await _shot(out_dir + "/shot_aim.png")
	Input.action_press(&"grapple_left")
	Input.action_press(&"grapple_right")
	await _physics_frames(14)
	await _shot(out_dir + "/shot_swing.png")
	# Cięcie w locie: katana w dłoni podczas lotu na linkach.
	player.switch_weapon(1)
	await _physics_frames(10)
	Input.action_press(&"fire")
	await _physics_frames(7)
	await _shot(out_dir + "/shot_air_slash.png")
	Input.action_release(&"fire")
	player.switch_weapon(0)
	# Linie prędkości: szybki lot nad dachem bazy.
	Input.action_release(&"grapple_left")
	Input.action_release(&"grapple_right")
	await _physics_frames(10)
	player.global_position = (level as GrayboxCity).get_base_roof_point() + Vector3.UP * 25.0
	player.velocity = -player.global_basis.z * 42.0 + Vector3.UP * 4.0
	await _physics_frames(3)
	player.velocity = -player.global_basis.z * 42.0
	await _shot(out_dir + "/shot_speed_lines.png")
	player.respawn()
	await _physics_frames(5)
	Input.action_release(&"grapple_left")
	Input.action_release(&"grapple_right")

	# Warsztat z przykładowym schowkiem.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i: int in 8:
		Inventory.stash_mods.append(ModGenerator.roll(rng, Inventory.get_catalog(), &"rifle"))
	var first: ModItem = Inventory.stash_mods[0]
	Inventory.equip(first)
	Inventory.stash_scrap = 240
	Inventory.upgrade_mod(first)
	Inventory.upgrade_mod(first)
	Inventory.set_in_base(true)
	var workshop := level.get_node("%Workshop") as Control
	workshop.call("open")
	workshop.call("_select_slot", first.slot)
	var spare: Array[ModItem] = Inventory.stash_for_slot(first.weapon_kind, first.slot)
	if not spare.is_empty():
		workshop.call("_select_mod", spare[0])
	await _frames(3)
	await _shot(out_dir + "/shot_workshop.png")
	workshop.call("close")
	# Zakładka TARCZA: moduły tarczy energetycznej.
	for i: int in 6:
		Inventory.stash_mods.append(ModGenerator.roll(rng, Inventory.get_catalog(), EnergyShield.KIND))
	var emitters: Array[ModItem] = Inventory.stash_for_slot(EnergyShield.KIND, &"emitter")
	for mod: ModItem in Inventory.stash_mods.duplicate():
		if mod.weapon_kind == EnergyShield.KIND and mod.slot != &"emitter" \
				and Inventory.get_equipped(EnergyShield.KIND, mod.slot) == null:
			Inventory.equip(mod)
	workshop.call("open")
	workshop.call("_select_kind", EnergyShield.KIND)
	if not emitters.is_empty():
		workshop.call("_select_mod", emitters[0])
	await _frames(3)
	await _shot(out_dir + "/shot_workshop_shield.png")
	workshop.call("close")
	# Zakładka STRZELBA.
	for i: int in 6:
		Inventory.stash_mods.append(ModGenerator.roll(rng, Inventory.get_catalog(), &"shotgun"))
	for mod: ModItem in Inventory.stash_mods.duplicate():
		if mod.weapon_kind == &"shotgun" and Inventory.get_equipped(&"shotgun", mod.slot) == null:
			Inventory.equip(mod)
	workshop.call("open")
	workshop.call("_select_kind", &"shotgun")
	await _frames(3)
	await _shot(out_dir + "/shot_workshop_shotgun.png")
	workshop.call("close")
	workshop.call("open_contracts")
	await _frames(3)
	await _shot(out_dir + "/shot_contracts.png")
	workshop.call("close")
	# Handlarz: zakładka sklepu z kredytami i złomem do sprzedania.
	Inventory.stash_credits = 640
	Inventory.stash_scrap = 37
	Inventory.medkits = 1
	Inventory.upgrades["armor"] = 1
	workshop.call("open_shop")
	await _frames(4)
	await _shot(out_dir + "/shot_shop.png")
	workshop.call("close")
	# Drzewko rozwoju: kilka wykupionych perków i wolne punkty.
	Inventory.add_xp(Inventory.get_skill_tree().get_total_for(9) + 180)
	for id: StringName in [&"gun_thrifty", &"gun_thrifty", &"gun_hunter_sense", &"melee_riposte", &"melee_steel_wall"]:
		Inventory.buy_skill(id)
	workshop.call("open_skills")
	await _frames(4)
	await _shot(out_dir + "/shot_skills.png")
	workshop.call("close")
	# Psionika: pasek psi, sloty zdolności i fala psi-pchnięcia.
	Inventory.buy_skill(&"psi_push")
	Inventory.buy_skill(&"psi_antigrav_jump")
	await _frames(2)
	player.psi.reset()
	# Programowe renderowanie jest wolne: spowolniony czas, żeby fala była jeszcze widoczna.
	Engine.time_scale = 0.02
	player.psi.use(&"psi_push")
	await _frames(3)
	await _shot(out_dir + "/shot_psi_push.png")
	Engine.time_scale = 1.0
	Inventory.set_in_base(false)
	await _frames(2)

	# Postać handlarza na dachu bazy.
	var merchant := level.get_node("Merchant") as Node3D
	player.respawn()
	await _physics_frames(2)
	player.global_position = merchant.global_position + Vector3(3.2, 0.1, 2.6)
	player.velocity = Vector3.ZERO
	await _physics_frames(2)
	_aim_at(player, merchant.global_position + Vector3(0, 1.3, 0))
	await _physics_frames(10)
	_aim_at(player, merchant.global_position + Vector3(0, 1.3, 0))
	await _shot(out_dir + "/shot_merchant.png")

	# Paczka amunicji z wroga leży przed graczem.
	Inventory.set_ammo(Inventory.get_ammo_cap())
	var box := LootPickup.new()
	box.ammo = 25
	level.add_child(box)
	box.global_position = player.global_position + (-player.global_basis.z * 2.5) + Vector3(0, 0.6, 0)
	await _physics_frames(30)
	await _shot(out_dir + "/shot_ammo.png")
	box.queue_free()

	# Zlecenia w świecie: sygnał, wyścig (pierwszy pierścień) i elita.
	var contracts := level.get_node("Contracts") as ContractManager
	player.respawn()
	await _physics_frames(5)
	contracts.spawn_signal()
	_aim_at(player, contracts.pending_signal.site)
	await _physics_frames(3)
	await _shot(out_dir + "/shot_signal.png")
	contracts.accept_signal()
	contracts.abandon()
	var race: Contract = contracts.create_contract(&"race", player.global_position)
	contracts.accept(race)
	await _physics_frames(5)
	# Gracz na dachu pierwszego pierścienia, z boku, patrzy w górę na pierścień.
	player.global_position = race.site + Vector3(race.roof.size.x * 0.35, 0.2, race.roof.size.z * 0.35)
	_aim_at(player, race.checkpoints[0])
	await _physics_frames(2)
	_aim_at(player, race.checkpoints[0])
	await _shot(out_dir + "/shot_race.png")
	contracts.abandon()
	player.respawn()
	await _physics_frames(3)
	var elite_contract: Contract = contracts.create_contract(&"elite", player.global_position)
	contracts.accept(elite_contract)
	await _physics_frames(10)
	var target: Vector3 = contracts.get_objective_position()
	# Gracz na tym samym dachu, kilka metrów od elity (dron wisi nad dachem).
	var offset := Vector3(target.x - elite_contract.site.x, 0.0, target.z - elite_contract.site.z)
	var away: Vector3 = offset.normalized() if offset.length() > 0.5 else Vector3.RIGHT
	player.global_position = Vector3(target.x, elite_contract.site.y + 0.2, target.z) - away * 7.0
	player.velocity = Vector3.ZERO
	await _physics_frames(5)
	target = contracts.get_objective_position()
	_aim_at(player, target)
	await _physics_frames(3)
	_aim_at(player, target)
	await _shot(out_dir + "/shot_elite.png")
	contracts.abandon()
	Inventory.reset()
	get_tree().quit()


## Strażnik za niską osłoną: kuca, potem wychyla się do serii (gracz kilkanaście metrów dalej).
## Strzelba: widok z biodra na najbliższego strażnika, strzał śrutem i strzał w locie.
func _shotgun_shots(player: Player, out_dir: String) -> void:
	player.switch_weapon(2)
	await _physics_frames(30)
	var guard: GuardEnemy = _nearest_guard(player)
	if guard != null:
		_aim_at(player, guard.global_position + Vector3(0, 1.2, 0))
		await _physics_frames(2)
		await _shot(out_dir + "/shot_shotgun.png")
		Input.action_press(&"fire")
		await _physics_frames(2)
		Input.action_release(&"fire")
		await _physics_frames(1)
		await _shot(out_dir + "/shot_shotgun_fire.png")
	player.respawn()
	await _physics_frames(5)
	player.switch_weapon(0)
	await _physics_frames(30)


func _guard_cover_shots(city: GrayboxCity, player: Player, out_dir: String) -> void:
	if city.patrol_network == null:
		await city.patrol_network_ready
	var network: PatrolNetwork = city.patrol_network
	var guard: GuardEnemy = _nearest_guard(player)
	var space: PhysicsDirectSpaceState3D = city.get_world_3d().direct_space_state
	var spot: Array[Vector3] = []
	for id: int in network.point_count():
		if not spot.is_empty():
			break
		if network.is_link(id) or not network.has_cover(id):
			continue
		var p: Vector3 = network.get_point(id)
		for other: int in network.points_near(p, 16.0):
			var q: Vector3 = network.get_point(other)
			var d: float = Vector2(q.x - p.x, q.z - p.z).length()
			if network.is_link(other) or d < 11.0 or absf(q.y - p.y) > 0.5:
				continue
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.6,
					q + Vector3.UP * 1.6, 1)).is_empty():
				continue
			if network.cover_from(id, q - p) == PatrolNetwork.Cover.LOW:
				spot = [p, q]
				break
	if spot.is_empty() or guard == null:
		return
	player.health.max_health = 100000.0
	player.health.reset()
	guard.global_position = spot[0] + Vector3.UP * 0.05
	guard.set_network(network)
	var crouched: bool = false
	var peeked: bool = false
	for t: int in 60 * 12:
		player.global_position = spot[1] + Vector3.UP * 0.1
		player.velocity = Vector3.ZERO
		_aim_at(player, guard.global_position + Vector3.UP * 1.0)
		await get_tree().physics_frame
		if not crouched and guard.state == GuardEnemy.State.HIDE and guard.is_crouching():
			crouched = true
			await _shot(out_dir + "/shot_guard_hide.png")
		if not peeked and guard.state == GuardEnemy.State.PEEK and not guard.is_crouching() and (guard.get("_telegraph_left") as float) > 0.0:
			peeked = true
			await _shot(out_dir + "/shot_guard_peek.png")
		if crouched and peeked:
			break
	player.health.max_health = 100.0
	player.respawn()
	await _physics_frames(2)


## Telekineza (strażnik wisi przed graczem na fioletowej nici) i Bariera kinetyczna (złapane pociski).
func _psi_perk_shots(player: Player, out_dir: String) -> void:
	var guard: GuardEnemy = _nearest_guard(player)
	if guard == null:
		return
	var home: Transform3D = guard.global_transform
	Inventory.skills["psi_telekinesis"] = 2
	Inventory.skills["psi_barrier"] = 2
	var forward: Vector3 = -player.camera.global_basis.z
	forward = Vector3(forward.x, 0.0, forward.z).normalized()
	guard.global_position = player.global_position + forward * 6.0
	guard.look_at(Vector3(player.global_position.x, guard.global_position.y, player.global_position.z))
	await _physics_frames(3)
	_aim_at(player, guard.get_aim_point())
	player.psi.reset()
	player.psi.use(&"psi_telekinesis")
	for i: int in 40:
		await get_tree().physics_frame
	_aim_at(player, guard.get_aim_point() + Vector3.UP * 0.3)
	await _physics_frames(10)
	await _shot(out_dir + "/shot_psi_telekinesis.png")
	player.psi.reset()
	await _physics_frames(30)
	guard.set_physics_process(false)
	guard.global_position = player.global_position + forward * 8.0
	guard.look_at(Vector3(player.global_position.x, guard.global_position.y, player.global_position.z))
	guard.set("_player", player)
	_aim_at(player, guard.get_aim_point() + Vector3.UP * 0.4)
	player.psi.use(&"psi_barrier")
	await _physics_frames(2)
	for i: int in 7:
		guard.call(&"_shoot")
		await _physics_frames(2)
	await _frames(2)
	await _shot(out_dir + "/shot_psi_barrier.png")
	player.psi.reset()
	Inventory.skills.erase("psi_telekinesis")
	Inventory.skills.erase("psi_barrier")
	guard.global_transform = home
	guard.set_physics_process(true)
	await _physics_frames(10)


## Uderzenie z powietrza: pierścień fali w połowie rozchodzenia się, strażnik odrzucony.
func _ground_pound_shot(player: Player, out_dir: String) -> void:
	var guard: GuardEnemy = _nearest_guard(player)
	if guard == null:
		return
	var home: Transform3D = guard.global_transform
	var start: Transform3D = player.global_transform
	Inventory.skills["mob_ground_pound"] = 3
	var forward: Vector3 = -player.camera.global_basis.z
	forward = Vector3(forward.x, 0.0, forward.z).normalized()
	var ground: Vector3 = player.global_position
	guard.global_position = ground + forward * 4.0
	guard.look_at(Vector3(ground.x, guard.global_position.y, ground.z))
	guard.max_health = 100000.0
	await _physics_frames(3)
	player.global_position = ground + Vector3.UP * 6.0 - forward * 1.5
	player.velocity = Vector3.ZERO
	_aim_at(player, ground + forward * 4.0)
	var landed: Array[bool] = [false]
	var on_pound := func(_height: float, _hits: int) -> void:
		landed[0] = true
		get_tree().paused = true
	player.ground_pounded.connect(on_pound)
	await _physics_frames(1)
	Input.action_press(&"crouch")
	for i: int in 120:
		await get_tree().physics_frame
		if landed[0]:
			break
	Input.action_release(&"crouch")
	player.ground_pounded.disconnect(on_pound)
	_aim_at(player, guard.global_position + Vector3.UP * 0.4)
	for child: Node in player.get_parent().get_children():
		var ring := child as MeshInstance3D
		if ring != null and ring.mesh is TorusMesh:
			ring.scale = Vector3(5.0, 1.0, 5.0)
			((ring.mesh as TorusMesh).material as StandardMaterial3D).albedo_color.a = 0.7
	await _frames(2)
	await _shot(out_dir + "/shot_ground_pound.png")
	get_tree().paused = false
	Inventory.skills.erase("mob_ground_pound")
	await _physics_frames(60)
	guard.global_transform = home
	player.global_transform = start
	player.velocity = Vector3.ZERO
	await _physics_frames(10)


## Próg III: rzucona katana w locie do strażnika i Martwe oko w powietrzu (winieta, napis).
func _tier3_shots(player: Player, out_dir: String) -> void:
	var guard: GuardEnemy = _nearest_guard(player)
	if guard == null:
		return
	var home: Transform3D = guard.global_transform
	var start: Transform3D = player.global_transform
	var forward: Vector3 = -player.camera.global_basis.z
	forward = Vector3(forward.x, 0.0, forward.z).normalized()
	guard.global_position = player.global_position + forward * 9.0
	guard.look_at(Vector3(player.global_position.x, guard.global_position.y, player.global_position.z))
	await _physics_frames(3)
	guard.set_physics_process(false)
	Inventory.skills["melee_throw"] = 3
	player.switch_weapon(1)
	await _physics_frames(20)
	_aim_at(player, guard.get_aim_point() + Vector3.UP * 0.2)
	await _physics_frames(1)
	player.katana.call(&"_throw")
	for i: int in 4:
		await get_tree().physics_frame
	get_tree().paused = true
	await _frames(2)
	await _shot(out_dir + "/shot_katana_throw.png")
	get_tree().paused = false
	player.katana.get_thrown_blade().recall()
	for i: int in 120:
		if not player.katana.is_thrown():
			break
		await get_tree().physics_frame
	Inventory.skills.erase("melee_throw")

	Inventory.skills["gun_dead_eye"] = 3
	player.switch_weapon(0)
	await _physics_frames(20)
	player.global_position = start.origin + Vector3.UP * 4.0
	player.velocity = Vector3(0, 4, 0)
	_aim_at(player, guard.get_aim_point())
	Input.action_press(&"aim")
	for i: int in 60:
		await get_tree().physics_frame
		if player.get_dead_eye_strength() >= 1.0:
			break
	# HUD rysuje się raz na klatkę obrazu (przy 1 FPS rzadziej niż fizyka): jeszcze 2 klatki przed pauzą.
	await _frames(2)
	get_tree().paused = true
	await _frames(1)
	await _shot(out_dir + "/shot_dead_eye.png")
	get_tree().paused = false
	Input.action_release(&"aim")
	Inventory.skills.erase("gun_dead_eye")
	await _physics_frames(30)
	guard.global_transform = home
	guard.set_physics_process(true)
	player.global_transform = start
	player.velocity = Vector3.ZERO
	await _physics_frames(10)


## Psionika progu III: czarna dziura z dwoma strażnikami w środku, przejęta wieżyczka strzelająca
## do strażnika i chodzenie po ścianie hali (winieta, przechył, licznik).
func _psi_tier3_shots(player: Player, out_dir: String) -> void:
	var guards: Array[GuardEnemy] = []
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var candidate := node as GuardEnemy
		if candidate != null:
			guards.append(candidate)
	if guards.size() < 2:
		return
	var origin: Vector3 = player.global_position
	guards.sort_custom(func(a: GuardEnemy, b: GuardEnemy) -> bool:
		return a.global_position.distance_to(origin) < b.global_position.distance_to(origin))
	var pair: Array[GuardEnemy] = [guards[0], guards[1]]
	var homes: Array[Transform3D] = [pair[0].global_transform, pair[1].global_transform]
	var start: Transform3D = player.global_transform
	# Odwrócony widok: w głąb hali (przed graczem na starcie jest wąska brama).
	var forward: Vector3 = player.camera.global_basis.z
	forward = Vector3(forward.x, 0.0, forward.z).normalized()
	player.set_view_angles(atan2(-forward.x, -forward.z), 0.0)
	var side: Vector3 = forward.cross(Vector3.UP)
	var center: Vector3 = origin + forward * 8.0
	for i: int in 2:
		pair[i].global_position = center + side * (2.2 if i == 0 else -1.8) + forward * (0.5 if i == 0 else -0.5)
		pair[i].max_health = 100000.0
	await _physics_frames(3)
	Inventory.skills["psi_black_hole"] = 2
	Inventory.skills["psi_hijack"] = 2
	Inventory.skills["psi_gravity_walk"] = 2
	Inventory.ability_slots = ["psi_black_hole", "psi_hijack"]
	player.psi.reset()
	_aim_at(player, center + Vector3.UP * 2.0)
	player.psi.use(&"psi_black_hole")
	var hole: PsiBlackHole = player.psi.get_black_hole()
	if hole != null:
		hole.global_position = center + Vector3.UP * PsiAbilities.BLACK_HOLE_HEIGHT
		_aim_at(player, center + Vector3.UP * 2.0)
		await _physics_frames(70)
		await _frames(2)
		get_tree().paused = true
		await _frames(1)
		await _shot(out_dir + "/shot_psi_black_hole.png")
		get_tree().paused = false
		hole.queue_free()
	await _physics_frames(80)

	# Przejęta wieżyczka obok strażnika.
	var turret := (load("res://scenes/enemies/turret.tscn") as PackedScene).instantiate() as TurretEnemy
	turret.respawn_time = 0.0
	player.get_parent().add_child(turret)
	turret.global_position = origin + forward * 7.0 - side * 2.5
	pair[0].global_position = origin + forward * 12.0 + side * 3.0
	pair[0].look_at(Vector3(turret.global_position.x, pair[0].global_position.y, turret.global_position.z))
	pair[1].global_position = homes[1].origin
	await _physics_frames(3)
	pair[0].set_physics_process(false)
	player.psi.reset()
	_aim_at(player, turret.get_aim_point())
	player.psi.use(&"psi_hijack")
	_aim_at(player, (turret.get_aim_point() + pair[0].get_aim_point()) * 0.5 + Vector3.DOWN * 0.3)
	var firing: bool = false
	for i: int in 240:
		await get_tree().physics_frame
		if (turret.get("_burst_left") as int) > 0 and (turret.get("_shot_timer") as float) > turret.shot_interval * 0.6:
			firing = true
			break
	await _frames(2)
	get_tree().paused = true
	await _frames(1)
	await _shot(out_dir + "/shot_psi_hijack.png")
	get_tree().paused = false
	print("hijack shot firing=", firing)
	turret.queue_free()
	for i: int in 2:
		pair[i].global_transform = homes[i]
		pair[i].set_physics_process(true)
	await _physics_frames(10)

	# Chodzenie po ścianie: najbliższa ściana hali.
	player.global_transform = start
	player.velocity = Vector3.ZERO
	await _physics_frames(5)
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var chest: Vector3 = player.global_position + Vector3.UP * 1.0
	var best: Dictionary = {}
	for k: int in 8:
		var dir: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 8.0)
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, chest + dir * 30.0, 1,
				[player.get_rid()]))
		if not hit.is_empty() and absf((hit["normal"] as Vector3).y) < 0.2 and (best.is_empty()
				or chest.distance_to(hit["position"] as Vector3) < chest.distance_to(best["position"] as Vector3)):
			best = hit
	if not best.is_empty():
		var normal: Vector3 = best["normal"] as Vector3
		var foot: Vector3 = best["position"] as Vector3
		player.global_position = Vector3(foot.x, player.global_position.y, foot.z) + normal * 0.6
		var to_wall: Vector3 = -normal
		player.set_view_angles(atan2(-to_wall.x, -to_wall.z), 0.0)
		await _physics_frames(2)
		player.psi.use(&"psi_gravity_walk")
		Input.action_press(&"move_forward")
		await _physics_frames(40)
		Input.action_release(&"move_forward")
		# Widok wzdłuż ściany, lekko w dół: podłoga hali przechylona pod nogami.
		var along: Vector3 = normal.cross(Vector3.UP)
		player.set_view_angles(atan2(-along.x, -along.z), deg_to_rad(-25.0))
		await _physics_frames(30)
		await _frames(2)
		get_tree().paused = true
		await _frames(1)
		await _shot(out_dir + "/shot_psi_gravity_walk.png")
		get_tree().paused = false
		print("wall walking=", player.is_wall_walking())
	player.psi.reset()
	for id: String in ["psi_black_hole", "psi_hijack", "psi_gravity_walk"]:
		Inventory.skills.erase(id)
	Inventory.ability_slots = ["", ""]
	player.global_transform = start
	player.velocity = Vector3.ZERO
	await _physics_frames(20)


## Mobilność progu III: strażnik ściągany linką (w locie do gracza) i jazda na dronie (linka napięta, licznik).
func _mobility_tier3_shots(player: Player, out_dir: String) -> void:
	var guard: GuardEnemy = _nearest_guard(player)
	var drone: DroneEnemy = _nearest_drone(player)
	if guard == null or drone == null:
		return
	var guard_home: Transform3D = guard.global_transform
	var drone_home: Transform3D = drone.global_transform
	var start: Transform3D = player.global_transform
	var origin: Vector3 = player.global_position
	# W głąb hali (przed graczem na starcie jest wąska brama).
	var forward: Vector3 = player.camera.global_basis.z
	forward = Vector3(forward.x, 0.0, forward.z).normalized()
	player.set_view_angles(atan2(-forward.x, -forward.z), 0.0)
	Inventory.skills["mob_hook_pull"] = 2
	Inventory.skills["mob_ride"] = 2
	guard.global_position = origin + forward * 14.0
	guard.look_at(Vector3(origin.x, guard.global_position.y, origin.z))
	guard.max_health = 100000.0
	await _physics_frames(3)
	_aim_hook(player, player.hook_left, guard.get_aim_point())
	await _physics_frames(2)
	Input.action_press(&"grapple_left")
	for i: int in 40:
		await get_tree().physics_frame
		var pulled: Enemy = player.hook_combat.get_pulled()
		if pulled != null and pulled.global_position.distance_to(origin) < 8.5:
			break
	_aim_at(player, guard.get_aim_point() + Vector3.DOWN * 0.2)
	await _frames(2)
	get_tree().paused = true
	await _frames(1)
	await _shot(out_dir + "/shot_hook_pull.png")
	get_tree().paused = false
	Input.action_release(&"grapple_left")
	await _physics_frames(60)
	guard.global_transform = guard_home

	# Jazda na dronie: dron w hali nad graczem.
	player.global_transform = start
	player.velocity = Vector3.ZERO
	player.set_view_angles(atan2(-forward.x, -forward.z), 0.0)
	drone.global_position = origin + forward * 9.0 + Vector3.UP * 6.0
	await _physics_frames(3)
	_aim_hook(player, player.hook_left, drone.get_aim_point())
	await _physics_frames(1)
	Input.action_press(&"grapple_left")
	await _physics_frames(22)
	_aim_at(player, drone.get_aim_point() + Vector3.DOWN * 0.5)
	await _frames(2)
	get_tree().paused = true
	await _frames(1)
	await _shot(out_dir + "/shot_ride_drone.png")
	get_tree().paused = false
	Input.action_release(&"grapple_left")
	await _physics_frames(5)
	player.hook_combat.reset()
	Inventory.skills.erase("mob_hook_pull")
	Inventory.skills.erase("mob_ride")
	drone.global_transform = drone_home
	player.global_transform = start
	player.velocity = Vector3.ZERO
	await _physics_frames(30)


## Ultimate: Znakowanie celów (znaczniki na dwóch strażnikach w hali) i Meteor (celowanie nad dachem bazy).
func _ultimate_shots(level: GrayboxCity, player: Player, out_dir: String) -> void:
	var ult: Ultimate = player.ultimate
	var start: Transform3D = player.global_transform
	var origin: Vector3 = player.global_position
	var was_in_base: bool = Inventory.in_base
	var forward: Vector3 = player.camera.global_basis.z
	forward = Vector3(forward.x, 0.0, forward.z).normalized()
	var side: Vector3 = forward.cross(Vector3.UP)
	var guard_scene: PackedScene = load("res://scenes/enemies/guard.tscn") as PackedScene
	var guards: Array[GuardEnemy] = []
	for offset: Vector3 in [forward * 8.0 + side * 1.8, forward * 10.0 - side * 1.0]:
		var guard := guard_scene.instantiate() as GuardEnemy
		guard.respawn_time = 0.0
		guard.max_health = 100000.0
		level.add_child(guard)
		guard.global_position = origin + offset
		guard.look_at(Vector3(origin.x, guard.global_position.y, origin.z))
		guard.set_physics_process(false)
		guards.append(guard)
	player.set_view_angles(atan2(-forward.x, -forward.z), 0.0)
	Inventory.skills[String(Ultimate.MARK)] = 2
	Inventory.ultimate = String(Ultimate.MARK)
	Inventory.ultimate_charge = Inventory.get_ultimate_data().charge_max
	Inventory.in_base = false
	await _physics_frames(5)
	Input.action_press(&"ultimate")
	await _physics_frames(8)
	_aim_at(player, guards[0].get_part(&"head").global_position)
	await _physics_frames(2)
	_aim_at(player, guards[1].get_part(&"torso").global_position)
	await _physics_frames(2)
	Input.action_press(&"fire")
	await _physics_frames(2)
	Input.action_release(&"fire")
	_aim_at(player, guards[1].get_part(&"arm_l").global_position)
	await _physics_frames(2)
	_aim_at(player, (guards[0].get_aim_point() + guards[1].get_aim_point()) * 0.5 + Vector3.UP * 0.3)
	await _frames(3)
	get_tree().paused = true
	await _frames(1)
	await _shot(out_dir + "/shot_ult_marking.png")
	get_tree().paused = false
	Input.action_release(&"ultimate")
	await _physics_frames(30)
	for guard: GuardEnemy in guards:
		guard.queue_free()

	# Meteor: wybicie nad dachem bazy, celowanie w dach.
	Inventory.skills[String(Ultimate.METEOR)] = 1
	Inventory.ultimate = String(Ultimate.METEOR)
	Inventory.ultimate_charge = Inventory.get_ultimate_data().charge_max
	var roof: Vector3 = level.get_base_roof_point()
	player.global_position = roof + Vector3.UP * 0.2
	player.velocity = Vector3.ZERO
	await _physics_frames(5)
	Inventory.in_base = false
	ult.use()
	await _physics_frames(50)
	_aim_at(player, roof + forward * 7.0 + side * 3.0)
	await _physics_frames(10)
	await _frames(3)
	get_tree().paused = true
	await _frames(1)
	await _shot(out_dir + "/shot_ult_meteor.png")
	get_tree().paused = false
	ult.reset()
	Inventory.skills.erase(String(Ultimate.MARK))
	Inventory.skills.erase(String(Ultimate.METEOR))
	Inventory.ultimate = ""
	Inventory.ultimate_charge = 0.0
	Inventory.in_base = was_in_base
	player.global_transform = start
	player.velocity = Vector3.ZERO
	await _physics_frames(30)


## Linka `hook` celuje w punkt (patrzy o `aim_angle_deg` w bok od środka ekranu, więc kilka poprawek widoku).
func _aim_hook(player: Player, hook: GrappleHook, point: Vector3) -> void:
	var want: Vector3 = (point - player.camera.global_position).normalized()
	var yaw: float = atan2(-want.x, -want.z)
	var pitch: float = asin(want.y)
	for i: int in 8:
		player.set_view_angles(yaw, pitch)
		var dir: Vector3 = hook.get_aim_direction()
		yaw += wrapf(atan2(-want.x, -want.z) - atan2(-dir.x, -dir.z), -PI, PI)
		pitch += asin(want.y) - asin(dir.y)
	player.set_view_angles(yaw, pitch)


## Ładowany cios i Egzekucja: katana w trakcie ładowania, ledwo żywy strażnik oznaczony krzyżykiem.
func _melee_perk_shot(player: Player, out_dir: String) -> void:
	var guard: GuardEnemy = _nearest_guard(player)
	if guard == null:
		return
	var home: Transform3D = guard.global_transform
	Inventory.skills["melee_charged"] = 3
	Inventory.skills["melee_execute"] = 1
	player.switch_weapon(1)
	await _physics_frames(20)
	var forward: Vector3 = -player.camera.global_basis.z
	forward = Vector3(forward.x, 0.0, forward.z).normalized()
	# Kliknięcie (cięcie w powietrze), dalsze trzymanie ładuje cios; strażnik staje przed graczem potem.
	Input.action_press(&"fire")
	for i: int in 240:
		await get_tree().physics_frame
		if player.katana.get_charge_ratio() >= 0.3:
			break
	guard.set_physics_process(false)
	guard.global_position = player.global_position + forward * 5.5
	guard.look_at(Vector3(player.global_position.x, guard.global_position.y, player.global_position.z))
	var health := guard.get("_health") as HealthComponent
	health.health = health.max_health * 0.1
	_aim_at(player, guard.global_position + Vector3.UP * 1.0)
	for i: int in 240:
		await get_tree().physics_frame
		if player.katana.get_charge_ratio() >= 0.75:
			break
	await _shot(out_dir + "/shot_charged_execute.png")
	player.katana.call(&"_cancel_charge")
	Input.action_release(&"fire")
	await _physics_frames(5)
	Inventory.skills.erase("melee_charged")
	Inventory.skills.erase("melee_execute")
	health.health = health.max_health
	guard.global_transform = home
	guard.set_physics_process(true)
	player.switch_weapon(0)
	await _physics_frames(10)


## Analiza słabych punktów: strażnik w hali bazy z odstrzelonym ramieniem i żarzącym się wnętrzem.
func _weak_point_shot(player: Player, out_dir: String) -> void:
	var guard: GuardEnemy = _nearest_guard(player)
	if guard == null:
		return
	var home: Transform3D = guard.global_transform
	Inventory.skills["gun_weak_points"] = 2
	var forward: Vector3 = -player.camera.global_basis.z
	forward = Vector3(forward.x, 0.0, forward.z).normalized()
	guard.set_physics_process(false)
	guard.global_position = player.global_position + forward * 4.0
	guard.look_at(Vector3(player.global_position.x, guard.global_position.y, player.global_position.z))
	await _physics_frames(2)
	var arm: EnemyPart = guard.get_part(&"arm_r")
	arm.apply_hit(1.0, arm.global_position, -forward, forward, 1.0, 1000.0)
	await _physics_frames(90)
	_aim_at(player, guard.global_position + Vector3.UP * 1.1)
	await _frames(3)
	await _shot(out_dir + "/shot_weak_point.png")
	Inventory.skills.erase("gun_weak_points")
	guard.global_transform = home
	guard.set_physics_process(true)
	await _physics_frames(2)


## Wieżyczka celująca laserem i pies w skoku (gracz obok, nieśmiertelny na czas zdjęć).
func _turret_hound_shots(city: GrayboxCity, player: Player, out_dir: String) -> void:
	var network: PatrolNetwork = city.patrol_network
	player.health.max_health = 100000.0
	player.health.reset()
	var turret: TurretEnemy = null
	var hound: HoundEnemy = null
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		if node is TurretEnemy and turret == null:
			turret = node as TurretEnemy
		elif node is HoundEnemy and hound == null:
			hound = node as HoundEnemy
	if turret != null:
		var stand: int = network.nearest(turret.global_position + Vector3(0, 0, 0), 12.0, 1.0)
		var best: Vector3 = Vector3.INF
		for id: int in network.points_near(turret.global_position, 12.0):
			var p: Vector3 = network.get_point(id)
			var d: float = Vector2(p.x - turret.global_position.x, p.z - turret.global_position.z).length()
			if absf(p.y - turret.global_position.y) < 0.5 and d > 6.0 and d < 10.0:
				best = p
				break
		if stand >= 0 and best.is_finite():
			for t: int in 60 * 8:
				player.global_position = best + Vector3.UP * 0.1
				player.velocity = Vector3.ZERO
				_aim_at(player, turret.get_aim_point())
				await get_tree().physics_frame
				if (turret.get("_telegraph_left") as float) > turret.telegraph_time * 0.4:
					await _shot(out_dir + "/shot_turret.png")
					break
	if hound != null:
		var spot: Vector3 = Vector3.INF
		for id: int in network.points_near(hound.global_position, 10.0):
			var p: Vector3 = network.get_point(id)
			if absf(p.y - hound.global_position.y) < 0.3 and p.distance_to(hound.global_position) > 7.0:
				spot = p
				break
		if spot.is_finite():
			for t: int in 60 * 8:
				player.global_position = spot + Vector3.UP * 0.1
				player.velocity = Vector3.ZERO
				_aim_at(player, hound.get_aim_point())
				await get_tree().physics_frame
				if hound.state == HoundEnemy.State.LEAP and hound.get("_state_time") as float > 0.12:
					await _shot(out_dir + "/shot_hound.png")
					break
	player.health.max_health = 100.0
	player.respawn()
	await _physics_frames(2)


## Ciężki mech: ładowanie rakiet (kręgi na ziemi) i salwa w locie; pasek zdrowia na HUD.
## Kryjówka ruchu oporu: zamknięta (wymagania), otwarta i zakładka RUCH OPORU w oknie bazy.
func _safehouse_shots(city: GrayboxCity, player: Player, out_dir: String) -> void:
	if city.patrol_network == null:
		await city.patrol_network_ready
	var houses: Array[Safehouse] = Safehouse.find_all(get_tree())
	if houses.is_empty():
		return
	var house: Safehouse = houses[0]
	Inventory.stash_credits = 420
	Inventory.stash_keycards = 1
	Inventory.add_influence(95)
	player.global_transform = house.get_spawn_transform()
	player.velocity = Vector3.ZERO
	await _physics_frames(4)
	_aim_at(player, house.terminal_point + Vector3.UP * 1.0)
	await _physics_frames(6)
	await _shot(out_dir + "/shot_safehouse_locked.png")
	house.try_unlock()
	await _physics_frames(20)
	await _shot(out_dir + "/shot_safehouse.png")
	var workshop := city.get_node("%Workshop") as Control
	Inventory.stash_credits = 880
	Inventory.buy_project(&"informants")
	workshop.call("open")
	workshop.call("_select_kind", &"resistance")
	await _frames(4)
	await _shot(out_dir + "/shot_resistance.png")
	workshop.call("close")
	Inventory.reset()
	player.respawn()
	await _physics_frames(4)


func _mech_shots(city: GrayboxCity, player: Player, out_dir: String) -> void:
	var mech: MechEnemy = null
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		if node is MechEnemy:
			mech = node as MechEnemy
			break
	if mech == null:
		return
	var network: PatrolNetwork = city.patrol_network
	mech.set_physics_process(false)
	var spot: Vector3 = Vector3.INF
	for id: int in network.points_near(mech.global_position, 18.0):
		var p: Vector3 = network.get_point(id)
		var to: Vector3 = p - mech.global_position
		var d: float = Vector2(to.x, to.z).length()
		if absf(to.y) < 0.4 and d > 11.0 and d < 15.0:
			spot = p
			break
	if not spot.is_finite():
		mech.set_physics_process(true)
		return
	# Mech przodem do gracza (zrzut z frontu).
	mech.rotation.y = atan2(-(spot.x - mech.global_position.x), -(spot.z - mech.global_position.z))
	player.health.max_health = 100000.0
	player.health.reset()
	player.global_position = spot + Vector3.UP * 0.1
	mech.set_physics_process(true)
	mech.alert()
	mech.set("_rocket_timer", 1.5)
	var charged: bool = false
	for t: int in 60 * 15:
		player.global_position = spot + Vector3.UP * 0.1
		player.velocity = Vector3.ZERO
		_aim_at(player, mech.get_aim_point().lerp(spot, 0.3) + Vector3.UP * 0.4)
		await get_tree().physics_frame
		if not charged and mech.is_charging_rockets() \
				and (mech.get("_rocket_charge") as float) < mech.rocket_charge_time * 0.45:
			charged = true
			await _shot(out_dir + "/shot_mech_rockets.png")
			await _physics_frames(1)
		elif charged and not mech.is_charging_rockets():
			await _physics_frames(20)
			await _shot(out_dir + "/shot_mech.png")
			break
	# Tarcza energetyczna przejmuje trafienie: cyjanowy pasek i błysk na brzegach ekranu.
	mech.set_physics_process(false)
	player.health.max_health = 100.0
	player.health.reset()
	player.take_damage(30.0, mech.global_position)
	await _physics_frames(3)
	await _shot(out_dir + "/shot_shield_hit.png")
	mech.set_physics_process(true)
	player.health.max_health = 100.0
	player.respawn()
	await _physics_frames(2)


## Skrzynka z łupem po śmierci (czerwony słup i znacznik „TWÓJ ŁUP”) oraz znacznik bazy na HUD.
func _death_cache_shot(city: GrayboxCity, player: Player, out_dir: String) -> void:
	var base: Vector3 = player.global_position
	var best: AABB
	var best_dist: float = INF
	for roof: AABB in city.get_roofs():
		var center: Vector3 = roof.get_center()
		var dist: float = Vector2(center.x - base.x, center.z - base.z).length()
		if roof.size.x > 14.0 and roof.size.z > 14.0 and not city.in_safe_zone(center) and dist < best_dist:
			best = roof
			best_dist = dist
	if best_dist == INF:
		return
	var spot := Vector3(best.get_center().x, best.end.y + 0.2, best.get_center().z)
	player.global_position = spot
	player.velocity = Vector3.ZERO
	await _physics_frames(20)
	Inventory.add_scrap(14)
	Inventory.add_mod(ModGenerator.roll(RandomNumberGenerator.new(), Inventory.get_catalog()))
	player.health.take_damage(100000.0)
	await _physics_frames(3)
	var cache: LootCache = LootCache.find(get_tree())
	if cache == null:
		return
	var away: Vector3 = (base - cache.global_position) * Vector3(1, 0, 1)
	var offset: Vector3 = away.normalized() * 6.0 if away.length() > 1.0 else Vector3(6, 0, 0)
	player.health.max_health = 100000.0
	player.health.reset()
	for i: int in 20:
		player.global_position = cache.global_position + offset + Vector3.UP * 0.1
		player.velocity = Vector3.ZERO
		_aim_at(player, cache.global_position + Vector3.UP * 0.3 - offset.normalized().cross(Vector3.UP) * 3.0)
		await _physics_frames(1)
	await _frames(2)
	await _shot(out_dir + "/shot_death_cache.png")
	cache.queue_free()
	player.health.max_health = 100.0
	player.respawn()
	await _physics_frames(2)


## Strażnik w pomieszczeniu wieży: gracz w tym samym pomieszczeniu, strażnik chowa się i wychyla.
func _interior_guard_shot(city: GrayboxCity, player: Player, out_dir: String) -> void:
	var network: PatrolNetwork = city.patrol_network
	var space: PhysicsDirectSpaceState3D = city.get_world_3d().direct_space_state
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var guard := node as GuardEnemy
		if guard == null or guard.patrol_zone.size == Vector3.ZERO:
			continue
		var eye: Vector3 = guard.global_position + Vector3.UP * 1.6
		var spot: Vector3 = Vector3.INF
		for id: int in network.points_near(guard.global_position, 16.0):
			var p: Vector3 = network.get_point(id)
			if not guard.patrol_zone.has_point(p + Vector3.UP * 0.2) or p.distance_to(guard.global_position) < 9.0:
				continue
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.6, eye, 1)).is_empty():
				spot = p
				break
		if not spot.is_finite():
			continue
		player.health.max_health = 100000.0
		player.health.reset()
		var taken: bool = false
		for t: int in 60 * 10:
			player.global_position = spot + Vector3.UP * 0.1
			player.velocity = Vector3.ZERO
			_aim_at(player, guard.global_position + Vector3.UP * 1.0)
			await get_tree().physics_frame
			if guard.state == GuardEnemy.State.PEEK and (guard.get("_telegraph_left") as float) > 0.0:
				await _shot(out_dir + "/shot_interior_guard.png")
				taken = true
				break
		if not taken:
			await _shot(out_dir + "/shot_interior_guard.png")
		player.health.max_health = 100.0
		player.respawn()
		await _physics_frames(2)
		return


func _nearest_guard(player: Player) -> GuardEnemy:
	var best: GuardEnemy = null
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var guard := node as GuardEnemy
		if guard == null:
			continue
		if best == null or guard.global_position.distance_to(player.global_position) \
				< best.global_position.distance_to(player.global_position):
			best = guard
	return best


func _nearest_drone(player: Player) -> DroneEnemy:
	var best: DroneEnemy = null
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var drone := node as DroneEnemy
		if drone == null:
			continue
		if best == null or drone.global_position.distance_to(player.global_position) \
				< best.global_position.distance_to(player.global_position):
			best = drone
	return best


func _aim_at(player: Player, point: Vector3) -> void:
	var dir: Vector3 = point - player.camera.global_position
	player.set_view_angles(atan2(-dir.x, -dir.z), atan2(dir.y, Vector2(dir.x, dir.z).length()))


func _physics_frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	image.save_png(path)
	print("saved ", path)
