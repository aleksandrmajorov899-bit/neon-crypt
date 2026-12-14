class_name Barrel
extends StaticBody2D
## «Битый файл» — взрывоопасный объект в комнате.
## Стоит на слое стен, поэтому блокирует движение и пули. Попадание любой пули
## (и игрока, и врага) взрывает его: урон всем вокруг — и врагам, и игроку.

const RADIUS := 18.0
const BLAST := 120.0

var _hp := 6.0
var _t := 0.0
var _flash := 0.0
var _exploded := false


func _ready() -> void:
	add_to_group("barrels")
	collision_layer = 1
	collision_mask = 0
	var shape := CircleShape2D.new()
	shape.radius = RADIUS
	var cs := CollisionShape2D.new()
	cs.shape = shape
	add_child(cs)
	z_index = 2
	add_child(FX.make_glow(Color(1.0, 0.6, 0.1, 0.4), 50.0))
	_t = randf() * 5.0


func _process(delta: float) -> void:
	_t += delta
	_flash = maxf(0.0, _flash - delta * 5.0)
	if Global.game.on_screen(global_position):   # оптимизация: за экраном не перерисовываем
		queue_redraw()


func take_damage(amount: float, _dir := Vector2.ZERO) -> void:
	if _exploded:
		return
	_hp -= amount
	_flash = 1.0
	if _hp <= 0.0:
		call_deferred("_explode")


func _explode() -> void:
	if _exploded:
		return
	_exploded = true
	Global.barrels_total += 1
	if Global.barrels_total >= 10:
		Global.unlock("barrels")
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.global_position.distance_to(global_position) < BLAST + e.radius:
			e.take_damage(25.0, (e.global_position - global_position).normalized())
	var p: Player = Global.game.player
	if p != null and p.global_position.distance_to(global_position) < BLAST * 0.8:
		p.take_damage(2, (p.global_position - global_position).normalized())
	# Цепная реакция: соседние бочки тоже взрываются
	for b in get_tree().get_nodes_in_group("barrels"):
		if b != self and b.global_position.distance_to(global_position) < BLAST:
			b.take_damage(99.0)
	var col := Color(1.0, 0.55, 0.15)
	FX.ring(global_position, BLAST, col, 0.45)
	FX.burst(global_position, col, 34, 380.0, 0.6, 4.5)
	FX.flash(global_position, col, BLAST * 2.2, 0.35)
	FX.light(global_position, col, BLAST * 4.0, 1.8, 0.45)
	FX.shockwave(global_position, 1.4)
	FX.scorch(global_position, col, 60.0)
	FX.shake(9.0)
	FX.hitstop(0.05)
	FX.vibrate(60)
	Sfx.play("explode")
	queue_free()


func _draw() -> void:
	var col := Color(1.0, 0.6, 0.15).lerp(Color.WHITE, _flash)
	# тень
	draw_set_transform(Vector2(0, 14), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, RADIUS, Color(0, 0, 0, 0.45))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# «файл» с загнутым уголком и значком опасности
	var r := RADIUS
	var body := PackedVector2Array([Vector2(-r * 0.8, -r), Vector2(r * 0.4, -r), Vector2(r * 0.8, -r * 0.6), Vector2(r * 0.8, r), Vector2(-r * 0.8, r)])
	draw_colored_polygon(body, Color(0.15, 0.07, 0.0))
	body.append(body[0])
	draw_polyline(body, col, 2.5, true)
	draw_line(Vector2(r * 0.4, -r), Vector2(r * 0.4, -r * 0.6), col, 1.5)
	draw_line(Vector2(r * 0.4, -r * 0.6), Vector2(r * 0.8, -r * 0.6), col, 1.5)
	var pulse := 0.6 + 0.4 * sin(_t * 4.0)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -7), Vector2(7, 6), Vector2(-7, 6)]), Color(col, pulse))
	draw_line(Vector2(0, -2), Vector2(0, 2), Color.BLACK, 2.0)
