class_name Contract
extends RefCounted
## Jedno wylosowane zlecenie: typ, miejsce (dach budynku) i nagroda.

var type: ContractTypeData
## Dach, na którym jest cel (AABB budynku).
var roof: AABB = AABB()
## Punkt celu: środek dachu (dla wyścigu: pierwszy punkt kontrolny).
var site: Vector3 = Vector3.ZERO
## Rzadkość modułu w nagrodzie (wylosowana z góry, widoczna na tablicy).
var reward_rarity: RarityData
var reward_scrap: int = 0
var reward_credits: int = 0
var reward_keycards: int = 0
## Punkty kontrolne wyścigu (w kolejności).
var checkpoints: Array[Vector3] = []
## Limit czasu wyścigu w sekundach.
var time_limit: float = 0.0
## Zlecenie z sygnału w mieście (a nie z tablicy w bazie).
var from_signal: bool = false


func get_title() -> String:
	return type.title


func get_reward_text() -> String:
	var text: String = "moduł %s · %d złomu · %d kr" % [reward_rarity.display_name, reward_scrap, reward_credits]
	if reward_keycards > 0:
		text += " · %d przepustka" % reward_keycards if reward_keycards == 1 else " · %d przepustki" % reward_keycards
	return text
