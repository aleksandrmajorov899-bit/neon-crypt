extends Node
## Скриншоты блока 1: выбор героя со сложностью, перки в HUD, сборка. -- --uishots3 --shots=/папка
var dir := ""
func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			dir = a.substr(8)
	await get_tree().create_timer(1.0).timeout
	get_tree().current_scene._show_heroes()
	await get_tree().create_timer(0.5).timeout
	await _shot("heroes")
	Global.new_run()
	get_tree().change_scene_to_file("res://scenes/game.tscn")
	await get_tree().create_timer(1.5).timeout
	var g = Global.game
	for id in ["rapid", "ricochet", "drone", "damage", "maxhp"]:
		g.player.apply_perk(id)
	g.player.apply_perk("rapid")
	g.player.pick_weapon("shotgun")
	for r in g.rooms:
		if r.type == "combat":
			g.player.global_position = r.rect.get_center() + Vector2(0, 80)
			break
	g.player.max_hp = 999; g.player.hp = 999
	await get_tree().create_timer(2.4).timeout
	Input.action_press("fire")
	await get_tree().create_timer(1.2).timeout
	await _shot("combat_perks")
	Input.action_release("fire")
	g.hud.show_pause()
	g.hud._open_build()
	await get_tree().create_timer(0.4).timeout
	await _shot("build")
	get_tree().quit()
func _shot(n):
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join(n + ".png"))
