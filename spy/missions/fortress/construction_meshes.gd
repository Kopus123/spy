extends Node3D
## Construction's meshes: what's built, drawn. Walls section by section with their earth bank and merlons, cracked or
## fallen; gates with their arched passage, pavilion and doors (the King's two with an urn wall); watchtowers jutting off
## the wall; floodgates with their cofferdam, piers and arches. All in one mesh, redrawn when Construction says something
## changed. It reads Construction's records and sizes and the plan's lines; it changes nothing.

const Construction = preload("res://missions/fortress/construction.gd")
const Ground = preload("res://missions/fortress/ground.gd")
const HQ := Ground.Q            # heights: a quarter of real, like everything else
const V := Ground.Q / 0.6       # (the gates', towers' and floodgates' shapes were drawn at 0.6 of real height: squashed by this to the quarter)
const RED := Color(0.55, 0.17, 0.11)     # painted posts (the gate pavilions' columns)
const TILE := Color(0.27, 0.28, 0.3)     # roof tiles
var con: Construction
var plan: Node3D
var ground: Node3D
var pieces := {}                # "s<stretch id>:<chunk>" or "p<part id>" → its MeshInstance3D: a section placed redraws only its chunk, not the fortress
var mat: StandardMaterial3D
const CHUNK := 32               # sections of a stretch in one piece (a full fortress: some 1,400 sections, so about 50 pieces of wall)


func setup(construction: Construction) -> void:
	con = construction; plan = con.plan; ground = con.ground
	mat = StandardMaterial3D.new(); mat.vertex_color_use_as_albedo = true; mat.roughness = 0.95; mat.cull_mode = BaseMaterial3D.CULL_DISABLED   # (both sides: the faces are wound by hand)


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
		if plan.dist_seg(q, e[0], e[1]) < 3.0: out.append([q, float(con.part_rect(p)[2]) / 2 - 0.15])
	return out


func wall_pieces(w: Dictionary, k: int) -> Array:   # a stretch as the stones it breaks into when it falls: [centre, size, colour, along] (for Effects)
	var s: Dictionary = w.segs[k]; var out: Array = []
	var units := con.units_of(w, k); var done := mini(int(con.built[s.id].done), units)
	var e: Array = plan.seg_ends(w, k); var a: Vector2 = e[0]; var bb: Vector2 = e[1]
	var inner := con.inner_of(w, k); var h := float(s.h) * HQ; var t := float(s.t) * con.Q * 0.55
	var col := Color(0.55, 0.3, 0.22) if s.mat == "brick" else Color(0.7, 0.68, 0.63)
	var step := maxi(1, done / 60)   # (a long stretch: not every section, or there'd be thousands)
	for u in range(0, done, step):
		var p0 := a.lerp(bb, float(u) / units); var p1 := a.lerp(bb, float(u + step) / units); var m := (p0 + p1) / 2
		var face := m - inner * (float(s.t) * con.Q / 2 - t / 2); var y: float = ground.height_at(m.x, m.y) - 0.6
		var along := Vector3(p1.x - p0.x, 0, p1.y - p0.y)
		for lvl in 3:
			out.append([Vector3(face.x, y + 0.6 + (lvl + 0.5) * h / 3.0, face.y), Vector3(t, h / 3.0, along.length()) * randf_range(0.8, 1.0), col.darkened(randf_range(0.0, 0.15)), along])
	return out


func part_pieces(p: Dictionary) -> Array:   # a gate, tower or floodgate as the stones it breaks into
	var rr := con.part_rect(p); var c2: Vector2 = rr[0]; var dir: Vector2 = rr[1]; var L: float = rr[2]; var D: float = rr[3]
	var H: float = (float(con.gate_dims(p).bh) if p.kind == "gate" else (float(p.get("h", 8.0)) * 0.6 + 0.6 if p.kind == "tower" else 1.4 * float(p.size) + 1.5)) * V
	var col := Color(0.55, 0.3, 0.22) if p.get("mat", "stone") == "brick" else Color(0.72, 0.7, 0.65)
	var a3 := Vector3(dir.x, 0, dir.y); var s3 := Vector3(-dir.y, 0, dir.x); var y: float = ground.height_at(c2.x, c2.y)
	var nl := clampi(int(L / 1.2), 2, 8); var nd := 2; var nh := clampi(int(H / 1.0), 2, 6); var out: Array = []
	for i in nl:
		for j in nd:
			for l in nh:
				var c := Vector3(c2.x, y, c2.y) + a3 * ((i + 0.5) / nl - 0.5) * L + s3 * ((j + 0.5) / nd - 0.5) * D + Vector3(0, (l + 0.5) * H / nh, 0)
				out.append([c, Vector3(D / nd, H / nh, L / nl) * randf_range(0.8, 1.0), col.darkened(randf_range(0.0, 0.15)), a3])
	return out


func draw() -> void:   # everything built, from scratch (a load, or the plan changed): one mesh for each CHUNK sections of a stretch, one for each gate, tower and floodgate
	var keep := {}
	for w in plan.walls:
		for k in plan.seg_count(w):
			var s: Dictionary = w.segs[k]
			if not con.built.has(s.id): continue
			for c in ceili(float(mini(int(con.built[s.id].done), con.units_of(w, k))) / CHUNK): keep[_seg_piece(w, k, c)] = true
	for p in plan.parts:
		if con.built.has(p.id): keep[_part_piece(p)] = true
	for key in pieces.keys():   # (what's gone: a record dropped, a stretch redrawn shorter)
		if not keep.has(key): pieces[key].queue_free(); pieces.erase(key)


func redraw_seg(w: Dictionary, k: int, u := -1) -> void:   # one stretch changed: the chunk with section u in it (-1: the whole stretch)
	var s: Dictionary = w.segs[k]
	if not con.built.has(s.id): return
	if u >= 0: _seg_piece(w, k, u / CHUNK); return
	for c in ceili(float(mini(int(con.built[s.id].done), con.units_of(w, k))) / CHUNK): _seg_piece(w, k, c)


func redraw_part(p: Dictionary) -> void:
	if con.built.has(p.id): _part_piece(p)


func _piece(key: String, mesh: ArrayMesh) -> String:   # put this mesh up under key (replacing what was there)
	if not pieces.has(key):
		var mi := MeshInstance3D.new(); mi.material_override = mat; add_child(mi); pieces[key] = mi
	(pieces[key] as MeshInstance3D).mesh = mesh
	return key


func _seg_piece(w: Dictionary, k: int, c: int) -> String:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_draw_sections(st, w, k, c * CHUNK, (c + 1) * CHUNK)
	return _piece("s%d:%d" % [w.segs[k].id, c], st.commit())


func _part_piece(p: Dictionary) -> String:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if p.kind == "gate": _squashed(st, p, _draw_gate)
	elif p.kind == "tower": _squashed(st, p, _draw_tower)
	elif p.kind == "floodgate": _draw_floodgate(st, p)
	elif p.kind == "market": _draw_market(st, p)
	elif p.kind == "shed": _draw_shed(st, p)
	return _piece("p%d" % p.id, st.commit())


func _draw_sections(st: SurfaceTool, w: Dictionary, k: int, u0: int, u1: int) -> void:   # sections u0 to u1 of a stretch, as far as it's built
	var stone := Color(0.7, 0.68, 0.63); var brick := Color(0.55, 0.3, 0.22); var earth := Color(0.42, 0.33, 0.22)
	var s: Dictionary = w.segs[k]
	var units := con.units_of(w, k); var done := mini(int(con.built[s.id].done), units)
	var e: Array = plan.seg_ends(w, k); var a: Vector2 = e[0]; var bb: Vector2 = e[1]
	var inner := con.inner_of(w, k); var h := float(s.h) * HQ; var t := float(s.t) * con.Q * 0.55   # (the stone wall; the rest of the thickness is the bank)
	var fallen: bool = con.built[s.id].state == "fallen"; var cracked: bool = con.built[s.id].state in ["cracked", "damaged", "repairing"]
	var harm := float(con.built[s.id].get("harm", 0.0)); var hit := float(con.built[s.id].get("hit", 0.5))   # (an attack's breach: around where it hit, wider the worse)
	var gaps := _gaps(w, k)
	for u in range(u0, mini(u1, done)):
		var p0 := a.lerp(bb, float(u) / units); var p1 := a.lerp(bb, float(u + 1) / units); var m := (p0 + p1) / 2
		if gaps.any(func(g): return m.distance_to(g[0]) < g[1]): continue   # (a gate goes there)
		var y0: float = ground.height_at(p0.x, p0.y); var y1: float = ground.height_at(p1.x, p1.y); var y := minf(y0, y1) - 0.6
		var along := Vector3(p1.x - p0.x, 0, p1.y - p0.y)
		var broken := harm > 0.0 and absf((u + 0.5) / units - hit) < harm * 0.5
		if fallen or broken:   # a heap of stone where it stood (once its stones have come down), or where an attack broke it
			if fallen and con.falling.has(s.id): continue
			var hm := Vector3(m.x, ground.height_at(m.x, m.y) - 0.2, m.y)
			_lbox(st, hm + Vector3(sin(u * 12.9) * 0.4, 0, cos(u * 7.3) * 0.4), along * 0.8, t * 1.8, h * 0.25, stone.darkened(0.15))
			continue
		var face := m - inner * (float(s.t) * con.Q / 2 - t / 2)   # (the stone face on the outside edge)
		var col := brick if s.mat == "brick" else stone
		var lean := 0.12 if cracked else 0.0
		var d0 := y0 - y; var d1 := y1 - y   # (the top follows the ground: one continuous wall, not steps)
		if s.mat == "both":
			_lbox(st, Vector3(face.x, y, face.y), along * 1.01, t, d0 + h * 0.55, stone, d1 + h * 0.55)
			_lbox_between(st, face, along, t * 0.92, y + d0 + h * 0.55, y + d1 + h * 0.55, h * 0.45 - lean, brick)
		else: _lbox(st, Vector3(face.x, y, face.y), along * 1.01, t, d0 + h - lean, col, d1 + h - lean)
		if u % 2 == 0: _lbox_between(st, face, along * 1.02, t * 1.02, y + d0 + h * 0.33, y + d1 + h * 0.33, 0.05, col.darkened(0.25))   # (a course line)
		var bank := m + inner * (t * 0.5 + 0.05)   # 내탁: the rammed earth bank behind, a little lower than the wall
		_lbox(st, Vector3(bank.x, y, bank.y), along * 1.01, float(s.t) * con.Q * 0.5, d0 + h * 0.85 - lean, earth, d1 + h * 0.85 - lean)
		if s.parapet != "none":
			var gap := float(s.gap) * con.Q; var cnt := maxi(1, floori(p0.distance_to(p1) / gap)); var dd := (p1 - p0).normalized()
			for q in cnt:
				var mid := p0.lerp(p1, (q + 0.5) / cnt)
				var outer := mid - inner * (float(s.t) * con.Q / 2 - 0.12)
				var gy: float = ground.height_at(mid.x, mid.y)
				_lbox(st, Vector3(outer.x, gy + h - lean, outer.y), Vector3(dd.x, 0, dd.y) * gap * 0.62, 0.22, 0.42 * V, brick if s.mat != "stone" else stone.darkened(0.08))
				if s.parapet == "both":
					var inside := mid + inner * (float(s.t) * con.Q / 2 - 0.12)
					_lbox(st, Vector3(inside.x, gy + h * 0.85, inside.y), Vector3(dd.x, 0, dd.y) * gap * 0.62, 0.22, 0.35 * V, brick if s.mat != "stone" else stone.darkened(0.08))
		if cracked and u % 3 == 1:   # dark cracks down the face
			var cf := face - inner * (t / 2 + 0.02)
			_lbox(st, Vector3(cf.x, y + 0.6, cf.y), along.normalized() * 0.05, 0.03, h * 0.9, Color(0.1, 0.09, 0.08))


func _base_y(p: Dictionary) -> float:   # the ground a gate or tower stands on (as its drawing takes it)
	if p.kind == "tower": var c2: Vector2 = con.part_rect(p)[0]; return minf(ground.height_at(c2.x, c2.y), ground.height_at(p.x, p.z))
	return ground.height_at(p.x, p.z)


func _squashed(st: SurfaceTool, p: Dictionary, draw_fn: Callable) -> void:   # a gate or tower drawn as shaped, then its heights brought down by V from the ground it stands on
	var pst := SurfaceTool.new(); pst.begin(Mesh.PRIMITIVE_TRIANGLES)
	draw_fn.call(pst, p)
	var m := pst.commit()
	if m.get_surface_count() == 0: return
	var gy := _base_y(p)
	st.append_from(m, 0, Transform3D(Basis.from_scale(Vector3(1, V, 1)), Vector3(0, gy * (1.0 - V), 0)))


func _draw_gate(st: SurfaceTool, p: Dictionary) -> void:   # the stone base rising course by course round its arched passage, then the pavilion: posts, beams, roof, doors
	var b: Dictionary = con.built[p.id]; var g := con.gate_dims(p); var c2 := Vector2(p.x, p.z); var dir: Vector2 = plan.wall_dir_near(c2)
	var L: float = g.L; var D: float = g.D; var bh: float = g.bh; var aw: float = g.aw; var ah: float = g.ah
	var a3 := Vector3(dir.x, 0, dir.y); var inn := con.inner_at(c2, dir); var out3 := Vector3(-inn.x, 0, -inn.y)
	var stone := Color(0.72, 0.7, 0.65); var gy: float = ground.height_at(p.x, p.z); var y0 := gy - 0.6
	var c := Vector3(p.x, y0, p.z)
	if b.state == "fallen" and con.falling.has(p.id): return
	if b.state == "fallen":   # a heap of dressed stone and broken timber
		for k in 9: _lbox(st, Vector3(p.x, gy - 0.2, p.z) + a3 * (k - 4) * L / 9.0 + out3 * sin(k * 3.7) * 0.6, a3 * L / 8.0, D * 0.7, 0.5 + 0.4 * absf(sin(k * 1.3)), stone.darkened(0.15))
		for k in 4: _lbox(st, Vector3(p.x, gy + 0.4, p.z) + a3 * (k - 1.5) * 0.9, Vector3(0.3, 0, 1).normalized() * 2.2, 0.18, 0.18, RED.darkened(0.3))
		return
	var base := con.gate_base(p)
	var fs := clampf(float(b.done) / base, 0.0, 1.0)
	var lean := 0.15 if b.state in ["cracked", "damaged", "repairing"] else 0.0
	var cur := (bh + 0.6) * fs - lean   # the base so far
	var pier := (L - aw) / 2
	for sg in [-1.0, 1.0]:   # two piers either side of the passage
		var pc: Vector3 = c + a3 * sg * (aw / 2 + pier / 2)
		_lbox(st, pc, a3 * pier, D, cur, stone)
		var y := 1.0
		while y < cur - 0.1:   # course lines
			_lbox(st, pc + Vector3(0, y, 0), a3 * pier * 1.01, D * 1.01, 0.04, stone.darkened(0.22)); y += 0.75
		if b.state in ["cracked", "damaged", "repairing"]: _lbox(st, pc + out3 * (D / 2 + 0.01) + Vector3(0, 0.8, 0), a3 * 0.05, 0.03, cur * 0.8, Color(0.1, 0.09, 0.08))
	var arch_top := ah + 0.6
	if cur > arch_top:   # over the passage: the arch and the stone above it
		_lbox(st, c + Vector3(0, arch_top, 0), a3 * aw, D, cur - arch_top, stone)
		for sg in [-1.0, 1.0]:   # the arch's rounded shoulders
			_lbox(st, c + a3 * sg * (aw / 2 - 0.2) + Vector3(0, arch_top - 0.45, 0), a3 * 0.4, D, 0.45, stone)
			_lbox(st, c + a3 * sg * (aw / 2 - 0.08) + Vector3(0, arch_top - 0.9, 0), a3 * 0.16, D, 0.45, stone)
		_lbox(st, c + out3 * (D / 2) + Vector3(0, arch_top - 0.1, 0), a3 * (aw + 0.3), 0.08, 0.18, stone.darkened(0.25))   # (the arch's ring stones, outside)
	if con.is_big(p) and int(b.done) > base:   # 옹성: the urn wall curving round the front of the gate
		var fo := clampf(float(int(b.done) - base) / maxf(con.gate_stone(p) - base, 1), 0.0, 1.0)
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
	var fw := float(b.wood) / maxf(con.gate_timber(p), 1) if b.stage == "wood" else 0.0
	if not con.unfinished(b): fw = 1.0
	if fw <= 0.0: return
	var floors := 2 if con.is_big(p) else 1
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
	if not con.unfinished(b):   # the doors, swung open against the passage walls
		for sg in [-1.0, 1.0]:
			_lbox(st, c + a3 * sg * (aw / 2 - 0.1) + out3 * (D / 2 - aw / 4 - 0.1) + Vector3(0, 0.6, 0), out3 * (aw / 2), 0.12, ah - 0.1, Color(0.38, 0.22, 0.12))




func _draw_floodgate(st: SurfaceTool, p: Dictionary) -> void:   # the cofferdam (while building); piers and arches across the water, grates, a parapet; a pavilion
	var b: Dictionary = con.built[p.id]; var rr := con.part_rect(p); var c2: Vector2 = rr[0]; var dir: Vector2 = rr[1]; var L: float = rr[2]; var D: float = rr[3]
	var a3 := Vector3(dir.x, 0, dir.y); var sz := float(p.size); var stone := Color(0.72, 0.7, 0.65); var dark := Color(0.08, 0.07, 0.07)
	var sa := con.stream_at(c2); var wy: float = sa[2]
	var bed: float = minf(ground.height_at(c2.x, c2.y), wy - 0.4); var c := Vector3(c2.x, bed - 0.4, c2.y)
	if con.unfinished(b) and not b.get("dam_gone", false):   # the cofferdam: an earth bank across the stream, upstream
		var f := clampf(float(b.get("dam", 0)) / float(con.B().dam_units), 0.0, 1.0)
		var dc: Vector2 = (sa[0] as Vector2) - (sa[1] as Vector2) * con.dam_back(p); var across := Vector3(-(sa[1] as Vector2).y, 0, (sa[1] as Vector2).x)
		if f > 0: _lbox(st, Vector3(dc.x, bed - 0.3, dc.y), across * (6.0 + 2.0 * sz), 1.6, (wy - bed + 0.9 * V) * f + 0.3, Color(0.45, 0.34, 0.22))
	if b.state == "fallen" and con.falling.has(p.id): return
	if b.state == "fallen":
		for k in 7: _lbox(st, Vector3(c2.x, bed, c2.y) + a3 * (k - 3) * L / 7.0, a3 * L / 6.0, D * 0.8, (0.5 + 0.3 * absf(sin(k * 1.9))) * V, stone.darkened(0.15))
		return
	var n := int(p.get("arches", 5.0)); var ow := con.PASSAGE * sz; var pw := 0.55 * sz
	var H := (wy - bed) + (1.4 * sz + 0.4) * V; var arch_h := (wy - bed) + (0.9 * sz + 0.4) * V   # (the deck stands well above the water; the passages open from the bed)
	var fs := clampf(float(b.done) / maxf(con.gate_stone(p), 1), 0.0, 1.0) if b.stage != "dam" else 0.0
	if not con.unfinished(b): fs = 1.0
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
				for sg in [-1.0, 1.0]: _lbox(st, oc + a3 * sg * (ow / 2 - 0.15) + Vector3(0, arch_h - 0.35 * V, 0), a3 * 0.3, D, 0.35 * V, stone)
				_lbox(st, oc + Vector3(0, arch_h, 0), a3 * ow, D, cur - arch_h, stone)
			else:
				_lbox(st, oc + Vector3(0, arch_h, 0), a3 * ow, D, cur - arch_h, stone.darkened(0.05))
				if b.state == "cracked" and b.get("why", "") == "flat": _lbox(st, oc + Vector3(0, arch_h, 0) + Vector3(sa[1].x, 0, sa[1].y) * (D / 2 + 0.02), Vector3(0, 0, 0.0001) + a3 * 0.04, 0.05, cur - arch_h, dark)
			if p.get("grates", "yes") == "yes" and fs >= 1.0:   # iron bars down each passage
				for g in 4: _lbox(st, oc + a3 * ((g + 0.5) / 4.0 - 0.5) * ow * 0.9 - Vector3(sa[1].x, 0, sa[1].y) * (D / 2 - 0.1), a3 * 0.06, 0.06, arch_h - 0.1, Color(0.18, 0.18, 0.2))
	if fs < 1.0: return
	var top := c + Vector3(0, H, 0)
	for sg in [-1.0, 1.0]: _lbox(st, top + Vector3(sa[1].x, 0, sa[1].y) * sg * (D / 2 - 0.12), a3 * L, 0.22, 0.4 * V, stone.darkened(0.05))   # (parapets both sides of the deck)
	var fw := float(b.wood) / maxf(con.gate_timber(p), 1) if b.stage == "wood" else 0.0
	if not con.unfinished(b): fw = 1.0 if con.gate_timber(p) > 0 else 0.0
	if fw <= 0.0: return
	var ph := (1.5 + 0.2 * sz) * V; var lf := minf(L * 0.6, 6.0 * sz); var df := D * 0.7; var acr := Vector3(sa[1].x, 0, sa[1].y)
	var posts := ceili(clampf(fw / 0.45, 0, 1) * 6.0); var k2 := 0
	for sb in [-1.0, 1.0]:
		for i in 3:
			if k2 >= posts: break
			_lbox(st, top + a3 * (i / 2.0 - 0.5) * lf + acr * sb * df / 2, a3 * 0.18, 0.18, ph, RED); k2 += 1
	if fw >= 0.45:
		for sb in [-1.0, 1.0]: _lbox(st, top + acr * sb * df / 2 + Vector3(0, ph - 0.22 * V, 0), a3 * (lf + 0.2), 0.2, 0.24 * V, Color(0.3, 0.42, 0.36))
	if fw >= 0.7: _hip(st, top + Vector3(0, ph, 0), dir, lf + 1.2, df + 1.2, (0.9 + 0.2 * sz) * V, TILE if fw >= 0.9 else Color(0.62, 0.48, 0.3))


func _draw_shed(st: SurfaceTool, p: Dictionary) -> void:   # a workers' shed (막사): posts go up first, then the plank walls, then the thatched roof, as the timber comes
	var b: Dictionary = con.built[p.id]; var rr: Array = con.part_rect(p); var c2: Vector2 = rr[0]; var L: float = rr[2]; var D: float = rr[3]
	var gy: float = ground.height_at(c2.x, c2.y); var a3 := Vector3(1, 0, 0)
	var wood := Color(0.4, 0.26, 0.14); var thatch := Color(0.55, 0.42, 0.2); var sh := 2.2 * HQ
	var f := 1.0 if b.state == "done" else float(b.wood) / maxf(con.gate_timber(p), 1)
	_lbox(st, Vector3(c2.x, gy - 0.25, c2.y), a3 * L, D, 0.28, Color(0.6, 0.52, 0.4))   # (the floor, trodden flat)
	var n := maxi(2, roundi(L / 1.0))
	for i in n + 1:   # posts down both long sides
		if float(i) / (n + 1) * 0.4 >= f: break
		for sg in [-1.0, 1.0]: _lbox(st, Vector3(c2.x - L / 2 + L * i / n, gy, c2.y + sg * D * 0.45), a3 * 0.1, 0.1, sh, wood)
	if f > 0.4:   # the plank walls (a door gap in the front)
		_lbox(st, Vector3(c2.x, gy, c2.y + D * 0.46), a3 * L, 0.05, sh * clampf((f - 0.4) / 0.3, 0.1, 1.0), wood.darkened(0.15))
		_lbox(st, Vector3(c2.x - L * 0.3, gy, c2.y - D * 0.46), a3 * L * 0.4, 0.05, sh * clampf((f - 0.4) / 0.3, 0.1, 1.0), wood.darkened(0.15))
		_lbox(st, Vector3(c2.x + L * 0.3, gy, c2.y - D * 0.46), a3 * L * 0.4, 0.05, sh * clampf((f - 0.4) / 0.3, 0.1, 1.0), wood.darkened(0.15))
	if f > 0.7: _hip(st, Vector3(c2.x, gy + sh, c2.y), Vector2(1, 0), L * 1.06, D * 1.2, 0.9 * HQ * clampf((f - 0.7) / 0.3, 0.2, 1.0), thatch)   # the thatched roof


func _draw_market(st: SurfaceTool, p: Dictionary) -> void:   # the King's market: a trodden square, footing stones, then stall after stall along both sides of its street (posts, plank walls, a thatched roof, an open front)
	var b: Dictionary = con.built[p.id]; var rr: Array = con.part_rect(p); var c2: Vector2 = rr[0]; var L: float = rr[2]; var D: float = rr[3]
	var gy: float = ground.height_at(c2.x, c2.y)
	var a3 := Vector3(1, 0, 0); var s3 := Vector3(0, 0, 1)
	var earth := Color(0.6, 0.52, 0.4); var stone := Color(0.68, 0.66, 0.6); var wood := Color(0.36, 0.22, 0.12); var thatch := Color(0.5, 0.38, 0.16)
	_lbox(st, Vector3(c2.x, gy - 0.3, c2.y), a3 * L, D, 0.34, earth)   # (the square, trodden flat)
	var n := maxi(3, roundi(L / 1.5))   # stalls a row: 6 m frontage real
	var sl := L / n; var sd := D * 0.28; var sh := 2.4 * HQ; var rh := 0.9 * HQ
	var fs := clampf(float(b.done) / maxf(con.gate_stone(p), 1), 0.0, 1.0)
	var fw := 1.0 if b.state == "done" else (float(b.wood) / maxf(con.gate_timber(p), 1) if b.stage == "wood" else 0.0)
	var k := 0
	for sg in [-1.0, 1.0]:   # the two rows, fronts facing the street down the middle
		for i in n:
			var c: Vector3 = Vector3(c2.x - L / 2 + sl * (i + 0.5), gy + 0.04, c2.y) + s3 * float(sg) * (D / 2 - sd / 2 - 0.1)
			var at := float(k) / (2 * n); k += 1
			if at < fs: _lbox(st, c, a3 * sl * 0.92, sd, 0.12, stone)   # its footing stones
			if at >= fw: continue
			for q in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(1, 0, 1)]:   # posts
				_lbox(st, c + Vector3(q.x * sl * 0.42, 0.1, q.z * sd * 0.42), a3 * 0.12, 0.12, sh, wood)
			_lbox(st, c + s3 * sg * sd * 0.44 + Vector3(0, 0.1, 0), a3 * sl * 0.9, 0.06, sh, wood.darkened(0.1))   # the back wall (the front is open, onto the street)
			_hip(st, c + Vector3(0, 0.1 + sh, 0), Vector2(1, 0), sl * 1.02, sd * 1.15, rh, thatch)


func _draw_tower(st: SurfaceTool, p: Dictionary) -> void:   # the body rising off the wall's face, its windows and gun holes; a parapet; posts and a roof on top
	var b: Dictionary = con.built[p.id]; var rr := con.part_rect(p); var c2: Vector2 = rr[0]; var dir: Vector2 = rr[1]; var L: float = rr[2]; var D: float = rr[3]
	var a3 := Vector3(dir.x, 0, dir.y); var out2 := -con.inner_at(Vector2(p.x, p.z), dir); var out3 := Vector3(out2.x, 0, out2.y)
	var col := Color(0.55, 0.3, 0.22) if p.mat == "brick" else Color(0.72, 0.7, 0.65); var dark := Color(0.08, 0.07, 0.07)
	var gy: float = minf(ground.height_at(c2.x, c2.y), ground.height_at(p.x, p.z)); var c := Vector3(c2.x, gy - 0.6, c2.y)
	var H := float(p.get("h", 8.0)) * 0.6 + 0.6; var sz := float(p.size)   # (shaped at 0.6 of real height: _squashed brings it down)
	if b.state == "fallen" and con.falling.has(p.id): return
	if b.state == "fallen":   # a heap of stone
		for k in 7: _lbox(st, Vector3(c2.x, gy - 0.2, c2.y) + a3 * (k - 3) * L / 7.0 + out3 * sin(k * 2.9) * 0.5, a3 * L / 6.0, D * 0.8, 0.5 + 0.4 * absf(sin(k * 1.7)), col.darkened(0.15))
		return
	var fs := clampf(float(b.done) / maxf(con.gate_stone(p), 1), 0.0, 1.0)
	var lean := 0.12 if b.state in ["cracked", "damaged", "repairing"] and b.get("why", "") != "flat" else 0.0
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
	if b.state in ["cracked", "damaged", "repairing"] and b.get("why", "") != "flat": _lbox(st, c + out3 * (D / 2 + 0.02) + Vector3(0, 0.8, 0), a3 * 0.05, 0.03, cur * 0.8, dark)
	if fs < 1.0: return
	var top := c + Vector3(0, H - lean, 0)
	for i in 5:   # the parapet round the top: merlons along the front, solid on the sides
		_lbox(st, top + out3 * (D / 2 - 0.12) + a3 * ((i + 0.5) / 5.0 - 0.5) * L, a3 * L / 5.0 * 0.6, 0.22, 0.42, col.darkened(0.05))
	for sg in [-1.0, 1.0]: _lbox(st, top + a3 * sg * (L / 2 - 0.12), out3 * D, 0.22, 0.42, col.darkened(0.05))
	var fw := float(b.wood) / maxf(con.gate_timber(p), 1) if b.stage == "wood" else 0.0
	if not con.unfinished(b): fw = 1.0 if con.gate_timber(p) > 0 else 0.0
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
