extends Node
## Автотест для разработчика (в обычной игре не запускается).
## Запуск: godot --path . -- --autotest [--shots=/путь/к/папке]
## Проходит всю игру «ботом»: заходит в комнаты, добивает врагов, идёт в портал,
## побеждает босса. Печатает ход проверки и делает скриншоты (если не headless).

var _shots_dir := ""
var _errors := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_shots_dir = a.substr(8)
	_run.call_deferred()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _shot(shot_name: String) -> void:
	if _shots_dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_shots_dir.path_join(shot_name + ".png"))
	print("[shot] ", shot_name)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[ok] ", msg)
	else:
		_errors += 1
		print("[FAIL] ", msg)


func _run() -> void:
	await _wait(1.0)
	await _shot("01_menu")
	Global.new_run()
	get_tree().change_scene_to_file("res://scenes/game.tscn")
	await _wait(1.0)
	var g: Game = Global.game
	_check(g != null and g.rooms.size() >= 7, "сектор 1 сгенерирован, комнат: %d" % g.rooms.size())
	await _shot("02_start")

	for f in Global.FLOOR_COUNT:
		g = Global.game
		var p := g.player
		p.max_hp = 999
		p.hp = 999
		print("--- сектор ", Global.floor_num)
		# Сначала архив — проверим подбор оружия
		for r in g.rooms:
			if r.type == "treasure":
				p.global_position = r.rect.get_center() + Vector2(0, 40)
				await _wait(0.6)
				var before := p.weapons.size()
				p.global_position = r.rect.get_center()
				await _wait(0.3)
				p.interact()
				_check(p.weapons.size() == before + 1 or before == 2, "оружие подобрано: %s" % str(p.weapons))
				await _shot("03_treasure_f%d" % Global.floor_num)
		# Боевые комнаты
		for r in g.rooms:
			if r.type != "combat":
				continue
			await _clear_room(g, r)
		# Финальная комната
		var end_room: Room = null
		for r in g.rooms:
			if r.type == "end":
				end_room = r
		await _clear_room(g, end_room, true)
		if Global.floor_num < Global.FLOOR_COUNT:
			var cur := Global.floor_num
			p.global_position = end_room.rect.get_center()
			await _wait(1.5)
			_check(Global.floor_num == cur + 1, "переход в сектор %d" % (cur + 1))
			if Global.floor_num != cur + 1:
				for n in get_tree().get_nodes_in_group("pickups"):
					print("  pickup ", n.kind, " ", n.global_position)
				for n in Global.game.entities.get_children():
					if n is Pickup:
						print("  ent pickup ", n.kind, " ", n.global_position, " collected=", n._collected)
				print("  player ", p.global_position, " dead=", p.dead, " end cleared=", end_room.is_cleared, " in_combat=", end_room.in_combat, " paused=", get_tree().paused)
			await _wait(0.5)
			await _shot("06_floor%d" % Global.floor_num)

	await _wait(2.5)
	_check(Global.game.game_over, "победа засчитана, очки: %d" % Global.score)
	await _shot("08_victory")
	# Бесконечный режим: продолжаем после победы
	Global.game.hud._close_overlay()
	Global.game.continue_endless()
	await _wait(3.0)
	_check(Global.floor_num == 4 and Global.game.rooms.size() > 0 and Global.endless, "бесконечный режим: сектор %d" % Global.floor_num)
	print("=== АВТОТЕСТ ЗАВЕРШЁН, ошибок: ", _errors)
	get_tree().quit(1 if _errors > 0 else 0)


func _clear_room(g: Game, r: Room, is_end := false) -> void:
	var p := g.player
	p.global_position = r.rect.get_center() + Vector2(0, 60)
	await _wait(0.4)
	_check(r.in_combat, "бой начался в комнате %s (%s)" % [str(r.cell), r.type])
	var shot_taken := false
	var guard := 0
	while not r.is_cleared and guard < 400:
		guard += 1
		await _wait(0.25)
		# Игрок стреляет сам (автоприцел); дополнительно ускоряем бой
		Input.action_press("fire")
		if guard == 6 and not shot_taken:
			shot_taken = true
			await _shot("04_combat_%s_f%d" % [r.type, Global.floor_num])
		if guard > 10 and guard % 6 == 0:
			for e in get_tree().get_nodes_in_group("enemies"):
				e.take_damage(25.0 if e is Boss else 50.0, Vector2.ZERO)
	Input.action_release("fire")
	_check(r.is_cleared, "комната %s зачищена" % str(r.cell))
	if is_end:
		await _shot("05_end_f%d" % Global.floor_num)
