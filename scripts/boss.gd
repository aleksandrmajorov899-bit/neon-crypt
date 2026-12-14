class_name Boss
extends Enemy
## Финальный босс — Ядро вируса (ROT.core).
## Наследует Enemy, но переопределяет характеристики, ИИ и отрисовку.
## Атаки сменяются по кругу (конечный автомат):
##   0 — спираль пуль, 1 — прицельный залп, 2 — призыв помощников, 3 — таран.
## При HP < 50% босс входит в «ярость»: стреляет чаще и больше.

const PATTERN_TIME := [4.0, 3.5, 1.6, 2.4, 3.6]
const PATTERN_NAMES := ["СПИРАЛЬ", "ЗАЛП", "РЕПЛИКАЦИЯ", "ТАРАН", "ЛАБИРИНТ"]

var _pattern := 0
var _pattern_t := 2.0
var _fire_t := 0.0
var _angle := 0.0
var _summoned := false
var _charge_state := 0   # 0 — замах, 1 — рывок, 2 — отдых
var _charge_t := 0.0
var _charge_dir := Vector2.ZERO
var _enraged := false
var _phase2 := false     # вторая фаза: «Раскол ядра» (HP < 30%)
var _immune_t := 0.0


func _init_stats() -> void:
	kind = "boss"
	display_name = "ЯДРО ВИРУСА  ROT.core"
	max_hp = 560.0
	hp = max_hp
	speed = 70.0
	radius = 44.0
	color = Color(1.0, 0.2, 0.75)
	score_value = 300
	contact_damage = 2
	knockback_scale = 0.0


func _ai(delta: float, player: Player) -> Vector2:
	if not _enraged and hp < max_hp * 0.5:
		_enraged = true
		color = Color(1.0, 0.15, 0.2)
		FX.ring(global_position, 200.0, color, 0.6)
		FX.shockwave(global_position, 1.5)
		FX.popup(global_position + Vector2(0, -70), "ЯРОСТЬ!", color, 28)
		Sfx.play("boss")
		FX.shake(10.0)

	if not _phase2 and hp < max_hp * 0.3:
		_start_phase2()
	if _immune_t > 0.0:
		_immune_t -= delta
		_flash = 0.5 + 0.5 * sin(_t * 25.0)
		return (room.rect.get_center() - global_position) * 2.0

	_pattern_t -= delta
	_fire_t -= delta
	var to_p := player.global_position - global_position
	var dir := to_p.normalized()
	var v := Vector2.ZERO

	match _pattern:
		0:  # Спираль: несколько вращающихся потоков пуль
			if _fire_t <= 0.0:
				_fire_t = 0.065 if _enraged else 0.09
				var arms := 4 if _enraged else 3
				for i in arms:
					_shoot(Vector2.from_angle(_angle + i * TAU / arms), 190.0, Color(1.0, 0.3, 0.8))
				_angle += 0.23
				Sfx.play("enemy_shoot", 0.02)
			v = (room.rect.get_center() - global_position) * 0.8
		1:  # Прицельный веер
			if _fire_t <= 0.0:
				_fire_t = 0.45 if _enraged else 0.7
				var n := 7 if _enraged else 5
				for i in n:
					var a := lerpf(-30.0, 30.0, float(i) / (n - 1))
					_shoot(dir.rotated(deg_to_rad(a)), 270.0)
				Sfx.play("enemy_shoot")
			v = dir.orthogonal() * speed * 1.5
		2:  # Репликация: призывает помощников
			if not _summoned:
				_summoned = true
				var alive := get_tree().get_nodes_in_group("enemies").size()
				if alive < 7:
					var kinds := ["bug", "bug", "glitch"]
					if _enraged:
						kinds.append("trojan")
					for k in kinds:
						room.summon(k, global_position + Vector2.from_angle(randf() * TAU) * 120.0)
				FX.ring(global_position, 140.0, color)
				Sfx.play("boss")
			v = -dir * speed * 0.5
		3:  # Таран: замах -> рывок -> отдых
			_charge_t -= delta
			match _charge_state:
				0:
					_charge_dir = dir
					_flash = 0.6 + 0.4 * sin(_t * 30.0)
					if _charge_t <= 0.0:
						_charge_state = 1
						_charge_t = 0.55
						Sfx.play("dash")
				1:
					v = _charge_dir * (620.0 if _enraged else 540.0)
					if _charge_t <= 0.0:
						_charge_state = 2
						_charge_t = 0.6
						FX.shake(6.0)
				2:
					v = Vector2.ZERO

		4:  # Лабиринт: расширяющиеся кольца пуль с проходом в случайном месте
			if _fire_t <= 0.0:
				_fire_t = 0.9
				var gap := randf() * TAU
				var n := 30
				for i in n:
					var a := i * TAU / n
					if absf(angle_difference(a, gap)) > 0.45:
						_shoot(Vector2.from_angle(a), 150.0, Color(1.0, 0.3, 0.35))
				Sfx.play("enemy_shoot")
			v = (room.rect.get_center() - global_position) * 1.2

	if _pattern_t <= 0.0:
		_next_pattern()
	return v


## Вторая фаза: босс на время неуязвим, раскалывается на 3 осколка, арена краснеет.
func _start_phase2() -> void:
	_phase2 = true
	_immune_t = 2.6
	_pattern = 4
	_pattern_t = PATTERN_TIME[4] + 2.6
	Global.game.hud.cinematic("РАСКОЛ ЯДРА", "ФАЗА 2 · уничтожь осколки", Color(1.0, 0.25, 0.3), 1.6)
	Global.game.set_alarm(true)
	FX.shockwave(global_position, 2.0)
	FX.ring(global_position, 260.0, Color(1.0, 0.25, 0.3), 0.7)
	FX.light(global_position, Color(1.0, 0.2, 0.3), 700.0, 2.0, 0.8)
	FX.shake(14.0)
	FX.vibrate(250)
	Sfx.play("boss")
	for i in 3:
		room.summon("shard", global_position + Vector2.from_angle(i * TAU / 3.0) * 170.0)


func take_damage(amount: float, dir := Vector2.ZERO) -> void:
	if _immune_t > 0.0:
		return
	super.take_damage(amount, dir)


func _next_pattern() -> void:
	var count := PATTERN_TIME.size() if _phase2 else PATTERN_TIME.size() - 1
	_pattern = (_pattern + 1) % count
	_pattern_t = PATTERN_TIME[_pattern]
	_fire_t = 0.3
	_summoned = false
	_charge_state = 0
	_charge_t = 0.7


## Босс ничего не роняет — за него дают награду при зачистке комнаты.
func _drop() -> void:
	for i in 12:
		_spawn_pickup("data", 3)
	FX.ring(global_position, 260.0, Color(1, 1, 1), 0.9)
	FX.burst(global_position, color, 60, 520.0, 1.0, 5.0)
	FX.shake(22.0)
	FX.flash(global_position, Color.WHITE, 400.0, 0.8)
	FX.light(global_position, Color.WHITE, 900.0, 2.5, 1.2)
	FX.vibrate(400)
	Global.game.set_alarm(false)
	FX.shockwave(global_position, 2.5)
	FX.scorch(global_position, color, 110.0)
	FX.hitstop(0.35)
	Sfx.play("explode")


func _draw() -> void:
	var col := color.lerp(Color.WHITE, _flash)
	_glow.modulate = Color(col, 0.55 + 0.25 * _flash)
	var pulse := 1.0 + sin(_t * (9.0 if _enraged else 6.0)) * 0.06
	# Тень
	draw_set_transform(Vector2(0, radius * 0.9), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, radius * 1.1, Color(0, 0, 0, 0.5))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0 + _pop * 0.06, 1.0 - _pop * 0.05))
	# Орбита из «байтов» вокруг ядра
	for i in 12:
		var a := _t * (1.2 if _enraged else 0.6) + i * TAU / 12.0
		var r := radius * 1.45 + sin(_t * 3.0 + i) * 4.0
		draw_rect(Rect2(Vector2.from_angle(a) * r - Vector2(3, 3), Vector2(6, 6)), Color(col, 0.8))
	draw_arc(Vector2.ZERO, radius * 1.45, 0, TAU, 64, Color(col, 0.2), 2.0, true)
	# Внешний вращающийся восьмиугольник
	var outer := PackedVector2Array()
	for i in 8:
		outer.append(Vector2.from_angle(_t * 0.7 + i * TAU / 8.0) * radius * pulse)
	draw_colored_polygon(outer, Color(0.12, 0.0, 0.08))
	outer.append(outer[0])
	draw_polyline(outer, col, 4.0, true)
	# Внутренний квадрат вращается в другую сторону
	var inner := PackedVector2Array()
	for i in 4:
		inner.append(Vector2.from_angle(-_t * 1.5 + i * TAU / 4.0) * radius * 0.55)
	inner.append(inner[0])
	draw_polyline(inner, Color(col, 0.8), 3.0, true)
	# Ядро
	draw_circle(Vector2.ZERO, radius * 0.25 * pulse, col)
	draw_circle(Vector2.ZERO, radius * 0.12, Color.WHITE)
	# Предупреждение о таране
	if _pattern == 3 and _charge_state == 0:
		draw_line(Vector2.ZERO, _charge_dir * 260.0, Color(1, 0.2, 0.2, 0.5), 3.0)
