class_name Player
extends CharacterBody2D
## Игрок — антивирус NEON-1.
## Движение (клавиатура или джойстик), рывок, автоприцел, стрельба,
## здоровье + восстанавливающийся щит, энергия для оружия, два слота оружия.

signal died

const SPEED := 240.0
const DASH_SPEED := 640.0
const DASH_TIME := 0.18
const DASH_COOLDOWN := 0.9
const RADIUS := 14.0
const SHIELD_DELAY := 3.0     # через сколько секунд без урона начинает восстанавливаться щит
const SHIELD_REGEN := 0.8     # секунд на 1 единицу щита
const AIM_RANGE := 650.0

var max_hp := 6
var hp := 6
var max_shield := 4
var shield := 4
var max_energy := 200
var energy := 200
var weapons: Array[String] = ["ping"]
var current := 0

var touch: TouchControls = null   # сенсорное управление (только на телефоне)
var aim_dir := Vector2.RIGHT
var move_dir := Vector2.RIGHT
var use_mouse := false
var nearby_pickup: Node = null    # оружие, рядом с которым стоит игрок
var dead := false

var _cooldown := 0.0
var _invuln := 0.0
var _since_hit := 10.0
var _shield_acc := 0.0
var _dash_t := 0.0
var _dash_cd := 0.0
var _dash_dir := Vector2.RIGHT
var _slash_t := 0.0
var _slash_dir := Vector2.RIGHT
var _slash_range := 70.0
var _anim := 0.0
var _no_energy_msg := 0.0


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2   # слой 2: игрок
	collision_mask = 1    # сталкивается только со стенами
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING  # вид сверху, без гравитации
	var shape := CircleShape2D.new()
	shape.radius = RADIUS
	var cs := CollisionShape2D.new()
	cs.shape = shape
	add_child(cs)
	z_index = 5


# --------- Сохранение состояния между секторами ---------
func load_state(st: Dictionary) -> void:
	if st.is_empty():
		return
	hp = st["hp"]
	shield = max_shield
	energy = st["energy"]
	weapons.assign(st["weapons"])
	current = st["current"]


func save_state() -> Dictionary:
	return {"hp": hp, "energy": energy, "weapons": weapons.duplicate(), "current": current}


# --------- Ввод ---------
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not OS.has_feature("mobile"):
		use_mouse = true


func _physics_process(delta: float) -> void:
	if dead:
		return
	_anim += delta
	_cooldown -= delta
	_invuln -= delta
	_dash_cd -= delta
	_slash_t -= delta
	_no_energy_msg -= delta
	_since_hit += delta
	_regen_shield(delta)

	# Движение: клавиатура или виртуальный джойстик
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if touch != null and touch.move_vector.length() > 0.1:
		input = touch.move_vector
		use_mouse = false
	if input.length() > 0.1:
		move_dir = input.normalized()

	# Рывок
	var dash_pressed := Input.is_action_just_pressed("dash") or (touch != null and touch.consume("dash"))
	if dash_pressed and _dash_cd <= 0.0:
		_dash_t = DASH_TIME
		_dash_cd = DASH_COOLDOWN
		_dash_dir = move_dir
		Sfx.play("dash")
		FX.burst(global_position, Color(0.3, 0.9, 1.0), 10, 160.0, 0.3)

	if _dash_t > 0.0:
		_dash_t -= delta
		velocity = _dash_dir * DASH_SPEED
	else:
		velocity = velocity.lerp(input * SPEED, minf(1.0, delta * 14.0))
	move_and_slide()

	_update_aim()

	# Смена оружия / подбор
	if Input.is_action_just_pressed("swap"):
		swap_weapon()
	if Input.is_action_just_pressed("interact"):
		interact()
	if touch != null and touch.consume("action"):
		if _has_pickup():
			interact()
		else:
			swap_weapon()

	# Стрельба
	if Input.is_action_pressed("fire") or (touch != null and touch.fire_held):
		_try_fire()

	queue_redraw()


func _has_pickup() -> bool:
	return nearby_pickup != null and is_instance_valid(nearby_pickup)


func interact() -> void:
	if _has_pickup():
		nearby_pickup.interact(self)


func swap_weapon() -> void:
	if weapons.size() > 1:
		current = (current + 1) % weapons.size()
		Sfx.play("ui")
		var w: Dictionary = Weapons.DATA[weapons[current]]
		FX.popup(global_position + Vector2(0, -34), w["name"], w["color"], 16)


## Взять оружие. Если оба слота заняты — заменить текущее. Возвращает id выброшенного оружия.
func pick_weapon(id: String) -> String:
	if weapons.size() < 2:
		weapons.append(id)
		current = weapons.size() - 1
		return ""
	var old: String = weapons[current]
	weapons[current] = id
	return old


# --------- Прицеливание ---------
func _update_aim() -> void:
	if use_mouse:
		var to_mouse := get_global_mouse_position() - global_position
		if to_mouse.length() > 4.0:
			aim_dir = to_mouse.normalized()
		return
	# Автоприцел: ближайший видимый враг
	var target := _find_target()
	if target != null:
		aim_dir = (target.global_position - global_position).normalized()
	else:
		aim_dir = move_dir


func _find_target() -> Node2D:
	var best: Node2D = null
	var best_d := AIM_RANGE
	for e in get_tree().get_nodes_in_group("enemies"):
		var d: float = global_position.distance_to(e.global_position)
		if d < best_d and _has_line_of_sight(e.global_position):
			best_d = d
			best = e
	return best


## Луч от игрока до точки: нет ли между ними стены (слой 1)?
func _has_line_of_sight(to: Vector2) -> bool:
	var q := PhysicsRayQueryParameters2D.create(global_position, to, 1)
	return get_world_2d().direct_space_state.intersect_ray(q).is_empty()


# --------- Стрельба ---------
func _try_fire() -> void:
	if _cooldown > 0.0:
		return
	var w: Dictionary = Weapons.DATA[weapons[current]]
	var cost: int = w["cost"]
	if energy < cost:
		if _no_energy_msg <= 0.0:
			FX.popup(global_position + Vector2(0, -34), "Нет энергии!", Color(0.4, 0.6, 1.0))
			Sfx.play("empty")
			_no_energy_msg = 1.0
		_cooldown = 0.25
		return
	energy -= cost
	_cooldown = w["cooldown"]
	var kind: String = w["kind"]
	match kind:
		"bullet", "rocket":
			_fire_bullets(w, kind == "rocket")
		"laser":
			_fire_laser(w)
		"melee":
			_swing(w)
	Sfx.play(w["sfx"])
	FX.shake(w["shake"])


func _fire_bullets(w: Dictionary, is_rocket: bool) -> void:
	var count: int = w["count"]
	var spread: float = w["spread"]
	var muzzle := global_position + aim_dir * 22.0
	for i in count:
		var ang := randf_range(-spread, spread)
		if count > 1:
			ang = lerpf(-spread, spread, float(i) / (count - 1)) + randf_range(-3.0, 3.0)
		var dir := aim_dir.rotated(deg_to_rad(ang))
		var spd: float = w["speed"] * randf_range(0.92, 1.05)
		var b := Bullet.new().setup(muzzle, dir * spd, w["damage"], w["color"], w["size"], true)
		if is_rocket:
			b.explode_radius = w["radius"]
		Global.game.entities.add_child(b)


func _fire_laser(w: Dictionary) -> void:
	var from := global_position + aim_dir * 18.0
	var to := global_position + aim_dir * 1000.0
	var q := PhysicsRayQueryParameters2D.create(global_position, to, 1)
	var hit := get_world_2d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		to = hit["position"]
	# Луч пробивает всех врагов на линии
	for e in get_tree().get_nodes_in_group("enemies"):
		var p := Geometry2D.get_closest_point_to_segment(e.global_position, from, to)
		if p.distance_to(e.global_position) < e.radius + 10.0:
			e.take_damage(w["damage"], aim_dir)
	FX.laser(from, to, w["color"], 10.0)


func _swing(w: Dictionary) -> void:
	_slash_t = 0.18
	_slash_dir = aim_dir
	_slash_range = w["range"]
	var max_angle := deg_to_rad(75.0)
	for e in get_tree().get_nodes_in_group("enemies"):
		var to_e: Vector2 = e.global_position - global_position
		if to_e.length() < _slash_range + e.radius and absf(aim_dir.angle_to(to_e)) < max_angle:
			e.take_damage(w["damage"], to_e.normalized())
	# Меч уничтожает вражеские пули
	for b in get_tree().get_nodes_in_group("enemy_bullets"):
		var to_b: Vector2 = b.global_position - global_position
		if to_b.length() < _slash_range + 12.0 and absf(aim_dir.angle_to(to_b)) < max_angle:
			FX.burst(b.global_position, Color(0.5, 1.0, 0.5), 5, 120.0, 0.2)
			b.queue_free()


# --------- Здоровье ---------
func _regen_shield(delta: float) -> void:
	if shield >= max_shield or _since_hit < SHIELD_DELAY:
		_shield_acc = 0.0
		return
	_shield_acc += delta
	if _shield_acc >= SHIELD_REGEN:
		_shield_acc = 0.0
		shield += 1


func take_damage(amount: float, dir := Vector2.ZERO) -> void:
	if dead or _invuln > 0.0 or _dash_t > 0.0:
		return
	var dmg := int(ceil(amount))
	_since_hit = 0.0
	if shield > 0:
		var absorbed := mini(shield, dmg)
		shield -= absorbed
		dmg -= absorbed
	hp -= dmg
	_invuln = 0.8
	velocity += dir * 260.0
	FX.shake(8.0)
	FX.burst(global_position, Color(1.0, 0.3, 0.35), 12, 200.0)
	Sfx.play("hurt")
	if hp <= 0:
		hp = 0
		_die()


func _die() -> void:
	dead = true
	visible = false
	FX.burst(global_position, Color(0.3, 0.95, 1.0), 40, 380.0, 0.8, 4.0)
	FX.ring(global_position, 120.0, Color(0.3, 0.95, 1.0), 0.6)
	FX.shake(14.0)
	Sfx.play("lose")
	died.emit()


func heal(amount: int) -> void:
	hp = mini(max_hp, hp + amount)
	FX.popup(global_position + Vector2(0, -30), "+%d HP" % amount, Color(1.0, 0.4, 0.45))


func add_energy(amount: int) -> void:
	energy = mini(max_energy, energy + amount)


# --------- Отрисовка (всё рисуется кодом) ---------
func _draw() -> void:
	var col := Color(0.2, 0.95, 1.0)
	if _invuln > 0.0 and int(_anim * 20.0) % 2 == 0:
		col = Color(1, 1, 1, 0.35)
	var bob := Vector2(0, sin(_anim * 12.0) * 1.5) if velocity.length() > 30.0 else Vector2.ZERO

	# След от рывка
	if _dash_t > 0.0:
		for i in 3:
			draw_circle(-_dash_dir * (10.0 + i * 12.0), RADIUS * (0.9 - i * 0.2), Color(0.2, 0.9, 1.0, 0.25 - i * 0.07))

	# Свечение и щит
	draw_circle(bob, RADIUS * 2.0, Color(0.2, 0.9, 1.0, 0.08))
	if shield > 0:
		draw_arc(bob, RADIUS + 7.0, 0, TAU, 32, Color(0.55, 0.8, 1.0, 0.2 + 0.12 * shield), 2.0, true)

	# Корпус — шестиугольник
	var pts := PackedVector2Array()
	for i in 6:
		pts.append(bob + Vector2.from_angle(i * TAU / 6.0 + PI / 6.0) * RADIUS)
	draw_colored_polygon(pts, Color(0.02, 0.1, 0.16))
	pts.append(pts[0])
	draw_polyline(pts, col, 2.5, true)

	# Визор смотрит в сторону прицела
	var side := aim_dir.orthogonal()
	draw_line(bob + aim_dir * 5.0 + side * 6.0, bob + aim_dir * 5.0 - side * 6.0, col, 3.5, true)

	# Оружие
	var w: Dictionary = Weapons.DATA[weapons[current]]
	var wl: float = w["length"]
	draw_line(bob + aim_dir * 12.0, bob + aim_dir * (12.0 + wl), w["color"], 5.0, true)

	# Удар мечом — дуга
	if _slash_t > 0.0:
		var a := _slash_dir.angle()
		var alpha := _slash_t / 0.18
		draw_arc(Vector2.ZERO, _slash_range, a - deg_to_rad(75), a + deg_to_rad(75), 24, Color(0.5, 1.0, 0.5, alpha), 6.0, true)
		draw_arc(Vector2.ZERO, _slash_range * 0.75, a - deg_to_rad(60), a + deg_to_rad(60), 20, Color(1, 1, 1, alpha * 0.6), 3.0, true)
