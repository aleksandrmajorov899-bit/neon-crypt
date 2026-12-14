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


const MAX_SCORCH := 24          # не больше 24 подпалин на полу одновременно
var _scorches: Array = []


## Короткая световая вспышка в мире (выстрел, взрыв, смерть врага).
func flash(pos: Vector2, color: Color, radius: float, duration := 0.2) -> void:
	var r := _add_renderer()
	if r != null:
		r.add_flash(pos, color, radius, duration)


## Цифра урона (можно выключить в настройках).
func damage_number(pos: Vector2, amount: float) -> void:
	if not Global.damage_numbers:
		return
	popup(pos, str(int(round(amount))), Color(1, 1, 1, 0.9), 15)


## Взрыв искр. Раньше каждый взрыв был отдельным узлом CPUParticles2D;
## теперь искры — это просто записи в массивах единого рисовальщика (в разы быстрее).
func burst(pos: Vector2, color: Color, amount := 12, speed := 220.0, lifetime := 0.45, size := 3.0) -> void:
	var r := _add_renderer()
	if r == null:
		return
	var mult: float = [0.35, 0.7, 1.0][clampi(Global.quality, 0, 2)]
	r.add_sparks(pos, color, maxi(2, int(amount * mult)), speed, lifetime, size)


## Всплывающий текст (цифры урона, «Нет энергии!» и т.п.) — тоже через рисовальщик.
func popup(pos: Vector2, text: String, color := Color.WHITE, font_size := 18) -> void:
	if Global.game != null and is_instance_valid(Global.game) and Global.game.fx_text != null:
		Global.game.fx_text.add_text(pos + Vector2(randf_range(-10, 10), 0), text, color, font_size)


## Создать рисовальщики эффектов (вызывает игровая сцена).
func create_renderers() -> Array:
	return [FxAdditive.new(), FxText.new()]


func _add_renderer() -> FxAdditive:
	if Global.game != null and is_instance_valid(Global.game):
		return Global.game.fx_add
	return null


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
	var r := _add_renderer()
	if r != null:
		r.add_ring(pos, color, radius, duration)


func shake(amount: float) -> void:
	if Global.game != null and is_instance_valid(Global.game):
		Global.game.add_shake(amount * Global.shake_scale)


## Временный источник света (вспышка взрыва освещает комнату). Не больше 3 одновременно.
var _lights := 0
func light(pos: Vector2, color: Color, radius: float, energy := 1.2, duration := 0.35) -> void:
	var parent := _parent()
	if parent == null or _lights >= 2 or Global.quality == 0:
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
	# Только крупные события и только если включено в настройках (иначе экран «плывёт»)
	if not Global.shockwaves_on or strength < 0.9 or Global.quality == 0:
		return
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



# =====================================================================
## Единый рисовальщик «светящихся» эффектов (аддитивное смешивание):
## искры, вспышки и кольца хранятся в массивах и рисуются одним узлом за один проход.
## Это главная оптимизация: на попадание не создаётся ни одного нового узла.
class FxAdditive extends Node2D:
	const MAX_SPARKS := 500
	var s_pos := PackedVector2Array()
	var s_vel := PackedVector2Array()
	var s_life := PackedFloat32Array()
	var s_max := PackedFloat32Array()
	var s_size := PackedFloat32Array()
	var s_col := PackedColorArray()
	var flashes: Array = []   # [pos, color, radius, t, dur]
	var rings: Array = []     # [pos, color, radius, t, dur]
	var _was_busy := false

	func _ready() -> void:
		z_index = 20
		material = FX.add_mat

	func clear() -> void:
		s_pos.clear(); s_vel.clear(); s_life.clear(); s_max.clear(); s_size.clear(); s_col.clear()
		flashes.clear()
		rings.clear()

	func add_sparks(pos: Vector2, color: Color, n: int, speed: float, life: float, size: float) -> void:
		for i in n:
			if s_pos.size() >= MAX_SPARKS:
				return
			s_pos.append(pos)
			s_vel.append(Vector2.from_angle(randf() * TAU) * randf_range(speed * 0.3, speed))
			var l := life * randf_range(0.7, 1.1)
			s_life.append(l)
			s_max.append(l)
			s_size.append(size * randf_range(0.6, 1.4))
			s_col.append(color)

	func add_flash(pos: Vector2, color: Color, radius: float, dur: float) -> void:
		if flashes.size() < 40:
			flashes.append([pos, color, radius, 0.0, dur])

	func add_ring(pos: Vector2, color: Color, radius: float, dur: float) -> void:
		if rings.size() < 24:
			rings.append([pos, color, radius, 0.0, dur])

	func _process(delta: float) -> void:
		# Искры: движение с затуханием скорости; умершие удаляем заменой на последнюю (O(1))
		var i := 0
		while i < s_pos.size():
			s_life[i] -= delta
			if s_life[i] <= 0.0:
				var last := s_pos.size() - 1
				s_pos[i] = s_pos[last]; s_vel[i] = s_vel[last]; s_life[i] = s_life[last]
				s_max[i] = s_max[last]; s_size[i] = s_size[last]; s_col[i] = s_col[last]
				s_pos.resize(last); s_vel.resize(last); s_life.resize(last)
				s_max.resize(last); s_size.resize(last); s_col.resize(last)
				continue
			s_pos[i] += s_vel[i] * delta
			s_vel[i] *= maxf(0.0, 1.0 - delta * 5.0)
			i += 1
		for f in flashes:
			f[3] += delta
		flashes = flashes.filter(func(f): return f[3] < f[4])
		for r in rings:
			r[3] += delta
		rings = rings.filter(func(r): return r[3] < r[4])
		var busy := s_pos.size() > 0 or not flashes.is_empty() or not rings.is_empty()
		if busy or _was_busy:
			queue_redraw()   # перерисовываем только когда есть что рисовать (+1 кадр, чтобы стереть)
		_was_busy = busy

	func _draw() -> void:
		for i in s_pos.size():
			var k := s_life[i] / s_max[i]
			var sz := s_size[i] * (0.3 + 0.7 * k)
			var c := Color.WHITE.lerp(s_col[i], clampf((1.0 - k) * 3.0, 0.0, 1.0))
			c.a = k
			draw_rect(Rect2(s_pos[i] - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), c)
		for f in flashes:
			var k: float = f[3] / f[4]
			var rad: float = f[2] * (1.0 + 0.4 * k)
			draw_texture_rect(FX.glow_tex, Rect2(f[0] - Vector2(rad, rad), Vector2(rad, rad) * 2.0), false, Color(f[1], (1.0 - k) * f[1].a))
		for r in rings:
			var k: float = r[3] / r[4]
			var e := 1.0 - pow(1.0 - k, 3.0)
			var rad: float = r[2] * (0.2 + 0.8 * e)
			draw_arc(r[0], rad, 0, TAU, 48, Color(r[1], 1.0 - k), 8.0 * (1.0 - k) + 1.0, true)
			draw_arc(r[0], rad * 0.8, 0, TAU, 40, Color(r[1], 0.4 * (1.0 - k)), 3.0, true)


## Единый рисовальщик текста (цифры урона, подсказки) — обычное смешивание.
class FxText extends Node2D:
	var items: Array = []   # [pos, text, color, size, t]

	func _ready() -> void:
		z_index = 50

	func clear() -> void:
		items.clear()

	func add_text(pos: Vector2, text: String, color: Color, size: int) -> void:
		if items.size() >= 24:
			items.pop_front()
		items.append([pos, text, color, size, 0.0])

	func _process(delta: float) -> void:
		for it in items:
			it[4] += delta
		var had := not items.is_empty()
		items = items.filter(func(it): return it[4] < 0.75)
		if had:
			queue_redraw()

	func _draw() -> void:
		for it in items:
			var t: float = it[4]
			var pop := minf(1.0, t / 0.12)
			var size := int(it[3] * (0.5 + 0.5 * pop + 0.25 * (1.0 - pop)))
			var y := -42.0 * (1.0 - pow(1.0 - minf(1.0, t / 0.7), 3.0))
			var alpha := 1.0 if t < 0.4 else 1.0 - (t - 0.4) / 0.35
			var pos: Vector2 = it[0] + Vector2(-120, y)
			draw_string_outline(FX.font, pos, it[1], HORIZONTAL_ALIGNMENT_CENTER, 240, size, 6, Color(0, 0, 0, 0.9 * alpha))
			draw_string(FX.font, pos, it[1], HORIZONTAL_ALIGNMENT_CENTER, 240, size, Color(it[2], it[2].a * alpha))
