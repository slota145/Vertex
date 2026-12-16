class_name CraftingData
extends Resource
## Ceny warsztatu w złomie: rozbiórka, ulepszanie (+1…+max_level) i przekucie cechy modułu.
## Słowniki są kluczowane id rzadkości (String).

## Najwyższy poziom ulepszenia modułu.
@export var max_level: int = 5
## Ułamek, o który każdy poziom wzmacnia wszystkie cechy modułu (0,08 = +8% wartości cech).
@export var level_bonus: float = 0.08
## Złom z rozbiórki modułu poziomu 0.
@export var dismantle_scrap: Dictionary = {"common": 5, "uncommon": 12, "rare": 30, "legendary": 70}
## Jaka część złomu włożonego w ulepszenia i przekucia wraca przy rozbiórce.
@export var dismantle_refund: float = 0.5
## Koszt ulepszenia z poziomu 0 na 1; z poziomu n kosztuje (n + 1) razy tyle.
@export var upgrade_base: Dictionary = {"common": 8, "uncommon": 15, "rare": 30, "legendary": 60}
## Koszt pierwszego przekucia cechy.
@export var reforge_base: Dictionary = {"common": 10, "uncommon": 20, "rare": 40, "legendary": 80}
## O ile rośnie koszt przekucia po każdym przekuciu tego samego modułu (0,5 = +50% ceny bazowej).
@export var reforge_growth: float = 0.5


func get_level_mult(level: int) -> float:
	return 1.0 + level_bonus * level


func get_upgrade_cost(rarity_id: StringName, level: int) -> int:
	return int(upgrade_base.get(String(rarity_id), 10)) * (level + 1)


func get_reforge_cost(rarity_id: StringName, reforges: int) -> int:
	return roundi(int(reforge_base.get(String(rarity_id), 20)) * (1.0 + reforge_growth * reforges))


func get_dismantle_scrap(rarity_id: StringName, invested: int) -> int:
	return int(dismantle_scrap.get(String(rarity_id), 5)) + floori(invested * dismantle_refund)
