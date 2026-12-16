class_name ContractTypeData
extends Resource
## Typ zlecenia: opis, nagroda i parametry rozgrywki. Instancje w `resources/contracts/`.

## Rodzaj logiki: elite (polowanie), sabotage (sabotaż), data (odzysk danych), race (wyścig na linkach).
@export var kind: StringName = &""
@export var title: String = ""
@export_multiline var description: String = ""

@export_group("Reward")
## Minimalna rzadkość modułu w nagrodzie (id z katalogu łupu).
@export var reward_min_rarity: StringName = &"uncommon"
@export var reward_scrap_min: int = 8
@export var reward_scrap_max: int = 14
@export var reward_credits_min: int = 80
@export var reward_credits_max: int = 140
## Przepustki korporacyjne w nagrodzie (otwierają kryjówki ruchu oporu).
@export var reward_keycards: int = 0

@export_group("Placement")
## Odległość celu (w poziomie) od miejsca przyjęcia zlecenia.
@export var min_distance: float = 60.0
@export var max_distance: float = 160.0

@export_group("Enemies")
@export var guard_count: int = 0
@export var drone_count: int = 0
## Elita: mnożnik zdrowia i obrażeń wzmocnionej maszyny.
@export var elite_health_mult: float = 3.0
@export var elite_damage_mult: float = 1.5
## Sabotaż: wytrzymałość nadajnika.
@export var target_health: float = 400.0

@export_group("Data")
## Co ile sekund nadlatuje dron łowca, gdy niesiesz rdzeń danych (i ile może być naraz).
@export var hunter_interval: float = 12.0
@export var hunter_max: int = 3

@export_group("Race")
@export var checkpoint_count: int = 6
## Odległość między kolejnymi punktami.
@export var checkpoint_min_step: float = 35.0
@export var checkpoint_max_step: float = 70.0
## Limit czasu = długość trasy / ta prędkość + zapas.
@export var race_speed: float = 15.0
@export var race_time_bonus: float = 8.0
