class_name MiniBoss
extends Enemy
## Мини-боссы — стражи секторов (вместо обычных волн в финальной комнате):
##   spam_server — «Спам-сервер» (1-й сектор): плодит стаи ботов, стреляет веером «рекламы»;
##   giant_worm  — «Червь-гигант» (2-й сектор): теряет сегменты (они становятся червями),
##                 оставляет кислотный след, стреляет кольцом.

var _spawn_t := 2.5
var _segments := 7
var _hp_marks := [0.8, 0.6, 0.4, 0.2]
var _hist: Array[Vector2] = []
var _acid_t := 0.0


func _init_stats() -> void:
	var mult := (1.0 + 0.35 * (Global.floor_num - 1)) * Global.diff("hp")
	knockback_scale = 0.15
	contact_damage = 2
	match kind:
		"spam_server":
			display_name = "СПАМ-СЕРВЕР"
			max_hp = 220.0 * mult
			speed = 45.0
			radius = 36.0
			color = Color(1.0, 0.55, 0.2)
			score_value = 150
		_:
			display_name = "ЧЕРВЬ-ГИГАНТ"
			max_hp = 280.0 * mult
			speed = 85.0
			radius = 30.0
			color = Color(0.45, 1.0, 0.35)
			score_value = 180
	hp = max_hp


func _ai(delta: float, player: Player) -> Vector2:
	var dir := (player.global_position - global_position).normalized()
	var rage := hp < max_hp * 0.5
	if kind == "spam_server":
		_spawn_t -= delta
		_shoot_t -= delta
		if _spawn_t <= 0.0:
			_spawn_t = 3.0 if rage else 4.2
			if Global.game.enemies.size() < 10:
				for i in 3:
					room.summon("bot", global_position + Vector2.from_angle(randf() * TAU) * 80.0)
				FX.ring(global_position, 110.0, color, 0.4)
				Sfx.play("boss", 0.1)
		if _shoot_t <= 0.0:
			_shoot_t = 0.9 if rage else 1.4
			var angles := [-40.0, -20.0, 0.0, 20.0, 40.0] if rage else [-20.0, 0.0, 20.0]
			for a in angles:
				var b := _shoot(dir.rotated(deg_to_rad(a)), 210.0, Color(1.0, 0.6, 0.2))
				b.shape = "square"
				b.radius = 9.0
			Sfx.play("enemy_shoot")
		return (room.rect.get_center() - global_position) * 0.5 + dir.orthogonal() * speed * 0.6

	# Червь-гигант
	if _hist.is_empty() or _hist[0].distance_to(global_position) > 10.0:
		_hist.push_front(global_position)
		if _hist.size() > 40:
			_hist.pop_back()
	_shoot_t -= delta
	if _shoot_t <= 0.0:
		_shoot_t = 2.0 if rage else 2.6
		var n := 18 if rage else 14
		for i in n:
			_shoot(Vector2.from_angle(i * TAU / n + _t), 170.0)
		Sfx.play("enemy_shoot")
	_acid_t -= delta
	if _acid_t <= 0.0:
		_acid_t = 0.5
		var pool := Hazards.AcidPool.new()
		pool.radius = 30.0
		pool.lifetime = 4.0
		pool.position = global_position
		Global.game.entities.call_deferred("add_child", pool)
	# Сбрасывает сегменты на 80/60/40/20% здоровья — они становятся обычными червями
	if not _hp_marks.is_empty() and hp < max_hp * float(_hp_marks[0]):
		_hp_marks.pop_front()
		_segments -= 1
		var tail_pos: Vector2 = _hist[_hist.size() - 1] if not _hist.is_empty() else global_position
		room.summon("worm", tail_pos)
		FX.burst(tail_pos, color, 20, 260.0, 0.4, 4.0)
		FX.shake(6.0)
		Sfx.play("die")
	return (dir + dir.orthogonal() * sin(_t * 2.5) * 0.7).normalized() * speed * (1.3 if rage else 1.0)


func _drop() -> void:
	for i in 8:
		_spawn_pickup("data", 3)
	_spawn_pickup("health", 2)
	FX.flash(global_position, color, 300.0, 0.6)
	FX.shockwave(global_position, 1.6)
	FX.shake(14.0)
	FX.hitstop(0.15)
	Sfx.play("explode")


func _draw() -> void:
	var col := color.lerp(Color.WHITE, _flash)
	var dark := color.darkened(0.85)
	draw_set_transform(Vector2(0, radius * 0.9), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, radius * 1.1, Color(0, 0, 0, 0.5))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if kind == "spam_server":
		# Серверная стойка с мигающими индикаторами и «всплывающими окнами»
		var r := Rect2(-radius, -radius * 1.2, radius * 2, radius * 2.4)
		draw_rect(r, dark)
		draw_rect(r, col, false, 3.0)
		for i in 5:
			var y := r.position.y + 10 + i * 16
			draw_rect(Rect2(r.position.x + 8, y, radius * 2 - 16, 10), Color(col, 0.18))
			var led := 0.5 + 0.5 * sin(_t * 9.0 + i * 1.7)
			draw_circle(Vector2(r.end.x - 14, y + 5), 3.0, Color(1.0, 0.9, 0.3, led))
		for i in 3:
			var a := _t * 1.2 + i * TAU / 3.0
			var p := Vector2.from_angle(a) * radius * 1.7
			draw_rect(Rect2(p - Vector2(12, 9), Vector2(24, 18)), Color(col, 0.6), false, 2.0)
			draw_line(p + Vector2(-8, -3), p + Vector2(8, -3), Color(col, 0.6), 2.0)
		return
	# Червь-гигант: сегменты вдоль следа
	for i in range(_segments, 0, -1):
		var idx := mini(i * 5, _hist.size() - 1)
		if idx < 0:
			break
		var local := _hist[idx] - global_position
		var k := float(i) / 8.0
		var r := radius * (1.0 - k * 0.45)
		draw_circle(local, r, dark)
		draw_arc(local, r, 0, TAU, 24, Color(col, 0.9 - k * 0.4), 3.0, true)
	draw_circle(Vector2.ZERO, radius, dark)
	draw_arc(Vector2.ZERO, radius, 0, TAU, 36, col, 4.0, true)
	for i in 8:
		var a := _t * 2.0 + i * TAU / 8.0
		draw_line(Vector2.from_angle(a) * radius * 0.4, Vector2.from_angle(a) * radius * 0.85, Color(col, 0.8), 3.0)
	draw_circle(Vector2.ZERO, radius * 0.3, col)
