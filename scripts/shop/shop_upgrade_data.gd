class_name ShopUpgradeData
extends Resource
## Trwałe ulepszenie u handlarza (kilka poziomów, każdy droższy).
## **`id` trafia do zapisu** — nie zmieniaj, dodawaj nowe.

@export var id: StringName = &""
@export var title: String = ""
@export var description: String = ""
## Co zwiększa: max_health, gas_max, ammo_cap.
@export var stat: StringName = &""
@export var amount_per_level: float = 0.0
@export var max_level: int = 3
@export var base_price: int = 150
@export var price_mult: float = 2.0


## Cena kupna poziomu `level + 1` (gdy obecny poziom to `level`).
func get_price(level: int) -> int:
	return roundi(base_price * pow(price_mult, level))
