extends Node3D
## Building the walls (the user's design, details filled in the way a Joseon site worked):
## pick stretches of the planned wall (쌓기), order them in Korean (성벽을 쌓아라). A stretch needs its trench dug; trench
## dug but never packed is allowed, with a warning, and the wall on it cracks later (and if most of it was unpacked, falls).
## Ox carts bring cut stone from the quarries off the west edge to a pile beside the stretch; workers carry it on their
## 지게 and the wall goes up section by section along the stretch, earth bank (내탁) behind it from the mounds, merlons on
## top as planned. Brick stretches burn timber in the kilns. Each stretch's estimate is paid when you order it.

var site: Node3D
var plan: Node3D
var selected: Array = []        # [wall index, stretch] picked to build
var jobs: Array = []            # {wall, seg, units, done, stone, due, reserved, next, pos, pile, weak, t}
var carts: Array = []           # {node, job, n, goal, back, wait}
var wall_mi: MeshInstance3D
var dirty := true
var told := {}
const Q := 0.25
const HQ := 0.6                 # heights: the ground is a quarter of real size, the people aren't; at a quarter a wall would only come up to their chest
const QUARRY := Vector2(2.0, 0.72)   # the quarry road comes in at the west edge (x in metres, z as a fraction of the site)


func setup(s: Node3D, p: Node3D) -> void:
	site = s; plan = p
	wall_mi = MeshInstance3D.new(); add_child(wall_mi)
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.roughness = 0.95; m.cull_mode = BaseMaterial3D.CULL_DISABLED; wall_mi.material_override = m   # (both sides: the faces are wound by hand)


func B() -> Dictionary:
	return site.S.build


# ---------------------------------------------------------------- picking and ordering

func seg_of(pick: Array) -> Dictionary:
	if pick[0] >= plan.walls.size(): return {}
	var w: Dictionary = plan.walls[pick[0]]
	return w.segs[pick[1]] if pick[1] < w.segs.size() else {}


func toggle_pick(at: Vector2) -> void:   # tap a stretch: picked / not picked
	var s: Dictionary = plan._hit_seg(at)
	if s.is_empty(): site.toast("Tap a stretch of your planned wall (the blue line with stakes). Draw the plan first in 설계."); return
	var seg: Dictionary = plan.walls[s.wall].segs[s.seg]
	if seg.has("b") and seg.b.state in ["building", "done", "cracked"]: site.toast("That stretch is already %s." % ("being built" if seg.b.state == "building" else "built")); return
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


func picked_cost() -> int:
	var t := 0
	for p in selected:
		if not seg_of(p).is_empty(): t += seg_cost(plan.walls[p[0]], p[1])
	return t


func _seg_cells(w: Dictionary, k: int) -> Array:   # the trench cells under one stretch
	var e: Array = plan.seg_ends(w, k); var a: Vector2 = e[0]; var b: Vector2 = e[1]; var half := float(w.segs[k].t) * Q / 2.0 + 1.0
	var out: Array = []
	var c0 := int(minf(a.x, b.x) / site.STEP) - 3; var c1 := int(maxf(a.x, b.x) / site.STEP) + 3
	var r0 := int(minf(a.y, b.y) / site.STEP) - 3; var r1 := int(maxf(a.y, b.y) / site.STEP) + 3
	for r in range(maxi(r0, 0), mini(r1, site.H - 1) + 1):
		for c in range(maxi(c0, 0), mini(c1, site.W - 1) + 1):
			if plan._dist_seg(Vector2(c * site.STEP + site.STEP / 2, r * site.STEP + site.STEP / 2), a, b) <= half: out.append(r * site.W + c)
	return out


func order() -> void:   # the order in Korean: the verb, then the ending
	if selected.is_empty(): site.toast(B().pick_hint, true); return
	var j: Dictionary = site.S.jobs.build
	var verbs: Array = [j.right.duplicate()]; verbs[0].right = true
	for w in j.wrong: verbs.append(w)
	verbs.shuffle()
	site.box.choose("나 · you", j.frame, site.S.ask_verb, verbs.map(func(v): return [v.stem + "\n" + v.en, v]), site.S.gloss, func(v: Dictionary):
		var forms := [0, 1, 2]; forms.shuffle()
		site.box.choose("나 · you", String(j.frame).replace("___", "___  (" + v.en + ")"), site.S.ask_ending, forms.map(func(f): return [v.forms[f] + "\n" + site.S.endings_en[f], f]), site.S.gloss, func(f: int): _give(v, f)))


func _give(v: Dictionary, f: int) -> void:
	site.dirty_save = true
	var F := "십장 · the foreman"; var said: String = String(site.S.jobs.build.frame).replace("___", v.forms[f]) + "!"
	var lines: Array = [{"who": "나 · you", "ko": said}]
	var cost := picked_cost()
	if f != 0:
		site.money -= int(site.S.confused_cost); lines.append({"who": F, "ko": site.S.confused})
		site.toast("They didn't follow: %s is too polite for workers (use -아라/-어라). −%d냥, nothing done." % [v.forms[f], int(site.S.confused_cost)], true)
	elif not v.get("right", false):
		site.money -= cost / 10; lines.append({"who": F, "ko": site.S.yes}); lines.append({"who": F, "ko": v.says})
		site.toast("Wrong word: %s means \"%s\", so that's what they did. −%s냥 in wages wasted." % [v.stem, v.en, site._n(cost / 10)], true)
	else:
		# which stretches can go up: the trench has to be dug; unpacked trench is allowed, with a warning
		var ok: Array = []; var no_trench := 0; var weak_any := false; var timber := 0
		for p in selected:
			var w: Dictionary = plan.walls[p[0]]; var cells := _seg_cells(w, p[1])
			var dug := cells.filter(func(i): return site.kind_of(i) in ["d", "p"]).size()
			if cells.is_empty() or dug < cells.size() * 0.9: no_trench += 1; continue
			var weak := float(cells.filter(func(i): return site.kind_of(i) == "d").size()) / cells.size()
			if weak > 0.05: weak_any = true
			ok.append([p, weak]); timber += timber_need(w, p[1])
		var total := 0
		for o in ok: total += seg_cost(plan.walls[o[0][0]], o[0][1])
		if no_trench > 0:
			lines.append({"who": F, "ko": B().need_trench})
			site.toast("%d stretch%s can't be built yet: the trench under it isn't dug. Mark it with 검토 → 이대로 파기, then dig (and pack)." % [no_trench, "" if no_trench == 1 else "es"], true)
		if ok.is_empty(): pass
		elif timber > site.timber:
			lines.append({"who": F, "ko": B().no_timber}); site.toast("Brick needs timber for the kilns: %d timber, you have %d. Cut more pines (they go to the yard)." % [timber, site.timber], true)
		elif total > site.money:
			lines.append({"who": F, "ko": site.S.broke}); site.toast("Not enough money: these stretches cost %s냥, you have %s냥." % [site._n(total), site._n(site.money)], true)
		else:
			site.money -= total; site.timber -= timber
			lines.append({"who": F, "ko": site.S.yes}); lines.append({"who": F, "ko": B().carts})
			if weak_any: lines.append({"who": F, "ko": B().weak_warn})
			for o in ok: _start(o[0], o[1])
			site.toast("Ordered: building %d stretch%s of wall. Paid %s냥%s. Ox carts are bringing stone from the quarry." % [ok.size(), "" if ok.size() == 1 else "es", site._n(total), (", %d timber for bricks" % timber) if timber > 0 else ""])
			if weak_any: site.toast("⚠ Some of the trench under it was never packed (다지기). The wall will crack there later, and may fall.", true)
			selected = selected.filter(func(p): return not ok.any(func(o): return o[0] == p))
	plan.redraw(); site._cost_text()
	site.box.say(lines, "", site.S.gloss, Callable())


func _start(p: Array, weak: float) -> void:   # a stretch under way: its pile spot, its carts
	var w: Dictionary = plan.walls[p[0]]; var k: int = p[1]
	var units := units_of(w, k)
	site.told.built_any = true
	w.segs[k].b = {"state": "building", "done": 0, "weak": weak, "stone": 0}
	var job := {"wall": w, "seg": k, "units": units, "reserved": 0, "next": 0, "due": units, "t": 0.0}
	job.pos = _pile_pos(w, k)
	job.pile = Node3D.new(); job.pile.position = job.pos; add_child(job.pile)
	jobs.append(job)
	var n := ceili(float(units) / float(B().stone_per_cart))
	for c in n: _cart(job, mini(int(B().stone_per_cart), units - c * int(B().stone_per_cart)), c * 3.0)
	site.orders.append({"kind": "build", "total": units, "done": 0, "burn": false, "at_done": 0})
	dirty = true


func _inner(w: Dictionary, k: int) -> Vector2:   # which side of the stretch is inside the fortress (towards the middle of all the walls)
	var e: Array = plan.seg_ends(w, k); var a: Vector2 = e[0]; var b: Vector2 = e[1]
	var c := Vector2.ZERO; var n := 0
	for ww in plan.walls:
		for q in ww.pts: c += q; n += 1
	c /= maxf(n, 1)
	var d := (b - a).normalized(); var side := Vector2(-d.y, d.x)
	return side if (c - (a + b) / 2).dot(side) > 0 else -side


func _pile_pos(w: Dictionary, k: int) -> Vector3:
	var e: Array = plan.seg_ends(w, k); var mid: Vector2 = ((e[0] as Vector2) + (e[1] as Vector2)) / 2
	var p := mid + _inner(w, k) * (float(w.segs[k].t) * Q + 3.5)
	return Vector3(p.x, site.height_at(p.x, p.y), p.y)


# ---------------------------------------------------------------- ox carts with stone from the quarry

func _cart(job: Dictionary, n: int, wait: float) -> void:
	var c := Node3D.new(); var start := Vector3(QUARRY.x, 0, site.H * site.STEP * QUARRY.y); c.position = start; c.visible = false; add_child(c)
	var wood: Material = site._mat("cart_wood", Color(0.45, 0.3, 0.18)); var ox: Material = site._mat("ox", Color(0.42, 0.28, 0.17)); var stone: Material = site._mat("cart_stone", Color(0.72, 0.7, 0.66))
	site._blk(c, Vector3(1.4, 0.3, 2.4), Vector3(0, 0.9, 0), wood)
	for s in [-1, 1]:
		var wh := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.55; cy.bottom_radius = 0.55; cy.height = 0.12; cy.radial_segments = 10; wh.mesh = cy; wh.material_override = wood
		wh.rotation.z = PI / 2; wh.position = Vector3(s * 0.8, 0.55, -0.3); c.add_child(wh)
	site._blk(c, Vector3(0.9, 0.85, 1.8), Vector3(0, 1.2, 3.2), ox); site._blk(c, Vector3(0.45, 0.45, 0.55), Vector3(0, 1.45, 4.3), ox)   # (the ox: no face)
	for q in 4: site._blk(c, Vector3(0.55, 0.4, 0.5), Vector3(-0.3 + (q % 2) * 0.6, 1.25, -0.6 + (q / 2) * 0.8), stone)
	carts.append({"node": c, "job": job, "n": n, "goal": job.pos + Vector3(0, 0, -3), "back": false, "wait": wait})


func _drive(c: Dictionary, dt: float) -> void:
	if c.wait > 0: c.wait -= dt; return
	var n: Node3D = c.node; n.visible = true
	var to: Vector3 = c.goal - n.position; to.y = 0
	if to.length() > 0.6:
		n.position += to.normalized() * minf(to.length(), 9.0 * dt); n.position.y = site.height_at(n.position.x, n.position.z); n.rotation.y = atan2(to.x, to.z); return
	if not c.back:   # unloaded at the pile
		var job: Dictionary = c.job
		job.wall.segs[job.seg].b.stone += int(c.n); job.due -= int(c.n); _show_pile(job)
		for k in n.get_children():
			if k is MeshInstance3D and k.position.y > 1.1: k.queue_free()
		c.back = true; c.goal = Vector3(QUARRY.x, 0, site.H * site.STEP * QUARRY.y)
		for w in site.workers:
			if w.state in ["idle", "home"]: w.state = "pick"
	else: carts.erase(c); n.queue_free()


func _show_pile(job: Dictionary) -> void:   # cut stone stacked by the stretch
	var p: Node3D = job.pile
	for c in p.get_children(): c.queue_free()
	var stone: Material = site._mat("cart_stone", Color(0.72, 0.7, 0.66))
	for k in mini(int(job.wall.segs[job.seg].b.stone), 30): site._blk(p, Vector3(0.55, 0.4, 0.5), Vector3((k % 5) * 0.6 - 1.2, 0.2 + (k / 10) * 0.42, ((k / 5) % 2) * 0.6), stone)


# ---------------------------------------------------------------- the crew: stone from the pile to the wall

func has_work() -> bool:
	return jobs.any(func(j): return j.wall.segs[j.seg].b.state == "building" and int(j.wall.segs[j.seg].b.stone) - int(j.reserved) > 0 and int(j.next) < int(j.units))


func assign(w: Dictionary) -> bool:   # the nearest stretch with stone waiting and sections left
	var best: Dictionary = {}; var bd := INF; var n: Node3D = w.node
	for j in jobs:
		var b: Dictionary = j.wall.segs[j.seg].b
		if b.state != "building" or int(b.stone) - int(j.reserved) <= 0 or int(j.next) >= int(j.units): continue
		var d: float = n.position.distance_to(j.pos)
		if d < bd: bd = d; best = j
	if best.is_empty(): return false
	best.reserved += 1; w.bjob = best; w.bunit = best.next; best.next += 1; w.state = "b_fetch"
	n.get_node("tool").visible = false
	return true


func _unit_pos(job: Dictionary, u: int) -> Vector3:
	var e: Array = plan.seg_ends(job.wall, job.seg); var p: Vector2 = (e[0] as Vector2).lerp(e[1], (u + 0.5) / float(job.units))
	p += _inner(job.wall, job.seg) * (float(job.wall.segs[job.seg].t) * Q / 2 + 0.8)
	return Vector3(p.x, site.height_at(p.x, p.y), p.y)


func work(w: Dictionary, dt: float) -> void:
	var job: Dictionary = w.bjob; var n: Node3D = w.node
	match w.state:
		"b_fetch":
			if site._walk(w, job.pos + Vector3(randf_range(-1, 1), 0, 1.4), dt):
				var b: Dictionary = job.wall.segs[job.seg].b; b.stone -= 1; job.reserved -= 1; _show_pile(job)
				n.get_node("jige").visible = true; w.state = "b_carry"
		"b_carry":
			if site._walk(w, _unit_pos(job, w.bunit), dt): w.state = "b_place"; w.t = 1.2
		"b_place":
			w.t -= dt; n.position.y = site.height_at(n.position.x, n.position.z) + absf(sin(w.t * 9.0)) * 0.1
			if w.t <= 0:
				n.get_node("jige").visible = false; n.get_node("tool").visible = true
				_placed(job)
				w.state = "pick"


func _placed(job: Dictionary) -> void:   # one more section of wall, its bank behind it
	var b: Dictionary = job.wall.segs[job.seg].b
	b.done += 1; dirty = true; site.dirty_save = true
	site._order_done("build")
	if site.earth >= int(B().earth_per_unit): site._take_earth(job.pos, int(B().earth_per_unit))
	elif not told.has("bank"):
		told.bank = true; site.toast("⚠ Not enough earth for the bank behind the wall (내탁): it goes up without it. Dig more to get earth.", true)
		get_tree().create_timer(10.0).timeout.connect(func(): told.erase("bank"))
	if int(b.done) >= int(job.units):
		b.state = "done"; job.t = 0.0
		job.pile.queue_free(); jobs.erase(job)
		if float(b.weak) > 0.25: b.crack_in = 18.0   # (unpacked trench: it settles, and cracks)
		if float(b.weak) > 0.55: b.fall_in = 40.0
		var say := func(): site.box.say([{"who": "십장 · the foreman", "ko": B().done}], "", site.S.gloss, Callable())
		if not site.box.visible: say.call()
		plan.redraw()


func tick(dt: float) -> void:
	for c in carts.duplicate(): _drive(c, dt)
	for w in plan.walls:   # weak foundations: a crack, then maybe the stretch comes down
		for s in w.segs:
			if not s.has("b"): continue
			var b: Dictionary = s.b
			if b.has("crack_in"):
				b.crack_in -= dt
				if b.crack_in <= 0:
					b.erase("crack_in"); b.state = "cracked"; dirty = true; site.dirty_save = true
					site.toast("⚠ Cracked: a stretch built on unpacked trench is sinking. Next time pack (다지기) before building.", true)
					if not site.box.visible: site.box.say([{"who": "십장 · the foreman", "ko": B().cracked}], "", site.S.gloss, Callable())
			if b.has("fall_in"):
				b.fall_in -= dt
				if b.fall_in <= 0:
					b.erase("fall_in"); b.state = "fallen"; dirty = true; site.dirty_save = true
					site.toast("⚠ A stretch of wall collapsed: most of the trench under it was never packed. The money's gone; pack the trench and build it again.", true)
					site.box.say([{"who": "십장 · the foreman", "ko": B().fallen}], "", site.S.gloss, Callable())
	if dirty: dirty = false; _draw()


# ---------------------------------------------------------------- the wall itself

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


func _draw() -> void:   # every built section: stone or brick face, the earth bank behind, merlons on top; cracks; rubble where it fell
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone := Color(0.7, 0.68, 0.63); var brick := Color(0.55, 0.3, 0.22); var earth := Color(0.42, 0.33, 0.22)
	for w in plan.walls:
		for k in plan.seg_count(w):
			var s: Dictionary = w.segs[k]
			if not s.has("b") or int(s.b.done) <= 0: continue
			var units := units_of(w, k); var done := mini(int(s.b.done), units)
			var e: Array = plan.seg_ends(w, k); var a: Vector2 = e[0]; var bb: Vector2 = e[1]
			var inner := _inner(w, k); var h := float(s.h) * HQ; var t := float(s.t) * Q * 0.55   # (the stone wall; the rest of the thickness is the bank)
			var fallen: bool = s.b.state == "fallen"; var cracked: bool = s.b.state == "cracked"
			for u in done:
				var p0 := a.lerp(bb, float(u) / units); var p1 := a.lerp(bb, float(u + 1) / units); var m := (p0 + p1) / 2
				var y0: float = site.height_at(p0.x, p0.y); var y1: float = site.height_at(p1.x, p1.y); var y := minf(y0, y1) - 0.6
				var along := Vector3(p1.x - p0.x, 0, p1.y - p0.y)
				if fallen:   # a heap of stone where it stood
					var hm := Vector3(m.x, site.height_at(m.x, m.y) - 0.2, m.y)
					_lbox(st, hm + Vector3(sin(u * 12.9) * 0.4, 0, cos(u * 7.3) * 0.4), along * 0.8, t * 1.8, h * 0.25, stone.darkened(0.15))
					continue
				var face := m - inner * (float(s.t) * Q / 2 - t / 2)   # (the stone face on the outside edge)
				var col := brick if s.mat == "brick" else stone
				var lean := 0.12 if cracked else 0.0
				var d0 := y0 - y; var d1 := y1 - y   # (the top follows the ground: one continuous wall, not steps)
				if s.mat == "both":
					_lbox(st, Vector3(face.x, y, face.y), along * 1.01, t, d0 + h * 0.55, stone, d1 + h * 0.55)
					var yb := y + 0.0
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
						var gy: float = site.height_at(mid.x, mid.y)
						_lbox(st, Vector3(outer.x, gy + h - lean, outer.y), Vector3(dd.x, 0, dd.y) * gap * 0.62, 0.22, 0.42, brick if s.mat != "stone" else stone.darkened(0.08))
						if s.parapet == "both":
							var inside := mid + inner * (float(s.t) * Q / 2 - 0.12)
							_lbox(st, Vector3(inside.x, gy + h * 0.85, inside.y), Vector3(dd.x, 0, dd.y) * gap * 0.62, 0.22, 0.35, brick if s.mat != "stone" else stone.darkened(0.08))
				if cracked and u % 3 == 1:   # dark cracks down the face
					var cf := face - inner * (t / 2 + 0.02)
					_lbox(st, Vector3(cf.x, y + 0.6, cf.y), Vector3(0.0, 0, 0.0) + along.normalized() * 0.05, 0.03, h * 0.9, Color(0.1, 0.09, 0.08))
	wall_mi.mesh = st.commit()


# ---------------------------------------------------------------- after a load: pick up stretches still being built

func restore() -> void:
	for wi in plan.walls.size():
		var w: Dictionary = plan.walls[wi]
		for k in plan.seg_count(w):
			var s: Dictionary = w.segs[k]
			if not s.has("b"): continue
			if s.b.state == "building":
				var units := units_of(w, k)
				var job := {"wall": w, "seg": k, "units": units, "reserved": 0, "next": int(s.b.done), "due": 0, "t": 0.0}
				job.pos = _pile_pos(w, k); job.pile = Node3D.new(); job.pile.position = job.pos; add_child(job.pile); jobs.append(job); _show_pile(job)
				var still := units - int(s.b.done) - int(s.b.stone)   # (stone that hadn't arrived yet: send the carts again)
				for c in ceili(float(maxi(still, 0)) / float(B().stone_per_cart)): _cart(job, mini(int(B().stone_per_cart), still - c * int(B().stone_per_cart)), c * 3.0); job.due = still
	dirty = true
