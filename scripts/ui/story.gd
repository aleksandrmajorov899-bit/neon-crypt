extends Control
## Предыстория в виде комикса из 5 кадров. Показывается при первом запуске,
## потом доступна из меню. Каждый кадр — анимированная картинка, нарисованная кодом,
## и текст, который печатается по буквам. Касание — следующий кадр.

const PAGES := [
	["2049 год. Лаборатория цифровой безопасности.\nКомпьютер исследователя хранит всё: код, архивы, ключи от сети.", Color(0.3, 0.9, 1.0)],
	["Ночью в систему проник ROT.exe — вирус, который\nпереписывает каждый файл, к которому прикасается.", Color(1.0, 0.25, 0.65)],
	["Антивирусы вышли навстречу. Один за другим\nони были удалены. Система осталась без защиты.", Color(1.0, 0.3, 0.35)],
	["В последнем чистом блоке памяти исследователь\nуспел запустить экспериментальный прототип...", Color(0.4, 1.0, 0.75)],
	["Три сектора. Одно Ядро вируса.\nОчисти систему, антивирус.", Color(1.0, 0.85, 0.3)],
]

var _page := 0
var _t := 0.0
var _chars := 0.0
var _fade := 0.0
var _leaving := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Global.story_seen = true
	Global.save_game()
	var skip := UiKit.button("Пропустить", 20)
	skip.custom_minimum_size = Vector2(200, 50)
	skip.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	skip.offset_left = -230
	skip.offset_top = 20
	skip.offset_right = -20
	skip.offset_bottom = 70
	skip.focus_mode = Control.FOCUS_NONE
	skip.pressed.connect(_finish)
	add_child(skip)


func _gui_input(event: InputEvent) -> void:
	var tapped: bool = (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed)
	if tapped:
		_next()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		_next()


func _next() -> void:
	var text: String = PAGES[_page][0]
	if _chars < text.length():
		_chars = text.length()   # первое касание — дописать текст сразу
		return
	if _page >= PAGES.size() - 1:
		_finish()
		return
	_page += 1
	_t = 0.0
	_chars = 0.0
	_fade = 1.0
	Sfx.play("ui")


func on_back() -> void:
	_finish()


func _finish() -> void:
	if _leaving:
		return
	_leaving = true
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.4)
	tw.tween_callback(func(): get_tree().change_scene_to_file("res://scenes/menu.tscn"))


func _process(delta: float) -> void:
	_t += delta
	_chars += delta * 38.0
	_fade = maxf(0.0, _fade - delta * 3.0)
	queue_redraw()


func _draw() -> void:
	var s := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.01, 0.015, 0.035))
	var col: Color = PAGES[_page][1]
	# Рамка «кадра комикса»
	var frame := Rect2(s.x * 0.5 - 420, 70, 840, s.y * 0.58)
	draw_rect(frame, Color(0.02, 0.03, 0.06))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	match _page:
		0: _draw_lab(frame, col)
		1: _draw_infection(frame, col)
		2: _draw_fall(frame, col)
		3: _draw_boot(frame, col)
		4: _draw_sectors(frame, col)
	draw_rect(frame, Color(col, 0.9), false, 3.0)
	draw_rect(frame.grow(6), Color(col, 0.2), false, 2.0)
	# вспышка при смене кадра
	if _fade > 0.0:
		draw_rect(Rect2(Vector2.ZERO, s), Color(1, 1, 1, _fade * 0.25))
	# Текст
	var text: String = PAGES[_page][0]
	var shown := text.substr(0, int(_chars))
	var lines := shown.split("\n")
	for i in lines.size():
		draw_string(FX.font, Vector2(0, frame.end.y + 52 + i * 34), lines[i], HORIZONTAL_ALIGNMENT_CENTER, s.x, 24, Color(0.9, 0.96, 1.0))
	# Индикатор страниц
	for i in PAGES.size():
		var c := Vector2(s.x / 2 - (PAGES.size() - 1) * 14 + i * 28, s.y - 34)
		draw_circle(c, 6.0 if i == _page else 4.0, col if i == _page else Color(1, 1, 1, 0.25))
	draw_string(FX.font, Vector2(0, s.y - 8), "коснитесь, чтобы продолжить", HORIZONTAL_ALIGNMENT_CENTER, s.x, 13, Color(1, 1, 1, 0.3))


# ---------- Кадры ----------
func _draw_lab(f: Rect2, col: Color) -> void:
	var c := f.get_center()
	# монитор с бегущим кодом
	var mon := Rect2(c - Vector2(200, 120), Vector2(400, 230))
	draw_rect(mon, Color(0.03, 0.06, 0.1))
	draw_rect(mon, col, false, 3.0)
	for i in 9:
		var w := 60.0 + fmod(i * 97.0 + _t * 60.0, 260.0)
		draw_rect(Rect2(mon.position + Vector2(20, 20 + i * 22), Vector2(w, 8)), Color(col, 0.25 + 0.05 * (i % 3)))
	draw_rect(Rect2(c + Vector2(-30, 110), Vector2(60, 30)), Color(col, 0.4))
	draw_rect(Rect2(c + Vector2(-90, 140), Vector2(180, 10)), Color(col, 0.4))
	# мигающий курсор
	if int(_t * 2.0) % 2 == 0:
		draw_rect(Rect2(mon.position + Vector2(20, 20 + 9 * 22), Vector2(12, 14)), col)


func _draw_infection(f: Rect2, col: Color) -> void:
	# сетка файлов, которые заражаются волной из центра
	var c := f.get_center()
	for x in 14:
		for y in 7:
			var p := f.position + Vector2(40 + x * 56, 30 + y * 50)
			var d := p.distance_to(c) / 400.0
			var infected := _t * 0.6 > d
			var cc := col if infected else Color(0.3, 0.9, 1.0, 0.5)
			var jitter := Vector2(randf_range(-2, 2), 0) if infected else Vector2.ZERO
			draw_rect(Rect2(p + jitter, Vector2(36, 30)), Color(cc, 0.25))
			draw_rect(Rect2(p + jitter, Vector2(36, 30)), cc, false, 1.5)
	draw_circle(c, 18.0 + sin(_t * 6.0) * 4.0, col)


func _draw_fall(f: Rect2, col: Color) -> void:
	# четыре щита-антивируса раскалываются по очереди
	for i in 4:
		var c := f.position + Vector2(f.size.x * (0.2 + i * 0.2), f.size.y * 0.5)
		var broken := _t > 0.5 + i * 0.6
		var shield := PackedVector2Array([c + Vector2(-40, -50), c + Vector2(40, -50), c + Vector2(40, 10), c + Vector2(0, 55), c + Vector2(-40, 10)])
		if not broken:
			draw_colored_polygon(shield, Color(0.3, 0.9, 1.0, 0.25))
			shield.append(shield[0])
			draw_polyline(shield, Color(0.3, 0.9, 1.0), 3.0, true)
		else:
			var k := minf(1.0, (_t - 0.5 - i * 0.6) * 1.5)
			for j in shield.size():
				var a := shield[j]
				var b := shield[(j + 1) % shield.size()]
				var off := (a + b) * 0.5 - c
				draw_line(a + off * k * 0.6 + Vector2(0, k * 40), b + off * k * 0.6 + Vector2(0, k * 40), Color(col, 1.0 - k * 0.7), 3.0)
			draw_line(c + Vector2(-25, -25), c + Vector2(25, 25), Color(col, 1.0 - k * 0.5), 5.0)
			draw_line(c + Vector2(25, -25), c + Vector2(-25, 25), Color(col, 1.0 - k * 0.5), 5.0)


func _draw_boot(f: Rect2, col: Color) -> void:
	var c := f.get_center()
	# кольца загрузки и появляющийся герой
	for i in 4:
		var r := 40.0 + i * 34.0 + fmod(_t * 50.0, 34.0)
		draw_arc(c, r, 0, TAU, 48, Color(col, 0.5 - i * 0.1), 2.0, true)
	var k := minf(1.0, _t * 0.8)
	var pts := PackedVector2Array()
	for i in 6:
		pts.append(c + Vector2.from_angle(i * TAU / 6.0 + PI / 6.0) * 42.0 * maxf(k, 0.05))
	draw_colored_polygon(pts, Color(0.02, 0.1, 0.13))
	pts.append(pts[0])
	draw_polyline(pts, Color(0.3, 0.95, 1.0), 4.0, true)
	draw_line(c + Vector2(-16, -4) * k, c + Vector2(16, -4) * k, Color.WHITE, 4.0)
	draw_circle(c + Vector2(0, 12) * k, 6.0 * k, Color.WHITE)
	# полоска загрузки
	var bar := Rect2(c + Vector2(-160, 150), Vector2(320, 10))
	draw_rect(bar, Color(0, 0, 0, 0.6))
	draw_rect(Rect2(bar.position, Vector2(320 * k, 10)), col)


func _draw_sectors(f: Rect2, col: Color) -> void:
	var cols := [Color(0.2, 0.85, 1.0), Color(0.3, 1.0, 0.55), Color(1.0, 0.3, 0.8)]
	var names := ["ЗАГРУЗОЧНЫЙ СЕКТОР", "СИСТЕМНЫЙ РЕЕСТР", "ЯДРО ОС"]
	for i in 3:
		var r := Rect2(f.position + Vector2(160 + i * 40, 30 + i * 80), Vector2(440, 60))
		draw_rect(r, Color(cols[i], 0.12))
		draw_rect(r, cols[i], false, 2.5)
		draw_string(FX.font, r.position + Vector2(20, 40), names[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, cols[i])
	var core := f.position + Vector2(f.size.x - 140, f.size.y - 80)
	var pulse := 1.0 + sin(_t * 5.0) * 0.1
	var oct := PackedVector2Array()
	for i in 9:
		oct.append(core + Vector2.from_angle(_t + i * TAU / 8.0) * 44.0 * pulse)
	draw_polyline(oct, Color(1.0, 0.2, 0.7), 4.0, true)
	draw_circle(core, 12.0 * pulse, Color.WHITE)
