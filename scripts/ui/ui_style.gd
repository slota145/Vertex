class_name UiStyle
extends RefCounted
## Wspólny wygląd okien bazy (warsztat, zlecenia, handlarz): kolory, przyciski, etykiety.

const COLOR_ACCENT := Color(1.0, 0.5, 0.12)
const COLOR_PANEL := Color(0.08, 0.085, 0.09, 0.96)
const COLOR_DIM := Color(0.7, 0.7, 0.72)
const COLOR_CREDITS := Color(0.45, 0.95, 0.6)
const FONT_SIZE: int = 24


static func make_label(text: String, color: Color, font_size: int = FONT_SIZE) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


static func make_button(text: String, color: Color) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode = TextServer.AUTOWRAP_WORD
	button.add_theme_font_size_override("font_size", FONT_SIZE)
	button.add_theme_color_override("font_color", color)
	button.add_theme_color_override("font_pressed_color", color)
	button.add_theme_color_override("font_hover_color", color.lightened(0.2))
	button.add_theme_color_override("font_disabled_color", Color(color, 0.4))
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_stylebox_override("normal", button_style(Color(0.14, 0.145, 0.155), Color(0.3, 0.3, 0.32)))
	button.add_theme_stylebox_override("hover", button_style(Color(0.18, 0.185, 0.2), Color(0.45, 0.45, 0.48)))
	button.add_theme_stylebox_override("pressed", button_style(Color(0.2, 0.13, 0.08), COLOR_ACCENT))
	button.add_theme_stylebox_override("hover_pressed", button_style(Color(0.22, 0.15, 0.09), COLOR_ACCENT))
	button.add_theme_stylebox_override("disabled", button_style(Color(0.11, 0.115, 0.12), Color(0.2, 0.2, 0.22)))
	return button


static func button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(14)
	return style


## Pionowa lista w przewijanym kontenerze; zwraca listę, kontener trafia do `parent`.
static func make_scroll_list(parent: Control, separation: int = 10) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", separation)
	scroll.add_child(list)
	return list
