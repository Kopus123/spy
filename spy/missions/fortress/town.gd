extends Node
## The town inside the walls (the user's design: people move in as you build; with time, and faster once the King's
## market stands), fewer as it fills, up to a town's size. They're who an attack puts at risk: an enemy that breaks into the town kills people.
## Owns: how many live there. War adds settlers after a held attack and takes the dead.

signal changed                              # something to save, and the tag on the screen

var people := 0
var per_day := 4                            # settlers a day while the town is empty (site.json war.settlers)
var market_per_day := 6                     # more a day while the market stands inside the walls
var room := 2500                            # what the town fills up to (fewer come as it fills); more with the market (an estimate of the walled town
var market_room := 6000                     # then: the user asked for real-sized numbers; no count for the 1790s was found)
var _part := 0.0                            # (a settler still on the way: arrivals come in fractions as the town fills)
var has_market: Callable                    # → the market stands inside the walls


func setup(numbers: Dictionary, market: Callable) -> void:
	per_day = int(numbers.per_day); market_per_day = int(numbers.market_per_day); room = int(numbers.room); market_room = int(numbers.market_room); has_market = market


func new_day() -> void:   # (the calendar's day_passed)
	var m: bool = has_market.call()
	_part += (per_day + (market_per_day if m else 0)) * maxf(0.0, 1.0 - float(people) / (market_room if m else room))
	var n := floori(_part); _part -= n; arrive(n)


func arrive(n: int) -> void:
	if n <= 0: return
	people += n; changed.emit()


func lose(n: int) -> void:
	people = maxi(0, people - n); changed.emit()


func to_save() -> Dictionary:
	return {"town": {"people": people}}


func from_save(sv: Dictionary) -> void:
	people = int(sv.get("town", {}).get("people", 0))
