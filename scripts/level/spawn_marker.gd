class_name SpawnMarker
extends Node2D
## Предупреждение о появлении врага: сходящееся кольцо.
## Даёт игроку время отойти. По окончании испускает сигнал finished.

signal finished

var color := Color.RED
var big := false
var duration := 0.75
var _t := 0.0


func _ready() -> void:
	z_index = 1
	if big:
		duration = 1.4
	var g := FX.make_glow(Color(color, 0.5), 90.0 if big else 40.0)
	add_child(g)


func _process(delta: float) -> void:
	_t += delta
	if _t >= duration:
		finished.emit()
		FX.burst(global_position, color, 14, 200.0, 0.35)
		FX.flash(global_position, color, 70.0, 0.25)
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var k := _t / duration
	var r := (90.0 if big else 34.0) * (1.0 - k) + 6.0
	draw_arc(Vector2.ZERO, r, 0, TAU, 32, Color(color, 0.4 + 0.6 * k), 3.0, true)
	draw_circle(Vector2.ZERO, 6.0 + 6.0 * k, Color(color, 0.25 + 0.5 * k))
	for i in 4:
		var a := i * TAU / 4.0 + _t * 4.0
		draw_line(Vector2.from_angle(a) * (r + 4), Vector2.from_angle(a) * (r + 14), Color(color, 0.7), 2.0)
