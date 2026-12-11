extends Node3D
## Building the walls and gates (the user's design, details filled in the way a Joseon site worked):
## pick stretches of the planned wall or gates (쌓기), order them in Korean (성벽을 / 성문을 쌓아라). The ground under them has to
## be dug; trench dug but never packed is allowed, with a warning, and what stands on it cracks later (and if most of it was
## unpacked, falls). Ox carts bring cut stone from the quarries off the west edge to a pile beside the work; workers carry it on
## their 지게. A wall goes up section by section, earth bank (내탁) behind it from the mounds, merlons on top as planned. A gate
## goes up in two stages: the stone base with its arched passage (홍예), then the wooden gate pavilion (문루) from timber carted
## over from the yard, and the doors last; the King's north and south gates are bigger, with a two-storey pavilion and an urn
## wall (옹성) round the front. A gate that isn't on a wall falls once it's up. Brick stretches burn timber in the kilns.
## Each piece is paid for when you order it.

var site: Node3D
var notes: Node                 # the site's notes (set before setup)
const Treasury = preload("res://missions/fortress/treasury.gd")
var treasury: Treasury          # money (set before setup)
const Ground = preload("res://missions/fortress/ground.gd")
var ground: Ground              # the land (set before setup)
var stores: Node3D              # timber, earth, the yard (set before setup)
var plan: Node3D
const OrderTalk = preload("res://missions/fortress/order_talk.gd")
const Crew = preload("res://missions/fortress/crew.gd")
var crew: Crew                  # the workers: building jobs drive them while they carry stone (set before setup)
var order_talk: OrderTalk         # calling the order out in Korean (set before setup)
var selected: Array = []        # [wall index, stretch] picked to build
var psel: Array = []            # gates picked to build (the plan's part dictionaries)
var built := {}                 # stretch or part id → its building record: {state, done, weak, stone; a part: stage, wood, loose, dam…}
var jobs: Array = []            # {wall, seg | part, units, stone, due, reserved, next, pos, pile, t}
var carts: Array = []           # {node, job, n, goal, back, wait, home}
var wall_mi: MeshInstance3D
var dirty := true
var told := {}
const Q := 0.25
const HQ := 0.6                 # heights: the ground is a quarter of real size, the people aren't; at a quarter a wall would only come up to their chest
const QUARRY := Vector2(2.0, 0.72)   # the quarry road comes in at the west edge (x in metres, z as a fraction of the site)
const RED := Color(0.55, 0.17, 0.11)     # painted posts (the gate pavilions' columns)
const TILE := Color(0.27, 0.28, 0.3)     # roof tiles


func setup(s: Node3D, p: Node3D) -> void:
	site = s; plan = p
	wall_mi = MeshInstance3D.new(); add_child(wall_mi)
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.roughness = 0.95; m.cull_mode = BaseMaterial3D.CULL_DISABLED; wall_mi.material_override = m   # (both sides: the faces are wound by hand)


func B() -> Dictionary:
	return site.S.build


func _b(job: Dictionary) -> Dictionary:   # the build state of whatever this job is building
	return built[job.part.id] if job.has("part") else built[job.wall.segs[job.seg].id]


func state_of(d: Dictionary) -> Dictionary:   # a stretch's or a part's building record ({} if it was never ordered): state building / done / cracked / fallen, how far it's got
	return built.get(d.get("id", -1), {})


func drop_picks() -> void:   # (the plan's walls and parts changed places: nothing stays picked)
	selected = []; psel = []; site._cost_text()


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
	return " + ".join(t)


func picks_en() -> String:
	var t: Array = []
	if not selected.is_empty(): t.append("%d stretch%s" % [selected.size(), "" if selected.size() == 1 else "es"])
	if _count("gate") > 0: t.append("%d gate%s" % [_count("gate"), "" if _count("gate") == 1 else "s"])
	if _count("tower") > 0: t.append("%d watchtower%s" % [_count("tower"), "" if _count("tower") == 1 else "s"])
	if _count("floodgate") > 0: t.append("%d floodgate%s" % [_count("floodgate"), "" if _count("floodgate") == 1 else "s"])
	return " and ".join(t)


# ---------------------------------------------------------------- picking and ordering

func seg_of(pick: Array) -> Dictionary:
	if pick[0] >= plan.walls.size(): return {}
	var w: Dictionary = plan.walls[pick[0]]
	return w.segs[pick[1]] if pick[1] < w.segs.size() else {}


func toggle_pick(at: Vector2) -> void:   # tap a gate or a stretch: picked / not picked
	var pi: int = plan._hit_part(at)
	if pi >= 0:
		var p: Dictionary = plan.parts[pi]
		if built.has(p.id) and built[p.id].state in ["building", "done", "cracked"]: notes.announce("That %s is already %s." % [{"gate": "gate", "tower": "watchtower", "floodgate": "floodgate"}[p.kind], "being built" if built[p.id].state == "building" else "built"]); return
		if psel.has(p): psel.erase(p)
		else: psel.append(p)
		plan.redraw(); site._cost_text(); return
	var s: Dictionary = plan._hit_seg(at)
	if s.is_empty(): notes.announce("Tap a stretch of your planned wall (the blue line with stakes) or a gate. Draw the plan first in 설계."); return
	var seg: Dictionary = plan.walls[s.wall].segs[s.seg]
	if built.has(seg.id) and built[seg.id].state in ["building", "done", "cracked"]: notes.announce("That stretch is already %s." % ("being built" if built[seg.id].state == "building" else "built")); return
	var key := [s.wall, s.seg]
	if selected.has(key): selected.erase(key)
	else: selected.append(key)
	plan.redraw(); site._cost_text()


func units_of(w: Dictionary, k: int) -> int:
	return maxi(1, roundi(plan.seg_len(w, k) / Q / float(B().unit_m)))


func seg_cost(w: Dictionary, k: int) -> int:
	var s: Dictionary = w.segs[k]; var c: Dictionary = site.S.plan.cost
	return roundi(plan.seg_len(w, k) / Q * float(s.h) * float(s.t) * float(c[s.mat]))


func timber_need(w: Dictionary, k: int) -> int:   # bricks are fired in kilns: timber
	var s: Dictionary = w.segs[k]
	if s.mat == "stone": return 0
	var n := ceili(float(units_of(w, k)) / float(B().brick_units_per_timber))   # (a kiln-load of timber fires enough brick for 4 sections)
	return n if s.mat == "brick" else ceili(n / 2.0)


func is_big(p: Dictionary) -> bool:   # 장안문 and 팔달문: two-storey pavilions and an urn wall in front
	return p.get("king", false) and p.get("key", "") in ["north", "south"]


func gate_stone(p: Dictionary) -> int:   # stone loads: a gate's base (and the urn wall); a tower's body, more the taller it is
	if p.kind == "tower": return maxi(4, roundi(float(B().tower_stone) * float(p.size) * float(p.get("h", 8.0)) / 8.0))
	if p.kind == "floodgate": return maxi(6, roundi(float(B().flood_stone) * float(p.size) * float(p.get("arches", 5.0)) / 5.0))
	return gate_base(p) + (roundi(float(B().gate_ong) * float(p.size)) if is_big(p) else 0)


func gate_base(p: Dictionary) -> int:
	if p.kind != "gate": return gate_stone(p)
	return roundi(float(B().gate_stone) * float(p.size))


func gate_timber(p: Dictionary) -> int:   # timber carted to it once the stone's up: a gate's pavilion and doors; a tower's pavilion (if it has one)
	if p.kind in ["tower", "floodgate"]: return roundi(float(B()[p.kind + "_timber"]) * float(p.size)) if p.get("roof", "yes") == "yes" else 0
	return roundi((float(B().gate_timber) + (float(B().gate_timber_big) if is_big(p) else 0.0)) * float(p.size))


func part_timber(p: Dictionary) -> int:   # all the timber it takes (paid when ordered): the above, and the kilns for brick
	return gate_timber(p) + (ceili(gate_stone(p) / float(B().brick_units_per_timber)) if p.get("mat", "stone") == "brick" else 0)


func part_cost(p: Dictionary) -> int:
	return plan.part_cost(p)


func picked_cost() -> int:
	var t := 0
	for p in selected:
		if not seg_of(p).is_empty(): t += seg_cost(plan.walls[p[0]], p[1])
	for p in psel: t += part_cost(p)
	return t


func _seg_cells(w: Dictionary, k: int) -> Array:   # the trench cells under one stretch
	var e: Array = plan.seg_ends(w, k); var a: Vector2 = e[0]; var b: Vector2 = e[1]; var half := float(w.segs[k].t) * Q / 2.0 + 1.0
	var out: Array = []
	var c0 := int(minf(a.x, b.x) / ground.STEP) - 3; var c1 := int(maxf(a.x, b.x) / ground.STEP) + 3
	var r0 := int(minf(a.y, b.y) / ground.STEP) - 3; var r1 := int(maxf(a.y, b.y) / ground.STEP) + 3
	for r in range(maxi(r0, 0), mini(r1, ground.H - 1) + 1):
		for c in range(maxi(c0, 0), mini(c1, ground.W - 1) + 1):
			if plan._dist_seg(Vector2(c * ground.STEP + ground.STEP / 2, r * ground.STEP + ground.STEP / 2), a, b) <= half: out.append(r * ground.W + c)
	return out


func gate_dims(p: Dictionary) -> Dictionary:   # game metres; heights at human scale. L along the wall, D across it (the passage runs across)
	var sz := float(p.size)
	return {"L": 4.8 * sz, "D": 3.4 * sz, "bh": 3.4 + 1.0 * sz, "aw": 1.5 + 0.3 * sz, "ah": 2.2 + 0.3 * sz}


func _wall_t(q: Vector2) -> float:   # how thick the wall is where a part sits (game metres)
	var s: Dictionary = plan.seg_near(q)
	return float(s.get("t", 6)) * Q


func part_rect(p: Dictionary) -> Array:   # [centre, along the wall, length along, depth across] of its footprint (game metres)
	var q := Vector2(p.x, p.z); var dir: Vector2 = plan._wall_dir_near(q); var sz := float(p.size)
	if p.kind == "tower":   # a 치: it juts out from the wall's outer face, its back in line with the wall's inner face
		var D := 2.8 * sz; var out := -_inner_at(q, dir)
		return [q + out * (D / 2 - _wall_t(q) / 2), dir, 3.0 * sz, D]
	if p.kind == "floodgate": return [q, dir, plan.flood_span(p), 3.0 * sz]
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


func order() -> void:   # the order in Korean: the verb, then the ending
	if not has_picks(): notes.announce(B().pick_hint, true); return
	order_talk.ask(site.S.jobs.build, _frame(), _give)


func _frame() -> String:   # "성벽을 ___", "망루를 ___", "성벽과 성문을 ___", "성벽, 성문과 망루를 ___": whatever's picked
	var N: Dictionary = B().nouns; var names: Array = []
	if not selected.is_empty(): names.append(N.wall)
	if _count("gate") > 0: names.append(N.gate)
	if _count("tower") > 0: names.append(N.tower)
	if _count("floodgate") > 0: names.append(N.floodgate)
	var fin := func(w: String) -> bool: return (w.unicode_at(w.length() - 1) - 0xAC00) % 28 != 0   # (ends in a consonant: 을, 과; a vowel: 를, 와)
	var last: String = names.back(); var obj: String = last + ("을" if fin.call(last) else "를")
	if names.size() == 1: return obj + " ___"
	var before: String = names[names.size() - 2]
	var head := ", ".join(names.slice(0, names.size() - 2))
	return (head + ", " if head != "" else "") + before + ("과" if fin.call(before) else "와") + " " + obj + " ___"


func _dug(cells: Array) -> float:   # -1: not dug (under 90%); otherwise the share left unpacked
	var dug := cells.filter(func(i): return ground.kind_of(i) in ["d", "p"]).size()
	if cells.is_empty() or dug < cells.size() * 0.9: return -1.0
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
			if weak > 0.05: weak_any = true
			ok.append({"pick": p, "weak": weak}); timber += timber_need(w, p[1]); total += seg_cost(w, p[1])
		var dam_earth := 0; var across := false
		for p in selected:
			var w: Dictionary = plan.walls[p[0]]
			if plan.seg_crossings(w, p[1]).any(func(h): return not plan.has_floodgate_at(h)): across = true
		for p in psel:
			var weak := 0.0 if p.kind == "floodgate" else _dug(part_cells(p))   # (a floodgate stands in the water: its footings are dug inside the dam)
			if p.kind == "floodgate": dam_earth += int(B().dam_units) * int(B().dam_earth)
			if weak < 0: no_trench += 1; continue
			if weak > 0.05: weak_any = true
			if not plan._on_wall(p): loose = true
			ok.append({"part": p, "weak": weak}); timber += part_timber(p); total += part_cost(p)
		if no_trench > 0:
			lines.append({"who": F, "ko": B().need_trench})
			notes.announce("%d can't be built yet: the ground under it isn't dug. Mark the trench with 검토 → 이대로 파기, then dig (and pack)." % no_trench, true)
		var gates := ok.filter(func(o): return o.has("part")).size()
		if ok.is_empty(): pass
		elif timber > stores.timber():
			lines.append({"who": F, "ko": B().no_timber_gate if gates > 0 else B().no_timber})
			notes.announce("Not enough timber: %d needed (pavilions, doors, kilns for brick), you have %d. Cut more pines (they go to the yard)." % [timber, stores.timber()], true)
		elif dam_earth > stores.earth():
			lines.append({"who": F, "ko": B().no_earth_dam}); notes.announce("Not enough earth to dam the stream: the floodgate needs %d 흙 for its cofferdam, you have %d. Dig somewhere dry first." % [dam_earth, stores.earth()], true)
		elif not order_talk.can_pay(total, lines): pass
		else:
			treasury.pay(total); stores.take_timber(timber)
			lines.append({"who": F, "ko": site.S.yes}); lines.append({"who": F, "ko": B().gate_carts if ok.any(func(o): return o.has("part") and gate_timber(o.part) > 0) else B().carts})
			if weak_any: lines.append({"who": F, "ko": B().weak_warn})
			if across: lines.append({"who": F, "ko": site.S.plan.review.stream}); notes.announce("⚠ That wall crosses the stream with no floodgate planned there: the water will back up and wash it out. Place a floodgate (설계 → 수문) where it crosses.", true)
			if dam_earth > 0: lines.append({"who": F, "ko": B().flood_dam})
			if loose: lines.append({"who": F, "ko": B().gate_loose if ok.any(func(o): return o.has("part") and o.part.kind == "gate" and not plan._on_wall(o.part)) else B().tower_loose})
			for o in ok:
				if o.has("part"): _start_gate(o.part, o.weak)
				else: _start(o.pick, o.weak)
			var walls := ok.size() - gates; var what: Array = []
			var ng := ok.filter(func(o): return o.has("part") and o.part.kind == "gate").size(); var nt := gates - ng
			if walls > 0: what.append("%d stretch%s of wall" % [walls, "" if walls == 1 else "es"])
			if ng > 0: what.append("%d gate%s" % [ng, "" if ng == 1 else "s"])
			var nf := ok.filter(func(o): return o.has("part") and o.part.kind == "floodgate").size(); nt -= nf
			if nt > 0: what.append("%d watchtower%s" % [nt, "" if nt == 1 else "s"])
			if nf > 0: what.append("%d floodgate%s (the crew dams the stream first, with %d 흙)" % [nf, "" if nf == 1 else "s", dam_earth])
			notes.announce("Ordered: building %s. Paid %s냥%s. Ox carts are bringing stone from the quarry%s." % [" and ".join(what), Treasury.fmt(total), (", %d timber" % timber) if timber > 0 else "", "; timber for the pavilions comes from the yard once the stone is up" if ok.any(func(o): return o.has("part") and gate_timber(o.part) > 0) else ""])
			if weak_any: notes.announce("⚠ Some of the ground under it was never packed (다지기). It will crack there later, and may fall.", true)
			if loose: notes.announce("⚠ Something that isn't on a wall stands on its own: once it's up, it falls.", true)
			selected = selected.filter(func(p): return not ok.any(func(o): return o.get("pick", []) == p))
			psel = psel.filter(func(p): return not ok.any(func(o): return o.has("part") and is_same(o.part, p)))
	plan.redraw(); site._cost_text()


func _start(p: Array, weak: float) -> void:   # a stretch under way: its pile spot, its carts
	var w: Dictionary = plan.walls[p[0]]; var k: int = p[1]
	var units := units_of(w, k)
	site.told.built_any = true
	built[w.segs[k].id] = {"state": "building", "done": 0, "weak": weak, "stone": 0}
	var job := {"wall": w, "seg": k, "units": units, "reserved": 0, "next": 0, "due": units, "t": 0.0}
	job.pos = _pile_pos(w, k)
	job.pile = Node3D.new(); job.pile.position = job.pos; add_child(job.pile)
	jobs.append(job)
	_send(job, units, _quarry(), false)
	site.orders.append({"kind": "build", "total": units, "done": 0, "burn": false, "at_done": 0})
	dirty = true


func _start_gate(p: Dictionary, weak: float) -> void:   # the stone base first; the pavilion's timber is sent for once it's up
	site.told.built_any = true
	var s := gate_stone(p)
	built[p.id] = {"state": "building", "stage": "stone", "done": 0, "wood": 0, "weak": weak, "stone": 0, "loose": not plan._on_wall(p)}
	var job := {"part": p, "units": s, "reserved": 0, "next": 0, "due": s, "t": 0.0}
	job.pos = _gate_pile(p)
	job.pile = Node3D.new(); job.pile.position = job.pos; add_child(job.pile)
	jobs.append(job)
	if p.kind == "floodgate":   # first the cofferdam: earth from the mounds, carried up and heaped across the stream above it
		built[p.id].stage = "dam"; built[p.id].dam = 0; built[p.id].stone = int(B().dam_units); job.units = int(B().dam_units); job.due = 0; _show_pile(job)
		crew.wake()
	else: _send(job, s, _quarry(), false)
	site.orders.append({"kind": p.kind, "total": s + gate_timber(p) + (int(B().dam_units) if p.kind == "floodgate" else 0), "done": 0, "burn": false, "at_done": 0})
	dirty = true


func _send(job: Dictionary, n: int, from: Vector3, wood: bool) -> void:   # enough carts for n loads, a few seconds apart
	var per := int(B().timber_per_cart if wood else B().stone_per_cart)
	for c in ceili(float(n) / per): _cart(job, mini(per, n - c * per), c * 3.0, from, wood)


func _quarry() -> Vector3:
	return Vector3(QUARRY.x, 0, ground.H * ground.STEP * QUARRY.y)


func _centre() -> Vector2:   # the middle of all the walls: the inside of the fortress
	var c := Vector2.ZERO; var n := 0
	for ww in plan.walls:
		for q in ww.pts: c += q; n += 1
	return c / maxf(n, 1)


func _inner(w: Dictionary, k: int) -> Vector2:   # which side of the stretch is inside the fortress
	var e: Array = plan.seg_ends(w, k); var a: Vector2 = e[0]; var b: Vector2 = e[1]
	var d := (b - a).normalized(); var side := Vector2(-d.y, d.x)
	return side if (_centre() - (a + b) / 2).dot(side) > 0 else -side


func _inner_at(q: Vector2, dir: Vector2) -> Vector2:
	var side := Vector2(-dir.y, dir.x)
	return side if (_centre() - q).dot(side) > 0 else -side


func _pile_pos(w: Dictionary, k: int) -> Vector3:
	var e: Array = plan.seg_ends(w, k); var mid: Vector2 = ((e[0] as Vector2) + (e[1] as Vector2)) / 2
	var p := mid + _inner(w, k) * (float(w.segs[k].t) * Q + 3.5)
	return Vector3(p.x, ground.height_at(p.x, p.y), p.y)


func _gate_pile(p: Dictionary) -> Vector3:   # inside the wall, off to one side (so a gate's way through stays clear)
	var c := Vector2(p.x, p.z); var dir: Vector2 = plan._wall_dir_near(c); var rr := part_rect(p)
	var back := _wall_t(c) / 2 if p.kind == "tower" else float(rr[3]) / 2
	var along := float(rr[2]) / 2 + (1.5 if p.kind == "floodgate" else 0.0)   # (a floodgate's: up on the bank, off the water)
	var q: Vector2 = c + _inner_at(c, dir) * (back + 3.5) + dir * along
	return Vector3(q.x, ground.height_at(q.x, q.y), q.y)


# ---------------------------------------------------------------- ox carts: stone from the quarry, timber from the yard

func _cart(job: Dictionary, n: int, wait: float, from: Vector3, wood := false) -> void:
	var c := Node3D.new(); c.position = from; c.visible = false; add_child(c)
	var wd: Material = site._mat("cart_wood", Color(0.45, 0.3, 0.18)); var ox: Material = site._mat("ox", Color(0.42, 0.28, 0.17)); var stone: Material = site._mat("cart_stone", Color(0.72, 0.7, 0.66))
	site._blk(c, Vector3(1.4, 0.3, 2.4), Vector3(0, 0.9, 0), wd)
	for s in [-1, 1]:
		var wh := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.55; cy.bottom_radius = 0.55; cy.height = 0.12; cy.radial_segments = 10; wh.mesh = cy; wh.material_override = wd
		wh.rotation.z = PI / 2; wh.position = Vector3(s * 0.8, 0.55, -0.3); c.add_child(wh)
	site._blk(c, Vector3(0.9, 0.85, 1.8), Vector3(0, 1.2, 3.2), ox); site._blk(c, Vector3(0.45, 0.45, 0.55), Vector3(0, 1.45, 4.3), ox)   # (the ox: no face)
	if wood:
		var lg: Material = site._mat("cart_log", Color(0.5, 0.36, 0.22))
		for q in 5: site._blk(c, Vector3(0.22, 0.22, 2.6), Vector3(-0.5 + (q % 3) * 0.5, 1.2 + (q / 3) * 0.22, -0.2), lg)
	else:
		for q in 4: site._blk(c, Vector3(0.55, 0.4, 0.5), Vector3(-0.3 + (q % 2) * 0.6, 1.25, -0.6 + (q / 2) * 0.8), stone)
	carts.append({"node": c, "job": job, "n": n, "goal": job.pos + Vector3(0, 0, -3), "back": false, "wait": wait, "home": from, "wood": wood})


func _drive(c: Dictionary, dt: float) -> void:
	if c.wait > 0: c.wait -= dt; return
	var n: Node3D = c.node; n.visible = true
	var to: Vector3 = c.goal - n.position; to.y = 0
	if to.length() > 0.6:
		n.position += to.normalized() * minf(to.length(), 9.0 * dt); n.position.y = ground.height_at(n.position.x, n.position.z); n.rotation.y = atan2(to.x, to.z); return
	if not c.back:   # unloaded at the pile
		var job: Dictionary = c.job
		_b(job).stone += int(c.n); job.due -= int(c.n); _show_pile(job)
		for k in n.get_children():
			if k is MeshInstance3D and k.position.y > 1.1: k.queue_free()
		c.back = true; c.goal = c.home
		crew.wake()
	else: carts.erase(c); n.queue_free()


func _show_pile(job: Dictionary) -> void:   # cut stone (or timber) stacked by the work
	var p: Node3D = job.pile
	for c in p.get_children(): c.queue_free()
	var n := mini(int(_b(job).stone), 30)
	if job.has("part") and built[job.part.id].stage == "dam":   # earth in baskets, ready for the dam
		var em: Material = site._mat("earth_pile", Color(0.45, 0.34, 0.22))
		for k in n: site._blk(p, Vector3(0.5, 0.35, 0.5), Vector3((k % 3) * 0.55 - 0.55, 0.17 + (k / 3) * 0.35, 0), em)
		return
	if job.has("part") and built[job.part.id].stage == "wood":
		var lg: Material = site._mat("cart_log", Color(0.5, 0.36, 0.22))
		for k in n: site._blk(p, Vector3(0.2, 0.2, 2.4), Vector3((k % 6) * 0.24 - 0.6, 0.1 + (k / 6) * 0.2, 0), lg)
		return
	var stone: Material = site._mat("cart_stone", Color(0.72, 0.7, 0.66))
	for k in n: site._blk(p, Vector3(0.55, 0.4, 0.5), Vector3((k % 5) * 0.6 - 1.2, 0.2 + (k / 10) * 0.42, ((k / 5) % 2) * 0.6), stone)


# ---------------------------------------------------------------- the crew: from the pile to the work

func _open(j: Dictionary) -> bool:
	var b := _b(j)
	return b.state == "building" and int(b.stone) - int(j.reserved) > 0 and int(j.next) < int(j.units)


func has_work() -> bool:
	return jobs.any(_open)


func assign(w: Dictionary) -> bool:   # the nearest work with material waiting and pieces left
	var best: Dictionary = {}; var bd := INF; var n: Node3D = w.node
	for j in jobs:
		if not _open(j): continue
		var d: float = n.position.distance_to(j.pos)
		if d < bd: bd = d; best = j
	if best.is_empty(): return false
	best.reserved += 1; w.bjob = best; w.bunit = best.next; best.next += 1; w.state = "b_fetch"
	crew.hand_over(w, work)
	return true


func _unit_pos(job: Dictionary, u: int) -> Vector3:
	var p: Vector2
	if job.has("part") and built[job.part.id].stage == "dam":   # heaping earth across the stream, upstream of the floodgate
		var sa: Array = stream_at(Vector2(job.part.x, job.part.z)); var dc: Vector2 = (sa[0] as Vector2) - (sa[1] as Vector2) * dam_back(job.part)
		p = dc + Vector2(-(sa[1] as Vector2).y, (sa[1] as Vector2).x) * (((u * 5) % 7) / 6.0 - 0.5) * 6.0
	elif job.has("part"):   # along its inside (a tower is worked from the wall walk behind it)
		var c := Vector2(job.part.x, job.part.z); var dir: Vector2 = plan._wall_dir_near(c); var rr := part_rect(job.part)
		var back := _wall_t(c) / 2 if job.part.kind == "tower" else float(rr[3]) / 2
		p = c + _inner_at(c, dir) * (back + 0.8) + dir * (((u * 7) % 9) / 8.0 - 0.5) * float(rr[2])
	else:
		var e: Array = plan.seg_ends(job.wall, job.seg); p = (e[0] as Vector2).lerp(e[1], (u + 0.5) / float(job.units))
		p += _inner(job.wall, job.seg) * (float(job.wall.segs[job.seg].t) * Q / 2 + 0.8)
	return Vector3(p.x, ground.height_at(p.x, p.y), p.y)


func work(w: Dictionary, dt: float) -> void:
	var job: Dictionary = w.bjob; var n: Node3D = w.node
	match w.state:
		"b_fetch":
			if crew.walk(w, job.pos + Vector3(randf_range(-1, 1), 0, 1.4), dt):
				var b := _b(job); b.stone -= 1; job.reserved -= 1; _show_pile(job)
				n.get_node("jige").visible = true; w.state = "b_carry"
		"b_carry":
			if crew.walk(w, _unit_pos(job, w.bunit), dt): w.state = "b_place"; w.t = 1.2
		"b_place":
			w.t -= dt; n.position.y = ground.height_at(n.position.x, n.position.z) + absf(sin(w.t * 9.0)) * 0.1
			if w.t <= 0:
				n.get_node("jige").visible = false
				if job.has("part"): _placed_gate(job)
				else: _placed(job)
				crew.release(w)


func _foreman(key: String) -> void:
	if not site.box.visible: site.box.say([{"who": "십장 · the foreman", "ko": B()[key]}], "", site.S.gloss, Callable())


func _placed(job: Dictionary) -> void:   # one more section of wall, its bank behind it
	var b: Dictionary = built[job.wall.segs[job.seg].id]
	b.done += 1; dirty = true; site.dirty_save = true
	site._order_done("build")
	if stores.earth() >= int(B().earth_per_unit): stores.take_earth(job.pos, int(B().earth_per_unit))
	elif not told.has("bank"):
		told.bank = true; notes.announce("⚠ Not enough earth for the bank behind the wall (내탁): it goes up without it. Dig more to get earth.", true)
		get_tree().create_timer(10.0).timeout.connect(func(): told.erase("bank"))
	if int(b.done) >= int(job.units):
		b.state = "done"; job.t = 0.0
		job.pile.queue_free(); jobs.erase(job)
		if float(b.weak) > 0.25: b.crack_in = 18.0   # (unpacked trench: it settles, and cracks)
		if float(b.weak) > 0.55: b.fall_in = 40.0
		if plan.seg_crossings(job.wall, job.seg).any(func(h): return not plan.has_floodgate_at(h)): b.fall_in = 25.0; b.why = "stream"   # (a dam with no way through: the water rises behind it)
		_foreman("done")
		plan.redraw()


func _placed_gate(job: Dictionary) -> void:   # one more load set: stone into the base or body, or timber into the pavilion
	var p: Dictionary = job.part; var b: Dictionary = built[p.id]; var tower: bool = p.kind == "tower"
	dirty = true; site.dirty_save = true
	site._order_done(p.kind)
	if b.stage == "dam":   # one more basket of earth on the cofferdam
		b.dam += 1; stores.take_earth(job.pos, int(B().dam_earth))
		if int(b.dam) < int(job.units): return
		b.stage = "stone"; job.units = gate_stone(p); job.next = 0; job.reserved = 0; job.due = job.units; b.stone = 0; _show_pile(job)   # dammed: the bed's dry below it; now the stone
		_send(job, job.units, _quarry(), false)
		notes.announce("✓ The stream is dammed above the floodgate: the bed below is dry to work in. Ox carts bring stone for the piers and arches.")
		_foreman("dam_done")
		return
	if b.stage == "stone":
		b.done += 1
		if int(b.done) < int(job.units): return
		if gate_timber(p) > 0:   # the stone's up: timber for the pavilion, from the yard
			b.stage = "wood"; job.units = gate_timber(p); job.next = 0; job.reserved = 0; job.due = job.units; b.stone = 0; _show_pile(job)
			_send(job, job.units, stores.yard_pos(), true)
			notes.announce({"tower": "✓ The tower's stone body is up. Ox carts bring timber from the yard for the pavilion on top (누각).", "gate": "✓ The gate's stone base and arch are up. Ox carts bring timber from the yard for the gate pavilion (문루).", "floodgate": "✓ The floodgate's piers and arches are up. Ox carts bring timber from the yard for the pavilion on top (누각)."}[p.kind])
			_foreman({"tower": "tower_body", "gate": "gate_arch", "floodgate": "flood_arch"}[p.kind])
			return
	else:
		b.wood += 1
		if int(b.wood) < int(job.units): return
	b.state = "done"; job.pile.queue_free(); jobs.erase(job)
	if b.get("loose", false): b.fall_in = 12.0   # (on its own, off the walls: it can't stand)
	else:
		if float(b.weak) > 0.25: b.crack_in = 18.0
		if float(b.weak) > 0.55: b.fall_in = 40.0
		if tower and float(p.get("win", 0.0)) > 0 and p.get("win_top", "arch") == "flat" and not b.has("crack_in"): b.crack_in = 15.0; b.why = "flat"   # (wide openings with no arch: the stone over them gives)
		if p.kind == "floodgate" and p.get("top", "arch") == "flat" and not b.has("crack_in"): b.crack_in = 15.0; b.why = "flat"
	if p.kind == "floodgate":
		b.dam_gone = true   # (the dam's taken down: the stream runs through the passages again)
		notes.announce("✓ Floodgate built%s. The cofferdam's taken down and the stream runs through its passages." % (" with its pavilion" if gate_timber(p) > 0 else ""))
		_foreman("flood_done"); plan.redraw(); return
	if tower: notes.announce("✓ Watchtower built%s." % (" with its pavilion on top" if gate_timber(p) > 0 else "") + (" (It isn't on a wall…)" if b.get("loose", false) else ""))
	else: notes.announce("✓ Gate built: the pavilion's up and the doors are hung." + (" (It isn't on a wall…)" if b.get("loose", false) else ""))
	_foreman("tower_done" if tower else "gate_done")
	plan.redraw()


func tick(dt: float) -> void:
	for c in carts.duplicate(): _drive(c, dt)
	for w in plan.walls:   # weak foundations: a crack, then maybe it comes down
		for s in w.segs:
			if built.has(s.id): _settle(built[s.id], dt, "wall")
	for p in plan.parts:
		if built.has(p.id): _settle(built[p.id], dt, p.kind)
	if dirty: dirty = false; _draw()


func _settle(b: Dictionary, dt: float, kind: String) -> void:   # kind: "wall", "gate" or "tower"
	var name: String = {"wall": "stretch", "gate": "gate", "tower": "watchtower", "floodgate": "floodgate"}.get(kind, "stretch"); var pre := "" if kind == "wall" else kind + "_"
	if b.has("crack_in"):
		b.crack_in -= dt
		if b.crack_in <= 0:
			b.erase("crack_in"); b.state = "cracked"; dirty = true; site.dirty_save = true
			if b.get("why", "") == "flat":
				notes.announce("⚠ The %s cracked above its openings: flat tops with no arch can't hold the stone over them. Use arches (아치, 홍예)." % ("watchtower's windows" if kind == "tower" else "floodgate"), true)
				_foreman(pre + "flat")
			else:
				notes.announce("⚠ Cracked: a %s built on unpacked trench is sinking. Next time pack (다지기) before building." % name, true)
				_foreman(pre + "cracked")
	if b.has("fall_in"):
		b.fall_in -= dt
		if b.fall_in <= 0:
			b.erase("fall_in"); b.state = "fallen"; dirty = true; site.dirty_save = true
			if b.get("why", "") == "stream":
				notes.announce("⚠ The stream washed the wall out: it dammed the water with no way through, the water rose behind it and broke it. A wall across the stream needs a floodgate there.", true)
				site.box.say([{"who": "십장 · the foreman", "ko": B().wash}], "", site.S.gloss, Callable())
			elif kind != "wall" and b.get("loose", false):
				notes.announce("⚠ The %s collapsed: it wasn't joined to a wall, so nothing held it up. The money's gone." % name, true)
				site.box.say([{"who": "십장 · the foreman", "ko": B()[pre + "fell_loose"]}], "", site.S.gloss, Callable())
			else:
				notes.announce("⚠ A %s collapsed: most of the ground under it was never packed. The money's gone; pack the trench and build it again." % name, true)
				site.box.say([{"who": "십장 · the foreman", "ko": B()[pre + "fallen"]}], "", site.S.gloss, Callable())
			plan.redraw()


# ---------------------------------------------------------------- drawing

func _lbox(st: SurfaceTool, c: Vector3, along: Vector3, w: float, h: float, col: Color, h_end := -1.0) -> void:   # a lit box from its bottom-centre (h_end: a different top at the far end, so it follows the ground)
	var d := along.normalized(); var side := Vector3(-d.z, 0, d.x) * w / 2; var half := along / 2
	var top1 := h if h_end < 0 else h_end
	var p := [c - half - side, c + half - side, c + half + side, c - half + side]
	var t := [p[0] + Vector3(0, h, 0), p[1] + Vector3(0, top1, 0), p[2] + Vector3(0, top1, 0), p[3] + Vector3(0, h, 0)]
	var quads := [[p[0], p[1], t[1], t[0]], [p[1], p[2], t[2], t[1]], [p[2], p[3], t[3], t[2]], [p[3], p[0], t[0], t[3]], [t[0], t[1], t[2], t[3]]]
	for q in quads:
		var nrm: Vector3 = (q[1] - q[0]).cross(q[3] - q[0]).normalized()
		for i in [0, 2, 1, 0, 3, 2]: st.set_normal(-nrm); st.set_color(col); st.add_vertex(q[i])


func _lbox_between(st: SurfaceTool, c2: Vector2, along: Vector3, w: float, ya: float, yb: float, h: float, col: Color) -> void:   # a band whose bottom slopes from ya to yb
	var d := along.normalized(); var side := Vector3(-d.z, 0, d.x) * w / 2; var half := along / 2; var c := Vector3(c2.x, 0, c2.y)
	var p := [c - half - side + Vector3(0, ya, 0), c + half - side + Vector3(0, yb, 0), c + half + side + Vector3(0, yb, 0), c - half + side + Vector3(0, ya, 0)]
	var t := [p[0] + Vector3(0, h, 0), p[1] + Vector3(0, h, 0), p[2] + Vector3(0, h, 0), p[3] + Vector3(0, h, 0)]
	var quads := [[p[0], p[1], t[1], t[0]], [p[1], p[2], t[2], t[1]], [p[2], p[3], t[3], t[2]], [p[3], p[0], t[0], t[3]], [t[0], t[1], t[2], t[3]]]
	for q in quads:
		var nrm: Vector3 = (q[1] - q[0]).cross(q[3] - q[0]).normalized()
		for i in [0, 2, 1, 0, 3, 2]: st.set_normal(-nrm); st.set_color(col); st.add_vertex(q[i])


func _face(st: SurfaceTool, pts: Array, centre: Vector3, col: Color) -> void:   # a flat polygon (3 or 4 points), lit facing away from centre
	var nrm: Vector3 = ((pts[1] as Vector3) - pts[0]).cross((pts[2] as Vector3) - pts[0]).normalized()
	var mid := Vector3.ZERO
	for q in pts: mid += q
	mid /= pts.size()
	if nrm.dot(mid - centre) < 0: nrm = -nrm
	var idx := [0, 1, 2] if pts.size() == 3 else [0, 1, 2, 0, 2, 3]
	for i in idx: st.set_normal(nrm); st.set_color(col); st.add_vertex(pts[i])


func _hip(st: SurfaceTool, c: Vector3, dir: Vector2, L: float, D: float, h: float, col: Color) -> void:   # a hipped tile roof: c is the middle of the eaves
	var a := Vector3(dir.x, 0, dir.y); var s := Vector3(-dir.y, 0, dir.x)
	var e := [c - a * L / 2 - s * D / 2, c + a * L / 2 - s * D / 2, c + a * L / 2 + s * D / 2, c - a * L / 2 + s * D / 2]
	var r := maxf(L - D, L * 0.2) / 2
	var top := [c - a * r + Vector3(0, h, 0), c + a * r + Vector3(0, h, 0)]
	var mid := c + Vector3(0, h * 0.3, 0)
	_face(st, [e[0], e[1], top[1], top[0]], mid, col)
	_face(st, [e[2], e[3], top[0], top[1]], mid, col)
	_face(st, [e[1], e[2], top[1]], mid, col.darkened(0.08))
	_face(st, [e[3], e[0], top[0]], mid, col.darkened(0.08))
	_lbox(st, ((top[0] as Vector3) + top[1]) / 2 - Vector3(0, 0.06, 0), a * (2 * r + 0.3), 0.22, 0.16, col.darkened(0.3))   # (the ridge)


func _gaps(w: Dictionary, k: int) -> Array:   # where a gate stands on this stretch: [centre, half-length] (the wall leaves room for it)
	var out: Array = []; var e: Array = plan.seg_ends(w, k)
	for p in plan.parts:
		if not p.kind in ["gate", "floodgate"]: continue   # (a floodgate too: the water goes through it, not the wall)
		var q := Vector2(p.x, p.z)
		if plan._dist_seg(q, e[0], e[1]) < 3.0: out.append([q, float(part_rect(p)[2]) / 2 - 0.15])
	return out


func _draw() -> void:   # every built section and gate
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone := Color(0.7, 0.68, 0.63); var brick := Color(0.55, 0.3, 0.22); var earth := Color(0.42, 0.33, 0.22)
	for w in plan.walls:
		for k in plan.seg_count(w):
			var s: Dictionary = w.segs[k]
			if not built.has(s.id) or int(built[s.id].done) <= 0: continue
			var units := units_of(w, k); var done := mini(int(built[s.id].done), units)
			var e: Array = plan.seg_ends(w, k); var a: Vector2 = e[0]; var bb: Vector2 = e[1]
			var inner := _inner(w, k); var h := float(s.h) * HQ; var t := float(s.t) * Q * 0.55   # (the stone wall; the rest of the thickness is the bank)
			var fallen: bool = built[s.id].state == "fallen"; var cracked: bool = built[s.id].state == "cracked"
			var gaps := _gaps(w, k)
			for u in done:
				var p0 := a.lerp(bb, float(u) / units); var p1 := a.lerp(bb, float(u + 1) / units); var m := (p0 + p1) / 2
				if gaps.any(func(g): return m.distance_to(g[0]) < g[1]): continue   # (a gate goes there)
				var y0: float = ground.height_at(p0.x, p0.y); var y1: float = ground.height_at(p1.x, p1.y); var y := minf(y0, y1) - 0.6
				var along := Vector3(p1.x - p0.x, 0, p1.y - p0.y)
				if fallen:   # a heap of stone where it stood
					var hm := Vector3(m.x, ground.height_at(m.x, m.y) - 0.2, m.y)
					_lbox(st, hm + Vector3(sin(u * 12.9) * 0.4, 0, cos(u * 7.3) * 0.4), along * 0.8, t * 1.8, h * 0.25, stone.darkened(0.15))
					continue
				var face := m - inner * (float(s.t) * Q / 2 - t / 2)   # (the stone face on the outside edge)
				var col := brick if s.mat == "brick" else stone
				var lean := 0.12 if cracked else 0.0
				var d0 := y0 - y; var d1 := y1 - y   # (the top follows the ground: one continuous wall, not steps)
				if s.mat == "both":
					_lbox(st, Vector3(face.x, y, face.y), along * 1.01, t, d0 + h * 0.55, stone, d1 + h * 0.55)
					_lbox_between(st, face, along, t * 0.92, y + d0 + h * 0.55, y + d1 + h * 0.55, h * 0.45 - lean, brick)
				else: _lbox(st, Vector3(face.x, y, face.y), along * 1.01, t, d0 + h - lean, col, d1 + h - lean)
				if u % 2 == 0: _lbox_between(st, face, along * 1.02, t * 1.02, y + d0 + h * 0.33, y + d1 + h * 0.33, 0.05, col.darkened(0.25))   # (a course line)
				var bank := m + inner * (t * 0.5 + 0.05)   # 내탁: the rammed earth bank behind, a little lower than the wall
				_lbox(st, Vector3(bank.x, y, bank.y), along * 1.01, float(s.t) * Q * 0.5, d0 + h * 0.85 - lean, earth, d1 + h * 0.85 - lean)
				if s.parapet != "none":
					var gap := float(s.gap) * Q; var cnt := maxi(1, floori(p0.distance_to(p1) / gap)); var dd := (p1 - p0).normalized()
					for q in cnt:
						var mid := p0.lerp(p1, (q + 0.5) / cnt)
						var outer := mid - inner * (float(s.t) * Q / 2 - 0.12)
						var gy: float = ground.height_at(mid.x, mid.y)
						_lbox(st, Vector3(outer.x, gy + h - lean, outer.y), Vector3(dd.x, 0, dd.y) * gap * 0.62, 0.22, 0.42, brick if s.mat != "stone" else stone.darkened(0.08))
						if s.parapet == "both":
							var inside := mid + inner * (float(s.t) * Q / 2 - 0.12)
							_lbox(st, Vector3(inside.x, gy + h * 0.85, inside.y), Vector3(dd.x, 0, dd.y) * gap * 0.62, 0.22, 0.35, brick if s.mat != "stone" else stone.darkened(0.08))
				if cracked and u % 3 == 1:   # dark cracks down the face
					var cf := face - inner * (t / 2 + 0.02)
					_lbox(st, Vector3(cf.x, y + 0.6, cf.y), along.normalized() * 0.05, 0.03, h * 0.9, Color(0.1, 0.09, 0.08))
	for p in plan.parts:
		if p.kind == "gate" and built.has(p.id): _draw_gate(st, p)
		if p.kind == "tower" and built.has(p.id): _draw_tower(st, p)
		if p.kind == "floodgate" and built.has(p.id): _draw_floodgate(st, p)
	wall_mi.mesh = st.commit()


func _draw_gate(st: SurfaceTool, p: Dictionary) -> void:   # the stone base rising course by course round its arched passage, then the pavilion: posts, beams, roof, doors
	var b: Dictionary = built[p.id]; var g := gate_dims(p); var c2 := Vector2(p.x, p.z); var dir: Vector2 = plan._wall_dir_near(c2)
	var L: float = g.L; var D: float = g.D; var bh: float = g.bh; var aw: float = g.aw; var ah: float = g.ah
	var a3 := Vector3(dir.x, 0, dir.y); var inn := _inner_at(c2, dir); var out3 := Vector3(-inn.x, 0, -inn.y)
	var stone := Color(0.72, 0.7, 0.65); var gy: float = ground.height_at(p.x, p.z); var y0 := gy - 0.6
	var c := Vector3(p.x, y0, p.z)
	if b.state == "fallen":   # a heap of dressed stone and broken timber
		for k in 9: _lbox(st, Vector3(p.x, gy - 0.2, p.z) + a3 * (k - 4) * L / 9.0 + out3 * sin(k * 3.7) * 0.6, a3 * L / 8.0, D * 0.7, 0.5 + 0.4 * absf(sin(k * 1.3)), stone.darkened(0.15))
		for k in 4: _lbox(st, Vector3(p.x, gy + 0.4, p.z) + a3 * (k - 1.5) * 0.9, Vector3(0.3, 0, 1).normalized() * 2.2, 0.18, 0.18, RED.darkened(0.3))
		return
	var base := gate_base(p)
	var fs := clampf(float(b.done) / base, 0.0, 1.0)
	var lean := 0.15 if b.state == "cracked" else 0.0
	var cur := (bh + 0.6) * fs - lean   # the base so far
	var pier := (L - aw) / 2
	for sg in [-1.0, 1.0]:   # two piers either side of the passage
		var pc: Vector3 = c + a3 * sg * (aw / 2 + pier / 2)
		_lbox(st, pc, a3 * pier, D, cur, stone)
		var y := 1.0
		while y < cur - 0.1:   # course lines
			_lbox(st, pc + Vector3(0, y, 0), a3 * pier * 1.01, D * 1.01, 0.04, stone.darkened(0.22)); y += 0.75
		if b.state == "cracked": _lbox(st, pc + out3 * (D / 2 + 0.01) + Vector3(0, 0.8, 0), a3 * 0.05, 0.03, cur * 0.8, Color(0.1, 0.09, 0.08))
	var arch_top := ah + 0.6
	if cur > arch_top:   # over the passage: the arch and the stone above it
		_lbox(st, c + Vector3(0, arch_top, 0), a3 * aw, D, cur - arch_top, stone)
		for sg in [-1.0, 1.0]:   # the arch's rounded shoulders
			_lbox(st, c + a3 * sg * (aw / 2 - 0.2) + Vector3(0, arch_top - 0.45, 0), a3 * 0.4, D, 0.45, stone)
			_lbox(st, c + a3 * sg * (aw / 2 - 0.08) + Vector3(0, arch_top - 0.9, 0), a3 * 0.16, D, 0.45, stone)
		_lbox(st, c + out3 * (D / 2) + Vector3(0, arch_top - 0.1, 0), a3 * (aw + 0.3), 0.08, 0.18, stone.darkened(0.25))   # (the arch's ring stones, outside)
	if is_big(p) and int(b.done) > base:   # 옹성: the urn wall curving round the front of the gate
		var fo := clampf(float(int(b.done) - base) / maxf(gate_stone(p) - base, 1), 0.0, 1.0)
		var R := L * 0.72; var oc := c2 - inn * (D / 2); var n := 12
		for k in n:
			var t0 := PI * k / n; var t1 := PI * (k + 1) / n
			if k == n / 2 - 2: continue   # (its own opening, off to one side of the gate: an enemy can't charge straight in)
			var q0 := oc + dir * cos(t0) * R - inn * sin(t0) * R; var q1 := oc + dir * cos(t1) * R - inn * sin(t1) * R; var qm := (q0 + q1) / 2
			var hh := (bh * 0.62 + 0.6) * clampf(fo * 1.2 - float(k) / n * 0.2, 0.0, 1.0)
			if hh > 0.05: _lbox(st, Vector3(qm.x, ground.height_at(qm.x, qm.y) - 0.6, qm.y), Vector3(q1.x - q0.x, 0, q1.y - q0.y) * 1.08, 0.9, hh, stone)
	if fs < 1.0: return
	var top := c + Vector3(0, bh + 0.6 - lean, 0)
	for sg in [-1.0, 1.0]:   # a low parapet round the top of the base
		_lbox(st, top + out3 * (D / 2 - 0.12) * sg, a3 * L, 0.22, 0.4, stone.darkened(0.05))
	var fw := float(b.wood) / maxf(gate_timber(p), 1) if b.stage == "wood" else 0.0
	if b.state != "building": fw = 1.0
	if fw <= 0.0: return
	var floors := 2 if is_big(p) else 1
	var Lp := L * 0.72; var Dp := D * 0.62; var ph := 1.6 + 0.2 * float(p.size); var y := top
	for f in floors:
		var lf := Lp * (1.0 - 0.15 * f); var df := Dp * (1.0 - 0.15 * f)
		var share := 1.0 / floors; var ff := clampf((fw - f * share) / share, 0.0, 1.0)
		if ff <= 0.0: break
		var posts := ceili(ff / 0.45 * 8.0)
		var k := 0
		for sd in [-1.0, 1.0]:
			for i in 4:
				if k >= posts: break
				var at: Vector3 = y + a3 * (i / 3.0 - 0.5) * lf + out3 * sd * df / 2
				_lbox(st, at, a3 * 0.2, 0.2, ph, RED); k += 1
		if ff >= 0.45:   # beams round the top of the posts
			for sd in [-1.0, 1.0]: _lbox(st, y + out3 * sd * df / 2 + Vector3(0, ph - 0.25, 0), a3 * (lf + 0.2), 0.24, 0.28, Color(0.3, 0.42, 0.36))
			for sd in [-1.0, 1.0]: _lbox(st, y + a3 * sd * lf / 2 + Vector3(0, ph - 0.25, 0), out3 * (df + 0.2), 0.24, 0.28, Color(0.3, 0.42, 0.36))
		if ff >= 0.7:   # the roof: bare rafters, then tiled
			var col := TILE if ff >= 0.9 else Color(0.62, 0.48, 0.3)
			_hip(st, y + Vector3(0, ph, 0), dir, lf + 1.4, df + 1.4, 1.1 + 0.2 * float(p.size), col)
		y += Vector3(0, ph + 0.15, 0)
	if b.state != "building":   # the doors, swung open against the passage walls
		for sg in [-1.0, 1.0]:
			_lbox(st, c + a3 * sg * (aw / 2 - 0.1) + out3 * (D / 2 - aw / 4 - 0.1) + Vector3(0, 0.6, 0), out3 * (aw / 2), 0.12, ah - 0.1, Color(0.38, 0.22, 0.12))


func stream_at(q: Vector2) -> Array:   # the nearest point on the stream, the way it flows there (downstream), the water's height
	var line: Array = ground.D.stream[0]; var best := [q, Vector2(0, 1), 0.0]; var bd := INF
	for i in range(line.size() - 1):
		var a := Vector2(line[i][0], line[i][1]); var b := Vector2(line[i + 1][0], line[i + 1][1])
		var t := clampf((q - a).dot(b - a) / maxf((b - a).length_squared(), 0.0001), 0, 1); var x := a.lerp(b, t)
		if x.distance_to(q) < bd: bd = x.distance_to(q); best = [x, (b - a).normalized(), lerpf(float(line[i][2]), float(line[i + 1][2]), t)]
	return best


func dam_back(p: Dictionary) -> float:   # how far upstream of the floodgate the cofferdam goes (clear of the work)
	return 3.0 * float(p.size) + 3.0


func _draw_floodgate(st: SurfaceTool, p: Dictionary) -> void:   # the cofferdam (while building); piers and arches across the water, grates, a parapet; a pavilion
	var b: Dictionary = built[p.id]; var rr := part_rect(p); var c2: Vector2 = rr[0]; var dir: Vector2 = rr[1]; var L: float = rr[2]; var D: float = rr[3]
	var a3 := Vector3(dir.x, 0, dir.y); var sz := float(p.size); var stone := Color(0.72, 0.7, 0.65); var dark := Color(0.08, 0.07, 0.07)
	var sa := stream_at(c2); var wy: float = sa[2]
	var bed: float = minf(ground.height_at(c2.x, c2.y), wy - 0.4); var c := Vector3(c2.x, bed - 0.4, c2.y)
	if b.state == "building" and not b.get("dam_gone", false):   # the cofferdam: an earth bank across the stream, upstream
		var f := clampf(float(b.get("dam", 0)) / float(B().dam_units), 0.0, 1.0)
		var dc: Vector2 = (sa[0] as Vector2) - (sa[1] as Vector2) * dam_back(p); var across := Vector3(-(sa[1] as Vector2).y, 0, (sa[1] as Vector2).x)
		if f > 0: _lbox(st, Vector3(dc.x, bed - 0.3, dc.y), across * (6.0 + 2.0 * sz), 1.6, (wy - bed + 0.9) * f + 0.3, Color(0.45, 0.34, 0.22))
	if b.state == "fallen":
		for k in 7: _lbox(st, Vector3(c2.x, bed, c2.y) + a3 * (k - 3) * L / 7.0, a3 * L / 6.0, D * 0.8, 0.5 + 0.3 * absf(sin(k * 1.9)), stone.darkened(0.15))
		return
	var n := int(p.get("arches", 5.0)); var ow := 1.3 * sz; var pw := 0.55 * sz
	var H := (wy - bed) + 1.4 * sz + 0.4; var arch_h := (wy - bed) + 0.9 * sz + 0.4   # (the deck stands well above the water; the passages open from the bed)
	var fs := clampf(float(b.done) / maxf(gate_stone(p), 1), 0.0, 1.0) if b.stage != "dam" else 0.0
	if b.state != "building": fs = 1.0
	var cur := H * fs
	if cur <= 0.0: return
	for q in n + 1:   # the piers between the passages, pointed upstream to part the water
		var pc: Vector3 = c + a3 * (-L / 2 + pw / 2 + q * (ow + pw))
		_lbox(st, pc, a3 * pw, D, minf(cur, H), stone)
		_lbox(st, pc - Vector3(sa[1].x, 0, sa[1].y) * (D / 2 + 0.3), a3 * pw * 0.7, 0.6, minf(cur, arch_h * 0.8), stone.darkened(0.08))   # (the cutwater)
	if cur > arch_h:   # over the passages: arches (or flat stone beams), then the deck
		for q in n:
			var oc: Vector3 = c + a3 * (-L / 2 + pw + ow / 2 + q * (ow + pw))
			if p.get("top", "arch") == "arch":
				for sg in [-1.0, 1.0]: _lbox(st, oc + a3 * sg * (ow / 2 - 0.15) + Vector3(0, arch_h - 0.35, 0), a3 * 0.3, D, 0.35, stone)
				_lbox(st, oc + Vector3(0, arch_h, 0), a3 * ow, D, cur - arch_h, stone)
			else:
				_lbox(st, oc + Vector3(0, arch_h, 0), a3 * ow, D, cur - arch_h, stone.darkened(0.05))
				if b.state == "cracked" and b.get("why", "") == "flat": _lbox(st, oc + Vector3(0, arch_h, 0) + Vector3(sa[1].x, 0, sa[1].y) * (D / 2 + 0.02), Vector3(0, 0, 0.0001) + a3 * 0.04, 0.05, cur - arch_h, dark)
			if p.get("grates", "yes") == "yes" and fs >= 1.0:   # iron bars down each passage
				for g in 4: _lbox(st, oc + a3 * ((g + 0.5) / 4.0 - 0.5) * ow * 0.9 - Vector3(sa[1].x, 0, sa[1].y) * (D / 2 - 0.1), a3 * 0.06, 0.06, arch_h - 0.1, Color(0.18, 0.18, 0.2))
	if fs < 1.0: return
	var top := c + Vector3(0, H, 0)
	for sg in [-1.0, 1.0]: _lbox(st, top + Vector3(sa[1].x, 0, sa[1].y) * sg * (D / 2 - 0.12), a3 * L, 0.22, 0.4, stone.darkened(0.05))   # (parapets both sides of the deck)
	var fw := float(b.wood) / maxf(gate_timber(p), 1) if b.stage == "wood" else 0.0
	if b.state != "building": fw = 1.0 if gate_timber(p) > 0 else 0.0
	if fw <= 0.0: return
	var ph := 1.5 + 0.2 * sz; var lf := minf(L * 0.6, 6.0 * sz); var df := D * 0.7; var acr := Vector3(sa[1].x, 0, sa[1].y)
	var posts := ceili(clampf(fw / 0.45, 0, 1) * 6.0); var k2 := 0
	for sb in [-1.0, 1.0]:
		for i in 3:
			if k2 >= posts: break
			_lbox(st, top + a3 * (i / 2.0 - 0.5) * lf + acr * sb * df / 2, a3 * 0.18, 0.18, ph, RED); k2 += 1
	if fw >= 0.45:
		for sb in [-1.0, 1.0]: _lbox(st, top + acr * sb * df / 2 + Vector3(0, ph - 0.22, 0), a3 * (lf + 0.2), 0.2, 0.24, Color(0.3, 0.42, 0.36))
	if fw >= 0.7: _hip(st, top + Vector3(0, ph, 0), dir, lf + 1.2, df + 1.2, 0.9 + 0.2 * sz, TILE if fw >= 0.9 else Color(0.62, 0.48, 0.3))


func _draw_tower(st: SurfaceTool, p: Dictionary) -> void:   # the body rising off the wall's face, its windows and gun holes; a parapet; posts and a roof on top
	var b: Dictionary = built[p.id]; var rr := part_rect(p); var c2: Vector2 = rr[0]; var dir: Vector2 = rr[1]; var L: float = rr[2]; var D: float = rr[3]
	var a3 := Vector3(dir.x, 0, dir.y); var out2 := -_inner_at(Vector2(p.x, p.z), dir); var out3 := Vector3(out2.x, 0, out2.y)
	var col := Color(0.55, 0.3, 0.22) if p.mat == "brick" else Color(0.72, 0.7, 0.65); var dark := Color(0.08, 0.07, 0.07)
	var gy: float = minf(ground.height_at(c2.x, c2.y), ground.height_at(p.x, p.z)); var c := Vector3(c2.x, gy - 0.6, c2.y)
	var H := float(p.get("h", 8.0)) * HQ + 0.6; var sz := float(p.size)
	if b.state == "fallen":   # a heap of stone
		for k in 7: _lbox(st, Vector3(c2.x, gy - 0.2, c2.y) + a3 * (k - 3) * L / 7.0 + out3 * sin(k * 2.9) * 0.5, a3 * L / 6.0, D * 0.8, 0.5 + 0.4 * absf(sin(k * 1.7)), col.darkened(0.15))
		return
	var fs := clampf(float(b.done) / maxf(gate_stone(p), 1), 0.0, 1.0)
	var lean := 0.12 if b.state == "cracked" and b.get("why", "") != "flat" else 0.0
	var cur := H * fs - lean
	_lbox(st, c, a3 * L, D, cur, col)
	var y := 1.0
	while y < cur - 0.1:   # courses
		_lbox(st, c + Vector3(0, y, 0), a3 * L * 1.01, D * 1.01, 0.04, col.darkened(0.22)); y += 0.6 if p.mat == "brick" else 0.75
	var faces := [[out3, a3, L], [a3, out3, D], [-a3, out3, D]]   # the three faces you see from outside: front, and the two sides
	for f in faces:
		var n3: Vector3 = f[0]; var along: Vector3 = f[1]; var w: float = f[2]; var half := (D if n3 == out3 else L) / 2
		var front: Vector3 = c + n3 * (half + 0.02)
		var g := int(p.get("guns", 3.0))
		for i in g:   # gun holes: small square openings low on the face
			var at: Vector3 = front + along * ((i + 0.5) / g - 0.5) * w * 0.8 + Vector3(0, 1.2, 0)
			if at.y - c.y < cur: _lbox(st, at, along * 0.22, 0.04, 0.22, dark)
		var nw := int(p.get("win", 0.0))
		for i in nw:   # windows higher up: an arch on top, or a flat stone lintel
			var at: Vector3 = front + along * ((i + 0.5) / nw - 0.5) * w * 0.75 + Vector3(0, H * 0.55, 0)
			if at.y - c.y + 0.9 > cur: continue
			_lbox(st, at, along * 0.5, 0.04, 0.7, dark)
			if p.get("win_top", "arch") == "arch": _lbox(st, at + Vector3(0, 0.7, 0), along * 0.32, 0.04, 0.14, dark)   # (the rounded top, stepped)
			else: _lbox(st, at + Vector3(0, 0.7, 0), along * 0.62, 0.06, 0.1, col.darkened(0.35))   # (a flat lintel)
			if b.state == "cracked" and b.get("why", "") == "flat": _lbox(st, at + Vector3(0, 0.8, 0), Vector3(0, 0.0001, 0) + along * 0.02, 0.05, 0.6, dark)
	if b.state == "cracked" and b.get("why", "") != "flat": _lbox(st, c + out3 * (D / 2 + 0.02) + Vector3(0, 0.8, 0), a3 * 0.05, 0.03, cur * 0.8, dark)
	if fs < 1.0: return
	var top := c + Vector3(0, H - lean, 0)
	for i in 5:   # the parapet round the top: merlons along the front, solid on the sides
		_lbox(st, top + out3 * (D / 2 - 0.12) + a3 * ((i + 0.5) / 5.0 - 0.5) * L, a3 * L / 5.0 * 0.6, 0.22, 0.42, col.darkened(0.05))
	for sg in [-1.0, 1.0]: _lbox(st, top + a3 * sg * (L / 2 - 0.12), out3 * D, 0.22, 0.42, col.darkened(0.05))
	var fw := float(b.wood) / maxf(gate_timber(p), 1) if b.stage == "wood" else 0.0
	if b.state != "building": fw = 1.0 if gate_timber(p) > 0 else 0.0
	if fw <= 0.0: return
	var ph := 1.5 + 0.2 * sz; var lf := L * 0.7; var df := D * 0.7
	var posts := ceili(clampf(fw / 0.45, 0, 1) * 4.0)
	var k2 := 0
	for sa in [-1.0, 1.0]:
		for sb in [-1.0, 1.0]:
			if k2 >= posts: break
			_lbox(st, top + a3 * sa * lf / 2 + out3 * sb * df / 2, a3 * 0.18, 0.18, ph, RED); k2 += 1
	if fw >= 0.45:
		for sb in [-1.0, 1.0]: _lbox(st, top + out3 * sb * df / 2 + Vector3(0, ph - 0.22, 0), a3 * (lf + 0.2), 0.2, 0.24, Color(0.3, 0.42, 0.36))
	if fw >= 0.7: _hip(st, top + Vector3(0, ph, 0), dir, lf + 1.2, df + 1.2, 0.9 + 0.2 * sz, TILE if fw >= 0.9 else Color(0.62, 0.48, 0.3))


# ---------------------------------------------------------------- after a load: pick up what was still being built

func to_save() -> Dictionary:
	var out := {}
	for id in built: out[str(id)] = built[id]
	return out


func from_save(sv: Dictionary) -> void:   # the building records (a save from before 3.21 kept them in the plan: the plan hands those over), then the work under way
	built = {}
	if sv.has("built"):
		for k in sv.built: built[int(k)] = sv.built[k]
	else: built = plan.legacy_built; plan.legacy_built = {}
	restore()


func restore() -> void:
	for wi in plan.walls.size():
		var w: Dictionary = plan.walls[wi]
		for k in plan.seg_count(w):
			var s: Dictionary = w.segs[k]
			if not built.has(s.id) or built[s.id].state != "building": continue
			var units := units_of(w, k)
			var job := {"wall": w, "seg": k, "units": units, "reserved": 0, "next": int(built[s.id].done), "due": 0, "t": 0.0}
			job.pos = _pile_pos(w, k); job.pile = Node3D.new(); job.pile.position = job.pos; add_child(job.pile); jobs.append(job); _show_pile(job)
			var still := units - int(built[s.id].done) - int(built[s.id].stone)   # (stone that hadn't arrived yet: send the carts again)
			if still > 0: job.due = still; _send(job, still, _quarry(), false)
	for p in plan.parts:
		if not built.has(p.id) or built[p.id].state != "building": continue
		var b: Dictionary = built[p.id]; var wood: bool = b.stage == "wood"
		if b.stage == "dam":   # (still heaping the cofferdam: the earth's at hand)
			var jd := {"part": p, "units": int(B().dam_units), "reserved": 0, "next": int(b.dam), "due": 0, "t": 0.0}
			jd.pos = _gate_pile(p); jd.pile = Node3D.new(); jd.pile.position = jd.pos; add_child(jd.pile); jobs.append(jd); b.stone = int(B().dam_units) - int(b.dam); _show_pile(jd)
			continue
		var units := gate_timber(p) if wood else gate_stone(p); var done := int(b.wood if wood else b.done)   # (a gate or a tower)
		var job := {"part": p, "units": units, "reserved": 0, "next": done, "due": 0, "t": 0.0}
		job.pos = _gate_pile(p); job.pile = Node3D.new(); job.pile.position = job.pos; add_child(job.pile); jobs.append(job); _show_pile(job)
		var still := units - done - int(b.stone)
		if still > 0: job.due = still; _send(job, still, stores.yard_pos() if wood else _quarry(), wood)
	dirty = true
