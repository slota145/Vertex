class_name ShieldData
extends Resource
## Statystyki tarczy energetycznej gracza. Moduły tarczy (sloty emiter/kondensator/regulator)
## mnożą te właściwości tak jak cechy broni (`ModGenerator.apply_mods`).

@export var display_name: String = "TARCZA ENERGETYCZNA"
## Pojemność tarczy w punktach.
@export var capacity: float = 50.0
## Część obrażeń, którą tarcza przejmuje, dopóki ma ładunek (reszta idzie w zdrowie).
@export_range(0.0, 1.0) var absorb_fraction: float = 0.7
## Sekundy bez trafień, po których zaczyna się odnowa.
@export var recharge_delay: float = 3.0
## Punkty na sekundę podczas odnowy.
@export var recharge_rate: float = 25.0
