extends Node
## Injuries (the user's design): workers hurt on the site. A fall when working high (the higher, the likelier), a trench
## flooding on the men in it, wounds when the enemy gets inside, sickness on short rations or with no day off. Each is light
## (back in a few days), bad (weeks) or the worst (he never works again: hired back with 구하다, like the dead); a doctor is
## paid each time. The foreman says it (the user's lines; until they're written, the bare facts in brackets).
## It owns: the work days since the crew's last day off, and the lines still to tell. Who's hurt, and for how long, is the
## crew's (crew.gd: hurt, heal, retire). The site calls fell, flooded, wounded and rest_day; new_day on the calendar's day.

signal changed                             # something to save

const Crew = preload("res://missions/fortress/crew.gd")
const Treasury = preload("res://missions/fortress/treasury.gd")
const Calendar = preload("res://missions/fortress/calendar.gd")
const TalkBox = preload("res://gui/talk_box.gd")
const F := "십장 · the foreman"
const WHAT := {"fall": "a worker fell from the wall", "flood": "the trench flooded on a worker", "battle": "a worker wounded in the attack", "sick": "a worker is sick", "cold": "a worker sick from the cold (no bed in a shed)", "wet": "a worker sick from the wet (no bed in a shed)"}

var I: Dictionary                          # site.json's injuries: the odds, the days, the doctor's fees, the lines
var crew: Crew
var treasury: Treasury
var calendar: Calendar
var box: TalkBox
var gloss: Dictionary
var rice_a_day := 0.0                      # sacks one worker eats in a day at work
var since_rest := 0                        # work days since the last day off
var told_tired := false
var resting := false                       # (a day off is passing: it doesn't count as a work day)
var last_day := 0
var to_tell: Array = []                    # the foreman's lines waiting for the box to be free
var rng := RandomNumberGenerator.new()
var held_off := false                      # (the tests: nobody's hurt by chance unless a test says so)


func setup(data: Dictionary, the_crew: Crew, money: Treasury, cal: Calendar, talk_box: TalkBox, words: Dictionary, eat_a_day: float) -> void:
	I = data; crew = the_crew; treasury = money; calendar = cal; box = talk_box; gloss = words; rice_a_day = eat_a_day
	last_day = calendar.days(); rng.randomize()
	box.closed.connect(func(): _tell.call_deferred())   # (after whatever the closing line led to)


func fell(at: Vector3, piece: String, h: float) -> void:   # a load set in place (a wall's height, or a gate's, tower's…): the higher, the likelier a fall
	var m := h if h >= 0.0 else float(I.part_m.get(piece, 0.0))
	var p := float(I.fall_per_m) * maxf(0.0, m - float(I.safe_m))
	if held_off or p <= 0.0 or rng.randf() >= p: return
	var who: Dictionary = {}; var bd := INF   # the one setting it: at the work, nearest
	for w in crew.workers:
		if w.state != "c_place": continue
		var d: float = (w.node as Node3D).position.distance_to(at)
		if d < bd: bd = d; who = w
	if not who.is_empty(): _hurt(who, "fall")


func flooded(cells: Array) -> void:   # water came into these trench cells: the men digging there may be caught
	if held_off: return
	for w in crew.workers:
		if not w.state in ["go", "work"]: continue
		if (w.cells as Array).any(func(c): return cells.has(c)) and rng.randf() < float(I.flood_chance): _hurt(w, "flood")


func wounded(got_in: int) -> void:   # the enemy got inside: some of the workers caught are wounded (the dead are the war's)
	if held_off: return
	var pool := crew.workers.filter(func(w): return not w.get("doomed", false) and int(w.get("hurt", 0)) <= 0)
	for k in got_in / int(I.wounded_per):
		if pool.is_empty(): return
		var i := rng.randi() % pool.size(); _hurt(pool[i], "battle"); pool.remove_at(i)


func exposed(n: int, p: float, why: String) -> void:   # (the weather) n with no bed in a shed, out in the cold or the wet: each may get sick
	if held_off or n <= 0: return
	var pool := crew.workers.filter(func(w): return not w.get("doomed", false) and int(w.get("hurt", 0)) <= 0)
	for k in mini(n, pool.size()):
		var i := rng.randi() % pool.size(); var w: Dictionary = pool[i]; pool.remove_at(i)
		if rng.randf() < p: _hurt(w, why)


func rest_day() -> void:   # the foreman gave the crew a day off: the day that passes now isn't a work day
	resting = true


func new_day() -> void:   # (the calendar's day) the hurt get better; a work day without rest tires them; short rations make them sick
	var d := calendar.days(); var gone := d - last_day; last_day = d
	if gone <= 0: return
	crew.heal(gone)
	if resting or gone > 2:   # a day off (or the years skipped after 완공, with nobody working): rested
		if resting: _say("rested", "the crew had a day off")
		resting = false; since_rest = 0; told_tired = false
		changed.emit(); return
	since_rest += gone; changed.emit()
	if since_rest >= int(I.rest_free) and not told_tired and not held_off: told_tired = true; _say("tired", "the crew is tired: no day off for %d days" % since_rest)
	var p := clampf(float(I.tired_per_day) * (since_rest - int(I.rest_free)), 0.0, float(I.tired_max))
	if treasury.rice() < crew.able() * rice_a_day * float(I.short_days): p += float(I.short_chance)   # (less than a week's rice: short rations)
	if held_off or p <= 0.0: return
	for w in crew.workers.duplicate():
		if not w.get("doomed", false) and int(w.get("hurt", 0)) <= 0 and rng.randf() < p: _hurt(w, "sick")


func _hurt(w: Dictionary, cause: String) -> void:   # how bad, the doctor, and the foreman tells you
	if w.get("doomed", false) or int(w.get("hurt", 0)) > 0: return
	var o: Array = I.odds["sick" if cause in ["cold", "wet"] else cause]; var r := rng.randf()
	var how := "light" if r < float(o[0]) else "bad" if r < float(o[0]) + float(o[1]) else "worst"
	var fee := mini(int(I.doctor[how]), treasury.money()); treasury.pay(fee)
	if how == "worst": crew.retire(w)
	else: crew.hurt(w, int(I.days[how]))
	_say(cause, "%s · %s · the doctor %d냥" % [WHAT[cause], "he'll never work again" if how == "worst" else "back in %d days" % int(I.days[how]), fee])
	changed.emit()


func _say(key: String, facts: String) -> void:
	var line := String(I.lines.get(key, ""))
	to_tell.append({"who": F, "ko": line if line != "" else "[ line to come · %s ]" % facts})
	_tell()


func _tell() -> void:   # the lines waiting, once nobody else is talking
	if to_tell.is_empty() or box.visible: return
	var said := to_tell.duplicate(); to_tell.clear()
	box.say(said, "", gloss, Callable())


func to_save() -> Dictionary:
	return {"injuries": {"since_rest": since_rest, "told_tired": told_tired}}


func from_save(sv: Dictionary) -> void:
	var s: Dictionary = sv.get("injuries", {})
	since_rest = int(s.get("since_rest", 0)); told_tired = bool(s.get("told_tired", false)); last_day = calendar.days()
