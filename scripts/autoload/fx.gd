extends Node
## Визуальные эффекты (autoload): неоновые ореолы, вспышки, частицы,
## всплывающий текст, лазерный луч, кольца, тряска камеры, стоп-кадр.
## Эффекты добавляются в узел game.entities, чтобы удаляться при смене сектора.
##
## Неоновое свечение сделано через аддитивное смешивание (BLEND_MODE_ADD):
## за светящимся объектом рисуется мягкое радиальное пятно его цвета,
## и цвета складываются — получается ореол. Это намного дешевле
## полноэкранного размытия и хорошо работает на телефонах.

var glow_tex: GradientTexture2D        # мягкое радиальное пятно
var add_mat: CanvasItemMaterial        # аддитивное смешивание
var font: Font                         # основной шрифт игры


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.18, Color(1, 1, 1, 0.55))
	g.add_point(0.45, Color(1, 1, 1, 0.16))
	glow_tex = GradientTexture2D.new()
	glow_tex.gradient = g
	glow_tex.fill = GradientTexture2D.FILL_RADIAL
	glow_tex.fill_from = Vector2(0.5, 0.5)
	glow_tex.fill_to = Vector2(1.0, 0.5)
	glow_tex.width = 128
	glow_tex.height = 128
	add_mat = CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	font = load("res://assets/fonts/RussoOne-Regular.ttf")


func _parent() -> Node:
	if Global.game != null and is_instance_valid(Global.game):
		return Global.game.entities
	return null


## Создать спрайт-ореол (добавить его дочерним узлом к объекту).
func make_glow(color: Color, radius: float) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = glow_tex
	s.material = add_mat
	s.modulate = color
	s.scale = Vector2.ONE * (radius * 2.0 / 128.0)
	s.show_behind_parent = true
	return s


## Короткая световая вспышка в мире (выстрел, взрыв, смерть врага).
func flash(pos: Vector2, color: Color, radius: float, duration := 0.2) -> void:
	var parent := _parent()
	if parent == null:
		return
	var s := make_glow(color, radius)
	s.show_behind_parent = false
	s.position = pos
	s.z_index = 19
	parent.add_child(s)
	var tw := s.create_tween().set_parallel()
	tw.tween_property(s, "scale", s.scale * 1.4, duration)
	tw.tween_property(s, "modulate:a", 0.0, duration)
	tw.chain().tween_callback(s.queue_free)


# --- Лимиты одновременных эффектов (оптимизация: защита от «взрыва» числа узлов) ---
const MAX_BURSTS := 28
const MAX_NUMBERS := 12
const MAX_SCORCH := 24
var _bursts := 0
var _numbers := 0
var _scorches: Array = []


## Цифра урона (с лимитом: при массовой бойне лишние цифры просто не показываем).
func damage_number(pos: Vector2, amount: float) -> void:
	if _numbers >= MAX_NUMBERS:
		return
	_numbers += 1
	popup(pos, str(int(round(amount))), Color(1, 1, 1, 0.9), 15)
	get_tree().create_timer(0.75, false).timeout.connect(func(): _numbers -= 1)


## Взрыв частиц (CPUParticles2D работает на любом телефоне). Частицы светятся (аддитивно).
func burst(pos: Vector2, color: Color, amount := 12, speed := 220.0, lifetime := 0.45, size := 3.0) -> void:
	var parent := _parent()
	if parent == null or _bursts >= MAX_BURSTS:
		return
	_bursts += 1
	if OS.has_feature("mobile") or OS.has_feature("web"):
		amount = maxi(4, int(amount * 0.6))
	var p := CPUParticles2D.new()
	p.position = pos
	p.z_index = 20
	p.material = add_mat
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
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0.2))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1).lerp(color, 0.4))
	ramp.set_color(1, Color(color, 0.0))
	ramp.add_point(0.25, color)
	p.color_ramp = ramp
	parent.add_child(p)
	p.emitting = true
	get_tree().create_timer(lifetime + 0.3, false).timeout.connect(func():
		_bursts -= 1
		if is_instance_valid(p):
			p.queue_free())


## Всплывающий текст (цифры урона, «Нет энергии!» и т.п.).
func popup(pos: Vector2, text: String, color := Color.WHITE, font_size := 18) -> void:
	var parent := _parent()
	if parent == null:
		return
	var l := Label.new()
	l.text = text
	l.z_index = 50
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(240, 30)
	l.pivot_offset = Vector2(120, 15)
	l.position = pos - Vector2(120, 24) + Vector2(randf_range(-10, 10), 0)
	l.scale = Vector2(0.4, 0.4)
	parent.add_child(l)
	var tw := l.create_tween().set_parallel()
	tw.tween_property(l, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "position:y", l.position.y - 42, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, 0.35).set_delay(0.4)
	tw.chain().tween_callback(l.queue_free)


## Лазерный луч, который быстро гаснет.
func laser(from: Vector2, to: Vector2, color: Color, width := 10.0) -> void:
	var parent := _parent()
	if parent == null:
		return
	var line := Line2D.new()
	line.z_index = 15
	line.material = add_mat
	line.points = PackedVector2Array([from, to])
	line.width = width * 2.5
	line.default_color = Color(color, 0.35)
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	var mid := Line2D.new()
	mid.points = line.points
	mid.width = width
	mid.default_color = color
	mid.begin_cap_mode = Line2D.LINE_CAP_ROUND
	mid.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.add_child(mid)
	var core := Line2D.new()
	core.points = line.points
	core.width = width * 0.35
	core.default_color = Color.WHITE
	line.add_child(core)
	parent.add_child(line)
	flash(to, color, 50.0, 0.2)
	var tw := line.create_tween().set_parallel()
	tw.tween_property(line, "width", 0.0, 0.25)
	tw.tween_property(line, "modulate:a", 0.0, 0.25)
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
	r.material = add_mat
	parent.add_child(r)


func shake(amount: float) -> void:
	if Global.game != null and is_instance_valid(Global.game):
		Global.game.add_shake(amount)


## Временный источник света (вспышка взрыва освещает комнату). Не больше 3 одновременно.
var _lights := 0
func light(pos: Vector2, color: Color, radius: float, energy := 1.2, duration := 0.35) -> void:
	var parent := _parent()
	if parent == null or _lights >= 2:
		return
	_lights += 1
	var l := PointLight2D.new()
	l.texture = glow_tex
	l.texture_scale = radius * 2.0 / 128.0
	l.color = color
	l.energy = energy
	l.position = pos
	parent.add_child(l)
	# Счётчик уменьшаем, когда свет покидает сцену (и после затухания, и при смене сектора)
	l.tree_exited.connect(func(): _lights = maxi(0, _lights - 1))
	var tw := l.create_tween()
	tw.tween_property(l, "energy", 0.0, duration).set_ease(Tween.EASE_IN)
	tw.tween_callback(l.queue_free)


## Вибрация телефона (на компьютере ничего не делает).
func vibrate(ms: int) -> void:
	if OS.has_feature("mobile") and Global.vibration:
		Input.vibrate_handheld(ms)


## Ударная волна (искажение экрана).
func shockwave(pos: Vector2, strength := 1.0) -> void:
	if Global.game != null and is_instance_valid(Global.game):
		Global.game.shockwave(pos, strength)


## След на полу (подпалина), который медленно гаснет.
func scorch(pos: Vector2, color: Color, radius: float) -> void:
	var parent := _parent()
	if parent == null:
		return
	# не больше MAX_SCORCH подпалин: самую старую убираем
	_scorches = _scorches.filter(func(n): return is_instance_valid(n))
	if _scorches.size() >= MAX_SCORCH:
		_scorches.pop_front().queue_free()
	var d := Scorch.new()
	_scorches.append(d)
	d.position = pos
	d.color = color
	d.radius = radius
	d.rotation = randf() * TAU
	parent.add_child(d)
	parent.move_child(d, 0)   # под всеми остальными сущностями


## Стоп-кадр: игра на мгновение замирает — удар ощущается «весомее».
func hitstop(duration: float) -> void:
	if Global.game != null and is_instance_valid(Global.game):
		Global.game.hitstop(duration)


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
		var e := 1.0 - pow(1.0 - k, 3.0)   # плавное замедление
		var r := max_radius * (0.2 + 0.8 * e)
		draw_circle(Vector2.ZERO, r, Color(color, 0.18 * (1.0 - k)))
		draw_arc(Vector2.ZERO, r, 0, TAU, 64, Color(color, 1.0 - k), 8.0 * (1.0 - k) + 1.0, true)
		draw_arc(Vector2.ZERO, r * 0.8, 0, TAU, 64, Color(color, 0.4 * (1.0 - k)), 3.0, true)


## Подпалина на полу: тёмное пятно с цветными «брызгами», гаснет за 8 секунд.
class Scorch extends Node2D:
	var color := Color.WHITE
	var radius := 20.0
	var _t := 0.0
	var _spikes: Array = []

	func _ready() -> void:
		for i in 7:
			_spikes.append([randf() * TAU, randf_range(0.6, 1.5)])

	func _process(delta: float) -> void:
		_t += delta
		if _t > 8.0:
			queue_free()
		elif _t > 6.0:
			modulate.a = (8.0 - _t) / 2.0

	func _draw() -> void:
		draw_circle(Vector2.ZERO, radius, Color(0, 0, 0, 0.35))
		draw_circle(Vector2.ZERO, radius * 0.55, Color(0, 0, 0, 0.3))
		for sp in _spikes:
			var dir := Vector2.from_angle(sp[0])
			draw_line(dir * radius * 0.4, dir * radius * float(sp[1]), Color(color, 0.35), 2.0)
		draw_arc(Vector2.ZERO, radius * 0.8, 0, TAU, 24, Color(color, 0.18), 1.5)
