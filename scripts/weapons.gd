class_name Weapons
extends RefCounted
## Таблица оружия. Каждое оружие — словарь параметров.
## kind: "bullet" — обычные пули, "rocket" — ракета со взрывом,
##       "laser" — мгновенный луч, "melee" — удар по дуге.

const DATA := {
	"ping": {
		"name": "Пинг", "kind": "bullet", "cost": 0, "cooldown": 0.26,
		"damage": 3.0, "speed": 640.0, "count": 1, "spread": 4.0, "size": 5.0,
		"color": Color(0.3, 1.0, 0.9), "sfx": "shoot", "shake": 0.5, "length": 12.0,
	},
	"shotgun": {
		"name": "Брандмауэр", "kind": "bullet", "cost": 3, "cooldown": 0.65,
		"damage": 3.0, "speed": 560.0, "count": 6, "spread": 26.0, "size": 4.5,
		"color": Color(1.0, 0.55, 0.2), "sfx": "shotgun", "shake": 3.0, "length": 16.0,
	},
	"smg": {
		"name": "Флуд", "kind": "bullet", "cost": 1, "cooldown": 0.085,
		"damage": 2.0, "speed": 720.0, "count": 1, "spread": 9.0, "size": 4.0,
		"color": Color(1.0, 1.0, 0.35), "sfx": "smg", "shake": 0.6, "length": 14.0,
	},
	"laser": {
		"name": "Трассировщик", "kind": "laser", "cost": 7, "cooldown": 0.62,
		"damage": 8.0, "color": Color(1.0, 0.25, 0.9), "sfx": "laser", "shake": 2.0, "length": 18.0,
	},
	"blade": {
		"name": "Дефрагментатор", "kind": "melee", "cost": 0, "cooldown": 0.36,
		"damage": 7.0, "range": 78.0, "color": Color(0.5, 1.0, 0.5), "sfx": "blade", "shake": 1.5, "length": 22.0,
	},
	"recursion": {
		"name": "Рекурсия", "kind": "bullet", "cost": 2, "cooldown": 0.32, "rare": true,
		"damage": 4.0, "speed": 560.0, "count": 1, "spread": 3.0, "size": 6.0, "split": 3,
		"color": Color(0.9, 0.5, 1.0), "sfx": "shoot", "shake": 1.0, "length": 16.0,
	},
	"bruteforce": {
		"name": "Брутфорс", "kind": "bullet", "cost": 3, "cooldown": 0.42, "rare": true,
		"damage": 5.0, "speed": 430.0, "count": 2, "spread": 22.0, "size": 5.0, "homing": true,
		"color": Color(1.0, 0.45, 0.2), "sfx": "rocket", "shake": 1.5, "length": 18.0,
	},
	"rocket": {
		"name": "Форматтер", "kind": "rocket", "cost": 6, "cooldown": 0.85,
		"damage": 14.0, "speed": 400.0, "count": 1, "spread": 2.0, "size": 7.0, "radius": 95.0,
		"color": Color(1.0, 0.35, 0.3), "sfx": "rocket", "shake": 2.5, "length": 16.0,
	},
}


static func get_data(id: String) -> Dictionary:
	return DATA[id]


## Случайное оружие, которого ещё нет у игрока.
static func random_id(exclude: Array) -> String:
	var ids: Array = []
	for id in DATA.keys():
		if id != "ping" and not exclude.has(id):
			# редкое оружие выпадает реже и только со 2-го сектора
			if DATA[id].get("rare", false) and (Global.floor_num < 2 or randf() > 0.4):
				continue
			ids.append(id)
	if ids.is_empty():
		return "smg"
	return ids.pick_random()
