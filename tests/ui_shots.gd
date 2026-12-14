extends Node
## Скриншоты экранов интерфейса: -- --uishots --shots=/папка
var dir := ""
func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			dir = a.substr(8)
	await get_tree().create_timer(1.0).timeout
	var menu = get_tree().current_scene
	menu._show_heroes()
	await get_tree().create_timer(0.5).timeout
	await _shot("heroes")
	Global.hero = "wall"
	Global.new_run()
	get_tree().change_scene_to_file("res://scenes/intro.tscn")
	await get_tree().create_timer(2.5).timeout
	await _shot("intro")
	get_tree().change_scene_to_file("res://scenes/game.tscn")
	await get_tree().create_timer(2.0).timeout
	await _shot("game_start")
	var g = Global.game
	g.hud.show_perks(Perks.roll(g.player.perks), g.player.apply_perk)
	await get_tree().create_timer(0.8).timeout
	await _shot("perks")
	g.hud._close_overlay()
	get_tree().paused = false
	Global.data = 40
	g.hud.show_shop()
	await get_tree().create_timer(0.5).timeout
	await _shot("shop")
	g.hud._close_overlay()
	get_tree().paused = false
	Global.stats["kills_by"] = {"bug": 12, "trojan": 7, "worm": 3}
	g.hud.show_end(true, true)
	await get_tree().create_timer(0.5).timeout
	await _shot("end")
	get_tree().quit()
func _shot(n):
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join(n + ".png"))
