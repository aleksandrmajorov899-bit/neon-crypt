class_name Pickup
extends Area2D
## Предмет на полу.
##   energy — пакет энергии (подбирается сам, притягивается к игроку)
##   health — патч здоровья (подбирается сам)
##   weapon — оружие (нужно нажать «Взять»)
##   portal — портал в следующий сектор

var kind := "energy"
var value := 0
var weapon_id := ""
var _t := 0.0
var _collected := false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2   # реагирует только на игрока
	var shape := CircleShape2D.new()
	match kind:
		"weapon": shape.radius = 30.0
		"portal": shape.radius = 40.0
		_: shape.radius = 16.0
	var cs := CollisionShape2D.new()
	cs.shape = shape
	add_child(cs)
	z_index = 2
	_t = randf() * 3.0
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	if kind == "portal":
		FX.ring(global_position, 120.0, Color(0.4, 1.0, 0.8), 0.6)
	# Свечение предмета
	var glow_col := {"energy": Color(0.3, 0.6, 1.0, 0.6), "health": Color(1.0, 0.3, 0.4, 0.6), "data": Color(0.4, 1.0, 0.9, 0.5),
		"portal": Color(0.4, 1.0, 0.8, 0.8)}
	if kind == "weapon":
		var w: Dictionary = Weapons.DATA[weapon_id]
		add_child(FX.make_glow(Color(w["color"], 0.5), 60.0))
	else:
		add_child(FX.make_glow(glow_col[kind], 110.0 if kind == "portal" else 30.0))


func _physics_process(delta: float) -> void:
	_t += delta
	if kind == "energy" or kind == "health" or kind == "data":
		var p: Player = Global.game.player
		if p != null and not p.dead and _wanted(p):
			var d := global_position.distance_to(p.global_position)
			var magnet := 260.0 if kind == "data" else 130.0
			if d < magnet:   # магнит
				global_position = global_position.move_toward(p.global_position, 460.0 * delta)
			if d < 22.0:
				_collect(p)
	elif kind == "portal" and not _collected:
		# Страховка: если игрок уже стоял на месте появления портала
		var pl: Player = Global.game.player
		if pl != null and not pl.dead and pl.global_position.distance_to(global_position) < 36.0:
			_on_body_entered(pl)
	if Global.game.on_screen(global_position):   # оптимизация: за экраном не перерисовываем
		queue_redraw()


## Нужен ли предмет игроку (полное здоровье — патч не подбираем).
func _wanted(p: Player) -> bool:
	if kind == "health":
		return p.hp < p.max_hp
	if kind == "energy":
		return p.energy < p.max_energy
	return true


func _on_body_entered(body: Node) -> void:
	if not body is Player:
		return
	var p := body as Player
	match kind:
		"weapon":
			p.nearby_pickup = self
			var w: Dictionary = Weapons.DATA[weapon_id]
			FX.popup(global_position + Vector2(0, -40), w["name"], w["color"], 18)
		"portal":
			if not _collected:
				_collected = true
				Global.game.call_deferred("next_floor")


func _on_body_exited(body: Node) -> void:
	if body is Player and (body as Player).nearby_pickup == self:
		(body as Player).nearby_pickup = null


func _collect(p: Player) -> void:
	if _collected:
		return
	_collected = true
	if kind == "energy":
		p.add_energy(value)
		Sfx.play("pickup", 0.15)
		FX.burst(global_position, Color(0.3, 0.6, 1.0), 6, 100.0, 0.25)
	elif kind == "data":
		var dv := float(value) * (2.0 if p.perk("greedy") > 0 else 1.0) * (1.0 + 0.2 * Global.lab_level("data"))
		Global.add_data(int(dv) + (1 if randf() < dv - int(dv) else 0))
		Sfx.play("pickup", 0.3)
		FX.burst(global_position, Color(0.4, 1.0, 0.9), 4, 90.0, 0.2, 2.0)
	elif kind == "health":
		p.heal(value)
		Sfx.play("pickup")
		FX.burst(global_position, Color(1.0, 0.35, 0.4), 10, 120.0, 0.3)
	queue_free()


## Подобрать оружие. Если у игрока оба слота заняты — предмет превращается в его старое оружие.
func interact(p: Player) -> void:
	if kind != "weapon":
		return
	var old := p.pick_weapon(weapon_id)
	Sfx.play("pickup")
	var w: Dictionary = Weapons.DATA[weapon_id]
	FX.popup(p.global_position + Vector2(0, -40), "+ " + w["name"], w["color"], 20)
	if old == "":
		p.nearby_pickup = null
		queue_free()
	else:
		weapon_id = old


func _draw() -> void:
	var bob := Vector2(0, sin(_t * 3.0) * 4.0)
	match kind:
		"energy":
			var pts := PackedVector2Array()
			for i in 6:
				pts.append(Vector2.from_angle(_t * 2.0 + i * TAU / 6.0) * 7.0)
			draw_circle(Vector2.ZERO, 12.0, Color(0.3, 0.6, 1.0, 0.15))
			draw_colored_polygon(pts, Color(0.35, 0.65, 1.0))
		"data":
			# кристалл-фрагмент данных
			var a := _t * 3.0
			var dpts := PackedVector2Array([Vector2(0, -8).rotated(a * 0.3), Vector2(5, 0).rotated(a * 0.3), Vector2(0, 8).rotated(a * 0.3), Vector2(-5, 0).rotated(a * 0.3)])
			draw_colored_polygon(dpts, Color(0.4, 1.0, 0.9))
			dpts.append(dpts[0])
			draw_polyline(dpts, Color.WHITE, 1.5, true)
		"health":
			draw_circle(bob, 15.0, Color(1.0, 0.3, 0.35, 0.15))
			draw_rect(Rect2(bob + Vector2(-9, -3), Vector2(18, 6)), Color(1.0, 0.35, 0.4))
			draw_rect(Rect2(bob + Vector2(-3, -9), Vector2(6, 18)), Color(1.0, 0.35, 0.4))
		"weapon":
			var w: Dictionary = Weapons.DATA[weapon_id]
			var col: Color = w["color"]
			draw_circle(Vector2.ZERO, 30.0, Color(col, 0.08 + 0.05 * sin(_t * 4.0)))
			draw_arc(Vector2.ZERO, 30.0, _t, _t + PI * 1.4, 24, Color(col, 0.6), 2.0, true)
			var a := _t * 1.5
			var d := PackedVector2Array()
			for i in 4:
				d.append(bob + Vector2.from_angle(a + i * TAU / 4.0) * 12.0)
			draw_colored_polygon(d, Color(col, 0.3))
			d.append(d[0])
			draw_polyline(d, col, 2.5, true)
			draw_line(bob + Vector2(-10, 0), bob + Vector2(10, 0), Color.WHITE, 3.0)
		"portal":
			var c := Color(0.4, 1.0, 0.8)
			for i in 4:
				var r := 18.0 + i * 9.0 + sin(_t * 4.0 + i) * 3.0
				draw_arc(Vector2.ZERO, r, _t * (2.0 - i * 0.4), _t * (2.0 - i * 0.4) + PI * 1.5, 32, Color(c, 0.9 - i * 0.18), 3.0, true)
			draw_circle(Vector2.ZERO, 12.0, Color(1, 1, 1, 0.8))
