extends Node
## Галерея моделей: все враги, мини-боссы, босс и три героя. -- --gallery --shots=/папка
var dir := ""
func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			dir = a.substr(8)
	await get_tree().create_timer(0.6).timeout
	Global.new_run()
	Global.floor_num = 1
	get_tree().change_scene_to_file("res://scenes/game.tscn")
	await get_tree().create_timer(1.2).timeout
	var g = Global.game
	g.hud.visible = false
	g.player.max_hp = 999; g.player.hp = 999
	var room = g.rooms[0]
	var c: Vector2 = room.rect.get_center()
	g.player.global_position = c + Vector2(0, 150)
	g.camera.zoom = Vector2(1.25, 1.25)
	var kinds := ["bug", "trojan", "worm", "glitch", "keylogger", "rootkit", "bot", "ransomware", "turret", "phantom", "encryptor", "shard"]
	for i in kinds.size():
		var e := Enemy.new()
		e.kind = kinds[i]
		e.room = room
		e.position = c + Vector2(-250 + (i % 6) * 100, -110 + (i / 6) * 110)
		g.entities.add_child(e)
		e.stun(999.0)
		e.contact_damage = 0
	await get_tree().create_timer(1.2).timeout
	for e in g.entities.get_children():
		if e is Enemy:
			e._face = Vector2(0.7, 0.7).normalized()
	await _shot("gallery_enemies")
	for e in g.entities.get_children():
		if e is Enemy:
			e.queue_free()
	await get_tree().create_timer(0.2).timeout
	# мини-боссы и босс
	var specs := [["spam_server", -260.0], ["giant_worm", 0.0], ["boss", 260.0]]
	for sp in specs:
		var b: Enemy
		if sp[0] == "boss":
			b = Boss.new()
		else:
			b = MiniBoss.new()
			b.kind = sp[0]
		b.room = room
		b.position = c + Vector2(sp[1], -40)
		g.entities.add_child(b)
		b.stun(999.0)
		b.contact_damage = 0
	g.camera.zoom = Vector2(1.0, 1.0)
	await get_tree().create_timer(1.0).timeout
	await _shot("gallery_bosses")
	for e in g.entities.get_children():
		if e is Enemy:
			e.queue_free()
	g.camera.zoom = Vector2(2.6, 2.6)
	for h in ["neon", "scanner", "wall"]:
		Global.hero = h
		g.player.apply_hero(h, false)
		g.player.aim_dir = Vector2(1, 0.3).normalized()
		await get_tree().create_timer(0.4).timeout
		await _shot("hero_" + h)
	get_tree().quit()
func _shot(n):
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join(n + ".png"))
