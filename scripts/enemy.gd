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


## Характеристики из таблицы; с каждым сектором враги на 35% живучее.
func _init_stats() -> void:
	var d: Dictionary = TYPES[kind]
	var mult := 1.0 + 0.35 * (Global.floor_num - 1)
	max_hp = d["hp"] * mult
	hp = max_hp
	speed = d["speed"]
	radius = d["radius"]
	color = d["color"]
	score_value = d["score"]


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
	_flash = maxf(0.0, _flash - delta * 5.0)
	var desired := Vector2.ZERO
	var player := _player()
	if player != null:
		desired = _ai(delta, player)
	desired += _separation()
	velocity = desired + _knock
	_knock = _knock.move_toward(Vector2.ZERO, 1200.0 * delta)
	move_and_slide()

	# Урон касанием
	if player != null and contact_damage > 0 and not dead:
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
			_shoot_t -= delta
			if _shoot_t <= 0.0:
				_shoot_t = 2.8
				var n := 10 if Global.floor_num < 3 else 14
				for i in n:
					_shoot(Vector2.from_angle(i * TAU / n + _t), 170.0, Color(0.8, 0.5, 1.0))
				Sfx.play("enemy_shoot")
			return dir * speed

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
	FX.ring(global_position, 90.0, color)
	Sfx.play("explode")
	FX.shake(5.0)
	_die()


## Враги немного отталкиваются друг от друга, чтобы не слипаться в одну точку.
func _separation() -> Vector2:
	var push := Vector2.ZERO
	for e in get_tree().get_nodes_in_group("enemies"):
		if e == self:
			continue
		var diff: Vector2 = global_position - e.global_position
		var min_d: float = radius + e.radius + 4.0
		var d := diff.length()
		if d < min_d and d > 0.01:
			push += diff / d * (min_d - d) * 6.0
	return push


func _can_see(to: Vector2) -> bool:
	var q := PhysicsRayQueryParameters2D.create(global_position, to, 1)
	return get_world_2d().direct_space_state.intersect_ray(q).is_empty()


func _shoot(dir: Vector2, spd: float, col := Color(1.0, 0.35, 0.3)) -> void:
	var b := Bullet.new().setup(global_position + dir * (radius + 4.0), dir * spd, 1.0, col, 6.0, false)
	Global.game.entities.add_child(b)


func take_damage(amount: float, dir := Vector2.ZERO) -> void:
	if dead:
		return
	hp -= amount
	_flash = 1.0
	_knock += dir * 220.0 * knockback_scale
	FX.popup(global_position + Vector2(0, -radius), str(int(round(amount))), Color(1, 1, 1, 0.9), 15)
	Sfx.play("hit", 0.2)
	if hp <= 0.0:
		_die()


func _die() -> void:
	if dead:
		return
	dead = true
	remove_from_group("enemies")
	FX.burst(global_position, color, 18, 260.0, 0.5, 3.5)
	FX.shake(3.0)
	Sfx.play("die")
	Global.add_score(score_value * Global.floor_num)
	Global.kills += 1
	_drop()
	died.emit(self)
	queue_free()


## Выпадение предметов: пакет энергии или патч здоровья.
func _drop() -> void:
	var r := randf()
	if r < 0.45:
		_spawn_pickup("energy", randi_range(8, 14))
	elif r < 0.51:
		_spawn_pickup("health", 1)


func _spawn_pickup(pickup_kind: String, value: int) -> void:
	var p := Pickup.new()
	p.kind = pickup_kind
	p.value = value
	p.position = global_position
	# Добавляем отложенно: сейчас может идти обработка физики
	Global.game.entities.call_deferred("add_child", p)


# ---------- Отрисовка ----------
func _draw() -> void:
	var col := color.lerp(Color.WHITE, _flash)
	draw_circle(Vector2.ZERO, radius * 1.8, Color(color, 0.08))
	match kind:
		"bug":
			var f := velocity.normalized() if velocity.length() > 1.0 else Vector2.RIGHT
			var s := f.orthogonal()
			# лапки
			for i in 3:
				var off := f * (i - 1) * 6.0
				var leg := sin(_t * 18.0 + i) * 4.0
				draw_line(off + s * 6.0, off + s * 14.0 + f * leg, col, 2.0, true)
				draw_line(off - s * 6.0, off - s * 14.0 - f * leg, col, 2.0, true)
			var body := PackedVector2Array([f * radius, s * radius * 0.7, -f * radius * 0.8, -s * radius * 0.7])
			draw_colored_polygon(body, Color(0.15, 0.02, 0.05))
			body.append(body[0])
			draw_polyline(body, col, 2.5, true)
		"trojan":
			var a := _t * 0.8
			var pts := PackedVector2Array()
			for i in 4:
				pts.append(Vector2.from_angle(a + i * TAU / 4.0 + PI / 4.0) * radius * 1.2)
			draw_colored_polygon(pts, Color(0.15, 0.08, 0.0))
			pts.append(pts[0])
			draw_polyline(pts, col, 2.5, true)
			var look := Vector2.ZERO
			var p := _player()
			if p != null:
				look = (p.global_position - global_position).normalized() * 4.0
			draw_circle(Vector2.ZERO, 6.0, col)
			draw_circle(look, 2.5, Color.BLACK)
		"worm":
			var back := -velocity.normalized() if velocity.length() > 1.0 else Vector2.LEFT
			for i in range(3, 0, -1):
				var seg_pos := back * i * radius * 0.7 + back.orthogonal() * sin(_t * 4.0 + i) * 5.0
				draw_circle(seg_pos, radius * (1.0 - i * 0.18), Color(col, 0.5))
			draw_circle(Vector2.ZERO, radius, Color(0.1, 0.03, 0.15))
			draw_arc(Vector2.ZERO, radius, 0, TAU, 32, col, 3.0, true)
			draw_circle(Vector2.ZERO, radius * 0.35, col)
		"glitch":
			var size := radius * (1.6 if _arming else 1.0)
			var c := col
			if _arming and int(_t * 20.0) % 2 == 0:
				c = Color.WHITE
			for i in 3:
				var off := Vector2(randf_range(-3, 3), randf_range(-3, 3))
				draw_rect(Rect2(off - Vector2(size, size) * 0.5 * (1.0 + i * 0.2), Vector2(size, size) * (1.0 + i * 0.2)), Color(c, 0.6 - i * 0.2), false, 2.0)
			draw_rect(Rect2(-Vector2(size, size) * 0.35, Vector2(size, size) * 0.7), c)
			if _arming:
				draw_arc(Vector2.ZERO, 90.0, 0, TAU, 48, Color(1, 0.3, 0.2, 0.4), 2.0, true)
