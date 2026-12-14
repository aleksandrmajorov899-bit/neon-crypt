class_name Game
extends Node2D
## Главная игровая сцена. Собирает всё вместе:
## уровень (Level), сущности (Entities: враги, пули, предметы, эффекты),
## игрока с камерой, HUD и сенсорное управление.
## Управляет переходами: следующий сектор, победа, поражение.

var level_root: Node2D
var entities: Node2D
var player: Player
var camera: Camera2D
var hud: HUD
var touch: TouchControls
var rooms: Array = []
var current_room: Room = null
var game_over := false
var enemies: Array = []   # кэш врагов: обновляется 1 раз за кадр физики (оптимизация)
var fx_add: Node2D        # единый рисовальщик искр, вспышек, колец (см. fx.gd)
var fx_text: Node2D       # единый рисовальщик всплывающего текста
var view_rect := Rect2()  # видимая область мира (обновляется каждый кадр)


func on_screen(p: Vector2) -> bool:
	return view_rect.has_point(p)

var _shake := 0.0
var _flash := 0.0
var _post: ShaderMaterial
var _post_rect: ColorRect
var _void_mat: ShaderMaterial
var _void_layer: CanvasLayer
var _bloom: Bloom = null
var _dark: CanvasModulate
var _waves: Array = []   # ударные волны: [мировая позиция, время, сила]


func _ready() -> void:
	Global.game = self
	process_physics_priority = -100   # обновляем кэш раньше всех остальных
	get_tree().paused = false

	level_root = Node2D.new()
	level_root.name = "Level"
	add_child(level_root)

	entities = Node2D.new()
	entities.name = "Entities"
	add_child(entities)

	var renderers := FX.create_renderers()
	fx_add = renderers[0]
	fx_text = renderers[1]
	add_child(fx_add)
	add_child(fx_text)

	player = Player.new()
	player.name = "Player"
	player.apply_hero(Global.hero, Global.player_state.is_empty())
	player.load_state(Global.player_state)
	player.died.connect(_on_player_died)
	add_child(player)

	# Камера — дочерний узел игрока, поэтому следует за ним сама
	camera = Camera2D.new()
	camera.zoom = Vector2(1.2, 1.2)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 9.0
	player.add_child(camera)

	# Общее затемнение мира: всё, что не освещено светом героя и вспышек, темнее
	_dark = CanvasModulate.new()
	_dark.color = Color(0.62, 0.64, 0.74)
	add_child(_dark)

	# Фон «цифровая бездна» — самый нижний слой
	var void_layer := CanvasLayer.new()
	void_layer.layer = -1
	add_child(void_layer)
	_void_layer = void_layer
	var void_rect := ColorRect.new()
	void_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	void_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_void_mat = ShaderMaterial.new()
	_void_mat.shader = load("res://shaders/void.gdshader")
	void_rect.material = _void_mat
	void_layer.add_child(void_rect)

	# Неоновое свечение (bloom) — см. bloom.gd

	# Пост-обработка: CanvasLayer со шейдером поверх мира, но под интерфейсом
	var post_layer := CanvasLayer.new()
	post_layer.layer = 2
	add_child(post_layer)
	_post_rect = ColorRect.new()
	var post_rect := _post_rect
	post_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post = ShaderMaterial.new()
	_post.shader = load("res://shaders/post.gdshader")
	post_rect.material = _post
	post_layer.add_child(post_rect)

	# «Пыль данных» в воздухе вокруг героя
	var dust := CPUParticles2D.new()
	dust.material = FX.add_mat
	dust.amount = 45
	dust.lifetime = 7.0
	dust.preprocess = 7.0
	dust.local_coords = false
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = Vector2(700, 420)
	dust.direction = Vector2(0, -1)
	dust.spread = 30.0
	dust.gravity = Vector2.ZERO
	dust.initial_velocity_min = 6.0
	dust.initial_velocity_max = 22.0
	dust.scale_amount_min = 1.5
	dust.scale_amount_max = 3.5
	var dust_ramp := Gradient.new()
	dust_ramp.set_color(0, Color(0.4, 0.9, 1.0, 0.0))
	dust_ramp.set_color(1, Color(0.4, 0.9, 1.0, 0.0))
	dust_ramp.add_point(0.5, Color(0.4, 0.9, 1.0, 0.35))
	dust.color_ramp = dust_ramp
	dust.z_index = 30
	player.add_child(dust)

	touch = TouchControls.new()
	add_child(touch)
	if Global.use_touch():
		player.touch = touch
	else:
		touch.visible = false

	hud = HUD.new()
	hud.game = self
	hud.player = player
	add_child(hud)

	build_floor()
	spawn_drones()
	apply_settings()


## Сгенерировать и построить текущий сектор.
func build_floor() -> void:
	for c in level_root.get_children():
		c.queue_free()
	for c in entities.get_children():
		c.queue_free()
	current_room = null
	player.nearby_pickup = null
	fx_add.clear()
	fx_text.clear()

	var pal := LevelBuilder.palette(Global.floor_num)
	RenderingServer.set_default_clear_color(pal["bg"])
	_void_mat.set_shader_parameter("tint", pal["edge"])
	_void_mat.set_shader_parameter("bg", pal["bg"])
	var layout := LevelGenerator.generate(Global.floor_num)
	rooms = LevelBuilder.build(level_root, layout, pal)
	for r in rooms:
		r.entered.connect(_on_room_entered)

	player.global_position = rooms[0].rect.get_center()
	player.reset_physics_interpolation()   # перенос — не «пролёт» через всю карту
	camera.reset_smoothing()
	hud.cinematic("СЕКТОР %d" % Global.floor_num, Global.floor_name().to_upper(), pal["edge"], 1.4)


func _on_room_entered(room: Room) -> void:
	current_room = room


## Переход в следующий сектор (вызывается порталом).
func next_floor() -> void:
	if game_over:
		return
	Sfx.play("portal")
	Global.add_score(200)
	Global.floor_num += 1
	if Global.floor_num >= 5:
		Global.unlock("deep")
	Global.player_state = player.save_state()
	player.shield = player.max_shield
	get_tree().paused = true
	hud.fade(func():
		build_floor()
		get_tree().paused = false
		hud.show_shop()
	)


## Дроны-помощники по числу уровней перка. Они дети Game (а не Entities),
## поэтому не удаляются при переходе в следующий сектор.
func spawn_drones() -> void:
	var have := 0
	for c in get_children():
		if c is Drone:
			have += 1
	for i in range(have, player.perk("drone")):
		var d := Drone.new()
		d.player = player
		d.index = i
		d.global_position = player.global_position
		add_child(d)


## После зачистки комнаты — выбор одного из трёх перков.
func offer_perks() -> void:
	await get_tree().create_timer(0.7, false).timeout
	if game_over or player.dead:
		return
	var options := Perks.roll(player.perks)
	if randf() < 0.5:
		var cursed := Perks.roll_cursed(player.perks)
		if cursed != "":
			options.append(cursed)
	if options.is_empty():
		return
	hud.show_perks(options, player.apply_perk, true)


func on_victory() -> void:
	if game_over:
		return
	game_over = true
	Global.add_score(1000)
	Global.unlock("boss")
	var record := Global.finish_run(true)
	await get_tree().create_timer(1.8).timeout
	Sfx.play("win")
	hud.show_end(true, record)


## Бесконечный режим: после победы продолжаем спускаться всё глубже.
func continue_endless() -> void:
	Global.endless = true
	game_over = false
	touch.visible = Global.use_touch()
	next_floor()


func _on_player_died() -> void:
	if game_over:
		return
	game_over = true
	var record := Global.finish_run(false)
	await get_tree().create_timer(1.5).timeout
	hud.show_end(false, record)


## Применить настройки графики (вызывается при старте и при изменении в паузе).
##   Низкое: без bloom, света, теней, фона-бездны и сканлайнов.
##   Среднее: свет героя без теней, фон-бездна, без bloom.
##   Высокое: всё, включая bloom и тени от стен.
func apply_settings() -> void:
	var q := Global.quality
	if q == 2 and _bloom == null:
		_bloom = Bloom.new()
		add_child(_bloom)
	elif q < 2 and _bloom != null:
		_bloom.queue_free()
		_bloom = null
	_dark.visible = q >= 1
	_void_layer.visible = q >= 1
	for view in level_root.get_children():
		if view is LevelView:
			view.set_detail(q >= 2)
	_post.set_shader_parameter("scanlines", 0.06 if q >= 1 else 0.0)
	player.set_quality(q)
	camera.zoom = Vector2.ONE * Global.camera_zoom
	if touch != null:
		touch._canvas.queue_redraw()


## Стоп-кадр: замедляем время почти до нуля на долю секунды.
func hitstop(duration: float) -> void:
	Engine.time_scale = 0.05
	Global.hitstop_until = maxi(Global.hitstop_until, Time.get_ticks_msec() + int(duration * 1000.0))


## Событие «Тьма»: мир почти чёрный, освещён только фонарём героя.
func set_darkness(on: bool) -> void:
	_dark.color = Color(0.18, 0.18, 0.24) if on else Color(0.62, 0.64, 0.74)
	_dark.visible = on or Global.quality >= 1


## Режим тревоги (вторая фаза босса): пол и фон краснеют, музыка ускоряется.
func set_alarm(on: bool) -> void:
	var pal := LevelBuilder.palette(Global.floor_num)
	var col: Color = Color(1.0, 0.2, 0.25) if on else pal["edge"]
	_void_mat.set_shader_parameter("tint", col)
	for view in level_root.get_children():
		if view is LevelView:
			view.set_pulse_color(col)
	Sfx.music.pitch_scale = 1.12 if on else 1.0


## Ударная волна — искажение экрана кольцом из точки мира.
func shockwave(world_pos: Vector2, strength := 1.0) -> void:
	if _waves.size() >= 4:
		_waves.pop_front()
	_waves.append([world_pos, 0.0, strength])


## Красная вспышка по краям экрана и цветовое искажение при получении урона.
func damage_flash() -> void:
	_flash = 1.0


func _exit_tree() -> void:
	Engine.time_scale = 1.0


## Оптимизация: один запрос списка врагов за кадр вместо сотен (раньше каждый враг,
## пуля и дрон спрашивали дерево сцены сами).
func _physics_process(_delta: float) -> void:
	enemies = get_tree().get_nodes_in_group("enemies")


func add_shake(amount: float) -> void:
	_shake = minf(_shake + amount, 22.0)


func _process(delta: float) -> void:
	if not game_over:
		Global.run_time += delta
	# Тряска камеры: случайное смещение, которое быстро затухает
	var real_delta := delta / maxf(Engine.time_scale, 0.01)
	_shake = move_toward(_shake, 0.0, real_delta * 40.0)
	# Плавная тряска: синусоиды вместо случайных скачков каждый кадр
	var st := Time.get_ticks_msec() * 0.001
	camera.offset = Vector2(sin(st * 47.0) + sin(st * 29.0) * 0.5, cos(st * 41.0) + cos(st * 23.0) * 0.5) * _shake * 0.67
	# Видимая область мира (для оптимизации: за её пределами не перерисовываем объекты)
	var inv := get_viewport().get_canvas_transform().affine_inverse()
	view_rect = Rect2(inv * Vector2.ZERO, get_viewport().get_visible_rect().size / get_viewport().get_canvas_transform().get_scale()).grow(120.0)
	_flash = move_toward(_flash, 0.0, real_delta * 2.5)
	_post.set_shader_parameter("flash_color", Color(1.0, 0.1, 0.2, _flash * 0.45))
	# Оптимизация: полноэкранная пост-обработка копирует весь экран — на «Среднем» и «Низком»
	# включаем её только на время вспышки урона или ударной волны
	_post_rect.visible = Global.quality == 2 or _flash > 0.01 or not _waves.is_empty()
	_post.set_shader_parameter("aberration", _flash * 0.012 + _shake * 0.0004)
	_void_mat.set_shader_parameter("cam", camera.get_screen_center_position())
	_update_waves(real_delta)


func _update_waves(dt: float) -> void:
	var vp_size := get_viewport().get_visible_rect().size
	var xf := get_viewport().canvas_transform
	var arr := PackedVector4Array()
	var alive: Array = []
	for w in _waves:
		w[1] += dt
		var t: float = w[1]
		if t < 0.6:
			alive.append(w)
			var uv: Vector2 = (xf * w[0]) / vp_size
			arr.append(Vector4(uv.x, uv.y, t * 0.75, w[2] * (1.0 - t / 0.6)))
	_waves = alive
	while arr.size() < 4:
		arr.append(Vector4.ZERO)
	_post.set_shader_parameter("waves", arr)
	_post.set_shader_parameter("aspect", vp_size.x / vp_size.y)
