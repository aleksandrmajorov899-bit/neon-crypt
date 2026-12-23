class_name HUD
extends CanvasLayer
## Интерфейс поверх игры (CanvasLayer не двигается вместе с камерой):
## полоски HP/щита/энергии, оружие, сектор и очки, мини-карта, шкала босса,
## сообщения, пауза, экраны победы и поражения, затемнение при переходе.

var game: Game
var player: Player
var boss: Enemy = null

var _stats: StatsPanel
var _minimap: Minimap
var _combo: Control
var _boss_bar: BossBar
var _floor_label: Label
var _score_label: Label
var _msg: Label
var _msg_tween: Tween
var _fade_rect: ColorRect
var _glitch_mat: ShaderMaterial
var _bar_top: ColorRect
var _bar_bottom: ColorRect
var _title: Label
var _subtitle: Label
var _cine_tween: Tween
var _overlay: Control = null
var _overlay_kind := ""
var _fading := false     # идёт переход между секторами
var _shown_score := 0
var _rerolled := false
var _frame := 0
var _noise: Control


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS   # работает и во время паузы

	_stats = StatsPanel.new()
	_stats.player = player
	_stats.position = Vector2(20, 16)
	_stats.size = Vector2(340, 160)
	_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stats)

	_floor_label = UiKit.label("", 22, Color(0.75, 1.0, 1.0))
	_floor_label.anchor_right = 1.0
	_floor_label.offset_top = 10
	_floor_label.offset_bottom = 40
	add_child(_floor_label)

	_score_label = UiKit.label("", 18, Color(1, 1, 1, 0.8))
	_score_label.anchor_right = 1.0
	_score_label.offset_top = 38
	_score_label.offset_bottom = 64
	add_child(_score_label)

	_boss_bar = BossBar.new()
	_boss_bar.anchor_left = 0.5
	_boss_bar.anchor_right = 0.5
	_boss_bar.offset_left = -300
	_boss_bar.offset_right = 300
	_boss_bar.offset_top = 70
	_boss_bar.offset_bottom = 110
	_boss_bar.visible = false
	add_child(_boss_bar)

	_combo = ComboView.new()
	_combo.anchor_left = 1.0
	_combo.anchor_right = 1.0
	_combo.offset_left = -260
	_combo.offset_right = -20
	_combo.offset_top = 232
	_combo.offset_bottom = 300
	_combo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_combo)

	_minimap = Minimap.new()
	_minimap.game = game
	_minimap.anchor_left = 1.0
	_minimap.anchor_right = 1.0
	_minimap.offset_left = -236
	_minimap.offset_right = -16
	_minimap.offset_top = 12
	_minimap.offset_bottom = 152
	_minimap.clip_contents = true
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_minimap)

	var pause_btn := UiKit.button("II", 26)
	pause_btn.custom_minimum_size = Vector2(64, 56)
	pause_btn.anchor_left = 1.0
	pause_btn.anchor_right = 1.0
	pause_btn.offset_left = -80
	pause_btn.offset_right = -16
	pause_btn.offset_top = 162
	pause_btn.offset_bottom = 218
	pause_btn.focus_mode = Control.FOCUS_NONE
	pause_btn.pressed.connect(show_pause)
	add_child(pause_btn)

	_msg = UiKit.label("", 34, Color.WHITE)
	_msg.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_msg.add_theme_constant_override("outline_size", 8)
	_msg.anchor_right = 1.0
	_msg.anchor_top = 0.3
	_msg.anchor_bottom = 0.3
	_msg.offset_bottom = 50
	_msg.modulate.a = 0.0
	_msg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_msg)

	# Кинематографичные полосы сверху и снизу + крупный титр
	_bar_top = ColorRect.new()
	_bar_top.color = Color.BLACK
	_bar_top.anchor_right = 1.0
	_bar_top.offset_bottom = 0
	_bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar_top)
	_bar_bottom = ColorRect.new()
	_bar_bottom.color = Color.BLACK
	_bar_bottom.anchor_top = 1.0
	_bar_bottom.anchor_bottom = 1.0
	_bar_bottom.anchor_right = 1.0
	_bar_bottom.offset_top = 0
	_bar_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar_bottom)
	_title = UiKit.label("", 84, Color.WHITE, 24)
	_title.anchor_right = 1.0
	_title.anchor_top = 0.5
	_title.anchor_bottom = 0.5
	_title.offset_top = -80
	_title.offset_bottom = 20
	_title.modulate.a = 0.0
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title)
	_subtitle = UiKit.label("", 28, Color(1, 1, 1, 0.85))
	_subtitle.anchor_right = 1.0
	_subtitle.anchor_top = 0.5
	_subtitle.anchor_bottom = 0.5
	_subtitle.offset_top = 24
	_subtitle.offset_bottom = 64
	_subtitle.modulate.a = 0.0
	_subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_subtitle)

	# Глитч-переход (шейдер glitch.gdshader поверх всего)
	# Помехи на экране (дебафф «Помехи»)
	_noise = NoiseView.new()
	_noise.player = player
	_noise.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_noise.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_noise)
	move_child(_noise, 0)

	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glitch_mat = ShaderMaterial.new()
	_glitch_mat.shader = load("res://shaders/glitch.gdshader")
	_fade_rect.material = _glitch_mat
	add_child(_fade_rect)


func _process(_delta: float) -> void:
	if Global.endless:
		_floor_label.text = "СЕКТОР %d · %s · БЕСКОНЕЧНЫЙ РЕЖИМ" % [Global.floor_num, Global.floor_name()]
	else:
		_floor_label.text = "СЕКТОР %d/%d · %s" % [Global.floor_num, Global.FLOOR_COUNT, Global.floor_name()]
	# «Крутящийся» счётчик: показанное значение плавно догоняет настоящее
	if _shown_score < Global.score:
		_shown_score = mini(Global.score, _shown_score + maxi(1, int((Global.score - _shown_score) * 0.15)))
		_score_label.modulate = Color(1.3, 1.2, 0.6)
	else:
		_score_label.modulate = _score_label.modulate.lerp(Color.WHITE, 0.1)
	_score_label.text = "Очки: %d   ·   Данные: %d" % [_shown_score, Global.data]
	if Global.show_fps:
		_score_label.text += "   ·   FPS %d" % Engine.get_frames_per_second()
	var cr: Room = game.current_room
	if cr != null and cr.in_combat and cr.event == "timed":
		_score_label.text += "   ·   НА ВРЕМЯ: %d с" % maxi(0, int(cr.event_time)) if cr.event_time > 0.0 else "   ·   время вышло"
	# Оптимизация: панель перерисовываем через кадр, мини-карту — раз в 6 кадров
	_frame += 1
	if _frame % 2 == 0:
		_stats.queue_redraw()
	if _frame % 6 == 0:
		_minimap.queue_redraw()
	_combo.queue_redraw()
	if player.has_debuff("noise") or _noise.get("was_on"):
		_noise.queue_redraw()
	if boss != null and is_instance_valid(boss) and not boss.dead:
		_boss_bar.visible = true
		_boss_bar.value = boss.hp / boss.max_hp
		_boss_bar.title = boss.display_name
		_boss_bar.queue_redraw()
	else:
		_boss_bar.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if _overlay == null:
			show_pause()
		elif _overlay_kind == "pause":
			_resume()


func set_boss(b: Enemy) -> void:
	boss = b


func show_message(text: String, color := Color.WHITE, duration := 2.0) -> void:
	_msg.text = text
	_msg.add_theme_color_override("font_color", color)
	_msg.modulate.a = 1.0
	if _msg_tween != null:
		_msg_tween.kill()
	_msg_tween = create_tween()
	_msg_tween.tween_interval(duration)
	_msg_tween.tween_property(_msg, "modulate:a", 0.0, 0.5)


## Глитч-переход: экран «ломается» до чёрного, вызывается callback, затем картинка «собирается».
func fade(callback: Callable) -> void:
	_fading = true
	var tw := create_tween()
	tw.tween_method(_set_glitch, 0.0, 1.0, 0.5)
	tw.tween_callback(func():
		_fading = false
		callback.call())
	tw.tween_interval(0.15)
	tw.tween_method(_set_glitch, 1.0, 0.0, 0.6)


func _set_glitch(v: float) -> void:
	_glitch_mat.set_shader_parameter("amount", v)


## Кинематографичная заставка: полосы сверху/снизу, «удар» крупного титра, наезд камеры.
func cinematic(title: String, subtitle: String, color: Color, duration := 2.4, zoom := 0.0) -> void:
	if _cine_tween != null:
		_cine_tween.kill()
	_title.text = title
	_title.add_theme_color_override("font_color", color)
	_title.add_theme_color_override("font_outline_color", Color(color, 0.35))
	_subtitle.text = subtitle
	_title.pivot_offset = Vector2(get_viewport().get_visible_rect().size.x / 2.0, 50)
	_title.scale = Vector2(2.2, 2.2)
	var bar_h := 84.0
	var tw := create_tween()
	_cine_tween = tw
	tw.set_parallel(true)
	tw.tween_property(_bar_top, "offset_bottom", bar_h, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_bar_bottom, "offset_top", -bar_h, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_title, "modulate:a", 1.0, 0.15).set_delay(0.2)
	tw.tween_property(_title, "scale", Vector2.ONE, 0.3).set_delay(0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_subtitle, "modulate:a", 1.0, 0.3).set_delay(0.5)
	tw.tween_callback(func(): FX.shake(8.0)).set_delay(0.45)
	if zoom > 0.0:
		tw.tween_property(game.camera, "zoom", Vector2.ONE * Global.camera_zoom * zoom / 1.2, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.chain().tween_interval(duration)
	tw.chain().set_parallel(true)
	tw.tween_property(_bar_top, "offset_bottom", 0.0, 0.4)
	tw.tween_property(_bar_bottom, "offset_top", 0.0, 0.4)
	tw.tween_property(_title, "modulate:a", 0.0, 0.3)
	tw.tween_property(_subtitle, "modulate:a", 0.0, 0.3)
	if zoom > 0.0:
		tw.tween_property(game.camera, "zoom", Vector2.ONE * Global.camera_zoom, 0.8).set_trans(Tween.TRANS_CUBIC)


# ---------- Пауза и финальные экраны ----------
func show_pause() -> void:
	# Во время перехода между секторами паузу не открываем: переход сам снимает паузу
	if _overlay != null or _fading or game.game_over:
		return
	get_tree().paused = true
	game.touch.reset()
	_make_overlay("pause", "ПАУЗА", UiKit.CYAN, [
		"Сектор %d: %s" % [Global.floor_num, Global.floor_name()],
		"Очки: %d   Уничтожено вирусов: %d" % [Global.score, Global.kills],
	], [["Продолжить", _resume], ["Сборка", _open_build], ["Настройки", _open_settings], ["Заново", _restart], ["В меню", _to_menu]])


## Экран «Сборка»: все перки, оружие с характеристиками и итоговые множители.
func _open_build() -> void:
	if _overlay != null:
		_overlay.visible = false
	var bg := ColorRect.new()
	bg.color = Color(0.0, 0.0, 0.03, 0.95)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(bg)
	var view := BuildView.new()
	view.player = player
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_child(view)
	var back := UiKit.button("Назад")
	back.anchor_left = 0.5
	back.anchor_right = 0.5
	back.anchor_top = 1.0
	back.anchor_bottom = 1.0
	back.offset_left = -170
	back.offset_right = 170
	back.offset_top = -86
	back.offset_bottom = -20
	back.pressed.connect(func():
		bg.queue_free()
		if _overlay != null:
			_overlay.visible = true)
	back.add_to_group("back_button")
	bg.add_child(back)


## Настройки прямо во время игры (игра остаётся на паузе).
func _open_settings() -> void:
	var panel := SettingsPanel.new()
	if _overlay != null:
		_overlay.visible = false
		panel.closed.connect(func():
			if _overlay != null:
				_overlay.visible = true)
	add_child(panel)


## Системная кнопка «Назад» в игре: пауза → продолжить; после конца забега → меню.
func on_back() -> void:
	match _overlay_kind:
		"": show_pause()
		"pause": _resume()
		"end": _to_menu()
		# выбор перка пропустить нельзя, поэтому «Назад» там ничего не делает


func _resume() -> void:
	_close_overlay()
	get_tree().paused = false


func show_end(won: bool, record: bool) -> void:
	game.touch.visible = false
	var title := "СИСТЕМА ОЧИЩЕНА" if won else ("%s УДАЛЁН" % Global.HEROES[Global.hero]["name"])
	var col := Color(0.4, 1.0, 0.7) if won else Color(1.0, 0.3, 0.4)
	var hero_name: String = Global.HEROES[Global.hero]["name"]
	var story := ("ROT.exe удалён. %s переходит в режим ожидания…" % hero_name) if won \
		else ("Целостность %s: 0%%. Заражение продолжается…" % hero_name)
	var lines := [
		story,
		"",
		"Очки: %d%s" % [Global.score, "   — НОВЫЙ РЕКОРД!" if record else ""],
		"Рекорд: %d" % Global.best_score,
		"Сектор: %d/%d   Уничтожено вирусов: %d" % [Global.floor_num, Global.FLOOR_COUNT, Global.kills],
		"Время: %d:%02d   Макс. комбо: %d   Перков: %d" % [int(Global.run_time) / 60, int(Global.run_time) % 60,
			int(Global.stats.get("max_combo", 0)), int(Global.stats.get("perks", 0))],
		"Получено урона: %d   Комнат без урона: %d" % [int(Global.stats.get("damage_taken", 0)), int(Global.stats.get("rooms_clean", 0))],
		"Ядер памяти получено: +%d (всего %d) — трать их в Лаборатории" % [Global.last_cores, Global.cores],
		_kills_line(),
	]
	var buttons := [["Ещё раз", _restart], ["В меню", _to_menu]]
	if won and not Global.endless:
		buttons.push_front(["Бесконечный режим", func():
			_close_overlay()
			game.continue_endless()])
	_make_overlay("end", title, col, lines, buttons)


## Строка «кого больше всего уничтожил».
func _kills_line() -> String:
	var names := {"bug": "Багов", "trojan": "Троянов", "worm": "Червей", "glitch": "Глитчей",
		"phantom": "Фантомов", "encryptor": "Шифровальщиков", "shard": "Осколков", "boss": "Ядер"}
	var by: Dictionary = Global.stats.get("kills_by", {})
	var parts: Array = []
	for k in by:
		parts.append("%s: %d" % [names.get(k, k), by[k]])
	return "  ·  ".join(parts)


## Выбор перка: три карточки, игра на паузе.
func show_perks(options: Array, on_pick: Callable, reset_reroll := false) -> void:
	if reset_reroll:
		_rerolled = false
	if Global.autotest:
		on_pick.call(options[0])
		return
	if _overlay != null:
		return
	get_tree().paused = true
	game.touch.reset()
	_overlay_kind = "perks"
	var bg := ColorRect.new()
	bg.color = Color(0.0, 0.0, 0.03, 0.82)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_overlay = bg
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 22)
	center.add_child(box)
	box.add_child(UiKit.label("ВЫБЕРИ ОБНОВЛЕНИЕ", 46, UiKit.CYAN, 12))
	box.add_child(UiKit.label("антивирус адаптируется к угрозе", 20, Color(1, 1, 1, 0.6)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var first: Button = null
	# «Второе мнение» из Лаборатории: перебросить карточки один раз
	if Global.lab_level("reroll") > 0 and not _rerolled:
		var rr := UiKit.button("Перебросить", 18)
		rr.custom_minimum_size = Vector2(200, 48)
		rr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		rr.pressed.connect(func():
			_rerolled = true
			_close_overlay()
			get_tree().paused = false
			var opts := Perks.roll(game.player.perks)
			show_perks(opts, on_pick))
		box.add_child(rr)
	for id in options:
		var d: Dictionary = Perks.DATA[id]
		var col: Color = d["color"]
		var lvl := game.player.perk(id)
		var txt := "%s\n\n%s" % [d["name"], d["desc"]]
		if Perks.is_cursed(id):
			txt = "ПРОКЛЯТЫЙ\n%s\n\n+ %s\n− %s" % [d["name"], d["desc"], d["minus"]]
		elif lvl > 0:
			txt += "\n\nуровень %d → %d" % [lvl, lvl + 1]
		for sid in Perks.completes(game.player.perks, id):
			txt += "\n\n>> СИНЕРГИЯ: " + Perks.SYNERGIES[sid]["name"]
		var b := UiKit.button(txt, 20)
		b.custom_minimum_size = Vector2(290 if options.size() > 3 else 320, 270)
		b.text = "\n\n" + b.text
		var icon_id: String = id
		var icon_col: Color = col
		b.draw.connect(func(): Icons.draw(b, icon_id, Vector2(b.size.x / 2, 46), 18.0, icon_col))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var st: StyleBoxFlat = b.get_theme_stylebox("normal").duplicate()
		st.border_color = col
		st.shadow_color = Color(col, 0.3)
		st.set_border_width_all(3)
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_color_override("font_color", col.lightened(0.4))
		b.pressed.connect(func():
			_close_overlay()
			get_tree().paused = false
			on_pick.call(id))
		row.add_child(b)
		# Карточки «въезжают» по очереди
		b.modulate.a = 0.0
		var tw := b.create_tween()
		tw.tween_interval(0.08 * row.get_child_count())
		tw.tween_property(b, "modulate:a", 1.0, 0.25)
		if first == null:
			first = b
	if first != null and not Global.use_touch():
		first.grab_focus()


## Магазин «Терминал обновлений» в начале нового сектора: покупки за «данные».
const SHOP := [
	["heal", "Патч целостности", "полностью восстановить HP", 10],
	["maxhp", "Расширение памяти", "+2 к макс. целостности", 18],
	["energy", "Аккумулятор", "+60 к макс. энергии и заряд", 12],
	["weapon", "Новая программа", "случайное оружие рядом", 15],
	["ult", "Модуль сканера", "полный заряд ультимейта", 14],
]


func show_shop() -> void:
	if Global.autotest or _overlay != null:
		return
	get_tree().paused = true
	game.touch.reset()
	_overlay_kind = "shop"
	var bg := ColorRect.new()
	bg.color = Color(0.0, 0.0, 0.03, 0.86)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_overlay = bg
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	box.add_child(UiKit.label("ТЕРМИНАЛ ОБНОВЛЕНИЙ", 44, Color(1.0, 0.85, 0.3), 10))
	var money := UiKit.label("", 24, Color(1, 1, 1, 0.85))
	box.add_child(money)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	box.add_child(grid)
	var buttons: Array = []
	var refresh := func():
		money.text = "Данные: %d" % Global.data
		for b in buttons:
			if not b.disabled:
				b.disabled = Global.data < int(b.get_meta("price"))
	for item in SHOP:
		var b := UiKit.button("%s\n%s\n[ %d ]" % [item[1], item[2], item[3]], 19)
		b.custom_minimum_size = Vector2(300, 120)
		b.set_meta("price", item[3])
		b.pressed.connect(func():
			if Global.data < int(item[3]):
				return
			Global.data -= int(item[3])
			_buy(item[0])
			b.disabled = true
			b.text = "%s\nКУПЛЕНО" % item[1]
			refresh.call())
		grid.add_child(b)
		buttons.append(b)
	var go := UiKit.button("Продолжить")
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	go.pressed.connect(func():
		_close_overlay()
		get_tree().paused = false)
	go.add_to_group("back_button")
	box.add_child(go)
	refresh.call()


func _buy(id: String) -> void:
	var p := player
	match id:
		"heal":
			p.hp = p.max_hp
		"maxhp":
			p.max_hp += 2
			p.hp += 2
		"energy":
			p.max_energy += 60
			p.energy = p.max_energy
		"weapon":
			var pk := Pickup.new()
			pk.kind = "weapon"
			pk.weapon_id = Weapons.random_id(p.weapons)
			pk.position = p.global_position + Vector2(0, -70)
			game.entities.add_child(pk)
		"ult":
			p.ult = 100.0
	Sfx.play("pickup")


func _restart() -> void:
	get_tree().paused = false
	Global.new_run()
	get_tree().reload_current_scene()


func _to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _make_overlay(kind: String, title: String, title_color: Color, lines: Array, buttons: Array) -> void:
	_close_overlay()
	_overlay_kind = kind
	var bg := ColorRect.new()
	bg.color = Color(0.0, 0.0, 0.03, 0.8)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_overlay = bg

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)

	box.add_child(UiKit.label(title, 60, title_color, 14))
	for l in lines:
		box.add_child(UiKit.label(l, 24, Color(0.85, 0.92, 1.0)))
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 16)
	box.add_child(spacer)
	var first: Button = null
	for b in buttons:
		var btn := UiKit.button(b[0])
		btn.pressed.connect(b[1])
		btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(btn)
		if first == null:
			first = btn
	if first != null and not Global.use_touch():
		first.grab_focus()


func _close_overlay() -> void:
	if _overlay != null:
		_overlay.queue_free()
	_overlay = null
	_overlay_kind = ""


# =====================================================================
## Панель характеристик игрока (рисуется через _draw): скошенные неоновые полоски с иконками.
class StatsPanel extends Control:
	var player: Player
	var _t := 0.0
	var _shown_hp := 6.0

	func _process(delta: float) -> void:
		_t += delta
		if player != null:
			_shown_hp = move_toward(_shown_hp, float(player.hp), delta * 3.0)

	func _draw() -> void:
		if player == null:
			return
		# Подложка-панель со скосом
		var bg := PackedVector2Array([Vector2(-12, -8), Vector2(330, -8), Vector2(306, 166), Vector2(-12, 166)])
		if not player.perks.is_empty():
			bg = PackedVector2Array([Vector2(-12, -8), Vector2(330, -8), Vector2(306, 212), Vector2(-12, 212)])
		draw_colored_polygon(bg, Color(0.0, 0.02, 0.05, 0.55))
		draw_polyline(PackedVector2Array([Vector2(330, -8), Vector2(306, 166), Vector2(-12, 166)]), Color(0.3, 0.9, 1.0, 0.35), 1.5)
		var low := player.hp <= 2 and int(_t * 4.0) % 2 == 0
		_bar(0.0, "heart", player.hp, player.max_hp, Color(1.0, 0.25, 0.4) if not low else Color.WHITE, true, _shown_hp)
		_bar(28.0, "shield", player.shield, player.max_shield, Color(0.55, 0.8, 1.0), true, -1.0)
		_bar(56.0, "bolt", player.energy, player.max_energy, Color(0.3, 0.6, 1.0), false, -1.0)
		# Карточки оружия
		for i in player.weapons.size():
			var w: Dictionary = Weapons.DATA[player.weapons[i]]
			var active := i == player.current
			var col: Color = w["color"] if active else Color(0.55, 0.6, 0.7, 0.6)
			var x := 0.0 + i * 152.0
			var card := Rect2(x, 90, 146, 44)
			draw_rect(card, Color(col, 0.16 if active else 0.06))
			draw_rect(card, Color(col, 0.9 if active else 0.4), false, 2.0 if active else 1.0)
			var cost: int = w["cost"]
			draw_string(FX.font, Vector2(x + 8, 110), w["name"], HORIZONTAL_ALIGNMENT_LEFT, 136, 15, col)
			draw_string(FX.font, Vector2(x + 8, 128), ("%d энергии" % cost) if cost > 0 else "бесконечно", HORIZONTAL_ALIGNMENT_LEFT, 136, 12, Color(col, 0.75))
			if active:
				draw_rect(Rect2(x, 90, 4, 44), col)
		# Полоска иконок перков (под панелью): иконка + уровень
		var i := 0
		for id in player.perks:
			var d: Dictionary = Perks.DATA.get(id, {})
			var pc: Color = d.get("color", Color.WHITE)
			var cell := Rect2(Vector2(i * 34, 176), Vector2(30, 30))
			draw_rect(cell, Color(0, 0, 0, 0.55))
			draw_rect(cell, Color(pc, 0.8), false, 1.5)
			Icons.draw(self, id, cell.get_center(), 9.0, pc)
			if int(player.perks[id]) > 1:
				draw_string(FX.font, cell.position + Vector2(20, 29), str(player.perks[id]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
			i += 1
		# Дебаффы: цветные плашки с таймером
		var dy := 214.0 if not player.perks.is_empty() else 176.0
		var dx := 0.0
		for id in player.debuffs:
			var info: Array = Player.DEBUFF_INFO[id]
			var dc: Color = info[1]
			var txt := "%s %.0f" % [info[0], ceil(float(player.debuffs[id]))]
			var w := FX.font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 14
			draw_rect(Rect2(dx, dy, w, 22), Color(dc, 0.25))
			draw_rect(Rect2(dx, dy, w, 22), dc, false, 1.5)
			draw_string(FX.font, Vector2(dx + 7, dy + 16), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, dc)
			dx += w + 6
		# Заряд ультимейта «Сканер»
		var uk := player.ult / 100.0
		var ucol := Color(0.6, 1.0, 1.0) if uk < 1.0 else Color.WHITE.lerp(Color(0.6, 1.0, 1.0), 0.5 + 0.5 * sin(_t * 8.0))
		draw_string(FX.font, Vector2(0, 156), "СКАНЕР", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ucol)
		draw_rect(Rect2(64, 146, 180, 10), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(64, 146, 180 * uk, 10), ucol)
		draw_rect(Rect2(64, 146, 180, 10), Color(ucol, 0.7), false, 1.0)
		if uk >= 1.0:
			draw_string(FX.font, Vector2(252, 156), "R" if not Global.use_touch() else "ГОТОВ", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ucol)

	func _bar(y: float, icon: String, v: int, mx: int, col: Color, segmented: bool, ghost: float) -> void:
		_icon(Vector2(12, y + 10), icon, col)
		var x := 32.0
		var w := 210.0
		var h := 18.0
		var sk := 8.0   # скос
		draw_colored_polygon(_para(x, y, w, h, sk), Color(0, 0, 0, 0.6))
		if segmented and mx <= 20:   # сегменты — только для небольших значений (иначе сотни фигур)
			var seg := w / mx
			for i in mx:
				var filled := i < v
				var c := col if filled else Color(col, 0.1)
				if not filled and ghost > float(i):
					c = Color(1, 1, 1, 0.5)   # «тающий» след потерянного здоровья
				draw_colored_polygon(_para(x + i * seg + 2, y + 2, seg - 4, h - 4, sk * 0.8), c)
		else:
			var k := float(v) / mx
			if k > 0.0:
				draw_colored_polygon(_para(x + 2, y + 2, (w - 4) * k, h - 4, sk * 0.8), col)
		var outline := _para(x, y, w, h, sk)
		outline.append(outline[0])
		draw_polyline(outline, Color(col, 0.8), 1.5, true)
		draw_string(FX.font, Vector2(x + w + 12, y + 15), "%d" % v, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
		draw_string(FX.font, Vector2(x + w + 12 + (str(v).length() * 10.0), y + 15), "/%d" % mx, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.5))

	## Параллелограмм (скошенный прямоугольник).
	func _para(x: float, y: float, w: float, h: float, sk: float) -> PackedVector2Array:
		return PackedVector2Array([Vector2(x + sk, y), Vector2(x + w + sk, y), Vector2(x + w, y + h), Vector2(x, y + h)])

	func _icon(c: Vector2, icon: String, col: Color) -> void:
		match icon:
			"heart":
				draw_circle(c + Vector2(-4, -2), 4.5, col)
				draw_circle(c + Vector2(4, -2), 4.5, col)
				draw_colored_polygon(PackedVector2Array([c + Vector2(-8.5, -1), c + Vector2(8.5, -1), c + Vector2(0, 9)]), col)
			"shield":
				draw_colored_polygon(PackedVector2Array([c + Vector2(-8, -8), c + Vector2(8, -8), c + Vector2(8, 1), c + Vector2(0, 9), c + Vector2(-8, 1)]), col)
			"bolt":
				draw_colored_polygon(PackedVector2Array([c + Vector2(2, -10), c + Vector2(-6, 2), c + Vector2(0, 2), c + Vector2(-2, 10), c + Vector2(6, -2), c + Vector2(0, -2)]), col)


## Счётчик серии убийств (комбо) с полоской оставшегося времени.
class ComboView extends Control:
	func _draw() -> void:
		if Global.combo < 3:
			return
		var mult := Global.combo_mult()
		var col: Color = [Color.WHITE, Color(0.3, 1.0, 0.6), Color(1.0, 0.85, 0.3), Color(1.0, 0.5, 0.2), Color(1.0, 0.25, 0.45)][mult - 1]
		var pulse := 1.0 + 0.08 * sin(Time.get_ticks_msec() * 0.02)
		draw_string(FX.font, Vector2(0, 34), "x%d" % mult, HORIZONTAL_ALIGNMENT_RIGHT, size.x, int(40 * pulse), col)
		draw_string(FX.font, Vector2(0, 54), "КОМБО %d" % Global.combo, HORIZONTAL_ALIGNMENT_RIGHT, size.x, 16, Color(col, 0.85))
		var k := clampf(Global.combo_t / Global.COMBO_TIME, 0.0, 1.0)
		draw_rect(Rect2(size.x - 140, 62, 140 * k, 4), col)


## Экранные помехи: случайные горизонтальные полосы, пока действует дебафф «Помехи».
class NoiseView extends Control:
	var player: Player
	var was_on := false

	func _draw() -> void:
		was_on = player != null and player.has_debuff("noise")
		if not was_on:
			return
		for i in 18:
			var y := randf() * size.y
			draw_rect(Rect2(0, y, size.x, randf_range(1.0, 4.0)), Color(1, 1, 1, randf_range(0.03, 0.12)))
		for i in 3:
			var y := randf() * size.y
			draw_rect(Rect2(randf_range(-40, 0), y, size.x, randf_range(6, 18)), Color(randf(), 1.0, randf(), 0.06))


## Содержимое экрана «Сборка».
class BuildView extends Control:
	var player: Player

	func _draw() -> void:
		var s := size
		draw_string(FX.font, Vector2(0, 54), "СБОРКА", HORIZONTAL_ALIGNMENT_CENTER, s.x, 40, UiKit.CYAN)
		var h: Dictionary = Global.HEROES[Global.hero]
		draw_string(FX.font, Vector2(0, 86), "%s · сложность: %s" % [h["name"], Global.DIFFICULTY_NAMES[Global.difficulty]], HORIZONTAL_ALIGNMENT_CENTER, s.x, 18, Color(1, 1, 1, 0.6))
		# Левая колонка — перки
		var x0 := s.x * 0.06
		var y := 130.0
		draw_string(FX.font, Vector2(x0, y), "ПЕРКИ", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1.0, 0.85, 0.3))
		y += 14
		if player.perks.is_empty():
			draw_string(FX.font, Vector2(x0, y + 30), "пока нет — зачищай комнаты", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.5))
		for id in player.perks:
			var d: Dictionary = Perks.DATA.get(id, {})
			var pc: Color = d.get("color", Color.WHITE)
			Icons.draw(self, id, Vector2(x0 + 18, y + 22), 12.0, pc)
			draw_string(FX.font, Vector2(x0 + 44, y + 20), "%s  ур. %d" % [d.get("name", id), int(player.perks[id])], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, pc)
			var desc: String = d.get("desc", "")
			if d.has("minus"):
				desc = "+ " + desc + "   − " + d["minus"]
			draw_string(FX.font, Vector2(x0 + 44, y + 38), desc, HORIZONTAL_ALIGNMENT_LEFT, s.x * 0.45, 13, Color(1, 1, 1, 0.6))
			y += 48
		# Активные синергии
		for sid in Perks.SYNERGIES:
			if player.has_syn(sid):
				var sd: Dictionary = Perks.SYNERGIES[sid]
				draw_string(FX.font, Vector2(x0, y + 22), "СИНЕРГИЯ «%s»: %s" % [sd["name"], sd["desc"]], HORIZONTAL_ALIGNMENT_LEFT, s.x * 0.48, 15, Color(1.0, 0.85, 0.3))
				y += 26
		# Правая колонка — оружие и итоговые множители
		var x1 := s.x * 0.56
		y = 130.0
		draw_string(FX.font, Vector2(x1, y), "ОРУЖИЕ", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1.0, 0.85, 0.3))
		y += 30
		for id in player.weapons:
			var w: Dictionary = Weapons.DATA[id]
			var wc: Color = w["color"]
			var dmg := float(w.get("damage", 0)) * player.damage_mult()
			var cd := float(w["cooldown"]) * pow(0.8, player.perk("rapid"))
			draw_string(FX.font, Vector2(x1, y), w["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, wc)
			draw_string(FX.font, Vector2(x1, y + 20), "урон %.1f · %.1f выстр/с · энергия %d" % [dmg, 1.0 / cd, int(w["cost"])], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.7))
			y += 52
		y += 10
		draw_string(FX.font, Vector2(x1, y), "ИТОГО", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1.0, 0.85, 0.3))
		var lines := [
			"Урон: x%.2f" % player.damage_mult(),
			"Скорострельность: x%.2f" % (1.0 / pow(0.8, player.perk("rapid"))),
			"Скорость: x%.2f" % (player.speed_mult * (1.0 + 0.15 * player.perk("speed"))),
			"HP %d · щит %d · энергия %d" % [player.max_hp, player.max_shield, player.max_energy],
		]
		for i in lines.size():
			draw_string(FX.font, Vector2(x1, y + 28 + i * 24), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.85, 0.95, 1.0))


## Мини-карта: показывает посещённые комнаты и соседние с ними.
class Minimap extends Control:
	var game: Game
	const CELL := Vector2(30, 22)
	const BOX := Vector2(22, 14)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.3, 0.9, 1.0, 0.4), false, 1.5)
		if game == null or game.rooms.is_empty():
			return
		var cur: Room = game.current_room if game.current_room != null else game.rooms[0]
		var origin := size / 2 - Vector2(cur.cell) * CELL
		for r in game.rooms:
			if not _known(r):
				continue
			for nb in r.neighbours:
				if _known(nb):
					draw_line(origin + Vector2(r.cell) * CELL, origin + Vector2(nb.cell) * CELL, Color(1, 1, 1, 0.3), 2.0)
		for r in game.rooms:
			if not _known(r):
				continue
			var c := origin + Vector2(r.cell) * CELL
			var rect := Rect2(c - BOX / 2, BOX)
			var edge: Color = r.palette["edge"]
			if r == cur:
				draw_rect(rect, Color.WHITE)
			elif r.visited:
				draw_rect(rect, Color(edge, 0.5))
			else:
				draw_rect(rect, Color(0.3, 0.3, 0.4, 0.5))
			draw_rect(rect, Color(edge, 0.9), false, 1.0)
			if r.type == "end":
				draw_circle(c, 4.0, Color(1.0, 0.25, 0.35))
			elif r.type == "treasure":
				draw_circle(c, 4.0, Color(1.0, 0.85, 0.3))
			elif r.type == "shop":
				draw_rect(Rect2(c - Vector2(4, 4), Vector2(8, 8)), Color(0.4, 1.0, 0.6))

	func _known(r: Room) -> bool:
		if r.visited:
			return true
		for nb in r.neighbours:
			if nb.visited:
				return true
		return false


## Шкала здоровья босса.
class BossBar extends Control:
	var value := 1.0
	var title := ""

	func _draw() -> void:
		var font := FX.font
		var col := Color(1.0, 0.25, 0.7) if value > 0.5 else Color(1.0, 0.2, 0.25)
		draw_string(font, Vector2(0, 14), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 17, col)
		var r := Rect2(0, 20, size.x, 16)
		draw_rect(r, Color(0, 0, 0, 0.6))
		draw_rect(Rect2(r.position, Vector2(r.size.x * value, r.size.y)), col)
		draw_rect(r, Color(col, 0.9), false, 2.0)
