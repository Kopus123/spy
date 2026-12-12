extends Node
## The town inside the walls (the user's design: people move in as you build; with time, and faster once the King's
## market stands). They're who an attack puts at risk: an enemy that breaks into the town kills people.
## Owns: how many live there. War adds settlers after a held attack and takes the dead.

signal changed                              # something to save, and the tag on the screen

var people := 0
var per_day := 3                            # settlers a day (site.json war.settlers)
var market_per_day := 8                     # more a day while the market stands inside the walls
var has_market: Callable                    # → the market stands inside the walls


func setup(numbers: Dictionary, market: Callable) -> void:
	per_day = int(numbers.per_day); market_per_day = int(numbers.market_per_day); has_market = market


func new_day() -> void:   # (the calendar's day_passed)
	arrive(per_day + (market_per_day if has_market.call() else 0))


func arrive(n: int) -> void:
	if n <= 0: return
	people += n; changed.emit()


func lose(n: int) -> void:
	people = maxi(0, people - n); changed.emit()


func to_save() -> Dictionary:
	return {"town": {"people": people}}


func from_save(sv: Dictionary) -> void:
	people = int(sv.get("town", {}).get("people", 0))
