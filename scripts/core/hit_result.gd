class_name HitResult
extends RefCounted
## Wynik trafienia pociskiem: ile zadano, czy krytyk, czy coś odpadło, czy zabito.

var damage: float = 0.0
var is_crit: bool = false
var part_destroyed: bool = false
var killed: bool = false
var position: Vector3 = Vector3.ZERO
