extends Node
## Глобальный синглтон (autoload).
## Хранит: рекорды (сохраняются в файл), состояние текущего забега,
## настраивает управление (InputMap) при старте игры.

const SAVE_PATH := "user://save.cfg"
const FLOOR_COUNT := 3
const FLOOR_NAMES := ["Загрузочный сектор", "Системный реестр", "Ядро ОС"]

# --- Рекорды (сохраняются между запусками) ---
var best_score := 0
var best_floor := 0
var wins := 0
var runs := 0

# --- Текущий забег ---
var floor_num := 1
var score := 0
var kills := 0
var run_time := 0.0
var player_state: Dictionary = {}  # HP, щит, энергия, оружие — переносится между секторами

var game: Node = null  # ссылка на текущую игровую сцену (Game)
var autotest := false  # режим автотеста — ничего не сохраняем


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()
	load_save()
	# Режим автотеста для разработчика: godot --path . -- --autotest
	if "--quickshots" in OS.get_cmdline_user_args():
		autotest = true
		add_child(load("res://tests/shots.gd").new())
	if "--walltest" in OS.get_cmdline_user_args():
		autotest = true
		add_child(load("res://tests/walltest.gd").new())
	if "--autotest" in OS.get_cmdline_user_args():
		autotest = true
		var tester: Node = load("res://tests/autotest.gd").new()
		add_child(tester)


## Нужно ли показывать сенсорное управление.
func use_touch() -> bool:
	return OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()


# ---------------- Управление ----------------
func _setup_input() -> void:
	_bind("move_left", [KEY_A, KEY_LEFT])
	_bind("move_right", [KEY_D, KEY_RIGHT])
	_bind("move_up", [KEY_W, KEY_UP])
	_bind("move_down", [KEY_S, KEY_DOWN])
	_bind("fire", [KEY_J])
	_bind("dash", [KEY_SPACE, KEY_SHIFT])
	_bind("swap", [KEY_Q])
	_bind("interact", [KEY_E, KEY_F])
	_bind("pause", [KEY_ESCAPE, KEY_P])
	# На телефоне касание эмулирует мышь, поэтому мышиные кнопки там не назначаем,
	# иначе любое касание экрана было бы выстрелом.
	if not OS.has_feature("mobile"):
		_bind_mouse("fire", MOUSE_BUTTON_LEFT)
		_bind_mouse("dash", MOUSE_BUTTON_RIGHT)


func _bind(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _bind_mouse(action: String, button: MouseButton) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


# ---------------- Забег ----------------
func new_run() -> void:
	floor_num = 1
	score = 0
	kills = 0
	run_time = 0.0
	player_state = {}
	runs += 1


func add_score(value: int) -> void:
	score += value


func floor_name() -> String:
	return FLOOR_NAMES[clampi(floor_num - 1, 0, FLOOR_NAMES.size() - 1)]


## Завершить забег, обновить рекорды. Возвращает true, если поставлен новый рекорд.
func finish_run(won: bool) -> bool:
	var record := score > best_score
	if record:
		best_score = score
	best_floor = maxi(best_floor, floor_num)
	if won:
		wins += 1
	save_game()
	return record


# ---------------- Сохранение ----------------
func save_game() -> void:
	if autotest:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "best_score", best_score)
	cfg.set_value("stats", "best_floor", best_floor)
	cfg.set_value("stats", "wins", wins)
	cfg.set_value("stats", "runs", runs)
	cfg.save(SAVE_PATH)


func load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	best_score = cfg.get_value("stats", "best_score", 0)
	best_floor = cfg.get_value("stats", "best_floor", 0)
	wins = cfg.get_value("stats", "wins", 0)
	runs = cfg.get_value("stats", "runs", 0)
