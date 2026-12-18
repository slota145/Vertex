class_name LootDropper
extends Node
## Wyrzuca łup z zabitych wrogów (nasłuchuje `EventBus.enemy_killed`) i zostawia skrzynkę z łupem
## zgubionym przy śmierci gracza (`Inventory.carried_dropped` → `LootCache`, stara skrzynka znika).

const GROUP: StringName = &"loot_dropper"

@export var table: LootTable
@export var random_seed: int = 0

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group(GROUP)
	if table == null:
		table = load("res://resources/loot_tables/guard_loot.tres") as LootTable
	if random_seed != 0:
		_rng.seed = random_seed
	else:
		_rng.randomize()
	EventBus.enemy_killed.connect(_on_enemy_killed)
	Inventory.carried_dropped.connect(_on_carried_dropped)


static func find(tree: SceneTree) -> LootDropper:
	return tree.get_first_node_in_group(GROUP) as LootDropper


func drop_at(position: Vector3, source: LootTable = null) -> void:
	var catalog: LootCatalog = Inventory.get_catalog()
	var used: LootTable = source if source != null else table
	if _rng.randf() < used.mod_chance:
		_spawn(position, _roll_mod(catalog, used), 0)
		if _rng.randf() < used.extra_mod_chance:
			_spawn(position, _roll_mod(catalog, used), 0)
	var scrap: int = _rng.randi_range(used.scrap_min, used.scrap_max)
	# Złom w kilku kawałkach, żeby ładnie się rozsypał.
	var pieces: int = clampi(scrap / 2, 1, 4)
	for i: int in pieces:
		var amount: int = scrap / pieces + (1 if i < scrap % pieces else 0)
		_spawn(position, null, amount)
	# Amunicja losowana na końcu, żeby nie zmieniać wcześniejszych losowań.
	if _rng.randf() < used.ammo_chance:
		_spawn(position, null, 0, _rng.randi_range(used.ammo_min, used.ammo_max))
	# Przepustka po amunicji (stoły bez przepustek nie losują nic więcej).
	if used.keycard_chance > 0.0 and _rng.randf() < used.keycard_chance:
		_spawn(position, null, 0, 0, 1)
	# Naboje do strzelby na samym końcu (stoły bez nich nie losują nic więcej).
	if used.shell_chance > 0.0 and _rng.randf() < used.shell_chance:
		_spawn(position, null, 0, 0, 0, _rng.randi_range(used.shell_min, used.shell_max))
	# Naboje do SR-9 jeszcze później (stoły bez nich nie losują nic więcej).
	if used.sniper_chance > 0.0 and _rng.randf() < used.sniper_chance:
		_spawn(position, null, 0, 0, 0, 0, _rng.randi_range(used.sniper_min, used.sniper_max))


func _roll_mod(catalog: LootCatalog, used: LootTable) -> ModItem:
	# Moduły tylko do posiadanych broni (BR-4/DM-5/SR-9 dopiero po zakupie).
	if used.min_rarity == &"":
		return ModGenerator.roll(_rng, catalog, &"", &"", null, Inventory.get_loot_kinds())
	var rarity: RarityData = ModGenerator.roll_rarity_at_least(_rng, catalog, used.min_rarity)
	return ModGenerator.roll(_rng, catalog, &"", &"", rarity, Inventory.get_loot_kinds())


func _on_enemy_killed(enemy: Node3D, _killer: Node) -> void:
	var machine := enemy as Enemy
	if machine != null:
		drop_at(machine.get_aim_point(), machine.loot_table)
	else:
		drop_at(enemy.global_position + Vector3(0, 1.2, 0))


func _on_carried_dropped(mods: Array[ModItem], scrap: int, credits: int, keycards: int) -> void:
	var old: LootCache = LootCache.find(get_tree())
	if old != null:
		old.remove_from_group(LootCache.GROUP)
		old.queue_free()
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return
	var cache := LootCache.new()
	cache.mods = mods
	cache.scrap = scrap
	cache.credits = credits
	cache.keycards = keycards
	get_parent().add_child(cache)
	cache.global_position = player.get_safe_position()


func _spawn(position: Vector3, mod: ModItem, scrap: int, ammo: int = 0, keycards: int = 0,
		shells: int = 0, sniper_rounds: int = 0) -> void:
	var pickup := LootPickup.new()
	pickup.mod = mod
	pickup.scrap = scrap
	pickup.ammo = ammo
	pickup.keycards = keycards
	pickup.shells = shells
	pickup.sniper_rounds = sniper_rounds
	var parent: Node = get_parent()
	parent.add_child(pickup)
	pickup.global_position = position + Vector3(_rng.randf_range(-0.3, 0.3), 0.0, _rng.randf_range(-0.3, 0.3))
	pickup.linear_velocity = Vector3(_rng.randf_range(-2.5, 2.5), _rng.randf_range(3.0, 5.5), _rng.randf_range(-2.5, 2.5))
