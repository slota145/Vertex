extends Node
## Globalna szyna sygnałów (autoload: EventBus).
## Systemy komunikują się przez te sygnały zamiast trzymać bezpośrednie referencje.
## Dodawaj tu tylko zdarzenia, które naprawdę przecinają granice systemów.

@warning_ignore_start("unused_signal")

signal game_paused(paused: bool)

signal player_spawned(player: Node3D)
signal player_died

signal enemy_killed(enemy: Node3D, killer: Node)
## Maszyna straciła zdrowie (ładuje pasek ultimate).
signal enemy_damaged(enemy: Node3D, amount: float)

## Zlecenia (`Contract`): przyjęte, wykonane, nieudane; sygnał w mieście pojawił się / zniknął.
signal contract_started(contract: RefCounted)
signal contract_completed(contract: RefCounted)
signal contract_failed(contract: RefCounted, reason: String)
signal contract_signal_changed(contract: RefCounted)

signal loot_dropped(item: Resource, position: Vector3)
signal loot_picked_up(item: Resource)

@warning_ignore_restore("unused_signal")
