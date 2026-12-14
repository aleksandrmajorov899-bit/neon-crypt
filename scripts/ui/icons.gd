class_name Icons
extends RefCounted
## Иконки перков, нарисованные примитивами. Используются в HUD, на карточках выбора и в «Сборке».
## draw(ci, id, c, r, col): ci — на чём рисуем (любой CanvasItem), c — центр, r — «радиус» иконки.


static func draw(ci: CanvasItem, id: String, c: Vector2, r: float, col: Color) -> void:
	var w := maxf(1.5, r * 0.16)
	match id:
		"rapid":      # три стрелки вперёд — скорострельность
			for i in 3:
				var x := -r * 0.6 + i * r * 0.5
				ci.draw_polyline(PackedVector2Array([c + Vector2(x - r * 0.2, -r * 0.5), c + Vector2(x + r * 0.15, 0), c + Vector2(x - r * 0.2, r * 0.5)]), col, w, true)
		"damage":     # звезда-взрыв
			var pts := PackedVector2Array()
			for i in 16:
				pts.append(c + Vector2.from_angle(i * TAU / 16.0) * (r if i % 2 == 0 else r * 0.45))
			ci.draw_colored_polygon(pts, col)
		"speed":      # линии скорости и стрелка
			for i in 3:
				ci.draw_line(c + Vector2(-r, -r * 0.5 + i * r * 0.5), c + Vector2(-r * 0.1 - i * r * 0.15, -r * 0.5 + i * r * 0.5), col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 0.6), c + Vector2(r, 0), c + Vector2(0, r * 0.6)]), col)
		"maxhp":      # сердце с плюсом
			ci.draw_circle(c + Vector2(-r * 0.38, -r * 0.2), r * 0.42, col)
			ci.draw_circle(c + Vector2(r * 0.38, -r * 0.2), r * 0.42, col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.8, -r * 0.05), c + Vector2(r * 0.8, -r * 0.05), c + Vector2(0, r * 0.85)]), col)
			ci.draw_line(c + Vector2(-r * 0.3, -r * 0.1), c + Vector2(r * 0.3, -r * 0.1), Color.BLACK, w)
			ci.draw_line(c + Vector2(0, -r * 0.4), c + Vector2(0, r * 0.2), Color.BLACK, w)
		"shield":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.8, -r * 0.8), c + Vector2(r * 0.8, -r * 0.8), c + Vector2(r * 0.8, r * 0.1), c + Vector2(0, r), c + Vector2(-r * 0.8, r * 0.1)]), col)
		"economy":    # батарейка
			ci.draw_rect(Rect2(c - Vector2(r * 0.9, r * 0.5), Vector2(r * 1.6, r)), col, false, w)
			ci.draw_rect(Rect2(c + Vector2(r * 0.7, -r * 0.2), Vector2(r * 0.25, r * 0.4)), col)
			ci.draw_rect(Rect2(c - Vector2(r * 0.7, r * 0.3), Vector2(r * 0.9, r * 0.6)), col)
		"ricochet":   # отражённая стрелка
			ci.draw_line(c + Vector2(-r, r * 0.8), c + Vector2(r, r * 0.8), Color(col, 0.6), w)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.8, -r * 0.6), c + Vector2(0, r * 0.6), c + Vector2(r * 0.8, -r * 0.6)]), col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.8, -r * 0.9), c + Vector2(r * 0.95, -r * 0.35), c + Vector2(r * 0.45, -r * 0.5)]), col)
		"pierce":     # стрела сквозь круг
			ci.draw_arc(c, r * 0.55, 0, TAU, 20, col, w, true)
			ci.draw_line(c + Vector2(-r, 0), c + Vector2(r * 0.6, 0), col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(r, 0), c + Vector2(r * 0.5, -r * 0.35), c + Vector2(r * 0.5, r * 0.35)]), col)
		"multishot":  # веер из трёх линий
			for a in [-0.45, 0.0, 0.45]:
				ci.draw_line(c + Vector2(-r * 0.8, 0), c + Vector2(-r * 0.8, 0) + Vector2.from_angle(a) * r * 1.7, col, w, true)
		"vampire":    # капля
			ci.draw_circle(c + Vector2(0, r * 0.25), r * 0.6, col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.55, r * 0.1), c + Vector2(-r * 0.55, r * 0.1)]), col)
		"dash":
			for o in [-0.35, 0.3]:
				ci.draw_polyline(PackedVector2Array([c + Vector2((o - 0.3) * r, -r * 0.6), c + Vector2((o + 0.2) * r, 0), c + Vector2((o - 0.3) * r, r * 0.6)]), col, w + 0.5, true)
		"drone":      # квадрокоптер
			ci.draw_rect(Rect2(c - Vector2(r * 0.3, r * 0.3), Vector2(r * 0.6, r * 0.6)), col)
			for d in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				ci.draw_line(c, c + d * r * 0.6, col, w)
				ci.draw_arc(c + d * r * 0.7, r * 0.28, 0, TAU, 10, col, w * 0.8, true)
		"ult":        # радар
			ci.draw_circle(c, r * 0.18, col)
			for i in 3:
				ci.draw_arc(c, r * (0.4 + i * 0.28), -2.4, -0.7, 10, col, w * 0.9, true)
		"burn":       # пламя
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.6, r * 0.2), c + Vector2(r * 0.35, r * 0.8), c + Vector2(-r * 0.35, r * 0.8), c + Vector2(-r * 0.6, r * 0.2)]), col)
			ci.draw_circle(c + Vector2(0, r * 0.35), r * 0.3, Color(1, 1, 0.6))
		"freeze":     # снежинка
			for i in 3:
				var d := Vector2.from_angle(i * PI / 3.0) * r
				ci.draw_line(c - d, c + d, col, w, true)
		"shock":      # молния
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.2, -r), c + Vector2(-r * 0.6, r * 0.15), c + Vector2(0, r * 0.15), c + Vector2(-r * 0.2, r), c + Vector2(r * 0.6, -r * 0.15), c + Vector2(0, -r * 0.15)]), col)
		_:            # проклятые и прочие — череп-«битый файл»
			ci.draw_circle(c + Vector2(0, -r * 0.15), r * 0.65, col)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.35, r * 0.3), Vector2(r * 0.7, r * 0.45)), col)
			ci.draw_circle(c + Vector2(-r * 0.25, -r * 0.2), r * 0.17, Color.BLACK)
			ci.draw_circle(c + Vector2(r * 0.25, -r * 0.2), r * 0.17, Color.BLACK)
