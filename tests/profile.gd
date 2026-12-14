extends Node
## Поиск узкого места: по очереди отключаем группы узлов и меряем время _process. -- --profile
func _measure(label: String) -> void:
	var acc := 0.0
	var n := 0
	for i in 60:
		await get_tree().process_frame
		acc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		n += 1
	print("PROFILE %-28s process_ms=%.2f" % [label, acc / n])

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().create_timer(0.5).timeout
	Global.new_run()
	Global.quality = 1
	get_tree().change_scene_to_file("res://scenes/game.tscn")
	await get_tree().create_timer(1.5).timeout
	var g = Global.game
	await _measure("всё включено")
	var groups := {
		"HUD": [g.hud], "Touch": [g.touch], "FX": [g.fx_add, g.fx_text],
		"Entities": [g.entities], "Level": [g.level_root], "Player": [g.player],
	}
	for k in groups:
		for nd in groups[k]:
			nd.process_mode = Node.PROCESS_MODE_DISABLED
		await _measure("без " + k)
		for nd in groups[k]:
			nd.process_mode = Node.PROCESS_MODE_INHERIT
	# отдельные дети Game
	for c in g.get_children():
		var old: int = c.process_mode
		c.process_mode = Node.PROCESS_MODE_DISABLED
		await _measure("без " + c.name + " (" + c.get_class() + ")")
		c.process_mode = old
	get_tree().quit()
