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

var _shake := 0.0
var _flash := 0.0
var _post: ShaderMaterial
var _hitstop_until := 0
var _void_mat: ShaderMaterial
var _waves: Array = []   # ударные волны: [мировая позиция, время, сила]


func _ready() -> void:
	Global.game = self
	get_tree().paused = false

	level_root = Node2D.new()
	level_root.name = "Level"
	add_child(level_root)

	entities = Node2D.new()
	entities.name = "Entities"
	add_child(entities)

	player = Player.new()
	player.name = "Player"
	player.load_state(Global.player_state)
	player.died.connect(_on_player_died)
	add_child(player)

	# Камера — дочерний узел игрока, поэтому следует за ним сама
	camera = Camera2D.new()
	camera.zoom = Vector2(1.2, 1.2)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 9.0
	player.add_child(camera)

	# Фон «цифровая бездна» — самый нижний слой
	var void_layer := CanvasLayer.new()
	void_layer.layer = -1
	add_child(void_layer)
	var void_rect := ColorRect.new()
	void_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	void_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_void_mat = ShaderMaterial.new()
	_void_mat.shader = load("res://shaders/void.gdshader")
	void_rect.material = _void_mat
	void_layer.add_child(void_rect)

	# Неоновое свечение (bloom) — см. bloom.gd
	add_child(Bloom.new())

	# Пост-обработка: CanvasLayer со шейдером поверх мира, но под интерфейсом
	var post_layer := CanvasLayer.new()
	post_layer.layer = 2
	add_child(post_layer)
	var post_rect := ColorRect.new()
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


## Сгенерировать и построить текущий сектор.
func build_floor() -> void:
	for c in level_root.get_children():
		c.queue_free()
	for c in entities.get_children():
		c.queue_free()
	current_room = null
	player.nearby_pickup = null

	var pal := LevelBuilder.palette(Global.floor_num)
	RenderingServer.set_default_clear_color(pal["bg"])
	_void_mat.set_shader_parameter("tint", pal["edge"])
	_void_mat.set_shader_parameter("bg", pal["bg"])
	var layout := LevelGenerator.generate(Global.floor_num)
	rooms = LevelBuilder.build(level_root, layout, pal)
	for r in rooms:
		r.entered.connect(_on_room_entered)

	player.global_position = rooms[0].rect.get_center()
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
	Global.player_state = player.save_state()
	player.shield = player.max_shield
	get_tree().paused = true
	hud.fade(func():
		build_floor()
		get_tree().paused = false
	)


func on_victory() -> void:
	if game_over:
		return
	game_over = true
	Global.add_score(1000)
	var record := Global.finish_run(true)
	await get_tree().create_timer(1.8).timeout
	Sfx.play("win")
	hud.show_end(true, record)


func _on_player_died() -> void:
	if game_over:
		return
	game_over = true
	var record := Global.finish_run(false)
	await get_tree().create_timer(1.5).timeout
	hud.show_end(false, record)


## Стоп-кадр: замедляем время почти до нуля на долю секунды.
func hitstop(duration: float) -> void:
	Engine.time_scale = 0.05
	_hitstop_until = maxi(_hitstop_until, Time.get_ticks_msec() + int(duration * 1000.0))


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


func add_shake(amount: float) -> void:
	_shake = minf(_shake + amount, 22.0)


func _process(delta: float) -> void:
	if not game_over:
		Global.run_time += delta
	# Тряска камеры: случайное смещение, которое быстро затухает
	# Окончание стоп-кадра (по реальному времени, т.к. delta сейчас замедлена)
	if _hitstop_until > 0 and Time.get_ticks_msec() >= _hitstop_until:
		_hitstop_until = 0
		Engine.time_scale = 1.0
	var real_delta := delta / maxf(Engine.time_scale, 0.01)
	_shake = move_toward(_shake, 0.0, real_delta * 40.0)
	camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake
	_flash = move_toward(_flash, 0.0, real_delta * 2.5)
	_post.set_shader_parameter("flash_color", Color(1.0, 0.1, 0.2, _flash * 0.45))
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
