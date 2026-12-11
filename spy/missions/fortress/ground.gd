extends Node3D
## Ground: the land at Hwaseong, a quarter of real size (missions/fortress/hwaseong.json, made by
## tools/hwaseong_terrain.py). It owns the terrain: the heights, what each cell is now (firm, mud, rock, brush; dug,
## packed, flooded), the land's mesh and colours, the trees, bushes, rocks and puddles, and the stream.
## Others ask it what's where (kind_of, height_at, has_plants) and to change a cell (set_cell) or take a plant away
## (remove_plant); it keeps the land's shape, colour and plants in step by itself.

const Lines = preload("res://core/lines.gd")
const SUNK := ["d", "p", "x"]              # cells whose corners sit down in the trench

var D: Dictionary = Lines.data("hwaseong")   # the terrain data
const GROUND := {"f": ["단단한 땅", "firm ground", 1.0], "m": ["진흙", "mud: soft, it sinks walls", 0.45], "r": ["바위", "rock: the hill", 0.7], "b": ["덤불", "brush: needs clearing", 0.6], "d": ["파낸 땅", "dug: the trench, not packed yet", 0.5], "p": ["다진 땅", "packed: ready for the foundation", 0.8], "x": ["물 찬 구덩이", "flooded: dug in mud that was never drained", 0.4]}
var changed := {}                          # cell index → its ground now (cleared brush is firm; dug is d)
var ground_img: Image                      # the land's colours, a pixel a cell: updated as the ground changes
var ground_tex: ImageTexture
var gnoise := FastNoiseLite.new()
var bush_at := {}                          # cell index → [patch, instance] in that patch's bush multimesh
var pine_at := {}                          # cell index → [patch, instance] in its pine (cone + trunk) multimeshes
var mm := {}                               # "bush", "cone", "trunk" → MultiMesh
var plant_mis: Array = []                  # [MultiMeshInstance3D, its usual far limit]
var cut := {}                              # cells whose bush or pine is gone (saved)
var build_ms := {}                         # how long building the land and the plants took (ms)
var scorched := {}                         # cells burned clear: black until they're dug (saved)
var dirty_tex := false
const CH := 32                              # cells per side of a land piece
const VC := 32                              # cells per side of a patch of plants
const Q := 0.25                            # the land is a quarter of real size, and so is everything on it: people, horses, carts, walls
const TRENCH := 0.5                         # how deep the foundation trench goes (game metres; 2 m real)
var chunks := {}                            # Vector2i → MeshInstance3D
var dirty_chunks := {}
var land_mat: StandardMaterial3D
var index_cache := {}
var W := 0
var H := 0
var STEP := 2.0
var hts := PackedFloat32Array()
var make_mat: Callable                     # (key, colour, roughness) → a material


func setup(material: Callable, saved_changed: Dictionary) -> void:   # the land, built with what was dug last time already dug
	make_mat = material
	W = D.w; H = D.h; STEP = D.step
	hts.resize(W * H)
	for i in W * H: hts[i] = float(D.heights[i]) / 10.0
	for k in saved_changed:
		changed[int(k)] = saved_changed[k]
		if saved_changed[k] in SUNK: _sink_corners(int(k))
	var t0 := Time.get_ticks_usec(); _land(); _stream()
	var t1 := Time.get_ticks_usec(); _plants()
	build_ms = {"land": (t1 - t0) / 1000.0, "plants": (Time.get_ticks_usec() - t1) / 1000.0}   # (for the site's load timings)


func _process(_dt: float) -> void:   # the colours and the pieces of land that changed, redrawn once a frame
	if dirty_tex: ground_tex.update(ground_img); dirty_tex = false
	for ck in dirty_chunks: _chunk(ck.x, ck.y)
	dirty_chunks.clear()


func set_cell(i: int, k: String) -> void:   # a cell becomes k ("" = back to the land as it was): sinks or rises, changes colour
	var was: bool = kind_of(i) in SUNK
	if k == "": changed.erase(i)
	else: changed[i] = k
	var now: bool = kind_of(i) in SUNK
	if now and not was: _sink_corners(i); _mark_chunks(i)
	elif was and not now: _unsink_corners(i)
	_recolor(i); dirty_tex = true


func _mark_chunks(i: int) -> void:   # the pieces of land round this cell get rebuilt
	var r := i / W; var c := i % W
	for dr in [-1, 0, 1]:
		for dc in [-1, 0, 1]:
			var rr: int = r + dr; var cc: int = c + dc
			if rr >= 0 and cc >= 0 and rr < H and cc < W: dirty_chunks[Vector2i(mini(cc / CH, ceili(float(W - 1) / CH) - 1), mini(rr / CH, ceili(float(H - 1) / CH) - 1))] = true


func cells_of(k: String) -> Array:   # every cell that's now k (the flooded pits, say)
	return changed.keys().filter(func(i): return changed[i] == k)


func has_pine(i: int) -> bool:
	return pine_at.has(i)


func has_bush(i: int) -> bool:
	return bush_at.has(i)


func remove_plant(i: int) -> bool:   # cut: the bush shrinks away, the pine tips over and falls; cleared brush becomes firm ground. True if there was a plant
	var had := bush_at.has(i) or pine_at.has(i)
	var gone := Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -50, 0))
	if had: cut[i] = true
	if bush_at.has(i):   # the bush shrinks away
		var b: Array = bush_at[i]; var bm: MultiMesh = mm["bush%s" % b[0]]; var t0: Transform3D = b[2]; bush_at.erase(i)
		create_tween().tween_method(func(f: float): bm.set_instance_transform(b[1], gone if f >= 1.0 else Transform3D(t0.basis.scaled(Vector3.ONE * (1.0 - f)), t0.origin)), 0.0, 1.0, 0.35)
	if pine_at.has(i):   # the pine tips over and falls, then it's gone (the logs are on someone's back)
		var p: Array = pine_at[i]; var cm: MultiMesh = mm["cone%s" % p[0]]; var tm: MultiMesh = mm["trunk%s" % p[0]]; var t0: Transform3D = p[2]; pine_at.erase(i)
		var axis := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
		create_tween().tween_method(func(f: float):
			if f >= 1.0: cm.set_instance_transform(p[1], gone); tm.set_instance_transform(p[1], gone); return
			var rot := Basis(axis, f * f * PI / 2)
			cm.set_instance_transform(p[1], Transform3D(rot * t0.basis, t0.origin + rot * (t0.basis * Vector3(0, 2.6, 0))))
			tm.set_instance_transform(p[1], Transform3D(rot * t0.basis, t0.origin + rot * (t0.basis * Vector3(0, 0.5, 0)))), 0.0, 1.0, 0.8)
	if kind_of(i) == "b": set_cell(i, "f")
	return had


func burn_plant(i: int) -> float:   # burned: the bush or pine burns down where it stands (slowly, under the flames), the ground left black. The plant's height (0: nothing there)
	var size := 0.6 if bush_at.has(i) else (4.5 if pine_at.has(i) else 0.0)
	var gone := Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -50, 0))
	if size > 0: cut[i] = true
	var parts: Array = []   # [multimesh, index, its transform]
	if bush_at.has(i): var b: Array = bush_at[i]; parts.append([mm["bush%s" % b[0]], b[1], b[2]]); bush_at.erase(i)
	if pine_at.has(i): var p: Array = pine_at[i]; parts.append([mm["cone%s" % p[0]], p[1], p[2]]); parts.append([mm["trunk%s" % p[0]], p[1], p[2]]); pine_at.erase(i)
	if not parts.is_empty():
		create_tween().tween_method(func(f: float):
			for q in parts:
				var t0: Transform3D = q[2]
				(q[0] as MultiMesh).set_instance_transform(q[1], gone if f >= 1.0 else Transform3D(t0.basis.scaled(Vector3(1.0 - f * 0.6, 1.0 - f, 1.0 - f * 0.6)), t0.origin)), 0.0, 1.0, 3.5)
	scorched[i] = true
	if kind_of(i) == "b": set_cell(i, "f")
	else: _recolor(i); dirty_tex = true
	return size


func load_cut(cells: Array) -> void:   # a loaded game: the plants that were cut are gone
	var gone := Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -50, 0))
	for k in cells:
		var i := int(k); cut[i] = true
		if bush_at.has(i): mm["bush%s" % bush_at[i][0]].set_instance_transform(bush_at[i][1], gone); bush_at.erase(i)
		if pine_at.has(i):
			var p: Array = pine_at[i]; mm["cone%s" % p[0]].set_instance_transform(p[1], gone); mm["trunk%s" % p[0]].set_instance_transform(p[1], gone); pine_at.erase(i)


func show_all_plants(all: bool) -> void:   # on the map every tree shows, however far
	for p in plant_mis: p[0].visibility_range_end = 0.0 if all else p[1]


func from_save(sv: Dictionary) -> void:   # (what each cell is now was read at setup, before the land was built: here, what was cut and burned)
	load_cut(sv.get("cut", []))
	for k in sv.get("scorched", []): scorched[int(k)] = true; _recolor(int(k))
	dirty_tex = true


func to_save() -> Dictionary:   # (the same fields the save has always had)
	var ch := {}
	for i in changed: ch[str(i)] = changed[i]
	var out := {"changed": ch, "cut": cut.keys()}
	if not scorched.is_empty(): out.scorched = scorched.keys()   # (only when there is some: older saves round-trip unchanged)
	return out


# ---------------------------------------------------------------- the land, its plants, the stream

func kind_at(x: float, z: float) -> String:   # the ground at a point (f, m, r, b, d)
	var c := clampi(int(x / STEP), 0, W - 1); var r := clampi(int(z / STEP), 0, H - 1)
	return kind_of(r * W + c)


func kind_of(i: int) -> String:
	return changed[i] if changed.has(i) else String(D.ground[i / W][i % W])


func _cell_color(i: int) -> Color:
	var n := gnoise.get_noise_2d(i % W, i / W) * 0.5 + 0.5
	if kind_of(i) == "d": return Color(0.2, 0.14, 0.09).lerp(Color(0.26, 0.18, 0.11), n)
	if kind_of(i) == "p": return Color(0.36, 0.27, 0.18).lerp(Color(0.4, 0.31, 0.2), n * 0.4)   # (packed: smooth, lighter)
	if kind_of(i) == "x": return Color(0.17, 0.15, 0.12)
	if scorched.has(i) and not kind_of(i) in ["d", "p", "x"]: return Color(0.12, 0.1, 0.09).lerp(Color(0.2, 0.17, 0.14), n)   # (burned: black ash)
	if D.ground[i / W][i % W] == "m" and kind_of(i) == "f": return Color(0.46, 0.38, 0.25).lerp(Color(0.42, 0.35, 0.23), n)   # (drained and filled: firm, still a little dark)
	if D.ground[i / W][i % W] == "b" and kind_of(i) == "f": return Color(0.5, 0.44, 0.28).lerp(Color(0.44, 0.4, 0.26), n)   # (cleared: bare, a little darker)
	return ground_color(kind_of(i), n)


func _recolor(i: int) -> void:
	ground_img.set_pixel(i % W, i / W, _cell_color(i))


func height_at(x: float, z: float) -> float:   # bilinear between the four samples round the point
	var fx := clampf(x / STEP, 0, W - 1.001); var fz := clampf(z / STEP, 0, H - 1.001)
	var c := int(fx); var r := int(fz); var tx := fx - c; var tz := fz - r
	var a := hts[r * W + c]; var b := hts[r * W + c + 1]; var d := hts[(r + 1) * W + c]; var e := hts[(r + 1) * W + c + 1]
	return lerpf(lerpf(a, b, tx), lerpf(d, e, tx), tz)


func ground_color(k: String, n: float) -> Color:
	match k:
		"m": return Color(0.3, 0.22, 0.15).lerp(Color(0.24, 0.18, 0.12), n)
		"r": return Color(0.45, 0.42, 0.36).lerp(Color(0.37, 0.35, 0.3), n)
		"b": return Color(0.28, 0.36, 0.18).lerp(Color(0.22, 0.31, 0.15), n)
	return Color(0.55, 0.5, 0.33).lerp(Color(0.47, 0.5, 0.3), n)


func _land() -> void:   # the land in 16 × 16-cell pieces, so a dug trench only rebuilds the pieces it touches; colour from a pixel-a-cell picture
	gnoise.seed = 1796; gnoise.frequency = 0.08
	ground_img = Image.create(W, H, false, Image.FORMAT_RGB8)
	var nimg := gnoise.get_image(W, H)   # (all the noise at once: much faster than a call a cell)
	for r in H:
		var row: String = D.ground[r]
		for c in W:
			var i := r * W + c
			ground_img.set_pixel(c, r, _cell_color(i) if changed.has(i) else ground_color(row[c], nimg.get_pixel(c, r).r))
	ground_tex = ImageTexture.create_from_image(ground_img)
	land_mat = StandardMaterial3D.new(); land_mat.albedo_texture = ground_tex; land_mat.roughness = 0.95
	for cz in range(0, ceili(float(H - 1) / CH)):
		for cx in range(0, ceili(float(W - 1) / CH)): _chunk(cx, cz)
	# the land's edge: drop it down to a skirt so it doesn't float
	var sk := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(W * STEP + 400, 1, H * STEP + 400); sk.mesh = bm
	sk.position = Vector3(W * STEP / 2, -4.0, H * STEP / 2); sk.material_override = make_mat.call("far", Color(0.42, 0.46, 0.3)); add_child(sk)


func _chunk(cx: int, cz: int) -> void:   # one piece: its vertices, normals from the heights round each one (so pieces meet without a seam)
	var c0 := cx * CH; var r0 := cz * CH; var c1 := mini(c0 + CH, W - 1); var r1 := mini(r0 + CH, H - 1)
	var nc := c1 - c0 + 1; var nr := r1 - r0 + 1
	var verts := PackedVector3Array(); verts.resize(nc * nr)
	var norms := PackedVector3Array(); norms.resize(nc * nr)
	var uvs := PackedVector2Array(); uvs.resize(nc * nr)
	var k := 0
	for r in range(r0, r1 + 1):
		for c in range(c0, c1 + 1):
			var hl := hts[r * W + maxi(c - 1, 0)]; var hr := hts[r * W + mini(c + 1, W - 1)]
			var hu := hts[maxi(r - 1, 0) * W + c]; var hd := hts[mini(r + 1, H - 1) * W + c]
			norms[k] = Vector3(hl - hr, 2.0 * STEP, hu - hd).normalized()
			uvs[k] = Vector2((c + 0.5) / W, (r + 0.5) / H)
			verts[k] = Vector3(c * STEP, hts[r * W + c], r * STEP); k += 1
	var key := Vector2i(nc, nr)
	if not index_cache.has(key):   # (the triangles are the same for every piece the same size)
		var idx := PackedInt32Array(); idx.resize((nc - 1) * (nr - 1) * 6); var j := 0
		for r in nr - 1:
			for c in nc - 1:
				var i := r * nc + c
				idx[j] = i; idx[j + 1] = i + 1; idx[j + 2] = i + nc; idx[j + 3] = i + 1; idx[j + 4] = i + nc + 1; idx[j + 5] = i + nc; j += 6
		index_cache[key] = idx
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_NORMAL] = norms; arr[Mesh.ARRAY_TEX_UV] = uvs; arr[Mesh.ARRAY_INDEX] = index_cache[key]
	var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var ck := Vector2i(cx, cz)
	if not chunks.has(ck):
		var mi := MeshInstance3D.new(); mi.material_override = land_mat; mi.name = "Land"; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(mi); chunks[ck] = mi
	chunks[ck].mesh = mesh


func _stream() -> void:   # 수원천: a ribbon of water down its bed
	var wm: StandardMaterial3D = make_mat.call("water", Color(0.25, 0.42, 0.52, 0.85), 0.15); wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; wm.metallic = 0.1; wm.cull_mode = BaseMaterial3D.CULL_DISABLED
	wm.render_priority = 1   # (drawn after the see-through marks and plans on the ground: the stream always shows on top of them)
	for line in D.stream:
		if line.size() < 2: continue
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for k in line.size():
			var p := Vector2(line[k][0], line[k][1])
			var q := Vector2(line[mini(k + 1, line.size() - 1)][0], line[mini(k + 1, line.size() - 1)][1])
			var o := Vector2(line[maxi(k - 1, 0)][0], line[maxi(k - 1, 0)][1])
			var dir := (q - o).normalized(); var side := Vector2(-dir.y, dir.x) * 2.6
			var y: float = line[k][2] if line[k].size() > 2 else height_at(p.x, p.y) + 0.45   # (the water level, never rising downstream)
			st.set_normal(Vector3.UP); st.add_vertex(Vector3(p.x + side.x, y, p.y + side.y))
			st.set_normal(Vector3.UP); st.add_vertex(Vector3(p.x - side.x, y, p.y - side.y))
		var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.material_override = wm; mi.name = "Stream"; add_child(mi)


func _multi(mesh: Mesh, mat: Material, xf: Array, far: float, shadow: bool) -> MultiMesh:   # one patch of one kind of plant; not drawn past far
	var m := MultiMesh.new(); m.transform_format = MultiMesh.TRANSFORM_3D; m.mesh = mesh; m.instance_count = xf.size()
	for i in xf.size(): m.set_instance_transform(i, xf[i])
	var mi := MultiMeshInstance3D.new(); mi.multimesh = m; mi.material_override = mat; mi.visibility_range_end = far; mi.visibility_range_end_margin = 10.0
	plant_mis.append([mi, far])
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return m


func _plants() -> void:   # bushes on the brush, pines on the hill, boulders on the rock, puddles in the mud; in 32-cell patches, so far ones aren't drawn
	var rng := RandomNumberGenerator.new(); rng.seed = 1794
	var groups := {}   # patch → {bush, pine, rock, pud: [transforms]}
	for r in H:
		for c in W:
			var k: String = D.ground[r][c]
			var x := c * STEP + rng.randf_range(-0.8, 0.8); var z := r * STEP + rng.randf_range(-0.8, 0.8); var y := height_at(x, z)
			var roll := rng.randf()
			var g := Vector2i(c / VC, r / VC)
			if not groups.has(g): groups[g] = {"bush": [], "pine": [], "rock": [], "pud": []}
			var G: Dictionary = groups[g]
			if k == "b" and roll < 0.35:
				var s := rng.randf_range(0.7, 1.4)
				var t := Transform3D(Basis.from_scale(Vector3(s, s * 0.7, s)), Vector3(x, y + 0.15 * s, z))
				bush_at[r * W + c] = [g, G.bush.size(), t]
				G.bush.append(t)
			elif k == "r" and roll < 0.06:
				var s := rng.randf_range(0.5, 1.3)
				G.rock.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.3, s * 0.7, s)), Vector3(x, y + 0.2 * s, z)))
			elif k == "r" and roll < 0.14 and y > 8.0:
				var s := rng.randf_range(0.8, 1.3)
				var t := Transform3D(Basis.from_scale(Vector3(s, s, s)), Vector3(x, y, z))
				pine_at[r * W + c] = [g, G.pine.size(), t]
				G.pine.append(t)
			elif k == "m" and roll < 0.025:
				var s := rng.randf_range(0.4, 0.9)
				G.pud.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.5, 1, s)), Vector3(x, y + 0.04, z)))
	var sph := SphereMesh.new(); sph.radius = 0.3; sph.height = 0.6; sph.radial_segments = 6; sph.rings = 3   # (a bush: 1–2 m real)
	var bx := SphereMesh.new(); bx.radius = 0.5; bx.height = 0.8; bx.radial_segments = 5; bx.rings = 2
	var cone := CylinderMesh.new(); cone.top_radius = 0.0; cone.bottom_radius = 1.1; cone.height = 3.6; cone.radial_segments = 6; cone.cap_top = false
	var tk := CylinderMesh.new(); tk.top_radius = 0.12; tk.bottom_radius = 0.16; tk.height = 1.0; tk.radial_segments = 4; tk.cap_top = false; tk.cap_bottom = false
	var disc := CylinderMesh.new(); disc.top_radius = 0.7; disc.bottom_radius = 0.7; disc.height = 0.02; disc.radial_segments = 8
	var bm: StandardMaterial3D = make_mat.call("bush", Color(0.2, 0.32, 0.14)); var rm: StandardMaterial3D = make_mat.call("boulder", Color(0.55, 0.54, 0.5)); var pmat: StandardMaterial3D = make_mat.call("pine", Color(0.13, 0.27, 0.16))
	var tm: StandardMaterial3D = make_mat.call("trunk", Color(0.4, 0.26, 0.16)); var pm: StandardMaterial3D = make_mat.call("puddle", Color(0.3, 0.36, 0.38), 0.1); pm.metallic = 0.2
	for g in groups:
		var G: Dictionary = groups[g]
		if not G.bush.is_empty(): mm["bush%s" % g] = _multi(sph, bm, G.bush, 140.0, true)
		if not G.rock.is_empty(): _multi(bx, rm, G.rock, 90.0, false)
		if not G.pine.is_empty():
			var tr: Array = []; var trunk: Array = []
			for t in G.pine: tr.append(Transform3D(t.basis, t.origin + Vector3(0, 2.6, 0))); trunk.append(Transform3D(t.basis, t.origin + Vector3(0, 0.5, 0)))
			mm["cone%s" % g] = _multi(cone, pmat, tr, 400.0, true)   # (the hill's pines show from anywhere)
			mm["trunk%s" % g] = _multi(tk, tm, trunk, 90.0, false)
		if not G.pud.is_empty(): _multi(disc, pm, G.pud, 70.0, false)


func plant_near(i: int) -> bool:   # a bush or pine right next to this cell (digging would leave it hanging over the trench)
	var r := i / W; var c := i % W
	for dr in [-1, 0, 1]:
		for dc in [-1, 0, 1]:
			var rr: int = r + dr; var cc: int = c + dc
			if rr < 0 or cc < 0 or rr >= H or cc >= W: continue
			if bush_at.has(rr * W + cc) or pine_at.has(rr * W + cc): return true
	return false


func has_plants(i: int) -> bool:   # anything to cut: a bush, a pine, or brush ground
	return bush_at.has(i) or pine_at.has(i) or kind_of(i) == "b"


func _unsink_corners(i: int) -> void:   # filled back in: back to how it was (a corner stays down if the cell beside it is still dug)
	for v in [i, i + 1, i + W, i + W + 1]:
		if v >= W * H: continue
		var still := false
		for c in [v, v - 1, v - W, v - W - 1]:
			if c >= 0 and c < W * H and kind_of(c) in ["d", "p", "x"]: still = true
		hts[v] = float(D.heights[v]) / 10.0 - (TRENCH if still else 0.0)
	var r := i / W; var c := i % W
	for dr in [-1, 0, 1]:
		for dc in [-1, 0, 1]:
			var rr: int = r + dr; var cc: int = c + dc
			if rr >= 0 and cc >= 0 and rr < H and cc < W: dirty_chunks[Vector2i(mini(cc / CH, ceili(float(W - 1) / CH) - 1), mini(rr / CH, ceili(float(H - 1) / CH) - 1))] = true


func _sink_corners(i: int) -> void:   # a dug cell: its four corners go down (a trench wall slopes into the cell next to it)
	for v in [i, i + 1, i + W, i + W + 1]:
		if v < W * H: hts[v] = minf(hts[v], float(D.heights[v]) / 10.0 - TRENCH)
