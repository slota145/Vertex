extends Node
## Globalna szyna sygnałów (autoload: EventBus).
## Systemy komunikują się przez te sygnały zamiast trzymać bezpośrednie referencje.
## Dodawaj tu tylko zdarzenia, które naprawdę przecinają granice systemów.

@warning_ignore_start("unused_signal")

signal game_paused(paused: bool)

signal player_spawned(player: Node3D)
signal player_died

signal enemy_killed(enemy: Node3D, killer: Node)

signal loot_dropped(item: Resource, position: Vector3)
signal loot_picked_up(item: Resource)

@warning_ignore_restore("unused_signal")
