extends Node
## Проверка попаданий: пули игрока бьют врагов и стены, пули врагов бьют игрока.
func _ready():
	await get_tree().process_frame
	Global.new_run()
	get_tree().change_scene_to_file("res://scenes/game.tscn")
	await get_tree().create_timer(0.8).timeout
	var g = Global.game
	var p = g.player
	var r = g.rooms[0]
	var e := Enemy.new()
	e.kind = "worm"
	e.position = p.global_position + Vector2(150, 0)
	g.entities.add_child(e)
	await get_tree().create_timer(0.5).timeout
	var hp0: float = e.hp
	var b := Bullet.new().setup(p.global_position + Vector2(30, 0), Vector2(600, 0), 3.0, Color.WHITE, 4.0, true)
	g.entities.add_child(b)
	await get_tree().create_timer(0.5).timeout
	print("ENEMY HIT: ", e.hp < hp0, " hp ", hp0, " -> ", e.hp)
	e.queue_free()
	var shield0: int = p.shield
	var eb := Bullet.new().setup(p.global_position + Vector2(-60, 0), Vector2(300, 0), 1.0, Color.RED, 5.0, false)
	g.entities.add_child(eb)
	await get_tree().create_timer(0.5).timeout
	print("PLAYER HIT: ", p.shield < shield0)
	var wb := Bullet.new().setup(p.global_position, Vector2(0, -700), 1.0, Color.WHITE, 4.0, true)
	wb.position.x += 120
	g.entities.add_child(wb)
	await get_tree().create_timer(0.8).timeout
	print("WALL STOP: ", not is_instance_valid(wb))
	get_tree().quit()
