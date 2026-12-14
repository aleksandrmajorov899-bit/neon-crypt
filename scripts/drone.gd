class_name Drone
extends Node2D
## Дрон-помощник (перк «Дрон-помощник»): летает по орбите вокруг героя
## и раз в 0.6 с стреляет в ближайшего видимого врага.

var player: Player
var index := 0          # номер дрона (если их несколько — разносим по орбите)
var _t := 0.0
var _cd := 0.6


func _ready() -> void:
	z_index = 6
	add_child(FX.make_glow(Color(0.5, 1.0, 0.8, 0.5), 26.0))


func _physics_process(delta: float) -> void:
	if player == null or not is_instance_valid(player) or player.dead:
		return
	_t += delta
	var target_pos := player.global_position + Vector2.from_angle(_t * 1.8 + index * PI) * 48.0
	global_position = global_position.lerp(target_pos, minf(1.0, delta * 10.0))
	_cd -= delta
	if _cd <= 0.0:
		var e := _nearest_enemy()
		if e != null:
			_cd = 0.6
			var dir := (e.global_position - global_position).normalized()
			var fan := [-12.0, 0.0, 12.0] if player.has_syn("swarm") else [0.0]   # синергия «Рой»
			for a in fan:
				var b := Bullet.new().setup(global_position, dir.rotated(deg_to_rad(a)) * 600.0, 2.0 * player.damage_mult(), Color(0.5, 1.0, 0.8), 3.5, true)
				Global.game.entities.add_child(b)
			Sfx.play("smg", 0.2)
	queue_redraw()


func _nearest_enemy() -> Node2D:
	var best: Node2D = null
	var best_d := 450.0
	for e in Global.game.enemies:
		if not is_instance_valid(e):
			continue
		var d: float = global_position.distance_to(e.global_position)
		if d < best_d:
			var q := PhysicsRayQueryParameters2D.create(global_position, e.global_position, 1)
			if get_world_2d().direct_space_state.intersect_ray(q).is_empty():
				best_d = d
				best = e
	return best


func _draw() -> void:
	var col := Color(0.5, 1.0, 0.8)
	var pts := PackedVector2Array()
	for i in 4:
		pts.append(Vector2.from_angle(_t * 4.0 + i * TAU / 4.0) * 7.0)
	draw_colored_polygon(pts, Color(0.05, 0.2, 0.15))
	pts.append(pts[0])
	draw_polyline(pts, col, 2.0, true)
	draw_circle(Vector2.ZERO, 2.5, Color.WHITE)
	# винты
	for i in 2:
		var a := _t * 30.0 + i * PI
		draw_line(Vector2.from_angle(a) * 10.0, Vector2.from_angle(a + PI) * 10.0, Color(col, 0.4), 1.5)
