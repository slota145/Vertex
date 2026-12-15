class_name ModItem
extends RefCounted
## Moduł broni: rodzaj broni, slot, rzadkość i wylosowane cechy (id cechy -> procent).

var weapon_kind: StringName = &""
var slot: StringName = &""
var rarity: RarityData
## Pary [AffixData, wartość w procentach].
var affixes: Array[Dictionary] = []


func get_display_name(catalog: LootCatalog) -> String:
	return "%s (%s)" % [catalog.get_slot_name(slot), rarity.display_name]


func get_affix_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	for entry: Dictionary in affixes:
		lines.append((entry["affix"] as AffixData).format_value(entry["value"] as float))
	return lines


func to_dict() -> Dictionary:
	var rolled: Array[Dictionary] = []
	for entry: Dictionary in affixes:
		rolled.append({"id": String((entry["affix"] as AffixData).id), "value": entry["value"]})
	return {"kind": String(weapon_kind), "slot": String(slot), "rarity": String(rarity.id), "affixes": rolled}


## Odtwarza moduł z zapisu. Zwraca null, jeśli dane nie pasują do katalogu.
static func from_dict(data: Dictionary, catalog: LootCatalog) -> ModItem:
	var item := ModItem.new()
	item.weapon_kind = StringName(data.get("kind", "") as String)
	item.slot = StringName(data.get("slot", "") as String)
	item.rarity = catalog.get_rarity(StringName(data.get("rarity", "") as String))
	if item.rarity == null or not catalog.get_slots(item.weapon_kind).has(item.slot):
		return null
	for entry: Variant in data.get("affixes", []) as Array:
		var rolled := entry as Dictionary
		var affix: AffixData = catalog.get_affix(StringName(rolled.get("id", "") as String))
		if affix != null:
			item.affixes.append({"affix": affix, "value": float(rolled.get("value", 0.0))})
	return item
