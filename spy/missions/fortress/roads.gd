extends Node3D
## Roads (the user's design): drawn in 설계 like a wall (길 · road), picked with 쌓기 like a stretch, and ordered on their own
## with 닦다. The crew builds them a section at a time: a load of earth from the mounds, rammed flat. Once built, ox carts
## follow the road (the quickest way, road and open ground together) and anyone on it goes faster. A road can't go through
## brush or trees (clear them first), over mud (drain it) or across the stream (bridges are for later).
## It owns the roads (their lines, which sections are ordered and built), what's picked, the cells under built road, and
## how they're drawn. The site hands out its work (assign) and asks it how fast a place is (speed_at) and the way (route).

signal changed                             # something to save
signal picks_changed                       # what's picked changed: the cost line

const Ground = preload("res://missions/fortress/ground.gd")
const Treasury = preload("res://missions/fortress/treasury.gd")
const Q := Ground.Q
const PICK_PX := 26.0
const F := "십장 · the foreman"

var R: Dictionary                          # site.json's roads: width, cost, earth, how much faster
var S: Dictionary                          # site.json (the order's words, the foreman's lines)
var ground: Ground
var stores: Node3D
var crew: Node3D
var treasury: Treasury
var notes: Node
var order_talk: Node
var view: Node3D
var lines: Array = []                      # {id, pts: [Vector2], ordered: [bool], done: [bool], taken: [bool]}: one flag a section
var picked: Array = []                     # road ids picked to build
var cells := {}                            # cell index → true: built road there
var meshes := {}                           # road id → its MeshInstance3D
var next_id := 1
var mat: StandardMaterial3D


func setup(data: Dictionary, site: Dictionary, land: Ground) -> void:
	R = data; S = site; ground = land
	mat = StandardMaterial3D.new(); mat.vertex_color_use_as_albedo = true; mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mat.roughness = 1.0; mat.cull_mode = BaseMaterial3D.CULL_DISABLED; mat.vertex_color_is_srgb = true; mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # (like the land's own colours: lit, the strip read nearly black)


# ---------------------------------------------------------------- the lines and their sections

func sections(r: Dictionary) -> Array:   # [a, b] along the road, a section every unit_m real metres
	var out: Array = []
	for k in r.pts.size() - 1:
		var a: Vector2 = r.pts[k]; var b: Vector2 = r.pts[k + 1]
		var n := maxi(1, ceili(a.distance_to(b) / Q / float(R.unit_m)))
		for j in n: out.append([a.lerp(b, float(j) / n), a.lerp(b, float(j + 1) / n)])
	return out


func add(pts: Array) -> void:   # drawn in 설계
	var n := 0; var r := {"id": next_id, "pts": pts}
	next_id += 1; n = sections(r).size()
	for key in ["ordered", "done", "taken"]:
		var f: Array = []; f.resize(n); f.fill(false); r[key] = f
	lines.append(r); _draw(r); changed.emit()


func hit_px(at: Vector2) -> float:   # how far the finger is from the nearest road, on the screen (INF: none in reach)
	var r := _hit(at)
	if r.is_empty(): return INF
	var bd := INF
	for k in r.pts.size() - 1: bd = minf(bd, at.distance_to(Geometry2D.get_closest_point_to_segment(at, _scr(r.pts[k]), _scr(r.pts[k + 1]))))
	return bd


func _hit(at: Vector2) -> Dictionary:   # the road under the finger (on the screen)
	var best := {}; var bd := PICK_PX
	for r in lines:
		for k in r.pts.size() - 1:
			var a := _scr(r.pts[k]); var b := _scr(r.pts[k + 1])
			var d := at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b))
			if d < bd: bd = d; best = r
	return best


func delete_at(at: Vector2) -> bool:   # (설계's 지우기) a road nobody's started on; true if one was under the finger
	var r := _hit(at)
	if r.is_empty(): return false
	if (r.ordered as Array).has(true): notes.announce("That road's being built (or built): it stays."); return true
	lines.erase(r); picked.erase(r.id)
	if meshes.has(r.id): (meshes[r.id] as Node).queue_free(); meshes.erase(r.id)
	changed.emit(); picks_changed.emit(); return true


func _scr(p: Vector2) -> Vector2:
	return view.cam.unproject_position(Vector3(p.x, ground.height_at(p.x, p.y), p.y))


# ---------------------------------------------------------------- picking and ordering

func toggle_pick(at: Vector2) -> bool:   # (쌓기) a tap on a road: picked / not picked; false if no road there
	var r := _hit(at)
	if r.is_empty(): return false
	if not (r.ordered as Array).has(false): notes.announce("That road is already %s." % ("built" if not (r.done as Array).has(false) else "being built")); return true
	if picked.has(r.id): picked.erase(r.id)
	else: picked.append(r.id)
	_draw(r); picks_changed.emit(); return true


func has_picks() -> bool:
	return not picked.is_empty()


func _left(r: Dictionary) -> Array:   # the sections not ordered yet
	var out: Array = []
	for i in (r.ordered as Array).size():
		if not r.ordered[i]: out.append(i)
	return out


func _metres() -> float:   # real metres picked, not ordered yet
	var m := 0.0
	for r in _picked():
		var ss := sections(r)
		for i in _left(r): m += (ss[i][0] as Vector2).distance_to(ss[i][1]) / Q
	return m


func picked_m() -> int:
	return roundi(_metres())


func picked_cost() -> int:   # (the same sum the order pays)
	return roundi(_metres() * float(R.cost_per_m))


func picks_text() -> String:   # (the cost line)
	return "길 %d m" % picked_m()


func _picked() -> Array:
	return lines.filter(func(r): return picked.has(r.id))


func _blocked(a: Vector2, b: Vector2) -> String:   # why a section can't be built here, or ""
	var stream: Array = ground.D.stream[0]
	for i in range(stream.size() - 1):
		if Geometry2D.segment_intersects_segment(a, b, Vector2(stream[i][0], stream[i][1]), Vector2(stream[i + 1][0], stream[i + 1][1])) != null: return "stream"
	var n := maxi(1, ceili(a.distance_to(b) / (ground.STEP * 0.5)))
	for j in n + 1:
		var q := a.lerp(b, float(j) / n); var c := int(q.y / ground.STEP) * ground.W + int(q.x / ground.STEP)
		if ground.has_plants(c): return "plants"
		if ground.kind_of(c) in ["m", "x"]: return "mud"
	return ""


func order() -> void:   # 닦다, said to the foreman: the picked roads, where the ground lets them
	var J: Dictionary = S.jobs.road
	order_talk.ask(J, J.frame, func(v: Dictionary, said: Array):
		var cost := picked_cost()
		if not v.get("right", false): order_talk.wrong_word(v, cost / 10, said); return
		var why := {}; var go: Array = []; var m := 0.0
		for r in _picked():
			var ss := sections(r)
			for i in _left(r):
				var w := _blocked(ss[i][0], ss[i][1])
				if w != "": why[w] = true; continue
				go.append([r, i]); m += (ss[i][0] as Vector2).distance_to(ss[i][1]) / Q
		if why.has("plants"): notes.announce("Brush or trees stand where the road goes: clear them first (베기).", true)
		if why.has("mud"): notes.announce("The road goes over mud: drain it first (물 빼기).", true)
		if why.has("stream"): notes.announce("A road can't cross the stream: there's no bridge.", true)
		if go.is_empty(): said.append({"who": F, "ko": String(R.no_road) if String(R.no_road) != "" else "[ line to come · none of it can be built yet ]"}); return
		cost = roundi(m * float(R.cost_per_m))
		if not order_talk.can_pay(cost, said): return
		treasury.pay_wages(cost)
		for g in go: g[0].ordered[g[1]] = true
		for r in _picked(): _draw(r)
		picked = []; said.append({"who": F, "ko": S.yes})
		notes.announce("Ordered: %d m of road. Paid %s냥. The crew rams earth from the mounds flat along it." % [roundi(m), Treasury.fmt(cost)])
		crew.wake(); changed.emit(); picks_changed.emit())


# ---------------------------------------------------------------- the work: a load of earth a section

func has_work() -> bool:
	return lines.any(func(r): return range((r.ordered as Array).size()).any(func(i): return r.ordered[i] and not r.done[i] and not r.taken[i]))


func assign(w: Dictionary) -> bool:   # the nearest section ordered and not built: earth from the nearest mound, rammed in
	var at: Vector3 = (w.node as Node3D).position
	var best := {}; var bi := -1; var bd := INF; var mid := Vector2.ZERO
	for r in lines:
		var ss: Array = []
		for i in (r.ordered as Array).size():
			if not r.ordered[i] or r.done[i] or r.taken[i]: continue
			if ss.is_empty(): ss = sections(r)
			var m: Vector2 = (ss[i][0] + ss[i][1]) / 2.0; var d := Vector2(at.x, at.z).distance_to(m)
			if d < bd: bd = d; best = r; bi = i; mid = m
	if best.is_empty(): return false
	best.taken[bi] = true
	var from := at; var mb := INF
	for mo in stores.mounds:
		var d := Vector2(mo.x, mo.z).distance_to(mid)
		if int(mo.amt) > 0 and d < mb: mb = d; from = Vector3(mo.x, 0, mo.z)
	var r0 := best; var i0 := bi
	crew.carry(w, from, Vector3(mid.x, 0, mid.y), func():
		if stores.earth() >= int(R.earth_per_section): stores.take_earth(from, int(R.earth_per_section)),
		func():
			if not lines.has(r0): return
			r0.taken[i0] = false; r0.done[i0] = true; _built(r0); changed.emit())
	return true


func _built(r: Dictionary) -> void:   # a section's done: the cells under it are road now
	_mark(r); _draw(r)
	if not (r.done as Array).has(false): notes.announce("✓ A road is built: %d m. Carts and the crew go faster along it." % roundi(_len(r)))


func _len(r: Dictionary) -> float:
	var m := 0.0
	for k in r.pts.size() - 1: m += (r.pts[k] as Vector2).distance_to(r.pts[k + 1]) / Q
	return m


func _mark(r: Dictionary) -> void:   # the cells under its built sections
	var ss := sections(r); var half: float = float(R.width_m) * Q / 2.0
	for i in ss.size():
		if not r.done[i]: continue
		var a: Vector2 = ss[i][0]; var b: Vector2 = ss[i][1]; var n := maxi(1, ceili(a.distance_to(b) / (ground.STEP * 0.5)))
		for j in n + 1:
			var q := a.lerp(b, float(j) / n)
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					var p := q + Vector2(dx, dz) * half
					cells[int(p.y / ground.STEP) * ground.W + int(p.x / ground.STEP)] = true


func rows() -> Array:   # the work list: each road being built
	var out: Array = []
	for r in lines:
		var o := (r.ordered as Array).count(true); var d := (r.done as Array).count(true)
		if o > d: out.append(["길 · building a road: %d / %d sections" % [d, o], float(d) / maxf(o, 1)])
	return out.map(func(x): return [x[0], x[1], false])


# ---------------------------------------------------------------- going faster on it; the carts' way

func speed_at(p: Vector3, cart := false) -> float:   # how much faster here: on built road, or 1
	if not cells.has(int(p.z / ground.STEP) * ground.W + int(p.x / ground.STEP)): return 1.0
	return float(R.cart_mult) if cart else float(R.walk_mult)


func route(from: Vector3, to: Vector3) -> Array:   # the quickest way for a cart: open ground, or along built road; the points to drive through (to last)
	var nodes: Array = [Vector2(from.x, from.z), Vector2(to.x, to.z)]; var edges := {}   # node → [[node, cost]]
	var key := {}
	var idx := func(p: Vector2) -> int:
		var k := Vector2i(roundi(p.x * 2.0), roundi(p.y * 2.0))
		if key.has(k): return key[k]
		key[k] = nodes.size(); nodes.append(p); return nodes.size() - 1
	var link := func(a: int, b: int, c: float) -> void:
		if not edges.has(a): edges[a] = []
		if not edges.has(b): edges[b] = []
		edges[a].append([b, c]); edges[b].append([a, c])
	var on_road := 0
	for r in lines:
		var ss := sections(r)
		for i in ss.size():
			if not r.done[i]: continue
			var a: int = idx.call(ss[i][0]); var b: int = idx.call(ss[i][1])
			link.call(a, b, (ss[i][0] as Vector2).distance_to(ss[i][1]) / float(R.cart_mult)); on_road += 1
	if on_road == 0: return [to]
	for n in range(2, nodes.size()):   # off the road: from the start to any point of it, from any point to the end
		link.call(0, n, (nodes[0] as Vector2).distance_to(nodes[n])); link.call(n, 1, (nodes[n] as Vector2).distance_to(nodes[1]))
	link.call(0, 1, (nodes[0] as Vector2).distance_to(nodes[1]))
	var dist := {0: 0.0}; var prev := {}; var open := [0]; var done := {}
	while not open.is_empty():
		var u: int = open[0]
		for o in open:
			if float(dist[o]) < float(dist[u]): u = o
		open.erase(u); done[u] = true
		if u == 1: break
		for e in edges.get(u, []):
			var v: int = e[0]; var d := float(dist[u]) + float(e[1])
			if done.has(v) or (dist.has(v) and float(dist[v]) <= d): continue
			dist[v] = d; prev[v] = u
			if not open.has(v): open.append(v)
	var path: Array = []; var at := 1
	while at != 0 and prev.has(at):
		var p: Vector2 = nodes[at]; path.push_front(Vector3(p.x, 0, p.y)); at = prev[at]
	if path.is_empty(): return [to]
	path[path.size() - 1] = to
	return path


# ---------------------------------------------------------------- drawn: rammed earth where it's built, a faint plan where it isn't

func _draw(r: Dictionary) -> void:
	if not meshes.has(r.id):
		var mi := MeshInstance3D.new(); mi.material_override = mat; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(mi); meshes[r.id] = mi
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ss := sections(r); var half: float = maxf(float(R.width_m) * Q, 4.0 * view.m_per_px_out() if view.map_view else 0.0) / 2.0   # (on the map: never thinner than a few pixels)
	for i in ss.size():
		var col := Color(0.78, 0.7, 0.55, 1.0) if r.done[i] else (Color(1, 0.55, 0.1, 0.55) if picked.has(r.id) else (Color(0.85, 0.75, 0.5, 0.5) if r.ordered[i] else Color(0.9, 0.85, 0.65, 0.35)))
		var a: Vector2 = ss[i][0]; var b: Vector2 = ss[i][1]; var d := (b - a).normalized(); var s := Vector2(-d.y, d.x) * half
		var n := maxi(1, ceili(a.distance_to(b) / ground.STEP))
		for j in n:
			var p0 := a.lerp(b, float(j) / n); var p1 := a.lerp(b, float(j + 1) / n)
			var q := [p0 - s, p0 + s, p1 + s, p1 - s]
			var v: Array = q.map(func(x): return Vector3(x.x, ground.height_at(x.x, x.y) + 0.06, x.y))
			st.set_color(col); st.set_normal(Vector3.UP)
			for t in [0, 1, 2, 0, 2, 3]: st.add_vertex(v[t])
	(meshes[r.id] as MeshInstance3D).mesh = st.commit()


func redraw() -> void:   # (the map opened or closed: its width there)
	for r in lines: _draw(r)


# ---------------------------------------------------------------- saving

func to_save() -> Dictionary:
	return {"roads": lines.map(func(r): return {"id": r.id, "pts": (r.pts as Array).map(func(p): return [p.x, p.y]), "ordered": r.ordered, "done": r.done})}


func from_save(sv: Dictionary) -> void:
	for d in sv.get("roads", []):
		var r := {"id": int(d.id), "pts": (d.pts as Array).map(func(p): return Vector2(float(p[0]), float(p[1]))), "ordered": (d.ordered as Array).map(func(x): return bool(x)), "done": (d.done as Array).map(func(x): return bool(x))}
		var t: Array = []; t.resize((r.done as Array).size()); t.fill(false); r.taken = t
		lines.append(r); next_id = maxi(next_id, r.id + 1); _mark(r); _draw(r)
