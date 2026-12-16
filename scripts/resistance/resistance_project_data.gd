class_name ResistanceProjectData
extends Resource
## Projekt ruchu oporu finansowany kredytami (zakładka RUCH OPORU w oknie bazy).
## Poziom `n` (od 1) kosztuje `prices[n - 1]` kredytów i wymaga poziomu wpływów `required_levels[n - 1]`.
## Efekty poziomów są w kodzie systemów, które pytają `Inventory.get_project_level(id)`.

## Stały identyfikator (zapisywany w save, nie zmieniać po wydaniu).
@export var id: StringName = &""
@export var title: String = ""
@export_multiline var description: String = ""
## Opis efektu każdego poziomu (od 1).
@export var level_descriptions: PackedStringArray = PackedStringArray()
@export var prices: PackedInt32Array = PackedInt32Array()
@export var required_levels: PackedInt32Array = PackedInt32Array()


func get_max_level() -> int:
	return prices.size()


## Cena kolejnego poziomu (z obecnego `level`), -1 = maksimum.
func get_price(level: int) -> int:
	return prices[level] if level < prices.size() else -1


func get_required_level(level: int) -> int:
	return required_levels[level] if level < required_levels.size() else 0
