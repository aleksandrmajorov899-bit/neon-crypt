class_name LevelView
extends Node2D
## Рисует статичную часть уровня:
##  - пол (отдельный дочерний узел с шейдером floor.gdshader — анимированная микросхема);
##  - декор (микросхемы и разъёмы на полу);
##  - стены с объёмом и неоновой кромкой;
##  - свечение стен (дочерний узел с аддитивным смешиванием).

var floors: Array[Rect2] = []
var walls: Array[Rect2] = []
var palette: Dictionary = {}
var _decor: Array = []   # [Rect2, тип]
var _floor_mat: ShaderMaterial


func set_detail(on: bool) -> void:
	if _floor_mat != null:
		_floor_mat.set_shader_parameter("detail", on)


func set_pulse_color(c: Color) -> void:
	_floor_mat.set_shader_parameter("pulse_color", c)


## Оптимизация: уровень делится на куски по клеткам сетки комнат. Каждый кусок — отдельный
## узел, и Godot сам не отправляет на видеокарту куски за пределами экрана (culling).
## Раньше весь этаж был одним узлом и рисовался целиком каждый кадр.
func _ready() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/floor.gdshader")
	mat.set_shader_parameter("base_color", palette["floor"])
	mat.set_shader_parameter("grid_color", palette["grid"])
	mat.set_shader_parameter("pulse_color", palette["edge"])
	mat.set_shader_parameter("detail", Global.quality >= 2)
	_floor_mat = mat

	var chunks := {}   # клетка -> [полы, стены, декор]
	for r in floors:
		_bucket(chunks, r.get_center())[0].append(r)
	for w in walls:
		_bucket(chunks, w.get_center())[1].append(w)
	for d in _decor:
		_bucket(chunks, d[0].get_center())[2].append(d)

	for key in chunks:
		var data: Array = chunks[key]
		var fl := FloorDraw.new()
		fl.floors.assign(data[0])
		fl.material = mat
		fl.z_index = -2
		add_child(fl)
		var body := ChunkDraw.new()
		body.walls.assign(data[1])
		body.decor = data[2]
		body.palette = palette
		body.z_index = -1
		add_child(body)
		var glow := WallGlow.new()
		glow.walls.assign(data[1])
		glow.color = palette["edge"]
		glow.material = FX.add_mat
		add_child(glow)


func _bucket(chunks: Dictionary, p: Vector2) -> Array:
	var key := Vector2i((p / LevelBuilder.PITCH).round())
	if not chunks.has(key):
		chunks[key] = [[], [], []]
	return chunks[key]


## Случайные микросхемы на полу комнаты.
func add_decor(r: Rect2) -> void:
	for i in randi_range(2, 4):
		var size := Vector2(randi_range(2, 4), randi_range(2, 3)) * 32.0
		var pos := Vector2(
			snappedf(randf_range(r.position.x + 64, r.end.x - size.x - 64), 32.0),
			snappedf(randf_range(r.position.y + 64, r.end.y - size.y - 64), 32.0))
		_decor.append([Rect2(pos, size), randi() % 3])


## Пол куска: просто прямоугольники — весь узор делает шейдер.
class FloorDraw extends Node2D:
	var floors: Array[Rect2] = []

	func _draw() -> void:
		for r in floors:
			draw_rect(r, Color.WHITE)


## Декор и стены куска.
class ChunkDraw extends Node2D:
	var walls: Array[Rect2] = []
	var decor: Array = []
	var palette: Dictionary = {}

	func _draw() -> void:
		var grid_col: Color = palette["grid"]
		var wall_col: Color = palette["wall"]
		var edge: Color = palette["edge"]
		for d in decor:
			var rect: Rect2 = d[0]
			var kind: int = d[1]
			var chip := rect.grow(-8)
			if kind == 2:
				# вентиляционная решётка
				draw_rect(chip, Color(0, 0, 0, 0.35))
				var y := chip.position.y + 6
				while y < chip.end.y - 4:
					draw_line(Vector2(chip.position.x + 6, y), Vector2(chip.end.x - 6, y), Color(grid_col, 0.5), 2.0)
					y += 8
				draw_rect(chip, Color(grid_col, 0.8), false, 1.5)
				continue
			# микросхема: тень, корпус, ножки, маркировка
			draw_rect(Rect2(chip.position + Vector2(4, 6), chip.size), Color(0, 0, 0, 0.4))
			draw_rect(chip, Color(0.02, 0.02, 0.03))
			draw_rect(chip, Color(grid_col, 0.9), false, 1.5)
			var px := chip.position.x + 10
			while px < chip.end.x - 6:
				draw_rect(Rect2(px - 2, chip.position.y - 6, 4, 6), Color(grid_col, 0.9))
				draw_rect(Rect2(px - 2, chip.end.y, 4, 6), Color(grid_col, 0.9))
				px += 12
			draw_circle(chip.position + Vector2(9, 9), 3.0, Color(grid_col, 0.8))
			if kind == 1:
				draw_rect(Rect2(chip.get_center() - Vector2(10, 4), Vector2(20, 8)), Color(edge, 0.35))
		# Стены: тень на пол, тёмный корпус, верхняя грань, неоновая кромка
		for w in walls:
			draw_rect(Rect2(w.position + Vector2(0, 10), w.size), Color(0, 0, 0, 0.45))
		for w in walls:
			draw_rect(w, wall_col)
			draw_rect(w.grow(-5), wall_col.lightened(0.06))
		for w in walls:
			draw_rect(w, edge, false, 2.0)


## Мягкое свечение вокруг стен куска (рисуется аддитивно).
class WallGlow extends Node2D:
	var walls: Array[Rect2] = []
	var color := Color.WHITE

	func _draw() -> void:
		for w in walls:
			draw_rect(w.grow(6), Color(color, 0.05), false, 12.0)
			draw_rect(w.grow(2), Color(color, 0.12), false, 5.0)
