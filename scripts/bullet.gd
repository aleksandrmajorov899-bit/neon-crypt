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
var _dead := false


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
	# Неоновый ореол вокруг пули
	add_child(FX.make_glow(Color(color, 0.7), radius * (5.0 if explode_radius > 0.0 else 3.5)))


func _physics_process(delta: float) -> void:
	position += velocity * delta
	rotation = velocity.angle()
	life -= delta
	if life <= 0.0:
		if explode_radius > 0.0:
			_explode()
		queue_free()


func _on_body_entered(body: Node) -> void:
	if _dead:
		return
	_dead = true
	if explode_radius > 0.0:
		_explode()
	elif body.has_method("take_damage"):
		body.take_damage(damage, velocity.normalized())
	FX.burst(global_position, color, 7, 160.0, 0.25, 2.5)
	FX.flash(global_position, color, radius * 5.0, 0.12)
	queue_free()


## Взрыв ракеты: урон всем врагам в радиусе.
func _explode() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		var d: float = e.global_position.distance_to(global_position)
		if d < explode_radius + e.radius:
			e.take_damage(damage, (e.global_position - global_position).normalized())
	FX.ring(global_position, explode_radius, color)
	FX.shockwave(global_position, 1.2)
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
	draw_circle(Vector2.ZERO, radius, color)
	draw_circle(Vector2.ZERO, radius * 0.55, Color.WHITE)
