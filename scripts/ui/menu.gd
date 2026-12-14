extends Control
## Главное меню: анимированный фон, название, кнопки, рекорды, экран «Как играть».

const HELP_TEXT := """Компьютер заражён вирусом ROT.exe. Он шифрует файлы и захватывает систему сектор за сектором.

Ты — NEON-1, последний уцелевший антивирус. Пройди три сектора памяти, зачищай заражённые блоки и уничтожь Ядро вируса.

ТЕЛЕФОН: левая половина экрана — джойстик. ОГОНЬ — стрельба с автоприцелом, РЫВОК — неуязвимый рывок, СМЕНА/ВЗЯТЬ — сменить или подобрать оружие.

ПК: WASD — движение, мышь — прицел, ЛКМ — огонь, ПКМ/Пробел — рывок, Q — смена оружия, E — взять, Esc — пауза.

Щит восстанавливается, если 3 секунды не получать урон. Мощное оружие тратит энергию — собирай синие пакеты данных."""

var _t := 0.0
var _packets: Array = []
var _main_box: VBoxContainer
var _help: Control = null
var _title_layers: Array = []
var _glitch_t := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	get_tree().paused = false
	RenderingServer.set_default_clear_color(Color(0.02, 0.027, 0.06))
	for i in 45:
		_packets.append({
			"pos": Vector2(randf() * 2000.0, randf() * 900.0),
			"speed": randf_range(20.0, 80.0),
			"size": randf_range(3.0, 9.0),
		})

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_main_box = VBoxContainer.new()
	_main_box.add_theme_constant_override("separation", 14)
	center.add_child(_main_box)

	# Глитч-заголовок: три копии текста (голубая, пурпурная, белая), которые иногда «рвутся»
	var title_box := Control.new()
	title_box.custom_minimum_size = Vector2(900, 120)
	_main_box.add_child(title_box)
	for c in [Color(1.0, 0.2, 0.7, 0.8), Color(0.2, 0.9, 1.0, 0.8), Color(0.85, 1.0, 1.0)]:
		var l := UiKit.label("NEON CRYPT", 104, c, 18 if c.b > 0.95 and c.r > 0.8 else 0)
		l.set_anchors_preset(Control.PRESET_FULL_RECT)
		title_box.add_child(l)
		_title_layers.append(l)
	_main_box.add_child(UiKit.label("антивирус против цифровой заразы", 26, Color(0.75, 0.85, 1.0)))
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 24)
	_main_box.add_child(spacer)

	var play := UiKit.button("ИГРАТЬ", 34)
	play.pressed.connect(_on_play)
	_add_centered(play)
	var help := UiKit.button("Как играть")
	help.pressed.connect(_show_help)
	_add_centered(help)
	if not OS.has_feature("web"):
		var quit := UiKit.button("Выход")
		quit.pressed.connect(func(): get_tree().quit())
		_add_centered(quit)

	var rec := "Рекорд: %d    Лучший сектор: %d/%d    Побед: %d" % [Global.best_score, Global.best_floor, Global.FLOOR_COUNT, Global.wins]
	_main_box.add_child(UiKit.label(rec, 20, Color(1, 1, 1, 0.6)))

	var ver := UiKit.label("v1.1 · Godot 4", 14, Color(1, 1, 1, 0.35))
	ver.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.offset_left = -200
	ver.offset_top = -30
	ver.offset_right = -12
	ver.offset_bottom = -8
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(ver)

	if not Global.use_touch():
		play.grab_focus()


func _add_centered(c: Control) -> void:
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_main_box.add_child(c)


func _on_play() -> void:
	Global.new_run()
	get_tree().change_scene_to_file("res://scenes/game.tscn")


func _show_help() -> void:
	_main_box.visible = false
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0.03, 0.75)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_help = bg
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	center.add_child(box)
	box.add_child(UiKit.label("КАК ИГРАТЬ", 44, UiKit.CYAN, 10))
	var text := UiKit.label(HELP_TEXT, 20, Color(0.88, 0.94, 1.0))
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(980, 0)
	box.add_child(text)
	var back := UiKit.button("Назад")
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func():
		_help.queue_free()
		_help = null
		_main_box.visible = true
	)
	box.add_child(back)


func _process(delta: float) -> void:
	_t += delta
	# Глитч заголовка: изредка слои разъезжаются
	_glitch_t -= delta
	var amp := 2.0
	if _glitch_t <= 0.0:
		_glitch_t = randf_range(1.5, 3.5)
	if _glitch_t < 0.18:
		amp = 14.0
	if _title_layers.size() == 3:
		_title_layers[0].position = Vector2(randf_range(-amp, amp), randf_range(-amp, amp) * 0.3)
		_title_layers[1].position = Vector2(randf_range(-amp, amp), randf_range(-amp, amp) * 0.3)
	var s := get_viewport_rect().size
	for p in _packets:
		p["pos"].x += p["speed"] * delta
		if p["pos"].x > s.x + 20:
			p["pos"] = Vector2(-20, randf() * s.y)
	queue_redraw()


func _draw() -> void:
	var s := get_viewport_rect().size
	# Движущаяся сетка
	var grid := Color(0.1, 0.3, 0.55, 0.25)
	var off := fmod(_t * 20.0, 48.0)
	var x := -48.0 + off
	while x < s.x:
		draw_line(Vector2(x, 0), Vector2(x, s.y), grid, 1.0)
		x += 48.0
	var y := 0.0
	while y < s.y:
		draw_line(Vector2(0, y), Vector2(s.x, y), grid, 1.0)
		y += 48.0
	# Летящие «пакеты данных»
	for p in _packets:
		var pos: Vector2 = p["pos"]
		var sz: float = p["size"]
		var col := Color(0.3, 0.9, 1.0, 0.35) if int(sz) % 2 == 0 else Color(1.0, 0.3, 0.7, 0.3)
		draw_rect(Rect2(pos - Vector2(sz, sz) / 2, Vector2(sz, sz)), col)
		draw_line(pos - Vector2(sz * 4, 0), pos, Color(col, 0.15), 2.0)
	# Герой NEON-1 медленно вращается в центре на фоне
	var hc := Vector2(s.x / 2, s.y / 2 + 10)
	for i in 3:
		var rr := 150.0 + i * 38.0
		var a0 := _t * (0.4 + i * 0.25) * (1.0 if i % 2 == 0 else -1.0)
		draw_arc(hc, rr, a0, a0 + PI * 1.2, 48, Color(0.3, 0.9, 1.0, 0.12 - i * 0.03), 3.0, true)
	# Большой шестиугольник-эмблема на фоне
	var c := Vector2(s.x / 2, s.y / 2)
	var pts := PackedVector2Array()
	for i in 7:
		pts.append(c + Vector2.from_angle(i * TAU / 6.0 + PI / 6.0 + _t * 0.1) * 330.0)
	draw_polyline(pts, Color(0.3, 0.9, 1.0, 0.08), 3.0, true)
