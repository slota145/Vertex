class_name SkillData
extends Resource
## Jeden perk drzewka rozwoju (zakładka ROZWÓJ w oknie bazy). Poziom `n` (od 1) kosztuje 1 punkt
## i daje wartość `values[n - 1]`; znaczenie wartości zna kod systemu, który pyta
## `Inventory.get_skill_value(id)`.

## Stały identyfikator (zapisywany w save, nie zmieniać po wydaniu).
@export var id: StringName = &""
@export var title: String = ""
## Ścieżka: &"gun", &"melee", &"psi", &"mobility".
@export var path: StringName = &"gun"
## Próg w ścieżce: 1–3, 4 = ultimate.
@export var tier: int = 1
@export_multiline var description: String = ""
## Opis efektu każdego poziomu (od 1).
@export var level_descriptions: PackedStringArray = PackedStringArray()
@export var values: PackedFloat32Array = PackedFloat32Array()
## Zdolność aktywna (zajmuje slot, zużywa psi-energię).
@export var active: bool = false
## Czy perk jest już w grze (reszta jest widoczna w drzewku jako „wkrótce”).
@export var available: bool = true


## Ultimate (próg IV): jeden wybrany w `Inventory.ultimate`, odpalany pełnym paskiem.
func is_ultimate() -> bool:
	return tier >= 4


func get_max_level() -> int:
	return values.size()


## Wartość perku na poziomie `level` (0 = nie wykupiony).
func get_value(level: int) -> float:
	if level <= 0 or values.is_empty():
		return 0.0
	return values[mini(level, values.size()) - 1]


func get_level_description(level: int) -> String:
	return level_descriptions[level - 1] if level >= 1 and level <= level_descriptions.size() else ""
