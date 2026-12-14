class_name LevelBuilder
extends RefCounted
## Строит сектор в сцене по схеме из LevelGenerator:
## прямоугольники пола, стены (одно StaticBody2D со множеством форм),
## коридоры между комнатами и узлы Room с логикой боя.

const T := 32.0                       # толщина стены
const D := 96.0                       # ширина дверного проёма / коридора
const PITCH := Vector2(1150, 820)     # расстояние между центрами клеток сетки

const COMBAT_SIZES := [Vector2(640, 448), Vector2(704, 448), Vector2(768, 512), Vector2(640, 512), Vector2(704, 384)]


## Цвета сектора: у каждого свой оттенок.
static func palette(floor_num: int) -> Dictionary:
	match ((floor_num - 1) % 3) + 1:
		2:
			return {
				"bg": Color(0.008, 0.02, 0.015), "floor": Color(0.012, 0.04, 0.03),
				"grid": Color(0.07, 0.38, 0.25), "wall": Color(0.01, 0.045, 0.03), "edge": Color(0.3, 1.0, 0.55),
			}
		3:
			return {
				"bg": Color(0.02, 0.005, 0.02), "floor": Color(0.04, 0.012, 0.04),
				"grid": Color(0.4, 0.08, 0.36), "wall": Color(0.05, 0.01, 0.045), "edge": Color(1.0, 0.3, 0.8),
			}
	return {
		"bg": Color(0.008, 0.012, 0.03), "floor": Color(0.015, 0.03, 0.06),
		"grid": Color(0.08, 0.25, 0.5), "wall": Color(0.015, 0.03, 0.065), "edge": Color(0.2, 0.85, 1.0),
	}


static func build(parent: Node2D, layout: Dictionary, pal: Dictionary) -> Array:
	var view := LevelView.new()
	view.palette = pal

	var rooms: Array = []
	var by_cell := {}
	for rd in layout["rooms"]:
		var room := Room.new()
		room.cell = rd["cell"]
		room.type = rd["type"]
		room.palette = pal
		room.rect = _room_rect(room.cell, room.type)
		by_cell[room.cell] = room
		rooms.append(room)

	var walls: Array[Rect2] = []
	for link in layout["links"]:
		var a: Room = by_cell[link[0]]
		var b: Room = by_cell[link[1]]
		var d: Vector2i = link[1] - link[0]
		a.door_dirs.append(d)
		b.door_dirs.append(-d)
		a.neighbours.append(b)
		b.neighbours.append(a)
		# Коридор всегда строим от левой/верхней комнаты к правой/нижней
		var first := a
		var second := b
		if d == Vector2i.LEFT or d == Vector2i.UP:
			first = b
			second = a
		if d.x != 0:
			var cy := first.rect.get_center().y
			var x0 := first.rect.end.x
			var x1 := second.rect.position.x
			view.floors.append(Rect2(x0, cy - D / 2, x1 - x0, D))
			walls.append(Rect2(x0 + T, cy - D / 2 - T, x1 - x0 - 2 * T, T))
			walls.append(Rect2(x0 + T, cy + D / 2, x1 - x0 - 2 * T, T))
		else:
			var cx := first.rect.get_center().x
			var y0 := first.rect.end.y
			var y1 := second.rect.position.y
			view.floors.append(Rect2(cx - D / 2, y0, D, y1 - y0))
			walls.append(Rect2(cx - D / 2 - T, y0 + T, T, y1 - y0 - 2 * T))
			walls.append(Rect2(cx + D / 2, y0 + T, T, y1 - y0 - 2 * T))

	for room in rooms:
		view.floors.append(room.rect)
		walls.append_array(room.compute_walls())
		view.add_decor(room.rect)

	# Все стены — одно статическое тело с множеством прямоугольных форм
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	for w in walls:
		var shape := RectangleShape2D.new()
		shape.size = w.size
		var cs := CollisionShape2D.new()
		cs.shape = shape
		cs.position = w.get_center()
		body.add_child(cs)
	parent.add_child(body)

	# Тени: каждая стена — LightOccluder2D, свет героя не проходит сквозь неё
	for w in walls:
		var occ := LightOccluder2D.new()
		var poly := OccluderPolygon2D.new()
		poly.polygon = PackedVector2Array([w.position, Vector2(w.end.x, w.position.y), w.end, Vector2(w.position.x, w.end.y)])
		occ.occluder = poly
		parent.add_child(occ)

	view.walls = walls
	parent.add_child(view)   # добавляем после заполнения: в _ready() создаются пол и свечение
	parent.move_child(view, 0)
	for room in rooms:
		parent.add_child(room)
	return rooms


static func _room_rect(cell: Vector2i, type: String) -> Rect2:
	var size: Vector2
	match type:
		"start": size = Vector2(576, 384)
		"end": size = Vector2(896, 576)
		"treasure": size = Vector2(512, 384)
		"shop": size = Vector2(704, 448)
		_: size = COMBAT_SIZES.pick_random()
	var center := Vector2(cell) * PITCH
	return Rect2(center - size / 2, size)
