extends Node3D
## Building the walls and gates (the user's design, details filled in the way a Joseon site worked):
## pick stretches of the planned wall or gates (쌓기), order them in Korean (성벽을 / 성문을 쌓아라). The ground under them has to
## be dug; trench dug but never packed is allowed, with a warning, and what stands on it cracks later (and if most of it was
## unpacked, falls). Ox carts bring cut stone from the quarries off the west edge to a pile beside the work; workers carry it on
## their 지게. A wall goes up section by section, earth bank (내탁) behind it from the mounds, merlons on top as planned. A gate
## goes up in two stages: the stone base with its arched passage (홍예), then the wooden gate pavilion (문루) from timber carted
## over from the yard, and the doors last; the King's north and south gates are bigger, with a two-storey pavilion and an urn
## wall (옹성) round the front. A gate that isn't on a wall falls once it's up. Brick stretches burn timber in the kilns.
## Each piece is paid for when you order it. Called off part way, what's up stays (stopped) and the rest is paid back;
## picked and ordered again, it carries on from there for what's left.
## Attacks (war.gd) damage what stands: a damaged piece is mended with a repair order (고치다), paid by how bad it is,
## stone carted in and set back; one damaged past SEVERE falls, and is built again. Raiders also wreck work under way.

signal changed                             # something to save
signal picks_changed                       # what's picked to build changed: the cost line
signal ordered                            # something was ordered (the site notes that building has begun)
signal happened(event: String)            # something a worker would talk about: built, dammed, cracked, fell, washed out (Letters)
signal set_load(at: Vector3, piece: String, h: float)   # a load set in place: on a wall this high (real m), or on a gate, tower… (h -1): how high they work (Injuries)

const TalkBox = preload("res://gui/talk_box.gd")
const OrderBook = preload("res://missions/fortress/order_book.gd")
var book := OrderBook.new()     # the pieces under way, for the work list (each its own row)
var S: Dictionary                          # the site's lines and numbers (site.json)
var box: TalkBox
var mat: Callable                          # (key, colour) → a material
var blk: Callable                          # (parent, size, at, material) → a box
var notes: Node                 # the site's notes (set before setup)
const Treasury = preload("res://missions/fortress/treasury.gd")
var treasury: Treasury          # money (set before setup)
const Ground = preload("res://missions/fortress/ground.gd")
var ground: Ground              # the land (set before setup)
var stores: Node3D              # timber, earth, the yard (set before setup)
var plan: Node3D
const OrderTalk = preload("res://missions/fortress/order_talk.gd")
const Crew = preload("res://missions/fortress/crew.gd")
var crew: Crew                  # the workers: they carry the stone and timber from the piles (set before setup)
var order_talk: OrderTalk         # calling the order out in Korean (set before setup)
var selected: Array = []        # [wall index, stretch] picked to build
var psel: Array = []            # gates picked to build (the plan's part dictionaries)
var built := {}                 # stretch or part id → its building record: {state (building / stopped / done / cracked / damaged / repairing / fallen), harm, was (the state before the damage), hit (where along it), done, weak, stone, ref, paid, timber_paid; a part: stage, wood, loose, dam…}
var jobs: Array = []            # {wall, seg | part, ref, units, stone, due, reserved, next, pos, pile, t}
var carts: Array = []           # {node, job, n, goal, back, wait, home, path: the points to drive through (along a road)}
var roads: Node3D               # the roads: the carts' way and how fast they go on it (set once it's up)
const ConstructionMeshes = preload("res://missions/fortress/construction_meshes.gd")
var meshes: ConstructionMeshes  # what's built, drawn (construction_meshes.gd)
var dirty := true               # everything to be redrawn (a load, an order, something called off)
var redo := {}                  # just these pieces to redraw this frame: "s<id>" → [wall, k, section or -1], "p<id>" → [part]
var settling := {}              # id → [piece, wall, k, kind]: built pieces with a crack or a fall still to come (the rest stand: nothing to check)
var falling := {}               # id → seconds: just fell, its stones still tumbling (Effects); its heap waits for them
var effects: Node3D             # the site's effects: a collapse's falling stones and dust (set before setup)
var told := {}
const Q := Ground.Q
const UP := ["done", "cracked", "damaged", "repairing"]   # built and standing (damaged still stands)
const SEVERE := 0.7             # damaged this badly, it comes down: built again, not mended
const REPAIR := 0.8             # a repair costs this share of building it, times how damaged it is (no new trench, the old stone reused)
const QUARRY := Vector2(2.0, 0.72)   # the quarry road comes in at the west edge (x in metres, z as a fraction of the site)


func setup(p: Node3D, lines: Dictionary, talk_box: TalkBox, material: Callable, box_fn: Callable) -> void:
	plan = p; S = lines; box = talk_box; mat = material; blk = box_fn
	meshes = ConstructionMeshes.new(); meshes.name = "Meshes"; add_child(meshes); meshes.setup(self)
	book.notes = notes
	book.finished.connect(func(kind: String, _burn: bool): happened.emit({"build": "wall_built", "gate": "gate_built", "tower": "tower_built", "floodgate": "floodgate_built", "market": "market_built", "shed": "shed_built", "repair": "repaired"}.get(kind, kind)))


func B() -> Dictionary:
	return S.build


func _b(job: Dictionary) -> Dictionary:   # the build state of whatever this job is building
	return built[job.part.id] if job.has("part") else built[job.wall.segs[job.seg].id]


func unfinished(b: Dictionary) -> bool:   # being built, or stopped part way
	return b.get("state", "") in ["building", "stopped"]


func _total(d: Dictionary, w := {}, k := -1) -> int:   # all the loads (or sections) a piece takes: a part's earth for the dam, stone, then timber
	if not w.is_empty(): return units_of(w, k)
	return gate_stone(d) + gate_timber(d) + (int(B().dam_units) if d.kind == "floodgate" else 0)


func _done_of(b: Dictionary) -> int:
	return int(b.get("done", 0)) + int(b.get("wood", 0)) + int(b.get("dam", 0))


func left_of(d: Dictionary, w := {}, k := -1) -> float:   # the share still to build: 1, or less for one stopped part way (what ordering it again costs)
	var b: Dictionary = state_of(d)
	if b.get("state", "") != "stopped": return 1.0
	return clampf(1.0 - _done_of(b) / maxf(_total(d, w, k), 1.0), 0.0, 1.0)


func left_to_build() -> int:   # what the rest of the plan would cost: every piece never ordered, stopped part way, or fallen (the King weighs it on a plea)
	var t := 0
	for w in plan.walls:
		for k in w.segs.size():
			var st: String = state_of(w.segs[k]).get("state", "")
			if st in ["", "stopped", "fallen"]: t += roundi(seg_cost(w, k) * (left_of(w.segs[k], w, k) if st == "stopped" else 1.0))
	for p in plan.parts:
		var st: String = state_of(p).get("state", "")
		if st in ["", "stopped", "fallen"]: t += roundi(part_cost(p) * (left_of(p) if st == "stopped" else 1.0))
		elif st == "damaged": t += repair_cost(p)
	for w in plan.walls:
		for k in w.segs.size():
			if state_of(w.segs[k]).get("state", "") == "damaged": t += repair_cost(w.segs[k], w, k)
	return t


func standing(d: Dictionary) -> bool:   # built and still up (cracked or damaged counts)
	return state_of(d).get("state", "") in UP


func repair_cost(d: Dictionary, w := {}, k := -1) -> int:   # what mending it costs: by how damaged it is
	return roundi((seg_cost(w, k) if not w.is_empty() else part_cost(d)) * float(state_of(d).get("harm", 0.0)) * REPAIR)


func repair_loads(d: Dictionary, w := {}, k := -1) -> int:   # stone to set back
	return maxi(1, ceili(float(state_of(d).get("harm", 0.0)) * (units_of(w, k) if not w.is_empty() else gate_stone(d))))


func state_of(d: Dictionary) -> Dictionary:   # a stretch's or a part's building record ({} if it was never ordered): state building / done / cracked / fallen, how far it's got
	return built.get(d.get("id", -1), {})


func drop_picks() -> void:   # (the plan's walls and parts changed places: nothing stays picked)
	selected = []; psel = []; picks_changed.emit()


func is_picked(wall: int, k: int) -> bool:   # (picked to build, not ordered yet)
	return selected.has([wall, k])


func is_picked_part(p: Dictionary) -> bool:
	return psel.has(p)


func has_picks() -> bool:
	return not selected.is_empty() or not psel.is_empty()


func _count(kind: String) -> int:
	return psel.filter(func(p): return p.kind == kind).size()


func picks_text() -> String:   # "2구간 + 문 1 + 망루 2"
	var t: Array = []
	if not selected.is_empty(): t.append("%d구간" % selected.size())
	if _count("gate") > 0: t.append("문 %d" % _count("gate"))
	if _count("tower") > 0: t.append("망루 %d" % _count("tower"))
	if _count("floodgate") > 0: t.append("수문 %d" % _count("floodgate"))
	if _count("market") > 0: t.append("장터 %d" % _count("market"))
	if _count("shed") > 0: t.append("막사 %d" % _count("shed"))
	return " + ".join(t)


func picks_en() -> String:
	var t: Array = []
	if not selected.is_empty(): t.append("%d stretch%s" % [selected.size(), "" if selected.size() == 1 else "es"])
	if _count("gate") > 0: t.append("%d gate%s" % [_count("gate"), "" if _count("gate") == 1 else "s"])
	if _count("tower") > 0: t.append("%d watchtower%s" % [_count("tower"), "" if _count("tower") == 1 else "s"])
	if _count("floodgate") > 0: t.append("%d floodgate%s" % [_count("floodgate"), "" if _count("floodgate") == 1 else "s"])
	if _count("market") > 0: t.append("the market")
	if _count("shed") > 0: t.append("%d shed%s" % [_count("shed"), "" if _count("shed") == 1 else "s"])
	return " and ".join(t)


# ---------------------------------------------------------------- picking and ordering

func seg_of(pick: Array) -> Dictionary:
	if pick[0] >= plan.walls.size(): return {}
	var w: Dictionary = plan.walls[pick[0]]
	return w.segs[pick[1]] if pick[1] < w.segs.size() else {}


func toggle_pick(at: Vector2) -> void:   # tap a gate or a stretch: picked / not picked
	var hit: Dictionary = plan.hit_pick(at); var pi: int = hit.get("part", -1)
	if pi < 0 and roads != null and roads.hit_px(at) < (INF if hit.is_empty() else plan.seg_px(hit, at)): roads.toggle_pick(at); return   # (a road, nearer the finger than any stretch: picked like one, ordered on its own)
	if pi >= 0:
		var p: Dictionary = plan.parts[pi]
		if plan.only_a_spot(p): notes.announce("That's where the King wants %s. Run a wall through it first; then the gate can be built." % p.ko); return
		if built.has(p.id) and built[p.id].state in ["building", "done", "cracked", "repairing"]: notes.announce("That %s is already %s." % [{"gate": "gate", "tower": "watchtower", "floodgate": "floodgate", "market": "market", "shed": "shed"}[p.kind], "being built" if built[p.id].state == "building" else "being mended" if built[p.id].state == "repairing" else "built"]); return
		if psel.has(p): psel.erase(p)
		else: psel.append(p)
		plan.redraw(); picks_changed.emit(); return
	var s: Dictionary = hit
	if s.is_empty(): notes.announce("Tap a stretch of your planned wall (the blue line with stakes) or a gate. Draw the plan first in 설계."); return
	var seg: Dictionary = plan.walls[s.wall].segs[s.seg]
	if built.has(seg.id) and built[seg.id].state in ["building", "done", "cracked", "repairing"]: notes.announce("That stretch is already %s." % ("being built" if built[seg.id].state == "building" else "being mended" if built[seg.id].state == "repairing" else "built")); return
	var key := [s.wall, s.seg]
	if selected.has(key): selected.erase(key)
	else: selected.append(key)
	plan.redraw(); picks_changed.emit()


func units_of(w: Dictionary, k: int) -> int:
	return maxi(1, roundi(plan.seg_len(w, k) / Q / float(B().unit_m)))


func seg_cost(w: Dictionary, k: int) -> int:
	var s: Dictionary = w.segs[k]; var c: Dictionary = S.plan.cost
	return roundi(plan.seg_len(w, k) / Q * float(s.h) * float(s.t) * float(c[s.mat]))


func timber_need(w: Dictionary, k: int) -> int:   # bricks are fired in kilns: timber
	var s: Dictionary = w.segs[k]
	if s.mat == "stone": return 0
	var n := ceili(float(units_of(w, k)) / float(B().brick_units_per_timber))   # (a kiln-load of timber fires enough brick for 4 sections)
	return n if s.mat == "brick" else ceili(n / 2.0)


func is_big(p: Dictionary) -> bool:   # 장안문 and 팔달문: two-storey pavilions and an urn wall in front
	return p.get("king", false) and p.get("key", "") in ["north", "south"]


func gate_stone(p: Dictionary) -> int:   # stone loads: a gate's base (and the urn wall); a tower's body, more the taller it is; a market's footing stones
	if p.kind == "market": return maxi(2, roundi(float(B().market_stone) * float(p.size) * float(p.size)))
	if p.kind == "shed": return 0   # (timber posts and a thatched roof: no stone to cart)
	if p.kind == "tower": return maxi(4, roundi(float(B().tower_stone) * float(p.size) * float(p.get("h", 8.0)) / 8.0))
	if p.kind == "floodgate": return maxi(6, roundi(float(B().flood_stone) * float(p.size) * float(p.get("arches", 5.0)) / 5.0))
	return gate_base(p) + (roundi(float(B().gate_ong) * float(p.size)) if is_big(p) else 0)


func gate_base(p: Dictionary) -> int:
	if p.kind != "gate": return gate_stone(p)
	return roundi(float(B().gate_stone) * float(p.size))


func gate_timber(p: Dictionary) -> int:   # timber carted to it once the stone's up: a gate's pavilion and doors; a tower's pavilion (if it has one)
	if p.kind == "market": return roundi(float(B().market_timber) * float(p.size) * float(p.size))   # (its stalls)
	if p.kind == "shed": return roundi(float(B().shed_timber) * float(p.size))
	if p.kind in ["tower", "floodgate"]: return roundi(float(B()[p.kind + "_timber"]) * float(p.size)) if p.get("roof", "yes") == "yes" else 0
	return roundi((float(B().gate_timber) + (float(B().gate_timber_big) if is_big(p) else 0.0)) * float(p.size))


func part_timber(p: Dictionary) -> int:   # all the timber it takes (paid when ordered): the above, and the kilns for brick
	return gate_timber(p) + (ceili(gate_stone(p) / float(B().brick_units_per_timber)) if p.get("mat", "stone") == "brick" else 0)


func part_cost(p: Dictionary) -> int:
	return plan.part_cost(p)


func picked_cost() -> int:
	var t := 0
	for p in selected:
		if seg_of(p).is_empty(): continue
		var w: Dictionary = plan.walls[p[0]]
		t += repair_cost(w.segs[p[1]], w, p[1]) if _damaged(w.segs[p[1]]) else _seg_left_cost(w, p[1])
	for p in psel: t += repair_cost(p) if _damaged(p) else roundi(part_cost(p) * left_of(p))
	return t


func picked_timber() -> int:   # the timber what's picked will take from the yard (paid when ordered; mending takes none)
	var t := 0
	for p in selected:
		if seg_of(p).is_empty() or _damaged(seg_of(p)): continue
		var w: Dictionary = plan.walls[p[0]]; t += roundi(timber_need(w, p[1]) * left_of(w.segs[p[1]], w, p[1]))
	for p in psel:
		if not _damaged(p): t += roundi(part_timber(p) * left_of(p))
	return t


func _damaged(d: Dictionary) -> bool:
	return state_of(d).get("state", "") == "damaged"


func _seg_left_cost(w: Dictionary, k: int) -> int:
	return roundi(seg_cost(w, k) * left_of(w.segs[k], w, k))


func _seg_cells(w: Dictionary, k: int) -> Array:   # the trench cells under one stretch
	var e: Array = plan.seg_ends(w, k); var a: Vector2 = e[0]; var b: Vector2 = e[1]; var half := float(w.segs[k].t) * Q / 2.0 + 1.0
	var out: Array = []
	var c0 := int(minf(a.x, b.x) / ground.STEP) - 3; var c1 := int(maxf(a.x, b.x) / ground.STEP) + 3
	var r0 := int(minf(a.y, b.y) / ground.STEP) - 3; var r1 := int(maxf(a.y, b.y) / ground.STEP) + 3
	for r in range(maxi(r0, 0), mini(r1, ground.H - 1) + 1):
		for c in range(maxi(c0, 0), mini(c1, ground.W - 1) + 1):
			if plan.dist_seg(Vector2(c * ground.STEP + ground.STEP / 2, r * ground.STEP + ground.STEP / 2), a, b) <= half: out.append(r * ground.W + c)
	return out


const GATE_L := 4.8             # a gate's length along the wall at size 1 (game metres: 19 m real); size runs SIZES
const TOWER_L := 3.0            # a watchtower's, along the wall
const PASSAGE := 1.3            # a floodgate passage's width
const SIZES := Vector2(0.6, 2.0)   # the smallest and largest a part can be (× those)
const MARKET_L := 10.0          # the King's market (장터) at size 1: a square 40 m by 24 m real, two rows of stalls along a street
const MARKET_D := 6.0
const SHED_L := 3.0            # a shed (막사) at size 1: 12 m by 6 m real, timber posts, a thatched roof; workers sleep in it, timber and rice keep dry
const SHED_D := 1.5


func beds(p: Dictionary) -> int:   # workers a shed sleeps
	return roundi(float(B().shed_beds) * float(p.size))


func sheds_up() -> Array:   # the sheds standing: where the crew sleeps
	return plan.parts.filter(func(p): return p.kind == "shed" and standing(p))


func gate_dims(p: Dictionary) -> Dictionary:   # game metres; heights as shaped (Construction's meshes bring them to scale). L along the wall, D across it (the passage runs across)
	var sz := float(p.size)
	return {"L": GATE_L * sz, "D": 3.4 * sz, "bh": 3.4 + 1.0 * sz, "aw": 1.5 + 0.3 * sz, "ah": 2.2 + 0.3 * sz}


func wall_t(q: Vector2) -> float:   # how thick the wall is where a part sits (game metres)
	var s: Dictionary = plan.seg_near(q)
	return float(s.get("t", 6)) * Q


func part_rect(p: Dictionary) -> Array:   # [centre, along the wall, length along, depth across] of its footprint (game metres)
	var q := Vector2(p.x, p.z); var dir: Vector2 = plan.wall_dir_near(q); var sz := float(p.size)
	if p.kind == "tower":   # a 치: it juts out from the wall's outer face, its back in line with the wall's inner face
		var D := 2.8 * sz; var out := -inner_at(q, dir)
		return [q + out * (D / 2 - wall_t(q) / 2), dir, TOWER_L * sz, D]
	if p.kind == "floodgate": return [q, dir, plan.flood_span(p), 3.0 * sz]
	if p.kind == "market": return [q, Vector2(1, 0), MARKET_L * sz, MARKET_D * sz]   # (square to the land, not to a wall)
	if p.kind == "shed": return [q, Vector2(1, 0), SHED_L * sz, SHED_D * sz]
	var g := gate_dims(p)
	return [q, dir, float(g.L), float(g.D)]


func part_cells(p: Dictionary) -> Array:   # the ground under a gate's base or a tower's body
	var rr := part_rect(p); var c: Vector2 = rr[0]; var dir: Vector2 = rr[1]; var L: float = rr[2]; var D: float = rr[3]; var acr := Vector2(-dir.y, dir.x)
	var R := maxf(L, D) / 2 + 2.0
	var out: Array = []
	for r in range(maxi(int((c.y - R) / ground.STEP), 0), mini(int((c.y + R) / ground.STEP), ground.H - 1) + 1):
		for cc in range(maxi(int((c.x - R) / ground.STEP), 0), mini(int((c.x + R) / ground.STEP), ground.W - 1) + 1):
			var q := Vector2(cc * ground.STEP + ground.STEP / 2, r * ground.STEP + ground.STEP / 2) - c
			if absf(q.dot(dir)) <= L / 2 and absf(q.dot(acr)) <= D / 2: out.append(r * ground.W + cc)
	return out


func order() -> void:   # the order in Korean: the verb, then the ending (walls are stacked, 쌓다; a market is built, 짓다: ordered on its own)
	if not has_picks(): notes.announce(B().pick_hint, true); return
	var hurt := selected.filter(func(p): return _damaged(seg_of(p))).size() + psel.filter(_damaged).size()
	if hurt > 0:   # mending what an attack damaged: its own order (고치다), on its own
		if hurt < selected.size() + psel.size(): notes.announce("Order the mending on its own: damaged pieces are mended (고치다), new ones built.", true); return
		order_talk.ask(S.jobs.repair, _frame(), _give_repair); return
	var houses := _count("market") + _count("shed")   # buildings: 짓다, ordered on their own
	if houses > 0:
		if houses < psel.size() or not selected.is_empty(): notes.announce("Order the market (and sheds) on their own: walls and gates are stacked (쌓다), but a building is built (짓다).", true); return
		order_talk.ask(S.jobs.raise, _frame(), _give); return
	order_talk.ask(S.jobs.build, _frame(), _give)


func _frame() -> String:   # "성벽을 ___", "망루를 ___", "성벽과 성문을 ___", "성벽, 성문과 망루를 ___": whatever's picked
	var N: Dictionary = B().nouns; var names: Array = []
	if not selected.is_empty(): names.append(N.wall)
	if _count("gate") > 0: names.append(N.gate)
	if _count("tower") > 0: names.append(N.tower)
	if _count("floodgate") > 0: names.append(N.floodgate)
	if _count("market") > 0: names.append(N.market)
	if _count("shed") > 0: names.append(N.shed)
	var fin := func(w: String) -> bool: return (w.unicode_at(w.length() - 1) - 0xAC00) % 28 != 0   # (ends in a consonant: 을, 과; a vowel: 를, 와)
	var last: String = names.back(); var obj: String = last + ("을" if fin.call(last) else "를")
	if names.size() == 1: return obj + " ___"
	var before: String = names[names.size() - 2]
	var head := ", ".join(names.slice(0, names.size() - 2))
	return (head + ", " if head != "" else "") + before + ("과" if fin.call(before) else "와") + " " + obj + " ___"


func _dug(cells: Array) -> float:   # -1: not dug (under dug_enough, 90%); otherwise the share left unpacked
	var dug := cells.filter(func(i): return ground.kind_of(i) in ["d", "p"]).size()
	if cells.is_empty() or dug < cells.size() * float(B().dug_enough): return -1.0
	return float(cells.filter(func(i): return ground.kind_of(i) == "d").size()) / cells.size()


func _give(v: Dictionary, lines: Array) -> void:   # the order was understood: what goes up, if it can
	var F := order_talk.F
	if not v.get("right", false):
		order_talk.wrong_word(v, picked_cost() / 10, lines)
	else:
		# what can go up: the ground under it has to be dug; unpacked trench is allowed, with a warning
		var ok: Array = []; var no_trench := 0; var weak_any := false; var timber := 0; var total := 0; var loose := false
		for p in selected:
			var w: Dictionary = plan.walls[p[0]]; var weak := _dug(_seg_cells(w, p[1]))
			if weak < 0: no_trench += 1; continue
			if weak > float(B().unpacked_warn): weak_any = true
			var left := left_of(w.segs[p[1]], w, p[1]); var tb := roundi(timber_need(w, p[1]) * left); var mn := _seg_left_cost(w, p[1])
			ok.append({"pick": p, "weak": weak}); timber += tb; total += mn
		var dam_earth := 0; var across := false
		for p in selected:
			var w: Dictionary = plan.walls[p[0]]
			if plan.seg_crossings(w, p[1]).any(func(h): return not plan.has_floodgate_at(h)): across = true
		var unclear := 0
		for p in psel:
			if p.kind in ["market", "shed"]:   # no trench: the ground only has to be cleared of trees and brush
				if part_cells(p).any(func(i): return ground.has_plants(i)): unclear += 1; continue
				ok.append({"part": p, "weak": 0.0}); timber += roundi(part_timber(p) * left_of(p)); total += roundi(part_cost(p) * left_of(p)); continue
			var weak := 0.0 if p.kind == "floodgate" else _dug(part_cells(p))   # (a floodgate stands in the water: its footings are dug inside the dam)
			if p.kind == "floodgate": dam_earth += int(B().dam_units) * int(B().dam_earth)
			if weak < 0: no_trench += 1; continue
			if weak > float(B().unpacked_warn): weak_any = true
			if plan.loose(p): loose = true
			var tb := roundi(part_timber(p) * left_of(p)); var mn := roundi(part_cost(p) * left_of(p))
			ok.append({"part": p, "weak": weak}); timber += tb; total += mn
		if unclear > 0: notes.announce("It can't be built yet: trees or brush still stand where it goes. Clear it first (베기).", true)
		if no_trench > 0:
			lines.append({"who": F, "ko": B().need_trench})
			notes.announce("%d can't be built yet: the ground under it isn't dug. Mark the trench with 검토 → 이대로 파기, then dig (and pack)." % no_trench, true)
		var gates := ok.filter(func(o): return o.has("part")).size()
		if ok.is_empty(): pass
		elif timber > stores.timber():
			lines.append({"who": F, "ko": B().no_timber_gate if gates > 0 else B().no_timber})
			notes.announce("목재 · timber: %d needed, you have %d." % [timber, stores.timber()], true)   # (the numbers only: the foreman has said what to do)
		elif dam_earth > stores.earth():
			lines.append({"who": F, "ko": B().no_earth_dam}); notes.announce("Not enough earth to dam the stream: the floodgate needs %d 흙 for its cofferdam, you have %d. Dig somewhere dry first." % [dam_earth, stores.earth()], true)
		elif not order_talk.can_pay(total, lines): pass
		else:
			treasury.pay_wages(total); stores.take_timber(timber)
			lines.append({"who": F, "ko": S.yes}); lines.append({"who": F, "ko": B().gate_carts if ok.any(func(o): return o.has("part") and gate_timber(o.part) > 0) else B().carts})
			if weak_any: lines.append({"who": F, "ko": B().weak_warn})
			if across: lines.append({"who": F, "ko": S.plan.review.stream}); notes.announce("⚠ That wall crosses the stream with no floodgate planned there: the water will back up and wash it out. Place a floodgate (설계 → 수문) where it crosses.", true)
			if dam_earth > 0: lines.append({"who": F, "ko": B().flood_dam})
			if loose: lines.append({"who": F, "ko": B().gate_loose if ok.any(func(o): return o.has("part") and o.part.kind == "gate" and plan.loose(o.part)) else B().tower_loose})
			for o in ok:
				if o.has("part"): _start_gate(o.part, o.weak)
				else: _start(o.pick, o.weak)
			var walls := ok.size() - gates; var what: Array = []
			var ng := ok.filter(func(o): return o.has("part") and o.part.kind == "gate").size(); var nt := gates - ng
			if walls > 0: what.append("%d stretch%s of wall" % [walls, "" if walls == 1 else "es"])
			if ng > 0: what.append("%d gate%s" % [ng, "" if ng == 1 else "s"])
			var nf := ok.filter(func(o): return o.has("part") and o.part.kind == "floodgate").size(); nt -= nf
			var nm := ok.filter(func(o): return o.has("part") and o.part.kind == "market").size(); nt -= nm
			if nm > 0: what.append("the market")
			var nh := ok.filter(func(o): return o.has("part") and o.part.kind == "shed").size(); nt -= nh
			if nh > 0: what.append("%d shed%s" % [nh, "" if nh == 1 else "s"])
			if nt > 0: what.append("%d watchtower%s" % [nt, "" if nt == 1 else "s"])
			if nf > 0: what.append("%d floodgate%s (the crew dams the stream first, with %d 흙)" % [nf, "" if nf == 1 else "s", dam_earth])
			notes.announce("Ordered: building %s. Paid %s냥%s. Ox carts are bringing stone from the quarry%s." % [" and ".join(what), Treasury.fmt(total), (", %d timber" % timber) if timber > 0 else "", "; timber for the pavilions and stalls comes from the yard once the stone is up" if ok.any(func(o): return o.has("part") and gate_timber(o.part) > 0) else ""])
			if weak_any: notes.announce("⚠ Some of the ground under it was never packed (다지기). It will crack there later, and may fall.", true)
			if loose: notes.announce("⚠ Something that isn't on a wall stands on its own: once it's up, it falls.", true)
			selected = selected.filter(func(p): return not ok.any(func(o): return o.get("pick", []) == p))
			psel = psel.filter(func(p): return not ok.any(func(o): return o.has("part") and is_same(o.part, p)))
	plan.redraw(); picks_changed.emit()


func _give_repair(v: Dictionary, lines: Array) -> void:   # the mending was understood: stone carted in for each damaged piece, paid by how bad it is
	var F := order_talk.F
	if not v.get("right", false): order_talk.wrong_word(v, picked_cost() / 10, lines); plan.redraw(); picks_changed.emit(); return
	var total := picked_cost()
	if not order_talk.can_pay(total, lines): plan.redraw(); picks_changed.emit(); return
	treasury.pay_wages(total)
	lines.append({"who": F, "ko": S.yes})
	for p in selected:
		var w: Dictionary = plan.walls[p[0]]; _start_repair(w.segs[p[1]], w, p[1])
	for p in psel: _start_repair(p)
	notes.announce("Ordered: mending %s. Paid %s냥. Ox carts are bringing stone from the quarry." % [picks_en(), Treasury.fmt(total)])
	selected = []; psel = []
	plan.redraw(); picks_changed.emit()


func _start_repair(d: Dictionary, w := {}, k := -1) -> void:
	var b: Dictionary = built[d.id]
	b.state = "repairing"; b.fix = repair_loads(d, w, k); b.fixed = 0; b.harm0 = float(b.harm); b.stone = 0
	b.ref = book.add("repair", NAMES.repair, "loads", int(b.fix))
	_repair_job(d, w, k); ordered.emit(); dirty = true; changed.emit()


func _repair_job(d: Dictionary, w := {}, k := -1) -> void:   # stone to the damaged piece, set back load by load
	var b: Dictionary = built[d.id]
	var job := {"repair": true, "ref": int(b.ref), "units": int(b.fix), "reserved": 0, "next": int(b.fixed), "due": 0, "t": 0.0}
	if w.is_empty(): job.part = d; job.pos = _gate_pile(d)
	else: job.wall = w; job.seg = k; job.pos = _pile_pos(w, k)
	job.pile = Node3D.new(); job.pile.position = job.pos; job.pile.scale = Vector3.ONE * Q; add_child(job.pile); jobs.append(job); _show_pile(job)
	var still := int(b.fix) - int(b.fixed) - int(b.stone)
	if still > 0: job.due = still; _send(job, still, _quarry(), false)


func _placed_repair(job: Dictionary) -> void:   # one more load set back
	var b := _b(job); var d: Dictionary = job.part if job.has("part") else job.wall.segs[job.seg]
	b.fixed += 1; b.harm = float(b.harm0) * (1.0 - float(b.fixed) / float(b.fix)); book.progress(int(job.ref)); changed.emit()
	if int(b.fixed) < int(job.units): return
	b.state = b.get("was", "done")
	for key in ["harm", "harm0", "fix", "fixed", "was", "hit"]: b.erase(key)
	job.pile.queue_free(); jobs.erase(job); _redo_piece(d, {} if job.has("part") else job.wall, -1 if job.has("part") else int(job.seg))
	notes.announce("✓ Mended: it stands as it was built.")
	plan.redraw()


func damage(id: int, harm: float, hit := 0.5) -> String:   # an attack hit it (war.gd): "" nothing, "damaged", "wrecked" (work under way set back) or "fell"
	if not built.has(id) or harm <= 0.0: return ""
	var b: Dictionary = built[id]; var d := _piece_of(id)
	if d.is_empty(): return ""
	var w: Dictionary = d.get("w", {}); var k: int = d.get("k", -1); var piece: Dictionary = d.piece
	if b.state in ["building", "stopped"]:   # raiders tear down and burn what's going up: sections lost, to be built again
		if b.has("stage") and b.stage != "stone": return ""   # (a pavilion going up, or a dam: left alone)
		var lost := mini(int(b.done), ceili(int(b.done) * harm))
		if lost <= 0: return ""
		b.done = int(b.done) - lost
		for j in jobs:
			if not j.get("repair", false) and is_same(_b(j), b): j.next = maxi(int(j.next) - lost, int(b.done) + int(j.reserved)); j.due += lost; _send(j, lost, _quarry(), false)
		var row: Dictionary = book.find(int(b.get("ref", -1)))
		if not row.is_empty(): row.done = _done_of(b)
		_redo_piece(piece, w, k); changed.emit(); return "wrecked"
	if not b.state in UP: return ""
	if b.state == "repairing": _cancel_repair(id)
	var h := clampf(float(b.get("harm", 0.0)) + harm, 0.0, 1.0)
	if h >= SEVERE:   # it comes down: built again from the start
		for key in ["harm", "harm0", "fix", "fixed", "was", "hit"]: b.erase(key)
		b.state = "fallen"; settling.erase(id); _bring_down(piece, w, k); _redo_piece(piece, w, k); changed.emit(); plan.redraw(); return "fell"
	if b.state != "damaged": b.was = b.state
	b.state = "damaged"; b.harm = h; b.hit = hit; _redo_piece(piece, w, k); changed.emit(); plan.redraw(); return "damaged"


func _piece_of(id: int) -> Dictionary:   # {piece, w, k} for a stretch, {piece} for a part
	for w in plan.walls:
		for k in w.segs.size():
			if int(w.segs[k].id) == id: return {"piece": w.segs[k], "w": w, "k": k}
	for p in plan.parts:
		if int(p.id) == id: return {"piece": p}
	return {}


func _cancel_repair(id: int) -> void:   # (hit again while being mended: the mending stops; the stone set back so far counts)
	for j in jobs.duplicate():
		if j.get("repair", false) and is_same(_b(j), built[id]): cancel(int(j.ref))


const NAMES := {"repair": "고치기 · mending what was damaged", "build": "쌓기 · building the wall", "gate": "문 · building a gate", "tower": "망루 · building a watchtower", "floodgate": "수문 · building a floodgate", "market": "장터 · building the market", "shed": "막사 · building a shed"}


func _start(p: Array, weak: float) -> void:   # a stretch under way (or carrying on from where it stopped): its pile spot, its carts
	var w: Dictionary = plan.walls[p[0]]; var k: int = p[1]; var s: Dictionary = w.segs[k]
	var b: Dictionary = built.get(s.id, {})
	if b.get("state", "") == "stopped": b.state = "building"; b.weak = maxf(float(b.weak), weak)
	else: b = {"state": "building", "done": 0, "weak": weak, "stone": 0}; built[s.id] = b
	b.ref = _book_row(s, "build", w, k)
	_seg_job(w, k)
	ordered.emit(); dirty = true


func _start_gate(p: Dictionary, weak: float) -> void:   # the stone base first (a floodgate: its cofferdam before that); the pavilion's timber is sent for once it's up
	var b: Dictionary = built.get(p.id, {})
	if b.get("state", "") == "stopped": b.state = "building"; b.weak = maxf(float(b.weak), weak)
	else:
		b = {"state": "building", "stage": "stone", "done": 0, "wood": 0, "weak": weak, "stone": 0, "loose": plan.loose(p)}; built[p.id] = b
		if p.kind == "floodgate": b.stage = "dam"; b.dam = 0   # first the cofferdam: earth from the mounds, carried up and heaped across the stream above it
		if p.kind == "shed": b.stage = "wood"   # (all timber: carted from the yard)
	b.ref = _book_row(p, p.kind)
	_part_job(p)
	ordered.emit(); dirty = true


func _book_row(d: Dictionary, kind: String, w := {}, k := -1) -> int:   # its row on the work list, as far on as it is
	var ref := book.add(kind, NAMES[kind], "sections" if kind == "build" else "loads", _total(d, w, k))
	book.find(ref).done = _done_of(built[d.id])
	return ref


func _seg_job(w: Dictionary, k: int) -> void:   # the work on a stretch from where its record says it's got to: the pile, and carts for the stone not there yet
	var s: Dictionary = w.segs[k]; var b: Dictionary = built[s.id]; var units := units_of(w, k)
	var job := {"wall": w, "seg": k, "ref": int(b.ref), "units": units, "reserved": 0, "next": int(b.done), "due": 0, "t": 0.0}
	job.pos = _pile_pos(w, k); job.pile = Node3D.new(); job.pile.position = job.pos; job.pile.scale = Vector3.ONE * Q; add_child(job.pile); jobs.append(job); _show_pile(job)
	var still := units - int(b.done) - int(b.stone)
	if still > 0: job.due = still; _send(job, still, _quarry(), false)


func _part_job(p: Dictionary) -> void:   # the same for a gate, tower or floodgate, at whatever stage it's at
	var b: Dictionary = built[p.id]; var wood: bool = b.stage == "wood"
	if b.stage == "dam":   # heaping the cofferdam: the earth's at hand, from the mounds
		var jd := {"part": p, "ref": int(b.ref), "units": int(B().dam_units), "reserved": 0, "next": int(b.dam), "due": 0, "t": 0.0}
		jd.pos = _gate_pile(p); jd.pile = Node3D.new(); jd.pile.position = jd.pos; jd.pile.scale = Vector3.ONE * Q; add_child(jd.pile); jobs.append(jd); b.stone = int(B().dam_units) - int(b.dam); _show_pile(jd)
		crew.wake(); return
	var units := gate_timber(p) if wood else gate_stone(p); var done := int(b.wood if wood else b.done)
	var job := {"part": p, "ref": int(b.ref), "units": units, "reserved": 0, "next": done, "due": 0, "t": 0.0}
	job.pos = _gate_pile(p); job.pile = Node3D.new(); job.pile.position = job.pos; job.pile.scale = Vector3.ONE * Q; add_child(job.pile); jobs.append(job); _show_pile(job)
	var still := units - done - int(b.stone)
	if still > 0: job.due = still; _send(job, still, stores.yard_pos() if wood else _quarry(), wood)


func cancel(ref: int) -> void:   # called off: what's up stays (stopped), the stone at the pile and on the carts goes back, and the rest is paid back
	var job: Dictionary = {}
	for j in jobs:
		if int(j.ref) == ref: job = j
	book.drop(ref)
	if job.is_empty(): return
	if job.get("repair", false):   # mending called off: what's set back stays; the rest is paid back; it's damaged still
		var rb := _b(job); var rd: Dictionary = job.part if job.has("part") else job.wall.segs[job.seg]
		for c in carts.duplicate():
			if is_same(c.job, job): (c.node as Node).queue_free(); carts.erase(c)
		job.pile.queue_free(); jobs.erase(job)
		var back := roundi(float(rb.harm) / maxf(float(rb.harm0), 0.001) * ((part_cost(rd) if not job.has("wall") else seg_cost(job.wall, job.seg)) * float(rb.harm0) * REPAIR))
		rb.state = "damaged"; rb.stone = 0
		for key in ["harm0", "fix", "fixed", "ref"]: rb.erase(key)
		treasury.refund_wages(back); notes.announce("Called off: the mending. %s냥 back; it stays damaged." % Treasury.fmt(back))
		dirty = true; changed.emit(); plan.redraw(); picks_changed.emit(); return
	var b := _b(job); var d: Dictionary = job.part if job.has("part") else job.wall.segs[job.seg]
	var w: Dictionary = {} if job.has("part") else job.wall; var k: int = -1 if job.has("part") else int(job.seg)
	var left := clampf(1.0 - _done_of(b) / maxf(_total(d, w, k), 1.0), 0.0, 1.0)
	var money := roundi((part_cost(d) if w.is_empty() else seg_cost(w, k)) * left); var timber := roundi((part_timber(d) if w.is_empty() else timber_need(w, k)) * left)
	for c in carts.duplicate():
		if is_same(c.job, job): (c.node as Node).queue_free(); carts.erase(c)
	job.pile.queue_free(); jobs.erase(job)
	b.stone = 0; b.erase("ref")
	var what: String = String(NAMES["build" if w.is_empty() == false else d.kind]).split(" · ")[1]
	if _done_of(b) == 0: built.erase(d.id)   # (nothing up yet: back to just the plan)
	else: b.state = "stopped"
	treasury.refund_wages(money); stores.return_timber(timber)
	notes.announce("Called off: %s. %s back%s.%s" % [what, ("%s냥" % Treasury.fmt(money)), (" and %d timber" % timber) if timber > 0 else "", " What's up stays; pick it and order it again (쌓기) to finish it, for the rest of the cost." if built.has(d.id) else ""])
	dirty = true; changed.emit(); plan.redraw(); picks_changed.emit()


func _send(job: Dictionary, n: int, from: Vector3, wood: bool) -> void:   # enough carts for n loads, a few seconds apart
	var per := int(B().timber_per_cart if wood else B().stone_per_cart)
	for c in ceili(float(n) / per): _cart(job, mini(per, n - c * per), c * float(B().cart_gap), from, wood)


func _quarry() -> Vector3:
	return Vector3(QUARRY.x, 0, ground.H * ground.STEP * QUARRY.y)


func _centre() -> Vector2:   # the middle of all the walls: the inside of the fortress
	var c := Vector2.ZERO; var n := 0
	for ww in plan.walls:
		for q in ww.pts: c += q; n += 1
	return c / maxf(n, 1)


func inner_of(w: Dictionary, k: int) -> Vector2:   # which side of the stretch is inside the fortress
	var e: Array = plan.seg_ends(w, k); var a: Vector2 = e[0]; var b: Vector2 = e[1]
	var d := (b - a).normalized(); var side := Vector2(-d.y, d.x)
	return side if (_centre() - (a + b) / 2).dot(side) > 0 else -side


func inner_at(q: Vector2, dir: Vector2) -> Vector2:
	var side := Vector2(-dir.y, dir.x)
	return side if (_centre() - q).dot(side) > 0 else -side


func _pile_pos(w: Dictionary, k: int) -> Vector3:
	var e: Array = plan.seg_ends(w, k); var mid: Vector2 = ((e[0] as Vector2) + (e[1] as Vector2)) / 2
	var p := mid + inner_of(w, k) * (float(w.segs[k].t) * Q + 3.5)
	return Vector3(p.x, ground.height_at(p.x, p.y), p.y)


func _gate_pile(p: Dictionary) -> Vector3:   # inside the wall, off to one side (so a gate's way through stays clear)
	var c := Vector2(p.x, p.z); var dir: Vector2 = plan.wall_dir_near(c); var rr := part_rect(p)
	var back := wall_t(c) / 2 if p.kind == "tower" else float(rr[3]) / 2
	var along := float(rr[2]) / 2 + (1.5 if p.kind == "floodgate" else 0.0)   # (a floodgate's: up on the bank, off the water)
	var q: Vector2 = c + inner_at(c, dir) * (back + 3.5) + dir * along
	return Vector3(q.x, ground.height_at(q.x, q.y), q.y)


# ---------------------------------------------------------------- ox carts: stone from the quarry, timber from the yard

func _cart(job: Dictionary, n: int, wait: float, from: Vector3, wood := false) -> void:
	var c := Node3D.new(); c.position = from; c.visible = false; c.scale = Vector3.ONE * Q; add_child(c)   # (an ox cart, life-size, at the land's quarter)
	var wd: Material = mat.call("cart_wood", Color(0.45, 0.3, 0.18)); var ox: Material = mat.call("ox", Color(0.42, 0.28, 0.17)); var stone: Material = mat.call("cart_stone", Color(0.72, 0.7, 0.66))
	blk.call(c, Vector3(1.4, 0.3, 2.4), Vector3(0, 0.9, 0), wd)
	for s in [-1, 1]:
		var wh := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.55; cy.bottom_radius = 0.55; cy.height = 0.12; cy.radial_segments = 10; wh.mesh = cy; wh.material_override = wd
		wh.rotation.z = PI / 2; wh.position = Vector3(s * 0.8, 0.55, -0.3); c.add_child(wh)
	blk.call(c, Vector3(0.9, 0.85, 1.8), Vector3(0, 1.2, 3.2), ox); blk.call(c, Vector3(0.45, 0.45, 0.55), Vector3(0, 1.45, 4.3), ox)   # (the ox: no face)
	if wood:
		var lg: Material = mat.call("cart_log", Color(0.5, 0.36, 0.22))
		for q in 5: blk.call(c, Vector3(0.22, 0.22, 2.6), Vector3(-0.5 + (q % 3) * 0.5, 1.2 + (q / 3) * 0.22, -0.2), lg)
	else:
		for q in 4: blk.call(c, Vector3(0.55, 0.4, 0.5), Vector3(-0.3 + (q % 2) * 0.6, 1.25, -0.6 + (q / 2) * 0.8), stone)
	var goal: Vector3 = job.pos + Vector3(0, 0, -0.9)
	carts.append({"node": c, "job": job, "n": n, "goal": goal, "back": false, "wait": wait, "home": from, "wood": wood, "path": _way(from, goal)})


func _drive(c: Dictionary, dt: float) -> void:
	if c.wait > 0: c.wait -= dt; return
	var n: Node3D = c.node; n.visible = true
	var path: Array = c.get("path", [])
	var to: Vector3 = (path[0] if not path.is_empty() else c.goal) - n.position; to.y = 0
	if to.length() > 0.6:
		n.position += to.normalized() * minf(to.length(), float(B().cart_speed) * (roads.speed_at(n.position, true) if roads != null else 1.0) * dt); n.position.y = ground.height_at(n.position.x, n.position.z); n.rotation.y = atan2(to.x, to.z); return
	if not path.is_empty(): path.pop_front(); return   # (the next bend of the road)
	if not c.back:   # unloaded at the pile
		var job: Dictionary = c.job
		_b(job).stone += int(c.n); job.due -= int(c.n); _show_pile(job)
		for k in n.get_children():
			if k is MeshInstance3D and k.position.y > 1.1: k.queue_free()
		c.back = true; c.goal = c.home; c.path = _way(n.position, c.home)
		crew.wake()
	else: carts.erase(c); n.queue_free()


func _way(a: Vector3, b: Vector3) -> Array:   # the way a cart goes: along built road where that's quicker
	return roads.route(a, b) if roads != null else []


func _show_pile(job: Dictionary) -> void:   # cut stone (or timber) stacked by the work
	var p: Node3D = job.pile
	for c in p.get_children(): c.queue_free()
	var n := mini(int(_b(job).stone), 30)
	if job.get("repair", false): pass
	elif job.has("part") and built[job.part.id].stage == "dam":   # earth in baskets, ready for the dam
		var em: Material = mat.call("earth_pile", Color(0.45, 0.34, 0.22))
		for k in n: blk.call(p, Vector3(0.5, 0.35, 0.5), Vector3((k % 3) * 0.55 - 0.55, 0.17 + (k / 3) * 0.35, 0), em)
		return
	if job.has("part") and not job.get("repair", false) and built[job.part.id].stage == "wood":
		var lg: Material = mat.call("cart_log", Color(0.5, 0.36, 0.22))
		for k in n: blk.call(p, Vector3(0.2, 0.2, 2.4), Vector3((k % 6) * 0.24 - 0.6, 0.1 + (k / 6) * 0.2, 0), lg)
		return
	var stone: Material = mat.call("cart_stone", Color(0.72, 0.7, 0.66))
	for k in n: blk.call(p, Vector3(0.55, 0.4, 0.5), Vector3((k % 5) * 0.6 - 1.2, 0.2 + (k / 10) * 0.42, ((k / 5) % 2) * 0.6), stone)


# ---------------------------------------------------------------- the crew: from the pile to the work

func _open(j: Dictionary) -> bool:
	var b := _b(j)
	return b.state in ["building", "repairing"] and int(b.stone) - int(j.reserved) > 0 and int(j.next) < int(j.units)


func has_work() -> bool:
	return jobs.any(_open)


func assign(w: Dictionary) -> bool:   # work with material waiting and pieces left: the one with the fewest hands on it, then the nearest
	var best: Dictionary = {}; var bd := INF; var bh := 1 << 30; var n: Node3D = w.node   # (the playtest: nearest-first left a floodgate across the stream at 6/26 for months while the walls by the camp rose)
	for j in jobs:
		if not _open(j): continue
		var d: float = n.position.distance_to(j.pos); var h := int(j.get("hands", 0))
		if h < bh or (h == bh and d < bd): bh = h; bd = d; best = j
	if best.is_empty(): return false
	best.reserved += 1; best.hands = int(best.get("hands", 0)) + 1; var u: int = best.next; best.next += 1
	crew.carry(w, best.pos, _unit_pos(best, u), func():   # a load off the pile…
		if not jobs.any(func(j): return is_same(j, best)): return   # (called off on the way: the load goes back)
		_b(best).stone -= 1; best.reserved -= 1; _show_pile(best),
		func():   # …and into the work
			if not jobs.any(func(j): return is_same(j, best)): return
			best.hands -= 1
			if best.get("repair", false): _placed_repair(best)
			elif best.has("part"): _placed_gate(best)
			else: _placed(best))
	return true


func _unit_pos(job: Dictionary, u: int) -> Vector3:
	var p: Vector2
	if job.has("part") and not job.get("repair", false) and built[job.part.id].stage == "dam":   # heaping earth across the stream, upstream of the floodgate
		var sa: Array = stream_at(Vector2(job.part.x, job.part.z)); var dc: Vector2 = (sa[0] as Vector2) - (sa[1] as Vector2) * dam_back(job.part)
		p = dc + Vector2(-(sa[1] as Vector2).y, (sa[1] as Vector2).x) * (((u * 5) % 7) / 6.0 - 0.5) * 6.0
	elif job.has("part"):   # along its inside (a tower is worked from the wall walk behind it)
		var c := Vector2(job.part.x, job.part.z); var dir: Vector2 = plan.wall_dir_near(c); var rr := part_rect(job.part)
		var back := wall_t(c) / 2 if job.part.kind == "tower" else float(rr[3]) / 2
		p = c + inner_at(c, dir) * (back + 0.8) + dir * (((u * 7) % 9) / 8.0 - 0.5) * float(rr[2])
	else:
		var e: Array = plan.seg_ends(job.wall, job.seg); p = (e[0] as Vector2).lerp(e[1], (u + 0.5) / float(job.units))
		p += inner_of(job.wall, job.seg) * (float(job.wall.segs[job.seg].t) * Q / 2 + 0.8)
	return Vector3(p.x, ground.height_at(p.x, p.y), p.y)


func _foreman(key: String) -> void:
	if not box.visible: box.say([{"who": "십장 · the foreman", "ko": B()[key]}], "", S.gloss, Callable())


func _placed(job: Dictionary) -> void:   # one more section of wall, its bank behind it
	var b: Dictionary = built[job.wall.segs[job.seg].id]
	set_load.emit(job.pos, "wall", float(job.wall.segs[job.seg].h))
	b.done += 1; redo["s%d" % job.wall.segs[job.seg].id] = [job.wall, job.seg, int(b.done) - 1]; changed.emit()
	book.progress(int(job.ref))
	if stores.earth() >= int(B().earth_per_unit): stores.take_earth(job.pos, int(B().earth_per_unit))
	elif not told.has("bank"):
		told.bank = true; notes.announce("⚠ Not enough earth for the bank behind the wall (내탁): it goes up without it. Dig more to get earth.", true)
		get_tree().create_timer(10.0).timeout.connect(func(): told.erase("bank"))
	if int(b.done) >= int(job.units):
		b.state = "done"; job.t = 0.0
		job.pile.queue_free(); jobs.erase(job)
		if float(b.weak) > float(B().weak_cracks): b.crack_in = float(B().crack_after)   # (unpacked trench: it settles, and cracks)
		if float(b.weak) > float(B().weak_falls): b.fall_in = float(B().fall_after)
		if plan.seg_crossings(job.wall, job.seg).any(func(h): return not plan.has_floodgate_at(h)): b.fall_in = float(B().washout_after); b.why = "stream"   # (a dam with no way through: the water rises behind it)
		_watch(job.wall.segs[job.seg], job.wall, job.seg, "wall")
		_foreman("done")
		plan.redraw()


func _placed_gate(job: Dictionary) -> void:   # one more load set: stone into the base or body, or timber into the pavilion
	var p: Dictionary = job.part; var b: Dictionary = built[p.id]; var tower: bool = p.kind == "tower"
	set_load.emit(job.pos, "dam" if b.stage == "dam" else String(p.kind), -1.0)
	redo["p%d" % p.id] = [p]; changed.emit()
	book.progress(int(job.ref))
	if b.stage == "dam":   # one more basket of earth on the cofferdam
		b.dam += 1; stores.take_earth(job.pos, int(B().dam_earth))
		if int(b.dam) < int(job.units): return
		b.stage = "stone"; job.units = gate_stone(p); job.next = 0; job.reserved = 0; job.due = job.units; b.stone = 0; _show_pile(job)   # dammed: the bed's dry below it; now the stone
		_send(job, job.units, _quarry(), false)
		notes.announce("✓ The stream is dammed above the floodgate: the bed below is dry to work in. Ox carts bring stone for the piers and arches.")
		_foreman("dam_done"); happened.emit("dammed")
		return
	if b.stage == "stone":
		b.done += 1
		if int(b.done) < int(job.units): return
		if gate_timber(p) > 0:   # the stone's up: timber for the pavilion, from the yard
			b.stage = "wood"; job.units = gate_timber(p); job.next = 0; job.reserved = 0; job.due = job.units; b.stone = 0; _show_pile(job)
			_send(job, job.units, stores.yard_pos(), true)
			notes.announce({"market": "✓ The market's footing stones are laid. Ox carts bring timber from the yard for the stalls.", "tower": "✓ The tower's stone body is up. Ox carts bring timber from the yard for the pavilion on top (누각).", "gate": "✓ The gate's stone base and arch are up. Ox carts bring timber from the yard for the gate pavilion (문루).", "floodgate": "✓ The floodgate's piers and arches are up. Ox carts bring timber from the yard for the pavilion on top (누각)."}[p.kind])
			if p.kind != "market": _foreman({"tower": "tower_body", "gate": "gate_arch", "floodgate": "flood_arch"}[p.kind])
			return
	else:
		b.wood += 1
		if int(b.wood) < int(job.units): return
	b.state = "done"; job.pile.queue_free(); jobs.erase(job)
	if b.get("loose", false): b.fall_in = float(B().loose_fall_after)   # (on its own, off the walls: it can't stand)
	else:
		if float(b.weak) > float(B().weak_cracks): b.crack_in = float(B().crack_after)
		if float(b.weak) > float(B().weak_falls): b.fall_in = float(B().fall_after)
		if tower and float(p.get("win", 0.0)) > 0 and p.get("win_top", "arch") == "flat" and not b.has("crack_in"): b.crack_in = float(B().flat_crack_after); b.why = "flat"   # (wide openings with no arch: the stone over them gives)
		if p.kind == "floodgate" and p.get("top", "arch") == "flat" and not b.has("crack_in"): b.crack_in = float(B().flat_crack_after); b.why = "flat"
	_watch(p, {}, -1, p.kind)
	if p.kind == "market": notes.announce("✓ The market is built: its stalls stand along the street."); plan.redraw(); return
	if p.kind == "shed": notes.announce("✓ A shed is built: %d workers can sleep in it, and the timber and rice by it keep dry." % beds(p)); plan.redraw(); return
	if p.kind == "floodgate":
		b.dam_gone = true   # (the dam's taken down: the stream runs through the passages again)
		notes.announce("✓ Floodgate built%s. The cofferdam's taken down and the stream runs through its passages." % (" with its pavilion" if gate_timber(p) > 0 else ""))
		_foreman("flood_done"); plan.redraw(); return
	if tower: notes.announce("✓ Watchtower built%s." % (" with its pavilion on top" if gate_timber(p) > 0 else "") + (" (It isn't on a wall…)" if b.get("loose", false) else ""))
	else: notes.announce("✓ Gate built: the pavilion's up and the doors are hung." + (" (It isn't on a wall…)" if b.get("loose", false) else ""))
	_foreman("tower_done" if tower else "gate_done")
	plan.redraw()


func tick(dt: float) -> void:
	book.tick()
	for c in carts.duplicate(): _drive(c, dt)
	for id in settling.keys():   # weak foundations, flat tops, no floodgate: a crack, then maybe it comes down (only the pieces with one coming)
		var e: Array = settling[id]
		if built.has(id): _settle(built[id], dt, e[3], e[0], e[1], e[2])
		if not built.has(id) or not (built[id].has("crack_in") or built[id].has("fall_in")): settling.erase(id)
	for id in falling.keys():   # (its stones are still coming down: the heap is drawn once they're down)
		falling[id] -= dt
		if falling[id] <= 0: falling.erase(id); dirty = true
	if dirty: dirty = false; redo.clear(); meshes.draw()
	elif not redo.is_empty():   # (one section placed: only its chunk of wall is redrawn, not the fortress)
		for key in redo:
			var r: Array = redo[key]
			if r.size() == 1: meshes.redraw_part(r[0])
			else: meshes.redraw_seg(r[0], r[1], r[2])
		redo.clear()


func _redo_piece(d: Dictionary, w: Dictionary, k: int) -> void:   # the whole stretch (or part) redrawn: cracked or fallen
	if w.is_empty(): redo["p%d" % d.id] = [d]
	else: redo["s%d" % d.id] = [w, k, -1]


func _watch(d: Dictionary, w: Dictionary, k: int, kind: String) -> void:   # it has a crack or a fall coming: check it each frame until it's happened
	var b: Dictionary = built.get(d.id, {})
	if b.has("crack_in") or b.has("fall_in"): settling[d.id] = [d, w, k, kind]


func _bring_down(d: Dictionary, w: Dictionary, k: int) -> void:   # it falls: its stones break loose and tumble (Effects), then the heap is drawn where it stood
	if effects == null: return
	var out2: Vector2 = -inner_of(w, k) if not w.is_empty() else -inner_at(Vector2(d.x, d.z), plan.wall_dir_near(Vector2(d.x, d.z)))
	effects.collapse(meshes.wall_pieces(w, k) if not w.is_empty() else meshes.part_pieces(d), Vector3(out2.x, 0, out2.y))
	falling[d.id] = 2.2


func _settle(b: Dictionary, dt: float, kind: String, d: Dictionary, w := {}, k := -1) -> void:   # kind: "wall", "gate", "tower" or "floodgate"
	var name: String = {"wall": "stretch", "gate": "gate", "tower": "watchtower", "floodgate": "floodgate"}.get(kind, "stretch"); var pre := "" if kind == "wall" else kind + "_"
	if b.has("crack_in"):
		b.crack_in -= dt
		if b.crack_in <= 0:
			b.erase("crack_in"); b.state = "cracked"; _redo_piece(d, w, k); changed.emit()
			if b.get("why", "") == "flat":
				notes.announce("⚠ The %s cracked above its openings: flat tops with no arch can't hold the stone over them. Use arches (아치, 홍예)." % ("watchtower's windows" if kind == "tower" else "floodgate"), true)
				_foreman(pre + "flat"); happened.emit("cracked_openings")
			else:
				notes.announce("⚠ Cracked: a %s built on unpacked trench is sinking. Next time pack (다지기) before building." % name, true)
				_foreman(pre + "cracked"); happened.emit("cracked")
	if b.has("fall_in"):
		b.fall_in -= dt
		if b.fall_in <= 0:
			_bring_down(d, w, k)
			treasury.write_off(seg_cost(w, k) if not w.is_empty() else part_cost(d))   # (what it cost is thrown away)
			b.erase("fall_in"); b.state = "fallen"; _redo_piece(d, w, k); changed.emit()
			if b.get("why", "") == "stream":
				notes.announce("⚠ The stream washed the wall out: it dammed the water with no way through, the water rose behind it and broke it. A wall across the stream needs a floodgate there.", true)
				box.say([{"who": "십장 · the foreman", "ko": B().wash}], "", S.gloss, Callable()); happened.emit("washed_out")
			elif kind != "wall" and b.get("loose", false):
				notes.announce("⚠ The %s collapsed: it wasn't joined to a wall, so nothing held it up. The money's gone." % name, true)
				box.say([{"who": "십장 · the foreman", "ko": B()[pre + "fell_loose"]}], "", S.gloss, Callable()); happened.emit("fell_loose")
			else:
				notes.announce("⚠ A %s collapsed: most of the ground under it was never packed. The money's gone; pack the trench and build it again." % name, true)
				box.say([{"who": "십장 · the foreman", "ko": B()[pre + "fallen"]}], "", S.gloss, Callable()); happened.emit("fell")
			plan.redraw()


func stream_at(q: Vector2) -> Array:   # the nearest point on the stream, the way it flows there (downstream), the water's height
	var line: Array = ground.D.stream[0]; var best := [q, Vector2(0, 1), 0.0]; var bd := INF
	for i in range(line.size() - 1):
		var a := Vector2(line[i][0], line[i][1]); var b := Vector2(line[i + 1][0], line[i + 1][1])
		var t := clampf((q - a).dot(b - a) / maxf((b - a).length_squared(), 0.0001), 0, 1); var x := a.lerp(b, t)
		if x.distance_to(q) < bd: bd = x.distance_to(q); best = [x, (b - a).normalized(), lerpf(float(line[i][2]), float(line[i + 1][2]), t)]
	return best



func dam_back(p: Dictionary) -> float:   # how far upstream of the floodgate the cofferdam goes (clear of the work)
	return 3.0 * float(p.size) + 3.0


# ---------------------------------------------------------------- after a load: pick up what was still being built

func rows() -> Array:   # Construction's lines for the work list: stone (and timber) at the work and on the carts; what's picked, not ordered
	var out: Array = book.rows(cancel)
	var at_piles := 0; var on_carts := 0; var wood_at := 0
	for j in jobs:
		if j.has("part") and not j.get("repair", false) and state_of(j.part).stage == "wood": wood_at += int(state_of(j.part).stone)
		else: at_piles += int(_b(j).stone)
		on_carts += maxi(int(j.due), 0)
	if not jobs.is_empty(): out.append(["돌 · stone at the work: %d loads%s%s" % [at_piles, (", timber waiting for pavilions: %d" % wood_at) if wood_at > 0 else "", (", %d more on the ox carts" % on_carts) if on_carts > 0 else ""], -1.0, false])
	if has_picks(): out.append(["쌓기 · picked to build, not ordered yet: %s" % picks_en(), -1.0, false])
	return out


func to_save() -> Dictionary:
	var out := {}
	for id in built: out[str(id)] = built[id]
	return {"built": out, "build_orders": book.to_save()}


func from_save(sv: Dictionary) -> void:   # the building records (a save from before 3.21 kept them in the plan: the plan hands those over), then the work under way
	built = {}
	if sv.has("built"):
		for k in sv.built: built[int(k)] = sv.built[k]
	else: built = plan.take_legacy_built()
	book.from_save(sv.get("build_orders", []))
	restore()


func restore() -> void:   # (a loaded game) the work under way picks up where it was; what still has a crack or fall coming is watched again
	for w in plan.walls:
		for k in plan.seg_count(w): _watch(w.segs[k], w, k, "wall")
	for p in plan.parts: _watch(p, {}, -1, p.kind)
	for wi in plan.walls.size():
		var w: Dictionary = plan.walls[wi]
		for k in plan.seg_count(w):
			var s: Dictionary = w.segs[k]
			if not built.has(s.id) or built[s.id].state != "building": continue
			if book.find(int(built[s.id].get("ref", 0))).is_empty(): built[s.id].ref = _book_row(s, "build", w, k)   # (a save from before 3.21: no row kept)
			_seg_job(w, k)
	for w in plan.walls:
		for k in plan.seg_count(w):
			if built.get(w.segs[k].id, {}).get("state", "") == "repairing": _repair_job(w.segs[k], w, k)
	for p in plan.parts:
		if built.get(p.id, {}).get("state", "") == "repairing": _repair_job(p)
	for p in plan.parts:
		if not built.has(p.id) or built[p.id].state != "building": continue
		if book.find(int(built[p.id].get("ref", 0))).is_empty(): built[p.id].ref = _book_row(p, p.kind)
		_part_job(p)
	dirty = true
