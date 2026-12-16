class_name ResistanceData
extends Resource
## Ruch oporu: wpływy (poziom oporu), kryjówki, projekty i zbieracz łupu.
## Jedna instancja: `resources/resistance/resistance.tres`.
## Kredyty płacą, wpływy otwierają: poziom wpływów odblokowuje kryjówki i poziomy projektów.

@export_group("Influence")
## Próg wpływów każdego poziomu (od poziomu 1 = 0). Wpływy się nie wydaje i nie przepadają.
@export var level_thresholds: PackedInt32Array = PackedInt32Array([0, 60, 150, 300, 500, 800, 1200, 1700])
## Wpływy za dostarczony moduł wg id rzadkości.
@export var mod_influence: Dictionary = {"common": 2, "uncommon": 4, "rare": 8, "legendary": 15}
## Złomu / kredytów na 1 punkt wpływów przy dostawie.
@export var scrap_per_influence: int = 10
@export var credits_per_influence: int = 25
@export var keycard_influence: int = 5
@export var contract_influence: int = 30

@export_group("Safehouses")
## Kryjówki w kolejności od najbliższej bazy: cena w kredytach, przepustki i wymagany poziom wpływów.
@export var safehouse_prices: PackedInt32Array = PackedInt32Array([300, 600, 1000, 1500])
@export var safehouse_keycards: PackedInt32Array = PackedInt32Array([1, 1, 2, 3])
@export var safehouse_levels: PackedInt32Array = PackedInt32Array([1, 2, 3, 5])

@export_group("Collector")
## Działka zbieracza (część złomu i kredytów) i czas powrotu wg poziomu projektu `collectors` (od 0).
@export var collector_cut: PackedFloat32Array = PackedFloat32Array([0.3, 0.2, 0.1])
@export var collector_time: PackedFloat32Array = PackedFloat32Array([60.0, 40.0, 20.0])

@export_group("Informants")
## Efekty sieci informatorów (projekt `informants`): od poziomu 1 więcej ofert, od 2 częstsze sygnały,
## od 3 znaczniki mechów, od 4 nagrody za zlecenia o rzadkość wyżej.
@export var informant_board_bonus: int = 1
@export var informant_signal_mult: float = 0.6

@export_group("Projects")
@export var projects: Array[ResistanceProjectData] = []


func get_level(influence: int) -> int:
	var level: int = 0
	for threshold: int in level_thresholds:
		if influence >= threshold:
			level += 1
	return maxi(level, 1)


func get_max_level() -> int:
	return level_thresholds.size()


## Próg następnego poziomu; -1 na maksymalnym.
func get_next_threshold(influence: int) -> int:
	var level: int = get_level(influence)
	return level_thresholds[level] if level < level_thresholds.size() else -1


func get_project(id: StringName) -> ResistanceProjectData:
	for project: ResistanceProjectData in projects:
		if project.id == id:
			return project
	return null


func get_safehouse_count() -> int:
	return safehouse_prices.size()


func get_safehouse_price(index: int) -> int:
	return safehouse_prices[index]


func get_safehouse_keycards(index: int) -> int:
	return safehouse_keycards[index]


func get_safehouse_level(index: int) -> int:
	return safehouse_levels[index]


func get_collector_cut(level: int) -> float:
	return collector_cut[clampi(level, 0, collector_cut.size() - 1)]


func get_collector_time(level: int) -> float:
	return collector_time[clampi(level, 0, collector_time.size() - 1)]
