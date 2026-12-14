extends Node
## Быстрые скриншоты для проверки графики: -- --quickshots --shots=/папка
var dir := ""
func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			dir = a.substr(8)
	await get_tree().create_timer(1.2).timeout
	await _shot("menu")
	Global.new_run()
	Global.floor_num = int(OS.get_environment("NC_FLOOR")) if OS.get_environment("NC_FLOOR") != "" else 1
	get_tree().change_scene_to_file("res://scenes/game.tscn")
	await get_tree().create_timer(1.0).timeout
	var g = Global.game
	g.player.max_hp = 999
	g.player.hp = 999
	await _shot("start")
	var target = null
	for r in g.rooms:
		if r.type == ("end" if OS.get_environment("NC_END") != "" else "combat"):
			target = r
			break
	g.player.global_position = target.rect.get_center() + Vector2(0, 80)
	await get_tree().create_timer(2.2).timeout
	Input.action_press("fire")
	await get_tree().create_timer(0.7).timeout
	await _shot("combat1")
	await get_tree().create_timer(1.0).timeout
	await _shot("combat2")
	Input.action_release("fire")
	get_tree().quit()
func _shot(n):
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join(n + ".png"))
