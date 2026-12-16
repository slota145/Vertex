extends Node
## Ekwipunek i postęp gracza (autoload: Inventory). Zapisywany na dysk.
## - niesione (carried): zebrane w terenie (moduły, złom, kredyty); przepadają po śmierci,
## - schowek (stash): dostarczone do bazy; bezpieczne,
## - zamontowane (equipped): moduły w slotach broni; bezpieczne.

signal carried_changed
signal mod_picked_up(mod: ModItem)
signal delivered(mod_count: int, scrap: int, credits: int)
signal carried_lost(mod_count: int, scrap: int, credits: int)
signal equipped_changed(kind: StringName)
signal base_presence_changed(in_base: bool)

const CATALOG: LootCatalog = preload("res://resources/loot/loot_catalog.tres")
const SAVE_VERSION: int = 1

## Ścieżkę i zapisywanie można zmienić w testach.
var save_path: String = "user://save.json"
var autosave: bool = true

var carried_mods: Array[ModItem] = []
var carried_scrap: int = 0
var carried_credits: int = 0
var stash_mods: Array[ModItem] = []
var stash_scrap: int = 0
var stash_credits: int = 0
## kind (String) -> slot (String) -> ModItem
var equipped: Dictionary = {}
## Czy gracz stoi w strefie bazy.
var in_base: bool = false


func _ready() -> void:
	EventBus.player_died.connect(lose_carried)
	load_game()


func get_catalog() -> LootCatalog:
	return CATALOG


func add_mod(mod: ModItem) -> void:
	carried_mods.append(mod)
	mod_picked_up.emit(mod)
	carried_changed.emit()


func add_scrap(amount: int) -> void:
	carried_scrap += amount
	carried_changed.emit()


func add_credits(amount: int) -> void:
	carried_credits += amount
	carried_changed.emit()


func has_carried() -> bool:
	return not carried_mods.is_empty() or carried_scrap > 0 or carried_credits > 0


## Przenosi niesione do schowka (gracz dotarł do bazy).
func deliver() -> void:
	if not has_carried():
		return
	var count: int = carried_mods.size()
	var scrap: int = carried_scrap
	var credits: int = carried_credits
	stash_mods.append_array(carried_mods)
	stash_scrap += carried_scrap
	stash_credits += carried_credits
	carried_mods.clear()
	carried_scrap = 0
	carried_credits = 0
	carried_changed.emit()
	delivered.emit(count, scrap, credits)
	_autosave()


## Śmierć: wszystko, co niesione, przepada.
func lose_carried() -> void:
	if not has_carried():
		return
	var count: int = carried_mods.size()
	var scrap: int = carried_scrap
	var credits: int = carried_credits
	carried_mods.clear()
	carried_scrap = 0
	carried_credits = 0
	carried_changed.emit()
	carried_lost.emit(count, scrap, credits)


func set_in_base(value: bool) -> void:
	if in_base == value:
		return
	in_base = value
	base_presence_changed.emit(in_base)


func get_equipped(kind: StringName, slot: StringName) -> ModItem:
	var slots: Dictionary = equipped.get(String(kind), {}) as Dictionary
	return slots.get(String(slot)) as ModItem


func get_equipped_mods(kind: StringName) -> Array[ModItem]:
	var result: Array[ModItem] = []
	var slots: Dictionary = equipped.get(String(kind), {}) as Dictionary
	for mod: Variant in slots.values():
		result.append(mod as ModItem)
	return result


## Montuje moduł ze schowka; poprzedni ze slotu wraca do schowka.
func equip(mod: ModItem) -> void:
	var index: int = stash_mods.find(mod)
	if index < 0:
		return
	stash_mods.remove_at(index)
	var kind := String(mod.weapon_kind)
	if not equipped.has(kind):
		equipped[kind] = {}
	var slots: Dictionary = equipped[kind] as Dictionary
	var previous := slots.get(String(mod.slot)) as ModItem
	if previous != null:
		stash_mods.append(previous)
	slots[String(mod.slot)] = mod
	equipped_changed.emit(mod.weapon_kind)
	_autosave()


## Zdejmuje moduł ze slotu do schowka.
func unequip(kind: StringName, slot: StringName) -> void:
	var slots: Dictionary = equipped.get(String(kind), {}) as Dictionary
	var mod := slots.get(String(slot)) as ModItem
	if mod == null:
		return
	slots.erase(String(slot))
	stash_mods.append(mod)
	equipped_changed.emit(kind)
	_autosave()


func stash_for_slot(kind: StringName, slot: StringName) -> Array[ModItem]:
	var result: Array[ModItem] = []
	for mod: ModItem in stash_mods:
		if mod.weapon_kind == kind and mod.slot == slot:
			result.append(mod)
	return result


## Czyści cały postęp (testy, nowa gra).
func reset() -> void:
	carried_mods.clear()
	carried_scrap = 0
	carried_credits = 0
	stash_mods.clear()
	stash_scrap = 0
	stash_credits = 0
	equipped.clear()
	carried_changed.emit()
	for kind: Variant in CATALOG.weapon_slots.keys():
		equipped_changed.emit(StringName(str(kind)))


func save_game() -> void:
	var stash: Array[Dictionary] = []
	for mod: ModItem in stash_mods:
		stash.append(mod.to_dict())
	var slots_data: Dictionary = {}
	for kind: Variant in equipped.keys():
		var kind_slots: Dictionary = {}
		for slot: Variant in (equipped[kind] as Dictionary).keys():
			kind_slots[slot] = ((equipped[kind] as Dictionary)[slot] as ModItem).to_dict()
		slots_data[kind] = kind_slots
	var data: Dictionary = {"version": SAVE_VERSION, "stash_scrap": stash_scrap,
			"stash_credits": stash_credits, "stash_mods": stash,
			"equipped": slots_data}
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		push_warning("Nie można zapisać gry: %s" % save_path)
		return
	file.store_string(JSON.stringify(data, "\t"))


func load_game() -> void:
	if not FileAccess.file_exists(save_path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not parsed is Dictionary:
		push_warning("Uszkodzony zapis gry: %s" % save_path)
		return
	var data := parsed as Dictionary
	stash_scrap = int(data.get("stash_scrap", 0))
	stash_credits = int(data.get("stash_credits", 0))
	stash_mods.clear()
	for entry: Variant in data.get("stash_mods", []) as Array:
		var mod: ModItem = ModItem.from_dict(entry as Dictionary, CATALOG)
		if mod != null:
			stash_mods.append(mod)
	equipped.clear()
	var slots_data: Dictionary = data.get("equipped", {}) as Dictionary
	for kind: Variant in slots_data.keys():
		var kind_slots: Dictionary = {}
		for slot: Variant in (slots_data[kind] as Dictionary).keys():
			var mod: ModItem = ModItem.from_dict((slots_data[kind] as Dictionary)[slot] as Dictionary, CATALOG)
			if mod != null:
				kind_slots[str(slot)] = mod
		equipped[str(kind)] = kind_slots


func _autosave() -> void:
	if autosave:
		save_game()
