class_name Bullet
extends Area2D
## Пуля — Area2D, которая летит по прямой.
## Пули игрока сталкиваются со стенами и врагами, пули врагов — со стенами и игроком.
## Это настраивается слоями (collision_layer) и масками (collision_mask).

var velocity := Vector2.ZERO
var damage := 1.0
var color := Color.WHITE
var radius := 5.0
var from_player := true
var explode_radius := 0.0  # > 0 — это ракета, взрывается по площади
var life := 1.6
var bounces := 0      # перк «Рикошет»: сколько раз отскочить от стены
var pierce := 0       # перк «Сквозное сканирование»: сколько врагов пробить
var split := 0        # «Рекурсия»: на сколько пуль делится при попадании во врага
var homing := false   # «Брутфорс»: самонаведение на ближайшего врага
var effect := ""      # дебафф, который пуля врага накладывает на игрока (slow / lock / leak / noise)
var effect_time := 1.5
var shape := "round"  # round / diamond / square — у каждого сектора свой вид вражеских пуль
var seek := 0.0       # сила наведения вражеской пули на игрока (рад/с)
var chaos := false    # синергия «Луч хаоса»
# --- Особые снаряды врагов ---
var wobble := 0.0     # амплитуда «волны» (пули Фантома летят змейкой)
var wobble_freq := 9.0
var shrapnel := 0     # ядро Трояна: при ударе разлетается на N осколков
var lob := false      # плевок Червя: летит по дуге к точке, игнорируя всё в полёте
var lob_from := Vector2.ZERO
var lob_to := Vector2.ZERO
var lob_time := 0.9
var lob_radius := 46.0
var _lob_t := 0.0
var _t := 0.0
const ANIMATED := ["cannon", "glob", "key", "drill", "wave", "lock"]
var _dead := false
var _home: Node2D = null
var _home_t := 0.0
var _hit: Array = []


## Настроить пулю перед добавлением в сцену. Возвращает себя, чтобы удобно писать цепочкой.
func setup(pos: Vector2, vel: Vector2, dmg: float, col: Color, rad: float, player_owned: bool) -> Bullet:
	position = pos
	velocity = vel
	damage = dmg
	color = col
	radius = rad
	from_player = player_owned
	return self


func _ready() -> void:
	var shape := CircleShape2D.new()
	shape.radius = radius
	var cs := CollisionShape2D.new()
	cs.shape = shape
	add_child(cs)
	z_index = 6
	if from_player:
		collision_layer = 8          # слой 4: пули игрока
		collision_mask = 1 | 4       # стены + враги
	else:
		collision_layer = 16         # слой 5: пули врагов
		collision_mask = 1 | 2       # стены + игрок
		add_to_group("enemy_bullets")
	body_entered.connect(_on_body_entered)
	if lob:
		set_deferred("monitoring", false)   # в полёте по дуге ни с чем не сталкивается
	# Неоновый ореол вокруг пули
	# Ореол только на «Высоком»: у сотен пуль отдельные спрайты сильно увеличивают число вызовов отрисовки
	if Global.quality >= 2 or explode_radius > 0.0:
		add_child(FX.make_glow(Color(color, 0.7), radius * (5.0 if explode_radius > 0.0 else 3.5)))


func _physics_process(delta: float) -> void:
	_t += delta
	if shape in ANIMATED:
		queue_redraw()
	# Плевок по дуге: движется от старта к цели, урон — только при приземлении
	if lob:
		_lob_t += delta
		global_position = lob_from.lerp(lob_to, minf(1.0, _lob_t / lob_time))
		rotation = 0.0
		if _lob_t >= lob_time:
			_land()
		return
	# Волна: смещаем пулю поперёк направления по синусоиде
	if wobble > 0.0:
		var perp := velocity.normalized().orthogonal()
		position += perp * (sin((_t) * wobble_freq) - sin((_t - delta) * wobble_freq)) * wobble
	# Вражеские пули 3-го сектора слегка доворачивают к игроку
	if seek > 0.0 and Global.game != null:
		var p: Player = Global.game.player
		if p != null and not p.dead:
			var want_p := velocity.angle_to(p.global_position - global_position)
			velocity = velocity.rotated(clampf(want_p, -seek * delta, seek * delta))
	# Самонаведение: плавно поворачиваем скорость к ближайшему врагу
	if homing:
		_home_t -= delta
		if _home_t <= 0.0 or _home == null or not is_instance_valid(_home):
			_home_t = 0.12
			_home = null
			var best_d := 420.0
			for e in Global.game.enemies:
				if is_instance_valid(e):
					var d: float = global_position.distance_to(e.global_position)
					if d < best_d:
						best_d = d
						_home = e
		if _home != null and is_instance_valid(_home):
			var want := velocity.angle_to(_home.global_position - global_position)
			velocity = velocity.rotated(clampf(want, -5.0 * delta, 5.0 * delta))
	# Рикошет: заранее проверяем лучом, не врежемся ли в стену, и отражаем скорость
	if bounces > 0:
		var step := velocity * delta
		var q := PhysicsRayQueryParameters2D.create(global_position, global_position + step + step.normalized() * radius, 1)
		var hit := get_world_2d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var n: Vector2 = hit["normal"]
			velocity = velocity.bounce(n)
			global_position = hit["position"] + n * (radius + 1.0)
			bounces -= 1
			life = maxf(life, 0.8)
			if chaos:
				velocity *= 1.5
				pierce += 1
			FX.burst(global_position, color, 5, 120.0, 0.2, 2.0)
			queue_redraw()
			return
	position += velocity * delta
	rotation = velocity.angle()
	life -= delta
	if life <= 0.0:
		if explode_radius > 0.0:
			_explode()
		if shrapnel > 0:
			_burst_shrapnel()
		queue_free()


func _on_body_entered(body: Node) -> void:
	if _dead or _hit.has(body):
		return
	# Пробивание: урон врагу, но пуля летит дальше
	if pierce > 0 and body is Enemy:
		_hit.append(body)
		pierce -= 1
		body.take_damage(damage, velocity.normalized())
		if Global.game != null:
			Global.game.player.on_hit(body)
		FX.burst(global_position, color, 5, 140.0, 0.2, 2.5)
		return
	_dead = true
	if shrapnel > 0:
		call_deferred("_burst_shrapnel")
	if explode_radius > 0.0:
		_explode()
	elif body.has_method("take_damage"):
		body.take_damage(damage, velocity.normalized())
		if effect != "" and body is Player:
			body.add_debuff(effect, effect_time)
		if from_player and body is Enemy and Global.game != null:
			Global.game.player.on_hit(body)
		if split > 0 and body is Enemy:
			_split()
	FX.burst(global_position, color, 7, 160.0, 0.25, 2.5)
	FX.flash(global_position, color, radius * 5.0, 0.12)
	queue_free()


## Ядро Трояна разлетается шрапнелью.
func _burst_shrapnel() -> void:
	var n := shrapnel
	shrapnel = 0
	for i in n:
		var dir := Vector2.from_angle(i * TAU / n + randf() * 0.3)
		var b := Bullet.new().setup(global_position + dir * 8.0, dir * 230.0, 1.0, color, 3.5, false)
		b.life = 0.6
		Global.game.entities.add_child(b)
	FX.burst(global_position, Color(1.0, 0.6, 0.2), 12, 200.0, 0.3, 3.0)
	FX.flash(global_position, Color(1.0, 0.6, 0.2), 50.0, 0.2)


## Приземление кислотного плевка: урон по площади и лужа коррозии.
func _land() -> void:
	if _dead:
		return
	_dead = true
	var p: Player = Global.game.player
	if p != null and not p.dead and p.global_position.distance_to(global_position) < lob_radius:
		p.take_damage(damage, (p.global_position - global_position).normalized())
		p.add_debuff("slow", 1.5)
	var pool := Hazards.AcidPool.new()
	pool.radius = lob_radius * 0.8
	pool.lifetime = 3.0
	pool.position = global_position
	Global.game.entities.add_child(pool)
	FX.burst(global_position, color, 14, 180.0, 0.35, 3.0)
	FX.ring(global_position, lob_radius, color, 0.3)
	Sfx.play("hit", 0.3)
	queue_free()


## «Рекурсия»: пуля делится на несколько маленьких веером.
func _split() -> void:
	var base := velocity.normalized()
	for i in split:
		var dir := base.rotated(deg_to_rad(lerpf(-40.0, 40.0, float(i) / maxf(1.0, split - 1))))
		var b := Bullet.new().setup(global_position + dir * 14.0, dir * velocity.length() * 0.9, damage * 0.5, color, radius * 0.6, true)
		b.life = 0.6
		Global.game.entities.call_deferred("add_child", b)


## Взрыв ракеты: урон всем врагам в радиусе.
func _explode() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		var d: float = e.global_position.distance_to(global_position)
		if d < explode_radius + e.radius:
			e.take_damage(damage, (e.global_position - global_position).normalized())
	FX.ring(global_position, explode_radius, color)
	FX.shockwave(global_position, 1.2)
	FX.light(global_position, color, explode_radius * 4.0, 1.6, 0.4)
	FX.vibrate(40)
	FX.scorch(global_position, color, explode_radius * 0.5)
	FX.flash(global_position, color, explode_radius * 2.0, 0.3)
	FX.burst(global_position, color, 24, 320.0, 0.5, 4.0)
	FX.shake(6.0)
	Sfx.play("explode")


## Пуля рисуется в локальных координатах; она повёрнута по направлению полёта,
## поэтому ось X — «вперёд». Сзади — светящийся шлейф.
func _draw() -> void:
	var tail := clampf(velocity.length() * 0.045, 6.0, 30.0)
	if explode_radius > 0.0:
		# Ракета: корпус, носовой обтекатель и пламя двигателя
		var flame := 10.0 + sin(Time.get_ticks_msec() * 0.05) * 4.0
		draw_line(Vector2(-radius * 1.6 - flame, 0), Vector2(-radius * 1.6, 0), Color(1.0, 0.8, 0.3, 0.8), radius * 1.1)
		draw_rect(Rect2(-radius * 1.6, -radius * 0.6, radius * 2.4, radius * 1.2), color)
		draw_colored_polygon(PackedVector2Array([Vector2(radius * 0.8, -radius * 0.6), Vector2(radius * 1.8, 0), Vector2(radius * 0.8, radius * 0.6)]), Color.WHITE)
		return
	draw_line(Vector2(-tail, 0), Vector2.ZERO, Color(color, 0.35), radius * 1.6)
	draw_line(Vector2(-tail * 0.5, 0), Vector2.ZERO, Color(color, 0.8), radius * 1.1)
	match shape:
		"cannon":   # тяжёлое ядро: дымный след, раскалённая сердцевина
			for i in 3:
				draw_circle(Vector2(-radius * (1.6 + i * 1.3), sin(_t * 9.0 + i) * 2.0), radius * (0.8 - i * 0.2), Color(0.5, 0.5, 0.55, 0.35 - i * 0.1))
			draw_circle(Vector2.ZERO, radius, Color(0.15, 0.1, 0.08))
			draw_arc(Vector2.ZERO, radius, 0, TAU, 16, color, 2.5, true)
			draw_circle(Vector2.ZERO, radius * (0.45 + 0.1 * sin(_t * 20.0)), Color(1.0, 0.8, 0.4))
			return
		"glob":     # кислотная капля по дуге: тень на земле и сама капля в воздухе
			var k := minf(1.0, _lob_t / lob_time)
			var h := sin(k * PI) * 90.0
			draw_circle(Vector2.ZERO, radius * (0.6 + 0.6 * k), Color(0, 0, 0, 0.35))
			draw_arc(Vector2.ZERO, lob_radius, 0, TAU, 24, Color(color, 0.25 + 0.4 * k), 1.5, true)
			var bc := Vector2(0, -h)
			draw_circle(bc, radius * 1.3, Color(color, 0.85))
			draw_circle(bc + Vector2(-radius * 0.4, -radius * 0.4), radius * 0.4, Color(1, 1, 1, 0.6))
			draw_circle(bc + Vector2(0, radius * 1.3 + sin(_t * 12.0) * 2.0), radius * 0.4, Color(color, 0.7))
			return
		"tracer":   # длинный тонкий трассер
			draw_line(Vector2(-tail * 2.5, 0), Vector2.ZERO, Color(color, 0.4), radius * 0.9)
			draw_line(Vector2(-tail, 0), Vector2.ZERO, Color(1, 1, 1, 0.9), radius * 0.5)
			draw_circle(Vector2.ZERO, radius * 0.7, Color.WHITE)
			return
		"wave":     # призрачный «крик»
			draw_circle(Vector2.ZERO, radius * 1.2, Color(color, 0.35))
			draw_arc(Vector2.ZERO, radius * (1.4 + 0.3 * sin(_t * 15.0)), 0, TAU, 16, Color(color, 0.8), 1.5, true)
			draw_circle(Vector2.ZERO, radius * 0.5, Color.WHITE)
			return
		"lock":     # замок-ловушка
			draw_set_transform(Vector2.ZERO, -rotation + sin(_t * 6.0) * 0.3, Vector2.ONE)
			draw_arc(Vector2(0, -radius * 0.4), radius * 0.6, PI, TAU, 10, color, 2.5, true)
			draw_rect(Rect2(-radius, -radius * 0.4, radius * 2, radius * 1.5), color)
			draw_circle(Vector2(0, radius * 0.3), radius * 0.25, Color.BLACK)
			return
		"key":      # вращающийся ключ
			draw_set_transform(Vector2.ZERO, _t * 12.0, Vector2.ONE)
			draw_arc(Vector2(-radius, 0), radius * 0.6, 0, TAU, 12, color, 2.5, true)
			draw_line(Vector2(-radius * 0.4, 0), Vector2(radius * 1.4, 0), color, 2.5)
			draw_line(Vector2(radius, 0), Vector2(radius, radius * 0.6), color, 2.0)
			draw_line(Vector2(radius * 1.4, 0), Vector2(radius * 1.4, radius * 0.6), color, 2.0)
			return
		"spike":    # шип руткита
			draw_colored_polygon(PackedVector2Array([Vector2(radius * 1.8, 0), Vector2(-radius, -radius * 0.7), Vector2(-radius * 0.4, 0), Vector2(-radius, radius * 0.7)]), color)
			draw_line(Vector2(-radius * 0.4, 0), Vector2(radius * 1.5, 0), Color.WHITE, 1.5)
			return
		"drill":    # вращающееся сверло
			draw_colored_polygon(PackedVector2Array([Vector2(radius * 1.8, 0), Vector2(-radius, -radius), Vector2(-radius, radius)]), Color(0.3, 0.35, 0.4))
			for i in 3:
				var x := -radius + fmod(_t * 40.0 + i * radius, radius * 2.6)
				var w := radius * (1.0 - (x + radius) / (radius * 2.8))
				draw_line(Vector2(x, -w), Vector2(x + 3, w), color, 1.5)
			return
		"diamond":
			var r := radius * 1.3
			draw_colored_polygon(PackedVector2Array([Vector2(r, 0), Vector2(0, r * 0.7), Vector2(-r, 0), Vector2(0, -r * 0.7)]), color)
			draw_circle(Vector2.ZERO, radius * 0.4, Color.WHITE)
		"square":
			draw_rect(Rect2(-radius, -radius, radius * 2, radius * 2), color)
			draw_rect(Rect2(-radius * 0.5, -radius * 0.5, radius, radius), Color.WHITE)
		_:
			draw_circle(Vector2.ZERO, radius, color)
			draw_circle(Vector2.ZERO, radius * 0.55, Color.WHITE)
