extends Node
## The site's calendar (the user's design: a date on the site, moving in real time, about a day every 6 seconds, only
## while the game is open). The building began on 28 February 1794 (Western calendar, as the user chose). It owns the
## site's clock; everything that waits on time (the King's anger after a plea, the war) reads it from here.
## Skipping ahead (waiting for the big attack) moves the clock on in one go.

signal day_passed                           # a new day: the date on the screen

const DAY := 6.0                            # site seconds a day (the 10× and 20× speed-ups count)
const START := [1794, 2, 28]                # the first day of the work
const MONTH_DAYS := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]

var clock := 0.0                            # site seconds since the work began
var _day := -1


func tick(dt: float) -> void:
	clock += dt
	if days() != _day: _day = days(); day_passed.emit()


func skip(n_days: float) -> void:   # time passes in one go (the years before the big attack)
	clock += n_days * DAY
	_day = days(); day_passed.emit()


func days() -> int:   # whole days since the first
	return int(clock / DAY)


func date(at_days := -1) -> Array:   # [year, month, day] (now, or that many days from the start)
	var n := days() if at_days < 0 else at_days
	var y: int = START[0]; var m: int = START[1]; var d: int = START[2] + n
	while true:
		var len: int = MONTH_DAYS[m - 1] + (1 if m == 2 and _leap(y) else 0)
		if d <= len: break
		d -= len; m += 1
		if m > 12: m = 1; y += 1
	return [y, m, d]


func text(at_days := -1) -> String:   # "1794년 3월 2일"
	var t := date(at_days)
	return "%d년 %d월 %d일" % t


static func _leap(y: int) -> bool:
	return (y % 4 == 0 and y % 100 != 0) or y % 400 == 0


func to_save() -> Dictionary:
	return {"calendar": {"clock": clock}}


func from_save(sv: Dictionary) -> void:   # (a save from before the calendar kept the clock with the plea)
	clock = float(sv.get("calendar", {}).get("clock", sv.get("plea", {}).get("clock", 0.0))); _day = days()
