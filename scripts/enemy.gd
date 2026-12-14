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
var _aim_len := 400.0
var _trail_t := 0.0
var event_boost := 1.0         # событие «Перегрузка»: быстрее и чаще стреляют
var _burn_t := 0.0             # статусы от оружия игрока
var _burn_tick := 0.0
var _freeze_t := 0.0
var _face := Vector2.RIGHT     # куда «смотрит» модель (плавно)
const VIS := 1.3               # масштаб отрисовки модели относительно хитбокса
var _fire_anim := 0.0          # анимация выстрела (пасть/крышка/отдача)
var _wind := 0.0               # подготовка атаки (видимое предупреждение)
var _lunge_t := 0.0            # баг: рывок-укус
var _lunge_dir := Vector2.ZERO
var _fire_side := 1.0          # турель: какой ствол стреляет
var _keys := 0                 # шифровальщик: ключи на орбите
var _burst_left := 0           # турель: сколько выстрелов осталось в очереди
var _burst_t := 0.0
var _key_t := 0.0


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
	# Куда смотрит модель: на игрока, если он есть, иначе по движению
	var look_dir := velocity
	if player != null:
		look_dir = player.global_position - global_position
	if look_dir.length() > 1.0:
		_face = _face.lerp(look_dir.normalized(), minf(1.0, delta * 8.0)).normalized()
	_fire_anim = maxf(0.0, _fire_anim - delta * 4.0)

	# Урон касанием
	_contact(player)
	if Global.game.on_screen(global_position):
		queue_redraw()


func _contact(player: Player) -> void:
	if player != null and contact_damage > 0 and not dead and not burrowed:
		if global_position.distance_to(player.global_position) < radius + Player.RADIUS - 2.0:
			player.take_damage(contact_damage, (player.global_position - global_position).normalized())


## «Мозг» врага: возвращает желаемую скорость. Это простой конечный автомат по типу врага.
## «Мозг» врага: возвращает желаемую скорость. У каждого вируса свой цикл атаки:
## подготовка (_wind — видимая анимация-предупреждение) → атака → перезарядка (_shoot_t).
func _ai(delta: float, player: Player) -> Vector2:
	var to_p := player.global_position - global_position
	var dist := to_p.length()
	var dir := to_p / maxf(dist, 0.001)
	_shoot_t -= delta
	match kind:
		"bug":
			# Прыжок-укус: приседает (дрожит, жвала краснеют) → рывок к игроку
			if _lunge_t > 0.0:
				_lunge_t -= delta
				return _lunge_dir * 520.0
			if _wind > 0.0:
				_wind -= delta
				if _wind <= 0.0:
					_lunge_t = 0.3
					_lunge_dir = dir
					_shoot_t = 1.8
					Sfx.play("dash", 0.3)
				return Vector2.ZERO
			if dist < 190.0 and _shoot_t <= 0.0 and _can_see(player.global_position):
				_wind = 0.45
				return Vector2.ZERO
			return (dir + dir.orthogonal() * sin(_t * 6.0) * 0.5).normalized() * speed

		"trojan":
			# Пушечное ядро: конь вскидывает голову, ствол раскаляется → ядро, разлетающееся шрапнелью
			if _shoot_t <= 0.55 and _shoot_t > 0.0:
				_wind = _shoot_t
				return Vector2.ZERO
			if _shoot_t <= 0.0:
				_wind = 0.0
				if _can_see(player.global_position):
					var b := _shoot(dir, 230.0, Color(1.0, 0.55, 0.2), 2.0)
					b.shape = "cannon"
					b.radius = 9.0
					b.shrapnel = 6 if Global.floor_num < 2 else 8
					b.life = 1.5
					Sfx.play("rocket")
					FX.shake(2.0)
				_shoot_t = 2.6
			if dist < 230.0:
				return -dir * speed
			elif dist > 400.0:
				return dir * speed
			return dir.orthogonal() * _strafe * speed * 0.7

		"worm":
			# Кислотный плевок по дуге: раздувается → капля летит туда, где будет игрок → лужа
			if ((Global.floor_num - 1) % 3) + 1 == 2:
				_trail_t -= delta
				if _trail_t <= 0.0:
					_trail_t = 0.7
					var pool := Hazards.AcidPool.new()
					pool.radius = 24.0
					pool.lifetime = 3.5
					pool.position = global_position
					Global.game.entities.call_deferred("add_child", pool)
			if _shoot_t <= 0.6 and _shoot_t > 0.0:
				_wind = _shoot_t
				return dir * speed * 0.2
			if _shoot_t <= 0.0:
				_wind = 0.0
				_shoot_t = 2.6
				var b := _shoot(dir, 0.0, Color(0.5, 1.0, 0.3), 1.0)
				b.shape = "glob"
				b.lob = true
				b.radius = 7.0
				b.lob_from = global_position
				b.lob_to = player.global_position + player.velocity * 0.5
				b.lob_time = 0.9
				b.life = 5.0
				Sfx.play("enemy_shoot", 0.3)
			return dir * speed

		"shard":
			if _shoot_t <= 0.0 and _can_see(player.global_position):
				_shoot_t = 1.3
				for a: float in [-10.0, 10.0]:
					var b := _shoot(dir.rotated(deg_to_rad(a)), 280.0, Color(1.0, 0.3, 0.5))
					b.shape = "spike"
				Sfx.play("enemy_shoot")
			var want := 240.0
			return (dir.orthogonal() * _strafe + dir * clampf((dist - want) / 100.0, -1.0, 1.0)).normalized() * speed

		"keylogger":
			# Снайпер: лазерный прицел следит → фиксируется → быстрый трассер
			if _shoot_t < 0.9:
				if _shoot_t > 0.25:
					_aim_lock = dir
					var q := PhysicsRayQueryParameters2D.create(global_position, global_position + dir * 900.0, 1)
					var hit := get_world_2d().direct_space_state.intersect_ray(q)
					_aim_len = 900.0 if hit.is_empty() else global_position.distance_to(hit["position"])
				if _shoot_t <= 0.0:
					_shoot_t = 2.8
					var b := _shoot(_aim_lock, 780.0, Color(1.0, 0.3, 0.2), 2.0)
					b.shape = "tracer"
					b.radius = 4.0
					Sfx.play("laser", 0.1)
				return Vector2.ZERO
			if dist < 300.0:
				return -dir * speed
			elif dist > 460.0:
				return dir * speed
			return dir.orthogonal() * _strafe * speed

		"rootkit":
			# На поверхности — веер свёрл; под землёй ползёт к игроку; при выходе — кольцо шипов
			_phase_t -= delta
			if not burrowed:
				if _shoot_t <= 0.0 and _can_see(player.global_position):
					_shoot_t = 1.4
					for a: float in [-18.0, 0.0, 18.0]:
						var b := _shoot(dir.rotated(deg_to_rad(a)), 230.0, Color(0.35, 1.0, 0.45))
						b.shape = "drill"
						b.radius = 6.0
					Sfx.play("enemy_shoot")
				if _phase_t <= 0.0:
					burrowed = true
					_phase_t = 2.2
					FX.burst(global_position, color, 12, 160.0, 0.3)
				return dir.orthogonal() * _strafe * speed * 0.3
			if _phase_t <= 0.0:
				burrowed = false
				_phase_t = 2.8
				_shoot_t = 0.8
				FX.ring(global_position, 70.0, color, 0.35)
				FX.shake(4.0)
				for i in 8:
					var b := _shoot(Vector2.from_angle(i * TAU / 8.0), 260.0, Color(0.35, 1.0, 0.45))
					b.shape = "spike"
				if dist < 70.0:
					player.take_damage(1, dir)
				return Vector2.ZERO
			_wind = 0.5 if _phase_t < 0.5 else 0.0   # перед выходом земля дрожит
			return dir * speed * (0.3 if _phase_t < 0.5 else 1.0)

		"bot":
			# Бот: стая камикадзе, бьёт касанием
			return (dir + Vector2.from_angle(_t * 4.0 + get_instance_id()) * 0.6).normalized() * speed

		"ransomware":
			# Крышка распахивается → самонаводящийся «замок», шифрует оружие
			if _shoot_t <= 0.5 and _shoot_t > 0.0:
				_wind = _shoot_t
				_fire_anim = maxf(_fire_anim, 1.0 - _shoot_t / 0.5)
				return Vector2.ZERO
			if _shoot_t <= 0.0:
				_wind = 0.0
				_shoot_t = 2.6
				if _can_see(player.global_position):
					var b := _shoot(dir, 170.0, Color(1.0, 0.25, 0.45))
					b.shape = "lock"
					b.radius = 9.0
					b.seek = 1.3
					b.life = 3.0
					b.effect = "lock"
					b.effect_time = 3.0
					Sfx.play("door", 0.2)
			return dir.orthogonal() * _strafe * speed + (dir * speed * 0.5 if dist > 350.0 else Vector2.ZERO)

		"turret":
			# Стволы раскручиваются → очередь из 4 трассеров поочерёдно из двух стволов
			if _shoot_t <= 0.4 and _shoot_t > 0.0:
				_wind = _shoot_t
			if _shoot_t <= 0.0:
				_wind = 0.0
				_shoot_t = 2.4
				if _can_see(player.global_position):
					_burst_left = 4
					_burst_t = 0.0
					Sfx.play("smg")
			# очередь: 4 трассера с интервалом 0.12 с (внутренний счётчик вместо таймеров)
			if _burst_left > 0:
				_burst_t -= delta
				if _burst_t <= 0.0:
					_burst_t = 0.12
					_burst_left -= 1
					_fire_side = -_fire_side
					var b := _shoot(dir, 360.0, Color(1.0, 0.9, 0.3))
					b.shape = "tracer"
					b.radius = 3.5
					b.position += dir.orthogonal() * _fire_side * radius * 0.35
			return Vector2.ZERO

		"phantom":
			# Телепорт к игроку → «крик»: веер волнистых пуль
			_tele_t -= delta
			if _wind > 0.0:
				_wind -= delta
				if _wind <= 0.0:
					var aim := (player.global_position - global_position).normalized()
					for a: float in [-30.0, -15.0, 0.0, 15.0, 30.0]:
						var b := _shoot(aim.rotated(deg_to_rad(a)), 170.0, Color(0.6, 0.9, 1.0))
						b.shape = "wave"
						b.wobble = 14.0
						b.life = 2.2
					Sfx.play("enemy_shoot", 0.3)
				return Vector2.ZERO
			if _tele_t <= 0.0:
				_tele_t = randf_range(2.6, 3.4)
				var target := player.global_position + Vector2.from_angle(randf() * TAU) * randf_range(180.0, 250.0)
				if room != null:
					target = target.clamp(room.rect.position + Vector2(40, 40), room.rect.end - Vector2(40, 40))
				FX.burst(global_position, color, 12, 160.0, 0.3)
				global_position = target
				reset_physics_interpolation()
				FX.burst(global_position, color, 12, 160.0, 0.3)
				FX.flash(global_position, color, 60.0, 0.2)
				Sfx.play("dash", 0.2)
				_wind = 0.35
			return dir.orthogonal() * _strafe * speed * 0.6

		"encryptor":
			# Щиты союзникам раз в 5 с; ключи-руны: 3 на орбите → метает по одному
			_tele_t -= delta
			if _tele_t <= 0.0:
				_tele_t = 5.0
				for e in Global.game.enemies:
					if is_instance_valid(e) and e != self and e.global_position.distance_to(global_position) < 260.0:
						e.eshield = 12.0
						FX.flash(e.global_position, Color(0.3, 1.0, 0.5), 50.0, 0.3)
				FX.ring(global_position, 260.0, Color(0.3, 1.0, 0.5), 0.5)
				Sfx.play("pickup", 0.1)
			if _keys > 0:
				_key_t -= delta
				if _key_t <= 0.0:
					_key_t = 0.28
					_keys -= 1
					var b := _shoot(dir, 250.0, Color(0.4, 1.0, 0.5))
					b.shape = "key"
					b.radius = 6.0
					b.seek = 0.9
					b.life = 2.5
					Sfx.play("ui", 0.3)
			elif _shoot_t <= 0.0 and _can_see(player.global_position):
				_shoot_t = 3.4
				_keys = 3
				_key_t = 0.9
				_wind = 0.9
			if _wind > 0.0:
				_wind -= delta
			if dist < 300.0:
				return -dir * speed
			return dir.orthogonal() * _strafe * speed * 0.5

		"glitch":
			# Рывками телепортируется к игроку (цветные «призраки»), вплотную — взрыв осколками
			if _arming:
				_arm_t -= delta
				if _arm_t <= 0.0:
					_glitch_explode(player)
				return Vector2.ZERO
			if dist < 60.0:
				_arming = true
				_arm_t = 0.55
				return Vector2.ZERO
			_tele_t -= delta
			if _tele_t <= 0.0 and dist > 130.0:
				_tele_t = 1.1
				FX.burst(global_position, Color(1.0, 0.2, 0.4), 6, 90.0, 0.25, 3.0)
				FX.burst(global_position, Color(0.2, 0.9, 1.0), 6, 90.0, 0.25, 3.0)
				# рывок только если по пути нет стены
				var q := PhysicsRayQueryParameters2D.create(global_position, global_position + dir * 90.0, 1)
				if get_world_2d().direct_space_state.intersect_ray(q).is_empty():
					global_position += dir * 70.0
					reset_physics_interpolation()
			var jitter := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 0.6
			return (dir + jitter).normalized() * speed
	return Vector2.ZERO


func _glitch_explode(player: Player) -> void:
	if player.global_position.distance_to(global_position) < 90.0:
		player.take_damage(2, (player.global_position - global_position).normalized())
		player.add_debuff("noise", 3.0)
	FX.ring(global_position, 90.0, color)
	FX.shockwave(global_position, 1.0)
	for i in 8:
		var b := _shoot(Vector2.from_angle(i * TAU / 8.0), 220.0, [Color(1, 0.2, 0.4), Color(0.2, 0.9, 1.0)][i % 2])
		b.shape = "square"
		b.radius = 4.0
		b.life = 0.7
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
	_fire_anim = 1.0
	var sector := ((Global.floor_num - 1) % 3) + 1
	var b := Bullet.new()
	var c := col
	if col.a == 0.0:
		_apply_sector_style(b, sector)
		c = b.color
	b.setup(global_position + dir * (radius + 4.0), dir * spd * Global.diff("bullet"), dmg, c, 6.0, false)
	if room != null and room.event == "mirror":
		b.bounces = 1   # событие «Зеркало»
	# Добавляем отложенно: вызывающий код ещё настроит форму, дугу, шрапнель и т.п.
	Global.game.entities.add_child.call_deferred(b)
	return b


## Стиль «обычных» пуль по сектору (для врагов без собственного снаряда, например босса).
func _apply_sector_style(b: Bullet, sector: int) -> void:
	match sector:
		1:
			b.color = Color(1.0, 0.55, 0.2)
		2:
			b.color = Color(0.45, 1.0, 0.3)
			b.effect = "slow"
			b.effect_time = 1.2
		_:
			b.color = Color(1.0, 0.3, 0.8)
			b.shape = "diamond"
			if kind != "boss":
				b.seek = 0.9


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
## Все модели рисуются кодом в одном стиле: тёмная заливка тела, более светлая «верхняя»
## половина (объём), неоновый контур, блики и светящиеся глаза. У каждого вируса — свой
## узнаваемый силуэт и анимации (лапы, колёса, пасть, крышка, винт, сверло).
func _draw() -> void:
	var col := color.lerp(Color.WHITE, _flash)
	if _freeze_t > 0.0:
		col = col.lerp(Color(0.6, 0.9, 1.0), 0.6)
	elif _burn_t > 0.0:
		col = col.lerp(Color(1.0, 0.55, 0.1), 0.4)
	_glow.modulate = Color(col, 0.45 + 0.35 * _flash)

	# Тень
	if kind != "phantom":
		draw_set_transform(Vector2(0, radius * 0.95), 0.0, Vector2(1.0, 0.38))
		draw_circle(Vector2.ZERO, radius * 1.05, Color(0, 0, 0, 0.45))
	# Модель рисуется крупнее хитбокса (VIS), чтобы были видны детали
	var squash := Vector2(1.0 + _pop * 0.25, 1.0 - _pop * 0.2) * VIS
	# Подготовка атаки: модель дрожит (баг приседает и трясётся)
	var shake := Vector2.ZERO
	if _wind > 0.0 and kind in ["bug", "rootkit", "trojan"]:
		shake = Vector2(randf_range(-2, 2), randf_range(-2, 2))
		if kind == "bug":
			squash *= Vector2(1.15, 0.85)
	draw_set_transform(shake, 0.0, squash)

	var dark := color.darkened(0.82)
	var mid := color.darkened(0.55)
	if elite:
		var a := _t * 2.0
		for i in 3:
			draw_arc(Vector2.ZERO, radius * 1.65, a + i * TAU / 3.0, a + i * TAU / 3.0 + 1.3, 14, Color(1.0, 0.85, 0.3, 0.9), 3.0, true)
		# корона элиты: основание и три зубца (без самопересечений)
		var cy := -radius * 1.75
		draw_rect(Rect2(-7, cy, 14, 4), Color(1.0, 0.85, 0.3))
		for zx: float in [-5.0, 0.0, 5.0]:
			draw_colored_polygon(PackedVector2Array([Vector2(zx - 2.5, cy), Vector2(zx, cy - 6.0), Vector2(zx + 2.5, cy)]), Color(1.0, 0.85, 0.3))
	if eshield > 0.0:
		var pts := PackedVector2Array()
		for i in 6:
			pts.append(Vector2.from_angle(i * TAU / 6.0 + _t) * radius * 1.4)
		draw_colored_polygon(pts, Color(0.3, 1.0, 0.5, 0.1))
		pts.append(pts[0])
		draw_polyline(pts, Color(0.3, 1.0, 0.5, 0.85), 2.5, true)

	match kind:
		"bug": _m_bug(col, dark, mid)
		"trojan": _m_trojan(col, dark, mid)
		"worm": _m_worm(col, dark, mid)
		"glitch": _m_glitch(col, dark)
		"keylogger": _m_keylogger(col, dark, mid)
		"rootkit": _m_rootkit(col, dark, mid)
		"bot": _m_bot(col, dark)
		"ransomware": _m_ransom(col, dark, mid)
		"turret": _m_turret(col, dark, mid)
		"phantom": _m_phantom(col)
		"encryptor": _m_encryptor(col, dark, mid)
		"shard": _m_shard(col, dark)
	# Кольцо-предупреждение: сжимается к моменту атаки
	if _wind > 0.0 and kind != "glitch" and not burrowed:
		var k := clampf(_wind / 0.6, 0.0, 1.0)
		draw_arc(Vector2.ZERO, radius * (1.3 + k), 0, TAU, 28, Color(1.0, 0.3, 0.2, 0.75 * (1.0 - k) + 0.2), 2.5, true)
	elif burrowed and _wind > 0.0:
		draw_circle(Vector2.ZERO, radius * (1.0 + 0.3 * sin(_t * 30.0)), Color(color, 0.25))


# ---------- Помощники ----------
func _poly(pts: PackedVector2Array, fill: Color, line: Color, w := 2.5) -> void:
	draw_colored_polygon(pts, fill)
	var closed := pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, line, w, true)


## Объёмный шар: тёмная основа, светлая шапка, блик, контур.
func _orb(c: Vector2, r: float, base: Color, line: Color) -> void:
	draw_circle(c, r, base)
	draw_circle(c + Vector2(-r * 0.15, -r * 0.2), r * 0.7, base.lightened(0.12))
	draw_circle(c + Vector2(-r * 0.35, -r * 0.4), r * 0.22, Color(1, 1, 1, 0.25))
	draw_arc(c, r, 0, TAU, 28, line, 2.0, true)


## Светящийся глаз со зрачком, который смотрит на игрока.
func _eye(c: Vector2, r: float, iris: Color, look := 0.35) -> void:
	draw_circle(c, r * 1.35, Color(iris, 0.25))
	draw_circle(c, r, Color(0.95, 0.95, 1.0))
	draw_circle(c + _face * r * look, r * 0.55, iris)
	draw_circle(c + _face * r * look, r * 0.25, Color.BLACK)
	draw_circle(c + Vector2(-r * 0.3, -r * 0.35), r * 0.2, Color(1, 1, 1, 0.9))


func _rot(v: Vector2) -> Vector2:
	return v.rotated(_face.angle())


# ---------- Модели ----------
## Баг — жук-скарабей: надкрылья со швом, голова с жвалами, 6 суставчатых лап, усики.
func _m_bug(col: Color, dark: Color, mid: Color) -> void:
	var r := radius
	var moving := velocity.length() > 10.0
	for side: float in [-1.0, 1.0]:
		for i in 3:
			var ph := _t * 18.0 + i * 2.1 + (PI if side > 0 else 0.0)
			var swing := sin(ph) * 0.35 if moving else 0.0
			var hip := _rot(Vector2((i - 1) * r * 0.45, side * r * 0.45))
			var knee := hip + _rot(Vector2.from_angle(side * (1.2 + swing) + (i - 1) * 0.35) * r * 0.6)
			var foot := knee + _rot(Vector2.from_angle(side * (1.9 + swing * 0.5) + (i - 1) * 0.5) * r * 0.55)
			draw_polyline(PackedVector2Array([hip, knee, foot]), col.darkened(0.2), 2.0, true)
			draw_circle(knee, 1.6, col)
	# брюшко и надкрылья
	_orb(_rot(Vector2(-r * 0.25, 0)), r * 0.85, dark, col)
	for side: float in [-1.0, 1.0]:
		var wing := PackedVector2Array([_rot(Vector2(r * 0.25, 0)), _rot(Vector2(r * 0.1, side * r * 0.8)), _rot(Vector2(-r * 0.9, side * r * 0.6)), _rot(Vector2(-r * 1.05, 0))])
		_poly(wing, mid, col, 2.0)
	draw_line(_rot(Vector2(r * 0.25, 0)), _rot(Vector2(-r * 1.05, 0)), Color(col, 0.9), 1.5)
	# узор-микросхема на спине
	for side: float in [-1.0, 1.0]:
		draw_polyline(PackedVector2Array([_rot(Vector2(-r * 0.2, side * r * 0.2)), _rot(Vector2(-r * 0.5, side * r * 0.35)), _rot(Vector2(-r * 0.75, side * r * 0.3))]), Color(col, 0.55), 1.0)
	# голова, жвала, усики, глаза
	var head := _rot(Vector2(r * 0.55, 0))
	_orb(head, r * 0.42, dark, col)
	var bite := 0.25 + 0.2 * sin(_t * 12.0)
	for side: float in [-1.0, 1.0]:
		draw_polyline(PackedVector2Array([head + _rot(Vector2(r * 0.3, side * r * 0.2)), head + _rot(Vector2(r * 0.65, side * r * (bite + (0.3 if _wind > 0.0 else 0.0)))), head + _rot(Vector2(r * 0.8, side * r * 0.05))]), Color(1.0, 0.2, 0.1) if _wind > 0.0 else col, 2.0, true)
		draw_polyline(PackedVector2Array([head + _rot(Vector2(r * 0.1, side * r * 0.25)), head + _rot(Vector2(r * 0.6, side * r * 0.8)), head + _rot(Vector2(r * 1.0, side * r * (0.7 + 0.1 * sin(_t * 5.0 + side))))]), Color(col, 0.8), 1.2, true)
		draw_circle(head + _rot(Vector2(r * 0.15, side * r * 0.2)), 2.2, Color(1.0, 0.95, 0.4))


## Троян — «троянский конь»: корпус-ящик на колёсах, голова коня с пушкой во рту.
func _m_trojan(col: Color, dark: Color, mid: Color) -> void:
	var r := radius
	var fx := 1.0 if _face.x >= 0.0 else -1.0   # смотрит влево или вправо
	var roll := _t * 6.0 * (velocity.length() / maxf(speed, 1.0))
	# колёса
	for wx: float in [-0.6, 0.6]:
		var wc := Vector2(wx * r, r * 0.65)
		draw_circle(wc, r * 0.32, dark)
		draw_arc(wc, r * 0.32, 0, TAU, 16, col, 2.0, true)
		for k in 3:
			var a := roll + k * TAU / 3.0
			draw_line(wc, wc + Vector2.from_angle(a) * r * 0.3, Color(col, 0.7), 1.5)
	# корпус — доски
	var body := Rect2(-r * 0.95, -r * 0.2, r * 1.9, r * 0.8)
	draw_rect(body, mid)
	for i in 3:
		draw_line(Vector2(body.position.x, body.position.y + 8 + i * 8), Vector2(body.end.x, body.position.y + 8 + i * 8), Color(dark, 0.9), 1.5)
	draw_rect(body, col, false, 2.0)
	# шея и голова коня (перед выстрелом конь вскидывает голову)
	var rear := Vector2(-fx * _wind * 6.0, -_wind * 16.0)
	var neck := PackedVector2Array([Vector2(fx * r * 0.35, -r * 0.2), Vector2(fx * r * 0.75, -r * 1.05) + rear, Vector2(fx * r * 1.05, -r * 0.95) + rear, Vector2(fx * r * 0.8, -r * 0.2)])
	_poly(neck, mid, col, 2.0)
	var head := PackedVector2Array([Vector2(fx * r * 0.7, -r * 1.25) + rear, Vector2(fx * r * 1.5, -r * 0.95) + rear, Vector2(fx * r * 1.45, -r * 0.65) + rear, Vector2(fx * r * 0.9, -r * 0.75) + rear])
	_poly(head, mid, col, 2.0)
	if _wind > 0.0:
		draw_circle(Vector2(fx * r * 1.45, -r * 0.8) + rear, 6.0 + 6.0 * (1.0 - _wind / 0.55), Color(1.0, 0.5, 0.1, 0.6))
	# грива
	for i in 4:
		var mp := Vector2(fx * (r * 0.62 + i * r * 0.1), -r * (0.35 + i * 0.22))
		draw_line(mp, mp + Vector2(-fx * r * 0.3, -r * 0.08), col.lightened(0.2), 2.0)
	# ухо и глаз
	draw_colored_polygon(PackedVector2Array([Vector2(fx * r * 0.8, -r * 1.2), Vector2(fx * r * 0.85, -r * 1.55), Vector2(fx * r * 0.98, -r * 1.15)]), col)
	draw_circle(Vector2(fx * r * 1.05, -r * 1.0), 3.0, Color(1.0, 0.2, 0.1))
	draw_circle(Vector2(fx * r * 1.05, -r * 1.0), 6.0, Color(1.0, 0.2, 0.1, 0.25))
	# пушка во рту (наводится на игрока) с отдачей
	var muzzle := Vector2(fx * r * 1.45, -r * 0.8)
	var barrel_end := muzzle + _face * r * (0.7 - _fire_anim * 0.3)
	draw_line(muzzle, barrel_end, Color(0.2, 0.2, 0.25), 6.0)
	draw_line(muzzle, barrel_end, col, 2.0)
	if _fire_anim > 0.6:
		draw_circle(barrel_end, 6.0 * _fire_anim, Color(1.0, 0.8, 0.3, _fire_anim))
	# индикатор заряда выстрела
	var charge := clampf(1.0 - _shoot_t / 0.5, 0.0, 1.0)
	if charge > 0.0:
		draw_arc(barrel_end, 5.0 + 4.0 * (1.0 - charge), 0, TAU, 12, Color(col, charge), 2.0, true)


## Червь — бронированные сегменты по следу, пасть с зубами раскрывается при выстреле.
func _m_worm(col: Color, dark: Color, mid: Color) -> void:
	var n := _trail.size()
	for i in range(n - 1, 0, -2):
		var local := _trail[i] - global_position
		var k := float(i) / maxf(1.0, n)
		var r := radius * (1.0 - k * 0.5)
		_orb(local, r, dark, Color(col, 0.95 - k * 0.5))
		# пластина брони и шипы
		var prev := _trail[maxi(0, i - 1)] - global_position
		var nrm := (local - prev).orthogonal().normalized()
		draw_line(local - nrm * r * 0.7, local + nrm * r * 0.7, Color(mid, 0.9), 3.0)
		draw_line(local + nrm * r, local + nrm * (r + 5.0), Color(col, 0.7), 2.0)
		draw_line(local - nrm * r, local - nrm * (r + 5.0), Color(col, 0.7), 2.0)
	# голова
	_orb(Vector2.ZERO, radius, dark, col)
	var open := 0.25 + 0.75 * maxf(_fire_anim, 1.0 - clampf(_shoot_t / 0.6, 0.0, 1.0))
	var mouth_c := _face * radius * 0.35
	draw_circle(mouth_c, radius * 0.5 * open, Color(0.15, 0.0, 0.05))
	for i in 8:
		var a := i * TAU / 8.0 + _t
		var tp := mouth_c + Vector2.from_angle(a) * radius * 0.5 * open
		draw_colored_polygon(PackedVector2Array([tp, tp + Vector2.from_angle(a + 0.3) * 4.0, mouth_c + Vector2.from_angle(a + 0.15) * radius * 0.25 * open]), Color(1, 1, 0.9))
	for side: float in [-1.0, 1.0]:
		_eye(_rot(Vector2(-radius * 0.2, side * radius * 0.55)), 3.5, col, 0.3)


## Глитч — битый куб: лицо «ошибка» (X-глаза), RGB-расслоение, орбита пикселей.
func _m_glitch(col: Color, dark: Color) -> void:
	var size := radius * (1.7 if _arming else 1.0) * (1.0 + 0.08 * sin(_t * 30.0))
	var c := col
	if _arming and int(_t * 20.0) % 2 == 0:
		c = Color.WHITE
	var half := Vector2(size, size) * 0.5
	var j := Vector2(randf_range(-3, 3), randf_range(-2, 2))
	draw_rect(Rect2(-half + j + Vector2(-3, 0), half * 2), Color(1, 0.1, 0.3, 0.5), false, 2.0)
	draw_rect(Rect2(-half - j + Vector2(3, 0), half * 2), Color(0.1, 0.9, 1, 0.5), false, 2.0)
	draw_rect(Rect2(-half, half * 2), dark)
	draw_rect(Rect2(-half, Vector2(half.x * 2, half.y)), dark.lightened(0.1))
	draw_rect(Rect2(-half, half * 2), c, false, 2.5)
	# лицо: X-глаза и зигзаг-рот
	for ex: float in [-0.35, 0.35]:
		var e := Vector2(ex * size, -size * 0.12)
		draw_line(e + Vector2(-3, -3), e + Vector2(3, 3), c, 2.0)
		draw_line(e + Vector2(3, -3), e + Vector2(-3, 3), c, 2.0)
	draw_polyline(PackedVector2Array([Vector2(-size * 0.3, size * 0.2), Vector2(-size * 0.1, size * 0.1), Vector2(size * 0.1, size * 0.25), Vector2(size * 0.3, size * 0.12)]), c, 2.0)
	# орбита «битых пикселей»
	for i in 5:
		var a := _t * (2.0 + i * 0.3) + i * 1.3
		var p := Vector2.from_angle(a) * size * (0.9 + 0.2 * sin(_t * 5.0 + i))
		draw_rect(Rect2(p - Vector2(2.5, 2.5), Vector2(5, 5)), [Color(1, 0.2, 0.4), Color(0.2, 1, 0.9), Color.WHITE][i % 3])
	if _arming:
		var k := 1.0 - _arm_t / 0.55
		draw_arc(Vector2.ZERO, 90.0 * k, 0, TAU, 48, Color(1, 0.3, 0.2, 0.7), 3.0, true)
		draw_arc(Vector2.ZERO, 90.0, 0, TAU, 48, Color(1, 0.3, 0.2, 0.25), 2.0, true)


## Кейлоггер — паук: брюшко-клавиатура с клавишами, 8 лап, большой прицельный глаз.
func _m_keylogger(col: Color, dark: Color, mid: Color) -> void:
	var r := radius
	for side: float in [-1.0, 1.0]:
		for i in 4:
			var ph := _t * 10.0 + i * 1.4 + side
			var hip := Vector2((i - 1.5) * r * 0.35, side * r * 0.3)
			var knee := hip + Vector2((i - 1.5) * r * 0.3, side * r * (0.9 + 0.1 * sin(ph)))
			var foot := knee + Vector2((i - 1.5) * r * 0.4, side * r * 0.5)
			draw_polyline(PackedVector2Array([hip, knee, foot]), col.darkened(0.25), 2.0, true)
	# брюшко-клавиатура
	var kb := Rect2(-r * 1.1, -r * 0.55, r * 1.6, r * 1.1)
	draw_rect(kb, dark)
	for row in 3:
		for k in 4:
			var lit := sin(_t * 6.0 + row * 2.0 + k) > 0.7
			draw_rect(Rect2(kb.position + Vector2(4 + k * r * 0.38, 4 + row * r * 0.33), Vector2(r * 0.3, r * 0.25)), Color(col, 0.85) if lit else mid)
	draw_rect(kb, col, false, 2.0)
	# голова с прицельным глазом
	var head := Vector2(r * 0.75, 0)
	_orb(head, r * 0.55, dark, col)
	_eye(head + _face * 2.0, r * 0.32, Color(1.0, 0.2, 0.1), 0.45)
	if _shoot_t < 0.9 and _shoot_t > 0.0:
		var locked := _shoot_t <= 0.25
		var beam_len := _aim_len / VIS   # рисуем в масштабированных координатах модели
		draw_line(head, head + _aim_lock * beam_len, Color(1, 0.1, 0.1, 0.85 if locked else 0.18), 2.5 if locked else 1.0)
		draw_circle(head, 4.0, Color(1, 0.2, 0.1))


## Руткит — крот-бур: корпус с заклёпками, вращающееся сверло, лапы-лопаты.
func _m_rootkit(col: Color, dark: Color, mid: Color) -> void:
	var r := radius
	if burrowed:
		draw_circle(Vector2.ZERO, r * 1.2, Color(0.05, 0.1, 0.05, 0.6))
		for i in 6:
			var a := i * TAU / 6.0 + _t * 2.0
			draw_line(Vector2.from_angle(a) * 5.0, Vector2.from_angle(a + 0.4) * r * 1.4, Color(col, 0.5), 2.0)
			draw_circle(Vector2.from_angle(a + 0.2) * r * 1.2, 2.5, Color(col, 0.4))
		return
	# лапы-лопаты
	for side: float in [-1.0, 1.0]:
		var pc := _rot(Vector2(r * 0.1, side * r * 0.85))
		_poly(PackedVector2Array([pc + _rot(Vector2(-6, 0)), pc + _rot(Vector2(6, side * 6)), pc + _rot(Vector2(8, side * -4))]), mid, col, 1.5)
	# корпус
	_orb(Vector2.ZERO, r * 0.9, dark, col)
	for i in 5:
		draw_circle(_rot(Vector2.from_angle(i * TAU / 5.0) * r * 0.65), 1.8, Color(col, 0.8))
	# сверло
	var base := _rot(Vector2(r * 0.6, 0))
	var tip := _rot(Vector2(r * 1.7, 0))
	_poly(PackedVector2Array([base + _rot(Vector2(0, -r * 0.45)), tip, base + _rot(Vector2(0, r * 0.45))]), Color(0.3, 0.35, 0.4), col, 2.0)
	for i in 4:
		var k := fmod(_t * 4.0 + i * 0.25, 1.0)
		var p := base.lerp(tip, k)
		var w := r * 0.45 * (1.0 - k)
		draw_line(p + _rot(Vector2(-3, -w)), p + _rot(Vector2(3, w)), Color(1, 1, 1, 0.7), 1.5)
	_eye(_rot(Vector2(r * 0.2, -r * 0.35)), 3.0, col)
	_eye(_rot(Vector2(r * 0.2, r * 0.35)), 3.0, col)


## Бот — мини-дрон: корпус, винт, мигающий огонёк.
func _m_bot(col: Color, dark: Color) -> void:
	var r := radius
	draw_line(Vector2(-r * 1.3, -r * 0.9), Vector2(r * 1.3, -r * 0.9), Color(col, 0.7), 2.0)
	var blade := Vector2.from_angle(_t * 40.0) * r * 1.4
	draw_line(Vector2(0, -r * 0.9) - Vector2(blade.x, blade.y * 0.2), Vector2(0, -r * 0.9) + Vector2(blade.x, blade.y * 0.2), Color(1, 1, 1, 0.5), 2.0)
	_orb(Vector2.ZERO, r, dark, col)
	draw_circle(Vector2(0, r * 0.1), r * 0.35, Color(1.0, 0.2, 0.2) if int(_t * 4.0) % 2 == 0 else Color(0.4, 0.1, 0.1))


## Вымогатель — сундук-мимик: крышка открывается и показывает зубы и язык при выстреле.
func _m_ransom(col: Color, dark: Color, mid: Color) -> void:
	var r := radius
	var open := maxf(_fire_anim, 0.15 + 0.1 * sin(_t * 3.0))
	var box := Rect2(-r, -r * 0.2, r * 2, r * 1.1)
	draw_rect(box, mid)
	for i in 3:
		draw_line(Vector2(-r + i * r * 0.95 + 2, box.position.y), Vector2(-r + i * r * 0.95 + 2, box.end.y), Color(dark, 0.9), 2.0)
	draw_rect(box, col, false, 2.0)
	# пасть
	var gap := r * 0.6 * open
	draw_rect(Rect2(-r * 0.9, -r * 0.2 - gap, r * 1.8, gap), Color(0.2, 0.0, 0.05))
	for i in 6:
		var x := -r * 0.85 + i * r * 0.34
		draw_colored_polygon(PackedVector2Array([Vector2(x, -r * 0.2), Vector2(x + r * 0.17, -r * 0.2 - gap * 0.5), Vector2(x + r * 0.34, -r * 0.2)]), Color(1, 1, 0.9))
		draw_colored_polygon(PackedVector2Array([Vector2(x, -r * 0.2 - gap), Vector2(x + r * 0.17, -r * 0.2 - gap * 0.5), Vector2(x + r * 0.34, -r * 0.2 - gap)]), Color(1, 1, 0.9))
	if open > 0.4:
		draw_circle(Vector2(0, -r * 0.2 - gap * 0.3), r * 0.25, Color(1.0, 0.3, 0.5))
	# крышка
	var lid := Rect2(-r * 1.05, -r * 0.2 - gap - r * 0.5, r * 2.1, r * 0.5)
	draw_rect(lid, mid.lightened(0.1))
	draw_rect(lid, col, false, 2.0)
	# замок
	var lc := Vector2(0, lid.end.y - 2)
	draw_arc(lc + Vector2(0, -6), 6.0, PI, TAU, 10, Color(1.0, 0.85, 0.3), 2.5, true)
	draw_rect(Rect2(lc - Vector2(7, 6), Vector2(14, 11)), Color(1.0, 0.85, 0.3))
	draw_circle(lc, 2.0, Color.BLACK)
	# глаза на крышке
	for ex: float in [-0.5, 0.5]:
		_eye(Vector2(ex * r, lid.position.y + r * 0.22), 3.5, Color(1.0, 0.2, 0.3))


## Сетевая турель — бронированная база на болтах, вращающаяся голова с двумя стволами.
func _m_turret(col: Color, dark: Color, mid: Color) -> void:
	var r := radius
	var base := PackedVector2Array()
	for i in 8:
		base.append(Vector2.from_angle(i * TAU / 8.0 + PI / 8.0) * r * 1.1)
	_poly(base, dark, col, 2.5)
	for i in 8:
		draw_circle(Vector2.from_angle(i * TAU / 8.0 + PI / 8.0) * r * 0.9, 2.0, Color(col, 0.8))
	# антенна с огоньком
	draw_line(Vector2(-r * 0.7, -r * 0.7), Vector2(-r * 0.9, -r * 1.4), Color(col, 0.7), 1.5)
	draw_circle(Vector2(-r * 0.9, -r * 1.4), 2.5, Color(1, 0.3, 0.3) if int(_t * 3.0) % 2 == 0 else Color(0.4, 0.1, 0.1))
	# голова и два ствола (с отдачей)
	var recoil := _fire_anim * 6.0
	for side: float in [-1.0, 1.0]:
		var b0 := _rot(Vector2(0, side * r * 0.28))
		var b1 := _rot(Vector2(r * 1.5 - recoil, side * r * 0.28))
		draw_line(b0, b1, Color(0.15, 0.15, 0.2), 7.0)
		draw_line(b0, b1, col, 2.0)
	if _wind > 0.0:
		for side: float in [-1.0, 1.0]:
			var bc := _rot(Vector2(r * 1.2, side * r * 0.28))
			var sp := Vector2.from_angle(_t * 40.0) * 4.0
			draw_line(bc - sp, bc + sp, Color(1, 1, 0.6), 2.0)
	_orb(Vector2.ZERO, r * 0.6, mid, col)
	_eye(_face * 3.0, 3.5, Color(1.0, 0.3, 0.6), 0.4)


## Фантом — призрак: развевающийся хвост, пустые светящиеся глаза.
func _m_phantom(col: Color) -> void:
	var r := radius
	var a := 0.35 + 0.2 * sin(_t * 4.0)
	var pts := PackedVector2Array()
	for i in 13:
		var ang := PI + i * PI / 12.0
		pts.append(Vector2.from_angle(ang) * r)
	for i in 7:
		var x := r - i * r / 3.0
		var wave := sin(_t * 8.0 + i) * 4.0
		pts.append(Vector2(x, r * 0.9 + (8.0 if i % 2 == 0 else 0.0) + wave))
	draw_colored_polygon(pts, Color(col, a))
	var closed := pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, Color(col, 0.9), 2.0, true)
	for ex: float in [-0.35, 0.35]:
		draw_circle(Vector2(ex * r, -r * 0.15), r * 0.22, Color(0.02, 0.05, 0.1))
		draw_circle(Vector2(ex * r, -r * 0.15) + _face * 2.0, r * 0.08, Color.WHITE)
	if _wind > 0.0:
		draw_circle(Vector2(0, r * 0.3), r * (0.2 + 0.25 * (1.0 - _wind / 0.35)), Color(0.02, 0.05, 0.1))
		draw_arc(Vector2(0, r * 0.3), r * 0.6, 0, TAU, 16, Color(col, 0.5), 2.0, true)
	else:
		draw_arc(Vector2(0, r * 0.3), r * 0.25, 0.2, PI - 0.2, 8, Color(0.02, 0.05, 0.1), 3.0)


## Шифровальщик — парящий замок с вращающимися рунами-ключами.
func _m_encryptor(col: Color, dark: Color, mid: Color) -> void:
	var r := radius
	var bob := Vector2(0, sin(_t * 3.0) * 3.0)
	for i in 4:
		var a := _t * 1.5 + i * TAU / 4.0
		var kp := bob + Vector2.from_angle(a) * r * 1.6
		var charged := i < _keys
		draw_circle(kp, 6.0 if charged else 4.0, Color(col, 1.0 if charged else 0.5))
		draw_line(kp, kp + Vector2.from_angle(a + PI / 2) * 9.0, Color(col, 0.8), 2.0)
		draw_line(kp + Vector2.from_angle(a + PI / 2) * 6.0, kp + Vector2.from_angle(a + PI / 2) * 6.0 + Vector2.from_angle(a) * 3.0, Color(col, 0.8), 2.0)
	draw_arc(bob + Vector2(0, -r * 0.3), r * 0.55, PI, TAU, 16, col, 4.0, true)
	draw_line(bob + Vector2(-r * 0.55, -r * 0.3), bob + Vector2(-r * 0.55, 0), col, 4.0)
	draw_line(bob + Vector2(r * 0.55, -r * 0.3), bob + Vector2(r * 0.55, 0), col, 4.0)
	var body := Rect2(bob + Vector2(-r * 0.85, -r * 0.05), Vector2(r * 1.7, r * 1.15))
	draw_rect(body, mid)
	draw_rect(Rect2(body.position, Vector2(body.size.x, body.size.y * 0.45)), mid.lightened(0.12))
	draw_rect(body, col, false, 2.5)
	draw_circle(body.get_center() + Vector2(0, -2), 4.0, Color.BLACK)
	draw_line(body.get_center() + Vector2(0, 1), body.get_center() + Vector2(0, 9), Color.BLACK, 3.0)
	draw_circle(body.get_center(), r * 0.9, Color(col, 0.06 + 0.04 * sin(_t * 5.0)))


## Осколок ядра — вращающийся кристалл с ядром.
func _m_shard(col: Color, dark: Color) -> void:
	var r := radius * 1.3
	var a := _t * 3.0
	var pts := PackedVector2Array([Vector2.from_angle(a) * r, Vector2.from_angle(a + 2.2) * r * 0.6, Vector2.from_angle(a + PI) * r * 0.9, Vector2.from_angle(a + 4.1) * r * 0.6])
	_poly(pts, dark, col, 2.5)
	draw_line(pts[0], pts[2], Color(col, 0.6), 1.5)
	draw_line(pts[1], pts[3], Color(col, 0.4), 1.0)
	draw_circle(Vector2.ZERO, 5.0 + sin(_t * 10.0) * 1.5, Color.WHITE)
