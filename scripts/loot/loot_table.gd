class_name LootTable
extends Resource
## Co wypada z wroga.

@export var mod_chance: float = 0.6
## Szansa na drugi moduł (po pierwszym).
@export var extra_mod_chance: float = 0.15
@export var scrap_min: int = 3
@export var scrap_max: int = 7
## Szansa na paczkę amunicji (trafia prosto do zapasu, nie przepada po śmierci).
@export var ammo_chance: float = 0.4
@export var ammo_min: int = 15
@export var ammo_max: int = 30
