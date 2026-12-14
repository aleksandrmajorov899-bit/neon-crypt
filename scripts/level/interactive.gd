class_name Interactive
extends RefCounted
## Интерактивные объекты и «живой» декор:
##   HackTerminal — постой рядом 2 с во время боя: ЭМИ оглушает и ранит всех врагов,
##                  опасности комнаты отключаются; после боя — бонус данными.
##   DataNode     — узел данных: разбей выстрелами, выпадут фрагменты данных.
##   RamStick     — повреждённая планка оперативной памяти: искрит и мерцает (декор).


static func populate(room: Room) -> void:
	var parent: Node = Global.game.entities
	var r := room.rect
	if randf() < 0.45:
		var t := HackTerminal.new()
		t.room = room
		t.position = Vector2(r.position.x + 70, r.end.y - 70) if randf() < 0.5 else Vector2(r.end.x - 70, r.position.y + 70)
		parent.add_child(t)
	for i in randi_range(0, 2):
		var d := DataNode.new()
		d.position = Hazards._free_spot(r)
		parent.add_child(d)
	for i in randi_range(1, 2):
		var ram := RamStick.new()
		ram.position = Vector2(randf_range(r.position.x + 60, r.end.x - 60), r.position.y + 26 if randf() < 0.5 else r.end.y - 26)
		ram.rotation = 0.0
		parent.add_child(ram)


# =====================================================================
class HackTerminal extends Node2D:
	var room: Room
	var _progress := 0.0
	var _done := false
	var _t := 0.0
	const RANGE := 70.0
	const TIME := 2.0

	func _ready() -> void:
		z_index = 2
		add_child(FX.make_glow(Color(0.4, 1.0, 0.6, 0.35), 60.0))

	func _process(delta: float) -> void:
		_t += delta
		var p: Player = Global.game.player
		if not _done and room.in_combat and p != null and not p.dead and p.global_position.distance_to(global_position) < RANGE:
			_progress += delta
			if _progress >= TIME:
				_hack()
		else:
			_progress = maxf(0.0, _progress - delta * 0.5)
		if Global.game.on_screen(global_position):   # оптимизация: за экраном не перерисовываем
			queue_redraw()

	func _hack() -> void:
		_done = true
		room.hazards_off = true
		for e in Global.game.enemies:
			if is_instance_valid(e) and room.rect.grow(40).has_point(e.global_position):
				e.stun(2.0)
				e.take_damage(10.0, Vector2.ZERO)
		FX.ring(global_position, 700.0, Color(0.4, 1.0, 0.6), 0.7)
		FX.flash(global_position, Color(0.4, 1.0, 0.6), 200.0, 0.4)
		FX.shockwave(global_position, 1.5)
		FX.shake(8.0)
		Sfx.play("ult")
		Global.game.hud.show_message("ВЗЛОМ: ЭМИ-импульс, ловушки отключены", Color(0.4, 1.0, 0.6), 1.6)
		Global.add_data(5)

	func _draw() -> void:
		var col := Color(0.4, 1.0, 0.6) if not _done else Color(0.4, 0.5, 0.5)
		draw_rect(Rect2(-22, -30, 44, 50), Color(0.02, 0.06, 0.04))
		draw_rect(Rect2(-22, -30, 44, 50), col, false, 2.0)
		draw_rect(Rect2(-16, -24, 32, 22), Color(col, 0.25 + 0.1 * sin(_t * 4.0)))
		for i in 3:
			draw_line(Vector2(-12, -19 + i * 6), Vector2(-12 + 8 + fmod(_t * 30.0 + i * 9.0, 16.0), -19 + i * 6), col, 1.5)
		if not _done and room.in_combat:
			draw_arc(Vector2.ZERO, RANGE, 0, TAU, 40, Color(col, 0.15), 1.5, true)
			if _progress > 0.0:
				draw_arc(Vector2(0, -5), 34.0, -PI / 2, -PI / 2 + TAU * (_progress / TIME), 32, col, 4.0, true)
			draw_string(FX.font, Vector2(-70, 40), "ВЗЛОМ" if _progress > 0.0 else "терминал", HORIZONTAL_ALIGNMENT_CENTER, 140, 12, Color(col, 0.8))


## Узел данных — хрупкий кристалл, из которого сыплются фрагменты данных.
class DataNode extends StaticBody2D:
	var _hp := 8.0
	var _t := randf() * 5.0
	var _flash := 0.0

	func _ready() -> void:
		collision_layer = 1
		collision_mask = 0
		var sh := CircleShape2D.new()
		sh.radius = 14.0
		var cs := CollisionShape2D.new()
		cs.shape = sh
		add_child(cs)
		z_index = 2
		add_child(FX.make_glow(Color(0.4, 1.0, 0.9, 0.4), 40.0))

	func take_damage(amount: float, _dir := Vector2.ZERO) -> void:
		_hp -= amount
		_flash = 1.0
		if _hp <= 0.0:
			call_deferred("_break")

	func _break() -> void:
		if is_queued_for_deletion():
			return
		for i in randi_range(3, 5):
			var p := Pickup.new()
			p.kind = "data"
			p.value = 1
			p.position = global_position + Vector2(randf_range(-20, 20), randf_range(-20, 20))
			Global.game.entities.add_child(p)
		FX.burst(global_position, Color(0.4, 1.0, 0.9), 16, 220.0, 0.4, 3.0)
		Sfx.play("pickup")
		queue_free()

	func _process(delta: float) -> void:
		_t += delta
		_flash = maxf(0.0, _flash - delta * 5.0)
		if Global.game.on_screen(global_position):   # оптимизация: за экраном не перерисовываем
			queue_redraw()

	func _draw() -> void:
		var col := Color(0.4, 1.0, 0.9).lerp(Color.WHITE, _flash)
		var pts := PackedVector2Array()
		for i in 6:
			pts.append(Vector2.from_angle(i * TAU / 6.0 + _t * 0.5) * (14.0 if i % 2 == 0 else 9.0))
		draw_colored_polygon(pts, Color(col, 0.35))
		pts.append(pts[0])
		draw_polyline(pts, col, 2.0, true)
		draw_circle(Vector2.ZERO, 3.0, Color.WHITE)


## Повреждённая планка ОЗУ: чипы, контакты, искры и мерцание (только атмосфера).
class RamStick extends Node2D:
	var _t := randf() * 10.0
	var _spark := 0.0

	func _ready() -> void:
		z_index = 1

	func _process(delta: float) -> void:
		_t += delta
		_spark -= delta
		if _spark <= 0.0 and Global.game.on_screen(global_position):
			_spark = randf_range(0.4, 2.0)
			FX.burst(global_position + Vector2(randf_range(-50, 50), 0), Color(0.7, 0.9, 1.0), 4, 140.0, 0.25, 2.0)
		if Global.game.on_screen(global_position):   # оптимизация: за экраном не перерисовываем
			queue_redraw()

	func _draw() -> void:
		var col := Color(0.3, 0.8, 0.5)
		draw_rect(Rect2(-64, -12, 128, 24), Color(0.02, 0.08, 0.04))
		draw_rect(Rect2(-64, -12, 128, 24), Color(col, 0.7), false, 1.5)
		for i in 6:
			var on := sin(_t * 7.0 + i * 2.1) > 0.6
			draw_rect(Rect2(-58 + i * 20, -8, 14, 12), Color(0.06, 0.06, 0.08))
			draw_rect(Rect2(-58 + i * 20, -8, 14, 12), Color(col, 0.9 if on else 0.4), false, 1.0)
		for i in 16:
			draw_line(Vector2(-60 + i * 8, 12), Vector2(-60 + i * 8, 16), Color(1.0, 0.8, 0.3, 0.7), 2.0)
		# трещина
		draw_polyline(PackedVector2Array([Vector2(10, -12), Vector2(16, -2), Vector2(8, 4), Vector2(14, 12)]), Color(1.0, 0.4, 0.3, 0.6 + 0.4 * sin(_t * 20.0)), 1.5)
