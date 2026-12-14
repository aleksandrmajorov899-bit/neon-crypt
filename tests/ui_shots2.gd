extends Node
## Скриншоты: предыстория, настройки в паузе, уровни качества. -- --uishots2 --shots=/папка
var dir := ""
func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			dir = a.substr(8)
	get_tree().change_scene_to_file.call_deferred("res://scenes/story.tscn")
	await get_tree().create_timer(3.0).timeout
	await _shot("story1")
	var st = get_tree().current_scene
	st._page = 2; st._t = 0.0; st._chars = 999
	await get_tree().create_timer(2.5).timeout
	await _shot("story3")
	Global.new_run()
	get_tree().change_scene_to_file("res://scenes/game.tscn")
	await get_tree().create_timer(1.5).timeout
	var g = Global.game
	for r in g.rooms:
		if r.type == "combat":
			g.player.global_position = r.rect.get_center() + Vector2(0, 80)
			break
	g.player.max_hp = 999; g.player.hp = 999
	await get_tree().create_timer(2.5).timeout
	Input.action_press("fire")
	for q in [2, 1, 0]:
		Global.quality = q
		Global.apply_settings()
		await get_tree().create_timer(0.8).timeout
		await _shot("quality%d" % q)
	Input.action_release("fire")
	g.hud.show_pause()
	await get_tree().create_timer(0.3).timeout
	g.hud._open_settings()
	await get_tree().create_timer(0.5).timeout
	await _shot("settings_pause")
	get_tree().quit()
func _shot(n):
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join(n + ".png"))
