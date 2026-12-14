class_name LevelGenerator
extends RefCounted
## Процедурная генерация схемы сектора (без графики — только данные).
## Комнаты стоят в клетках сетки. Алгоритм «случайного роста»:
##   1) начинаем с клетки (0,0) — стартовая комната;
##   2) берём случайную существующую комнату и случайное направление;
##   3) если клетка свободна и у неё не больше одного соседа — ставим комнату
##      и соединяем коридором с той, от которой выросли (получается дерево);
##   4) поиском в ширину (BFS) находим самую дальнюю комнату — это узел стража/босса;
##   5) один тупик становится архивом с оружием.

const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]


static func generate(floor_num: int) -> Dictionary:
	var target := mini(6 + floor_num, 10)   # 7, 8, 9 комнат (в бесконечном режиме до 10)
	var cells := {Vector2i.ZERO: true}
	var order: Array[Vector2i] = [Vector2i.ZERO]
	var links: Array = []
	var guard := 0
	while order.size() < target and guard < 3000:
		guard += 1
		var from: Vector2i = order[randi() % order.size()]
		var to: Vector2i = from + DIRS[randi() % DIRS.size()]
		if cells.has(to):
			continue
		var neighbours := 0
		for d in DIRS:
			if cells.has(to + d):
				neighbours += 1
		if neighbours > 1:
			continue
		cells[to] = true
		order.append(to)
		links.append([from, to])

	# Граф смежности
	var adj := {}
	for c in order:
		adj[c] = []
	for l in links:
		adj[l[0]].append(l[1])
		adj[l[1]].append(l[0])

	# BFS — расстояние от старта до каждой комнаты
	var dist := {Vector2i.ZERO: 0}
	var queue: Array[Vector2i] = [Vector2i.ZERO]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		for nb in adj[c]:
			if not dist.has(nb):
				dist[nb] = dist[c] + 1
				queue.append(nb)

	var end_cell := Vector2i.ZERO
	for c in order:
		if dist[c] > dist[end_cell]:
			end_cell = c

	# Архив — тупик (одна связь), не старт и не финал
	var candidates: Array = []
	for c in order:
		if c != Vector2i.ZERO and c != end_cell and adj[c].size() == 1:
			candidates.append(c)
	if candidates.is_empty():
		for c in order:
			if c != Vector2i.ZERO and c != end_cell:
				candidates.append(c)
	var treasure_cell: Variant = null
	if not candidates.is_empty():
		treasure_cell = candidates.pick_random()

	# Магазин — ещё одна комната (не старт, не финал, не архив), лучше тупик
	var shop_cell: Variant = null
	var shop_candidates: Array = []
	for c in order:
		if c != Vector2i.ZERO and c != end_cell and c != treasure_cell:
			shop_candidates.append(c)
	shop_candidates.sort_custom(func(a, b): return adj[a].size() < adj[b].size())
	if not shop_candidates.is_empty():
		shop_cell = shop_candidates[0]

	var rooms: Array = []
	for c in order:
		var type := "combat"
		if c == Vector2i.ZERO:
			type = "start"
		elif c == end_cell:
			type = "end"
		elif treasure_cell != null and c == treasure_cell:
			type = "treasure"
		elif shop_cell != null and c == shop_cell:
			type = "shop"
		rooms.append({"cell": c, "type": type, "dist": dist[c]})
	return {"rooms": rooms, "links": links}
