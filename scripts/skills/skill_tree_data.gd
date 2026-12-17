class_name SkillTreeData
extends Resource
## Drzewko rozwoju postaci: krzywa doświadczenia, źródła XP, progi ścieżek, reset i lista perków.
## Jedna instancja: `resources/skills/skill_tree.tres`. Stan gracza (XP, wykupione poziomy) jest w `Inventory`.

const PATHS: Array[StringName] = [&"gun", &"melee", &"psi", &"mobility"]
const PATH_NAMES: Dictionary = {&"gun": "BROŃ PALNA", &"melee": "WALKA WRĘCZ", &"psi": "PSIONIKA",
		&"mobility": "LINKI I MOBILNOŚĆ"}
const PATH_COLORS: Dictionary = {&"gun": Color(1.0, 0.62, 0.25), &"melee": Color(0.55, 0.9, 1.0),
		&"psi": Color(0.78, 0.5, 1.0), &"mobility": Color(0.5, 1.0, 0.6)}

@export_group("Experience")
## XP potrzebne z poziomu L na L+1 = round(xp_base · L^xp_exponent).
@export var xp_base: float = 100.0
@export var xp_exponent: float = 1.25
@export var max_level: int = 50
## XP za zniszczenie wroga bez własnej tabeli łupu (strażnik; reszta: `LootTable.xp`).
@export var default_kill_xp: int = 20
## XP za ukończone zlecenie.
@export var contract_xp: int = 250
## XP za dostarczony moduł wg id rzadkości.
@export var mod_xp: Dictionary = {"common": 5, "uncommon": 10, "rare": 20, "legendary": 40}
## Złomu na 1 XP przy dostawie.
@export var scrap_per_xp: int = 5
## Mnożnik XP za elitę.
@export var elite_xp_mult: float = 3.0

@export_group("Tree")
## Punkty wydane w ścieżce potrzebne do progów I, II, III i ultimate.
@export var tier_requirements: PackedInt32Array = PackedInt32Array([0, 5, 10, 15])
## Reset punktów w bazie: cena w kredytach = respec_base + respec_per_level · poziom postaci.
@export var respec_base: int = 100
@export var respec_per_level: int = 30

@export var skills: Array[SkillData] = []


## XP potrzebne, żeby z poziomu `level` wejść na następny.
func get_step(level: int) -> int:
	return roundi(xp_base * pow(float(maxi(level, 1)), xp_exponent))


## Łączne XP potrzebne do osiągnięcia poziomu `level` (poziom 1 = 0).
func get_total_for(level: int) -> int:
	var total: int = 0
	for l: int in range(1, level):
		total += get_step(l)
	return total


func get_level(xp: int) -> int:
	var level: int = 1
	var total: int = 0
	while level < max_level:
		total += get_step(level)
		if xp < total:
			break
		level += 1
	return level


func get_tier_requirement(tier: int) -> int:
	return tier_requirements[clampi(tier - 1, 0, tier_requirements.size() - 1)]


func get_skill(id: StringName) -> SkillData:
	for skill: SkillData in skills:
		if skill.id == id:
			return skill
	return null


func get_path_skills(path: StringName) -> Array[SkillData]:
	var result: Array[SkillData] = []
	for skill: SkillData in skills:
		if skill.path == path:
			result.append(skill)
	return result


func get_mod_xp(rarity_id: StringName) -> int:
	return int(mod_xp.get(String(rarity_id), 5))
