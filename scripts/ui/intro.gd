extends Control
## Заставка перед забегом: «терминал» печатает сообщения о заражении по буквам,
## затем загружается NEON-1 (полоска прогресса), глитч — и старт игры.
## Касание или любая клавиша — пропустить.

const LINES := [
	["> СИСТЕМНЫЙ МОНИТОР v3.1", Color(0.5, 0.7, 0.9)],
	["> обнаружена аномальная активность...", Color(0.7, 0.8, 0.9)],
	["> файлы шифруются: 12% ... 37% ... 64%", Color(1.0, 0.7, 0.3)],
	["> ИСТОЧНИК: ROT.exe", Color(1.0, 0.3, 0.4)],
	["> антивирусы удалены: 4 из 5", Color(1.0, 0.3, 0.4)],
	["> последний чистый блок памяти найден", Color(0.6, 1.0, 0.7)],
	["> запуск антивируса...", Color(0.3, 0.92, 1.0)],
]

var _t := 0.0
var _shown_chars := 0.0
var _line := 0
var _done_lines: Array = []
var _progress := 0.0
var _phase := 0          # 0 — печать, 1 — загрузка, 2 — уход
var _leaving := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Engine.time_scale = 1.0
	get_tree().paused = false


func _input(event: InputEvent) -> void:
	if (event is InputEventScreenTouch and event.pressed) or (event is InputEventKey and event.pressed) \
			or (event is InputEventMouseButton and event.pressed):
		_leave()


func on_back() -> void:
	_leave()


func _process(delta: float) -> void:
	_t += delta
	match _phase:
		0:
			_shown_chars += delta * 55.0
			var text: String = LINES[_line][0]
			if _shown_chars >= text.length() + 8:   # небольшая пауза после строки
				_done_lines.append(LINES[_line])
				_line += 1
				_shown_chars = 0.0
				Sfx.play("ui", 0.3)
				if _line >= LINES.size():
					_phase = 1
		1:
			_progress = minf(1.0, _progress + delta * 0.7)
			if _progress >= 1.0:
				_phase = 2
				_leave()
	queue_redraw()


func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	Sfx.play("portal")
	var tw := create_tween()
	tw.tween_property(self, "modulate", Color(3, 3, 3, 0), 0.4)
	tw.tween_callback(func(): get_tree().change_scene_to_file("res://scenes/game.tscn"))


func _draw() -> void:
	var s := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.01, 0.015, 0.03))
	# сканлайны
	var y := 0.0
	while y < s.y:
		draw_line(Vector2(0, y), Vector2(s.x, y), Color(0.3, 0.9, 1.0, 0.03), 1.0)
		y += 4.0
	var x0 := s.x * 0.12
	var y0 := s.y * 0.16
	var fs := 26
	for i in _done_lines.size():
		draw_string(FX.font, Vector2(x0, y0 + i * 44), _done_lines[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, _done_lines[i][1])
	if _phase == 0:
		var text: String = LINES[_line][0]
		var part := text.substr(0, int(_shown_chars))
		draw_string(FX.font, Vector2(x0, y0 + _done_lines.size() * 44), part, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, LINES[_line][1])
		# мигающий курсор
		if int(_t * 3.0) % 2 == 0:
			var w := FX.font.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_rect(Rect2(x0 + w + 4, y0 + _done_lines.size() * 44 - 22, 14, 26), Color(0.3, 0.92, 1.0))
	else:
		# Загрузка NEON-1: вращающийся шестиугольник и полоска
		var c := Vector2(s.x / 2, s.y * 0.78)
		var pts := PackedVector2Array()
		for i in 7:
			pts.append(c + Vector2.from_angle(i * TAU / 6.0 + _t * 2.0) * 34.0)
		draw_polyline(pts, Color(0.3, 0.92, 1.0), 3.0, true)
		draw_circle(c, 6.0 + sin(_t * 8.0) * 2.0, Color.WHITE)
		var bar := Rect2(s.x / 2 - 260, s.y * 0.88, 520, 14)
		draw_rect(bar, Color(0, 0, 0, 0.6))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * _progress, bar.size.y)), Color(0.3, 0.92, 1.0))
		draw_rect(bar, Color(0.3, 0.92, 1.0, 0.6), false, 1.5)
		draw_string(FX.font, Vector2(bar.position.x, bar.position.y - 10), "%s · загрузка ядра %d%%" % [Global.HEROES[Global.hero]["name"], int(_progress * 100)], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.7, 1.0, 1.0))
	draw_string(FX.font, Vector2(0, s.y - 24), "коснитесь, чтобы пропустить", HORIZONTAL_ALIGNMENT_CENTER, s.x, 15, Color(1, 1, 1, 0.35))
