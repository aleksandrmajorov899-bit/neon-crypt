class_name SettingsPanel
extends ColorRect
## Панель настроек — одна и та же в главном меню и в паузе.
## Любое изменение применяется сразу (Global.apply_settings), при закрытии — сохраняется в файл.

signal closed

var _box: VBoxContainer
var _quality_buttons: Array = []


func _ready() -> void:
	color = Color(0.0, 0.0, 0.03, 0.94)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 40
	root.offset_right = -40
	root.offset_top = 20
	root.offset_bottom = -20
	root.add_theme_constant_override("separation", 10)
	add_child(root)
	root.add_child(UiKit.label("НАСТРОЙКИ", 40, UiKit.CYAN, 10))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 12)
	center.add_child(_box)

	_section("ЗВУК")
	_slider("Музыка", "music_volume", 0.0, 1.0)
	_slider("Звуки", "sfx_volume", 0.0, 1.0)
	_toggle("Вибрация", "vibration")

	_section("ГРАФИКА")
	_quality_row()
	_toggle("Экономия: рендер в 720p (сильно повышает FPS)", "render_720")
	_toggle("Ударные волны (искажение экрана)", "shockwaves_on")
	_slider("Тряска экрана", "shake_scale", 0.0, 1.5)
	_toggle("Цифры урона", "damage_numbers")
	_slider("Масштаб камеры", "camera_zoom", 0.9, 1.6)
	_fps_row()
	_toggle("Показывать FPS", "show_fps")

	_section("УПРАВЛЕНИЕ")
	_toggle("Фиксированный джойстик", "fixed_joystick")
	_toggle("Автоприцел", "aim_assist")
	_slider("Размер кнопок", "button_scale", 0.7, 1.4)
	_slider("Непрозрачность кнопок", "button_alpha", 0.3, 1.0)

	var back := UiKit.button("Готово")
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(_close)
	back.add_to_group("back_button")   # срабатывает и по системной кнопке «Назад»
	root.add_child(back)


func _close() -> void:
	Global.save_game()
	closed.emit()
	queue_free()


func _changed() -> void:
	Global.apply_settings()


func _section(title: String) -> void:
	var l := UiKit.label(title, 22, Color(1.0, 0.85, 0.3))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_box.add_child(l)


func _row(title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	var l := UiKit.label(title, 20, Color(0.85, 0.95, 1.0))
	l.custom_minimum_size = Vector2(380, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.add_child(l)
	_box.add_child(row)
	return row


func _slider(title: String, key: String, lo: float, hi: float) -> void:
	var row := _row(title)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = 0.05
	sl.value = Global.get(key)
	sl.custom_minimum_size = Vector2(380, 44)
	var val := UiKit.label("%d%%" % int(sl.value * 100), 18, Color(1, 1, 1, 0.7))
	val.custom_minimum_size = Vector2(70, 0)
	sl.value_changed.connect(func(v):
		Global.set(key, v)
		val.text = "%d%%" % int(v * 100)
		_changed()
		if key == "sfx_volume":
			Sfx.play("ui"))
	row.add_child(sl)
	row.add_child(val)


func _toggle(title: String, key: String) -> void:
	var row := _row(title)
	var cb := CheckButton.new()
	cb.button_pressed = Global.get(key)
	cb.custom_minimum_size = Vector2(80, 44)
	cb.toggled.connect(func(on):
		Global.set(key, on)
		_changed())
	row.add_child(cb)


## Качество: три кнопки-переключателя.
func _quality_row() -> void:
	var row := _row("Качество графики")
	for i in 3:
		var b := Button.new()
		b.text = Global.QUALITY_NAMES[i]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(130, 44)
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(func():
			Global.quality = i
			_refresh_quality()
			_changed())
		row.add_child(b)
		_quality_buttons.append(b)
	_refresh_quality()
	var hint := UiKit.label("Низкое — максимум FPS · Среднее — свет без теней · Высокое — свечение и тени", 14, Color(1, 1, 1, 0.45))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_box.add_child(hint)


func _refresh_quality() -> void:
	for i in _quality_buttons.size():
		_quality_buttons[i].button_pressed = i == Global.quality


## Лимит кадров: 30 / 60 / без ограничения (30 бережёт батарею).
func _fps_row() -> void:
	var row := _row("Лимит FPS")
	var opts := [[30, "30"], [60, "60"], [0, "Без лимита"]]
	var btns: Array = []
	for o in opts:
		var b := Button.new()
		b.text = o[1]
		b.toggle_mode = true
		b.button_pressed = Global.fps_limit == o[0]
		b.custom_minimum_size = Vector2(130, 44)
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(func():
			Global.fps_limit = o[0]
			for x in btns:
				x.button_pressed = x == b
			_changed())
		row.add_child(b)
		btns.append(b)
