class_name LootCatalog
extends Resource
## Wszystkie dane łupu w jednym miejscu: sloty broni, cechy i rzadkości.

## Sloty modułów dla każdego rodzaju broni: kind (String) -> PackedStringArray.
@export var weapon_slots: Dictionary = {}
## Nazwy slotów do wyświetlania: slot -> nazwa.
@export var slot_names: Dictionary = {}
## Krótkie nazwy rodzajów broni do wyświetlania: kind -> nazwa (np. w ofercie handlarza).
@export var kind_names: Dictionary = {}
@export var affixes: Array[AffixData] = []
## Od najpospolitszej do najrzadszej.
@export var rarities: Array[RarityData] = []


func get_slots(kind: StringName) -> PackedStringArray:
	return weapon_slots.get(String(kind), PackedStringArray()) as PackedStringArray


func get_slot_name(slot: StringName) -> String:
	return slot_names.get(String(slot), String(slot)) as String


func get_kind_name(kind: StringName) -> String:
	return kind_names.get(String(kind), String(kind).to_upper()) as String


func get_affix(id: StringName) -> AffixData:
	for affix: AffixData in affixes:
		if affix.id == id:
			return affix
	return null


func get_rarity(id: StringName) -> RarityData:
	for rarity: RarityData in rarities:
		if rarity.id == id:
			return rarity
	return null


func affixes_for(kind: StringName, slot: StringName) -> Array[AffixData]:
	var result: Array[AffixData] = []
	for affix: AffixData in affixes:
		if affix.weapon_kind == kind and affix.slots.has(slot):
			result.append(affix)
	return result
