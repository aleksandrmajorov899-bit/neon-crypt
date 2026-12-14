class_name Hazards
extends RefCounted
## Опасности местности — у каждого сектора свои:
##   1. Загрузочный сектор — искрящие повреждённые платы (разряд по площади)
##   2. Системный реестр   — лужи коррозии (замедление + урон), падающие блоки реестра
##   3. Ядро ОС            — перегретые дорожки процессора, утечки памяти (затягивают)
## Все опасности работают только во время боя в своей комнате.


## Расставить опасности в комнате в зависимости от сектора.
static func populate(room: Room) -> void:
	var sector := ((Global.floor_num - 1) % 3) + 1
	var parent: Node = Global.game.entities
	var r := room.rect
	match sector:
		1:
			for i in randi_range(1, 2):
				var h := SparkPanel.new()
				h.room = room
				h.position = _free_spot(r)
				parent.add_child(h)
		2:
			for i in randi_range(1, 2):
				var h := AcidPool.new()
				h.room = room
				h.radius = randf_range(50.0, 75.0)
				h.position = _free_spot(r)
				parent.add_child(h)
			var f := BlockDropper.new()
			f.room = room
			parent.add_child(f)
		3:
			var t := HotTrace.new()
			t.room = room
			if randf() < 0.5:
				var y: float = r.position.y + r.size.y * [0.3, 0.7].pick_random()
				t.a = Vector2(r.position.x + 30, y)
				t.b = Vector2(r.end.x - 30, y)
			else:
				var x: float = r.position.x + r.size.x * [0.3, 0.7].pick_random()
				t.a = Vector2(x, r.position.y + 30)
				t.b = Vector2(x, r.end.y - 30)
			parent.add_child(t)
			if randf() < 0.6:
				var m := MemoryLeak.new()
				m.room = room
				m.position = _free_spot(r)
				parent.add_child(m)


## Случайная точка в комнате подальше от центра и от линий дверей.
static func _free_spot(r: Rect2) -> Vector2:
	var c := r.get_center()
	var p := c
	for i in 20:
		p = Vector2(randf_range(r.position.x + 80, r.end.x - 80), randf_range(r.position.y + 80, r.end.y - 80))
		if absf(p.x - c.x) > 100 and absf(p.y - c.y) > 80:
			break
	return p


static func _player() -> Player:
	var p: Player = Global.game.player
	return null if p == null or p.dead else p


# =====================================================================
## Искрящая плата: искрит → трещит и светится (предупреждение) → разряд по площади.
class SparkPanel extends Node2D:
	var room: Room
	var _t := randf() * 3.0
	const SIZE := 110.0
	const CYCLE := 3.6

	func _ready() -> void:
		z_index = 1

	func _phase() -> float:
		return fmod(_t, CYCLE)

	func _process(delta: float) -> void:
		_t += delta
		if room.hazards_active():
			var ph := _phase()
			if ph >= CYCLE - 0.3 and ph - delta < CYCLE - 0.3:
				_discharge()
			elif randf() < delta * 3.0 and Global.game.on_screen(global_position):
				FX.burst(global_position + Vector2(randf_range(-SIZE, SIZE), randf_range(-SIZE, SIZE)) * 0.45, Color(0.6, 0.9, 1.0), 3, 120.0, 0.2, 2.0)
		if Global.game.on_screen(global_position):   # оптимизация: за экраном не перерисовываем
			queue_redraw()

	func _discharge() -> void:
		var rect := Rect2(global_position - Vector2(SIZE, SIZE) * 0.5, Vector2(SIZE, SIZE))
		var p := Hazards._player()
		if p != null and rect.has_point(p.global_position):
			p.take_damage(1, Vector2.ZERO)
			p.add_debuff("noise", 2.0)
		for e in Global.game.enemies:
			if is_instance_valid(e) and rect.has_point(e.global_position):
				e.stun(1.0)
		FX.flash(global_position, Color(0.6, 0.9, 1.0), SIZE * 1.4, 0.25)
		FX.burst(global_position, Color(0.7, 0.95, 1.0), 16, 260.0, 0.35, 3.0)
		Sfx.play("laser", 0.2)

	func _draw() -> void:
		var h := SIZE * 0.5
		var col := Color(0.5, 0.85, 1.0)
		draw_rect(Rect2(-h, -h, SIZE, SIZE), Color(0.02, 0.04, 0.07))
		# дорожки платы
		for i in 4:
			var y := -h + 14 + i * 26
			draw_line(Vector2(-h + 8, y), Vector2(h - 8, y + (i % 2) * 10), Color(col, 0.35), 2.0)
		draw_rect(Rect2(-h, -h, SIZE, SIZE), Color(col, 0.6), false, 2.0)
		# трещина
		draw_polyline(PackedVector2Array([Vector2(-h, -10), Vector2(-10, 4), Vector2(6, -14), Vector2(h, 12)]), Color(1, 0.4, 0.3, 0.7), 2.0)
		if not room.hazards_active():
			return
		var ph := _phase()
		if ph > CYCLE - 1.1:
			# предупреждение: мигание и молнии
			var k := (ph - (CYCLE - 1.1)) / 1.1
			draw_rect(Rect2(-h, -h, SIZE, SIZE), Color(col, 0.12 + 0.3 * k * (0.5 + 0.5 * sin(_t * 40.0))))
			for i in 3:
				var a := Vector2(randf_range(-h, h), randf_range(-h, h))
				var b := a + Vector2(randf_range(-30, 30), randf_range(-30, 30))
				draw_line(a, b, Color(0.8, 1.0, 1.0, k), 2.0)


## Лужа коррозии: замедляет и разъедает (дебафф «Коррозия»).
class AcidPool extends Node2D:
	var room: Room
	var radius := 60.0
	var lifetime := -1.0       # -1 — постоянная; >0 — временная (след червя)
	var _t := 0.0
	var _tick := 0.0

	func _ready() -> void:
		z_index = 1

	func _process(delta: float) -> void:
		_t += delta
		if lifetime > 0.0:
			lifetime -= delta
			if lifetime <= 0.0:
				queue_free()
				return
		var active := room == null or room.hazards_active()
		var p := Hazards._player()
		if active and p != null and p.global_position.distance_to(global_position) < radius:
			p.add_debuff("slow", 0.4)
			_tick -= delta
			if _tick <= 0.0:
				_tick = 1.2
				p.take_damage(1, Vector2.ZERO)
		if Global.game.on_screen(global_position):   # оптимизация: за экраном не перерисовываем
			queue_redraw()

	func _draw() -> void:
		var col := Color(0.4, 1.0, 0.3)
		var a := 1.0 if lifetime < 0.0 else clampf(lifetime / 1.0, 0.0, 1.0)
		draw_circle(Vector2.ZERO, radius, Color(0.05, 0.25, 0.05, 0.55 * a))
		draw_arc(Vector2.ZERO, radius, 0, TAU, 32, Color(col, 0.6 * a), 2.0, true)
		for i in 5:
			var bp := Vector2.from_angle(i * 1.7 + _t * 0.3) * radius * (0.3 + 0.12 * i)
			var br := 3.0 + 2.0 * sin(_t * 3.0 + i)
			draw_circle(bp, maxf(1.0, br), Color(col, 0.5 * a))


## Падающие блоки реестра: тень растёт под героем, затем удар.
class BlockDropper extends Node2D:
	var room: Room
	var _cd := 3.0
	var _drops: Array = []   # [позиция, время]
	const FALL := 1.1

	func _process(delta: float) -> void:
		if room.hazards_active():
			_cd -= delta
			var p := Hazards._player()
			if _cd <= 0.0 and p != null:
				_cd = randf_range(2.5, 4.0)
				_drops.append([p.global_position + Vector2(randf_range(-40, 40), randf_range(-40, 40)), 0.0])
		for d in _drops:
			d[1] += delta
			if d[1] >= FALL and d[1] - delta < FALL:
				_impact(d[0])
		_drops = _drops.filter(func(d): return d[1] < FALL + 0.3)
		queue_redraw()

	func _impact(pos: Vector2) -> void:
		var p := Hazards._player()
		if p != null and p.global_position.distance_to(pos) < 48.0:
			p.take_damage(1, (p.global_position - pos).normalized())
		for e in Global.game.enemies:
			if is_instance_valid(e) and e.global_position.distance_to(pos) < 48.0:
				e.take_damage(10.0, Vector2.ZERO)
		FX.burst(pos, Color(0.4, 1.0, 0.55), 14, 220.0, 0.35, 3.5)
		FX.shake(4.0)
		Sfx.play("door")

	func _draw() -> void:
		for d in _drops:
			var k: float = minf(1.0, d[1] / FALL)
			var pos: Vector2 = d[0]
			if d[1] < FALL:
				# тень и сам блок, падающий сверху
				draw_circle(pos, 48.0 * k, Color(0, 0, 0, 0.35))
				draw_arc(pos, 48.0, 0, TAU, 28, Color(1, 0.3, 0.3, 0.5 * k), 2.0, true)
				var bpos := pos - Vector2(0, 260.0 * (1.0 - k))
				draw_rect(Rect2(bpos - Vector2(22, 22), Vector2(44, 44)), Color(0.05, 0.2, 0.1))
				draw_rect(Rect2(bpos - Vector2(22, 22), Vector2(44, 44)), Color(0.4, 1.0, 0.55), false, 2.0)
			else:
				draw_rect(Rect2(pos - Vector2(22, 22), Vector2(44, 44)), Color(0.4, 1.0, 0.55, 1.0 - (d[1] - FALL) / 0.3), false, 3.0)


## Перегретая дорожка процессора: нагревается (красный → белый) и жжёт при касании.
class HotTrace extends Node2D:
	var room: Room
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var _t := randf() * 4.0
	var _hit := 0.0
	const CYCLE := 4.0

	func _ready() -> void:
		z_index = 1

	func _heat() -> float:
		# 0..1: нагрев; опасно, когда > 0.7
		return 0.5 + 0.5 * sin(_t * TAU / CYCLE)

	func _process(delta: float) -> void:
		_t += delta
		_hit -= delta
		if room.hazards_active() and _heat() > 0.7 and _hit <= 0.0:
			var p := Hazards._player()
			if p != null:
				var cp := Geometry2D.get_closest_point_to_segment(p.global_position, a, b)
				if cp.distance_to(p.global_position) < 22.0:
					p.take_damage(1, (p.global_position - cp).normalized())
					_hit = 0.8
		queue_redraw()

	func _draw() -> void:
		var h := _heat() if room.hazards_active() else 0.1
		var col := Color(1.0, 0.25, 0.1).lerp(Color(1.0, 0.95, 0.8), clampf((h - 0.6) * 2.5, 0.0, 1.0))
		draw_line(a, b, Color(0.1, 0.02, 0.02), 26.0)
		draw_line(a, b, Color(col, 0.25 + 0.5 * h), 18.0 * h + 4.0)
		draw_line(a, b, Color(col, 0.4 + 0.6 * h), 4.0)
		if h > 0.7:
			for i in 3:
				var p := a.lerp(b, randf())
				draw_circle(p + Vector2(randf_range(-6, 6), randf_range(-6, 6)), 2.0, Color(1, 1, 0.8))


## Утечка памяти: воронка, затягивающая героя; в центре — урон.
class MemoryLeak extends Node2D:
	var room: Room
	var _t := 0.0
	var _hit := 0.0
	const RADIUS := 170.0

	func _ready() -> void:
		z_index = 1

	func _physics_process(delta: float) -> void:
		_t += delta
		_hit -= delta
		if not room.hazards_active():
			return
		var p := Hazards._player()
		if p == null:
			return
		var to := global_position - p.global_position
		var d := to.length()
		if d < RADIUS:
			p.push(to.normalized() * (110.0 * (1.0 - d / RADIUS)))
			if d < 26.0 and _hit <= 0.0:
				p.take_damage(1, -to.normalized())
				_hit = 1.0

	func _process(_delta: float) -> void:
		if Global.game.on_screen(global_position):   # оптимизация: за экраном не перерисовываем
			queue_redraw()

	func _draw() -> void:
		var col := Color(0.7, 0.3, 1.0)
		var on := room.hazards_active()
		for i in 5:
			var rr := RADIUS * fmod(1.0 - _t * 0.35 + i * 0.2, 1.0)
			draw_arc(Vector2.ZERO, rr, 0, TAU, 40, Color(col, (0.35 if on else 0.1) * (1.0 - rr / RADIUS)), 2.0, true)
		for i in 3:
			var a := _t * 3.0 + i * TAU / 3.0
			draw_arc(Vector2.ZERO, 22.0, a, a + 1.4, 10, Color(col, 0.9 if on else 0.3), 3.0, true)
		draw_circle(Vector2.ZERO, 8.0, Color(0.05, 0.0, 0.1))
