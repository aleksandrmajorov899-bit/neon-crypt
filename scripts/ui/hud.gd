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
var _boss_bar: BossBar
var _floor_label: Label
var _score_label: Label
var _msg: Label
var _msg_tween: Tween
var _fade_rect: ColorRect
var _overlay: Control = null
var _overlay_kind := ""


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

	_fade_rect = ColorRect.new()
	_fade_rect.color = Color(0, 0, 0, 0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade_rect)


func _process(_delta: float) -> void:
	_floor_label.text = "СЕКТОР %d/%d · %s" % [Global.floor_num, Global.FLOOR_COUNT, Global.floor_name()]
	_score_label.text = "Очки: %d" % Global.score
	_stats.queue_redraw()
	_minimap.queue_redraw()
	if boss != null and is_instance_valid(boss) and not boss.dead:
		_boss_bar.visible = true
		_boss_bar.value = boss.hp / boss.max_hp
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


## Затемнение экрана, вызов callback в темноте, затем проявление.
func fade(callback: Callable) -> void:
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.35)
	tw.tween_callback(callback)
	tw.tween_interval(0.1)
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.45)


# ---------- Пауза и финальные экраны ----------
func show_pause() -> void:
	if _overlay != null or game.game_over:
		return
	get_tree().paused = true
	game.touch.reset()
	_make_overlay("pause", "ПАУЗА", UiKit.CYAN, [
		"Сектор %d: %s" % [Global.floor_num, Global.floor_name()],
		"Очки: %d   Уничтожено вирусов: %d" % [Global.score, Global.kills],
	], [["Продолжить", _resume], ["Заново", _restart], ["В меню", _to_menu]])


func _resume() -> void:
	_close_overlay()
	get_tree().paused = false


func show_end(won: bool, record: bool) -> void:
	game.touch.visible = false
	var title := "СИСТЕМА ОЧИЩЕНА" if won else "NEON-1 УДАЛЁН"
	var col := Color(0.4, 1.0, 0.7) if won else Color(1.0, 0.3, 0.4)
	var story := "ROT.exe удалён. NEON-1 переходит в режим ожидания…" if won \
		else "Целостность NEON-1: 0%. Заражение продолжается…"
	var lines := [
		story,
		"",
		"Очки: %d%s" % [Global.score, "   — НОВЫЙ РЕКОРД!" if record else ""],
		"Рекорд: %d" % Global.best_score,
		"Сектор: %d/%d   Уничтожено вирусов: %d" % [Global.floor_num, Global.FLOOR_COUNT, Global.kills],
		"Время: %d:%02d" % [int(Global.run_time) / 60, int(Global.run_time) % 60],
	]
	_make_overlay("end", title, col, lines, [["Ещё раз", _restart], ["В меню", _to_menu]])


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
## Панель характеристик игрока (рисуется через _draw).
class StatsPanel extends Control:
	var player: Player

	func _draw() -> void:
		if player == null:
			return
		draw_rect(Rect2(-10, -8, 330, 150), Color(0, 0, 0, 0.35))
		_bar(0.0, "HP", player.hp, player.max_hp, Color(1.0, 0.3, 0.38), true)
		_bar(26.0, "ЩИТ", player.shield, player.max_shield, Color(0.6, 0.78, 1.0), true)
		_bar(52.0, "ЭН", player.energy, player.max_energy, Color(0.25, 0.6, 1.0), false)
		var font := ThemeDB.fallback_font
		for i in player.weapons.size():
			var w: Dictionary = Weapons.DATA[player.weapons[i]]
			var active := i == player.current
			var cost: int = w["cost"]
			var text := "%s%s   %s" % ["> " if active else "   ", w["name"], ("%d эн" % cost) if cost > 0 else "беск."]
			var col: Color = w["color"] if active else Color(0.6, 0.6, 0.7, 0.7)
			draw_string(font, Vector2(0, 100 + i * 24), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19 if active else 16, col)

	func _bar(y: float, title: String, v: int, mx: int, col: Color, segmented: bool) -> void:
		var font := ThemeDB.fallback_font
		var x := 48.0
		var w := 200.0
		var h := 18.0
		draw_string(font, Vector2(0, y + 15), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
		draw_rect(Rect2(x, y, w, h), Color(0, 0, 0, 0.6))
		if segmented:
			var seg := w / mx
			for i in mx:
				var r := Rect2(x + i * seg + 1, y + 1, seg - 2, h - 2)
				draw_rect(r, col if i < v else Color(col, 0.12))
		else:
			draw_rect(Rect2(x, y, w * float(v) / mx, h), col)
		draw_rect(Rect2(x, y, w, h), Color(col, 0.7), false, 1.5)
		draw_string(font, Vector2(x + w + 8, y + 15), "%d/%d" % [v, mx], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)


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

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		var col := Color(1.0, 0.25, 0.7) if value > 0.5 else Color(1.0, 0.2, 0.25)
		draw_string(font, Vector2(0, 14), "ЯДРО ВИРУСА  ROT.core", HORIZONTAL_ALIGNMENT_CENTER, size.x, 17, col)
		var r := Rect2(0, 20, size.x, 16)
		draw_rect(r, Color(0, 0, 0, 0.6))
		draw_rect(Rect2(r.position, Vector2(r.size.x * value, r.size.y)), col)
		draw_rect(r, Color(col, 0.9), false, 2.0)
