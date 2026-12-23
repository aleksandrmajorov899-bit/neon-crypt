extends Node
## Глобальный синглтон (autoload).
## Хранит: рекорды (сохраняются в файл), состояние текущего забега,
## настраивает управление (InputMap) при старте игры.

const SAVE_PATH := "user://save.cfg"
const FLOOR_COUNT := 3
const FLOOR_NAMES := ["Загрузочный сектор", "Системный реестр", "Ядро ОС"]

## Герои: у каждого свои характеристики и стартовое оружие.
const HEROES := {
	"neon":    {"name": "NEON-1",      "desc": "Сбалансированный прототип", "hp": 6, "shield": 4, "energy": 200, "speed": 1.0,
		"weapon": "ping", "color": Color(0.25, 0.95, 1.0), "perk": ""},
	"scanner": {"name": "СКАНЕР",      "desc": "Хрупкий, много энергии, лазер\nи быстрый ультимейт", "hp": 4, "shield": 3, "energy": 260, "speed": 1.05,
		"weapon": "laser", "color": Color(0.85, 1.0, 0.3), "perk": "ult"},
	"wall":    {"name": "БРАНДМАУЭР",  "desc": "Танк: много HP и щита,\nмедленнее, дробовик", "hp": 9, "shield": 6, "energy": 160, "speed": 0.85,
		"weapon": "shotgun", "color": Color(1.0, 0.6, 0.2), "perk": ""},
}

## Достижения: id -> [название, описание]
const ACHIEVEMENTS := {
	"first_kill": ["Первое удаление", "Уничтожь первый вирус"],
	"combo20": ["Серийный антивирус", "Набери комбо 20"],
	"clean_room": ["Без единой царапины", "Зачисти комнату, не получив урона"],
	"ult": ["Полное сканирование", "Используй ультимейт"],
	"perks5": ["Эволюция", "Собери 5 перков за забег"],
	"barrels": ["Пиротехник", "Взорви 10 битых файлов"],
	"boss": ["ROT.exe удалён", "Победи Ядро вируса"],
	"deep": ["Глубже некуда", "Дойди до 5-го сектора"],
	"rich": ["Майнер данных", "Накопи 60 данных"],
	"all_heroes": ["Три антивируса", "Сыграй за всех героев"],
}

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
var player_state: Dictionary = {}
var data := 0           # валюта «данные» — тратится в магазине между секторами
var combo := 0          # серия убийств подряд
var combo_t := 0.0      # сколько секунд осталось, чтобы продолжить серию
const COMBO_TIME := 2.5  # HP, щит, энергия, оружие — переносится между секторами

var game: Node = null  # ссылка на текущую игровую сцену (Game)
var hero := "neon"
var endless := false            # бесконечный режим после победы
var achievements: Dictionary = {}   # id -> true
var heroes_played: Dictionary = {}
var barrels_total := 0
# Статистика забега
var stats: Dictionary = {}
var _toast_layer: CanvasLayer
# --- Лаборатория: вечная прокачка за «ядра памяти» ---
var cores := 0
var lab: Dictionary = {}
var last_cores := 0
const LAB := {
	"hp":     {"name": "Резервный сектор", "desc": "+1 к макс. целостности на старте", "max": 3, "cost": [10, 20, 30]},
	"energy": {"name": "Ёмкий аккумулятор", "desc": "+30 к макс. энергии на старте", "max": 3, "cost": [8, 16, 24]},
	"data":   {"name": "Сжатие данных", "desc": "+20% фрагментов данных", "max": 3, "cost": [12, 24, 36]},
	"ult":    {"name": "Прогретый сканер", "desc": "забег начинается с 50% заряда ультимейта", "max": 1, "cost": [25]},
	"perk":   {"name": "Предустановка", "desc": "случайный перк в начале забега", "max": 1, "cost": [40]},
	"reroll": {"name": "Второе мнение", "desc": "можно перебросить выбор перков (1 раз)", "max": 1, "cost": [30]},
}


func lab_level(id: String) -> int:
	return int(lab.get(id, 0))


func lab_cost(id: String) -> int:
	var lvl := lab_level(id)
	var costs: Array = LAB[id]["cost"]
	return -1 if lvl >= int(LAB[id]["max"]) else int(costs[lvl])


func lab_buy(id: String) -> bool:
	var c := lab_cost(id)
	if c < 0 or cores < c:
		return false
	cores -= c
	lab[id] = lab_level(id) + 1
	save_game()
	return true
var vibration := true      # настройка: вибрация
var music_volume := 0.8    # настройка: громкость музыки 0..1
var sfx_volume := 1.0      # настройка: громкость звуков 0..1
# --- Настройки (все сохраняются в файл, см. SETTING_KEYS) ---
var quality := 2             # 0 — низкое, 1 — среднее, 2 — высокое
var fixed_joystick := false  # джойстик на месте или «плавающий»
var show_fps := false
var shake_scale := 1.0       # сила тряски экрана 0..1.5
var shockwaves_on := true    # ударные волны (искажение экрана)
var damage_numbers := true   # цифры урона
var button_scale := 1.0      # размер сенсорных кнопок 0.8..1.4
var button_alpha := 0.85     # непрозрачность сенсорных кнопок
var camera_zoom := 1.35      # масштаб камеры (больше — ближе)
var fps_limit := 0           # 30 / 60 / 0 (без ограничения — по частоте экрана)
var aim_assist := true       # автоприцел на телефоне
var story_seen := false      # предыстория уже показана
var render_720 := false      # рендер в 720p и растяжение на экран (сильно экономит GPU телефона)
var difficulty := 1          # 0 — лёгкая, 1 — нормальная, 2 — хардкор

const SETTING_KEYS := ["vibration", "music_volume", "sfx_volume", "quality", "fixed_joystick", "show_fps",
	"shake_scale", "shockwaves_on", "damage_numbers", "button_scale", "button_alpha", "camera_zoom",
	"fps_limit", "aim_assist", "story_seen", "render_720", "difficulty"]
const DIFFICULTY_NAMES := ["Лёгкая", "Нормальная", "Хардкор"]
# множители сложности: здоровье врагов, скорострельность, скорость пуль, шанс лечения, очки
const DIFF := [
	{"hp": 0.75, "fire": 0.85, "bullet": 0.9, "heal": 1.5, "score": 0.75},
	{"hp": 1.0, "fire": 1.0, "bullet": 1.0, "heal": 1.0, "score": 1.0},
	{"hp": 1.45, "fire": 1.25, "bullet": 1.15, "heal": 0.55, "score": 1.6},
]


func diff(key: String) -> float:
	return DIFF[difficulty][key]
const QUALITY_NAMES := ["Низкое", "Среднее", "Высокое"]
var hitstop_until := 0     # до какого момента (мс) длится стоп-кадр
var autotest := false  # режим автотеста — ничего не сохраняем


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()
	# На телефоне и в браузере по умолчанию — среднее качество
	if OS.has_feature("mobile") or OS.has_feature("web"):
		quality = 1
		render_720 = true
	load_save()
	apply_settings()
	if OS.has_feature("web") and DisplayServer.is_touchscreen_available():
		_setup_rotate_hint()
	# Режим автотеста для разработчика: godot --path . -- --autotest
	if "--profile" in OS.get_cmdline_user_args():
		autotest = true
		add_child(load("res://tests/profile.gd").new())
	if "--mobiletest" in OS.get_cmdline_user_args():
		add_child(load("res://tests/mobile_test.gd").new())
	if "--stress" in OS.get_cmdline_user_args():
		autotest = true
		add_child(load("res://tests/stress.gd").new())
	if "--gallery" in OS.get_cmdline_user_args():
		autotest = true
		add_child(load("res://tests/gallery.gd").new())
	if "--uishots5" in OS.get_cmdline_user_args():
		autotest = true
		add_child(load("res://tests/ui_shots5.gd").new())
	if "--uishots4" in OS.get_cmdline_user_args():
		autotest = true
		add_child(load("res://tests/ui_shots4.gd").new())
	if "--uishots3" in OS.get_cmdline_user_args():
		autotest = true
		add_child(load("res://tests/ui_shots3.gd").new())
	if "--uishots2" in OS.get_cmdline_user_args():
		autotest = true
		add_child(load("res://tests/ui_shots2.gd").new())
	if "--uishots" in OS.get_cmdline_user_args():
		add_child(load("res://tests/ui_shots.gd").new())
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


## Снимаем стоп-кадр по реальному времени. Global работает всегда (даже на паузе),
## поэтому замедление не может «залипнуть».
## События Android. Движок получает их от Activity и передаёт сюда как уведомления:
##   onPause (свернули, звонок, погас экран) → NOTIFICATION_APPLICATION_PAUSED
##   системная кнопка или жест «Назад»       → NOTIFICATION_WM_GO_BACK_REQUEST
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			save_game()
			if game != null and is_instance_valid(game):
				game.hud.show_pause()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			go_back()


## Кнопка «Назад»: сначала закрываем верхнее открытое окно, иначе решает текущий экран.
func go_back() -> void:
	var opened := get_tree().get_nodes_in_group("back_button").filter(
		func(b): return b.is_visible_in_tree() and not b.is_queued_for_deletion())
	if not opened.is_empty():
		opened.back().pressed.emit()
		return
	if game != null and is_instance_valid(game):
		game.hud.on_back()
		return
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("on_back"):
		scene.on_back()


func _process(delta: float) -> void:
	if combo > 0 and not get_tree().paused:
		combo_t -= delta
		if combo_t <= 0.0:
			combo = 0
	if hitstop_until > 0 and Time.get_ticks_msec() >= hitstop_until:
		hitstop_until = 0
		Engine.time_scale = 1.0


## Нужно ли показывать сенсорное управление.
func use_touch() -> bool:
	return OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() or OS.get_environment("NC_TOUCH") != ""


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
	_bind("ultimate", [KEY_R])
	# На телефоне касание эмулирует мышь, поэтому мышиные кнопки там не назначаем,
	# иначе любое касание экрана было бы выстрелом.
	if not OS.has_feature("mobile") and not (OS.has_feature("web") and DisplayServer.is_touchscreen_available()):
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


# ---------------- Подсказка «поверните телефон» (веб-версия) ----------------
var _rotate_layer: CanvasLayer
var _paused_by_hint := false


func _setup_rotate_hint() -> void:
	_rotate_layer = CanvasLayer.new()
	_rotate_layer.layer = 100
	add_child(_rotate_layer)
	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.02, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rotate_layer.add_child(bg)
	var l := Label.new()
	l.text = "NEON CRYPT\n\nПоверните телефон\nгоризонтально"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.add_theme_font_size_override("font_size", 44)
	l.add_theme_color_override("font_color", Color(0.3, 0.92, 1.0))
	bg.add_child(l)
	get_viewport().size_changed.connect(_update_rotate_hint)
	_update_rotate_hint()


func _update_rotate_hint() -> void:
	var s := get_viewport().get_visible_rect().size
	var portrait := s.y > s.x
	_rotate_layer.visible = portrait
	if portrait and not get_tree().paused:
		get_tree().paused = true
		_paused_by_hint = true
	elif not portrait and _paused_by_hint:
		get_tree().paused = false
		_paused_by_hint = false


# ---------------- Забег ----------------
func new_run() -> void:
	floor_num = 1
	score = 0
	kills = 0
	combo = 0
	data = 0
	endless = false
	stats = {"kills_by": {}, "max_combo": 0, "damage_taken": 0, "shots": 0, "perks": 0, "rooms_clean": 0}
	heroes_played[hero] = true
	if heroes_played.size() >= 3:
		unlock("all_heroes")
	run_time = 0.0
	player_state = {}
	runs += 1


func add_score(value: int) -> void:
	score += value


## Множитель очков за серию: каждые 5 убийств подряд +1 (максимум x5).
## Фрагменты данных — валюта магазина. Подбираются с пола.
func add_data(v: int) -> void:
	data += v
	if data >= 60:
		unlock("rich")


func combo_mult() -> int:
	return mini(5, 1 + combo / 5)


## Убийство врага: серия, множитель, очки.
func add_kill(base_score: int, pos: Vector2) -> void:
	kills += 1
	unlock("first_kill")
	combo += 1
	combo_t = COMBO_TIME
	var gained := int(base_score * combo_mult() * diff("score"))
	score += gained
	# Понятные очки: над врагом всплывает «+N» (и множитель комбо, если он есть)
	FX.popup(pos + Vector2(0, -28), ("+%d" % gained) + ((" x%d" % combo_mult()) if combo_mult() > 1 else ""), Color(1.0, 0.85, 0.3), 17)
	if stats.has("max_combo"):
		stats["max_combo"] = maxi(stats["max_combo"], combo)
	if combo >= 20:
		unlock("combo20")
	if combo % 5 == 0 and combo <= 20:
		FX.popup(pos + Vector2(0, -50), "КОМБО x%d!" % combo_mult(), Color(1.0, 0.85, 0.3), 26)


func floor_name() -> String:
	if floor_num > FLOOR_NAMES.size():
		return "Глубокий сектор"
	return FLOOR_NAMES[floor_num - 1]


## Есть ли на этом этаже финальный босс (каждый 3-й сектор).
func is_boss_floor() -> bool:
	return floor_num % FLOOR_COUNT == 0


## Отметить статистику: убийство по типу врага.
func stat_kill(kind: String) -> void:
	if stats.has("kills_by"):
		stats["kills_by"][kind] = int(stats["kills_by"].get(kind, 0)) + 1


# ---------------- Достижения ----------------
func unlock(id: String) -> void:
	if achievements.has(id) or autotest:
		return
	achievements[id] = true
	save_game()
	_toast("ДОСТИЖЕНИЕ: " + ACHIEVEMENTS[id][0], ACHIEVEMENTS[id][1])
	Sfx.play("win")


## Всплывающая плашка сверху экрана (работает и в меню, и в игре).
func _toast(title: String, text: String) -> void:
	if _toast_layer == null:
		_toast_layer = CanvasLayer.new()
		_toast_layer.layer = 50
		add_child(_toast_layer)
	var panel := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.02, 0.05, 0.08, 0.95)
	st.border_color = Color(1.0, 0.85, 0.3)
	st.set_border_width_all(2)
	st.set_content_margin_all(14)
	st.shadow_color = Color(1.0, 0.85, 0.3, 0.3)
	st.shadow_size = 10
	panel.add_theme_stylebox_override("panel", st)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 22)
	t.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	box.add_child(t)
	var d := Label.new()
	d.text = text
	d.add_theme_font_size_override("font_size", 16)
	box.add_child(d)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -240
	panel.offset_right = 240
	panel.offset_top = -120
	_toast_layer.add_child(panel)
	var tw := panel.create_tween()
	tw.tween_property(panel, "offset_top", 90.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.6)
	tw.tween_property(panel, "modulate:a", 0.0, 0.4)
	tw.tween_callback(panel.queue_free)


## Завершить забег, обновить рекорды. Возвращает true, если поставлен новый рекорд.
func finish_run(won: bool) -> bool:
	# Ядра памяти за забег — тратятся в Лаборатории
	last_cores = score / 150 + data / 3 + (10 if won else 0)
	cores += last_cores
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
	cfg.set_value("progress", "achievements", achievements.keys())
	cfg.set_value("progress", "heroes_played", heroes_played.keys())
	cfg.set_value("progress", "barrels_total", barrels_total)
	cfg.set_value("progress", "cores", cores)
	cfg.set_value("progress", "lab", lab)
	for k in SETTING_KEYS:
		cfg.set_value("settings", k, get(k))
	cfg.save(SAVE_PATH)


func load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	best_score = cfg.get_value("stats", "best_score", 0)
	best_floor = cfg.get_value("stats", "best_floor", 0)
	wins = cfg.get_value("stats", "wins", 0)
	runs = cfg.get_value("stats", "runs", 0)
	for id in cfg.get_value("progress", "achievements", []):
		achievements[id] = true
	for id in cfg.get_value("progress", "heroes_played", []):
		heroes_played[id] = true
	barrels_total = cfg.get_value("progress", "barrels_total", 0)
	cores = cfg.get_value("progress", "cores", 0)
	lab = cfg.get_value("progress", "lab", {})
	for k in SETTING_KEYS:
		set(k, cfg.get_value("settings", k, get(k)))


## Применить настройки сразу (в меню и прямо во время игры).
func apply_settings() -> void:
	Engine.max_fps = fps_limit
	# 720p: мир рисуется в базовом разрешении 1280x720 и растягивается — пикселей в 2-3 раза меньше
	get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT if render_720 else Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	apply_audio()
	if game != null and is_instance_valid(game):
		game.apply_settings()


## Применить громкость к звуковым шинам Music и SFX (их создаёт sfx.gd).
func apply_audio() -> void:
	for pair in [["Music", music_volume], ["SFX", sfx_volume]]:
		var idx := AudioServer.get_bus_index(pair[0])
		if idx >= 0:
			AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(float(pair[1]), 0.001)))
			AudioServer.set_bus_mute(idx, float(pair[1]) <= 0.01)
