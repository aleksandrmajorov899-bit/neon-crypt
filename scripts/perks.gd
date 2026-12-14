class_name Perks
extends RefCounted
## Перки (улучшения) — элемент жанра roguelite.
## После зачистки боевой комнаты игрок выбирает 1 из 3 случайных перков.
## Перки копятся (у игрока словарь id -> уровень) и переносятся между секторами.

const DATA := {
	"rapid":    {"name": "Разгон процессора",  "desc": "+20% к скорострельности",              "color": Color(1.0, 0.85, 0.3), "max": 3},
	"damage":   {"name": "Оптимизация кода",   "desc": "+25% к урону",                         "color": Color(1.0, 0.35, 0.4), "max": 3},
	"speed":    {"name": "Быстрая шина",       "desc": "+15% к скорости движения",             "color": Color(0.3, 1.0, 0.6),  "max": 2},
	"maxhp":    {"name": "Резервная копия",    "desc": "+2 к макс. целостности и лечение",     "color": Color(1.0, 0.3, 0.5),  "max": 3},
	"shield":   {"name": "Брандмауэр 2.0",     "desc": "+1 щит, восстанавливается быстрее",    "color": Color(0.55, 0.8, 1.0), "max": 2},
	"economy":  {"name": "Энергосбережение",   "desc": "Оружие тратит на 30% меньше энергии",  "color": Color(0.3, 0.6, 1.0),  "max": 2},
	"ricochet": {"name": "Рикошет",            "desc": "Пули отскакивают от стен",             "color": Color(0.4, 1.0, 1.0),  "max": 2},
	"pierce":   {"name": "Сквозное сканирование", "desc": "Пули пробивают врагов насквозь",   "color": Color(0.8, 0.5, 1.0),  "max": 2},
	"multishot": {"name": "Многопоточность",   "desc": "+1 дополнительная пуля в выстреле",   "color": Color(1.0, 0.6, 0.2),  "max": 2},
	"vampire":  {"name": "Сборщик мусора",     "desc": "Каждые 8 убийств — +1 целостность",    "color": Color(0.5, 1.0, 0.4),  "max": 1},
	"dash":     {"name": "Турбо-рывок",        "desc": "Рывок перезаряжается вдвое быстрее",   "color": Color(0.3, 0.9, 1.0),  "max": 1},
	"drone":    {"name": "Дрон-помощник",      "desc": "Дрон летает рядом и стреляет сам",     "color": Color(0.5, 1.0, 0.8),  "max": 2},
	"burn":     {"name": "Термоядро",          "desc": "Попадания поджигают врагов",            "color": Color(1.0, 0.5, 0.1),  "max": 1},
	"freeze":   {"name": "Криокод",            "desc": "Попадания замедляют врагов",            "color": Color(0.6, 0.9, 1.0),  "max": 1},
	"shock":    {"name": "Электросеть",        "desc": "Шанс цепной молнии на соседей",         "color": Color(0.8, 0.8, 1.0),  "max": 2},
	"ult":      {"name": "Кэш сканера",        "desc": "Ультимейт заряжается на 50% быстрее",  "color": Color(1.0, 1.0, 1.0),  "max": 2},
	# --- Проклятые перки: сильный плюс и ощутимый минус ---
	"glass":     {"name": "Стеклянная пушка", "desc": "+60% урона", "minus": "−2 к макс. целостности", "color": Color(1.0, 0.2, 0.3), "max": 1, "cursed": true},
	"overclock": {"name": "Разгон без охлаждения", "desc": "+40% скорострельности", "minus": "перегрев после 3 с стрельбы", "color": Color(1.0, 0.45, 0.1), "max": 1, "cursed": true},
	"blood":     {"name": "Кровавая энергия", "desc": "оружие не тратит энергию", "minus": "иногда выстрел стоит 1 HP", "color": Color(0.9, 0.1, 0.2), "max": 1, "cursed": true},
	"greedy":    {"name": "Жадный алгоритм", "desc": "данных x2", "minus": "враги на 20% живучее", "color": Color(1.0, 0.8, 0.2), "max": 1, "cursed": true},
	"berserk":   {"name": "Берсерк", "desc": "чем меньше HP, тем больше урон (до x2)", "minus": "щит не восстанавливается", "color": Color(1.0, 0.3, 0.1), "max": 1, "cursed": true},
	"parasite":  {"name": "Паразит", "desc": "убийства иногда лечат", "minus": "вне боя целостность утекает", "color": Color(0.6, 0.1, 0.3), "max": 1, "cursed": true},
	"darkscan":  {"name": "Тёмное сканирование", "desc": "ультимейт вдвое сильнее и шире", "minus": "заряжается вдвое дольше", "color": Color(0.5, 0.3, 1.0), "max": 1, "cursed": true},
}

## Синергии: если собраны оба перка — включается особый бонус.
const SYNERGIES := {
	"chaos":    {"name": "Луч хаоса", "need": ["ricochet", "pierce"], "desc": "после отскока пуля ускоряется и пробивает ещё раз"},
	"swarm":    {"name": "Рой", "need": ["drone", "multishot"], "desc": "дроны стреляют веером из трёх пуль"},
	"phase":    {"name": "Фазовый щит", "need": ["dash", "shield"], "desc": "рывок восстанавливает 1 щит"},
	"pipeline": {"name": "Конвейер", "need": ["rapid", "economy"], "desc": "+20% урона"},
}


static func is_cursed(id: String) -> bool:
	return DATA[id].get("cursed", false)


## Синергии, которые станут активны, если взять перк id.
static func completes(owned: Dictionary, id: String) -> Array:
	var res: Array = []
	for sid in SYNERGIES:
		var need: Array = SYNERGIES[sid]["need"]
		if not need.has(id):
			continue
		var ok := true
		for n in need:
			if n != id and int(owned.get(n, 0)) == 0:
				ok = false
		if ok and int(owned.get(id, 0)) == 0:
			res.append(sid)
	return res


## Один случайный проклятый перк (или "" если все взяты).
static func roll_cursed(owned: Dictionary) -> String:
	var pool: Array = []
	for id in DATA:
		if is_cursed(id) and int(owned.get(id, 0)) == 0:
			pool.append(id)
	return "" if pool.is_empty() else pool.pick_random()


## Три случайных перка, которые ещё не прокачаны до максимума.
static func roll(owned: Dictionary, count := 3) -> Array:
	var pool: Array = []
	for id in DATA.keys():
		if not is_cursed(id) and int(owned.get(id, 0)) < int(DATA[id]["max"]):
			pool.append(id)
	pool.shuffle()
	return pool.slice(0, mini(count, pool.size()))
