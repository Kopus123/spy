extends Node
## The war (the user's design). While the fortress goes up, small attacks come at random, a few in the whole build;
## defending is how the mission is won. About a month before an attack a general rides in and says where he expects
## it and how sure he is (certain, pretty sure, unsure, a very low chance); the less sure, the likelier it comes
## somewhere else, or not at all. Now and then one comes with no warning. The King's soldiers (a fixed number; they
## bring their own weapons) hold what's standing, and the capital's field army usually drives raiders off.
## A held attack: the King sends money, he's pleased (a later plea goes easier), and more people settle. A lost one:
## damage to mend, what the raiders carried off, workers and townspeople killed.
## When you say the fortress is finished (어명 → 완공), a year or two passes (you can keep building, or skip ahead), a
## general warns of the big attack the same way, and the army comes, maybe with bandits on another side. Hold it and
## the mission is won; if they break into the town or people die, it's lost.
## Each fight is battle.gd; the site shows it (battle_view.gd) and calls settle() when it's over.
## Owns: when the next attack comes and what the general said, the attacks so far, finished, the outcome.

signal changed                              # something to save
signal fight(battle: RefCounted, title: String)   # an attack starts: the site shows it, then calls settle()
signal happened(event: String)              # for the letters: warned, attack_held, attack_lost, final_held, final_lost
signal ended(won: bool)                     # the big attack is over
signal got_inside(n: int)                   # how many enemies got inside: some of the workers there are wounded (Injuries)

const Battle = preload("res://missions/fortress/battle.gd")
const Treasury = preload("res://missions/fortress/treasury.gd")
const SIDES := {"north": Vector2(0, -1), "east": Vector2(1, 0), "south": Vector2(0, 1), "west": Vector2(-1, 0)}
const SIDE_EN := {"north": "north", "east": "east", "south": "south", "west": "west"}
const CONF_EN := {"certain": "certain", "sure": "pretty sure", "unsure": "unsure", "low": "very low chance"}
const GENERAL := "장군 · the general"
const MESSENGER := "전령 · the King's messenger"

var W: Dictionary                           # site.json "war": the numbers
var calendar: Node
var plan: Node3D
var construction: Node3D
var treasury: Treasury
var plea: Node
var town: Node
var crew: Node
var box: Control
var notes: Node
var gloss: Dictionary
var rng := RandomNumberGenerator.new()

var next_day := -1                          # the day the coming attack is due
var coming := {}                            # {side (where it really comes), comes, said, conf, warned, visited, final}
var raids: Array = []                       # [day, side, held, final]
var finished := false                       # you said it's finished: the big attack is coming
var outcome := ""                           # "", "won", "lost"
var battle: RefCounted                      # the fight being shown
var held_off := false                       # (the tests: no attack comes unless a test starts it)


func setup(numbers: Dictionary, the_calendar: Node, the_plan: Node3D, the_construction: Node3D, money: Treasury, the_plea: Node, the_town: Node, the_crew: Node, talk_box: Control, site_notes: Node, words: Dictionary) -> void:
	W = numbers; calendar = the_calendar; plan = the_plan; construction = the_construction; treasury = money; plea = the_plea
	town = the_town; crew = the_crew; box = talk_box; notes = site_notes; gloss = words
	rng.randomize()


func start() -> void:   # (after loading) the first attack is planned, if none is
	if next_day < 0 and outcome == "": _plan_next(W.first_after)


func new_day() -> void:   # (the calendar's day_passed) the general's visit, then the attack, when their days come
	if held_off or outcome != "" or battle != null or next_day < 0: return
	var d: int = calendar.days()
	if coming.warned and not coming.visited and d >= next_day - int(W.warn) and not box.visible: _visit()   # (not over someone else's line: the playtest never saw his, only the drop to 1×)
	if d >= next_day and (coming.visited or not coming.warned): _attack()   # (and never before he's come)


func _plan_next(within: Array, final := false) -> void:   # when it comes, where, and what the general will say
	var d: int = calendar.days()
	next_day = d + rng.randi_range(int(within[0]), int(within[1]))
	var sides := SIDES.keys(); var said: String = sides[rng.randi() % sides.size()]
	var r := rng.randf(); var conf := "certain" if r < 0.2 else "sure" if r < 0.55 else "unsure" if r < 0.85 else "low"
	var right := rng.randf() < float(W.trust[conf])
	var side := said; var comes := true
	if not right:
		if not final and rng.randf() < 0.5: comes = false   # (it doesn't come at all)
		else: side = sides.filter(func(s): return s != said)[rng.randi() % 3]
	coming = {"side": side, "comes": comes, "said": said, "conf": conf, "warned": final or rng.randf() >= float(W.unwarned), "visited": false, "final": final}
	changed.emit()


func _visit() -> void:   # the general rides in from Hanyang with his warning (the user writes his Korean; until then the bare facts, in brackets)
	coming.visited = true; changed.emit()
	var line: String = String(W.get("warn_line", ""))
	if line == "": line = "[ line to come · %s · %s%s ]" % [SIDE_EN[coming.said], CONF_EN[coming.conf], " · the big attack" if coming.final else ""]
	box.say([{"who": GENERAL, "ko": line}], "", gloss, Callable())
	notes.announce("A general rode in from Hanyang to warn you of an attack.", true)
	happened.emit("warned")


func _attack() -> void:
	if not coming.comes:   # the warning came to nothing
		raids.append([calendar.days(), "", true, false]); _plan_next(W.gap); return
	var final: bool = coming.final; var dir: Vector2 = SIDES[coming.side]
	var bands: Array = []
	if final:
		var F: Dictionary = W.final
		bands.append({"kind": "army", "n": int(F.army), "rams": int(F.rams), "cannons": int(F.cannons), "side": dir})
		var nb := rng.randi_range(int(F.bandits[0]), int(F.bandits[1]))
		if nb > 0:   # bandits too, on their own, from another side
			var other: Array = SIDES.keys().filter(func(s): return s != coming.side)
			bands.append({"kind": "bandit", "n": nb, "side": SIDES[other[rng.randi() % other.size()]]})
	else:
		var kind := "army" if rng.randf() < 0.5 else "bandit"; var n: Array = W.raid[kind]
		var size := rng.randi_range(int(n[0]), int(n[1])) * (float(W.raid_bad[1]) if rng.randf() < float(W.raid_bad[0]) else 1.0)   # (now and then a far bigger one: the really bad ones)
		bands.append({"kind": kind, "n": roundi(size), "rams": 1 if kind == "army" else 0, "side": dir})
	battle = Battle.new()
	battle.setup(_field(), {"bands": bands, "soldiers": int(W.soldiers), "field_army": 0 if final else int(W.field_army), "people": town.people}, rng.randi())
	var title := ("적군의 총공격 · the big attack" if final else ("적군 · an enemy army" if bands[0].kind == "army" else "도적 떼 · bandits")) + " — %s" % SIDE_EN[coming.side]
	changed.emit()
	fight.emit(battle, title)


func _field() -> Dictionary:   # what stands, for the fight: the walls (as far as each stretch is built), gates, towers, the market, the town
	var segs: Array = []; var gates: Array = []; var towers: Array = []; var market := {}
	for w in plan.walls:
		for k in plan.seg_count(w):
			var s: Dictionary = w.segs[k]; var b: Dictionary = construction.state_of(s); var e: Array = plan.seg_ends(w, k)
			var st: String = b.get("state", "")
			var h := 1.0 if construction.standing(s) else (float(b.done) / maxf(construction.units_of(w, k), 1) if st in ["building", "stopped"] else 0.0)
			segs.append({"id": s.id, "a": e[0], "b": e[1], "height": h, "unfinished": st in ["building", "stopped"], "harm": float(b.get("harm", 0.0))})
	for p in plan.parts:
		var b: Dictionary = construction.state_of(p); var up: bool = construction.standing(p); var at := Vector2(p.x, p.z)
		match String(p.kind):
			"gate":
				if plan.on_wall(p): gates.append({"id": p.id, "pos": at, "big": construction.is_big(p), "open": not up, "harm": float(b.get("harm", 0.0))})
			"floodgate":
				if not up: gates.append({"id": p.id, "pos": at, "big": false, "open": true})   # (a crossing with no floodgate up: the stream bed is a way in)
			"tower":
				if up: towers.append({"id": p.id, "pos": at})
			"market":
				if up and plan.inside_walls(at): market = {"id": p.id, "pos": at, "harm": float(b.get("harm", 0.0))}
	return {"segs": segs, "gates": gates, "towers": towers, "market": market, "town": _town(market), "inside": plan.inside_walls, "ring": plan.walls.any(func(w): return w.closed)}


func _town(market: Dictionary) -> Vector2:   # where the people live: round the market, or in the middle of the King's four gates
	if not market.is_empty(): return market.pos
	var c := Vector2.ZERO; var n := 0
	for p in plan.parts:
		if p.get("king", false): c += Vector2(p.x, p.z); n += 1
	return c / maxf(n, 1)


func settle() -> void:   # the fight is over (watched or skipped): what it did
	var bt: RefCounted = battle; battle = null
	if bt == null: return
	bt.run_to_end()
	var res: Dictionary = bt.result(); var final: bool = coming.final
	var hurt := {"damaged": 0, "fell": 0, "wrecked": 0}
	for id in res.harm:
		var got: String = construction.damage(int(id), float(res.harm[id]))
		if hurt.has(got): hurt[got] += 1
	var workers := mini(crew.size(), int(res.got_in) / 6)
	if workers > 0: crew.lose(workers)
	if int(res.got_in) > 0: got_inside.emit(int(res.got_in))
	if int(res.civilians_dead) > 0: town.lose(int(res.civilians_dead))
	raids.append([calendar.days(), coming.side, res.held, final])
	var what := _damage_text(hurt) + ("%d workers killed. " % workers if workers > 0 else "") + ("%d townspeople killed. " % int(res.civilians_dead) if int(res.civilians_dead) > 0 else "")
	if final:
		var won: bool = res.held and int(res.civilians_dead) == 0
		outcome = "won" if won else "lost"; next_day = -1
		notes.announce(("The fortress held: the army fell back. " if won else "The enemy broke into the town. ") + what, not won)
		happened.emit("final_held" if won else "final_lost"); changed.emit(); ended.emit(won)
		return
	if res.held:
		treasury.grant(int(W.reward)); plea.please(); town.arrive(int(W.settlers.after_win))
		notes.announce("+%s냥. %s" % [Treasury.fmt(int(W.reward)), what])
		_line(MESSENGER, "held_line", "the King sends %s냥 · he's pleased · people come to settle" % Treasury.fmt(int(W.reward)))
		happened.emit("attack_held")
	else:
		var loot := roundi(treasury.money() * float(W.loot))
		if loot > 0: treasury.pay(loot)
		notes.announce("They broke into the town and carried off %s냥. %s" % [Treasury.fmt(loot), what], true)
		happened.emit("attack_lost")
	if finished: next_day = -1; _plan_final()
	else: _plan_next(W.gap)
	changed.emit()


func _damage_text(h: Dictionary) -> String:
	var t: Array = []
	if h.damaged > 0: t.append("%d damaged, red on the map (to mend: 쌓기, pick them, then 명령하기)" % h.damaged)
	if h.fell > 0: t.append("%d brought down (build them again)" % h.fell)
	if h.wrecked > 0: t.append("%d being built were torn down part way" % h.wrecked)
	return ("Of what stands, " + ", ".join(t) + ". ") if not t.is_empty() else "Nothing was damaged. "


func declare_finished() -> void:   # 완공: from now the big attack is coming, in a year or two
	if finished: return
	finished = true; _plan_final()
	_line(MESSENGER, "finish_line", "word of 완공 reached Hanyang · the enemy will come in its own time")
	notes.announce("Keep building, or skip ahead (건너뛰기).")


func _line(who: String, key: String, facts: String) -> void:   # someone tells you something: the user's Korean line (site.json war), or until it's written the bare facts in brackets
	var line: String = String(W.get(key, ""))
	box.say([{"who": who, "ko": line if line != "" else "[ line to come · %s ]" % facts}], "", gloss, Callable())


func _plan_final() -> void:
	_plan_next(W.final.wait, true)


func skip_ahead() -> void:   # (after 완공) time passes to the general's warning, then to the attack
	if not finished or outcome != "" or next_day < 0: return
	var d: int = calendar.days()
	var to: int = next_day - int(W.warn) if coming.warned and not coming.visited else next_day
	if box.visible: box.skip()   # (you've moved on: the line that was up is done with, and the general's isn't held back by it)
	if to > d: calendar.skip(to - d)


func days_left() -> int:   # (for the button) days until the next thing happens
	return maxi(0, next_day - calendar.days())


func to_save() -> Dictionary:
	return {"war": {"next_day": next_day, "coming": coming, "raids": raids, "finished": finished, "outcome": outcome}}


func from_save(sv: Dictionary) -> void:
	var d: Dictionary = sv.get("war", {})
	next_day = int(d.get("next_day", -1)); coming = d.get("coming", {}); raids = d.get("raids", []); finished = d.get("finished", false); outcome = String(d.get("outcome", ""))
