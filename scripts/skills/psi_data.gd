class_name PsiData
extends Resource
## Psi-energia i aktywne zdolności psioniki (liczby niezależne od poziomu perku).
## Jedna instancja: `resources/skills/psi.tres`. Poziom perku daje mnożnik / wartość z `SkillData.values`.

@export_group("Energy")
@export var max_energy: float = 100.0
## Odnowa na sekundę (po `regen_delay` od użycia zdolności).
@export var regen_rate: float = 7.0
@export var regen_delay: float = 1.0
## Energia za zniszczoną maszynę.
@export var kill_bonus: float = 15.0

@export_group("Push")
## Psi-pchnięcie: koszt, odnowienie, zasięg i siła przy mnożniku 1 (perk mnoży zasięg i siłę).
@export var push_cost: float = 35.0
@export var push_cooldown: float = 1.5
@export var push_range: float = 8.0
@export var push_cone_deg: float = 80.0
@export var push_force: float = 15.0
@export var push_lift: float = 4.5
@export var push_stun: float = 1.2
@export var push_damage: float = 10.0

@export_group("Antigravity jump")
## Skok antygrawitacyjny: koszt i odnowienie (prędkość w górę z perku).
@export var jump_cost: float = 30.0
@export var jump_cooldown: float = 2.0
