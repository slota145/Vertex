extends Control
## HUD prototypu ruchu: celownik broni, dwa celowniki linek z odległością,
## pasek gazu i prędkość. Rysowany w `_draw()`, bez tekstur.

const COLOR_ACTIVE := Color(1.0, 0.55, 0.15)
const COLOR_IDLE := Color(0.85, 0.85, 0.85, 0.45)
const COLOR_TEXT := Color(0.95, 0.95, 0.95, 0.9)
const COLOR_BAR_BG := Color(0.0, 0.0, 0.0, 0.45)
const COLOR_OUTLINE := Color(0.0, 0.0, 0.0, 0.6)
const RETICLE_SIZE: float = 15.0

var _player: Player
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font


func _process(_delta: float) -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Player
	queue_redraw()


func _draw() -> void:
	if _player == null:
		return
	var center: Vector2 = size * 0.5
	_draw_crosshair(center)
	for hook: GrappleHook in _player.get_hooks():
		_draw_hook_reticle(hook)
	_draw_gas_bar()
	_draw_speed()
	_text(Vector2(24, 40), "FPS %d" % Engine.get_frames_per_second(), HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
			COLOR_TEXT)


func _text(pos: Vector2, text: String, align: HorizontalAlignment, width: float, font_size: int,
		color: Color) -> void:
	draw_string_outline(_font, pos, text, align, width, font_size, 4, COLOR_OUTLINE)
	draw_string(_font, pos, text, align, width, font_size, color)


func _draw_crosshair(center: Vector2) -> void:
	var gap: float = 6.0
	var length: float = 12.0
	for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(center + dir * gap, center + dir * (gap + length), COLOR_OUTLINE, 4.0, true)
		draw_line(center + dir * gap, center + dir * (gap + length), COLOR_TEXT, 2.0, true)
	draw_circle(center, 1.5, COLOR_TEXT)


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


func _draw_speed() -> void:
	var speed: float = _player.velocity.length()
	var pos := Vector2(size.x - 240, 70.0 if Platform.is_mobile else size.y - 44.0)
	_text(pos, "%d" % roundi(speed), HORIZONTAL_ALIGNMENT_RIGHT, 150, 44, COLOR_TEXT)
	_text(pos + Vector2(156, 0), "m/s", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, COLOR_TEXT)
