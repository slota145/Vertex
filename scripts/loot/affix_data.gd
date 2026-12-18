class_name AffixData
extends Resource
## Jedna losowa cecha modułu, np. „+12% obrażeń”.
## Wartość to procent, o który mnożone są wskazane właściwości zasobu broni.

## Stały identyfikator (zapisywany w save, nie zmieniać po wydaniu).
@export var id: StringName = &""
@export var label: String = ""
## Rodzaj broni (&"rifle", &"shotgun", &"pistol", &"dmr", &"sniper", &"battle", &"katana") albo &"shield" (tarcza energetyczna).
@export var weapon_kind: StringName = &""
## Sloty, na których cecha może się wylosować.
@export var slots: PackedStringArray = PackedStringArray()
## Właściwości `WeaponData` / `MeleeData` mnożone przez (1 + wartość / 100).
@export var properties: PackedStringArray = PackedStringArray()
@export var min_percent: float = 5.0
@export var max_percent: float = 15.0


## Czy wartość ujemna jest dla gracza korzystna (np. mniejszy odrzut).
func lower_is_better() -> bool:
	return max_percent < 0.0


func format_value(value: float) -> String:
	return "%s%d%% %s" % ["+" if value >= 0.0 else "−", absi(roundi(value)), label]
