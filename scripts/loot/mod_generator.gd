class_name ModGenerator
extends RefCounted
## Losowanie modułów i nakładanie ich na statystyki broni. Czysty kod, bez scen (łatwy do testów).


## Losuje moduł. `kind` / `slot` puste = losowe, `rarity` null = losowa.
## `kinds` = rodzaje do losowania (puste = wszystkie z katalogu), np. bez broni jeszcze niekupionych.
static func roll(rng: RandomNumberGenerator, catalog: LootCatalog, kind: StringName = &"",
		slot: StringName = &"", rarity: RarityData = null, kinds: PackedStringArray = PackedStringArray()) -> ModItem:
	var item := ModItem.new()
	if kinds.is_empty():
		kinds = PackedStringArray(catalog.weapon_slots.keys())
	item.weapon_kind = kind if kind != &"" else StringName(str(kinds[rng.randi() % kinds.size()]))
	var slots: PackedStringArray = catalog.get_slots(item.weapon_kind)
	item.slot = slot if slot != &"" else StringName(slots[rng.randi() % slots.size()])
	item.rarity = rarity if rarity != null else roll_rarity(rng, catalog)

	var pool: Array[AffixData] = catalog.affixes_for(item.weapon_kind, item.slot)
	for i: int in mini(item.rarity.affix_count, pool.size()):
		var affix: AffixData = pool.pop_at(rng.randi() % pool.size())
		item.affixes.append({"affix": affix, "value": roll_value(rng, affix, item.rarity)})
	return item


## Wartość cechy w zakresie jakości danej rzadkości.
static func roll_value(rng: RandomNumberGenerator, affix: AffixData, rarity: RarityData) -> float:
	var quality: float = rng.randf_range(rarity.quality_min, rarity.quality_max)
	return roundf(lerpf(affix.min_percent, affix.max_percent, quality))


## Cechy, na które można przekuć cechę `index`: z puli slotu, bez tych, które moduł już ma.
## Gdy innych nie ma, zostaje ta sama cecha (przekucie losuje wtedy tylko wartość).
static func reforge_pool(catalog: LootCatalog, mod: ModItem, index: int) -> Array[AffixData]:
	var pool: Array[AffixData] = catalog.affixes_for(mod.weapon_kind, mod.slot)
	for entry: Dictionary in mod.affixes:
		pool.erase(entry["affix"] as AffixData)
	if pool.is_empty():
		pool.append(mod.affixes[index]["affix"] as AffixData)
	return pool


## Przekucie: cecha `index` zostaje wymieniona na losową z `reforge_pool`, z nową wartością.
static func reforge(rng: RandomNumberGenerator, catalog: LootCatalog, mod: ModItem, index: int) -> bool:
	if index < 0 or index >= mod.affixes.size():
		return false
	var pool: Array[AffixData] = reforge_pool(catalog, mod, index)
	var affix: AffixData = pool[rng.randi() % pool.size()]
	mod.affixes[index] = {"affix": affix, "value": roll_value(rng, affix, mod.rarity)}
	return true


## Suma cech modułów (z premią z poziomów): AffixData -> procent. Kolejność kluczy = kolejność pojawienia się.
static func affix_totals(mods: Array[ModItem]) -> Dictionary:
	var totals: Dictionary = {}
	for mod: ModItem in mods:
		if mod == null:
			continue
		for entry: Dictionary in mod.affixes:
			var affix := entry["affix"] as AffixData
			totals[affix] = (totals.get(affix, 0.0) as float) + mod.get_value(entry)
	return totals


static func roll_rarity(rng: RandomNumberGenerator, catalog: LootCatalog) -> RarityData:
	var total: float = 0.0
	for rarity: RarityData in catalog.rarities:
		total += rarity.weight
	var pick: float = rng.randf() * total
	for rarity: RarityData in catalog.rarities:
		pick -= rarity.weight
		if pick <= 0.0:
			return rarity
	return catalog.rarities.back()


## Losuje rzadkość nie niższą niż `min_id` (wagi z katalogu, tylko z tej rzadkości i wyższych).
static func roll_rarity_at_least(rng: RandomNumberGenerator, catalog: LootCatalog, min_id: StringName) -> RarityData:
	var start: int = 0
	for i: int in catalog.rarities.size():
		if catalog.rarities[i].id == min_id:
			start = i
	var pool: Array[RarityData] = catalog.rarities.slice(start)
	var total: float = 0.0
	for rarity: RarityData in pool:
		total += rarity.weight
	var pick: float = rng.randf() * total
	for rarity: RarityData in pool:
		pick -= rarity.weight
		if pick <= 0.0:
			return rarity
	return pool.back()


## Kopia zasobu broni z nałożonymi modułami. Procenty z tej samej właściwości się sumują.
static func apply_mods(base: Resource, mods: Array[ModItem]) -> Resource:
	var result: Resource = base.duplicate()
	var totals: Dictionary = {}
	for mod: ModItem in mods:
		for entry: Dictionary in mod.affixes:
			var affix := entry["affix"] as AffixData
			for property: String in affix.properties:
				totals[property] = (totals.get(property, 0.0) as float) + mod.get_value(entry)
	for property: String in totals:
		var current: Variant = result.get(property)
		var mult: float = maxf(0.05, 1.0 + (totals[property] as float) / 100.0)
		if current is int:
			result.set(property, maxi(1, roundi((current as int) * mult)))
		elif current is float:
			result.set(property, (current as float) * mult)
	return result
