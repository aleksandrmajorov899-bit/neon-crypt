class_name Enemy
extends CharacterBody2D
## Враг-вирус. Один скрипт на все типы: поведение выбирается по полю kind.
##   bug    — Баг: бежит на игрока, урон касанием
##   trojan — Троян: держит дистанцию и стреляет
##   worm   — Червь: медленный, живучий, стреляет кольцом пуль
##   glitch — Глитч: подбегает, мигает и взрывается
## Босс (boss.gd) наследуется от этого класса и переопределяет _ai().

signal died(enemy)

const TYPES := {
	"bug":    {"hp": 8.0,  "speed": 150.0, "radius": 13.0, "color": Color(1.0, 0.3, 0.4),  "score": 10},
	"trojan": {"hp": 12.0, "speed": 95.0,  "radius": 15.0, "color": Color(1.0, 0.65, 0.2), "score": 15},
	"worm":   {"hp": 38.0, "speed": 55.0,  "radius": 21.0, "color": Color(0.7, 0.4, 1.0),  "score": 30},
	"glitch": {"hp": 6.0,  "speed": 215.0, "radius": 12.0, "color": Color(1.0, 1.0, 0.3),  "score": 15},
	"keylogger": {"hp": 10.0, "speed": 75.0,  "radius": 13.0, "color": Color(1.0, 0.45, 0.2), "score": 25},
	"rootkit":   {"hp": 18.0, "speed": 170.0, "radius": 15.0, "color": Color(0.35, 1.0, 0.45), "score": 30},
	"bot":       {"hp": 3.0,  "speed": 235.0, "radius": 8.0,  "color": Color(0.6, 1.0, 0.4),  "score": 5},
	"ransomware": {"hp": 22.0, "speed": 80.0, "radius": 16.0, "color": Color(1.0, 0.25, 0.45), "score": 35},
	"turret":    {"hp": 30.0, "speed": 0.0,   "radius": 18.0, "color": Color(1.0, 0.4, 0.85), "score": 30},
	"phantom":   {"hp": 14.0, "speed": 120.0, "radius": 14.0, "color": Color(0.6, 0.9, 1.0), "score": 25},
	"encryptor": {"hp": 26.0, "speed": 70.0,  "radius": 17.0, "color": Color(0.3, 1.0, 0.5), "score": 35},
	"shard":  {"hp": 22.0, "speed": 140.0, "radius": 15.0, "color": Color(1.0, 0.25, 0.45), "score": 40},
}

var kind := "bug"
var room: Room = null
var max_hp := 10.0
var hp := 10.0
var speed := 100.0
var radius := 14.0
var color := Color.RED
var score_value := 10
var contact_damage := 1
var knockback_scale := 1.0
var dead := false

var _flash := 0.0
var _knock := Vector2.ZERO
var _t := 0.0
var _shoot_t := 1.0
var _strafe := 1.0
var _arming := false    # глитч готовится взорваться
var _arm_t := 0.0
var _pop := 0.0         # «сплющивание» при попадании
var _trail: Array[Vector2] = []   # история позиций (хвост червя)
var _glow: Sprite2D
var _stun := 0.0
var elite := false
var elite_trait := ""          # fast / armored / splitter
var eshield := 0.0             # щит от «Шифровальщика»
var _tele_t := 2.0
var display_name := ""         # имя для полосы здоровья (боссы и мини-боссы)
var burrowed := false          # руткит под землёй: неуязвим и невидим для прицела
var _phase_t := 2.5
var _aim_lock := Vector2.ZERO  # кейлоггер: зафиксированное направление выстрела
var _trail_t := 0.0
var event_boost := 1.0         # событие «Перегрузка»: быстрее и чаще стреляют
var _burn_t := 0.0             # статусы от оружия игрока
var _burn_tick := 0.0
var _freeze_t := 0.0


## Статусы от перков: burn — горение, freeze — заморозка.
func apply_status(id: String) -> void:
	match id:
		"burn":
			_burn_t = 3.0
		"freeze":
			_freeze_t = 1.5


## Оглушение (ультимейт игрока): враг замирает.
func stun(sec: float) -> void:
	_stun = maxf(_stun, sec * (0.3 if kind == "boss" else 1.0))


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 4   # слой 3: враги
	collision_mask = 1    # сталкиваются только со стенами
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	_init_stats()
	var shape := CircleShape2D.new()
	shape.radius = radius
	var cs := CollisionShape2D.new()
	cs.shape = shape
	add_child(cs)
	z_index = 3
	_t = randf() * 10.0
	_shoot_t = randf_range(0.8, 1.8)
	_strafe = [-1.0, 1.0].pick_random()
	_glow = FX.make_glow(Color(color, 0.5), radius * 2.8)
	add_child(_glow)
	# Появление: враг «выпрыгивает» из точки
	scale = Vector2(0.1, 0.1)
	create_tween().tween_property(self, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Характеристики из таблицы; с каждым сектором враги на 35% живучее.
func _init_stats() -> void:
	var d: Dictionary = TYPES[kind]
	var mult := (1.0 + 0.35 * (Global.floor_num - 1)) * Global.diff("hp")
	if room != null and room.event == "mirror":
		pass
	if Global.game != null and Global.game.player != null and Global.game.player.perk("greedy") > 0:
		mult *= 1.2   # проклятый перк «Жадный алгоритм»
	max_hp = d["hp"] * mult
	hp = max_hp
	speed = d["speed"]
	radius = d["radius"]
	color = d["color"]
	score_value = d["score"]
	if elite:
		elite_trait = ["fast", "armored", "splitter"].pick_random()
		max_hp *= 2.5
		hp = max_hp
		radius *= 1.3
		score_value *= 3
		if elite_trait == "fast":
			speed *= 1.5


func _player() -> Player:
	if Global.game == null or not is_instance_valid(Global.game):
		return null
	var p: Player = Global.game.player
	if p == null or p.dead:
		return null
	return p


func _physics_process(delta: float) -> void:
	if dead:
		return
	_t += delta
	# Сложность: дополнительно ускоряем таймер стрельбы (на лёгкой — замедляем)
	_shoot_t -= delta * (Global.diff("fire") * event_boost - 1.0)
	# Статусы: горение (урон со временем) и заморозка (замедление)
	if _burn_t > 0.0:
		_burn_t -= delta
		_burn_tick -= delta
		if _burn_tick <= 0.0:
			_burn_tick = 0.5
			take_damage(1.0, Vector2.ZERO)
			FX.burst(global_position, Color(1.0, 0.5, 0.1), 3, 80.0, 0.3, 2.5)
			if dead:
				return
	if _freeze_t > 0.0:
		_freeze_t -= delta
	_flash = maxf(0.0, _flash - delta * 5.0)
	_pop = maxf(0.0, _pop - delta * 6.0)
	if kind == "worm" and (_trail.is_empty() or _trail[0].distance_to(global_position) > 6.0):
		_trail.push_front(global_position)
		if _trail.size() > 14:
			_trail.pop_back()
	var desired := Vector2.ZERO
	var player := _player()
	if _stun > 0.0:
		_stun -= delta
		_flash = maxf(_flash, 0.3 + 0.3 * sin(_t * 30.0))
	elif player != null:
		desired = _ai(delta, player)
	desired += _separation()
	desired *= event_boost * (0.55 if _freeze_t > 0.0 else 1.0)
	velocity = desired + _knock
	_knock = _knock.move_toward(Vector2.ZERO, 1200.0 * delta)
	if kind == "turret":
		_knock = Vector2.ZERO
		velocity = Vector2.ZERO
	move_and_slide()

	# Урон касанием
	if player != null and contact_damage > 0 and not dead and not burrowed:
		if global_position.distance_to(player.global_position) < radius + Player.RADIUS - 2.0:
			player.take_damage(contact_damage, (player.global_position - global_position).normalized())
	queue_redraw()


## «Мозг» врага: возвращает желаемую скорость. Это простой конечный автомат по типу врага.
func _ai(delta: float, player: Player) -> Vector2:
	var to_p := player.global_position - global_position
	var dist := to_p.length()
	var dir := to_p / maxf(dist, 0.001)
	match kind:
		"bug":
			# Бежит на игрока, слегка виляя
			return (dir + dir.orthogonal() * sin(_t * 6.0) * 0.5).normalized() * speed

		"trojan":
			_shoot_t -= delta
			if _shoot_t <= 0.0 and _can_see(player.global_position):
				_shoot_t = 1.7 if Global.floor_num == 1 else 1.35
				if Global.floor_num >= 2:
					for a in [-15.0, 0.0, 15.0]:
						_shoot(dir.rotated(deg_to_rad(a)), 250.0)
				else:
					_shoot(dir, 240.0)
				Sfx.play("enemy_shoot")
			# Держит дистанцию 220–380 пикселей, иначе ходит вокруг игрока
			if dist < 220.0:
				return -dir * speed
			elif dist > 380.0:
				return dir * speed
			return dir.orthogonal() * _strafe * speed * 0.7

		"worm":
			if ((Global.floor_num - 1) % 3) + 1 == 2:
				_trail_t -= delta
				if _trail_t <= 0.0:
					_trail_t = 0.7
					var pool := Hazards.AcidPool.new()
					pool.radius = 24.0
					pool.lifetime = 3.5
					pool.position = global_position
					Global.game.entities.call_deferred("add_child", pool)
			_shoot_t -= delta
			if _shoot_t <= 0.0:
				_shoot_t = 2.8
				var n := 10 if Global.floor_num < 3 else 14
				for i in n:
					_shoot(Vector2.from_angle(i * TAU / n + _t), 170.0, Color(0.8, 0.5, 1.0))
				Sfx.play("enemy_shoot")
			return dir * speed

		"shard":
			# Осколок ядра кружит вокруг игрока и стреляет очередями
			_shoot_t -= delta
			if _shoot_t <= 0.0 and _can_see(player.global_position):
				_shoot_t = 1.3
				for a in [-8.0, 8.0]:
					_shoot(dir.rotated(deg_to_rad(a)), 280.0, Color(1.0, 0.3, 0.5))
				Sfx.play("enemy_shoot")
			var want := 240.0
			return (dir.orthogonal() * _strafe + dir * clampf((dist - want) / 100.0, -1.0, 1.0)).normalized() * speed

		"keylogger":
			# Кейлоггер-снайпер: держит дистанцию, показывает лазерный прицел, затем мощный выстрел
			_shoot_t -= delta
			if _shoot_t < 0.9:
				if _shoot_t > 0.25:
					_aim_lock = dir   # прицел следит за игроком, в последние 0.25 с — фиксируется
				if _shoot_t <= 0.0:
					_shoot_t = 2.8
					_shoot(_aim_lock, 720.0, Color(1.0, 0.3, 0.2), 2.0)
					Sfx.play("laser", 0.1)
				return Vector2.ZERO
			if dist < 300.0:
				return -dir * speed
			elif dist > 460.0:
				return dir * speed
			return dir.orthogonal() * _strafe * speed

		"rootkit":
			# Руткит: на поверхности стреляет кольцом, потом зарывается и выныривает под игроком
			_phase_t -= delta
			if not burrowed:
				_shoot_t -= delta
				if _shoot_t <= 0.0:
					_shoot_t = 1.6
					for i in 6:
						_shoot(Vector2.from_angle(i * TAU / 6.0 + _t), 190.0)
				if _phase_t <= 0.0:
					burrowed = true
					_phase_t = 2.2
					FX.burst(global_position, color, 12, 160.0, 0.3)
				return dir.orthogonal() * _strafe * speed * 0.3
			if _phase_t <= 0.0:
				burrowed = false
				_phase_t = 2.8
				FX.ring(global_position, 70.0, color, 0.35)
				if dist < 70.0:
					player.take_damage(1, dir)
				return Vector2.ZERO
			return dir * speed * (0.3 if _phase_t < 0.5 else 1.0)

		"bot":
			# Бот из ботнета: быстрый, мелкий, бежит стаей
			return (dir + Vector2.from_angle(_t * 4.0 + get_instance_id()) * 0.6).normalized() * speed

		"ransomware":
			# Вымогатель: медленные «замки», попадание шифрует оружие (нельзя сменить)
			_shoot_t -= delta
			if _shoot_t <= 0.0 and _can_see(player.global_position):
				_shoot_t = 2.2
				var b := _shoot(dir, 200.0, Color(1.0, 0.25, 0.45))
				b.effect = "lock"
				b.effect_time = 3.0
				b.shape = "square"
				b.radius = 8.0
				Sfx.play("enemy_shoot")
			return dir.orthogonal() * _strafe * speed + (dir * speed * 0.5 if dist > 350.0 else Vector2.ZERO)

		"turret":
			# Сетевая турель: стоит на месте, очереди по 3 пули
			_shoot_t -= delta
			if _shoot_t <= 0.0 and _can_see(player.global_position):
				_shoot_t = 2.0
				for i in 3:
					get_tree().create_timer(i * 0.15, false).timeout.connect(func():
						if not dead and is_instance_valid(self):
							var p2 := _player()
							if p2 != null:
								_shoot((p2.global_position - global_position).normalized(), 300.0))
				Sfx.play("enemy_shoot")
			return Vector2.ZERO

		"phantom":
			# Фантом: исчезает и появляется рядом с игроком, сразу даёт очередь
			_tele_t -= delta
			if _tele_t <= 0.0:
				_tele_t = randf_range(2.2, 3.2)
				var target := player.global_position + Vector2.from_angle(randf() * TAU) * randf_range(170.0, 240.0)
				if room != null:
					target = target.clamp(room.rect.position + Vector2(40, 40), room.rect.end - Vector2(40, 40))
				FX.burst(global_position, color, 12, 160.0, 0.3)
				global_position = target
				FX.burst(global_position, color, 12, 160.0, 0.3)
				FX.flash(global_position, color, 60.0, 0.2)
				Sfx.play("dash", 0.2)
				var aim := (player.global_position - global_position).normalized()
				for a in [-12.0, 0.0, 12.0]:
					_shoot(aim.rotated(deg_to_rad(a)), 260.0, Color(0.6, 0.9, 1.0))
			return dir.orthogonal() * _strafe * speed * 0.6

		"encryptor":
			# Шифровальщик: держится позади и раз в 4 с ставит щиты союзникам рядом
			_shoot_t -= delta
			if _shoot_t <= 0.0:
				_shoot_t = 4.0
				for e in get_tree().get_nodes_in_group("enemies"):
					if e != self and e.global_position.distance_to(global_position) < 260.0:
						e.eshield = 12.0
						FX.flash(e.global_position, Color(0.3, 1.0, 0.5), 50.0, 0.3)
				FX.ring(global_position, 260.0, Color(0.3, 1.0, 0.5), 0.5)
				Sfx.play("pickup", 0.1)
			if dist < 300.0:
				return -dir * speed
			return dir.orthogonal() * _strafe * speed * 0.5

		"glitch":
			if _arming:
				_arm_t -= delta
				if _arm_t <= 0.0:
					_glitch_explode(player)
				return Vector2.ZERO
			if dist < 60.0:
				_arming = true
				_arm_t = 0.55
				return Vector2.ZERO
			var jitter := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 0.6
			return (dir + jitter).normalized() * speed
	return Vector2.ZERO


func _glitch_explode(player: Player) -> void:
	if player.global_position.distance_to(global_position) < 90.0:
		player.take_damage(2, (player.global_position - global_position).normalized())
		player.add_debuff("noise", 3.0)
	FX.ring(global_position, 90.0, color)
	FX.shockwave(global_position, 1.0)
	FX.light(global_position, color, 360.0, 1.5, 0.4)
	FX.vibrate(40)
	Sfx.play("explode")
	FX.shake(5.0)
	_die()


## Враги немного отталкиваются друг от друга, чтобы не слипаться в одну точку.
var _sep_cache := Vector2.ZERO


func _separation() -> Vector2:
	# Оптимизация: пересчитываем раз в 2 кадра, в остальные — берём прошлый результат
	if (Engine.get_physics_frames() + get_instance_id()) % 2 == 1:
		return _sep_cache
	var push := Vector2.ZERO
	for e in Global.game.enemies:
		if not is_instance_valid(e):
			continue
		if e == self:
			continue
		var diff: Vector2 = global_position - e.global_position
		var min_d: float = radius + e.radius + 4.0
		var d := diff.length()
		if d < min_d and d > 0.01:
			push += diff / d * (min_d - d) * 6.0
	_sep_cache = push
	return push


func _can_see(to: Vector2) -> bool:
	var q := PhysicsRayQueryParameters2D.create(global_position, to, 1)
	return get_world_2d().direct_space_state.intersect_ray(q).is_empty()


## Выстрел врага. Вид и свойства пули зависят от сектора:
##   1 — оранжевые шары; 2 — кислотные (замедляют); 3 — пурпурные ромбы с лёгким наведением.
func _shoot(dir: Vector2, spd: float, col := Color(0, 0, 0, 0), dmg := 1.0) -> Bullet:
	var sector := ((Global.floor_num - 1) % 3) + 1
	var b := Bullet.new()
	var c := col
	match sector:
		1:
			if c.a == 0.0:
				c = Color(1.0, 0.55, 0.2)
		2:
			if c.a == 0.0:
				c = Color(0.45, 1.0, 0.3)
			b.effect = "slow"
			b.effect_time = 1.2
		3:
			if c.a == 0.0:
				c = Color(1.0, 0.3, 0.8)
			b.shape = "diamond"
			if kind != "boss":
				b.seek = 0.9
	b.setup(global_position + dir * (radius + 4.0), dir * spd * Global.diff("bullet"), dmg, c, 6.0, false)
	if room != null and room.event == "mirror":
		b.bounces = 1   # событие «Зеркало»
	Global.game.entities.add_child(b)
	return b


func take_damage(amount: float, dir := Vector2.ZERO) -> void:
	if dead:
		return
	if burrowed:
		return
	if elite and elite_trait == "armored":
		amount *= 0.5
	if eshield > 0.0:
		var absorbed := minf(eshield, amount)
		eshield -= absorbed
		amount -= absorbed
		if eshield <= 0.0:
			FX.burst(global_position, Color(0.3, 1.0, 0.5), 10, 180.0, 0.3)
		if amount <= 0.0:
			_flash = 0.5
			return
	hp -= amount
	_flash = 1.0
	_pop = 1.0
	_knock += dir * 220.0 * knockback_scale
	FX.damage_number(global_position + Vector2(0, -radius), amount)
	Sfx.play("hit", 0.2)
	if hp <= 0.0:
		_die()


func _die() -> void:
	if dead:
		return
	dead = true
	remove_from_group("enemies")
	FX.burst(global_position, color, 22, 300.0, 0.55, 4.0)
	FX.flash(global_position, color, radius * 6.0, 0.3)
	FX.ring(global_position, radius * 3.0, color, 0.3)
	FX.shockwave(global_position, 0.35)
	FX.scorch(global_position, color, radius * 1.4)
	FX.shake(4.0)
	if elite:
		FX.hitstop(0.04)   # стоп-кадр только для элиты — частые паузы ощущаются как лаги
	Sfx.play("die")
	Global.add_kill(score_value * Global.floor_num, global_position)
	Global.stat_kill(kind)
	var p := _player()
	if p != null:
		p.add_ult(14.0 if kind != "boss" else 0.0)
		if p.perk("vampire") > 0 and Global.kills % 8 == 0:
			p.heal(1)
		if p.perk("parasite") > 0 and randf() < 0.15:
			p.heal(1)
	_drop()
	if elite and elite_trait == "splitter" and room != null:
		for i in 2:
			room.summon("bug", global_position + Vector2.from_angle(i * PI) * 30.0)
	died.emit(self)
	queue_free()


## Выпадение предметов: пакет энергии или патч здоровья.
func _drop() -> void:
	# Фрагменты данных (валюта магазина): за элиту больше
	for i in (3 if elite else 1) + randi() % 2:
		_spawn_pickup("data", 1 + score_value / 25)
	var r := randf()
	if r < 0.4:
		_spawn_pickup("energy", randi_range(8, 14))
	elif r < 0.4 + 0.06 * Global.diff("heal"):
		_spawn_pickup("health", 1)


func _spawn_pickup(pickup_kind: String, value: int) -> void:
	var p := Pickup.new()
	p.kind = pickup_kind
	p.value = value
	p.position = global_position + Vector2(randf_range(-14, 14), randf_range(-14, 14))
	# Добавляем отложенно: сейчас может идти обработка физики
	Global.game.entities.call_deferred("add_child", p)


# ---------- Отрисовка ----------
func _draw() -> void:
	var col := color.lerp(Color.WHITE, _flash)
	if _freeze_t > 0.0:
		col = col.lerp(Color(0.6, 0.9, 1.0), 0.6)
	elif _burn_t > 0.0:
		col = col.lerp(Color(1.0, 0.55, 0.1), 0.4)
	_glow.modulate = Color(col, 0.45 + 0.35 * _flash)

	# Тень
	draw_set_transform(Vector2(0, radius * 0.9), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, radius * 1.05, Color(0, 0, 0, 0.45))
	# «Сплющивание» при попадании
	var squash := Vector2(1.0 + _pop * 0.25, 1.0 - _pop * 0.2)
	draw_set_transform(Vector2.ZERO, 0.0, squash)

	var dark := color.darkened(0.85)
	# Аура элиты и щит шифровальщика
	if elite:
		var a := _t * 2.0
		draw_arc(Vector2.ZERO, radius * 1.6, a, a + PI * 0.8, 16, Color(1.0, 0.85, 0.3, 0.9), 3.0, true)
		draw_arc(Vector2.ZERO, radius * 1.6, a + PI, a + PI * 1.8, 16, Color(1.0, 0.85, 0.3, 0.9), 3.0, true)
	if eshield > 0.0:
		var pts := PackedVector2Array()
		for i in 7:
			pts.append(Vector2.from_angle(i * TAU / 6.0 + _t) * radius * 1.35)
		draw_polyline(pts, Color(0.3, 1.0, 0.5, 0.8), 2.5, true)
	match kind:
		"bug":
			_draw_bug(col, dark)
		"trojan":
			_draw_trojan(col, dark)
		"worm":
			_draw_worm(col, dark)
		"glitch":
			_draw_glitch(col)
		"keylogger":
			# корпус-«клавиша» и лазерный прицел
			draw_rect(Rect2(-radius, -radius * 0.7, radius * 2, radius * 1.4), dark)
			draw_rect(Rect2(-radius, -radius * 0.7, radius * 2, radius * 1.4), col, false, 2.5)
			draw_rect(Rect2(-radius * 0.5, -radius * 0.25, radius, radius * 0.5), Color(col, 0.7))
			if _shoot_t < 0.9 and _shoot_t > 0.0:
				var locked := _shoot_t <= 0.25
				draw_line(Vector2.ZERO, _aim_lock * 900.0, Color(1, 0.1, 0.1, 0.9 if locked else 0.35), 3.0 if locked else 1.5)
		"rootkit":
			if burrowed:
				# под землёй: только бугор и трещины
				draw_arc(Vector2.ZERO, radius * 1.2, 0, TAU, 16, Color(col, 0.35), 2.0, true)
				for i in 4:
					var a := i * TAU / 4.0 + _t
					draw_line(Vector2.from_angle(a) * 6.0, Vector2.from_angle(a + 0.3) * radius * 1.3, Color(col, 0.4), 1.5)
			else:
				var pts := PackedVector2Array()
				for i in 5:
					pts.append(Vector2.from_angle(-PI / 2 + i * TAU / 5.0) * radius)
				draw_colored_polygon(pts, dark)
				pts.append(pts[0])
				draw_polyline(pts, col, 2.5, true)
				draw_circle(Vector2.ZERO, 4.0, col)
		"bot":
			draw_circle(Vector2.ZERO, radius, dark)
			draw_arc(Vector2.ZERO, radius, 0, TAU, 12, col, 2.0, true)
			draw_circle(Vector2.ZERO, 2.5, Color.WHITE)
		"ransomware":
			# сундук с замком
			draw_rect(Rect2(-radius, -radius * 0.4, radius * 2, radius * 1.3), dark)
			draw_rect(Rect2(-radius, -radius * 0.4, radius * 2, radius * 1.3), col, false, 2.5)
			draw_arc(Vector2(0, -radius * 0.4), radius * 0.55, PI, TAU, 12, col, 3.0, true)
			draw_circle(Vector2(0, radius * 0.2), 4.0, Color.WHITE)
			draw_line(Vector2(0, radius * 0.2), Vector2(0, radius * 0.6), Color.WHITE, 2.0)
		"turret":
			var p := _player()
			var aim := Vector2.RIGHT
			if p != null:
				aim = (p.global_position - global_position).normalized()
			var hex := PackedVector2Array()
			for i in 7:
				hex.append(Vector2.from_angle(i * TAU / 6.0) * radius)
			draw_colored_polygon(hex, dark)
			draw_polyline(hex, col, 2.5, true)
			draw_line(Vector2.ZERO, aim * radius * 1.4, col, 6.0)
			draw_circle(Vector2.ZERO, 5.0, Color.WHITE)
		"phantom":
			var f := Vector2.RIGHT.rotated(_t * 0.5)
			var tri := PackedVector2Array([f * radius * 1.3, f.rotated(2.4) * radius, f.rotated(-2.4) * radius])
			draw_colored_polygon(tri, Color(col, 0.25 + 0.15 * sin(_t * 6.0)))
			tri.append(tri[0])
			draw_polyline(tri, Color(col, 0.9), 2.0, true)
			draw_circle(Vector2.ZERO, 4.0, Color.WHITE)
		"encryptor":
			draw_rect(Rect2(-radius * 0.8, -radius * 0.3, radius * 1.6, radius * 1.2), dark)
			draw_rect(Rect2(-radius * 0.8, -radius * 0.3, radius * 1.6, radius * 1.2), col, false, 2.5)
			draw_arc(Vector2(0, -radius * 0.3), radius * 0.5, PI, TAU, 12, col, 3.0, true)
			draw_circle(Vector2(0, radius * 0.2), 3.0, Color.WHITE)
		"shard":
			var pts := PackedVector2Array()
			for i in 3:
				pts.append(Vector2.from_angle(_t * 3.0 + i * TAU / 3.0) * radius * 1.2)
			draw_colored_polygon(pts, dark)
			pts.append(pts[0])
			draw_polyline(pts, col, 3.0, true)
			draw_circle(Vector2.ZERO, 5.0 + sin(_t * 10.0) * 1.5, Color.WHITE)


func _draw_bug(col: Color, dark: Color) -> void:
	var f := velocity.normalized() if velocity.length() > 1.0 else Vector2.RIGHT
	var s := f.orthogonal()
	# лапки (3 пары, перебирают)
	for i in 3:
		var off := f * (i - 1) * 6.0
		var leg := sin(_t * 20.0 + i * 2.0) * 5.0
		draw_polyline(PackedVector2Array([off + s * 5.0, off + s * 12.0 + f * leg, off + s * 17.0 + f * (leg + 3.0)]), col, 2.0, true)
		draw_polyline(PackedVector2Array([off - s * 5.0, off - s * 12.0 - f * leg, off - s * 17.0 - f * (leg - 3.0)]), col, 2.0, true)
	# тело-ромб и брюшко
	draw_circle(-f * radius * 0.7, radius * 0.6, dark)
	draw_arc(-f * radius * 0.7, radius * 0.6, 0, TAU, 20, Color(col, 0.7), 1.5, true)
	var body := PackedVector2Array([f * radius * 1.1, s * radius * 0.7, -f * radius * 0.5, -s * radius * 0.7])
	draw_colored_polygon(body, dark)
	body.append(body[0])
	draw_polyline(body, col, 2.5, true)
	# глаза
	draw_circle(f * radius * 0.5 + s * 3.5, 2.2, Color.WHITE)
	draw_circle(f * radius * 0.5 - s * 3.5, 2.2, Color.WHITE)
	# усики
	draw_line(f * radius, f * (radius + 7) + s * 5, col, 1.5, true)
	draw_line(f * radius, f * (radius + 7) - s * 5, col, 1.5, true)


func _draw_trojan(col: Color, dark: Color) -> void:
	var a := _t * 0.8
	# внешние вращающиеся скобки
	for i in 4:
		var ang := a + i * TAU / 4.0
		draw_arc(Vector2.ZERO, radius * 1.35, ang, ang + 0.7, 8, Color(col, 0.8), 2.5, true)
	# корпус-квадрат
	var pts := PackedVector2Array()
	for i in 4:
		pts.append(Vector2.from_angle(-a * 0.5 + i * TAU / 4.0 + PI / 4.0) * radius * 1.05)
	draw_colored_polygon(pts, dark)
	pts.append(pts[0])
	draw_polyline(pts, col, 2.5, true)
	# глаз следит за игроком; перед выстрелом наливается светом
	var look := Vector2.ZERO
	var p := _player()
	if p != null:
		look = (p.global_position - global_position).normalized() * 4.0
	var charge := clampf(1.0 - _shoot_t / 0.5, 0.0, 1.0)
	draw_circle(Vector2.ZERO, 7.5, Color(col, 0.35 + 0.5 * charge))
	draw_circle(Vector2.ZERO, 6.0, Color(1, 1, 1).lerp(col, 0.3))
	draw_circle(look, 3.0, Color(0.1, 0.02, 0.0))
	if charge > 0.0:
		draw_arc(Vector2.ZERO, 10.0 + 6.0 * (1.0 - charge), 0, TAU, 20, Color(col, charge), 2.0, true)


func _draw_worm(col: Color, dark: Color) -> void:
	# сегменты хвоста по истории позиций
	var n := _trail.size()
	for i in range(n - 1, 0, -2):
		var local := (_trail[i] - global_position).rotated(-rotation)
		var k := float(i) / n
		var r := radius * (1.0 - k * 0.55)
		draw_circle(local, r, dark)
		draw_arc(local, r, 0, TAU, 20, Color(col, 0.9 - k * 0.6), 2.0, true)
	# голова
	draw_circle(Vector2.ZERO, radius, dark)
	draw_arc(Vector2.ZERO, radius, 0, TAU, 32, col, 3.0, true)
	var ring := 1.0 - clampf(_shoot_t / 0.6, 0.0, 1.0)
	draw_circle(Vector2.ZERO, radius * (0.3 + 0.2 * ring), col)
	for i in 6:
		var a := _t * 2.0 + i * TAU / 6.0
		draw_circle(Vector2.from_angle(a) * radius * 0.65, 2.0, Color(col, 0.8))


func _draw_glitch(col: Color) -> void:
	var size := radius * (1.7 if _arming else 1.0) * (1.0 + 0.1 * sin(_t * 30.0))
	var c := col
	if _arming and int(_t * 20.0) % 2 == 0:
		c = Color.WHITE
	var half := Vector2(size, size) * 0.5
	# RGB-расслоение
	var jitter := Vector2(randf_range(-3, 3), randf_range(-2, 2))
	draw_rect(Rect2(-half + jitter + Vector2(-3, 0), half * 2), Color(1, 0.1, 0.3, 0.45), false, 2.0)
	draw_rect(Rect2(-half - jitter + Vector2(3, 0), half * 2), Color(0.1, 0.9, 1, 0.45), false, 2.0)
	draw_rect(Rect2(-half * 0.8, half * 1.6), Color(c, 0.9))
	# «битые пиксели»
	for i in 3:
		var p := Vector2(randf_range(-size, size), randf_range(-size, size)) * 0.6
		draw_rect(Rect2(p, Vector2(3, 3)), Color.WHITE)
	if _arming:
		var k := 1.0 - _arm_t / 0.55
		draw_arc(Vector2.ZERO, 90.0 * k, 0, TAU, 48, Color(1, 0.3, 0.2, 0.6), 3.0, true)
		draw_arc(Vector2.ZERO, 90.0, 0, TAU, 48, Color(1, 0.3, 0.2, 0.25), 2.0, true)
