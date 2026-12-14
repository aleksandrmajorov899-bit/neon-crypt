class_name TouchControls
extends CanvasLayer
## Сенсорное управление для телефона.
## Левая половина экрана — плавающий джойстик (появляется там, где коснулись).
## Справа — кнопки ОГОНЬ, РЫВОК и СМЕНА/ВЗЯТЬ.
## Поддерживается мультитач: каждый палец отслеживается по его индексу.

const JOY_RADIUS := 90.0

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
	return {
		"fire": [Vector2(s.x - 150, s.y - 150), 82.0],
		"dash": [Vector2(s.x - 310, s.y - 95), 56.0],
		"action": [Vector2(s.x - 120, s.y - 320), 52.0],
		"ult": [Vector2(s.x - 300, s.y - 245), 48.0],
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


func _update_joy(pos: Vector2) -> void:
	var offset := pos - _joy_center
	# Если палец ушёл далеко — джойстик «едет» за ним
	if offset.length() > JOY_RADIUS:
		_joy_center = pos - offset.normalized() * JOY_RADIUS
		offset = pos - _joy_center
	move_vector = offset / JOY_RADIUS
	if move_vector.length() < 0.15:
		move_vector = Vector2.ZERO


func _process(_delta: float) -> void:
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
	var center := _joy_center if _joy_active else Vector2(190, s.y - 170)
	var alpha := 0.55 if _joy_active else 0.25
	_canvas.draw_circle(center, JOY_RADIUS, Color(1, 1, 1, 0.05))
	_canvas.draw_arc(center, JOY_RADIUS, 0, TAU, 48, Color(cyan, alpha), 2.0, true)
	_canvas.draw_circle(center + move_vector * JOY_RADIUS, 34.0, Color(cyan, alpha * 0.7))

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
		var fs := 22 if b == "fire" else 17
		_canvas.draw_string(font, c + Vector2(-r, fs * 0.35), labels[b], HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, Color(1, 1, 1, 0.9))
