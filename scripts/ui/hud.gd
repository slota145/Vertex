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
const RETICLE_SIZE: float = 15.0
const HIT_MARKER_TIME: float = 0.16
const KILL_MARKER_TIME: float = 0.4
const DAMAGE_ARC_TIME: float = 1.0
const TOAST_TIME: float = 3.5
const MAX_TOASTS: int = 6

var _player: Player
var _font: Font
var _hit_marker: float = 0.0
var _hit_marker_crit: bool = false
var _kill_marker: float = 0.0
var _damage_flash: float = 0.0
## Ostatnie źródła obrażeń: pozycja i pozostały czas wyświetlania.
var _damage_sources: Array[Vector3] = []
var _damage_times: Array[float] = []
## Powiadomienia po lewej (łup, dostarczenie, strata): tekst, kolor, pozostały czas.
var _toast_texts: Array[String] = []
var _toast_colors: Array[Color] = []
var _toast_times: Array[float] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	Inventory.mod_picked_up.connect(_on_mod_picked_up)
	Inventory.delivered.connect(_on_delivered)
	Inventory.carried_lost.connect(_on_carried_lost)


func _process(delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Player
		if _player != null:
			for weapon: Weapon in _player.get_weapons():
				weapon.hit_landed.connect(_on_hit_landed)
			_player.damaged.connect(_on_player_damaged)
	_hit_marker = maxf(0.0, _hit_marker - delta)
	_kill_marker = maxf(0.0, _kill_marker - delta)
	_damage_flash = maxf(0.0, _damage_flash - delta * 1.6)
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
	_draw_damage_vignette()
	_draw_damage_arcs(center)
	_draw_crosshair(center)
	_draw_hit_markers(center)
	for hook: GrappleHook in _player.get_hooks():
		_draw_hook_reticle(hook)
	_draw_gas_bar()
	_draw_health_bar()
	_draw_speed()
	_draw_ammo()
	_draw_reload(center)
	_draw_loot_status()
	_draw_toasts()
	_draw_base_prompt(center)
	_text(Vector2(24, 40), "FPS %d" % Engine.get_frames_per_second(), HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
			COLOR_TEXT)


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


func _on_delivered(mod_count: int, scrap: int) -> void:
	_toast("DOSTARCZONO DO BAZY: %d mod. · %d złomu" % [mod_count, scrap], COLOR_ACTIVE)


func _on_carried_lost(mod_count: int, scrap: int) -> void:
	_toast("UTRACONO ŁUP: %d mod. · %d złomu" % [mod_count, scrap], COLOR_KILL)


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
	var text: String = "NIESIESZ: %d mod. · %d złomu — dostarcz do bazy" % [Inventory.carried_mods.size(),
			Inventory.carried_scrap]
	_text(Vector2(40, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, COLOR_ACTIVE)


func _draw_toasts() -> void:
	var y: float = 260.0 if Platform.is_mobile else size.y * 0.42
	for i: int in _toast_texts.size():
		var alpha: float = clampf(_toast_times[i] / 0.5, 0.0, 1.0)
		_text(Vector2(40, y + i * 32.0), _toast_texts[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 22,
				Color(_toast_colors[i], alpha))


func _draw_base_prompt(center: Vector2) -> void:
	if not Inventory.in_base:
		return
	var hint: String = "BAZA OPORU — przycisk WARSZTAT" if Platform.is_mobile else "BAZA OPORU — [F] WARSZTAT"
	_text(center + Vector2(-300, 140), hint, HORIZONTAL_ALIGNMENT_CENTER, 600, 24, COLOR_ACTIVE)


func _on_player_damaged(_amount: float, from: Vector3) -> void:
	_damage_flash = minf(1.0, _damage_flash + 0.45)
	_damage_sources.append(from)
	_damage_times.append(DAMAGE_ARC_TIME)


func _draw_crosshair(center: Vector2) -> void:
	var katana := _player.current_weapon as MeleeWeapon
	if katana != null:
		_draw_melee_crosshair(center, katana)
		return
	var weapon: HitscanWeapon = _player.rifle
	var half_fov: float = deg_to_rad(_player.camera.fov * 0.5)
	var spread_px: float = tan(deg_to_rad(weapon.get_spread_deg())) / tan(half_fov) * size.y * 0.5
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
	if strength <= 0.01:
		return
	var steps: int = 10
	var depth: float = minf(size.x, size.y) * 0.22
	for i: int in steps:
		var t: float = float(i) / steps
		var color := Color(COLOR_DAMAGE, strength * 0.09 * (1.0 - t))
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
	_text(pos + Vector2(-40, s + 24), text, HORIZONTAL_ALIGNMENT_CENTER, 80, 20, color)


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


func _draw_melee_crosshair(center: Vector2, katana: MeleeWeapon) -> void:
	# Łuki po bokach; przy bloku rozsuwają się i robią pomarańczowe.
	var radius: float = 22.0 if katana.is_aiming else 14.0
	var color: Color = COLOR_ACTIVE if katana.is_aiming else COLOR_TEXT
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
	var weapon: HitscanWeapon = _player.rifle
	var empty: bool = weapon.ammo_in_magazine == 0
	var low: bool = weapon.ammo_in_magazine <= weapon.data.magazine_size / 4
	var color: Color = COLOR_KILL if empty else (COLOR_CRIT if low else COLOR_TEXT)
	_text(pos, "%d" % weapon.ammo_in_magazine, HORIZONTAL_ALIGNMENT_RIGHT, 150, 48, color)
	_text(pos + Vector2(156, 0), "/ %d" % weapon.reserve_ammo, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, COLOR_TEXT)
	_text(pos + Vector2(0, -50), weapon.data.display_name, HORIZONTAL_ALIGNMENT_RIGHT, 150, 18, COLOR_IDLE)


func _draw_reload(center: Vector2) -> void:
	var weapon := _player.current_weapon as HitscanWeapon
	if weapon == null:
		return
	if weapon.is_reloading:
		var rect := Rect2(center + Vector2(-60, 46), Vector2(120, 5))
		draw_rect(rect, COLOR_BAR_BG)
		draw_rect(Rect2(rect.position, Vector2(rect.size.x * weapon.reload_progress, rect.size.y)), COLOR_TEXT)
		_text(center + Vector2(-100, 40), "PRZEŁADOWANIE", HORIZONTAL_ALIGNMENT_CENTER, 200, 18, COLOR_TEXT)
	elif weapon.ammo_in_magazine == 0:
		var hint: String = "PRZEŁADUJ" if Platform.is_mobile else "PRZEŁADUJ [R]"
		_text(center + Vector2(-100, 50), hint, HORIZONTAL_ALIGNMENT_CENTER, 200, 20, COLOR_KILL)


func _draw_speed() -> void:
	var speed: float = _player.velocity.length()
	var pos := Vector2(size.x - 240, 150.0 if Platform.is_mobile else size.y - 120.0)
	_text(pos, "%d" % roundi(speed), HORIZONTAL_ALIGNMENT_RIGHT, 150, 44, COLOR_TEXT)
	_text(pos + Vector2(156, 0), "m/s", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, COLOR_TEXT)
