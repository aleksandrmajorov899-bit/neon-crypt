class_name Shop
extends RefCounted
## Комната-магазин: NPC «Брокер данных», 4 товара на постаментах,
## терминал обновления ассортимента и слот «чёрного рынка» (проклятый перк дёшево).
## Покупка — подойти к постаменту и нажать «Взять» (E / кнопка действия).

const RARITY := {
	"ping": 0, "smg": 0, "blade": 0,
	"shotgun": 1, "laser": 1, "rocket": 1,
	"recursion": 2, "bruteforce": 2,
}
const RARITY_NAMES := ["обычное", "редкое", "легендарное"]
const RARITY_COLORS := [Color(0.75, 0.85, 1.0), Color(0.3, 0.7, 1.0), Color(1.0, 0.7, 0.2)]


static func populate(room: Room) -> void:
	var c := room.rect.get_center()
	var broker := Broker.new()
	broker.position = c + Vector2(0, -110)
	Global.game.entities.add_child(broker)
	room.set_meta("broker", broker)
	_stock(room)
	var reroll := ShopItem.new()
	reroll.item = {"kind": "reroll", "name": "Обновить товар", "price": 5}
	reroll.room = room
	reroll.position = c + Vector2(-270, -110)
	Global.game.entities.add_child(reroll)


## Выставить 4 товара (старые убираются).
static func _stock(room: Room) -> void:
	for n in room.get_meta("stock", []):
		if is_instance_valid(n):
			n.queue_free()
	var c := room.rect.get_center()
	var p: Player = Global.game.player
	var items: Array = []
	# 1) оружие с редкостью
	var wid := Weapons.random_id(p.weapons)
	var rar: int = RARITY.get(wid, 1)
	items.append({"kind": "weapon", "id": wid, "name": Weapons.DATA[wid]["name"], "price": [14, 22, 34][rar], "rarity": rar})
	# 2) перк на выбор (обычный)
	var perk_opts := Perks.roll(p.perks, 1)
	if not perk_opts.is_empty():
		var pid: String = perk_opts[0]
		items.append({"kind": "perk", "id": pid, "name": Perks.DATA[pid]["name"], "price": 20})
	# 3) расходник
	var cons: Dictionary = [
		{"kind": "heal", "name": "Патч целостности", "price": 9},
		{"kind": "energy", "name": "Аккумулятор", "price": 7},
		{"kind": "ult", "name": "Модуль сканера", "price": 12},
		{"kind": "maxhp", "name": "Расширение памяти", "price": 16},
	].pick_random()
	items.append(cons)
	# 4) чёрный рынок — проклятый перк задёшево
	var cur := Perks.roll_cursed(p.perks)
	if cur != "":
		items.append({"kind": "perk", "id": cur, "name": Perks.DATA[cur]["name"], "price": 8, "black": true})
	var stock: Array = []
	for i in items.size():
		var si := ShopItem.new()
		si.item = items[i]
		si.room = room
		si.position = c + Vector2(-270 + i * 180, 70)
		Global.game.entities.add_child(si)
		stock.append(si)
	room.set_meta("stock", stock)


# =====================================================================
## Товар на постаменте.
class ShopItem extends Area2D:
	var item: Dictionary = {}
	var room: Room
	var _t := 0.0
	var _near := false
	var _rerolls := 0

	func _ready() -> void:
		collision_layer = 0
		collision_mask = 2
		var sh := CircleShape2D.new()
		sh.radius = 44.0
		var cs := CollisionShape2D.new()
		cs.shape = sh
		add_child(cs)
		z_index = 2
		body_entered.connect(func(b):
			if b is Player:
				_near = true
				b.nearby_pickup = self)
		body_exited.connect(func(b):
			if b is Player:
				_near = false
				if b.nearby_pickup == self:
					b.nearby_pickup = null)

	func _price() -> int:
		if item["kind"] == "reroll":
			return 5 + _rerolls * 5
		return int(item["price"])

	## Покупка (вызывается кнопкой «Взять»).
	func interact(p: Player) -> void:
		var price := _price()
		if Global.data < price:
			FX.popup(global_position + Vector2(0, -60), "Не хватает данных!", Color(1.0, 0.4, 0.4), 18)
			Sfx.play("empty")
			return
		Global.data -= price
		Sfx.play("pickup")
		FX.ring(global_position, 60.0, Color(1.0, 0.85, 0.3), 0.4)
		match item["kind"]:
			"reroll":
				_rerolls += 1
				Shop._stock(room)
				FX.popup(global_position + Vector2(0, -60), "Новый товар!", Color(1.0, 0.85, 0.3), 18)
				return
			"weapon":
				var pk := Pickup.new()
				pk.kind = "weapon"
				pk.weapon_id = item["id"]
				pk.position = global_position + Vector2(0, 60)
				Global.game.entities.add_child(pk)
			"perk":
				p.apply_perk(item["id"])
			"heal":
				p.hp = p.max_hp
			"energy":
				p.energy = p.max_energy
			"ult":
				p.ult = 100.0
			"maxhp":
				p.max_hp += 2
				p.hp += 2
		var broker = room.get_meta("broker", null)
		if broker != null and is_instance_valid(broker):
			broker.say(["Отличный выбор.", "Данные получены.", "Приятно иметь дело.", "Ещё что-нибудь?"].pick_random())
		if p.nearby_pickup == self:
			p.nearby_pickup = null
		queue_free()

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var kind: String = item["kind"]
		var black: bool = item.get("black", false)
		var col := Color(0.4, 1.0, 0.9)
		if kind == "weapon":
			col = Shop.RARITY_COLORS[item["rarity"]]
		elif kind == "perk":
			col = Perks.DATA[item["id"]]["color"]
		elif kind == "reroll":
			col = Color(1.0, 0.85, 0.3)
		if black:
			col = Color(0.9, 0.15, 0.25)
		# постамент
		draw_rect(Rect2(-36, 16, 72, 22), Color(0.03, 0.05, 0.08))
		draw_rect(Rect2(-36, 16, 72, 22), Color(col, 0.7), false, 2.0)
		draw_circle(Vector2(0, -8), 30.0, Color(col, 0.08 + (0.1 if _near else 0.0)))
		# предмет (парит)
		var c := Vector2(0, -12 + sin(_t * 2.5) * 4.0)
		match kind:
			"weapon":
				var a := _t
				var d := PackedVector2Array()
				for i in 4:
					d.append(c + Vector2.from_angle(a + i * TAU / 4.0) * 16.0)
				draw_colored_polygon(d, Color(Weapons.DATA[item["id"]]["color"], 0.4))
				d.append(d[0])
				draw_polyline(d, Weapons.DATA[item["id"]]["color"], 2.5, true)
			"perk":
				Icons.draw(self, item["id"], c, 14.0, col)
			"reroll":
				draw_arc(c, 14.0, 0.3 + _t * 2.0, 5.5 + _t * 2.0, 16, col, 3.0, true)
			_:
				Icons.draw(self, {"heal": "maxhp", "energy": "economy", "ult": "ult", "maxhp": "maxhp"}.get(kind, ""), c, 14.0, col)
		# подпись и цена
		var price := _price()
		var afford := Global.data >= price
		draw_string(FX.font, Vector2(-80, 58), item["name"], HORIZONTAL_ALIGNMENT_CENTER, 160, 13, Color(1, 1, 1, 0.9 if _near else 0.6))
		var sub := ""
		if kind == "weapon":
			sub = Shop.RARITY_NAMES[item["rarity"]] + " · "
		elif black:
			sub = "чёрный рынок · "
		draw_string(FX.font, Vector2(-80, 76), sub + "%d данных" % price, HORIZONTAL_ALIGNMENT_CENTER, 160, 13, Color(1.0, 0.85, 0.3) if afford else Color(1.0, 0.4, 0.4))
		if _near and kind == "perk":
			var desc: String = Perks.DATA[item["id"]]["desc"]
			if Perks.DATA[item["id"]].has("minus"):
				desc += " / − " + Perks.DATA[item["id"]]["minus"]
			draw_string(FX.font, Vector2(-120, -52), desc, HORIZONTAL_ALIGNMENT_CENTER, 240, 12, Color(col, 0.9))


## NPC «Брокер данных»: фигура в капюшоне с горящими глазами и парящими монетами-байтами.
class Broker extends Node2D:
	var _t := 0.0
	var _line := ""
	var _line_t := 0.0
	var _greeted := false

	func _ready() -> void:
		z_index = 3
		add_child(FX.make_glow(Color(1.0, 0.8, 0.3, 0.4), 80.0))

	func say(text: String) -> void:
		_line = text
		_line_t = 3.0

	func _process(delta: float) -> void:
		_t += delta
		_line_t -= delta
		var p: Player = Global.game.player
		if not _greeted and p != null and p.global_position.distance_to(global_position) < 260.0:
			_greeted = true
			say("Любые программы — за ваши данные...")
		queue_redraw()

	func _draw() -> void:
		var col := Color(1.0, 0.8, 0.3)
		var bob := Vector2(0, sin(_t * 2.0) * 3.0)
		# плащ-капюшон
		var cloak := PackedVector2Array([bob + Vector2(0, -38), bob + Vector2(26, -10), bob + Vector2(30, 34), bob + Vector2(-30, 34), bob + Vector2(-26, -10)])
		draw_colored_polygon(cloak, Color(0.06, 0.04, 0.02))
		cloak.append(cloak[0])
		draw_polyline(cloak, col, 2.5, true)
		# лицо-тьма и глаза
		draw_circle(bob + Vector2(0, -12), 13.0, Color(0, 0, 0))
		var blink := 0.0 if fmod(_t, 4.0) < 0.12 else 1.0
		draw_circle(bob + Vector2(-5, -13), 2.5 * blink, col)
		draw_circle(bob + Vector2(5, -13), 2.5 * blink, col)
		# парящие «байты»
		for i in 3:
			var a := _t * 1.5 + i * TAU / 3.0
			var bp := bob + Vector2(cos(a) * 46.0, -10 + sin(a) * 14.0)
			draw_rect(Rect2(bp - Vector2(4, 4), Vector2(8, 8)), Color(col, 0.8))
		draw_string(FX.font, Vector2(-100, 60), "БРОКЕР ДАННЫХ", HORIZONTAL_ALIGNMENT_CENTER, 200, 14, Color(col, 0.8))
		if _line_t > 0.0:
			var w := FX.font.get_string_size(_line, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 24
			var box := Rect2(Vector2(-w / 2, -86), Vector2(w, 30))
			draw_rect(box, Color(0, 0, 0, 0.75))
			draw_rect(box, Color(col, 0.8), false, 1.5)
			draw_string(FX.font, Vector2(-w / 2, -65), _line, HORIZONTAL_ALIGNMENT_CENTER, w, 16, Color(1, 1, 1, minf(1.0, _line_t)))
