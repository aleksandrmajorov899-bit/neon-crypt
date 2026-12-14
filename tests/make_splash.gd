extends Node2D
## Генерация картинки экрана загрузки (assets/splash.png): -- --makesplash
func _ready():
	get_window().size = Vector2i(1280, 720)
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://assets/splash.png")
	get_tree().quit()
func _draw():
	var s := Vector2(1280, 720)
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.01, 0.015, 0.035))
	var x := 0.0
	while x < s.x:
		draw_line(Vector2(x, 0), Vector2(x, s.y), Color(0.1, 0.3, 0.55, 0.18), 1.0)
		x += 48.0
	var y := 0.0
	while y < s.y:
		draw_line(Vector2(0, y), Vector2(s.x, y), Color(0.1, 0.3, 0.55, 0.18), 1.0)
		y += 48.0
	var c := Vector2(640, 250)
	for r in [120.0, 95.0]:
		var pts := PackedVector2Array()
		for i in 7:
			pts.append(c + Vector2.from_angle(i * TAU / 6.0 + PI / 6.0) * r)
		draw_polyline(pts, Color(0.3, 0.92, 1.0, 0.35 if r > 100 else 1.0), 5.0, true)
	draw_line(c + Vector2(-38, -8), c + Vector2(38, -8), Color.WHITE, 8.0)
	draw_circle(c + Vector2(0, 30), 10.0, Color(1.0, 0.3, 0.6))
	var f: Font = load("res://assets/fonts/RussoOne-Regular.ttf")
	draw_string_outline(f, Vector2(0, 470), "NEON CRYPT", HORIZONTAL_ALIGNMENT_CENTER, s.x, 84, 16, Color(0.3, 0.92, 1.0, 0.25))
	draw_string(f, Vector2(0, 470), "NEON CRYPT", HORIZONTAL_ALIGNMENT_CENTER, s.x, 84, Color(0.85, 1.0, 1.0))
	draw_string(f, Vector2(0, 520), "антивирус против цифровой заразы", HORIZONTAL_ALIGNMENT_CENTER, s.x, 26, Color(0.75, 0.85, 1.0))
	draw_string(f, Vector2(0, 640), "> обнаружено заражение ROT.exe · запуск антивируса...", HORIZONTAL_ALIGNMENT_CENTER, s.x, 20, Color(1.0, 0.45, 0.55))
