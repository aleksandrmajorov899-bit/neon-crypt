class_name LaserTrap
extends Node2D
## Лазерная ловушка: луч через комнату, который включается и выключается по таймеру.
## Перед включением луч мигает (предупреждение). Работает только во время боя в комнате.
## Урон наносится, если игрок ближе 12 px к отрезку луча (Geometry2D).

var from := Vector2.ZERO
var to := Vector2.ZERO
var room: Room
var _t := 0.0
var _period := 3.2
var _hit_cd := 0.0


func _ready() -> void:
	z_index = 4
	_t = randf() * _period


## Фаза цикла: 0..0.45 — выключен, 0.45..0.6 — предупреждение, 0.6..1 — включён.
func _phase() -> float:
	return fmod(_t, _period) / _period


func is_on() -> bool:
	return room.hazards_active() and _phase() >= 0.6


func _process(delta: float) -> void:
	_t += delta
	_hit_cd -= delta
	if is_on() and _hit_cd <= 0.0:
		var p: Player = Global.game.player
		if p != null and not p.dead:
			var cp := Geometry2D.get_closest_point_to_segment(p.global_position, from, to)
			if cp.distance_to(p.global_position) < 12.0 + Player.RADIUS * 0.5:
				p.take_damage(1, (p.global_position - cp).normalized())
				_hit_cd = 0.6
	queue_redraw()


func _draw() -> void:
	var col := Color(1.0, 0.15, 0.25)
	# излучатели на концах
	for pt in [from, to]:
		draw_rect(Rect2(pt - Vector2(9, 9), Vector2(18, 18)), Color(0.15, 0.02, 0.04))
		draw_rect(Rect2(pt - Vector2(9, 9), Vector2(18, 18)), col, false, 2.0)
	if not room.hazards_active():
		return
	var ph := _phase()
	if ph >= 0.6:
		draw_line(from, to, Color(col, 0.25), 18.0)
		draw_line(from, to, col, 6.0)
		draw_line(from, to, Color.WHITE, 2.0)
	elif ph >= 0.45 and int(_t * 16.0) % 2 == 0:
		draw_line(from, to, Color(col, 0.45), 2.0)
