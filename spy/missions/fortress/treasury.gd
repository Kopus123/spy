extends Node
## Treasury: the money (냥) and rice (섬) the King gave for the fortress. It's the only thing that changes them:
## anything that costs something asks can_afford() and pay()s here. It shows nothing itself; the site's HUD reads it.
## It also keeps the account the King asks about when you plead for more (plea.gd): what's been spent, how much of
## it was wasted (fines, wrong orders, what fell down), and what he's granted since the council.
## Rice (the user's design): part of every wage is paid in rice (a sack for each wage_per 냥), and the crew eats it while
## they work. With none left they stop until you buy more (buy_rice, at price 냥 a sack).

signal changed                             # money or rice went up or down

var _money := 0
var _rice := 0
var spent := 0                             # paid out, less what came back from orders called off
var wasted := 0                            # of that, thrown away: fines, the wrong job done, what was built and fell
var granted := 0                           # what the King gave on pleas (on top of the council's budget)
var wage_per := 800                        # 냥 of wages for each sack paid in rice (site.json rice; set by the site)
var price := 6                             # 냥 a sack, bought from merchants
var _eaten := 0.0                          # rice eaten, not yet a whole sack


func set_amounts(money_now: int, rice_now: int) -> void:   # a new game (the King's budget) or a loaded one
	_money = money_now; _rice = rice_now; changed.emit()


func money() -> int:
	return _money


func rice() -> int:
	return _rice


func can_afford(cost: int) -> bool:
	return cost <= _money


func pay(cost: int, waste := false) -> void:   # wages, a fine (waste), a structure's estimate (whoever calls it has already checked it can afford it)
	_money -= cost; spent += cost
	if waste: wasted += cost
	changed.emit()


func refund(n: int) -> void:   # an order called off: what wasn't done yet comes back
	_money += n; spent -= n; changed.emit()


func rice_for(wages: int) -> int:   # the rice part of these wages
	return ceili(float(wages) / wage_per)


func can_pay_wages(wages: int) -> bool:   # the money, and the rice part
	return wages <= _money and rice_for(wages) <= _rice


func pay_wages(wages: int) -> void:   # an order: the money, and the rice part
	_rice -= rice_for(wages); pay(wages)


func refund_wages(n: int) -> void:   # an order called off: its money back, and the rice part of it
	_rice += floori(float(n) / wage_per); refund(n)


func eat(sacks: float) -> void:   # the crew at work eats (whole sacks come off as they're finished)
	if _rice <= 0: return
	_eaten += sacks
	if _eaten >= 1.0:
		var n := mini(floori(_eaten), _rice); _eaten -= n; _rice -= n; changed.emit()


func buy_rice(n: int) -> bool:   # from merchants, at price a sack
	if n * price > _money: return false
	_rice += n; pay(n * price); return true


func write_off(n: int) -> void:   # money already spent on something that's gone (it fell down)
	wasted += n


func grant(n: int) -> void:   # the King gave more on a plea
	_money += n; granted += n; changed.emit()


static func fmt(v: int) -> String:   # 870000 → 870,000
	var s := str(v); var out := ""
	while s.length() > 3: out = "," + s.substr(s.length() - 3) + out; s = s.substr(0, s.length() - 3)
	return s + out


func to_save() -> Dictionary:
	return {"money": _money, "rice": _rice, "spent": spent, "wasted": wasted, "granted": granted}


func from_save(sv: Dictionary) -> void:   # (a save without them keeps what's there)
	spent = int(sv.get("spent", 0)); wasted = int(sv.get("wasted", 0)); granted = int(sv.get("granted", 0))   # (a save from before 3.23: no account kept; it starts from here)
	set_amounts(int(sv.get("money", _money)), int(sv.get("rice", _rice)))
