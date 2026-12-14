class_name LevelView
extends Node2D
## Рисует статичную часть уровня: пол с сеткой «микросхемы», декор и стены.
## Рисуется один раз (Godot кэширует результат _draw, пока не вызван queue_redraw).

var floors: Array[Rect2] = []
var walls: Array[Rect2] = []
var palette: Dictionary = {}
var _decor: Array = []   # [Rect2, тип]


## Случайные «дорожки и чипы» на полу комнаты.
func add_decor(r: Rect2) -> void:
	for i in randi_range(3, 6):
		var size := Vector2(randi_range(2, 4), randi_range(1, 3)) * 32.0
		var pos := Vector2(
			snappedf(randf_range(r.position.x + 32, r.end.x - size.x - 32), 32.0),
			snappedf(randf_range(r.position.y + 32, r.end.y - size.y - 32), 32.0))
		_decor.append([Rect2(pos, size), randi() % 2])


func _draw() -> void:
	var floor_col: Color = palette["floor"]
	var grid_col: Color = palette["grid"]
	var wall_col: Color = palette["wall"]
	var edge: Color = palette["edge"]

	for r in floors:
		draw_rect(r, floor_col)
		var x := r.position.x
		while x <= r.end.x:
			draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), grid_col, 1.0)
			x += 32.0
		var y := r.position.y
		while y <= r.end.y:
			draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), grid_col, 1.0)
			y += 32.0

	for d in _decor:
		var rect: Rect2 = d[0]
		if d[1] == 0:
			# микросхема
			draw_rect(rect.grow(-6), Color(grid_col, 0.25))
			draw_rect(rect.grow(-6), Color(grid_col, 0.9), false, 1.5)
			var px := rect.position.x + 12
			while px < rect.end.x - 8:
				draw_line(Vector2(px, rect.position.y), Vector2(px, rect.position.y + 6), grid_col, 2.0)
				draw_line(Vector2(px, rect.end.y), Vector2(px, rect.end.y - 6), grid_col, 2.0)
				px += 12
		else:
			# светящаяся дорожка
			var a := rect.position + Vector2(0, rect.size.y * 0.5)
			var b := rect.position + Vector2(rect.size.x * 0.5, rect.size.y * 0.5)
			var c := rect.end - Vector2(0, 0)
			draw_polyline(PackedVector2Array([a, b, Vector2(b.x, c.y), c]), Color(edge, 0.18), 2.0)
			draw_circle(a, 3.0, Color(edge, 0.3))
			draw_circle(c, 3.0, Color(edge, 0.3))

	for w in walls:
		draw_rect(w, wall_col)
	for w in walls:
		draw_rect(w, Color(edge, 0.15), false, 6.0)   # мягкое свечение
		draw_rect(w, edge, false, 2.0)
