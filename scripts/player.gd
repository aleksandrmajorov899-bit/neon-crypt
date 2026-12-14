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
var perks: Dictionary = {}     # id перка -> уровень (см. perks.gd)
var body_color := Color(0.25, 0.95, 1.0)   # цвет героя
var speed_mult := 1.0
var ult := 0.0                 # заряд ультимейта 0..100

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
var _kick := 0.0          # отдача оружия (сдвиг назад после выстрела)
var _target: Node2D = null
var _light: PointLight2D
## Дебаффы: id -> оставшееся время. slow — замедление, noise — помехи (нет автоприцела),
## lock — шифрование (нельзя сменить оружие), leak — утечка энергии.
var debuffs: Dictionary = {}
var _leak_acc := 0.0
var _push := Vector2.ZERO   # внешний толчок (воронка «утечки памяти»), учитывается при движении


## Толкнуть героя (с учётом стен — через move_and_slide, без телепортации).
func push(v: Vector2) -> void:
	_push += v
var _heat := 0.0           # перегрев (проклятый перк «Разгон без охлаждения»)
var _overheat := 0.0
var _drain_t := 10.0       # «Паразит»: утечка вне боя
const DEBUFF_INFO := {
	"slow": ["Коррозия", Color(0.45, 1.0, 0.3)],
	"noise": ["Помехи", Color(1.0, 1.0, 0.4)],
	"lock": ["Шифрование", Color(1.0, 0.3, 0.45)],
	"leak": ["Утечка", Color(0.4, 0.6, 1.0)],
}


func add_debuff(id: String, sec: float) -> void:
	if dead:
		return
	var had := debuffs.has(id)
	debuffs[id] = maxf(float(debuffs.get(id, 0.0)), sec)
	if not had and sec > 0.5:
		FX.popup(global_position + Vector2(0, -44), DEBUFF_INFO[id][0] + "!", DEBUFF_INFO[id][1], 18)


func has_debuff(id: String) -> bool:
	return debuffs.has(id)
var _target_t := 0.0
var _ghost_t := 0.0
var _thrusters: CPUParticles2D
var _glow: Sprite2D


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

	# Пятно света вокруг героя (освещает пол) и ореол корпуса
	var pool := FX.make_glow(Color(0.25, 0.85, 1.0, 0.08), 200.0)
	add_child(pool)
	# Динамический свет героя: PointLight2D с тенями от стен (LightOccluder2D)
	_light = PointLight2D.new()
	var light := _light
	light.texture = FX.glow_tex
	light.texture_scale = 7.0
	light.color = Color(0.45, 0.9, 1.0)
	light.energy = 1.1
	light.shadow_enabled = Global.quality >= 2
	light.shadow_filter = PointLight2D.SHADOW_FILTER_PCF5
	light.shadow_filter_smooth = 3.0
	light.shadow_color = Color(0, 0, 0, 0.9)
	add_child(light)
	_glow = FX.make_glow(Color(0.3, 0.9, 1.0, 0.55), 46.0)
	add_child(_glow)

	# Частицы реактивных двигателей
	_thrusters = CPUParticles2D.new()
	_thrusters.material = FX.add_mat
	_thrusters.show_behind_parent = true
	_thrusters.amount = 24
	_thrusters.lifetime = 0.35
	_thrusters.local_coords = false
	_thrusters.spread = 18.0
	_thrusters.gravity = Vector2.ZERO
	_thrusters.initial_velocity_min = 60.0
	_thrusters.initial_velocity_max = 120.0
	_thrusters.scale_amount_min = 2.0
	_thrusters.scale_amount_max = 4.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.7, 1.0, 1.0, 0.9))
	ramp.set_color(1, Color(0.1, 0.4, 1.0, 0.0))
	_thrusters.color_ramp = ramp
	add_child(_thrusters)


## Качество графики: свет героя (с 1-го уровня) и тени от стен (только 2-й).
func set_quality(q: int) -> void:
	if _light != null:
		_light.enabled = q >= 1
		_light.shadow_enabled = q >= 2


# --------- Герой ---------
## Характеристики выбранного героя (см. Global.HEROES).
func apply_hero(id: String, fresh: bool) -> void:
	var h: Dictionary = Global.HEROES[id]
	body_color = h["color"]
	speed_mult = h["speed"]
	if not fresh:
		return
	max_hp = h["hp"]
	hp = max_hp
	max_shield = h["shield"]
	shield = max_shield
	max_energy = h["energy"]
	energy = max_energy
	weapons.assign([h["weapon"]])
	current = 0
	if h["perk"] != "":
		perks[h["perk"]] = 1
	# Улучшения из Лаборатории
	max_hp += Global.lab_level("hp")
	hp = max_hp
	max_energy += 30 * Global.lab_level("energy")
	energy = max_energy
	if Global.lab_level("ult") > 0:
		ult = 50.0
	if Global.lab_level("perk") > 0:
		var opts := Perks.roll(perks, 1)
		if not opts.is_empty():
			perks[opts[0]] = perk(opts[0]) + 1


# --------- Сохранение состояния между секторами ---------
func load_state(st: Dictionary) -> void:
	if st.is_empty():
		return
	max_hp = st.get("max_hp", max_hp)
	max_shield = st.get("max_shield", max_shield)
	max_energy = st.get("max_energy", max_energy)
	hp = st["hp"]
	shield = max_shield
	energy = st["energy"]
	perks = st.get("perks", {}).duplicate()
	ult = st.get("ult", 0.0)
	weapons.assign(st["weapons"])
	current = st["current"]


func save_state() -> Dictionary:
	return {"hp": hp, "max_hp": max_hp, "max_shield": max_shield, "max_energy": max_energy, "energy": energy,
		"weapons": weapons.duplicate(), "current": current, "perks": perks.duplicate(), "ult": ult}


# --------- Перки ---------
func perk(id: String) -> int:
	return int(perks.get(id, 0))


func apply_perk(id: String) -> void:
	var new_syn := Perks.completes(perks, id)
	perks[id] = perk(id) + 1
	Global.stats["perks"] = int(Global.stats.get("perks", 0)) + 1
	for sid in new_syn:
		var sd: Dictionary = Perks.SYNERGIES[sid]
		FX.popup(global_position + Vector2(0, -70), "СИНЕРГИЯ: " + sd["name"], Color(1.0, 0.85, 0.3), 26)
		FX.ring(global_position, 160.0, Color(1.0, 0.85, 0.3), 0.6)
		Sfx.play("win")
	if Global.stats["perks"] >= 5:
		Global.unlock("perks5")
	match id:
		"maxhp":
			max_hp += 2
			hp = mini(max_hp, hp + 2)
		"shield":
			max_shield += 1
			shield = max_shield
		"drone":
			if Global.game != null:
				Global.game.spawn_drones()
		"glass":
			max_hp = maxi(1, max_hp - 2)
			hp = mini(hp, max_hp)
	var d: Dictionary = Perks.DATA[id]
	FX.popup(global_position + Vector2(0, -40), d["name"], d["color"], 22)
	FX.ring(global_position, 90.0, d["color"], 0.5)
	Sfx.play("clear")


## Попадание по врагу: статусы от перков (горение, заморозка, цепная молния).
func on_hit(e: Node) -> void:
	if not is_instance_valid(e) or not e is Enemy or e.dead:
		return
	if perk("burn") > 0:
		e.apply_status("burn")
	if perk("freeze") > 0:
		e.apply_status("freeze")
	if perk("shock") > 0 and randf() < 0.12 * perk("shock"):
		var hits := 0
		for o in Global.game.enemies:
			if hits >= 2:
				break
			if is_instance_valid(o) and o != e and not o.dead and o.global_position.distance_to(e.global_position) < 180.0:
				FX.laser(e.global_position, o.global_position, Color(0.8, 0.8, 1.0), 4.0)
				o.take_damage(4.0 * damage_mult(), Vector2.ZERO)
				hits += 1


## Активна ли синергия (собраны все нужные перки).
func has_syn(sid: String) -> bool:
	for n in Perks.SYNERGIES[sid]["need"]:
		if perk(n) == 0:
			return false
	return true


func damage_mult() -> float:
	var m := _base_damage_mult()
	if perk("glass") > 0:
		m *= 1.6
	if perk("berserk") > 0:
		m *= 1.0 + (1.0 - float(hp) / max_hp)   # до x2 при почти нулевом HP
	if has_syn("pipeline"):
		m *= 1.2
	return m


func _base_damage_mult() -> float:
	return 1.0 + 0.25 * perk("damage")


## Заряд ультимейта за убийство.
func add_ult(amount: float) -> void:
	var was_full := ult >= 100.0
	ult = minf(100.0, ult + amount * (1.0 + 0.5 * perk("ult")) * (0.5 if perk("darkscan") > 0 else 1.0))
	if ult >= 100.0 and not was_full:
		FX.popup(global_position + Vector2(0, -46), "СКАНЕР ГОТОВ!", Color.WHITE, 22)
		Sfx.play("pickup")


## Ультимейт «Полное сканирование»: волна от героя уничтожает вражеские пули,
## наносит урон всем врагам рядом и оглушает их.
func ultimate() -> void:
	if ult < 100.0 or dead:
		return
	ult = 0.0
	Global.unlock("ult")
	var dark := perk("darkscan") > 0
	var r := 650.0 * (1.4 if dark else 1.0)
	for b in get_tree().get_nodes_in_group("enemy_bullets"):
		if b.global_position.distance_to(global_position) < r:
			FX.burst(b.global_position, Color(0.6, 1.0, 1.0), 4, 100.0, 0.2)
			b.queue_free()
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.global_position.distance_to(global_position) < r:
			e.stun(1.6)
			e.take_damage(30.0 * damage_mult() * (2.0 if dark else 1.0), (e.global_position - global_position).normalized())
	FX.ring(global_position, r, Color(0.6, 1.0, 1.0), 0.7)
	FX.ring(global_position, r * 0.6, Color.WHITE, 0.5)
	FX.flash(global_position, Color(0.6, 1.0, 1.0), 500.0, 0.6)
	FX.light(global_position, Color(0.6, 1.0, 1.0), 900.0, 2.2, 0.7)
	FX.shockwave(global_position, 2.5)
	FX.shake(16.0)
	FX.hitstop(0.12)
	FX.vibrate(200)
	Sfx.play("ult")
	if Global.game != null:
		Global.game.hud.show_message("ПОЛНОЕ СКАНИРОВАНИЕ", Color(0.6, 1.0, 1.0), 1.2)


# --------- Ввод ---------
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not Global.use_touch():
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
	_kick = move_toward(_kick, 0.0, delta * 8.0)
	_since_hit += delta
	_regen_shield(delta)
	# Таймеры дебаффов
	for id in debuffs.keys():
		debuffs[id] -= delta
		if debuffs[id] <= 0.0:
			debuffs.erase(id)
	if has_debuff("leak"):
		_leak_acc += 12.0 * delta    # утечка: 12 энергии в секунду
		if _leak_acc >= 1.0:
			energy = maxi(0, energy - int(_leak_acc))
			_leak_acc -= int(_leak_acc)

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
		_dash_cd = DASH_COOLDOWN * (0.5 if perk("dash") > 0 else 1.0)
		if has_syn("phase") and shield < max_shield:
			shield += 1
		_dash_dir = move_dir
		Sfx.play("dash")
		FX.burst(global_position, Color(0.3, 0.9, 1.0), 10, 160.0, 0.3)

	velocity += _push
	_push = Vector2.ZERO
	if _dash_t > 0.0:
		_dash_t -= delta
		velocity = _dash_dir * DASH_SPEED
		_ghost_t -= delta
		if _ghost_t <= 0.0:
			_ghost_t = 0.03
			_spawn_ghost()
	else:
		velocity = velocity.lerp(input * SPEED * speed_mult * (1.0 + 0.15 * perk("speed")) * (0.6 if has_debuff("slow") else 1.0), minf(1.0, delta * 14.0))
	move_and_slide()

	# Двигатели работают при движении и бьют назад
	_thrusters.emitting = velocity.length() > 40.0
	if _thrusters.emitting:
		_thrusters.direction = -velocity.normalized()
		_thrusters.position = -velocity.normalized() * 12.0
	_glow.modulate = Color(body_color, 0.45 + 0.1 * sin(_anim * 5.0))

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

	# Ультимейт
	if Input.is_action_just_pressed("ultimate") or (touch != null and touch.consume("ult")):
		ultimate()

	# Стрельба (+ перегрев для «Разгона без охлаждения»)
	var firing := Input.is_action_pressed("fire") or (touch != null and touch.fire_held)
	if _overheat > 0.0:
		_overheat -= delta
	elif firing:
		_try_fire()
		if perk("overclock") > 0:
			_heat += delta
			if _heat > 3.0:
				_heat = 0.0
				_overheat = 1.5
				FX.popup(global_position + Vector2(0, -40), "ПЕРЕГРЕВ!", Color(1.0, 0.45, 0.1), 20)
				Sfx.play("empty")
	else:
		_heat = maxf(0.0, _heat - delta * 1.5)

	# «Паразит»: вне боя целостность медленно утекает
	if perk("parasite") > 0 and Global.game != null and (Global.game.current_room == null or not Global.game.current_room.in_combat):
		_drain_t -= delta
		if _drain_t <= 0.0:
			_drain_t = 10.0
			if hp > 1:
				hp -= 1
				FX.popup(global_position + Vector2(0, -30), "−1 HP", Color(0.6, 0.1, 0.3), 16)

	queue_redraw()


func _has_pickup() -> bool:
	return nearby_pickup != null and is_instance_valid(nearby_pickup)


func interact() -> void:
	if _has_pickup():
		nearby_pickup.interact(self)


func swap_weapon() -> void:
	if has_debuff("lock"):
		FX.popup(global_position + Vector2(0, -34), "Оружие зашифровано!", Color(1.0, 0.3, 0.45), 16)
		Sfx.play("empty")
		return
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
	if not Global.aim_assist or has_debuff("noise"):
		aim_dir = move_dir
		return
	# Автоприцел: цель ищем раз в 0.1 с (лучи — дорогие), между поисками держим старую
	_target_t -= get_physics_process_delta_time()
	if _target_t <= 0.0 or not _target_ok():
		_target_t = 0.1
		_target = _find_target()
	var target: Node2D = _target if _target_ok() else null
	if target != null:
		aim_dir = (target.global_position - global_position).normalized()
	else:
		aim_dir = move_dir


func _target_ok() -> bool:
	return _target != null and is_instance_valid(_target) and not _target.get("dead")


func _find_target() -> Node2D:
	var best: Node2D = null
	var best_d := AIM_RANGE
	for e in Global.game.enemies:
		if not is_instance_valid(e) or e.dead or e.burrowed:
			continue
		var d: float = global_position.distance_to(e.global_position)
		if d < best_d and _has_line_of_sight(e.global_position):
			best_d = d
			best = e
	# Умный прицел: бочка рядом с врагами — выгодная цель (но не если мы сами в радиусе взрыва)
	for b in get_tree().get_nodes_in_group("barrels"):
		var d: float = global_position.distance_to(b.global_position)
		if d < Barrel.BLAST * 0.9 or d > AIM_RANGE:
			continue
		var near := 0
		for e in Global.game.enemies:
			if is_instance_valid(e) and e.global_position.distance_to(b.global_position) < Barrel.BLAST * 0.9:
				near += 1
		if near == 0:
			continue
		var score := d * (0.6 if near == 1 else 0.35)   # чем больше врагов рядом, тем приоритетнее
		if score < best_d and _has_line_of_sight_to_body(b):
			best_d = score
			best = b
	return best


## Видимость до тела на слое стен (бочка сама на этом слое, поэтому сравниваем, во что попал луч).
func _has_line_of_sight_to_body(body: Node2D) -> bool:
	var q := PhysicsRayQueryParameters2D.create(global_position, body.global_position, 1)
	var hit := get_world_2d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit["collider"] == body


## Луч от игрока до точки: нет ли между ними стены (слой 1)?
func _has_line_of_sight(to: Vector2) -> bool:
	var q := PhysicsRayQueryParameters2D.create(global_position, to, 1)
	return get_world_2d().direct_space_state.intersect_ray(q).is_empty()


# --------- Стрельба ---------
func _try_fire() -> void:
	if _cooldown > 0.0:
		return
	var w: Dictionary = Weapons.DATA[weapons[current]]
	var cost: int = int(ceil(float(w["cost"]) * (1.0 - 0.3 * perk("economy"))))
	if perk("blood") > 0 and cost > 0:
		# «Кровавая энергия»: энергия не тратится, но иногда выстрел стоит здоровья
		if randf() < 0.1 and hp > 1:
			hp -= 1
			FX.popup(global_position + Vector2(0, -30), "−1 HP", Color(0.9, 0.1, 0.2), 16)
		cost = 0
	if energy < cost:
		if _no_energy_msg <= 0.0:
			FX.popup(global_position + Vector2(0, -34), "Нет энергии!", Color(0.4, 0.6, 1.0))
			Sfx.play("empty")
			_no_energy_msg = 1.0
		_cooldown = 0.25
		return
	energy -= cost
	_cooldown = float(w["cooldown"]) * pow(0.8, perk("rapid")) * (0.714 if perk("overclock") > 0 else 1.0)
	var kind: String = w["kind"]
	match kind:
		"bullet", "rocket":
			_fire_bullets(w, kind == "rocket")
		"laser":
			_fire_laser(w)
		"melee":
			_swing(w)
	Sfx.play(w["sfx"])
	# Тряска и отдача — только у тяжёлого оружия (у автомата и пистолета они давали дрожание)
	if float(w["shake"]) >= 2.0:
		FX.shake(w["shake"])
	_kick = 1.0
	if kind != "melee":
		FX.flash(global_position + aim_dir * (24.0 + float(w["length"])), w["color"], 34.0, 0.08)
		if float(w["shake"]) >= 2.0:
			velocity -= aim_dir * float(w["shake"]) * 18.0   # отдача толкает героя назад


func _fire_bullets(w: Dictionary, is_rocket: bool) -> void:
	var count: int = w["count"]
	var spread: float = w["spread"]
	if not is_rocket and perk("multishot") > 0:
		count += perk("multishot")
		spread = maxf(spread, 7.0 * count)
	var muzzle := global_position + aim_dir * 22.0
	for i in count:
		var ang := randf_range(-spread, spread)
		if count > 1:
			ang = lerpf(-spread, spread, float(i) / (count - 1)) + randf_range(-3.0, 3.0)
		var dir := aim_dir.rotated(deg_to_rad(ang))
		var spd: float = w["speed"] * randf_range(0.92, 1.05)
		var b := Bullet.new().setup(muzzle, dir * spd, float(w["damage"]) * damage_mult(), w["color"], w["size"], true)
		b.bounces = perk("ricochet")
		b.chaos = has_syn("chaos")
		b.split = w.get("split", 0)
		b.homing = w.get("homing", false)
		b.pierce = perk("pierce")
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
		if hit["collider"] != null and hit["collider"].has_method("take_damage"):
			hit["collider"].take_damage(float(w["damage"]) * damage_mult(), aim_dir)   # бочка
	# Луч пробивает всех врагов на линии
	for e in get_tree().get_nodes_in_group("enemies"):
		var p := Geometry2D.get_closest_point_to_segment(e.global_position, from, to)
		if p.distance_to(e.global_position) < e.radius + 10.0:
			e.take_damage(float(w["damage"]) * damage_mult(), aim_dir)
			on_hit(e)
	FX.laser(from, to, w["color"], 10.0)


func _swing(w: Dictionary) -> void:
	_slash_t = 0.18
	_slash_dir = aim_dir
	_slash_range = w["range"]
	var max_angle := deg_to_rad(75.0)
	for e in get_tree().get_nodes_in_group("enemies"):
		var to_e: Vector2 = e.global_position - global_position
		if to_e.length() < _slash_range + e.radius and absf(aim_dir.angle_to(to_e)) < max_angle:
			e.take_damage(float(w["damage"]) * damage_mult(), to_e.normalized())
			on_hit(e)
	# Меч уничтожает вражеские пули
	for b in get_tree().get_nodes_in_group("enemy_bullets"):
		var to_b: Vector2 = b.global_position - global_position
		if to_b.length() < _slash_range + 12.0 and absf(aim_dir.angle_to(to_b)) < max_angle:
			FX.burst(b.global_position, Color(0.5, 1.0, 0.5), 5, 120.0, 0.2)
			b.queue_free()


# --------- Здоровье ---------
func _regen_shield(delta: float) -> void:
	if shield >= max_shield or _since_hit < SHIELD_DELAY or perk("berserk") > 0:
		_shield_acc = 0.0
		return
	_shield_acc += delta
	if _shield_acc >= SHIELD_REGEN * (0.6 if perk("shield") > 0 else 1.0):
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
	Global.stats["damage_taken"] = int(Global.stats.get("damage_taken", 0)) + int(ceil(amount))
	_invuln = 0.8
	velocity += dir * 260.0
	FX.shake(9.0)
	FX.hitstop(0.07)
	FX.burst(global_position, Color(1.0, 0.3, 0.35), 14, 220.0)
	FX.flash(global_position, Color(1.0, 0.2, 0.3), 90.0, 0.25)
	FX.shockwave(global_position, 0.5)
	FX.vibrate(70)
	if Global.game != null:
		Global.game.damage_flash()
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
## «Призрак» при рывке: контур героя, который быстро гаснет.
func _spawn_ghost() -> void:
	var g := Ghost.new()
	g.position = global_position
	g.material = FX.add_mat
	Global.game.entities.add_child(g)


func _hex(center: Vector2, r: float, rot := PI / 6.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 6:
		pts.append(center + Vector2.from_angle(i * TAU / 6.0 + rot) * r)
	return pts


func _draw() -> void:
	var cyan := body_color
	var col := cyan
	var hurt := _invuln > 0.0 and int(_anim * 20.0) % 2 == 0
	if hurt:
		col = Color(1.0, 0.4, 0.45)
	var moving := velocity.length() > 30.0
	var bob := Vector2(0, sin(_anim * 14.0) * 1.5) if moving else Vector2(0, sin(_anim * 3.0) * 1.0)
	var tilt := clampf(velocity.x / SPEED, -1.0, 1.0) * 0.15

	# Тень
	draw_set_transform(Vector2(0, 15), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, RADIUS * 1.1, Color(0, 0, 0, 0.45))
	draw_set_transform(bob, tilt, Vector2.ONE * 1.3)   # модель крупнее хитбокса — видны детали

	# Щит — вращающиеся сегменты
	if shield > 0:
		for i in shield:
			var a := _anim * 1.6 + i * TAU / max_shield
			draw_arc(Vector2.ZERO, RADIUS + 8.0, a, a + TAU / max_shield * 0.7, 10, Color(0.55, 0.8, 1.0, 0.75), 2.5, true)

	# Модель героя — у каждого своя (см. _model_*)
	match Global.hero:
		"scanner": _model_scanner(col)
		"wall": _model_wall(col)
		_: _model_neon(col)

	# Оружие — у каждого своя форма
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * 1.3)
	_draw_weapon()

	# Удар мечом — дуга
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _slash_t > 0.0:
		var a := _slash_dir.angle()
		var alpha := _slash_t / 0.18
		draw_arc(Vector2.ZERO, _slash_range, a - deg_to_rad(75), a + deg_to_rad(75), 28, Color(0.5, 1.0, 0.5, alpha), 10.0 * alpha + 2.0, true)
		draw_arc(Vector2.ZERO, _slash_range * 0.8, a - deg_to_rad(60), a + deg_to_rad(60), 24, Color(1, 1, 1, alpha * 0.7), 3.0, true)


## NEON-1: робот-шестигранник — наплечники, антенна, сопла, ядро, визор.
func _model_neon(col: Color) -> void:
	var side := aim_dir.orthogonal()
	# сопла сзади
	for k: float in [-1.0, 1.0]:
		var n := -aim_dir * RADIUS * 0.8 + side * k * 6.0
		draw_rect(Rect2(n - Vector2(3, 3), Vector2(6, 6)), Color(0.1, 0.2, 0.25))
		if velocity.length() > 30.0:
			draw_circle(n - aim_dir * 4.0, 3.0 + randf() * 2.0, Color(0.5, 0.9, 1.0, 0.7))
	# наплечники
	for k: float in [-1.0, 1.0]:
		var sp := side * k * RADIUS * 0.95
		draw_colored_polygon(PackedVector2Array([sp + aim_dir * 6, sp + side * k * 6, sp - aim_dir * 6, sp - side * k * 2]), Color(0.05, 0.18, 0.24))
		draw_polyline(PackedVector2Array([sp + aim_dir * 6, sp + side * k * 6, sp - aim_dir * 6]), col, 1.5, true)
	var outer := _hex(Vector2.ZERO, RADIUS)
	draw_colored_polygon(outer, Color(0.02, 0.08, 0.13))
	draw_colored_polygon(_hex(Vector2(0, -2), RADIUS * 0.8), Color(0.04, 0.13, 0.19))
	draw_colored_polygon(_hex(Vector2.ZERO, RADIUS * 0.55), Color(0.05, 0.22, 0.3))
	outer.append(outer[0])
	draw_polyline(outer, col, 2.5, true)
	# антенна
	var ant := -aim_dir * 4.0 - side * 9.0
	draw_line(ant, ant + Vector2(0, -14), Color(col, 0.8), 1.5)
	draw_circle(ant + Vector2(0, -14), 2.0 + sin(_anim * 6.0), Color.WHITE)
	# ядро и визор
	var core_r := 3.5 + sin(_anim * 6.0) * 0.8
	draw_circle(Vector2.ZERO, core_r + 2.0, Color(col, 0.35))
	draw_circle(Vector2.ZERO, core_r, Color.WHITE)
	var v0 := aim_dir * 7.0
	draw_line(v0 + side * 8.0, v0 - side * 8.0, Color(col, 0.4), 7.0, true)
	draw_line(v0 + side * 6.5, v0 - side * 6.5, Color.WHITE, 2.5, true)


## СКАНЕР: парящий дрон — ромб, вращающаяся тарелка-радар, стабилизаторы, луч сканирования.
func _model_scanner(col: Color) -> void:
	var side := aim_dir.orthogonal()
	# стабилизаторы
	for k: float in [-1.0, 1.0]:
		var f0 := side * k * RADIUS * 0.6
		draw_polyline(PackedVector2Array([f0, f0 + side * k * 10.0 + Vector2(0, 6), f0 + side * k * 6.0 + Vector2(0, 12)]), Color(col, 0.8), 2.0, true)
	# корпус-ромб
	var body := PackedVector2Array([aim_dir * RADIUS * 1.2, side * RADIUS * 0.75, -aim_dir * RADIUS * 0.9, -side * RADIUS * 0.75])
	draw_colored_polygon(body, Color(0.06, 0.1, 0.02))
	draw_colored_polygon(PackedVector2Array([aim_dir * RADIUS * 0.8, side * RADIUS * 0.45, -aim_dir * RADIUS * 0.5, -side * RADIUS * 0.45]), Color(0.12, 0.2, 0.04))
	body.append(body[0])
	draw_polyline(body, col, 2.5, true)
	# тарелка-радар
	var dish_c := -aim_dir * 3.0 + Vector2(0, -8)
	var da := _anim * 3.0
	draw_arc(dish_c, 9.0, da, da + PI, 12, col, 2.5, true)
	draw_line(dish_c, dish_c + Vector2.from_angle(da + PI / 2) * 9.0, Color(col, 0.8), 1.5)
	draw_circle(dish_c, 2.0, Color.WHITE)
	# глаз-объектив
	draw_circle(aim_dir * 6.0, 4.5, Color(0.02, 0.05, 0.0))
	draw_circle(aim_dir * 6.0, 3.0, col)
	draw_circle(aim_dir * 7.0, 1.2, Color.WHITE)
	# луч сканирования (конус)
	var a0 := aim_dir.angle()
	var sweep := sin(_anim * 3.0) * 0.4
	draw_line(aim_dir * 8.0, aim_dir * 8.0 + Vector2.from_angle(a0 + sweep) * 40.0, Color(col, 0.18), 6.0)


## БРАНДМАУЭР: тяжёлый танк — гусеницы, броневой корпус, щит-пластина перед собой, шлем.
func _model_wall(col: Color) -> void:
	var side := aim_dir.orthogonal()
	var r := RADIUS * 1.15
	# гусеницы (траки бегут при движении)
	var roll := _anim * 30.0 * (velocity.length() / SPEED)
	for k: float in [-1.0, 1.0]:
		var tc := side * k * r * 0.85
		var tr := PackedVector2Array([tc + aim_dir * r * 0.9 + side * k * 4, tc + aim_dir * r * 0.9 - side * k * 4, tc - aim_dir * r * 0.9 - side * k * 4, tc - aim_dir * r * 0.9 + side * k * 4])
		draw_colored_polygon(tr, Color(0.08, 0.06, 0.04))
		for i in 5:
			var t := fmod(roll + i * 4.0, 20.0) / 20.0
			var p := tc + aim_dir * lerpf(r * 0.85, -r * 0.85, t)
			draw_line(p - side * 4, p + side * 4, Color(col, 0.6), 1.5)
	# корпус
	var hull := PackedVector2Array([aim_dir * r * 0.8 + side * r * 0.65, aim_dir * r * 0.8 - side * r * 0.65, -aim_dir * r * 0.8 - side * r * 0.7, -aim_dir * r * 0.8 + side * r * 0.7])
	draw_colored_polygon(hull, Color(0.12, 0.06, 0.02))
	hull.append(hull[0])
	draw_polyline(hull, col, 2.5, true)
	for k: float in [-1.0, 1.0]:
		draw_circle(-aim_dir * r * 0.5 + side * k * r * 0.45, 1.8, Color(col, 0.8))
	# шлем-купол
	draw_circle(-aim_dir * 2.0, r * 0.45, Color(0.18, 0.09, 0.03))
	draw_arc(-aim_dir * 2.0, r * 0.45, 0, TAU, 20, col, 2.0, true)
	draw_line(aim_dir * 2.0 + side * 5.0, aim_dir * 2.0 - side * 5.0, Color(1.0, 0.9, 0.6), 3.0)
	# щит-пластина перед собой (по направлению прицела)
	var sc := aim_dir * r * 1.05
	var shield := PackedVector2Array([sc + side * r * 0.9, sc + aim_dir * 5 + side * r * 0.5, sc + aim_dir * 6, sc + aim_dir * 5 - side * r * 0.5, sc - side * r * 0.9])
	draw_polyline(shield, Color(col, 0.35), 7.0, true)
	draw_polyline(shield, col, 2.5, true)


func _draw_weapon() -> void:
	var w: Dictionary = Weapons.DATA[weapons[current]]
	var c: Color = w["color"]
	var d := aim_dir
	var s := d.orthogonal()
	var base := d * (RADIUS - 2.0 - _kick * 5.0)
	var dark := Color(0.04, 0.06, 0.1)
	match weapons[current]:
		"ping":
			_quad(base - s * 4, base + d * 14 - s * 4, base + d * 14 + s * 4, base + s * 4, dark, c)
		"shotgun":
			_quad(base - s * 6, base + d * 18 - s * 6, base + d * 18 + s * 6, base + s * 6, dark, c)
			draw_line(base + d * 18 - s * 3, base + d * 22 - s * 3, c, 2.5)
			draw_line(base + d * 18 + s * 3, base + d * 22 + s * 3, c, 2.5)
		"smg":
			_quad(base - s * 3, base + d * 22 - s * 3, base + d * 22 + s * 3, base + s * 3, dark, c)
			_quad(base + d * 6 + s * 3, base + d * 11 + s * 3, base + d * 11 + s * 10, base + d * 6 + s * 10, dark, c)
		"laser":
			_quad(base - s * 4, base + d * 20 - s * 2, base + d * 20 + s * 2, base + s * 4, dark, c)
			draw_circle(base + d * 21, 4.0 + sin(_anim * 10.0), c)
		"blade":
			var tip := base + d * 34
			draw_colored_polygon(PackedVector2Array([base - s * 4, tip, base + s * 4]), Color(c, 0.35))
			draw_polyline(PackedVector2Array([base - s * 4, tip, base + s * 4]), c, 2.0, true)
			draw_line(base - s * 8, base + s * 8, Color.WHITE, 3.0)
		"recursion", "bruteforce":
			_quad(base - s * 5, base + d * 18 - s * 3, base + d * 18 + s * 3, base + s * 5, dark, c)
			draw_circle(base + d * 9, 3.5 + sin(_anim * 8.0), c)
		"rocket":
			_quad(base - s * 7, base + d * 20 - s * 7, base + d * 20 + s * 7, base + s * 7, dark, c)
			draw_circle(base + d * 20, 5.0, Color(1.0, 0.8, 0.4, 0.8))


func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, fill: Color, line: Color) -> void:
	var pts := PackedVector2Array([a, b, c, d])
	draw_colored_polygon(pts, fill)
	pts.append(a)
	draw_polyline(pts, line, 2.0, true)


class Ghost extends Node2D:
	var _t := 0.0

	func _ready() -> void:
		z_index = 4

	func _process(delta: float) -> void:
		_t += delta * 4.0
		if _t >= 1.0:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var pts := PackedVector2Array()
		for i in 7:
			pts.append(Vector2.from_angle(i * TAU / 6.0 + PI / 6.0) * 14.0 * (1.0 + _t * 0.3))
		draw_polyline(pts, Color(0.3, 0.9, 1.0, 0.6 * (1.0 - _t)), 3.0, true)
