class_name ModItem
extends RefCounted
## Moduł broni: rodzaj broni, slot, rzadkość, wylosowane cechy (id cechy -> procent)
## i stan z warsztatu: poziom ulepszenia (wzmacnia wszystkie cechy) i liczba przekuć.

const CRAFTING: CraftingData = preload("res://resources/loot/crafting.tres")

var weapon_kind: StringName = &""
var slot: StringName = &""
var rarity: RarityData
## Pary [AffixData, wartość w procentach] — wartość bazowa, bez premii z poziomu.
var affixes: Array[Dictionary] = []
## Poziom ulepszenia 0…CRAFTING.max_level.
var level: int = 0
## Ile razy przekuto cechę (podnosi cenę kolejnego przekucia).
var reforges: int = 0
## Złom włożony w ulepszenia i przekucia (część wraca przy rozbiórce).
var invested_scrap: int = 0


func get_display_name(catalog: LootCatalog) -> String:
	var name: String = "%s (%s)" % [catalog.get_slot_name(slot), rarity.display_name]
	return name + (" +%d" % level if level > 0 else "")


## Wartość cechy z premią z poziomu ulepszenia.
func get_value(entry: Dictionary) -> float:
	return (entry["value"] as float) * CRAFTING.get_level_mult(level)


func get_affix_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	for entry: Dictionary in affixes:
		lines.append((entry["affix"] as AffixData).format_value(get_value(entry)))
	return lines


func to_dict() -> Dictionary:
	var rolled: Array[Dictionary] = []
	for entry: Dictionary in affixes:
		rolled.append({"id": String((entry["affix"] as AffixData).id), "value": entry["value"]})
	return {"kind": String(weapon_kind), "slot": String(slot), "rarity": String(rarity.id), "affixes": rolled,
			"level": level, "reforges": reforges, "invested": invested_scrap}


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
	item.level = clampi(int(data.get("level", 0)), 0, CRAFTING.max_level)
	item.reforges = maxi(0, int(data.get("reforges", 0)))
	item.invested_scrap = maxi(0, int(data.get("invested", 0)))
	return item
