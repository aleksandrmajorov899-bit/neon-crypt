class_name TouchControls
extends CanvasLayer
## Сенсорное управление для телефона.
## Левая половина экрана — плавающий джойстик (появляется там, где коснулись).
## Справа — кнопки ОГОНЬ, РЫВОК и СМЕНА/ВЗЯТЬ.
## Поддерживается мультитач: каждый палец отслеживается по его индексу.

const JOY_BASE := 90.0

var move_vector := Vector2.ZERO
var fire_held := false
var action_text := "СМЕНА"

var _fingers: Dictionary = {}   # индекс пальца -> "joy" / "fire" / "dash" / "action"
var _pending: Dictionary = {}   # одноразовые нажатия, ждущие обработки игроком
var _joy_center := Vector2.ZERO
var _joy_active := false
var _canvas: Control


func _ready() -> void:
	layer = 5
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_on_draw)
	add_child(_canvas)


## Было ли нажатие кнопки (сбрасывается после чтения).
func _joy_r() -> float:
	return JOY_BASE * Global.button_scale


func consume(button: String) -> bool:
	if _pending.get(button, false):
		_pending[button] = false
		return true
	return false


## Отпустить всё (например, при паузе).
func reset() -> void:
	_fingers.clear()
	_pending.clear()
	_joy_active = false
	move_vector = Vector2.ZERO
	fire_held = false


## Положение и радиус кнопок зависят от размера экрана.
func _buttons() -> Dictionary:
	var s := _canvas.get_viewport_rect().size
	var k := Global.button_scale
	var br := Vector2(s.x, s.y)   # правый нижний угол
	return {
		"fire": [br - Vector2(150, 150) * k, 82.0 * k],
		"dash": [br - Vector2(310, 95) * k, 56.0 * k],
		"action": [br - Vector2(120, 320) * k, 52.0 * k],
		"ult": [br - Vector2(300, 245) * k, 48.0 * k],
	}


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_down(event.index, event.position)
		else:
			_touch_up(event.index)
	elif event is InputEventScreenDrag:
		if _fingers.get(event.index, "") == "joy":
			_update_joy(event.position)


func _touch_down(index: int, pos: Vector2) -> void:
	var buttons := _buttons()
	for b in buttons:
		var center: Vector2 = buttons[b][0]
		var r: float = buttons[b][1]
		if pos.distance_to(center) < r * 1.3:
			_fingers[index] = b
			if b == "fire":
				fire_held = true
			else:
				_pending[b] = true
			return
	var s := _canvas.get_viewport_rect().size
	if Global.fixed_joystick:
		# Фиксированный джойстик: стоит на месте, касание засчитывается рядом с ним
		var home := _joy_home()
		if pos.distance_to(home) < _joy_r() * 1.8:
			_fingers[index] = "joy"
			_joy_active = true
			_joy_center = home
			_update_joy(pos)
		return
	if pos.x < s.x * 0.5 and pos.y > 140:
		_fingers[index] = "joy"
		_joy_active = true
		_joy_center = pos
		move_vector = Vector2.ZERO


func _touch_up(index: int) -> void:
	var what: String = _fingers.get(index, "")
	_fingers.erase(index)
	if what == "joy":
		_joy_active = false
		move_vector = Vector2.ZERO
	elif what == "fire":
		fire_held = false


func _joy_home() -> Vector2:
	return Vector2(200, _canvas.get_viewport_rect().size.y - 180)


func _update_joy(pos: Vector2) -> void:
	var offset := pos - _joy_center
	# Если палец ушёл далеко — плавающий джойстик «едет» за ним, фиксированный — нет
	if Global.fixed_joystick:
		move_vector = offset.limit_length(_joy_r()) / _joy_r()
		if move_vector.length() < 0.15:
			move_vector = Vector2.ZERO
		return
	if offset.length() > _joy_r():
		_joy_center = pos - offset.normalized() * _joy_r()
		offset = pos - _joy_center
	move_vector = offset / _joy_r()
	if move_vector.length() < 0.15:
		move_vector = Vector2.ZERO


func _process(_delta: float) -> void:
	_canvas.modulate.a = Global.button_alpha
	var player: Player = null
	if Global.game != null and is_instance_valid(Global.game):
		player = Global.game.player
	if player != null and player._has_pickup():
		action_text = "ВЗЯТЬ"
	else:
		action_text = "СМЕНА"
	_canvas.queue_redraw()


func _on_draw() -> void:
	var s := _canvas.get_viewport_rect().size
	var cyan := Color(0.3, 0.9, 1.0)
	var font := FX.font

	# Джойстик
	var center := _joy_center if _joy_active else _joy_home()
	var alpha := 0.55 if _joy_active else 0.25
	_canvas.draw_circle(center, _joy_r(), Color(1, 1, 1, 0.05))
	_canvas.draw_arc(center, _joy_r(), 0, TAU, 48, Color(cyan, alpha), 2.0, true)
	_canvas.draw_circle(center + move_vector * _joy_r(), 34.0, Color(cyan, alpha * 0.7))

	# Кнопки
	var labels := {"fire": "ОГОНЬ", "dash": "РЫВОК", "action": action_text, "ult": "СКАН"}
	var colors := {"fire": Color(1.0, 0.35, 0.45), "dash": cyan, "action": Color(1.0, 0.85, 0.3), "ult": Color(0.7, 1.0, 1.0)}
	var ult_k := 0.0
	if Global.game != null and is_instance_valid(Global.game):
		ult_k = Global.game.player.ult / 100.0
	var buttons := _buttons()
	for b in buttons:
		var c: Vector2 = buttons[b][0]
		var r: float = buttons[b][1]
		var col: Color = colors[b]
		var pressed := _fingers.values().has(b)
		_canvas.draw_circle(c, r, Color(col, 0.28 if pressed else 0.12))
		if b == "ult":
			# кнопка ульты: кольцо заполняется по мере заряда
			_canvas.draw_arc(c, r, -PI / 2, -PI / 2 + TAU * ult_k, 48, Color(col, 1.0 if ult_k >= 1.0 else 0.5), 5.0, true)
			if ult_k < 1.0:
				col = Color(col, 0.4)
		else:
			_canvas.draw_arc(c, r, 0, TAU, 48, Color(col, 0.8), 3.0, true)
		var icon: String = b
		if b == "action":
			icon = "pickup" if action_text == "ВЗЯТЬ" else "swap"
		_draw_icon(icon, c, r, Color(1, 1, 1, 0.92 if not (b == "ult" and ult_k < 1.0) else 0.4))


## Иконки кнопок, нарисованные примитивами (без картинок).
func _draw_icon(icon: String, c: Vector2, r: float, col: Color) -> void:
	var k := r * 0.42
	var w := 3.5
	match icon:
		"fire":   # прицел
			_canvas.draw_arc(c, k, 0, TAU, 32, col, w, true)
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				_canvas.draw_line(c + d * k * 0.55, c + d * k * 1.45, col, w, true)
			_canvas.draw_circle(c, 4.0, col)
		"dash":   # двойная стрелка вправо
			for off in [-0.45, 0.35]:
				var o := c + Vector2(off * k, 0)
				_canvas.draw_polyline(PackedVector2Array([o + Vector2(-k * 0.45, -k * 0.75), o + Vector2(k * 0.45, 0), o + Vector2(-k * 0.45, k * 0.75)]), col, w + 1.0, true)
		"swap":   # две круговые стрелки
			_canvas.draw_arc(c, k * 0.85, PI * 1.1, PI * 1.9, 16, col, w, true)
			_canvas.draw_arc(c, k * 0.85, PI * 0.1, PI * 0.9, 16, col, w, true)
			var a1 := c + Vector2.from_angle(PI * 1.9) * k * 0.85
			_canvas.draw_colored_polygon(PackedVector2Array([a1 + Vector2(-2, -9), a1 + Vector2(9, 2), a1 + Vector2(-5, 6)]), col)
			var a2 := c + Vector2.from_angle(PI * 0.9) * k * 0.85
			_canvas.draw_colored_polygon(PackedVector2Array([a2 + Vector2(2, 9), a2 + Vector2(-9, -2), a2 + Vector2(5, -6)]), col)
		"pickup": # стрелка вниз в «ящик»
			_canvas.draw_line(c + Vector2(0, -k), c + Vector2(0, k * 0.2), col, w, true)
			_canvas.draw_colored_polygon(PackedVector2Array([c + Vector2(-k * 0.45, 0), c + Vector2(k * 0.45, 0), c + Vector2(0, k * 0.5)]), col)
			_canvas.draw_polyline(PackedVector2Array([c + Vector2(-k, k * 0.4), c + Vector2(-k, k), c + Vector2(k, k), c + Vector2(k, k * 0.4)]), col, w, true)
		"ult":    # радар-сканер
			_canvas.draw_circle(c, 4.0, col)
			for i in 3:
				var rr := k * (0.45 + i * 0.35)
				_canvas.draw_arc(c, rr, -PI * 0.75, -PI * 0.25, 12, col, w - 0.5, true)
				_canvas.draw_arc(c, rr, PI * 0.25, PI * 0.75, 12, col, w - 0.5, true)
