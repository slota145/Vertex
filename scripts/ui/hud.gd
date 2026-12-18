extends Control
## HUD: celownik broni (rozszerza się z rozrzutem), dwa celowniki linek z odległością,
## znaczniki trafień, amunicja, zdrowie, gaz, prędkość oraz czerwona winieta
## i łuk kierunku przy obrażeniach. Rysowany w `_draw()`, bez tekstur.

const COLOR_ACTIVE := Color(1.0, 0.55, 0.15)
const COLOR_IDLE := Color(0.85, 0.85, 0.85, 0.45)
const COLOR_TEXT := Color(0.95, 0.95, 0.95, 0.9)
const COLOR_BAR_BG := Color(0.0, 0.0, 0.0, 0.45)
const COLOR_OUTLINE := Color(0.0, 0.0, 0.0, 0.6)
const COLOR_CRIT := Color(1.0, 0.6, 0.15)
const COLOR_KILL := Color(1.0, 0.2, 0.15)
const COLOR_HEALTH := Color(0.92, 0.94, 0.95)
const COLOR_DAMAGE := Color(0.9, 0.08, 0.05)
const COLOR_CONTRACT := Color(1.0, 0.78, 0.2)
const COLOR_BASE := Color(1.0, 0.5, 0.12)
const COLOR_ELITE := Color(1.0, 0.78, 0.2)
const COLOR_CACHE := LootCache.COLOR_CACHE
const COLOR_SHIELD := Color(0.3, 0.9, 1.0)
const COLOR_KEYCARD := LootPickup.KEYCARD_COLOR
const COLOR_LOCKED := Color(0.75, 0.75, 0.75, 0.55)
## Zamknięte kryjówki widać na HUD dopiero z tej odległości.
const LOCKED_SAFEHOUSE_RANGE: float = 150.0
const RETICLE_SIZE: float = 15.0
const HIT_MARKER_TIME: float = 0.16
const KILL_MARKER_TIME: float = 0.4
const DAMAGE_ARC_TIME: float = 1.0
const TOAST_TIME: float = 3.5
const MAX_TOASTS: int = 6
## Linie prędkości: od tej prędkości się pojawiają, przy drugiej są najmocniejsze.
const SPEED_LINES_MIN: float = 20.0
const SPEED_LINES_MAX: float = 45.0
const SPEED_LINE_COUNT: int = 36
const COLOR_XP := Color(0.55, 0.85, 1.0)
const COLOR_HUNTER := Color(1.0, 0.35, 0.25)
const COLOR_PSI := PsiAbilities.COLOR_PSI
const COLOR_ULT := Ultimate.COLOR_ULT
const COLOR_OUTPOST := Color(1.0, 0.3, 0.22)
const COLOR_OUTPOST_TAKEN := Color(0.7, 0.72, 0.75, 0.6)
## Nazwa dzielnicy na starcie: tyle sekund (ostatnia sekunda = wygaszanie).
const DISTRICT_TIME: float = 5.0
const DISTRICT_CHECK: float = 0.5
const SLOT_KEYS: Array[String] = ["Z", "X"]
## Ile sekund po zdobyciu XP pasek pokazuje przyrost.
const XP_FLASH_TIME: float = 2.5

var _player: Player
var _contracts: ContractManager
var _base: ExtractionPoint
var _font: Font
var _hit_marker: float = 0.0
var _hit_marker_crit: bool = false
var _kill_marker: float = 0.0
var _damage_flash: float = 0.0
## Błysk trafienia w tarczę (cyjanowy brzeg ekranu) i pęknięcia tarczy (miganie paska).
var _shield_flash: float = 0.0
var _shield_break_flash: float = 0.0
## Ostatnie źródła obrażeń: pozycja i pozostały czas wyświetlania.
var _damage_sources: Array[Vector3] = []
var _damage_times: Array[float] = []
## Powiadomienia po lewej (łup, dostarczenie, strata): tekst, kolor, pozostały czas.
var _toast_texts: Array[String] = []
var _toast_colors: Array[Color] = []
var _toast_times: Array[float] = []
## Nazwa dzielnicy (z miasta, grupa „city”) i czas jej wyświetlania.
var _district: String = ""
var _district_time: float = 0.0
## Dzielnica pod graczem (`GrayboxCity.get_district_at`, sprawdzana co `DISTRICT_CHECK` s).
var _district_id: StringName = &""
var _district_check: float = 0.0
## Ostatnio zdobyte XP (sumowane, póki napis „+XP” jest widoczny).
var _xp_recent: int = 0
var _xp_flash: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_font = ThemeDB.fallback_font
	Inventory.mod_picked_up.connect(_on_mod_picked_up)
	Inventory.delivered.connect(_on_delivered)
	Inventory.carried_lost.connect(_on_carried_lost)
	Inventory.ammo_picked_up.connect(_on_ammo_picked_up)
	Inventory.shells_picked_up.connect(_on_shells_picked_up)
	Inventory.sniper_ammo_picked_up.connect(func(amount: int) -> void:
		if amount > 0:
			_toast("+%d naboi do SR-9" % amount, COLOR_CRIT))
	Inventory.recovered.connect(_on_recovered)
	Inventory.keycards_picked_up.connect(func(amount: int) -> void:
		_toast("+ PRZEPUSTKA KORPORACYJNA" + (" ×%d" % amount if amount > 1 else ""), COLOR_KEYCARD))
	Inventory.influence_gained.connect(_on_influence_gained)
	Inventory.collector_returned.connect(_on_collector_returned)
	Inventory.xp_gained.connect(_on_xp_gained)
	Inventory.ultimate_charged.connect(func(ready: bool) -> void:
		if ready:
			_toast("ULTIMATE GOTOWY · %s" % _ult_name(Inventory.get_ultimate()), COLOR_ULT))
	EventBus.contract_started.connect(_on_contract_started)
	EventBus.contract_completed.connect(_on_contract_completed)
	EventBus.contract_failed.connect(_on_contract_failed)
	EventBus.outpost_alarmed.connect(func(outpost: Node3D) -> void:
		_toast("ALARM · %s" % (outpost as Outpost).get_display_name(), COLOR_OUTPOST))
	EventBus.outpost_reinforced.connect(func(_outpost: Node3D, from: Node3D) -> void:
		_toast("POSIŁKI W DRODZE · drony z: %s" % (from as Outpost).get_display_name(), COLOR_OUTPOST))
	EventBus.outpost_captured.connect(func(outpost: Node3D) -> void:
		var data: OutpostData = (outpost as Outpost).data
		_toast("%s ZDOBYTY · +%d XP, +%d kr, +%d wpływów" % [(outpost as Outpost).get_display_name(),
				data.capture_xp, data.capture_credits, data.capture_influence], COLOR_CONTRACT))
	EventBus.container_opened.connect(func(container: Node3D) -> void:
		_toast("OTWARTO: %s" % (container as LootContainer).data.title, (container as LootContainer).data.color))
	EventBus.outpost_recaptured.connect(func(outpost: Node3D) -> void:
		_toast("KORPORACJA ODBIŁA: %s" % (outpost as Outpost).get_display_name(), COLOR_OUTPOST))


func _process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Player
		if _player != null:
			for weapon: Weapon in _player.get_all_weapons():
				weapon.hit_landed.connect(_on_hit_landed)
			_player.damaged.connect(_on_player_damaged)
			_player.shield.hit.connect(_on_shield_hit)
			_player.shield.broken.connect(_on_shield_broken)
			_player.katana.parried.connect(_on_parried)
			_player.katana.executed.connect(func(_enemy: Enemy) -> void:
				_toast("EGZEKUCJA · +%d gazu, +%d%% tarczy" % [roundi(MeleeWeapon.EXECUTE_GAS),
						roundi(MeleeWeapon.EXECUTE_SHIELD_FRACTION * 100.0)], MeleeWeapon.COLOR_EXECUTE))
			_player.psi.ability_failed.connect(_on_ability_failed)
			_player.ultimate.ultimate_failed.connect(func(id: StringName, reason: String) -> void:
				_toast("%s: %s" % [_ult_name(id), reason], COLOR_ULT))
			_player.ultimate.marks_fired.connect(func(shots: int, kills: int) -> void:
				_toast("ZNAKOWANIE · strzały: %d, zniszczone: %d" % [shots, kills], COLOR_ULT))
			_player.ultimate.cuts_finished.connect(func(cuts: int, kills: int) -> void:
				_toast("TYSIĄC CIĘĆ · cięcia: %d, zniszczone: %d" % [cuts, kills], COLOR_ULT))
			_player.ultimate.meteor_landed.connect(func(hits: int) -> void:
				_toast("METEOR · trafieni: %d" % hits, COLOR_ULT))
	if _contracts == null or not is_instance_valid(_contracts):
		_contracts = get_tree().get_first_node_in_group("contracts") as ContractManager
	if _base == null or not is_instance_valid(_base):
		_base = get_tree().get_first_node_in_group(ExtractionPoint.GROUP) as ExtractionPoint
	_hit_marker = maxf(0.0, _hit_marker - delta)
	_kill_marker = maxf(0.0, _kill_marker - delta)
	_damage_flash = maxf(0.0, _damage_flash - delta * 1.6)
	_shield_flash = maxf(0.0, _shield_flash - delta * 2.2)
	_shield_break_flash = maxf(0.0, _shield_break_flash - delta)
	_xp_flash = maxf(0.0, _xp_flash - delta)
	_district_check -= delta
	if _district_check <= 0.0 and _player != null:
		_district_check = DISTRICT_CHECK
		_update_district()
	_district_time = maxf(0.0, _district_time - delta)
	if _xp_flash <= 0.0:
		_xp_recent = 0
	for i: int in range(_toast_times.size() - 1, -1, -1):
		_toast_times[i] -= delta
		if _toast_times[i] <= 0.0:
			_toast_times.remove_at(i)
			_toast_texts.remove_at(i)
			_toast_colors.remove_at(i)
	for i: int in range(_damage_times.size() - 1, -1, -1):
		_damage_times[i] -= delta
		if _damage_times[i] <= 0.0:
			_damage_times.remove_at(i)
			_damage_sources.remove_at(i)
	queue_redraw()


func _draw() -> void:
	if _player == null:
		return
	var center: Vector2 = size * 0.5
	_draw_speed_lines(center)
	_draw_damage_vignette()
	_draw_dead_eye(center)
	_draw_psi_effects(center)
	_draw_ultimate_effects(center)
	_draw_damage_arcs(center)
	_draw_hunter_sense()
	_draw_execution_marks()
	_draw_crosshair(center)
	_draw_hit_markers(center)
	if _player.is_pendulum():
		_text(center + Vector2(-100, 80), "WAHADŁO", HORIZONTAL_ALIGNMENT_CENTER, 200, 18, COLOR_ACTIVE)
	var blade: KatanaThrow = _player.katana.get_thrown_blade()
	if blade != null and _player.current_weapon == _player.katana:
		_text(center + Vector2(-140, -150), "OSTRZE WRACA" if blade.is_returning() else "[R] PRZYWOŁAJ OSTRZE",
				HORIZONTAL_ALIGNMENT_CENTER, 280, 16, MeleeWeapon.COLOR_EDGE)
	if _player.is_slingshot_ready():
		_text(center + Vector2(-100, 104), "PROCA", HORIZONTAL_ALIGNMENT_CENTER, 200, 18, Color(1.0, 0.6, 0.25))
	for hook: GrappleHook in _player.get_hooks():
		_draw_hook_reticle(hook)
	_draw_gas_bar()
	_draw_psi()
	_draw_ultimate()
	_draw_xp_bar()
	_draw_health_bar()
	_draw_speed()
	_draw_ammo()
	_draw_reload(center)
	_draw_loot_status()
	_draw_toasts()
	_draw_base_prompt(center)
	_draw_contract()
	_draw_base_markers()
	_draw_outposts()
	_draw_boss_bar()
	_draw_district()
	_text(Vector2(24, 40), "FPS %d" % Engine.get_frames_per_second(), HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
			COLOR_TEXT)
	if DevCheats.any_active():
		_text(Vector2(40, 232.0) if Platform.is_mobile else Vector2(24, 66), "DEV · " + DevCheats.get_summary(),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1.0, 0.45, 0.4))


## Promienie przy brzegach ekranu w szybkim locie, zbiegające się w punkcie, do którego lecimy.
## Losowane co klatkę (migotanie = poczucie pędu), bez tekstur.
func _draw_speed_lines(center: Vector2) -> void:
	var strength: float = get_speed_lines_strength()
	if strength <= 0.0:
		return
	var focus: Vector2 = center
	var camera: Camera3D = _player.camera
	var ahead: Vector3 = camera.global_position + _player.velocity.normalized() * 10.0
	if not camera.is_position_behind(ahead):
		focus = center.lerp(camera.unproject_position(ahead), 0.6)
	var reach: float = size.length() * 0.6
	var inner: float = lerpf(0.62, 0.38, strength) * size.y
	for i: int in SPEED_LINE_COUNT:
		if randf() > lerpf(0.35, 1.0, strength):
			continue
		var angle: float = randf() * TAU
		var dir := Vector2(cos(angle), sin(angle))
		var start: float = inner + randf() * size.y * 0.25
		var length: float = randf_range(0.15, 0.45) * size.y * (0.6 + strength)
		var alpha: float = strength * randf_range(0.12, 0.35)
		draw_line(focus + dir * start, focus + dir * minf(start + length, reach), Color(1, 1, 1, alpha),
				randf_range(1.5, 3.5) * (0.7 + strength * 0.6), true)


## 0..1: siła linii prędkości (0 poniżej `SPEED_LINES_MIN`).
func get_speed_lines_strength() -> float:
	if _player == null:
		return 0.0
	return clampf((_player.velocity.length() - SPEED_LINES_MIN) / (SPEED_LINES_MAX - SPEED_LINES_MIN), 0.0, 1.0)


func _text(pos: Vector2, text: String, align: HorizontalAlignment, width: float, font_size: int,
		color: Color) -> void:
	draw_string_outline(_font, pos, text, align, width, font_size, 4, COLOR_OUTLINE)
	draw_string(_font, pos, text, align, width, font_size, color)


func _on_hit_landed(result: HitResult) -> void:
	if result.killed:
		_kill_marker = KILL_MARKER_TIME
	_hit_marker = HIT_MARKER_TIME
	_hit_marker_crit = result.is_crit


func _on_mod_picked_up(mod: ModItem) -> void:
	_toast("+ " + mod.get_display_name(Inventory.get_catalog()), mod.rarity.color)


func _on_influence_gained(amount: int, level_up: bool) -> void:
	_toast("WPŁYWY RUCHU OPORU +%d" % amount, COLOR_BASE)
	if level_up:
		_toast("RUCH OPORU ROŚNIE: POZIOM WPŁYWÓW %d" % Inventory.get_influence_level(), COLOR_CONTRACT)


func _on_collector_returned(mod_count: int, scrap: int, credits: int, keycards: int) -> void:
	_toast("ZBIERACZ DOSTARCZYŁ ŁUP DO SCHOWKA: " + _loot_text(mod_count, scrap, credits, keycards), COLOR_CACHE)


func _on_delivered(mod_count: int, scrap: int, credits: int) -> void:
	_toast("DOSTARCZONO DO BAZY: " + _loot_text(mod_count, scrap, credits), COLOR_ACTIVE)


func _on_carried_lost(mod_count: int, scrap: int, credits: int) -> void:
	_toast("UTRACONO ŁUP: " + _loot_text(mod_count, scrap, credits) + " — wróć po niego (jedna szansa)", COLOR_KILL)


func _on_recovered(mod_count: int, scrap: int, credits: int) -> void:
	_toast("ODZYSKANO ŁUP: " + _loot_text(mod_count, scrap, credits), COLOR_CACHE)


## Pasek zdrowia najbliższego ciężkiego mecha, który walczy z graczem.
func _draw_boss_bar() -> void:
	var boss: MechEnemy
	var best: float = 90.0
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var mech := node as MechEnemy
		if mech == null or not mech.is_alive() or not mech.is_alert:
			continue
		var dist: float = mech.global_position.distance_to(_player.global_position)
		if dist < best:
			best = dist
			boss = mech
	if boss == null:
		return
	var top: float = 250.0 if Platform.is_mobile else 140.0
	var rect := Rect2(Vector2(size.x * 0.5 - 300, top), Vector2(600, 14))
	draw_rect(rect, COLOR_BAR_BG)
	var fill: Rect2 = rect
	fill.size.x *= boss.get_health_ratio()
	draw_rect(fill, COLOR_ELITE if boss.is_elite else COLOR_KILL)
	draw_rect(rect, COLOR_IDLE, false, 1.0)
	var label: String = "CIĘŻKI MECH"
	var lost := PackedStringArray()
	if boss.blind:
		lost.append("ślepy")
	if not boss.has_rockets:
		lost.append("bez rakiet")
	if not boss.is_armed:
		lost.append("bez karabinu")
	if boss.crippled:
		lost.append("unieruchomiony")
	if not lost.is_empty():
		label += " · " + ", ".join(lost)
	_text(Vector2(rect.position.x, top - 8), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 20, COLOR_TEXT)


## Znacznik bazy (poza bazą; jaśniejszy, gdy niesiesz łup) i skrzynki z łupem po śmierci.
func _draw_base_markers() -> void:
	var cache: LootCache = LootCache.find(get_tree())
	if cache != null:
		_draw_world_marker(cache.global_position + Vector3.UP * 1.2, "TWÓJ ŁUP", COLOR_CACHE)
	if _base != null and not Inventory.in_base:
		var color: Color = COLOR_BASE if Inventory.has_carried() else Color(COLOR_BASE, 0.45)
		_draw_world_marker(_base.get_marker_position(), "BAZA", color)
	for safehouse: Safehouse in Safehouse.find_all(get_tree()):
		if safehouse.is_player_inside():
			continue
		if safehouse.is_unlocked():
			var open_color: Color = COLOR_BASE if Inventory.has_carried() else Color(COLOR_BASE, 0.45)
			_draw_world_marker(safehouse.get_marker_position(), safehouse.get_title(), open_color)
		elif _player.global_position.distance_to(safehouse.spawn_point) < LOCKED_SAFEHOUSE_RANGE:
			_draw_world_marker(safehouse.get_marker_position(), safehouse.get_title() + " (zamknięta)", COLOR_LOCKED)
	# Sieć informatorów (poziom 3): znaczniki ciężkich mechów.
	if Inventory.get_project_level(&"informants") >= 3:
		for node: Node in get_tree().get_nodes_in_group("enemies"):
			var mech := node as MechEnemy
			if mech != null and mech.is_alive() and not mech.is_alert:
				_draw_world_marker(mech.get_aim_point() + Vector3.UP * 2.5, "MECH", Color(COLOR_KILL, 0.7))


func _on_ammo_picked_up(amount: int) -> void:
	if amount > 0:
		_toast("+%d amunicji" % amount, COLOR_CRIT)


func _on_shells_picked_up(amount: int) -> void:
	if amount > 0:
		_toast("+%d naboi do strzelby" % amount, COLOR_CRIT)


func _loot_text(mod_count: int, scrap: int, credits: int, keycards: int = 0) -> String:
	var text: String = "%d mod. · %d złomu" % [mod_count, scrap]
	if credits > 0:
		text += " · %d kr" % credits
	if keycards > 0:
		text += " · %d przep." % keycards
	return text


func _on_contract_started(contract: RefCounted) -> void:
	_toast("ZLECENIE: " + (contract as Contract).get_title(), COLOR_CONTRACT)


func _on_contract_completed(contract: RefCounted) -> void:
	_toast("ZLECENIE WYKONANE — nagroda: " + (contract as Contract).get_reward_text(), COLOR_CONTRACT)
	_toast("Dowieź nagrodę do bazy!", COLOR_CONTRACT)


func _on_contract_failed(contract: RefCounted, reason: String) -> void:
	_toast("ZLECENIE NIEUDANE (%s): %s" % [reason, (contract as Contract).get_title()], COLOR_KILL)


## Aktywne zlecenie (status u góry + znacznik celu) albo sygnał do przyjęcia.
func _draw_contract() -> void:
	if _contracts == null or not is_instance_valid(_contracts):
		return
	var top: float = 150.0 if Platform.is_mobile else 60.0
	if _contracts.has_objective():
		var contract: Contract = _contracts.active
		_text(Vector2(size.x * 0.5 - 500, top), contract.get_title().to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 1000,
				26, COLOR_CONTRACT)
		_text(Vector2(size.x * 0.5 - 500, top + 32), _contracts.get_status_text(), HORIZONTAL_ALIGNMENT_CENTER, 1000,
				22, COLOR_TEXT)
		_draw_world_marker(_contracts.get_objective_position(), _contracts.get_objective_label(), COLOR_CONTRACT)
	elif _contracts.pending_signal != null:
		var signal_contract: Contract = _contracts.pending_signal
		var dist: float = _player.global_position.distance_to(signal_contract.site)
		var key: String = "przycisk PRZYJMIJ" if Platform.is_mobile else "[F] przyjmij"
		var line: String = "SYGNAŁ: %s · %d m — %s (%d s)" % [signal_contract.get_title(), roundi(dist), key,
				ceili(_contracts.signal_time_left)]
		var pulse: float = 0.7 + 0.3 * sin(Time.get_ticks_msec() * 0.008)
		_text(Vector2(size.x * 0.5 - 500, top), line, HORIZONTAL_ALIGNMENT_CENTER, 1000, 24,
				Color(COLOR_CONTRACT, pulse))
		_text(Vector2(size.x * 0.5 - 500, top + 30), "Nagroda: " + signal_contract.get_reward_text(),
				HORIZONTAL_ALIGNMENT_CENTER, 1000, 20, COLOR_TEXT)
		_draw_world_marker(signal_contract.site + Vector3.UP * 2.0, "SYGNAŁ", Color(COLOR_CONTRACT, 0.6))


## Znaczniki posterunków w zasięgu `OutpostData.marker_range`: czerwone (z liczbą maszyn), zdobyte szare.
func _draw_outposts() -> void:
	for outpost: Outpost in Outpost.find_all(get_tree()):
		var world: Vector3 = outpost.get_marker_position()
		if outpost.data == null or _player.global_position.distance_to(world) > outpost.data.marker_range:
			continue
		if outpost.contains(_player.global_position, 8.0) and not outpost.is_captured():
			continue
		if outpost.is_captured():
			_draw_world_marker(world, outpost.get_display_name() + " · ZDOBYTY", COLOR_OUTPOST_TAKEN)
		else:
			var label: String = "%s · %d" % [outpost.get_display_name(), outpost.get_alive_count()]
			if outpost.is_alarmed():
				label = "ALARM · " + label
			_draw_world_marker(world, label, Color(COLOR_OUTPOST, 0.85))


## Nazwa dzielnicy na starcie, u góry ekranu, z wygaszaniem.
## Nazwa dzielnicy na starcie i po wejściu do innej (Pustostany: `GrayboxCity.district_name`).
func _update_district() -> void:
	var city := get_tree().get_first_node_in_group("city") as GrayboxCity
	if city == null or city.get_world_plan() == null:
		return
	var id: StringName = city.get_district_at(_player.global_position)
	if id == &"" or id == _district_id:
		return
	_district_id = id
	_district = city.district_name if id == &"pustostany" else WorldPlan.district_name(id)
	_district_time = DISTRICT_TIME


func _draw_district() -> void:
	if _district_time <= 0.0:
		return
	var alpha: float = minf(1.0, _district_time) * minf(1.0, (DISTRICT_TIME - _district_time) * 2.0)
	var top: float = size.y * 0.2
	_text(Vector2(size.x * 0.5 - 500, top), _district, HORIZONTAL_ALIGNMENT_CENTER, 1000, 64,
			Color(COLOR_TEXT, alpha))
	_text(Vector2(size.x * 0.5 - 500, top + 44), "slumsy pod wieżami korporacji · posterunki: %d"
			% Outpost.find_all(get_tree()).size(), HORIZONTAL_ALIGNMENT_CENTER, 1000, 22, Color(COLOR_BASE, alpha * 0.9))


## Romb nad punktem w świecie z etykietą i odległością; poza ekranem przyklejony do krawędzi.
func _draw_world_marker(world: Vector3, label: String, color: Color) -> void:
	var camera: Camera3D = _player.camera
	var margin: float = 70.0
	# Punkt za kamerą albo w jej płaszczyźnie: kierunek z układu kamery (unproject daje odbicie lustrzane).
	var local: Vector3 = camera.global_transform.affine_inverse() * world
	var behind: bool = local.z > -0.05
	var pos: Vector2 = size * 0.5 + Vector2(-local.x, local.y) if behind else camera.unproject_position(world)
	var rect := Rect2(Vector2(margin, margin), size - Vector2(margin, margin) * 2.0)
	if behind or not rect.has_point(pos):
		var center: Vector2 = size * 0.5
		var dir: Vector2 = pos - center
		if behind:
			dir = -dir
		if dir.length_squared() < 1.0:
			dir = Vector2.DOWN
		var half: Vector2 = rect.size * 0.5
		var fit: float = minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
		pos = center + dir * fit
	var r: float = 12.0
	var diamond := PackedVector2Array([pos + Vector2(0, -r), pos + Vector2(r, 0), pos + Vector2(0, r),
			pos + Vector2(-r, 0)])
	draw_colored_polygon(diamond, Color(color, color.a * 0.35))
	diamond.append(diamond[0])
	draw_polyline(diamond, color, 3.0, true)
	var dist: float = _player.global_position.distance_to(world)
	_text(pos + Vector2(-150, r + 26), "%s · %d m" % [label, roundi(dist)], HORIZONTAL_ALIGNMENT_CENTER, 300, 20,
			color)


func _toast(text: String, color: Color) -> void:
	_toast_texts.append(text)
	_toast_colors.append(color)
	_toast_times.append(TOAST_TIME)
	if _toast_texts.size() > MAX_TOASTS:
		_toast_texts.pop_front()
		_toast_colors.pop_front()
		_toast_times.pop_front()


func _draw_loot_status() -> void:
	if not Inventory.has_carried():
		return
	var y: float = 200.0 if Platform.is_mobile else size.y - 170.0
	var text: String = "NIESIESZ: %s — dostarcz do bazy" % _loot_text(Inventory.carried_mods.size(),
			Inventory.carried_scrap, Inventory.carried_credits, Inventory.carried_keycards)
	_text(Vector2(40, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, COLOR_ACTIVE)


func _draw_toasts() -> void:
	var y: float = 260.0 if Platform.is_mobile else size.y * 0.42
	for i: int in _toast_texts.size():
		var alpha: float = clampf(_toast_times[i] / 0.5, 0.0, 1.0)
		_text(Vector2(40, y + i * 32.0), _toast_texts[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 22,
				Color(_toast_colors[i], alpha))


func _draw_base_prompt(center: Vector2) -> void:
	var container: LootContainer = LootContainer.find_target(get_tree())
	if container != null:
		_draw_container_prompt(center, container)
		return
	var safehouse: Safehouse = Safehouse.find_current(get_tree())
	if safehouse != null and not safehouse.is_unlocked():
		_draw_locked_prompt(center, safehouse)
		return
	if not Inventory.in_base:
		return
	var hint: String
	if Inventory.in_safehouse:
		hint = "KRYJÓWKA — przycisk BAZA: zaopatrzenie" if Platform.is_mobile \
				else "KRYJÓWKA — [F] zaopatrzenie · łup dostarczony"
	elif Merchant.find_near(_player) != null:
		hint = "HANDLARZ — przycisk BAZA" if Platform.is_mobile else "HANDLARZ — [F] HANDEL"
	else:
		hint = "BAZA OPORU — przycisk BAZA" if Platform.is_mobile \
				else "BAZA OPORU — [F] warsztat · zlecenia · handlarz"
	_text(center + Vector2(-300, 140), hint, HORIZONTAL_ALIGNMENT_CENTER, 600, 24, COLOR_ACTIVE)


## Skrzynka z łupem przed graczem: nazwa, zamek albo podpowiedź i pierścień postępu trzymania.
func _draw_container_prompt(center: Vector2, container: LootContainer) -> void:
	var blocked: bool = not container.get_block_reason().is_empty()
	var color: Color = COLOR_IDLE if blocked else container.data.color
	_text(center + Vector2(-450, 140), container.get_prompt(), HORIZONTAL_ALIGNMENT_CENTER, 900, 24, color)
	var progress: float = container.get_progress()
	if progress > 0.0:
		draw_arc(center, 34.0, 0.0, TAU, 48, COLOR_BAR_BG, 6.0, true)
		draw_arc(center, 34.0, -PI * 0.5, -PI * 0.5 + TAU * progress, 48, color, 6.0, true)


## Zamknięta kryjówka: wymagania i przycisk otwarcia (albo powód, czemu się nie da).
func _draw_locked_prompt(center: Vector2, safehouse: Safehouse) -> void:
	var reason: String = Inventory.safehouse_block_reason(safehouse.index)
	var key: String = "przycisk OTWÓRZ" if Platform.is_mobile else "[F]"
	_text(center + Vector2(-450, 140), "%s (zamknięta) — %s otwórz: %s" % [safehouse.get_title(), key,
			safehouse.get_requirements_text()], HORIZONTAL_ALIGNMENT_CENTER, 900, 24, COLOR_ACTIVE)
	var line: String = "Płacisz ze schowka: kredyty i przepustki korporacyjne." if reason == "" else reason.to_upper()
	_text(center + Vector2(-450, 172), line, HORIZONTAL_ALIGNMENT_CENTER, 900, 20,
			COLOR_TEXT if reason == "" else COLOR_KILL)


func _on_player_damaged(amount: float, from: Vector3) -> void:
	if amount > 0.0:
		_damage_flash = minf(1.0, _damage_flash + 0.45)
	_damage_sources.append(from)
	_damage_times.append(DAMAGE_ARC_TIME)


func _on_shield_hit(_absorbed: float) -> void:
	_shield_flash = minf(1.0, _shield_flash + 0.5)


func _on_parried(_source: Node3D) -> void:
	_toast("PARADA! KONTRA GOTOWA" if _player.katana.has_riposte() else "PARADA!", COLOR_CRIT)


func _on_xp_gained(amount: int, level_up: bool) -> void:
	_xp_recent += amount
	_xp_flash = XP_FLASH_TIME
	if level_up:
		_toast("AWANS: POZIOM %d · punkty rozwoju do wydania w bazie (ROZWÓJ): %d" % [Inventory.get_level(),
				Inventory.get_skill_points()], COLOR_XP)


## Pasek doświadczenia: poziom postaci, postęp do następnego i świeżo zdobyte XP.
func _draw_xp_bar() -> void:
	var tree: SkillTreeData = Inventory.get_skill_tree()
	var level: int = Inventory.get_level()
	var rect := Rect2(Vector2(40, 56.0) if Platform.is_mobile else Vector2(size.x * 0.5 - 260.0, size.y - 22.0),
			Vector2(520 if not Platform.is_mobile else 320, 6))
	draw_rect(rect, COLOR_BAR_BG)
	var ratio: float = 1.0
	if level < tree.max_level:
		ratio = float(Inventory.xp - tree.get_total_for(level)) / float(maxi(1, tree.get_step(level)))
	draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(ratio, 0.0, 1.0), rect.size.y)),
			COLOR_XP.lightened(0.4) if _xp_flash > XP_FLASH_TIME - 0.3 else COLOR_XP)
	var label: String = "POZ. %d" % level
	var points: int = Inventory.get_skill_points()
	if points > 0:
		label += " · PUNKTY: %d" % points
	if _xp_recent > 0:
		label += "   +%d XP" % _xp_recent
	_text(rect.position + Vector2(0, -6), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
			COLOR_XP if points > 0 or _xp_recent > 0 else COLOR_IDLE)


## Zmysł łowcy: przy celowaniu bronią palną narożniki wokół wrogów w zasięgu, także za ścianami.
func _draw_hunter_sense() -> void:
	var weapon := _player.current_weapon as HitscanWeapon
	if weapon == null:
		return
	var reach: float = weapon.get_hunter_sense_range()
	if reach <= 0.0:
		return
	var camera: Camera3D = _player.camera
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_alive():
			continue
		var point: Vector3 = enemy.get_aim_point()
		var dist: float = camera.global_position.distance_to(point)
		if dist > reach or camera.is_position_behind(point):
			continue
		var pos: Vector2 = camera.unproject_position(point)
		var half: float = clampf(900.0 / maxf(dist, 1.0), 14.0, 70.0)
		var color: Color = COLOR_ELITE if enemy.is_elite else COLOR_HUNTER
		color.a = lerpf(1.0, 0.45, dist / reach)
		var arm: float = half * 0.4
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var c: Vector2 = pos + corner * half
			draw_line(c, c - Vector2(corner.x * arm, 0), color, 2.5, true)
			draw_line(c, c - Vector2(0, corner.y * arm), color, 2.5, true)


## Egzekucja: czerwone krzyżyki nad wrogami, których zabije jedno cięcie.
func _draw_execution_marks() -> void:
	var katana := _player.current_weapon as MeleeWeapon
	if katana == null:
		return
	var camera: Camera3D = _player.camera
	for enemy: Enemy in katana.get_execution_targets():
		var point: Vector3 = enemy.get_aim_point()
		var pos: Vector2 = camera.unproject_position(point)
		var dist: float = camera.global_position.distance_to(point)
		var half: float = clampf(260.0 / maxf(dist, 1.0), 8.0, 26.0)
		for axis: Vector2 in [Vector2(1, 1), Vector2(1, -1)]:
			draw_line(pos - axis * half, pos + axis * half, COLOR_OUTLINE, 5.0, true)
			draw_line(pos - axis * half, pos + axis * half, MeleeWeapon.COLOR_EXECUTE, 2.5, true)


func _on_shield_broken() -> void:
	_shield_break_flash = 1.0
	_toast("TARCZA PĘKŁA", COLOR_SHIELD)


func _draw_crosshair(center: Vector2) -> void:
	var katana := _player.current_weapon as MeleeWeapon
	if katana != null:
		_draw_melee_crosshair(center, katana)
		return
	var weapon: HitscanWeapon = _player.get_firearm()
	if weapon.is_scoped():
		# Luneta: krzyż celowniczy jest w masce lunety.
		return
	var half_fov: float = deg_to_rad(_player.camera.fov * 0.5)
	var spread_px: float = tan(deg_to_rad(weapon.get_spread_deg())) / tan(half_fov) * size.y * 0.5
	if weapon.data.pellets > 1:
		# Strzelba: okrąg = stożek śrutu.
		draw_arc(center, spread_px, 0.0, TAU, 48, COLOR_OUTLINE, 4.0, true)
		draw_arc(center, spread_px, 0.0, TAU, 48, COLOR_TEXT, 2.0, true)
		draw_circle(center, 2.0, COLOR_TEXT)
		return
	var gap: float = 4.0 + spread_px
	var length: float = 8.0 if weapon.is_aiming else 12.0
	for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(center + dir * gap, center + dir * (gap + length), COLOR_OUTLINE, 4.0, true)
		draw_line(center + dir * gap, center + dir * (gap + length), COLOR_TEXT, 2.0, true)
	draw_circle(center, 1.5, COLOR_TEXT)


func _draw_hit_markers(center: Vector2) -> void:
	if _kill_marker > 0.0:
		var t: float = _kill_marker / KILL_MARKER_TIME
		var inner: float = 10.0 + (1.0 - t) * 8.0
		var color := Color(COLOR_KILL, t)
		for dir: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var d: Vector2 = dir.normalized()
			draw_line(center + d * inner, center + d * (inner + 16.0), Color(COLOR_OUTLINE, t), 6.0, true)
			draw_line(center + d * inner, center + d * (inner + 16.0), color, 3.5, true)
	elif _hit_marker > 0.0:
		var t: float = _hit_marker / HIT_MARKER_TIME
		var color: Color = COLOR_CRIT if _hit_marker_crit else Color.WHITE
		color.a = t
		var inner: float = 8.0
		var outer: float = 15.0 if _hit_marker_crit else 13.0
		for dir: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var d: Vector2 = dir.normalized()
			draw_line(center + d * inner, center + d * outer, Color(COLOR_OUTLINE, t), 5.0, true)
			draw_line(center + d * inner, center + d * outer, color, 2.5, true)


func _draw_damage_vignette() -> void:
	var low_health: float = clampf(1.0 - _player.health.get_ratio() / 0.4, 0.0, 1.0) * 0.5
	var strength: float = maxf(_damage_flash, low_health)
	_draw_vignette(COLOR_SHIELD, _shield_flash * 0.8)
	_draw_vignette(COLOR_DAMAGE, strength)


## Martwe oko: chłodna winieta i napis, gdy czas zwalnia.
func _draw_dead_eye(center: Vector2) -> void:
	var strength: float = _player.get_dead_eye_strength()
	if strength <= 0.01:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.25, 0.45, 0.75, 0.1 * strength))
	_draw_vignette(Color(0.35, 0.65, 1.0), strength * 2.6)
	_text(Vector2(center.x - 150.0, 90.0), "MARTWE OKO", HORIZONTAL_ALIGNMENT_CENTER, 300, 22,
			Color(0.55, 0.85, 1.0, strength))


## Psionika progu III: chodzenie po ścianie (licznik, fioletowa winieta) i przejęta maszyna (znacznik z czasem).
func _draw_psi_effects(center: Vector2) -> void:
	var psi: PsiAbilities = _player.psi
	if psi.is_gravity_walk():
		if _player.is_wall_walking():
			_draw_vignette(COLOR_PSI, 0.8)
		_text(Vector2(center.x - 150.0, 118.0), "GRAWITACJA %.1f s" % psi.get_gravity_left(),
				HORIZONTAL_ALIGNMENT_CENTER, 300, 18, COLOR_PSI)
	var machine: Enemy = psi.get_hijacked()
	if machine == null:
		return
	var camera: Camera3D = _player.camera
	var point: Vector3 = machine.get_aim_point() + Vector3.UP * 0.9
	if not camera.is_position_behind(point):
		var pos: Vector2 = camera.unproject_position(point)
		draw_arc(pos, 16.0, -PI * 0.5, -PI * 0.5 + TAU * machine.get_hijack_ratio(), 32, COLOR_PSI, 3.0, true)
		_text(pos + Vector2(-100, -24), "PRZEJĘTA · %.1f s" % machine.get_hijack_left(), HORIZONTAL_ALIGNMENT_CENTER,
				200, 15, COLOR_PSI)
	var target: Enemy = machine.get_ally_target()
	if target != null and not camera.is_position_behind(target.get_aim_point()):
		var tpos: Vector2 = camera.unproject_position(target.get_aim_point())
		draw_line(tpos + Vector2(-9, -9), tpos + Vector2(9, 9), COLOR_PSI, 2.0, true)
		draw_line(tpos + Vector2(-9, 9), tpos + Vector2(9, -9), COLOR_PSI, 2.0, true)


## Ultimate w toku: winieta, napis z czasem, znaczniki celów.
func _draw_ultimate_effects(center: Vector2) -> void:
	var ult: Ultimate = _player.ultimate
	var phase: Ultimate.Phase = ult.get_phase()
	if phase == Ultimate.Phase.NONE:
		return
	var title: String = ""
	match phase:
		Ultimate.Phase.TIME_SLOW:
			draw_rect(Rect2(Vector2.ZERO, size), Color(COLOR_ULT, 0.05))
			_draw_vignette(COLOR_ULT, 1.6)
			title = "SPOWOLNIENIE CZASU"
		Ultimate.Phase.MARKING:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.6, 0.1, 0.05, 0.12))
			_draw_vignette(Ultimate.COLOR_MARK, 2.4)
			title = "ZNAKOWANIE %d/%d" % [ult.get_marks().size(), ult.get_max_marks()]
			_text(Vector2(center.x - 250.0, 146.0), "puść [V] = seria · ogień = kolejny znacznik",
					HORIZONTAL_ALIGNMENT_CENTER, 500, 16, COLOR_TEXT)
		Ultimate.Phase.FIRING:
			_draw_vignette(Ultimate.COLOR_MARK, 1.2)
		Ultimate.Phase.CUTTING, Ultimate.Phase.RETURNING:
			_draw_vignette(MeleeWeapon.COLOR_EDGE, 2.0)
			title = "TYSIĄC CIĘĆ"
		Ultimate.Phase.METEOR_LAUNCH, Ultimate.Phase.METEOR_AIM:
			_draw_vignette(COLOR_ULT, 1.4)
			title = "METEOR"
			if phase == Ultimate.Phase.METEOR_AIM:
				_text(Vector2(center.x - 250.0, 146.0), "wskaż cel · ogień albo [V] = uderzenie",
						HORIZONTAL_ALIGNMENT_CENTER, 500, 16, COLOR_TEXT)
	if title != "":
		_text(Vector2(center.x - 200.0, 96.0), title, HORIZONTAL_ALIGNMENT_CENTER, 400, 24, COLOR_ULT)
		if phase == Ultimate.Phase.TIME_SLOW or phase == Ultimate.Phase.MARKING or phase == Ultimate.Phase.METEOR_AIM:
			var bar := Rect2(Vector2(center.x - 120.0, 108.0), Vector2(240, 5))
			draw_rect(bar, COLOR_BAR_BG)
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * ult.get_time_ratio(), bar.size.y)), COLOR_ULT)
	_draw_marks()


## Znaczniki Znakowania celów: romb na części, liczba, gdy na jednej części jest kilka.
func _draw_marks() -> void:
	var camera: Camera3D = _player.camera
	var counts: Dictionary = {}
	for mark: Dictionary in _player.ultimate.get_marks():
		var part := mark["part"] as EnemyPart
		if part == null or not is_instance_valid(part):
			continue
		counts[part] = int(counts.get(part, 0)) + 1
	for key: Variant in counts.keys():
		var part := key as EnemyPart
		var point: Vector3 = part.global_position
		if camera.is_position_behind(point):
			continue
		var pos: Vector2 = camera.unproject_position(point)
		var r: float = 11.0
		var diamond := PackedVector2Array([pos + Vector2(0, -r), pos + Vector2(r, 0), pos + Vector2(0, r),
				pos + Vector2(-r, 0), pos + Vector2(0, -r)])
		draw_polyline(diamond, COLOR_OUTLINE, 5.0, true)
		draw_polyline(diamond, Ultimate.COLOR_MARK, 2.5, true)
		draw_circle(pos, 2.5, Ultimate.COLOR_MARK)
		var count: int = int(counts[key])
		if count > 1:
			_text(pos + Vector2(r + 2, -r), "×%d" % count, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Ultimate.COLOR_MARK)


## Pasek ultimate (wspólny ładunek z walki) z nazwą wybranego; świeci, gdy gotowy.
func _draw_ultimate() -> void:
	var id: StringName = Inventory.get_ultimate()
	if id == &"":
		return
	var ult: Ultimate = _player.ultimate
	var ready: bool = Inventory.is_ultimate_ready()
	var active: bool = ult.is_active()
	var fill: float = ult.get_time_ratio() if active else Inventory.get_ultimate_ratio()
	if Platform.is_mobile:
		var rect := Rect2(Vector2(40, 124.0), Vector2(320, 7))
		draw_rect(rect, COLOR_BAR_BG)
		draw_rect(Rect2(rect.position, Vector2(rect.size.x * fill, rect.size.y)), COLOR_ULT)
		draw_rect(rect, Color.WHITE if ready else COLOR_IDLE, false, 2.0 if ready else 1.0)
		_text(rect.position + Vector2(rect.size.x + 12, 8), "ULT" if not ready else "ULT ✔",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 16, COLOR_ULT)
		return
	var box := Rect2(Vector2(830, size.y - 78.0), Vector2(230, 40))
	draw_rect(box, COLOR_BAR_BG)
	draw_rect(Rect2(box.position, Vector2(box.size.x * fill, box.size.y)), Color(COLOR_ULT, 0.45 if ready or active else 0.25))
	var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
	var border: Color = COLOR_ULT.lerp(Color.WHITE, pulse * 0.6) if ready else COLOR_IDLE
	draw_rect(box, border, false, 3.0 if ready else 1.0)
	var label: String = "[V] %s" % _ult_name(id)
	if not ready and not active:
		label += " %d%%" % floori(Inventory.get_ultimate_ratio() * 100.0)
	_slot_icon(box, GameTextures.skill_icon(id), Color.WHITE if ready or active else Color(1, 1, 1, 0.55))
	_text(box.position + Vector2(44, 26), label, HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 48, 16,
			Color.WHITE if ready or active else COLOR_TEXT)


## Ikona zdolności (I12) w lewej części pola slotu.
func _slot_icon(box: Rect2, icon: Texture2D, tint: Color) -> void:
	if icon == null:
		return
	draw_texture_rect(icon, Rect2(box.position + Vector2(3, 3), Vector2(box.size.y - 6, box.size.y - 6)), false, tint)


func _ult_name(id: StringName) -> String:
	return Ultimate.SHORT_NAMES.get(id, "ULTIMATE") as String


## Wypełnienie slotu zdolności działającej przez czas (0 = nie działa).
func _timed_ratio(psi: PsiAbilities, id: StringName) -> float:
	if id == PsiAbilities.GRAVITY:
		return psi.get_gravity_ratio()
	if id == PsiAbilities.HIJACK:
		var machine: Enemy = psi.get_hijacked()
		return machine.get_hijack_ratio() if machine != null else 0.0
	if id == PsiAbilities.BLACK_HOLE:
		var hole: PsiBlackHole = psi.get_black_hole()
		return hole.get_time_left() / psi.get_data().bh_duration if hole != null else 0.0
	return 0.0


func _draw_vignette(base: Color, strength: float) -> void:
	if strength <= 0.01:
		return
	var steps: int = 10
	var depth: float = minf(size.x, size.y) * 0.22
	for i: int in steps:
		var t: float = float(i) / steps
		var color := Color(base, strength * 0.09 * (1.0 - t))
		var inset: float = depth * t
		var thickness: float = depth / steps
		draw_rect(Rect2(inset, inset, size.x - inset * 2.0, thickness), color)
		draw_rect(Rect2(inset, size.y - inset - thickness, size.x - inset * 2.0, thickness), color)
		draw_rect(Rect2(inset, inset + thickness, thickness, size.y - (inset + thickness) * 2.0), color)
		draw_rect(Rect2(size.x - inset - thickness, inset + thickness, thickness,
				size.y - (inset + thickness) * 2.0), color)


func _draw_damage_arcs(center: Vector2) -> void:
	for i: int in _damage_sources.size():
		var to_source: Vector3 = _damage_sources[i] - _player.global_position
		var local: Vector3 = _player.global_basis.inverse() * to_source
		# 0 = przód (góra ekranu), rośnie zgodnie z ruchem wskazówek zegara.
		var angle: float = atan2(local.x, -local.z) - PI * 0.5
		var alpha: float = _damage_times[i] / DAMAGE_ARC_TIME
		var radius: float = 150.0
		draw_arc(center, radius, angle - 0.32, angle + 0.32, 24, Color(COLOR_OUTLINE, alpha), 10.0, true)
		draw_arc(center, radius, angle - 0.3, angle + 0.3, 24, Color(COLOR_DAMAGE, alpha), 6.0, true)


func _draw_hook_reticle(hook: GrappleHook) -> void:
	var camera: Camera3D = _player.camera
	var point: Vector3 = camera.global_position + hook.get_aim_direction() * 20.0
	if camera.is_position_behind(point):
		return
	var pos: Vector2 = camera.unproject_position(point)
	var attached: bool = hook.is_attached()
	var color: Color = COLOR_ACTIVE if (hook.has_target or attached) else COLOR_IDLE
	var s: float = RETICLE_SIZE
	var c: float = 6.0
	var width: float = 3.0 if attached else 2.0
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var p: Vector2 = pos + corner * s
		draw_line(p, p - Vector2(corner.x * c, 0), color, width, true)
		draw_line(p, p - Vector2(0, corner.y * c), color, width, true)
	if attached:
		draw_circle(pos, 4.0, color)
	elif hook.has_target:
		draw_circle(pos, 2.0, color)
	var text: String = "%dm" % roundi(hook.get_display_distance()) if (hook.has_target or attached) else "--"
	# Hak w wroga: nazwa tego, co linka zrobi (albo czas jazdy na maszynie).
	var enemy: Enemy = hook.anchor_enemy if attached else hook.target_enemy
	if enemy != null and is_instance_valid(enemy):
		var combat: HookCombat = _player.hook_combat
		var label: String = HookCombat.MODE_LABELS.get(combat.get_mode(enemy), "") as String
		if attached and combat.get_ridden() == enemy:
			label = "JAZDA %.1f s" % combat.get_ride_left()
		elif attached and combat.get_pulled() == enemy:
			label = "PRZYCIĄGANIE"
		if label != "":
			color = HookCombat.COLOR_HOOK.lightened(0.2)
			draw_arc(pos, s * 0.75, 0.0, TAU, 24, color, 2.0, true)
			_text(pos + Vector2(-90, -s - 10), label, HORIZONTAL_ALIGNMENT_CENTER, 180, 16, color)
	_text(pos + Vector2(-40, s + 24), text, HORIZONTAL_ALIGNMENT_CENTER, 80, 20, color)


func _on_ability_failed(id: StringName, reason: String) -> void:
	var title: String = PsiAbilities.SHORT_NAMES.get(id, "ZDOLNOŚĆ") as String
	_toast("%s: %s" % [title, reason], COLOR_PSI)


## Pasek psi-energii i sloty aktywnych zdolności (z odnowieniem); tylko gdy jakaś zdolność jest w slocie.
func _draw_psi() -> void:
	var psi: PsiAbilities = _player.psi
	if not psi.has_abilities():
		return
	var rect := Rect2(Vector2(40, 110.0) if Platform.is_mobile else Vector2(40, size.y - 30.0), Vector2(320, 7))
	draw_rect(rect, COLOR_BAR_BG)
	draw_rect(Rect2(rect.position, Vector2(rect.size.x * psi.get_ratio(), rect.size.y)), COLOR_PSI)
	draw_rect(rect, COLOR_IDLE, false, 1.0)
	_text(rect.position + Vector2(rect.size.x + 12, 8), "PSI %d" % floori(psi.energy), HORIZONTAL_ALIGNMENT_LEFT, -1,
			16, COLOR_PSI)
	if Platform.is_mobile:
		return
	# Sloty: nazwa, klawisz, zaciemnienie odnowienia; przygaszone, gdy brakuje energii.
	for slot: int in Inventory.ABILITY_SLOTS:
		var id: StringName = Inventory.get_ability(slot)
		var box := Rect2(Vector2(440 + slot * 190, size.y - 78.0), Vector2(180, 40))
		draw_rect(box, COLOR_BAR_BG)
		if id == &"":
			draw_rect(box, COLOR_IDLE, false, 1.0)
			_text(box.position + Vector2(10, 26), "[%s] —" % SLOT_KEYS[slot], HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
					COLOR_IDLE)
			continue
		var timed: float = _timed_ratio(psi, id)
		if psi.get_active() == id or timed > 0.0:
			# Trzymana (albo działająca z czasem) zdolność: jasne wypełnienie z pozostałym czasem i liczbą
			# złapanych pocisków.
			var fill: float = timed if timed > 0.0 else psi.get_active_ratio()
			draw_rect(Rect2(box.position, Vector2(box.size.x * fill, box.size.y)), Color(COLOR_PSI, 0.45))
			draw_rect(box, Color.WHITE, false, 2.0)
			var active_label: String = "[%s] %s" % [SLOT_KEYS[slot], PsiAbilities.SHORT_NAMES.get(id, String(id)) as String]
			if id == PsiAbilities.BARRIER:
				active_label += " · %d" % psi.get_caught_count()
			_slot_icon(box, GameTextures.skill_icon(id), Color.WHITE)
			_text(box.position + Vector2(44, 26), active_label, HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 48, 16, Color.WHITE)
			continue
		var cooldown: float = psi.get_cooldown_left(id)
		if cooldown > 0.0:
			var t: float = cooldown / psi.get_cooldown(id)
			draw_rect(Rect2(box.position, Vector2(box.size.x * t, box.size.y)), Color(COLOR_PSI, 0.25))
		var ready: bool = psi.get_block_reason(id) == ""
		draw_rect(box, COLOR_PSI if ready else COLOR_IDLE, false, 2.0 if ready else 1.0)
		var label: String = "[%s] %s" % [SLOT_KEYS[slot], PsiAbilities.SHORT_NAMES.get(id, String(id)) as String]
		_slot_icon(box, GameTextures.skill_icon(id), Color.WHITE if ready else Color(1, 1, 1, 0.45))
		_text(box.position + Vector2(44, 26), label, HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 48, 16,
				COLOR_TEXT if ready else COLOR_IDLE)


func _draw_gas_bar() -> void:
	# Na telefonie dół ekranu zajmuje sterowanie dotykowe, więc pasek idzie na górę.
	var y: float = 90.0 if Platform.is_mobile else size.y - 56.0
	var rect := Rect2(Vector2(40, y), Vector2(320, 14))
	draw_rect(rect, COLOR_BAR_BG)
	var fill: Rect2 = rect
	fill.size.x *= _player.gas / _player.gas_max
	var color: Color = COLOR_ACTIVE.lightened(0.3) if _player.is_boosting else COLOR_ACTIVE
	draw_rect(fill, color)
	draw_rect(rect, COLOR_IDLE, false, 1.0)
	_text(rect.position + Vector2(0, -10), "GAZ", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, COLOR_TEXT)


func _draw_health_bar() -> void:
	var y: float = 140.0 if Platform.is_mobile else size.y - 110.0
	var rect := Rect2(Vector2(40, y), Vector2(320, 18))
	draw_rect(rect, COLOR_BAR_BG)
	var fill: Rect2 = rect
	var ratio: float = _player.health.get_ratio()
	fill.size.x *= ratio
	draw_rect(fill, COLOR_HEALTH if ratio > 0.35 else COLOR_KILL)
	draw_rect(rect, COLOR_IDLE, false, 1.0)
	_text(rect.position + Vector2(0, -10), "ZDROWIE  %d" % ceili(_player.health.health),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 18, COLOR_TEXT)
	_draw_shield_bar(Vector2(40, y + 52.0) if Platform.is_mobile else Vector2(40, y - 44.0))
	# Zapasy od handlarza: apteczki i kanistry gazu.
	var supplies: String = "APTECZKI %d · KANISTRY %d" % [Inventory.medkits, Inventory.gas_cans]
	if not Platform.is_mobile:
		supplies = "APTECZKI %d [H] · KANISTRY %d [G]" % [Inventory.medkits, Inventory.gas_cans]
	var any: bool = Inventory.medkits > 0 or Inventory.gas_cans > 0
	_text(rect.position + Vector2(rect.size.x + 16, 16), supplies, HORIZONTAL_ALIGNMENT_LEFT, -1, 18,
			COLOR_TEXT if any else COLOR_IDLE)


## Pasek tarczy energetycznej (cyjan): miga po pęknięciu, pulsuje podczas odnowy.
func _draw_shield_bar(origin: Vector2) -> void:
	var shield: EnergyShield = _player.shield
	var rect := Rect2(origin, Vector2(320, 10))
	draw_rect(rect, COLOR_BAR_BG)
	var fill: Rect2 = rect
	fill.size.x *= shield.get_ratio()
	var color: Color = COLOR_SHIELD
	if shield.is_recharging():
		color = color.lightened(0.25 + 0.2 * sin(Time.get_ticks_msec() * 0.012))
	draw_rect(fill, color)
	if _shield_break_flash > 0.0:
		draw_rect(rect, Color(COLOR_SHIELD, _shield_break_flash * 0.6))
	draw_rect(rect, COLOR_IDLE, false, 1.0)
	_text(rect.position + Vector2(0, -8), "TARCZA  %d" % ceili(shield.shield),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 16, COLOR_SHIELD if shield.shield > 0.0 else COLOR_IDLE)


func _draw_melee_crosshair(center: Vector2, katana: MeleeWeapon) -> void:
	# Łuki po bokach; przy bloku rozsuwają się i robią pomarańczowe.
	var radius: float = 22.0 if katana.is_aiming else 14.0
	var color: Color = COLOR_ACTIVE if katana.is_aiming else COLOR_TEXT
	if katana.is_parrying():
		color = Color.WHITE
	elif katana.has_riposte():
		# Kontra czeka: pulsujący biały okrąg.
		var pulse: float = 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.02)
		draw_arc(center, 30.0, 0.0, TAU, 40, COLOR_OUTLINE, 5.0, true)
		draw_arc(center, 30.0, 0.0, TAU, 40, Color(1, 1, 1, pulse), 2.5, true)
	elif not katana.is_aiming and (katana.can_air_slash() or katana.is_air_slashing()):
		# Cięcie w locie gotowe: pełny pomarańczowy okrąg.
		draw_arc(center, 26.0, 0.0, TAU, 40, COLOR_OUTLINE, 5.0, true)
		draw_arc(center, 26.0, 0.0, TAU, 40, COLOR_ACTIVE, 2.5, true)
	var charge: float = katana.get_charge_ratio()
	if charge >= 0.0:
		# Ładowany cios: pierścień wypełnia się, kreska = próg ciosu, pełny = biały.
		var full: bool = charge >= 1.0
		var ring_color: Color = Color.WHITE if full else COLOR_ACTIVE
		draw_arc(center, 34.0, 0.0, TAU, 48, COLOR_OUTLINE, 6.0, true)
		draw_arc(center, 34.0, -PI * 0.5, -PI * 0.5 + TAU * charge, 48, ring_color, 3.5, true)
		var tick_angle: float = -PI * 0.5 + TAU * MeleeWeapon.CHARGE_MIN / MeleeWeapon.CHARGE_TIME
		var tick_dir := Vector2(cos(tick_angle), sin(tick_angle))
		draw_line(center + tick_dir * 29.0, center + tick_dir * 39.0, COLOR_TEXT, 2.0, true)
	if katana.has_chain():
		_text(center + Vector2(-100, 44), "ŁAŃCUCH", HORIZONTAL_ALIGNMENT_CENTER, 200, 16, COLOR_CRIT)
	for side: float in [0.0, PI]:
		draw_arc(center, radius, side - 0.6, side + 0.6, 12, COLOR_OUTLINE, 4.0, true)
		draw_arc(center, radius, side - 0.6, side + 0.6, 12, color, 2.0, true)
	draw_circle(center, 2.0, COLOR_TEXT)


func _draw_ammo() -> void:
	var pos := Vector2(size.x - 240, 70.0 if Platform.is_mobile else size.y - 44.0)
	var katana := _player.current_weapon as MeleeWeapon
	if katana != null:
		_text(pos, katana.get_display_name(), HORIZONTAL_ALIGNMENT_RIGHT, 220, 36, COLOR_TEXT)
		var mult: float = katana.get_speed_mult()
		if mult > 1.05:
			# Premia za prędkość: cięcie z rozpędu boli bardziej.
			var bonus_color: Color = COLOR_CRIT if mult > 1.5 else COLOR_TEXT
			_text(pos + Vector2(0, -50), "PĘD ×%.1f" % mult, HORIZONTAL_ALIGNMENT_RIGHT, 220, 22, bonus_color)
		return
	var weapon: HitscanWeapon = _player.get_firearm()
	var empty: bool = weapon.ammo_in_magazine == 0
	var low: bool = weapon.ammo_in_magazine <= weapon.data.magazine_size / 4
	var color: Color = COLOR_KILL if empty else (COLOR_CRIT if low else COLOR_TEXT)
	_text(pos, "%d" % weapon.ammo_in_magazine, HORIZONTAL_ALIGNMENT_RIGHT, 150, 48, color)
	if weapon.has_unlimited_reserve():
		# Pistolet: zapas bez limitu.
		_text(pos + Vector2(156, 0), "/ ∞", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, COLOR_TEXT)
	else:
		var reserve: int = weapon.reserve_ammo
		var reserve_color: Color = COLOR_KILL if reserve == 0 else (COLOR_CRIT if reserve < weapon.get_reserve_cap() / 6 else COLOR_TEXT)
		_text(pos + Vector2(156, 0), "/ %d" % reserve, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, reserve_color)
	_text(pos + Vector2(0, -50), weapon.data.display_name, HORIZONTAL_ALIGNMENT_RIGHT, 150, 18, COLOR_IDLE)


func _draw_reload(center: Vector2) -> void:
	var weapon := _player.current_weapon as HitscanWeapon
	if weapon == null:
		return
	if weapon.is_reloading:
		var rect := Rect2(center + Vector2(-60, 46), Vector2(120, 5))
		draw_rect(rect, COLOR_BAR_BG)
		draw_rect(Rect2(rect.position, Vector2(rect.size.x * weapon.reload_progress, rect.size.y)), COLOR_TEXT)
		var label: String = "ŁADOWANIE" if weapon.data.reload_per_round else "PRZEŁADOWANIE"
		_text(center + Vector2(-100, 40), label, HORIZONTAL_ALIGNMENT_CENTER, 200, 18, COLOR_TEXT)
	elif weapon.ammo_in_magazine == 0 and weapon.reserve_ammo == 0:
		_text(center + Vector2(-200, 50), "BRAK AMUNICJI — kup u handlarza", HORIZONTAL_ALIGNMENT_CENTER, 400, 20,
				COLOR_KILL)
	elif weapon.ammo_in_magazine == 0:
		var hint: String = "PRZEŁADUJ" if Platform.is_mobile else "PRZEŁADUJ [R]"
		_text(center + Vector2(-100, 50), hint, HORIZONTAL_ALIGNMENT_CENTER, 200, 20, COLOR_KILL)


func _draw_speed() -> void:
	var speed: float = _player.velocity.length()
	var pos := Vector2(size.x - 240, 150.0 if Platform.is_mobile else size.y - 120.0)
	_text(pos, "%d" % roundi(speed), HORIZONTAL_ALIGNMENT_RIGHT, 150, 44, COLOR_TEXT)
	_text(pos + Vector2(156, 0), "m/s", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, COLOR_TEXT)
