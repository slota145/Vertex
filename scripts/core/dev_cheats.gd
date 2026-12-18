class_name DevCheats
extends RefCounted
## Flagi trybu deweloperskiego (panel w menu pauzy, `DevPanel`). Statyczne, niezapisywane:
## każdy start gry (i `reset()`) zaczyna bez kodów. Kod gry sprawdza je w kilku oczywistych miejscach:
## `Player.take_damage` i upadek (`god_mode`), `Player._physics_process` (`infinite_gas`),
## `PsiAbilities.tick` (`infinite_psi`), `Enemy._player_safe` (`enemies_blind`). Tempo gry trzyma `Fx`.

## Jedno miejsce do ukrycia trybu deweloperskiego w przyszłych wydaniach.
const DEV_MENU_ENABLED: bool = true

static var god_mode: bool = false
static var infinite_gas: bool = false
static var infinite_psi: bool = false
static var enemies_blind: bool = false


## Czy jakikolwiek kod jest włączony (HUD pokazuje wtedy znacznik „DEV”).
static func any_active() -> bool:
	return god_mode or infinite_gas or infinite_psi or enemies_blind \
			or not is_equal_approx(Fx.get_game_speed(), 1.0)


## Krótki opis włączonych kodów do znacznika w HUD.
static func get_summary() -> String:
	var parts := PackedStringArray()
	if god_mode:
		parts.append("NIEŚMIERTELNOŚĆ")
	if infinite_gas:
		parts.append("GAZ ∞")
	if infinite_psi:
		parts.append("PSI ∞")
	if enemies_blind:
		parts.append("WROGOWIE ŚLEPI")
	if not is_equal_approx(Fx.get_game_speed(), 1.0):
		parts.append("TEMPO ×%s" % String.num(Fx.get_game_speed()))
	return " · ".join(parts)


## Flaga po nazwie (panel): &"god_mode", &"infinite_gas", &"infinite_psi", &"enemies_blind".
static func get_flag(flag: StringName) -> bool:
	match flag:
		&"god_mode":
			return god_mode
		&"infinite_gas":
			return infinite_gas
		&"infinite_psi":
			return infinite_psi
		&"enemies_blind":
			return enemies_blind
	return false


static func set_flag(flag: StringName, on: bool) -> void:
	match flag:
		&"god_mode":
			god_mode = on
		&"infinite_gas":
			infinite_gas = on
		&"infinite_psi":
			infinite_psi = on
		&"enemies_blind":
			enemies_blind = on
		_:
			push_warning("DevCheats: nieznana flaga %s" % flag)


## Wyłącza wszystkie kody (start gry, testy).
static func reset() -> void:
	god_mode = false
	infinite_gas = false
	infinite_psi = false
	enemies_blind = false
	Fx.set_game_speed(1.0)
