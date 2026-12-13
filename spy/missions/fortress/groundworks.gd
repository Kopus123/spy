extends Node3D
## Groundworks: getting the ground ready (the user's design). You mark cells on the map (cut, dig, pack, drain) and order
## each job in Korean; the ordered cells wait for the crew. Groundworks hands the crew their next patch (take_task) and
## finishes the cells they work (finish); packing takes a team of four round one 달구, which it runs itself. Dug earth goes
## up on a mound beside the trench; packing and draining take it back. Mud dug without draining floods and caves in.
## The workers are the Crew's: Groundworks hands them patches and team places through it.

signal changed                             # something to save
signal marks_changed                       # what's marked (or ordered) changed: the cost line
signal work_ordered                        # new work: idle hands should come and look
signal happened(event: String)             # something a worker would talk about: cleared, burned, dug, packed, flooded (Letters)
signal flooded(cells: Array)               # water came into these dug cells (the men in them: Injuries)

const JOBS := ["cut", "dig", "pack", "drain"]
const NAMES := {"cut": "베기 · cutting brush & trees", "dig": "파기 · digging the trench", "pack": "다지기 · packing the trench", "drain": "물 빼기 · draining the mud"}
const FROZEN := ["dig", "pack", "drain"]             # the jobs frozen ground stops (cutting goes on)
const BRUSH_PX := 34.0                     # the paint brush's radius on the screen: the same size however far you zoom
const F := "십장 · the foreman"
const Ground = preload("res://missions/fortress/ground.gd")
const Stores = preload("res://missions/fortress/stores.gd")
const Treasury = preload("res://missions/fortress/treasury.gd")
const Notes = preload("res://missions/fortress/notes.gd")
const OrderTalk = preload("res://missions/fortress/order_talk.gd")
const MapPlayer = preload("res://missions/fortress/map_player.gd")
const TalkBox = preload("res://gui/talk_box.gd")
const Crew = preload("res://missions/fortress/crew.gd")
const OrderBook = preload("res://missions/fortress/order_book.gd")
var ground: Ground
var stores: Stores
var treasury: Treasury
var notes: Notes
var order_talk: OrderTalk
var view: MapPlayer
var box: TalkBox
var S: Dictionary                          # site.json
var told: Dictionary                       # what the foreman has already said (the site's, saved with it)
var mat: Callable                          # (key, colour, roughness) → a material
var crew: Crew                             # the workers (set before setup)
var W := 0
var H := 0
var STEP := 2.0

var painted := {}                          # cell → "cut" / "dig" / "pack" / "drain": marked on the map, not yet ordered
var queued := {}                           # cell → {kind, burn, ref, pay, taken}: ordered (ref: its order in the book; pay: its wages), waiting for (or being worked by) the crew
var book := OrderBook.new()                # the orders under way, for the work list
var effects: Node3D                        # the site's effects: fire where the crew burns (set before setup)
var frozen: Callable                       # () → the ground is frozen (Weather): no digging, packing or draining
var teams: Array = []                      # packing teams: {cells, members, center, state: forming / ram, t, need, ram}
var floods := {}                           # dug-in-mud cell → seconds until the water's in
var mud_warned := false
var paint_mm: MultiMesh
var flood_mm: MultiMesh
var paint_dirty := false
var water_dirty := false
var flood_batch := 0                       # cells flooded in the last moment (one note for them all)
var flood_note_t := 0.0
var flood_total := 0


func setup(land: Ground, store: Stores, money: Treasury, site_notes: Notes, talk: OrderTalk, map_player: MapPlayer, talk_box: TalkBox, lines: Dictionary, told_dict: Dictionary, material: Callable) -> void:
	ground = land; stores = store; treasury = money; notes = site_notes; order_talk = talk; view = map_player; box = talk_box; S = lines; told = told_dict; mat = material
	W = ground.W; H = ground.H; STEP = ground.STEP; book.notes = notes
	book.finished.connect(func(kind: String, burn: bool):
		var ev: String = {"cut": "burned" if burn else "cleared", "dig": "dug", "pack": "packed"}.get(kind, "")
		if ev != "": happened.emit(ev))
	var pm := PlaneMesh.new(); pm.size = Vector2(STEP, STEP)
	paint_mm = MultiMesh.new(); paint_mm.transform_format = MultiMesh.TRANSFORM_3D; paint_mm.use_colors = true; paint_mm.mesh = pm
	var mi := MultiMeshInstance3D.new(); mi.multimesh = paint_mm
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.vertex_color_use_as_albedo = true; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m; add_child(mi)


func tick(dt: float) -> void:   # (the site calls it each frame, so the tester's fast-forward runs it too)
	book.tick()
	_teams(dt)
	_flood(dt)
	if water_dirty: water_dirty = false; _draw_flood()
	if paint_dirty: paint_dirty = false; _redraw_paint()
	if flood_batch > 0:
		flood_note_t -= dt
		if flood_note_t <= 0 or floods.is_empty():
			flood_total += flood_batch; flood_batch = 0
			notes.announce("⚠ Flooded: %d cells dug in mud without draining filled with water and caved in. Drain them (물 빼기), then dig again." % flood_total, true, "flood")
			happened.emit("flooded")


func _say(key: String) -> void:   # one line from the foreman
	box.say([{"who": F, "ko": S[key]}], "", S.gloss, Callable())


# ---------------------------------------------------------------- marking: paint on the map

func marked() -> Dictionary:   # how many cells of each job are marked
	var n := {"cut": 0, "dig": 0, "pack": 0, "drain": 0}
	for i in painted: n[painted[i]] += 1
	return n


func has_marks() -> bool:
	return not painted.is_empty()


func cost(kind: String) -> int:   # wages for what's marked: trees cost more than brush; rock is slow to dig, mud quick
	var t := 0
	for i in painted:
		if painted[i] == kind: t += _price(kind, i)
	return t


func _price(kind: String, i: int) -> int:   # one cell's wages
	var c: Dictionary = S.cost
	if kind == "cut": return int(c.trees) if ground.has_pine(i) else int(c.brush)
	if kind == "pack": return int(c.pack)
	if kind == "drain": return int(c.drain)
	return int({"r": c.dig_rock, "m": c.dig_mud}.get(ground.kind_of(i), c.dig))


func trench_cost(cells: Array) -> int:   # wages to make these cells a packed trench, from how they are now: cut what grows, drain mud, dig, pack (the plan's estimate)
	var t := 0
	for i in cells:
		var k := ground.kind_of(i)
		if k == "p": continue
		if ground.has_plants(i): t += _price("cut", i)
		if k in ["m", "x"]: t += _price("drain", i)
		if k != "d": t += _price("dig", i)
		t += _price("pack", i)
	return t


func paint_at(at: Vector2, tool: String) -> bool:   # a round brush, the same size on the screen at any zoom (cut: only where something grows; dig: only bare ground). true: the foreman spoke, stop painting
	var g: Variant = view.ground_hit(at)
	if g == null: return false
	var c0 := int(g.x / STEP); var r0 := int(g.z / STEP); var R := maxi(0, roundi(BRUSH_PX * view.m_per_px() / STEP))
	var refused := false; var mud_marked := false; var flood_refused := false; var stop := false
	for dr in range(-R, R + 1):
		for dc in range(-R, R + 1):
			if dr * dr + dc * dc > R * R + 1: continue
			var r := r0 + dr; var c := c0 + dc
			if r < 0 or c < 0 or r >= H or c >= W: continue
			var i := r * W + c
			if queued.has(i): continue
			match tool:
				"erase": painted.erase(i)
				"cut": if ground.has_plants(i): painted[i] = "cut"
				"dig":
					if ground.has_plants(i) or ground.plant_near(i): refused = true
					elif not ground.kind_of(i) in ["d", "p", "x"]:
						painted[i] = "dig"
						if ground.kind_of(i) == "m": mud_marked = true
				"pack":
					if ground.kind_of(i) == "d": painted[i] = "pack"
					elif ground.kind_of(i) == "x": flood_refused = true
					elif ground.kind_of(i) != "p": refused = true
				"drain":
					if ground.kind_of(i) in ["m", "x"]: painted[i] = "drain"
					else: refused = true
	if mud_marked and not mud_warned:   # the warning: digging in mud floods (you can still do it)
		mud_warned = true; stop = true
		_say("mud_warn")
		notes.announce("⚠ That's mud: dug without draining it floods and caves in. Drain it first (물 빼기), or dig anyway.", true, "mud")
	if flood_refused:
		notes.announce("Flooded pits can't be packed: drain them first (물 빼기).", true, "no_pack_flood")
		if not told.has("no_pack_flood"):
			told.no_pack_flood = true; stop = true
			_say("no_pack_flood")
	var why: String = {"dig": "need_cut", "pack": "need_dig", "drain": "need_mud"}.get(tool, "need_cut")
	if refused: notes.announce({"need_cut": "Can't dig there yet: trees or brush in the way. Cut it first (베기).", "need_dig": "Packing (다지기) only works on ground that's been dug: some of that wasn't marked.", "need_mud": "Draining (물 빼기) only works on mud or flooded pits: some of that wasn't marked."}[why], true, why)
	if refused and not told.has(why):
		told[why] = true; stop = true
		_say(why)
	paint_dirty = true   # (redrawn once a frame, not on every finger move)
	return stop


func fill_at(at: Vector2, tool: String) -> void:   # a tap with 다지기: every dug cell joined to the one under the finger (none missed at the edges)
	var g: Variant = view.ground_hit(at)
	if g == null: return
	var start := int(g.z / STEP) * W + int(g.x / STEP)
	if ground.kind_of(start) != "d":   # (just off it: the nearest dug cell within a finger's width)
		var R := maxi(1, roundi(BRUSH_PX * view.m_per_px() / STEP)); var best := -1; var bd := INF
		for dr in range(-R, R + 1):
			for dc in range(-R, R + 1):
				var i := start + dr * W + dc
				if i >= 0 and i < W * H and absi((i % W) - (start % W)) <= R and ground.kind_of(i) == "d" and dr * dr + dc * dc < bd: bd = dr * dr + dc * dc; best = i
		if best < 0:
			notes.announce("Packing (다지기) only works on ground that's been dug: tap the trench.", true, "need_dig"); return
		start = best
	var seen := {start: true}; var todo: Array = [start]; var n := 0
	while not todo.is_empty():
		var i: int = todo.pop_back()
		if not queued.has(i): painted[i] = tool; n += 1
		for d in [1, -1, W, -W, W + 1, W - 1, -W + 1, -W - 1]:   # (corners too: a diagonal trench is one trench)
			var j: int = i + d
			if j < 0 or j >= W * H or absi((j % W) - (i % W)) > 1 or seen.has(j) or ground.kind_of(j) != "d": continue
			seen[j] = true; todo.append(j)
	notes.announce("Marked to pack: the whole dug patch, %d cells." % n, false, "pack_fill")
	paint_dirty = true; marks_changed.emit()


func mark_trench(cells: Array) -> Dictionary:   # the plan's footprint: cut where things grow, drain the mud, dig the rest (you still give each order)
	var n := {"cut": 0, "drain": 0, "dig": 0}
	for i in cells:
		if queued.has(i) or ground.kind_of(i) in ["d", "p"]: continue
		if ground.has_plants(i): painted[i] = "cut"
		elif ground.kind_of(i) in ["m", "x"]: painted[i] = "drain"
		else: painted[i] = "dig"
		n[painted[i]] += 1
	paint_dirty = true
	return n


func redraw_soon() -> void:   # (the map opened or closed: ordered ground is tinted only on the map)
	paint_dirty = true


func _redraw_paint() -> void:   # marked cells tinted on the ground: amber to cut, rust red to dig (not blue: it hid the stream), faint once ordered
	var cells: Array = painted.keys() + (queued.keys() if view.map_view else [])   # (ordered ground is tinted only on the map: on the ground you watch the work)
	paint_mm.instance_count = cells.size()
	for k in cells.size():
		var i: int = cells[k]; var x := (i % W) * STEP + STEP / 2; var z := (i / W) * STEP + STEP / 2
		paint_mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, Vector3(x, ground.height_at(x, z) + 0.25, z)))
		var kind: String = painted[i] if painted.has(i) else queued[i].kind
		var col: Color = {"cut": Color(1, 0.62, 0.15), "dig": Color(0.9, 0.28, 0.18), "pack": Color(0.85, 0.3, 0.9), "drain": Color(0.2, 0.9, 0.85)}[kind]
		col.a = 0.55 if painted.has(i) else 0.12   # (ordered: just a hint, so you can watch the work)
		paint_mm.set_instance_color(k, col)
	marks_changed.emit()


# ---------------------------------------------------------------- ordering: what's marked, said to the foreman

func order(tool: String) -> void:   # the chosen tool's job if it's marked, otherwise the first marked one
	var kind := tool if tool in JOBS else ""
	if kind == "" or not painted.values().has(kind):
		kind = ""
		for k in JOBS:
			if kind == "" and painted.values().has(k): kind = k
	if kind == "":   # nothing marked: say so, don't just sit there
		_say("nothing_marked"); return
	var j: Dictionary = S.jobs[kind]
	var frame: String = j.frame if kind != "cut" else (j.frame_trees if painted.keys().any(func(i): return painted[i] == "cut" and ground.has_pine(i)) else j.frame_brush)
	order_talk.ask(j, frame, func(v: Dictionary, lines: Array): _give(kind, v, lines))


func _give(kind: String, v: Dictionary, lines: Array) -> void:   # the order was understood: what the crew does with it
	var wages := cost(kind)
	if not order_talk.can_pay(wages, lines): return
	var burn: bool = v.get("kind", "") == "burn"
	if kind == "drain" and v.get("right", false) and stores.earth() < painted.values().count("drain") * int(S.earth_per_drain):   # filling takes earth from the mounds
		lines.append({"who": F, "ko": S.no_earth}); notes.announce("Not enough earth to fill the mud (needs %d 흙, you have %d). Dig somewhere dry first." % [painted.values().count("drain") * int(S.earth_per_drain), stores.earth()], true)
	elif v.get("right", false) or burn:
		treasury.pay_wages(wages)
		lines.append({"who": F, "ko": S.yes})
		var cells: Array = painted.keys().filter(func(i): return painted[i] == kind)
		if kind == "cut" and not burn and cells.any(func(i): return ground.has_pine(i)):
			stores.new_pile(_pile_spot(cells.filter(func(i): return ground.has_pine(i))))
		var ref := book.add(kind, NAMES[kind], "cells", cells.size(), burn)
		for i in cells: queued[i] = {"kind": kind, "burn": burn, "ref": ref, "pay": _price(kind, i)}; painted.erase(i)
		if burn: notes.announce("태우다 = burn: they'll burn it. It gets cleared, but you get no timber. Paid %s냥." % Treasury.fmt(wages), true)
		else: notes.announce("Ordered: %s, %d cells. Paid %s냥 and %d 섬 of rice in wages." % [String(NAMES[kind]).split(" · ")[1], cells.size(), Treasury.fmt(wages), treasury.rice_for(wages)])
		work_ordered.emit()
		if burn: told["burn_pending"] = true
		mud_warned = false   # (a new dig in mud gets the warning again)
	else:   # the wrong job, done properly: the wages are gone
		order_talk.wrong_word(v, wages, lines, ("; the trench is filled back in" if v.get("kind", "") == "fill" else "") + ". Mark it again to have it done right")
		for i in painted.keys():
			if painted[i] != kind: continue
			painted.erase(i)
			if v.get("kind", "") == "fill" and stores.earth() >= int(S.earth_per_dig):   # 메우다: the trench filled back in with its own earth
				stores.take_earth(Vector3((i % W) * STEP, 0, (i / W) * STEP), int(S.earth_per_dig)); ground.set_cell(i, "")
	_redraw_paint()


func _pile_spot(cells: Array) -> Vector3:   # where this job's logs get stacked: from the ordered tree nearest the yard, walk towards the yard until off the rock and clear of the work (the foot of the hill)
	var best: int = cells[0]; var bd := INF
	for i in cells:
		var d := Vector2((i % W) * STEP, (i / W) * STEP).distance_to(Vector2(stores.yard_pos().x, stores.yard_pos().z))
		if d < bd: bd = d; best = i
	var p := Vector3((best % W) * STEP + 1, 0, (best / W) * STEP + 1)
	var dir := (stores.yard_pos() - p); dir.y = 0; dir = dir.normalized()
	var at := p
	for k in 40:   # up to 80 m
		at = p + dir * (k * 2.0)
		var i := int(at.z / STEP) * W + int(at.x / STEP)
		var flat := absf(ground.height_at(at.x + 2, at.z) - ground.height_at(at.x - 2, at.z)) + absf(ground.height_at(at.x, at.z + 2) - ground.height_at(at.x, at.z - 2)) < 1.2
		if k > 2 and ground.kind_of(i) in ["f", "b"] and not ground.has_plants(i) and not painted.has(i) and not queued.has(i) and flat: break
	at.y = ground.height_at(at.x, at.z)
	return at


# ---------------------------------------------------------------- the crew's tasks: what's ordered, handed out

func busy() -> bool:   # ordered cells not finished yet
	return not queued.is_empty()


func team_short() -> bool:   # a packing team waiting on hands
	return teams.any(func(t): return t.state == "forming" and t.members.size() < team_size())


func frozen_work() -> bool:   # digging, packing or draining ordered, waiting for the ground to thaw
	return queued.values().any(func(q): return q.kind in FROZEN and not q.get("taken", false))


func flood_soon(cells: Array) -> void:   # (the monsoon) water's coming into these dug cells now
	for i in cells:
		if ground.kind_of(i) in ["d", "p"]: floods[i] = 0.0


func pack_open() -> bool:   # packing nobody's started yet
	return queued.values().any(func(q): return q.kind == "pack" and not q.get("taken", false))


func packing() -> bool:   # a packing team at work (or forming)
	return not teams.is_empty()


func wants_hands() -> bool:   # a patch nobody has taken, or a packing team that's short
	var cold: bool = frozen.is_valid() and frozen.call()
	return queued.keys().any(func(i): return not queued[i].get("taken", false) and not (cold and queued[i].kind in FROZEN)) or team_short()


func take_task(w: Dictionary, from: Vector3) -> bool:   # sends the worker to a patch nobody has taken (the jobs in the order you gave them, the nearest patch of it), or to a place in a packing team; false: nothing for them
	var best := -1; var bd := INF; var br := 1 << 62   # (the playtest: nearest-first left a drain at 47/75 for seven months while cutting nearer the camp went on)
	var cold: bool = frozen.is_valid() and frozen.call()   # (frozen ground: no digging, packing or draining till it thaws)
	for i in queued:
		if queued[i].get("taken", false) or (cold and queued[i].kind in FROZEN): continue
		var r := int(queued[i].get("ref", 0))
		if r > br: continue
		var d := Vector2((i % W) * STEP - from.x, (i / W) * STEP - from.z).length_squared()
		if r < br or d < bd: br = r; bd = d; best = i
	if best < 0:   # nothing left to start: help a packing team that's short a pair of hands
		for t in teams:
			if t.state == "forming" and t.members.size() < team_size(): _join(w, t); return true
		return false
	if queued[best].kind == "pack": return _join_team(w, best)
	var cells: Array = []
	for dr in range(-1, 2):
		for dc in range(-1, 2):
			var i := best + dr * W + dc
			if queued.has(i) and not queued[i].get("taken", false) and queued[i].kind == queued[best].kind and absi((i % W) - (best % W)) <= 1:
				queued[i].taken = true; cells.append(i)
	crew.send_to_patch(w, cells, queued[best].kind, finish)
	return true


func finish(cells: Array) -> int:   # the crew finished these cells; the logs they got (pines cut, not burned)
	var logs := 0
	for i in cells:
		if ground.has_pine(i) and queued.has(i) and not queued[i].burn: logs += 1
		_apply(i)
	return logs


func _apply(i: int) -> void:   # one cell done
	var j: Dictionary = queued[i]; queued.erase(i)
	book.progress(int(j.get("ref", 0)))
	if j.kind == "drain":   # the water dug out to the stream, the cell filled with earth and trodden firm
		if ground.kind_of(i) == "x": water_dirty = true
		ground.set_cell(i, "f"); floods.erase(i); changed.emit()
		if stores.earth() >= int(S.earth_per_drain): stores.take_earth(Vector3((i % W) * STEP, 0, (i / W) * STEP), int(S.earth_per_drain))
		if queued.is_empty() and not box.visible: _say("done_drain")
		return
	if j.kind == "pack":
		ground.set_cell(i, "p"); changed.emit()
		if queued.is_empty() and not box.visible: _say("done_pack")
		return
	if j.kind == "cut" and j.burn:   # burned where it stands: flames, smoke, black ground
		var h := ground.burn_plant(i)
		if effects != null: effects.ignite(Vector3((i % W) * STEP + STEP / 2, ground.height_at((i % W) * STEP + STEP / 2, (i / W) * STEP + STEP / 2), (i / W) * STEP + STEP / 2), maxf(h, 0.6), 4.0 + h)
		changed.emit()
	elif j.kind == "cut":
		if ground.remove_plant(i): changed.emit()
	else:
		if ground.kind_of(i) == "m": floods[i] = float(S.flood_time)   # dug in undrained mud: the water's coming in
		ground.set_cell(i, "d"); changed.emit()
		_throw_earth(i)
	if queued.is_empty():
		_redraw_paint()
		var burned: bool = told.get("burn_pending", false)
		told.erase("burn_pending")
		var line: String = S.jobs.cut.wrong[1].says if burned else (S.done_cut if j.kind == "cut" else S.done_dig)
		var said: Array = [{"who": F, "ko": line}]
		if j.kind == "dig" and not told.has("pack_hint"): told.pack_hint = true; said.append({"who": F, "ko": S.pack_hint})   # (the first trench: he says it needs packing)
		if not box.visible: box.say(said, "", S.gloss, Callable())
	elif queued.size() % 40 == 0: _redraw_paint()


# ---------------------------------------------------------------- earth: dug out onto a mound beside the trench, rammed back in by teams of four with a 달구

func _bank_near(i: int) -> int:   # the nearest cell beside the trench that's free to heap earth on (not trench, not growing, not marked): rings outward
	var r := i / W; var c := i % W
	for rad in range(1, 20):
		var best := -1; var bd := INF
		for dr in range(-rad, rad + 1):
			for dc in range(-rad, rad + 1):
				if maxi(absi(dr), absi(dc)) != rad: continue
				var rr: int = r + dr; var cc: int = c + dc
				if rr < 0 or cc < 0 or rr >= H or cc >= W: continue
				var j := rr * W + cc
				if ground.kind_of(j) in ["d", "p"] or queued.has(j) or ground.has_plants(j): continue
				var dd := float(dr * dr + dc * dc)
				if dd < bd: bd = dd; best = j
		if best >= 0: return best
	return i


func _throw_earth(i: int) -> void:   # the cell's earth goes up on the bank beside the trench (the nearest free ground), not carried anywhere
	_clear_mounds_in(i)
	var best := _bank_near(i)
	stores.add_earth(Vector3((best % W) * STEP + STEP / 2, 0, (best / W) * STEP + STEP / 2), int(S.earth_per_dig))


func _clear_mounds_in(i: int) -> void:   # a mound sitting where new trench goes is shovelled over to the nearest free bank
	var cx := (i % W) * STEP + STEP / 2; var cz := (i / W) * STEP + STEP / 2
	for m in stores.mounds_in(Vector2(cx, cz), STEP / 2):
		var j := _bank_near(i)
		if j == i: continue
		stores.move_mound(m, Vector2((j % W) * STEP + STEP / 2, (j / W) * STEP + STEP / 2))


func _join(w: Dictionary, t: Dictionary) -> void:
	t.members.append(w); crew.send_to_team(w, t)


func _join_team(w: Dictionary, cell: int) -> bool:   # packing takes four round one rammer: join a team that's short, or start one on this patch; false: not enough earth
	for t in teams:
		if t.members.size() < team_size() and t.state == "forming": _join(w, t); return true
	var cells: Array = []
	for dr in range(-1, 2):
		for dc in range(-1, 2):
			var i := cell + dr * W + dc
			if queued.has(i) and not queued[i].get("taken", false) and queued[i].kind == "pack" and absi((i % W) - (cell % W)) <= 1: cells.append(i)
	var need := cells.size() * int(S.earth_per_pack)
	if stores.free_earth() < need:   # not enough earth on the mounds: they stop, the foreman says so
		if not told.has("no_earth") and not box.visible: told.no_earth = true; _say("no_earth")
		if not told.has("no_earth_toast"):
			told.no_earth_toast = true; notes.announce("⚠ Packing stopped: not enough earth on the mounds (each cell needs %d 흙). Dig more trench to get earth." % int(S.earth_per_pack), true)
			get_tree().create_timer(8.0).timeout.connect(func(): told.erase("no_earth_toast"))
		return false
	for i in cells: queued[i].taken = true
	stores.reserve_earth(need)
	var c := Vector3.ZERO
	for i in cells: c += Vector3((i % W) * STEP + STEP / 2, 0, (i / W) * STEP + STEP / 2)
	c /= cells.size(); c.y = ground.height_at(c.x, c.z)
	var t := {"cells": cells, "members": [], "center": c, "state": "forming", "t": 0.0, "need": need, "ram": null}
	teams.append(t); _join(w, t)
	crew.wake()   # (a new team needs four: call the idle back from the camp, or after deaths a team of three waits forever for hands that went home)
	return true


func team_size() -> int:   # four round a 달구, or all there are
	return mini(int(S.team), crew.able())


func _teams(dt: float) -> void:   # each team: all four in place, then the 달구 goes up and down; then the patch is packed
	for t in teams.duplicate():
		if t.state == "forming":
			if t.members.size() >= team_size() and t.members.all(func(m): return crew.in_place(m)):
				t.state = "ram"; t.t = float(S.ram_time)
				var ram := Node3D.new(); ram.position = t.center; ram.scale = Vector3.ONE * Ground.Q; add_child(ram); t.ram = ram   # 달구: a heavy stone with four rope handles
				var stone := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.4; cy.bottom_radius = 0.46; cy.height = 0.7; cy.radial_segments = 8
				stone.mesh = cy; stone.material_override = mat.call("ram_stone", Color(0.42, 0.41, 0.39)); stone.name = "stone"; ram.add_child(stone)
				for k in 4:
					var rope := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.04, 0.04, 0.85); rope.mesh = bm; rope.material_override = mat.call("rope", Color(0.85, 0.75, 0.5))
					rope.position = Vector3(cos(k * TAU / 4) * 0.55, 0.35, sin(k * TAU / 4) * 0.55); rope.rotation.y = -k * TAU / 4 + PI / 2; rope.name = "rope%d" % k; stone.add_child(rope)
		elif t.state == "ram":
			t.t -= dt
			var lift := absf(sin(t.t * 4.0)) * 0.9   # up… thump
			(t.ram.get_node("stone") as Node3D).position.y = 0.28 + lift
			for m in t.members: crew.lift(m, lift * 0.12)
			if t.t <= 0:
				t.ram.queue_free()
				stores.release_earth(int(t.need)); stores.take_earth(t.center, int(t.need))
				for i in t.cells: _apply(i)
				for m in t.members: crew.release(m)
				teams.erase(t)


# ---------------------------------------------------------------- mud: dig in it without draining and the water comes in

func _flood(dt: float) -> void:
	if floods.is_empty(): return
	var now: Array = []
	for i in floods.keys():
		floods[i] -= dt
		if floods[i] <= 0: now.append(i)
	for i in now:
		floods.erase(i)
		if ground.kind_of(i) in ["d", "p"]:   # (packed or not: packing doesn't hold in wet ground)
			ground.set_cell(i, "x"); water_dirty = true; changed.emit()
			if queued.has(i) and queued[i].kind == "pack": queued.erase(i)
	if not now.is_empty():
		flooded.emit(now)
		if flood_batch == 0: flood_note_t = 1.5
		if not notes.is_showing("flood"): flood_total = 0   # (a new flood counts from zero)
		flood_batch += now.size()
	if not now.is_empty() and not told.has("flooded_now"):
		told.flooded_now = true
		get_tree().create_timer(6.0).timeout.connect(func(): told.erase("flooded_now"))   # (one shout per flood, not one per cell)
		var say := func(): _say("flooded")
		if box.visible: box.hidden.connect(say, CONNECT_ONE_SHOT)
		else: say.call()


func _draw_flood() -> void:   # muddy water standing in the flooded pits
	if flood_mm == null:
		var pm := PlaneMesh.new(); pm.size = Vector2(STEP, STEP)
		flood_mm = MultiMesh.new(); flood_mm.transform_format = MultiMesh.TRANSFORM_3D; flood_mm.mesh = pm
		var mi := MultiMeshInstance3D.new(); mi.multimesh = flood_mm
		var m: StandardMaterial3D = mat.call("floodwater", Color(0.3, 0.33, 0.3, 0.85), 0.1); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mi.material_override = m; add_child(mi)
	var cells: Array = ground.cells_of("x")
	flood_mm.instance_count = cells.size()
	for k in cells.size():
		var i: int = cells[k]; var x := (i % W) * STEP + STEP / 2; var z := (i / W) * STEP + STEP / 2
		flood_mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, Vector3(x, float(ground.D.heights[i]) / 10.0 - 0.3, z)))


# ---------------------------------------------------------------- the work list, saving

func cancel(ref: int) -> void:   # an order called off: the cells nobody's started go back to how they were, their wages back; the patches in hand get finished
	var left: Array = queued.keys().filter(func(i): return int(queued[i].get("ref", 0)) == ref and not queued[i].get("taken", false))
	var back := 0; var what: String = String(NAMES.get(book.find(ref).get("kind", ""), "· the job")).split(" · ")[1]
	for i in left: back += int(queued[i].get("pay", _price(queued[i].kind, i))); queued.erase(i)
	treasury.refund_wages(back); book.shrink(ref, left.size())
	var in_hand := queued.values().any(func(q): return int(q.get("ref", 0)) == ref)
	notes.announce("Called off: %d cells of %s not started. %s냥 in wages back.%s" % [left.size(), what, Treasury.fmt(back), " The patches already in hand get finished." if in_hand else ""])
	if not queued.values().any(func(q): return q.kind == "cut"): crew.drop_empty_piles()   # (no one's still cutting: a log pile with nothing coming goes)
	_redraw_paint(); changed.emit(); marks_changed.emit()


func rows() -> Array:   # Groundworks' lines for the work list: its orders, water coming in, marked but not ordered
	var out: Array = book.rows(cancel)
	if not floods.is_empty():
		var soon := 99.0
		for i in floods: soon = minf(soon, floods[i])
		out.append(["⚠ 물이 차는 중 · water is seeping into %d cells dug in mud: they'll flood in %d s" % [floods.size(), ceili(soon)], -1.0, true])
	if not painted.is_empty():
		var n := {}
		for i in painted: n[painted[i]] = n.get(painted[i], 0) + 1
		var parts: Array = []
		for k in n: parts.append("%s %d" % [String(NAMES[k]).split(" · ")[0], n[k]])
		out.append(["칠함 · marked, not ordered yet: " + ", ".join(parts), -1.0, false])
	return out


func to_save() -> Dictionary:
	var q := {}
	for i in queued: q[str(i)] = {"kind": queued[i].kind, "burn": queued[i].burn, "ref": int(queued[i].get("ref", 0)), "pay": int(queued[i].get("pay", 0))}
	var pt := {}
	for i in painted: pt[str(i)] = painted[i]
	return {"queued": q, "painted": pt, "floods": floods.keys().map(func(i): return [i, floods[i]]), "ground_orders": book.to_save()}


func from_save(sv: Dictionary) -> void:
	book.from_save(sv.get("ground_orders", []))
	var old := {}   # (a save from before 3.21 has no orders: the cells waiting get one per job again)
	for k in sv.get("queued", {}):
		var q: Dictionary = sv.queued[k]; var i := int(k)
		var ref := int(q.get("ref", 0))
		if ref == 0 or book.find(ref).is_empty():
			var key: String = "%s %s" % [q.kind, q.burn]
			if not old.has(key): old[key] = book.add(q.kind, NAMES[q.kind], "cells", 0, bool(q.burn))
			ref = old[key]; book.find(ref).total += 1
		queued[i] = {"kind": q.kind, "burn": bool(q.burn), "ref": ref, "pay": int(q.get("pay", _price(q.kind, i)))}
	for k in sv.get("painted", {}): painted[int(k)] = sv.painted[k]
	for f in sv.get("floods", []): floods[int(f[0])] = float(f[1])
	water_dirty = true
	_redraw_paint()
