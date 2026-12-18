class_name LootTable
extends Resource
## Co wypada z wroga.

@export var mod_chance: float = 0.6
## Szansa na drugi moduł (po pierwszym).
@export var extra_mod_chance: float = 0.15
## Najniższa rzadkość modułów z tej tabeli (id z katalogu; puste = losowa wg wag).
@export var min_rarity: StringName = &""
@export var scrap_min: int = 3
@export var scrap_max: int = 7
## Szansa na paczkę amunicji (trafia prosto do zapasu, nie przepada po śmierci).
@export var ammo_chance: float = 0.4
@export var ammo_min: int = 15
@export var ammo_max: int = 30
## Szansa na przepustkę korporacyjną (otwiera kryjówki ruchu oporu).
@export var keycard_chance: float = 0.0
## Wpływy ruchu oporu za zniszczenie (od razu, nie trzeba dowozić).
@export var influence: int = 0
## Szansa na paczkę naboi do strzelby (do zapasu, jak amunicja).
@export var shell_chance: float = 0.0
@export var shell_min: int = 4
@export var shell_max: int = 8
## Szansa na paczkę naboi do SR-9 (losowana na samym końcu, po naboju do strzelby).
@export var sniper_chance: float = 0.0
@export var sniper_min: int = 2
@export var sniper_max: int = 4
## Doświadczenie za zniszczenie (drzewko rozwoju; elita × `SkillTreeData.elite_xp_mult`).
@export var xp: int = 20
