class_name ShopWeaponData
extends Resource
## Broń kupowana raz, na stałe, u handlarza (BR-4, DM-5, SR-9).
## **`kind` trafia do zapisu** (`Inventory.owned_weapons`) — nie zmieniaj, dodawaj nowe.

## Rodzaj broni (`HitscanWeapon.kind`, klucz slotów modułów w katalogu łupu).
@export var kind: StringName = &""
@export var title: String = ""
@export var description: String = ""
@export var price: int = 250
