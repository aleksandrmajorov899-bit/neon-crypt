class_name Room
extends Node2D
## Комната сектора. Отвечает за:
##  - датчик входа игрока (Area2D);
##  - двери, которые закрываются на время боя;
##  - волны врагов и проверку зачистки;
##  - награды после зачистки.
## Состояния комнаты: не посещена -> бой -> зачищена.

signal entered(room)
signal cleared(room)

var cell := Vector2i.ZERO
var rect := Rect2()
var type := "combat"       # start / combat / treasure / end
var palette: Dictionary = {}
var door_dirs: Array[Vector2i] = []
var neighbours: Array = []
var visited := false
var is_cleared := false
var in_combat := false

var _doors: Array[StaticBody2D] = []
var _door_rects: Array[Rect2] = []
var _waves: Array = []
var _alive := 0
var hazards_off := false   # опасности отключены взломом терминала
var event := ""            # событие комнаты: overload / dark / mirror / timed
var event_time := 0.0
var _dmg_at_start := 0
var _t := 0.0


func _ready() -> void:
	# Датчик входа: чуть меньше комнаты, чтобы игрок точно оказался внутри
	var area := Area2D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	var shape := RectangleShape2D.new()
	shape.size = rect.size - Vector2(80, 80)
	var cs := CollisionShape2D.new()
	cs.shape = shape
	cs.position = rect.get_center()
	area.add_child(cs)
	add_child(area)
	area.body_entered.connect(_on_body_entered)

	# Двери (изначально открыты: слой столкновений = 0)
	for d in door_dirs:
		var r := door_rect(d)
		var body := StaticBody2D.new()
		body.collision_layer = 0
		body.collision_mask = 0
		var ds := RectangleShape2D.new()
		ds.size = r.size
		var dcs := CollisionShape2D.new()
		dcs.shape = ds
		dcs.position = r.get_center()
		body.add_child(dcs)
		add_child(body)
		_doors.append(body)
		_door_rects.append(r)

	if type == "start" or type == "treasure" or type == "shop":
		is_cleared = true
	if type == "shop":
		call_deferred("_populate_shop")
	if type == "treasure":
		call_deferred("_spawn_treasure")
	if type == "combat":
		call_deferred("_spawn_props")


# ---------- Геометрия ----------
func compute_walls() -> Array[Rect2]:
	var T := LevelBuilder.T
	var res: Array[Rect2] = []
	var c := rect.get_center()
	var x0 := rect.position.x - T
	var x1 := rect.end.x + T
	_wall_h(res, x0, x1, rect.position.y - T, c.x, door_dirs.has(Vector2i.UP))
	_wall_h(res, x0, x1, rect.end.y, c.x, door_dirs.has(Vector2i.DOWN))
	_wall_v(res, rect.position.x - T, rect.position.y, rect.end.y, c.y, door_dirs.has(Vector2i.LEFT))
	_wall_v(res, rect.end.x, rect.position.y, rect.end.y, c.y, door_dirs.has(Vector2i.RIGHT))
	return res


## Горизонтальная стена; если есть дверь — две части с проёмом посередине.
func _wall_h(res: Array[Rect2], x0: float, x1: float, y: float, cx: float, gap: bool) -> void:
	var T := LevelBuilder.T
	var half := LevelBuilder.D / 2
	if gap:
		res.append(Rect2(x0, y, (cx - half) - x0, T))
		res.append(Rect2(cx + half, y, x1 - (cx + half), T))
	else:
		res.append(Rect2(x0, y, x1 - x0, T))


func _wall_v(res: Array[Rect2], x: float, y0: float, y1: float, cy: float, gap: bool) -> void:
	var T := LevelBuilder.T
	var half := LevelBuilder.D / 2
	if gap:
		res.append(Rect2(x, y0, T, (cy - half) - y0))
		res.append(Rect2(x, cy + half, T, y1 - (cy + half)))
	else:
		res.append(Rect2(x, y0, T, y1 - y0))


func door_rect(d: Vector2i) -> Rect2:
	var T := LevelBuilder.T
	var D := LevelBuilder.D
	var c := rect.get_center()
	if d == Vector2i.RIGHT:
		return Rect2(rect.end.x, c.y - D / 2, T, D)
	if d == Vector2i.LEFT:
		return Rect2(rect.position.x - T, c.y - D / 2, T, D)
	if d == Vector2i.DOWN:
		return Rect2(c.x - D / 2, rect.end.y, D, T)
	return Rect2(c.x - D / 2, rect.position.y - T, D, T)


# ---------- Логика ----------
func _on_body_entered(body: Node) -> void:
	if not body is Player:
		return
	visited = true
	entered.emit(self)
	if not is_cleared and not in_combat and (type == "combat" or type == "end"):
		_start_combat()


func _start_combat() -> void:
	in_combat = true
	_set_doors(true)
	Sfx.play("door")
	_waves = _make_waves()
	var hud: HUD = Global.game.hud
	_dmg_at_start = int(Global.stats.get("damage_taken", 0))
	if type == "end" and Global.is_boss_floor():
		hud.cinematic("ROT.core", "ЯДРО ВИРУСА · ФИНАЛЬНАЯ УГРОЗА", Color(1.0, 0.3, 0.7), 2.2, 0.85)
		Sfx.play("boss")
	elif type == "end":
		hud.cinematic("УЗЕЛ СТРАЖА", "удержи позицию до конца атаки", Color(1.0, 0.55, 0.3), 1.4, 1.0)
	else:
		_roll_event()
		if event == "":
			hud.show_message("Заражённый блок! Двери заблокированы", Color(1.0, 0.35, 0.4), 1.5)
	await get_tree().create_timer(0.6, false).timeout
	_spawn_wave()


## Случайное событие комнаты (примерно каждая 4-я боевая комната).
const EVENTS := {
	"overload": ["ПЕРЕГРУЗКА", "враги быстрее — награда двойная", Color(1.0, 0.5, 0.2)],
	"dark": ["ТЬМА", "свет только вокруг тебя", Color(0.6, 0.5, 1.0)],
	"mirror": ["ЗЕРКАЛО", "пули врагов отскакивают от стен", Color(0.4, 0.9, 1.0)],
	"timed": ["НА ВРЕМЯ", "зачисти за 35 секунд — получишь бонус", Color(1.0, 0.85, 0.3)],
}


func _roll_event() -> void:
	if Global.autotest or randf() > 0.28:
		return
	var pool := EVENTS.keys()
	if Global.quality == 0:
		pool.erase("dark")   # без света «тьма» нечестна
	event = pool.pick_random()
	event_time = 35.0
	var e: Array = EVENTS[event]
	Global.game.hud.cinematic("СОБЫТИЕ: " + e[0], e[1], e[2], 1.4)
	if event == "dark":
		Global.game.set_darkness(true)


func _process_event(delta: float) -> void:
	if event == "timed" and in_combat and event_time > 0.0:
		event_time -= delta


func _set_doors(closed: bool) -> void:
	for d in _doors:
		# Меняем слой отложенно: нельзя менять физику во время обработки столкновений
		d.set_deferred("collision_layer", 1 if closed else 0)
	queue_redraw()


## Состав волн зависит от сектора.
func _make_waves() -> Array:
	var f := Global.floor_num
	if type == "end" and Global.is_boss_floor():
		return [["boss"]]
	if type == "end":
		# Мини-босс сектора + сопровождение
		var mini := "spam_server" if ((f - 1) % 3) + 1 == 1 else "giant_worm"
		return [[mini], _random_wave(3 + f)]
	var count := 2 if f < 3 else 3
	var waves: Array = []
	for i in count:
		waves.append(_random_wave(3 + f + randi() % 2))
	return waves


func _random_wave(n: int, extra: Array = []) -> Array:
	# У каждого сектора свой набор вирусов (в бесконечном режиме — по кругу и с примесью)
	var sector := ((Global.floor_num - 1) % 3) + 1
	var pools := {
		1: ["bug", "bug", "trojan", "trojan", "glitch", "keylogger"],
		2: ["worm", "phantom", "rootkit", "rootkit", "botnet", "trojan"],
		3: ["encryptor", "ransomware", "turret", "phantom", "glitch", "worm"],
	}
	var pool: Array = pools[sector]
	if Global.floor_num > 3:
		pool = pool + [pools[(sector % 3) + 1].pick_random()]
	var wave: Array = extra.duplicate()
	while wave.size() < n:
		var k: String = pool.pick_random()
		if k == "botnet":
			wave.append_array(["bot", "bot", "bot", "bot"])   # ботнет — стая из 4 ботов
		else:
			wave.append(k)
	return wave


func _spawn_wave() -> void:
	if _waves.is_empty():
		return
	var wave: Array = _waves.pop_front()
	for k in wave:
		var pos := rect.get_center() if (k == "boss" or k == "spam_server" or k == "giant_worm") else _random_spawn_pos()
		summon(k, pos)


## Создать врага с предупреждающей меткой. Счётчик живых растёт сразу,
## чтобы комната не считалась зачищенной, пока враг ещё «загружается».
func summon(k: String, pos: Vector2) -> void:
	_alive += 1
	pos = pos.clamp(rect.position + Vector2(40, 40), rect.end - Vector2(40, 40))
	var marker := SpawnMarker.new()
	marker.position = pos
	marker.color = Enemy.TYPES[k]["color"] if Enemy.TYPES.has(k) else Color(1, 0.2, 0.75)
	marker.big = k == "boss" or k == "spam_server" or k == "giant_worm"
	marker.finished.connect(_spawn_enemy.bind(k, pos))
	Global.game.entities.add_child(marker)


func _spawn_enemy(k: String, pos: Vector2) -> void:
	var e: Enemy
	if k == "boss":
		e = Boss.new()
		Global.game.hud.set_boss(e)
	elif k == "spam_server" or k == "giant_worm":
		e = MiniBoss.new()
		e.kind = k
		Global.game.hud.set_boss(e)
	else:
		e = Enemy.new()
		e.kind = k
		# Элитные враги: шанс растёт с сектором
		if k != "shard" and randf() < 0.08 + 0.08 * Global.floor_num:
			e.elite = true
	e.room = self
	e.position = pos
	if event == "overload":
		e.event_boost = 1.3
	e.died.connect(_on_enemy_died)
	Global.game.entities.add_child(e)


func _random_spawn_pos() -> Vector2:
	var player_pos: Vector2 = Global.game.player.global_position
	var pos := rect.get_center()
	for i in 20:
		pos = Vector2(randf_range(rect.position.x + 60, rect.end.x - 60), randf_range(rect.position.y + 60, rect.end.y - 60))
		if pos.distance_to(player_pos) > 220.0:
			break
	return pos


func _on_enemy_died(_e: Enemy) -> void:
	# Откладываем: смерть случается внутри обработки физики
	call_deferred("_after_enemy_died")


func _after_enemy_died() -> void:
	_alive -= 1
	if _alive > 0 or not in_combat:
		return
	if _waves.is_empty():
		_clear()
	else:
		await get_tree().create_timer(0.8, false).timeout
		_spawn_wave()


func _clear() -> void:
	in_combat = false
	is_cleared = true
	_set_doors(false)
	# Итоги события комнаты
	if event == "dark":
		Global.game.set_darkness(false)
	if event == "overload" or (event == "timed" and event_time > 0.0):
		for i in 8:
			_spawn_pickup("data", rect.get_center() + Vector2(randf_range(-60, 60), randf_range(-40, 40)), 2)
		Global.game.hud.show_message("Бонус события!", Color(1.0, 0.85, 0.3), 1.2)
	Global.add_score(50)
	cleared.emit(self)
	if int(Global.stats.get("damage_taken", 0)) == _dmg_at_start:
		Global.unlock("clean_room")
		Global.stats["rooms_clean"] = int(Global.stats.get("rooms_clean", 0)) + 1
	if type == "end":
		if Global.is_boss_floor() and not Global.endless:
			Global.game.on_victory()
		else:
			Sfx.play("clear")
			Global.game.hud.show_message("Страж повержен! Портал открыт", Color(0.4, 1.0, 0.8))
			_spawn_pickup("portal", rect.get_center())
			_spawn_pickup("health", rect.get_center() + Vector2(-80, 60), 2)
			for i in 4:
				_spawn_pickup("energy", rect.get_center() + Vector2(80 + i * 20, 60), 15)
			Global.game.offer_perks()
		return
	Sfx.play("clear")
	Global.game.hud.show_message("Блок очищен", palette["edge"], 1.2)
	# Случайная награда
	var r := randf()
	var c := rect.get_center()
	if r < 0.2:
		_spawn_weapon(c)
	elif r < 0.45:
		_spawn_pickup("health", c, 1)
	elif r < 0.8:
		for i in 3:
			_spawn_pickup("energy", c + Vector2(i * 24 - 24, 0), 15)
	Global.game.offer_perks()


## Опасности работают только в бою и если не взломан терминал.
func hazards_active() -> bool:
	return in_combat and not hazards_off


func _populate_shop() -> void:
	Shop.populate(self)


## Бочки-«битые файлы» и лазерные ловушки в боевых комнатах.
func _spawn_props() -> void:
	var c := rect.get_center()
	for i in randi_range(1, 3):
		var pos := c
		for attempt in 20:
			pos = Vector2(randf_range(rect.position.x + 70, rect.end.x - 70), randf_range(rect.position.y + 70, rect.end.y - 70))
			# не ставим на линии дверей и в центр
			if absf(pos.x - c.x) > 90 and absf(pos.y - c.y) > 90:
				break
		var b := Barrel.new()
		b.position = pos
		Global.game.entities.add_child(b)
	Hazards.populate(self)
	Interactive.populate(self)
	if Global.floor_num >= 3 and randf() < 0.35:
		var trap := LaserTrap.new()
		trap.room = self
		if randf() < 0.5:
			var y: float = c.y + [-1.0, 1.0].pick_random() * rect.size.y * 0.25
			trap.from = Vector2(rect.position.x + 10, y)
			trap.to = Vector2(rect.end.x - 10, y)
		else:
			var x: float = c.x + [-1.0, 1.0].pick_random() * rect.size.x * 0.25
			trap.from = Vector2(x, rect.position.y + 10)
			trap.to = Vector2(x, rect.end.y - 10)
		Global.game.entities.add_child(trap)


func _spawn_treasure() -> void:
	_spawn_weapon(rect.get_center())
	for i in 4:
		_spawn_pickup("energy", rect.get_center() + Vector2(-60 + i * 40, 90), 15)


func _spawn_weapon(pos: Vector2) -> void:
	var p := Pickup.new()
	p.kind = "weapon"
	p.weapon_id = Weapons.random_id(Global.game.player.weapons)
	p.position = pos
	Global.game.entities.add_child(p)


func _spawn_pickup(k: String, pos: Vector2, value := 0) -> void:
	var p := Pickup.new()
	p.kind = k
	p.value = value
	p.position = pos
	Global.game.entities.call_deferred("add_child", p)


# Страховка к датчику входа: проверяем, не оказался ли игрок внутри комнаты
func _physics_process(_delta: float) -> void:
	if is_cleared and visited:
		return
	var p: Player = Global.game.player
	if p != null and not p.dead and rect.grow(-48).has_point(p.global_position):
		if not visited or (not is_cleared and not in_combat):
			_on_body_entered(p)


# ---------- Обучение: подсказки на полу стартовой комнаты ----------
func _draw_tutorial() -> void:
	var touch := Global.use_touch()
	var tips := [
		["ДВИЖЕНИЕ", "джойстик слева" if touch else "WASD"],
		["ОГОНЬ", "кнопка ОГОНЬ, автоприцел" if touch else "ЛКМ, прицел мышью"],
		["РЫВОК", "кнопка РЫВОК: неуязвимость" if touch else "ПКМ / Пробел: неуязвимость"],
		["СКАНЕР", "копи заряд убийствами" if touch else "R, копи заряд убийствами"],
	]
	var c := rect.get_center()
	var col: Color = palette["edge"]
	for i in tips.size():
		var pos := c + Vector2(-250 + (i % 2) * 300, -120 + (i / 2) * 200)
		draw_string(FX.font, pos, tips[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(col, 0.55))
		draw_string(FX.font, pos + Vector2(0, 24), tips[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.35))
	draw_string(FX.font, c + Vector2(-300, 175), "иди в любую дверь — зачисти сектор и найди стража", HORIZONTAL_ALIGNMENT_CENTER, 600, 15, Color(1, 1, 1, 0.3))


# ---------- Отрисовка дверей ----------
func _process(delta: float) -> void:
	_process_event(delta)
	if in_combat:
		_t += delta
		queue_redraw()


func _draw() -> void:
	if type == "start" and Global.floor_num == 1:
		_draw_tutorial()
	if not in_combat:
		return
	var col := Color(1.0, 0.25, 0.3)
	for r in _door_rects:
		draw_rect(r, Color(0.2, 0.02, 0.04))
		var pulse := 0.6 + 0.4 * sin(_t * 8.0)
		draw_rect(r, Color(col, pulse), false, 3.0)
		# диагональные полосы
		var horizontal := r.size.x > r.size.y
		var steps := int((r.size.x if horizontal else r.size.y) / 16.0)
		for i in steps:
			if horizontal:
				var x := r.position.x + i * 16.0
				draw_line(Vector2(x, r.end.y), Vector2(x + 12, r.position.y), Color(col, 0.6), 2.0)
			else:
				var y := r.position.y + i * 16.0
				draw_line(Vector2(r.position.x, y + 12), Vector2(r.end.x, y), Color(col, 0.6), 2.0)
