extends Node
## Скриншот магазина: -- --uishots4 --shots=/папка
var dir := ""
func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			dir = a.substr(8)
	await get_tree().create_timer(0.8).timeout
	Global.new_run()
	Global.data = 45
	get_tree().change_scene_to_file("res://scenes/game.tscn")
	await get_tree().create_timer(1.5).timeout
	var g = Global.game
	for r in g.rooms:
		if r.type == "shop":
			g.player.global_position = r.rect.get_center() + Vector2(-70, 60)
	await get_tree().create_timer(1.5).timeout
	await _shot("shop")
	g.player.interact()
	await get_tree().create_timer(0.6).timeout
	await _shot("shop_bought")
	get_tree().quit()
func _shot(n):
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join(n + ".png"))
