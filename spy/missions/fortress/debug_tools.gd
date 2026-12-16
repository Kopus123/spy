extends Control
## Debug tools (the user's: test any feature without playing up to it): DEBUG on the site opens a panel of shortcuts, a tab
## per part of the game. The first time, the site goes on from a copy of your save in a file of its own, so whatever you do
## here never touches the real one; "Leave debug" (or closing the app) goes back to it.
## Like the tests and the bench, it may look anywhere in the site and set what it needs: no system knows it's there. Each
## shortcut sets the situation up and then lets the game's own code run, so what you see is the real feature.
## Chance events (raids, the King) stay off in debug, so nothing interrupts; Surprises turns them back on.

const SAVE := "user://hwaseong_debug_save.json"
const Plea = preload("res://missions/fortress/plea.gd")
const STEP_S := 4.0 / 30.0                  # one step of the fast-forward (the tests use the same)
const FAST_MS := 18                         # how long each frame may spend on it
const INK := Color(0.137, 0.09, 0.063)

static var on := false                      # debug is on (kept while the app's open: riding to court and back stays in it)
static var surprises := false

var site: Node
var open_b: Button
var paper: PanelContainer
var tabs: HBoxContainer
var grid: GridContainer
var info: Label
var tab := ""
var fast := ""                              # "": off; "once": until the work that's ordered is done; "always"
var fast_ms := 0
var rng := RandomNumberGenerator.new()


func setup(the_site: Node) -> void:
	site = the_site; rng.randomize()
	set_anchors_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_IGNORE; z_index = 60
	open_b = site._button(self, "DEBUG", 20, Vector2(116, 52)); open_b.pressed.connect(toggle)
	paper = PanelContainer.new(); paper.add_theme_stylebox_override("panel", site._sb("tag.png", 10, Vector4(20, 14, 20, 16))); paper.visible = false; add_child(paper)
	var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 10); paper.add_child(col)
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 10); col.add_child(top)
	var t := Label.new(); t.text = "DEBUG · your real save is safe"; t.add_theme_font_size_override("font_size", 22); t.add_theme_color_override("font_color", INK); t.size_flags_horizontal = Control.SIZE_EXPAND_FILL; t.size_flags_vertical = Control.SIZE_SHRINK_CENTER; top.add_child(t)
	(site._button(top, "Leave debug", 18, Vector2(170, 52)) as Button).pressed.connect(leave)
	(site._button(top, "Close", 18, Vector2(110, 52)) as Button).pressed.connect(func(): paper.visible = false)
	tabs = HBoxContainer.new(); tabs.add_theme_constant_override("separation", 6); col.add_child(tabs)
	grid = GridContainer.new(); grid.columns = 4; grid.add_theme_constant_override("h_separation", 10); grid.add_theme_constant_override("v_separation", 10); col.add_child(grid)
	info = Label.new(); info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; info.add_theme_font_size_override("font_size", 17); info.add_theme_color_override("font_color", INK); col.add_child(info)
	site.groundworks.frozen = func() -> bool: return fast == "" and site.weather.frozen()   # (fast-forward digs frozen ground too)
	if on: _begin()


func layout(r: Vector2) -> void:
	open_b.position = Vector2(r.x - 256, 258)
	paper.position = Vector2(20, 14); paper.custom_minimum_size.x = r.x - 300


func toggle() -> void:
	if not on: enter()
	paper.visible = not paper.visible
	if paper.visible: show_tab(tab if tab != "" else "Start")


func enter() -> void:   # from here on the site saves to the debug file: it goes on from where you were
	site.save_game(); on = true; site.save_path = SAVE; site.dirty_save = true; _begin()


func _begin() -> void:
	open_b.text = "DEBUG\non"; open_b.add_theme_font_size_override("font_size", 16); open_b.modulate = Color(1.0, 0.72, 0.4); _surprises()


func leave() -> void:   # back to the real save, as you left it
	on = false; fast = ""; surprises = false; site.reloaded = true   # (reloaded: leaving the scene doesn't save)
	get_tree().paused = false; Plea.trip = {}; Plea.back = {}
	get_tree().change_scene_to_file("res://missions/fortress/hwaseong.tscn")


func _surprises() -> void:
	site.war.held_off = not surprises; site.royal.held_off = not surprises


# ---------------------------------------------------------------- the panel

func shortcuts() -> Dictionary:   # tab → [[button, what it does (a sentence under the buttons), the doing, keep the panel open?]]
	var out := {
		"Start": [
			["Finished\nfortress", "Everything built: walls all round, gates, towers, floodgates, market, sheds and a road.", load_site.bind("built"), false],
			["Dug and packed,\nnot built", "The whole plan drawn, the trench dug and packed: pick pieces with 쌓기 and order them.", load_site.bind("packed"), false],
			["Drawn,\nnot dug", "The plan drawn on untouched land: cut, dig and pack it.", load_site.bind("drawn"), false],
			["Empty site", "A new game at the site, with plenty of money.", load_site.bind("empty"), false],
			["The council", "The first meeting with the King.", council, false],
		],
		"Work": [
			["Finish all\nwork now", "The crew finishes everything that's ordered, in seconds.", finish_work, false],
			["Instant work:\n%s" % ("ON" if fast == "always" else "off"), "While it's on, anything you order is done in seconds.", func(): fast = "" if fast == "always" else "always"; fast_ms = Time.get_ticks_msec(), true],
			["+100,000냥", "Money.", func(): site.treasury.set_amounts(site.treasury.money() + 100000, site.treasury.rice()), true],
			["+500 rice", "Rice for the crew.", func(): site.treasury.set_amounts(site.treasury.money(), site.treasury.rice() + 500), true],
			["+500 timber", "Timber in the yard.", func(): site.stores.set_timber(site.stores.timber() + 500), true],
			["+300 earth", "A mound of earth by the camp.", func(): site.stores.add_earth(site.crew.camp_at + Vector3(6, 0, 6), 300), true],
			["No money", "Down to 500냥: for trying to plead at court.", func(): site.treasury.set_amounts(500, site.treasury.rice()), true],
			["Crack\na wall", "A finished stretch cracks, as if its ground was never packed.", crack, false],
			["Damage\nsomething", "A finished piece is damaged: mend it with 고치다.", harm.bind(0.45), false],
			["Knock\nsomething down", "A finished piece falls.", harm.bind(0.95), false],
		],
		"Letters": _letter_shortcuts(),
		"People": [
			["A fall", "A worker falls from high up.", hurt.bind("fall"), false],
			["Flooded\ntrench", "Water catches a worker in the trench.", hurt.bind("flood"), false],
			["A war wound", "A worker's wounded by the enemy.", hurt.bind("battle"), false],
			["Sick", "A worker falls sick.", hurt.bind("sick"), false],
			["Tired crew", "No day off for weeks: the foreman says so. Then try 쉬는 날.", tired, false],
			["Everyone\nbetter", "All the hurt are well again.", func(): site.crew.heal(999), true],
			["Two killed", "Two workers die: 일꾼 구하기 · hire shows.", func(): site.crew.lose(2), false],
			["+300\ntownspeople", "People settle inside the walls.", func(): site.town.arrive(300), true],
		],
		"War": [
			["General's\nwarning", "A general rides in to warn you.", general, false],
			["Small attack", "Raiders come now.", attack.bind(false), false],
			["The big\nattack", "The last battle, which wins or loses the mission.", attack.bind(true), false],
			["Say it's\nfinished", "완공: the big attack is coming, and 건너뛰기 · skip ahead shows.", finished, false],
			["Surprises:\n%s" % ("ON" if surprises else "off"), "Raids and the King coming on their own days, as in the real game.", func(): surprises = not surprises; _surprises(), true],
		],
		"The King": [
			["His visit,\nwhile building", "He comes now and walks the site with you.", king.bind("mid"), false],
			["His visit,\nfinished", "He comes now to see it finished.", king.bind("final"), false],
			["The warning", "The messenger says he's coming in a month.", func(): site.royal._say(site.royal.MESSENGER, "warn", "His Majesty will visit the site in about a month"), false],
			["His orders", "어명: the list, and how far you've met it.", func(): site.kings_orders.visible = true; site.kings_orders.show_list(), false],
			["Plead\nat court", "Ride to Hanyang to ask for money, short of it and with the King in a good mood.", court, false],
		],
		"Weather": [
			["Rain", "A rainy day passes (to spring first, if it's frozen).", weather_day.bind("rain"), false],
			["Snow", "A snowy day passes (to January first, if it isn't frozen).", weather_day.bind("snow"), false],
			["Monsoon rain", "A day of July rain: it floods dug trench near the stream.", func(): _go_to(7, 10); weather_day("rain"), false],
			["Clear sky", "The rain or snow stops.", func(): site.weather.today = "clear"; site.weather._show(); site.weather.changed.emit(), false],
			["Frozen ground", "To 5 January: no digging or packing.", func(): _go_to(1, 5), false],
			["The thaw", "To 21 February: digging can go on.", func(): _go_to(2, 21), false],
			["+1 day", "A day passes.", func(): site.calendar.skip(1), true],
			["+30 days", "A month passes.", func(): site.calendar.skip(30), true],
		],
	}
	return out


func _letter_shortcuts() -> Array:
	var out: Array = []
	for l in site.letters.lines:
		if not l.facts.is_empty(): out.append(["Hear:\n%s" % String(l.id).replace("_", " "), "This line's said now; then write to Henry about it.", hear.bind(l.id), false])
	out.append_array([
		["An old line\ncomes back", "As if a lot of time passed: the line with the latest words (write to Henry about one first).", old_line, false],
		["Henry asks\n\"which is it?\"", "He asks you to pick one of three.", which_is_it, false],
		["Open the\nletter", "편지: write to Henry.", func(): site.letter_view.open(), false],
		["Word\nstrengths", "How well the game thinks you know each Korean word.", words, true],
		["Forget\neverything", "Every line and word is new again, and the firm's money's back to the start.", func(): site.letters.from_save({}); site._letter_text(), true],
		["English labels\nback", "The endings' English labels show again when you give orders.", func(): site.order_talk.endings_right = 0, true],
	])
	return out


func show_tab(name: String) -> void:
	tab = name; info.text = "Tap one to try it. A line at the top of the screen says what it did."
	for c in tabs.get_children() + grid.get_children(): c.get_parent().remove_child(c); c.queue_free()
	var all := shortcuts()
	for k in all:
		var b: Button = site._button(tabs, k, 18, Vector2(124, 56)); b.modulate = Color(1.0, 0.72, 0.4) if k == name else Color.WHITE
		b.pressed.connect(show_tab.bind(k))
	for s in all[name]:
		var b: Button = site._button(grid, s[0], 17, Vector2(218, 76)); b.pressed.connect(run.bind(s))
	paper.reset_size()


func run(s: Array) -> void:   # a shortcut: whatever's in the way is put away first, so it always shows
	paper.visible = s[3]
	if not s[3]: _clear_the_way()
	(s[2] as Callable).call(); site.dirty_save = true
	if s[3]:
		var note := info.text if tab == "Letters" and String(s[0]).begins_with("Word") else ""; show_tab(tab); info.text = note if note != "" else "%s: done. %s" % [String(s[0]).replace("\n", " "), s[1]]
		site._money_line(); site._date_line()
	else: site.notes.announce("DEBUG: " + s[1])


func _clear_the_way() -> void:   # the talk box, the end of a war, the King already here
	site.injuries.to_tell.clear(); site.letters.to_say.clear()
	_shut_box()
	if site.royal.walking(): site.royal._leave()
	site.letter_view.visible = false; site.kings_orders.visible = false; site.rice_pc.visible = false
	if is_instance_valid(site.end_pc) and site.end_pc != null: site.end_pc.queue_free(); site.end_pc = null
	if site.war.outcome != "": site.war.outcome = ""; site.war.finished = false; site.war.start()


func _shut_box() -> void:
	for k in 20:   # (closing one line can bring the next)
		if not site.box.visible: return
		if site.box.close_b.visible: site.box.close_b.pressed.emit()
		else: site.box.skip()


# ---------------------------------------------------------------- work, fast

func finish_work() -> void:
	fast = "once"; fast_ms = Time.get_ticks_msec()


func _process(_dt: float) -> void:
	if fast == "" or not on or get_tree().paused: return
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < FAST_MS:
		if _idle():
			if fast == "once": fast = ""; site.notes.announce("DEBUG: all the work's done.")
			return
		if fast == "once" and t0 - fast_ms > 60000: fast = ""; site.notes.announce("DEBUG: some work can't go on (it's waiting for something: earth, rice, hands).", true); return
		step()


func step() -> void:   # one step of the crew's work, with nobody hurt and the rice kept up (the days don't pass)
	if site.treasury.rice() < 20: site.treasury.set_amounts(site.treasury.money(), 200)
	var held: bool = site.injuries.held_off; site.injuries.held_off = true
	if site.crew.working() == 0: site.crew.wake()
	site.crew.tick(STEP_S); site.groundworks.tick(STEP_S); site.construction.tick(STEP_S)
	site.injuries.held_off = held


func _idle() -> bool:
	return site._waiting_on_you() and not site.roads.has_work() and site.crew.working() == 0


# ---------------------------------------------------------------- what stands

func _standing() -> Array:   # every finished piece: [record, piece, wall, k, kind]
	var out: Array = []
	for w in site.plan.walls:
		for k in site.plan.seg_count(w):
			if site.construction.state_of(w.segs[k]).get("state", "") == "done": out.append([site.construction.state_of(w.segs[k]), w.segs[k], w, k, "wall"])
	for p in site.plan.parts:
		if site.construction.state_of(p).get("state", "") == "done": out.append([site.construction.state_of(p), p, {}, -1, p.kind])
	return out


func crack() -> void:
	var walls := _standing().filter(func(e): return e[4] == "wall")
	if walls.is_empty(): _need_fortress(); return
	var e: Array = walls[rng.randi() % walls.size()]
	e[0].crack_in = 0.5; site.construction._watch(e[1], e[2], e[3], e[4])


func harm(how: float) -> void:
	var up := _standing().filter(func(e): return e[4] in ["wall", "gate", "tower"])
	if up.is_empty(): _need_fortress(); return
	site.construction.damage(int(up[rng.randi() % up.size()][1].id), how)


func _need_fortress() -> void:
	site.notes.announce("DEBUG: nothing's built yet. Start → Finished fortress first.", true)


# ---------------------------------------------------------------- letters

func hear(id: String) -> void:
	if site.letters.waiting.has(id) and not site.letters.sending.has(id): site.letters.waiting.erase(id)
	site.letters.say(site.letters.line(id))


func old_line() -> void:
	site.letters.events += 300; site.letters.rest_until = 0
	var l: Dictionary = site.letters._next_line("")
	if l.is_empty(): site.notes.announce("DEBUG: no old line to bring back yet. Hear one and write to Henry about it first.", true)
	else: site.letters.say(l)


func which_is_it() -> void:
	if site.letters.waiting.is_empty():
		for l in site.letters.lines:
			if not l.facts.is_empty(): site.letters.say(l); break
		site.letters.to_say.clear()
	if not site.letters.busy(): site.letters.send("Hello Henry")
	if not site.letters.asking.is_empty(): site.letters.answer("Not sure")
	site.letter_view.open()


func words() -> void:
	var m: Dictionary = site.letters.memory.words; var out: Array = []
	for w in m: out.append("%s %d (%s)" % [w, int(m[w].strength), "due" if site.letters.memory.late(w, site.letters.events) >= 0.0 else "back in %d" % ceili(-site.letters.memory.late(w, site.letters.events))])
	info.text = "  ·  ".join(out) if not out.is_empty() else "No words yet: hear a line and write to Henry about it."


# ---------------------------------------------------------------- people, war, the King, the weather

func hurt(cause: String) -> void:
	var fit := func() -> Array: return site.crew.workers.filter(func(w): return not w.get("doomed", false) and int(w.get("hurt", 0)) <= 0)
	if fit.call().is_empty(): site.crew.heal(999); site.crew.hire(site.crew.missing())   # (everybody hurt or killed: a fresh crew first)
	var well: Array = fit.call(); site.injuries._hurt(well[rng.randi() % well.size()], cause)


func tired() -> void:
	site.injuries.since_rest = int(site.injuries.I.rest_free); site.injuries.told_tired = false; site.calendar.skip(1)


func general() -> void:
	site.war._plan_next([30, 30], site.war.finished); site.war.coming.warned = true; site.war._visit()


func attack(final: bool) -> void:
	site.war.finished = site.war.finished or final
	site.war._plan_next([0, 0], final); site.war.coming.comes = true; site.war.coming.visited = true; site.war._attack()


func finished() -> void:
	if not site.war.finished: site.kings_orders.finish.call()
	site._war_buttons()


func king(kind: String) -> void:
	site.royal.come(kind)


func court() -> void:
	site.plea.last_at = -1.0e9; site.plea.angry_at = -1.0e9; site.plea.anger = 0
	site.treasury.set_amounts(mini(site.treasury.money(), 3000), site.treasury.rice()); site.go_to_court()


func council() -> void:
	site.save_game(); Plea.trip = {}; Plea.back = {}
	if not site.test: get_tree().change_scene_to_file("res://missions/fortress/court.tscn")


func _go_to(month: int, day: int) -> void:   # the calendar on to the next such date
	for n in range(1, 400):
		var t: Array = site.calendar.date(site.calendar.days() + n)
		if int(t[1]) == month and int(t[2]) == day: site.calendar.skip(n); return


func weather_day(kind: String) -> void:   # a day of it passes, with all it does (the game's own day, its chance made certain)
	if kind == "rain" and site.weather.frozen(): _go_to(3, 10)
	if kind == "snow" and not site.weather.frozen(): _go_to(1, 5)
	var was: Array = site.weather.Wd.chance; var sure: Array = was.map(func(_c): return 1.1)
	site.weather.Wd.chance = sure; site.calendar.skip(1); site.weather.Wd.chance = was


# ---------------------------------------------------------------- ready-made sites

func load_site(level: String) -> void:   # the debug save becomes this, and the site opens on it
	var d := make_save(level)
	var f := FileAccess.open(SAVE, FileAccess.WRITE); f.store_string(JSON.stringify(d)); f.close()
	site.reloaded = true; get_tree().change_scene_to_file("res://missions/fortress/hwaseong.tscn")


func make_save(level: String) -> Dictionary:   # empty / drawn / packed / built: a save as the game would write it (everything left out starts fresh)
	var d := {"told": ["intro"], "money": 900000, "rice": 800, "timber": 800, "earth": 600, "mounds": [{"x": site.crew.camp_at.x + 6.0, "z": site.crew.camp_at.z + 6.0, "amt": 600}], "piles": []}
	if level == "empty": return d
	_draw_fortress()   # (on the plan that's up, which is about to be thrown away: its own functions know where everything goes)
	d.merge(site.plan.to_save())
	if level == "drawn": return d
	d.told.append("built_any")
	var cells: Array = site.plan.footprint().keys(); var changed := {}
	for i in cells: changed[str(i)] = "p"
	var cleared := cells.duplicate()
	for p in site.plan.parts:
		if p.kind in ["market", "shed"]: cleared.append_array(site.construction.part_cells(p))
	d.changed = changed; d.cut = cleared
	if level == "packed": return d
	var built := {}; var con = site.construction
	for w in site.plan.walls:
		for k in site.plan.seg_count(w): built[str(w.segs[k].id)] = {"state": "done", "done": con.units_of(w, k), "weak": 0.0, "stone": 0}
	for p in site.plan.parts:
		var b := {"state": "done", "stage": "wood" if con.gate_timber(p) > 0 else "stone", "done": con.gate_stone(p), "wood": con.gate_timber(p), "weak": 0.0, "stone": 0, "loose": false}
		if p.kind == "floodgate": b.dam = int(con.B().dam_units); b.dam_gone = true
		built[str(p.id)] = b
	d.built = built; d.build_orders = []; d.town = {"people": 300}
	d.merge(_road())
	return d


func _draw_fortress() -> void:   # a ring through the King's four gates, two towers, floodgates on the stream, a market and two sheds inside
	var plan = site.plan
	plan.parts = plan.parts.filter(func(p): return p.king); plan.walls = []
	var at := {}
	for p in plan.parts: at[p.key] = Vector2(p.x, p.z)
	var mid: Vector2 = (at.north + at.south + at.east + at.west) / 4.0; var pts: Array = []; var corners: Array = []
	var round_: Array = ["north", "east", "south", "west"]
	for i in 4:
		var a: Vector2 = at[round_[i]]; var b: Vector2 = at[round_[(i + 1) % 4]]
		var c := (a + b) / 2.0; c += (c - mid) * 0.35; pts.append_array([a, c]); corners.append(c)   # (the corners pushed out: a rounded ring)
	var segs: Array = []
	for i in pts.size(): var s: Dictionary = plan.DEFAULT.duplicate(); s.id = plan._new_id(); segs.append(s)
	pts = pts.map(func(p): return Vector2(clampf(p.x, 12, site.ground.W * site.ground.STEP - 12), clampf(p.y, 12, site.ground.H * site.ground.STEP - 12)))
	plan.walls.append({"id": plan._new_id(), "pts": pts, "closed": true, "segs": segs})
	for h in plan._crosses_stream():
		if not plan.has_floodgate_at(h): _part("floodgate", h, plan.FLOOD)
	for q in [(at.north + corners[0]) / 2.0, (at.south + corners[2]) / 2.0]: _part("tower", q, plan.TOWER)
	for k in [["market", Vector2(0, 0)], ["shed", Vector2(-14, 10)], ["shed", Vector2(-14, 16)]]: _part(k[0], _dry_near(mid + k[1]), {})


func _part(kind: String, at: Vector2, more: Dictionary) -> void:
	var p := {"id": site.plan._new_id(), "kind": kind, "x": at.x, "z": at.y, "size": 1.0, "mat": "stone", "king": false}
	p.merge(more); site.plan.parts.append(p)


func _dry_near(q: Vector2) -> Vector2:   # firm ground near here, clear of the stream
	for r in range(0, 60, 4):
		for k in 8:
			var p := q + Vector2(r, 0).rotated(k * TAU / 8)
			if [Vector2(-5, -4), Vector2(5, -4), Vector2(-5, 4), Vector2(5, 4), Vector2.ZERO].all(func(o): return site.ground.kind_at(p.x + o.x, p.y + o.y) == "f"): return p
	return q


func _road() -> Dictionary:   # a finished road, from the market towards a gate that can be reached
	var roads = site.roads; var from := Vector2.ZERO
	for p in site.plan.parts:
		if p.kind == "market": from = Vector2(p.x, p.z) + Vector2(0, 6)
	for p in site.plan.parts:
		if not p.king: continue
		var to: Vector2 = from.lerp(Vector2(p.x, p.z), 0.85)
		var r := {"pts": [from, to]}; var n: int = roads.sections(r).size(); var yes: Array = []; yes.resize(n); yes.fill(true)
		if roads._blocked(from, to) == "stream": continue
		return {"roads": [{"id": 1, "pts": [[from.x, from.y], [to.x, to.y]], "ordered": yes, "done": yes}]}
	return {}
