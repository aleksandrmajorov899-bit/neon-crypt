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
	var layout := LevelGenerator.generate(Global.floor_num)
	rooms = LevelBuilder.build(level_root, layout, pal)
	for r in rooms:
		r.entered.connect(_on_room_entered)

	player.global_position = rooms[0].rect.get_center()
	camera.reset_smoothing()
	hud.show_message("СЕКТОР %d: %s" % [Global.floor_num, Global.floor_name()], pal["edge"], 2.5)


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


func add_shake(amount: float) -> void:
	_shake = minf(_shake + amount, 22.0)


func _process(delta: float) -> void:
	if not game_over:
		Global.run_time += delta
	# Тряска камеры: случайное смещение, которое быстро затухает
	_shake = move_toward(_shake, 0.0, delta * 40.0)
	camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake
