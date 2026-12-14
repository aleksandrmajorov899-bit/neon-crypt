class_name UiKit
extends RefCounted
## Помощник для интерфейса: кнопки и надписи в едином неоновом стиле.

const CYAN := Color(0.3, 0.92, 1.0)


static func button(text: String, font_size := 30) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(340, 66)
	b.add_theme_font_size_override("font_size", font_size)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.03, 0.08, 0.14, 0.92)
	normal.border_color = CYAN
	normal.set_border_width_all(2)
	normal.skew = Vector2(0.22, 0.0)          # скошенные кнопки
	normal.shadow_color = Color(CYAN, 0.18)   # мягкое свечение вокруг
	normal.shadow_size = 8
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color(0.06, 0.2, 0.3, 0.95)
	hover.border_color = Color(0.7, 1.0, 1.0)
	hover.shadow_color = Color(CYAN, 0.45)
	hover.shadow_size = 14
	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Color(0.1, 0.35, 0.45)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", hover)
	b.add_theme_color_override("font_color", Color(0.78, 1.0, 1.0))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.pressed.connect(func(): Sfx.play("ui"))
	return b


static func label(text: String, font_size := 24, color := Color.WHITE, outline := 0) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	if outline > 0:
		l.add_theme_color_override("font_outline_color", Color(color, 0.25))
		l.add_theme_constant_override("outline_size", outline)
	return l
