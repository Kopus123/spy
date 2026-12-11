extends Node
## Treasury: the money (냥) and rice (섬) the King gave for the fortress. It's the only thing that changes them:
## anything that costs something asks can_afford() and pay()s here. It shows nothing itself; the site's HUD reads it.

signal changed                             # money or rice went up or down

var _money := 0
var _rice := 0


func set_amounts(money_now: int, rice_now: int) -> void:   # a new game (the King's budget) or a loaded one
	_money = money_now; _rice = rice_now; changed.emit()


func money() -> int:
	return _money


func rice() -> int:
	return _rice


func can_afford(cost: int) -> bool:
	return cost <= _money


func pay(cost: int) -> void:   # wages, a fine, a structure's estimate (whoever calls it has already checked it can afford it)
	_money -= cost; changed.emit()


func refund(n: int) -> void:   # an order called off: what wasn't done yet comes back
	_money += n; changed.emit()


static func fmt(v: int) -> String:   # 870000 → 870,000
	var s := str(v); var out := ""
	while s.length() > 3: out = "," + s.substr(s.length() - 3) + out; s = s.substr(0, s.length() - 3)
	return s + out


func to_save() -> Dictionary:
	return {"money": _money, "rice": _rice}


func from_save(sv: Dictionary) -> void:   # (a save without them keeps what's there)
	set_amounts(int(sv.get("money", _money)), int(sv.get("rice", _rice)))
