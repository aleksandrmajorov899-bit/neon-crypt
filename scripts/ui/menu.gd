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
	_main_box.add_theme_constant_override("separation", 10)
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
	var story := UiKit.button("Предыстория")
	story.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/story.tscn"))
	_add_centered(story)
	var lab := UiKit.button("Лаборатория")
	lab.pressed.connect(_show_lab)
	_add_centered(lab)
	var ach := UiKit.button("Достижения")
	ach.pressed.connect(_show_achievements)
	_add_centered(ach)
	var settings := UiKit.button("Настройки")
	settings.pressed.connect(_show_settings)
	_add_centered(settings)
	if not OS.has_feature("web"):
		var quit := UiKit.button("Выход")
		quit.pressed.connect(func(): get_tree().quit())
		_add_centered(quit)

	var rec := "Рекорд: %d    Лучший сектор: %d/%d    Побед: %d" % [Global.best_score, Global.best_floor, Global.FLOOR_COUNT, Global.wins]
	_main_box.add_child(UiKit.label(rec, 20, Color(1, 1, 1, 0.6)))

	var ver := UiKit.label("v2.1 · Godot 4", 14, Color(1, 1, 1, 0.35))
	ver.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.offset_left = -200
	ver.offset_top = -30
	ver.offset_right = -12
	ver.offset_bottom = -8
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(ver)

	if not Global.use_touch():
		play.grab_focus()
	# Первый запуск — сначала предыстория
	if not Global.story_seen and not Global.autotest:
		get_tree().change_scene_to_file.call_deferred("res://scenes/story.tscn")


## Системная кнопка «Назад» в главном меню закрывает приложение.
func on_back() -> void:
	Global.save_game()
	get_tree().quit()


func _add_centered(c: Control) -> void:
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	c.custom_minimum_size.y = 54   # кнопок много — делаем их чуть ниже
	_main_box.add_child(c)


func _on_play() -> void:
	_show_heroes()


## Выбор героя: три карточки с характеристиками.
func _show_heroes() -> void:
	_main_box.visible = false
	var bg := _panel_bg()
	var box: VBoxContainer = bg.get_meta("box")
	box.add_child(UiKit.label("ВЫБЕРИ АНТИВИРУС", 46, UiKit.CYAN, 10))
	# Сложность
	var drow := HBoxContainer.new()
	drow.alignment = BoxContainer.ALIGNMENT_CENTER
	drow.add_theme_constant_override("separation", 12)
	drow.add_child(UiKit.label("Сложность:", 22, Color(1, 1, 1, 0.8)))
	var dbtns: Array = []
	for i in 3:
		var db := Button.new()
		db.text = Global.DIFFICULTY_NAMES[i]
		db.toggle_mode = true
		db.button_pressed = Global.difficulty == i
		db.custom_minimum_size = Vector2(170, 46)
		db.add_theme_font_size_override("font_size", 20)
		db.pressed.connect(func():
			Global.difficulty = i
			Global.save_game()
			for x in dbtns:
				x.button_pressed = x == db)
		drow.add_child(db)
		dbtns.append(db)
	box.add_child(drow)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	for id in Global.HEROES:
		var h: Dictionary = Global.HEROES[id]
		var w: Dictionary = Weapons.DATA[h["weapon"]]
		var b := UiKit.button("%s\n\n%s\n\nHP %d · Щит %d · Энергия %d\nОружие: %s" % [h["name"], h["desc"], h["hp"], h["shield"], h["energy"], w["name"]], 19)
		b.custom_minimum_size = Vector2(330, 270)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var st: StyleBoxFlat = b.get_theme_stylebox("normal").duplicate()
		st.border_color = h["color"]
		st.shadow_color = Color(h["color"], 0.3)
		st.set_border_width_all(3)
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_color_override("font_color", Color(h["color"]).lightened(0.35))
		b.pressed.connect(func():
			Global.hero = id
			Global.new_run()
			get_tree().change_scene_to_file("res://scenes/intro.tscn"))
		row.add_child(b)
	_add_back(box, bg)


## Лаборатория: вечные улучшения за ядра памяти (получаются в конце каждого забега).
func _show_lab() -> void:
	_main_box.visible = false
	var bg := _panel_bg()
	var box: VBoxContainer = bg.get_meta("box")
	var title := UiKit.label("", 40, Color(0.5, 1.0, 0.8), 10)
	box.add_child(title)
	box.add_child(UiKit.label("Ядра памяти дают за каждый забег — даже неудачный", 18, Color(1, 1, 1, 0.55)))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	box.add_child(grid)
	var buttons := {}
	var refresh := func():
		title.text = "ЛАБОРАТОРИЯ · ядер: %d" % Global.cores
		for id in buttons:
			var info: Dictionary = Global.LAB[id]
			var lvl := Global.lab_level(id)
			var cost := Global.lab_cost(id)
			var b: Button = buttons[id]
			b.text = "%s  [%d/%d]\n%s\n%s" % [info["name"], lvl, info["max"], info["desc"], "МАКСИМУМ" if cost < 0 else "цена: %d ядер" % cost]
			b.disabled = cost < 0 or Global.cores < cost
	for id in Global.LAB:
		var b := UiKit.button("", 16)
		b.custom_minimum_size = Vector2(330, 110)
		b.pressed.connect(func():
			if Global.lab_buy(id):
				Sfx.play("pickup")
				refresh.call())
		grid.add_child(b)
		buttons[id] = b
	refresh.call()
	_add_back(box, bg)


## Список достижений: открытые подсвечены.
func _show_achievements() -> void:
	_main_box.visible = false
	var bg := _panel_bg()
	var box: VBoxContainer = bg.get_meta("box")
	box.add_child(UiKit.label("ДОСТИЖЕНИЯ  %d/%d" % [Global.achievements.size(), Global.ACHIEVEMENTS.size()], 40, Color(1.0, 0.85, 0.3), 10))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	for id in Global.ACHIEVEMENTS:
		var a: Array = Global.ACHIEVEMENTS[id]
		var got: bool = Global.achievements.has(id)
		var l := UiKit.label(("[+] " if got else "[ ] ") + a[0] + " — " + a[1], 18, Color(1.0, 0.85, 0.3) if got else Color(1, 1, 1, 0.4))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		grid.add_child(l)
	_add_back(box, bg)


func _panel_bg() -> ColorRect:
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0.03, 0.8)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	center.add_child(box)
	bg.set_meta("box", box)
	return bg


func _add_back(box: VBoxContainer, bg: Control) -> void:
	var back := UiKit.button("Назад")
	back.add_to_group("back_button")   # срабатывает и по системной кнопке «Назад»
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func():
		bg.queue_free()
		_main_box.visible = true)
	box.add_child(back)


## Экран настроек (общая панель SettingsPanel — та же, что в паузе).
func _show_settings() -> void:
	_main_box.visible = false
	var panel := SettingsPanel.new()
	panel.closed.connect(func(): _main_box.visible = true)
	add_child(panel)


func _slider_row(title: String, value: float, on_change: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	var l := UiKit.label(title, 24, Color(0.85, 0.95, 1.0))
	l.custom_minimum_size = Vector2(200, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(l)
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = value
	sl.custom_minimum_size = Vector2(420, 40)
	sl.value_changed.connect(on_change)
	row.add_child(sl)
	return row


func _toggle_row(title: String, value: bool, on_change: Callable) -> Control:
	var cb := CheckButton.new()
	cb.text = title
	cb.button_pressed = value
	cb.add_theme_font_size_override("font_size", 24)
	cb.toggled.connect(on_change)
	return cb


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
	back.add_to_group("back_button")   # срабатывает и по системной кнопке «Назад»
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
