extends Node
## Визуальные эффекты (autoload): взрывы частиц, всплывающий текст,
## лазерный луч, расширяющееся кольцо, тряска камеры.
## Эффекты добавляются в узел game.entities, чтобы удаляться при смене сектора.


func _parent() -> Node:
	if Global.game != null and is_instance_valid(Global.game):
		return Global.game.entities
	return null


## Взрыв частиц (CPUParticles2D работает на любом телефоне).
func burst(pos: Vector2, color: Color, amount := 12, speed := 220.0, lifetime := 0.45, size := 3.0) -> void:
	var parent := _parent()
	if parent == null:
		return
	var p := CPUParticles2D.new()
	p.position = pos
	p.z_index = 20
	p.one_shot = true
	p.amount = amount
	p.lifetime = lifetime
	p.explosiveness = 1.0
	p.spread = 180.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = speed * 0.3
	p.initial_velocity_max = speed
	p.damping_min = speed * 0.8
	p.damping_max = speed * 1.6
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size * 1.4
	var ramp := Gradient.new()
	ramp.set_color(0, color)
	ramp.set_color(1, Color(color, 0.0))
	p.color_ramp = ramp
	parent.add_child(p)
	p.emitting = true
	get_tree().create_timer(lifetime + 0.3, false).timeout.connect(p.queue_free)


## Всплывающий текст (цифры урона, «Нет энергии!» и т.п.).
func popup(pos: Vector2, text: String, color := Color.WHITE, font_size := 18) -> void:
	var parent := _parent()
	if parent == null:
		return
	var l := Label.new()
	l.text = text
	l.z_index = 50
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 5)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(200, 30)
	l.position = pos - Vector2(100, 24) + Vector2(randf_range(-8, 8), 0)
	parent.add_child(l)
	var tw := l.create_tween().set_parallel()
	tw.tween_property(l, "position:y", l.position.y - 38, 0.65).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.4).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)


## Лазерный луч, который быстро гаснет.
func laser(from: Vector2, to: Vector2, color: Color, width := 10.0) -> void:
	var parent := _parent()
	if parent == null:
		return
	var line := Line2D.new()
	line.z_index = 15
	line.points = PackedVector2Array([from, to])
	line.width = width
	line.default_color = color
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	var core := Line2D.new()
	core.points = line.points
	core.width = width * 0.35
	core.default_color = Color.WHITE
	line.add_child(core)
	parent.add_child(line)
	var tw := line.create_tween().set_parallel()
	tw.tween_property(line, "width", 0.0, 0.22)
	tw.tween_property(line, "modulate:a", 0.0, 0.22)
	tw.chain().tween_callback(line.queue_free)


## Расширяющееся кольцо (взрыв ракеты, появление босса).
func ring(pos: Vector2, radius: float, color: Color, duration := 0.35) -> void:
	var parent := _parent()
	if parent == null:
		return
	var r := RingFx.new()
	r.position = pos
	r.max_radius = radius
	r.color = color
	r.duration = duration
	parent.add_child(r)


func shake(amount: float) -> void:
	if Global.game != null and is_instance_valid(Global.game):
		Global.game.add_shake(amount)


## Внутренний класс: кольцо, рисуемое через _draw.
class RingFx extends Node2D:
	var max_radius := 80.0
	var color := Color.WHITE
	var duration := 0.35
	var _t := 0.0

	func _ready() -> void:
		z_index = 18

	func _process(delta: float) -> void:
		_t += delta
		if _t >= duration:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var k := _t / duration
		var r := max_radius * (0.3 + 0.7 * k)
		draw_circle(Vector2.ZERO, r, Color(color, 0.25 * (1.0 - k)))
		draw_arc(Vector2.ZERO, r, 0, TAU, 48, Color(color, 1.0 - k), 4.0 * (1.0 - k) + 1.0, true)
