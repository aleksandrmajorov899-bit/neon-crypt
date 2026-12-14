extends Node
## Стресс-тест: много врагов, постоянная стрельба; замер времени кадра. -- --stress
func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().create_timer(0.5).timeout
	Global.new_run()
	Global.floor_num = int(OS.get_environment("NC_FLOOR")) if OS.get_environment("NC_FLOOR") != "" else 3
	Global.quality = int(OS.get_environment("NC_Q")) if OS.get_environment("NC_Q") != "" else 1
	get_tree().change_scene_to_file("res://scenes/game.tscn")
	await get_tree().create_timer(1.0).timeout
	var g = Global.game
	g.player.max_hp = 99999; g.player.hp = 99999
	g.player.apply_perk("multishot"); g.player.apply_perk("drone"); g.player.apply_perk("ricochet")
	g.player.pick_weapon("smg")
	var room = null
	for r in g.rooms:
		if r.type == "combat":
			room = r
			break
	g.player.global_position = room.rect.get_center()
	g.player.reset_physics_interpolation()
	await get_tree().create_timer(0.5).timeout
	var kinds := ["bug", "trojan", "worm", "glitch", "keylogger", "rootkit", "bot", "ransomware", "turret", "phantom", "encryptor"]
	var n_en := int(OS.get_environment("NC_EN")) if OS.get_environment("NC_EN") != "" else 30
	for i in n_en:
		room.summon(kinds[i % kinds.size()], room.rect.get_center() + Vector2.from_angle(i * 0.7) * randf_range(120, 300))
	if OS.get_environment("NC_NOFIRE") == "":
		Input.action_press("fire")
	var samples: Array = []
	var phys: Array = []
	var proc: Array = []
	var t := 0.0
	while t < 15.0:
		await get_tree().process_frame
		var dt := get_process_delta_time() / maxf(Engine.time_scale, 0.01)
		t += dt
		samples.append(dt * 1000.0)
		phys.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		# поддерживаем толпу
		if n_en > 0 and g.enemies.size() < 20 and randf() < 0.05:
			room.summon(kinds.pick_random(), room.rect.get_center() + Vector2.from_angle(randf() * TAU) * 250.0)
	Input.action_release("fire")
	samples.sort(); phys.sort(); proc.sort()
	var avg := 0.0
	for v in samples: avg += v
	avg /= samples.size()
	print("STRESS frames=", samples.size(), " avg_frame_ms=%.2f p95=%.2f max=%.2f" % [avg, samples[int(samples.size() * 0.95)], samples[-1]])
	print("STRESS physics_ms p50=%.2f p95=%.2f  process_ms p50=%.2f p95=%.2f" % [phys[phys.size() / 2], phys[int(phys.size() * 0.95)], proc[proc.size() / 2], proc[int(proc.size() * 0.95)]])
	print("STRESS objects=", Performance.get_monitor(Performance.OBJECT_NODE_COUNT), " draw_calls=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	get_tree().quit()
