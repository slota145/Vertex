class_name LoadoutPanel
extends VBoxContainer
## Zakładka ARSENAŁ w oknie bazy (także w kryjówce): wybór 2 broni głównych do slotów 1 i 3 spośród
## posiadanych (AR-7, SG-12, DM-5, SR-9). Katana (klawisz 2) i pistolet P-4 (klawisz 4) są noszone zawsze.
## Zmiana działa tylko w bazie albo w kryjówce (`Inventory.loadout_block_reason`); bronie kupuje się u handlarza.

const COLOR_WEAPON := Color(1.0, 0.82, 0.45)
## Klawisz slotu zestawu (slot 0 = klawisz 1, slot 1 = klawisz 3).
const SLOT_KEYS: Array[int] = [1, 3]
const AMMO_NAMES: Dictionary = {&"rifle": "naboje karabinowe", &"shells": "śrut", &"sniper": "naboje SR-9"}

var _slot_lists: Array[VBoxContainer] = []
var _note: Label
var _pistol_label: Label
var _refresh_queued: bool = false


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(UiStyle.make_label("Nosisz 2 bronie główne (klawisze 1 i 3), katanę (2) i pistolet P-4 (4, zapas bez "
			+ "limitu). Bronie DM-5 i SR-9 kupisz u handlarza.", UiStyle.COLOR_DIM))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(columns)
	for i: int in SLOT_KEYS.size():
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		columns.add_child(column)
		column.add_child(UiStyle.make_label("BROŃ GŁÓWNA %d · KLAWISZ [%d]" % [i + 1, SLOT_KEYS[i]],
				UiStyle.COLOR_ACCENT, 30))
		_slot_lists.append(UiStyle.make_scroll_list(column))
	var always := VBoxContainer.new()
	always.custom_minimum_size = Vector2(460, 0)
	columns.add_child(always)
	always.add_child(UiStyle.make_label("ZAWSZE PRZY SOBIE", UiStyle.COLOR_ACCENT, 30))
	always.add_child(UiStyle.make_label("KATANA · KLAWISZ [2]", Color.WHITE))
	_pistol_label = UiStyle.make_label("", Color.WHITE)
	always.add_child(_pistol_label)
	_note = UiStyle.make_label("", UiStyle.COLOR_DIM)
	always.add_child(_note)
	Inventory.loadout_changed.connect(_queue_refresh)
	Inventory.weapons_changed.connect(_queue_refresh)
	Inventory.base_presence_changed.connect(func(_inside: bool) -> void: _queue_refresh())
	visibility_changed.connect(_queue_refresh)


func refresh() -> void:
	_refresh_queued = false
	if not is_visible_in_tree():
		return
	var loadout: Array[StringName] = Inventory.get_loadout()
	for slot: int in _slot_lists.size():
		var list: VBoxContainer = _slot_lists[slot]
		for child: Node in list.get_children():
			list.remove_child(child)
			child.queue_free()
		for kind: StringName in Inventory.PRIMARY_KINDS:
			list.add_child(_weapon_button(slot, kind, loadout))
	_pistol_label.text = "PISTOLET P-4 · KLAWISZ [4]\n%s" % _stats_text(&"pistol")
	_note.text = "" if Inventory.in_base else "Zestaw zmienisz tylko w bazie albo w kryjówce."


## Przycisk broni w kolumnie slotu: wciśnięty = broń w tym slocie, w drugim slocie = zamiana miejscami.
func _weapon_button(slot: int, kind: StringName, loadout: Array[StringName]) -> Button:
	var data := load(HitscanWeapon.DATA_PATHS[kind] as String) as WeaponData
	var text: String = "%s\n%s" % [data.display_name, _stats_text(kind)]
	var reason: String = Inventory.loadout_block_reason(slot, kind)
	var other: int = loadout.find(kind)
	if not Inventory.owns_weapon(kind):
		text += "\nNIE MASZ · u handlarza za %d kr" % Inventory.get_shop().get_weapon(kind).price
	elif other == slot:
		text += "\nW SLOCIE"
	elif other >= 0:
		text += "\nW SLOCIE [%d] · zamień" % SLOT_KEYS[other]
	var button: Button = UiStyle.make_button(text, COLOR_WEAPON if Inventory.owns_weapon(kind) else UiStyle.COLOR_DIM)
	button.toggle_mode = true
	button.button_pressed = other == slot
	button.disabled = reason != "" and other != slot
	button.tooltip_text = reason
	button.pressed.connect(func() -> void:
		Inventory.set_primary(slot, kind)
		_queue_refresh())
	return button


## Statystyki broni z zamontowanymi modułami.
func _stats_text(kind: StringName) -> String:
	var base := load(HitscanWeapon.DATA_PATHS[kind] as String) as WeaponData
	var data := ModGenerator.apply_mods(base, Inventory.get_equipped_mods(kind)) as WeaponData
	var damage: String = "%d × %d obr." % [data.pellets, roundi(data.damage)] if data.pellets > 1 \
			else "%d obr." % roundi(data.damage)
	if data.crit_mult > 1.0:
		damage += " (krytyk ×%.1f)" % data.crit_mult
	var mode: String = "seria" if data.automatic else "pojedynczo"
	var ammo: String = "zapas ∞" if data.unlimited_reserve else AMMO_NAMES.get(data.ammo_type, "") as String
	return "%s · %s %d/min · magazynek %d · %s" % [damage, mode, roundi(data.fire_rate_rpm), data.magazine_size, ammo]


func _queue_refresh() -> void:
	if not _refresh_queued:
		_refresh_queued = true
		refresh.call_deferred()
