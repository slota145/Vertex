class_name ContractGenerator
extends RefCounted
## Losowanie zleceń: wybór typu, dachu w zasięgu, nagrody i trasy wyścigu. Czysty kod (łatwy do testów).


## Losuje zlecenie. `kind` puste = losowy typ. `roofs` to budynki, na których może być cel.
## `rarity_bonus` podnosi minimalną rzadkość nagrody o tyle stopni (sieć informatorów).
static func make(rng: RandomNumberGenerator, types: Array[ContractTypeData], roofs: Array[AABB], origin: Vector3,
		catalog: LootCatalog, kind: StringName = &"", rarity_bonus: int = 0) -> Contract:
	var pool: Array[ContractTypeData] = []
	for type: ContractTypeData in types:
		if kind == &"" or type.kind == kind:
			pool.append(type)
	if pool.is_empty() or roofs.is_empty():
		return null
	var contract := Contract.new()
	contract.type = pool[rng.randi() % pool.size()]
	contract.roof = pick_roof(rng, roofs, origin, contract.type.min_distance, contract.type.max_distance)
	contract.site = top_center(contract.roof)
	var min_rarity: StringName = contract.type.reward_min_rarity
	if rarity_bonus > 0:
		var index: int = catalog.rarities.find(catalog.get_rarity(min_rarity))
		min_rarity = catalog.rarities[mini(index + rarity_bonus, catalog.rarities.size() - 1)].id
	contract.reward_rarity = ModGenerator.roll_rarity_at_least(rng, catalog, min_rarity)
	contract.reward_scrap = rng.randi_range(contract.type.reward_scrap_min, contract.type.reward_scrap_max)
	contract.reward_credits = rng.randi_range(contract.type.reward_credits_min, contract.type.reward_credits_max)
	contract.reward_keycards = contract.type.reward_keycards
	if contract.type.kind == &"race":
		_build_race(rng, contract, roofs)
	return contract


## Losowy dach w pierścieniu odległości; gdy żadnego nie ma, najbliższy temu pierścieniowi.
static func pick_roof(rng: RandomNumberGenerator, roofs: Array[AABB], origin: Vector3, min_distance: float,
		max_distance: float) -> AABB:
	var inside: Array[AABB] = []
	var best: AABB = roofs[0]
	var best_error: float = INF
	for roof: AABB in roofs:
		var dist: float = _flat_distance(top_center(roof), origin)
		if dist >= min_distance and dist <= max_distance:
			inside.append(roof)
		var error: float = maxf(min_distance - dist, dist - max_distance)
		if error < best_error:
			best_error = error
			best = roof
	return inside[rng.randi() % inside.size()] if not inside.is_empty() else best


static func top_center(roof: AABB) -> Vector3:
	var center: Vector3 = roof.get_center()
	return Vector3(center.x, roof.end.y, center.z)


## Trasa wyścigu: od dachu startowego kolejne punkty w powietrzu nad sąsiednimi dachami.
static func _build_race(rng: RandomNumberGenerator, contract: Contract, roofs: Array[AABB]) -> void:
	var type: ContractTypeData = contract.type
	var used: Array[AABB] = [contract.roof]
	var current: Vector3 = contract.site + Vector3.UP * 6.0
	contract.checkpoints = [current]
	var length: float = 0.0
	for i: int in type.checkpoint_count - 1:
		var candidates: Array[AABB] = []
		for roof: AABB in roofs:
			var dist: float = _flat_distance(top_center(roof), current)
			if not used.has(roof) and dist >= type.checkpoint_min_step and dist <= type.checkpoint_max_step:
				candidates.append(roof)
		if candidates.is_empty():
			for roof: AABB in roofs:
				if not used.has(roof):
					candidates.append(roof)
		if candidates.is_empty():
			break
		var roof: AABB = candidates[rng.randi() % candidates.size()]
		used.append(roof)
		var next: Vector3 = top_center(roof) + Vector3.UP * rng.randf_range(5.0, 12.0)
		length += current.distance_to(next)
		contract.checkpoints.append(next)
		current = next
	contract.time_limit = length / type.race_speed + type.race_time_bonus


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
