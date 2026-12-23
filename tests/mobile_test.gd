extends Node
## Проверка мобильных событий: сворачивание и кнопка «Назад». -- --mobiletest
var bad := 0

func ok(cond: bool, msg: String) -> void:
	print("[ok] " if cond else "[FAIL] ", msg)
	if not cond:
		bad += 1

func wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout

func back() -> void:
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await wait(0.2)

func minimize() -> void:
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_PAUSED)
	await wait(0.2)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Global.story_seen = true
	await wait(1.0)
	var menu = get_tree().current_scene
	menu._show_settings()
	await wait(0.2)
	await back()
	ok(menu._main_box.visible, "меню: «Назад» закрывает настройки")
	menu._show_heroes()
	await wait(0.2)
	await back()
	ok(menu._main_box.visible, "меню: «Назад» закрывает выбор героя")
	Global.new_run()
	get_tree().change_scene_to_file("res://scenes/game.tscn")
	await wait(1.5)
	var hud = Global.game.hud
	DirAccess.remove_absolute(Global.SAVE_PATH)
	await minimize()
	ok(get_tree().paused and hud._overlay_kind == "pause", "игра: сворачивание ставит паузу")
	ok(FileAccess.file_exists(Global.SAVE_PATH), "игра: при сворачивании данные записаны в файл")
	await minimize()
	ok(hud._overlay_kind == "pause", "игра: повторное сворачивание не ломает паузу")
	hud._open_settings()
	await wait(0.2)
	await back()
	ok(get_tree().paused and hud._overlay.visible, "пауза: «Назад» закрывает настройки, пауза остаётся")
	hud._open_build()
	await wait(0.2)
	await back()
	ok(get_tree().paused and hud._overlay.visible, "пауза: «Назад» закрывает сборку, пауза остаётся")
	await back()
	ok(not get_tree().paused and hud._overlay == null, "пауза: «Назад» продолжает игру")
	await back()
	ok(get_tree().paused, "игра: «Назад» ставит паузу")
	await back()
	hud.show_perks(["damage", "speed"], func(_id): pass)
	await back()
	await minimize()
	ok(hud._overlay_kind == "perks" and get_tree().paused, "перки: «Назад» и сворачивание не теряют выбор")
	hud._close_overlay()
	get_tree().paused = false
	Global.game.next_floor()
	await wait(0.1)
	await minimize()
	ok(hud._overlay == null, "переход: сворачивание не открывает паузу поверх")
	await wait(2.0)
	ok(hud._overlay_kind == "shop" and get_tree().paused, "переход: после него открыт магазин, игра на паузе")
	await back()
	ok(not get_tree().paused, "магазин: «Назад» закрывает и продолжает игру")
	print("МОБИЛЬНЫЙ ТЕСТ, ошибок: ", bad)
	get_tree().quit(bad)
