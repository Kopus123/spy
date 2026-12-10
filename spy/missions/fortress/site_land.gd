extends Node3D
## Hwaseong, the site: the real land at Suwon, a quarter of real size (the user's design: the map comes first).
## 팔달산 on the west, 수원천 running north to south through the middle, mud by the water, rock on the hill,
## brush to clear. No walls yet: the player builds those later. Walk it; the ground under you says what it is.
## The land comes from missions/fortress/hwaseong.json (made by tools/hwaseong_terrain.py).

const Lines = preload("res://core/lines.gd")
var D: Dictionary = Lines.data("hwaseong")
var S: Dictionary = Lines.data("site")          # site prep: the foreman, orders, costs
const TalkBox = preload("res://gui/talk_box.gd")
const SitePlan = preload("res://missions/fortress/site_plan.gd")
const SiteBuild = preload("res://missions/fortress/site_build.gd")
var build: Node3D                           # building the walls: stretches, stone carts, the crew
var plan: Node3D                            # planning the fortress: walls, gates, towers, floodgates
const GROUND := {"f": ["단단한 땅", "firm ground", 1.0], "m": ["진흙", "mud: soft, it sinks walls", 0.45], "r": ["바위", "rock: the hill", 0.7], "b": ["덤불", "brush: needs clearing", 0.6], "d": ["파낸 땅", "dug: the trench, not packed yet", 0.5], "p": ["다진 땅", "packed: ready for the foundation", 0.8], "x": ["물 찬 구덩이", "flooded: dug in mud that was never drained", 0.4]}
var changed := {}                          # cell index → its ground now (cleared brush is firm; dug is d)
var ground_img: Image                      # the land's colours, a pixel a cell: updated as the ground changes
var ground_tex: ImageTexture
var gnoise := FastNoiseLite.new()
var bush_at := {}                          # cell index → [patch, instance] in that patch's bush multimesh
var pine_at := {}                          # cell index → [patch, instance] in its pine (cone + trunk) multimeshes
var mm := {}                               # "bush", "cone", "trunk" → MultiMesh
var painted := {}                          # cell index → "cut" / "dig": marked on the map, not yet ordered
var paint_mm: MultiMesh
var queued := {}                           # cell index → {kind, burn}: ordered, waiting for a worker
var tool := ""                             # "", "cut", "dig", "erase"
var tool_bs := {}
var order_b: Button
var cost_l: Label
var nt: PanelContainer   # (the next-step line's tag)
var log_b: Button
var log_pc: PanelContainer
var log_l: Label
var log_lines: Array = []   # [text, key]: the last notes, newest last
var bar: Control
var res_l: Label
var money := 0
var rice := 0
var timber := 0
var told := {}
var workers: Array = []                    # {node, state: idle / go / work / home, cells, at, t}
var foreman: Node3D
var box: TalkBox
const CAMP := Vector2(0.62, 0.52)          # the work camp, as a fraction of the site (east of the stream)
var painting := false
var map_h := 0.0                           # the map camera's height (pinch to zoom)
var map_at := Vector2.ZERO                 # what it's over (drag to slide)
var pinch_mid := Vector2.ZERO
const BRUSH_PX := 34.0                     # the paint brush's radius on the screen: the same size however far you zoom
var plant_mis: Array = []                  # [MultiMeshInstance3D, its usual far limit]
var sun: DirectionalLight3D
var cut := {}                              # cells whose bush or pine is gone (saved)
var save_path := "user://hwaseong_save.json"
var reloaded := false                      # (tester) a second copy, made only to check the save loads
var dirty_save := false
var reset_b: Button
var speed_b: Button
var save_t := 0.0
var yard: Node3D                           # the timber yard: logs stack up here as they're carried in
var piles: Array = []
var earth := 0                             # 흙: dug out, waiting on the mounds to be rammed back in
var earth_reserved := 0                    # (promised to teams already packing)
var mounds: Array = []                     # {x, z, amt}
var mound_mm: MultiMesh
var mounds_dirty := false
var teams: Array = []
const TOOLS := ["cut", "dig", "pack", "drain", "build", "erase"]
var floods := {}                           # dug-in-mud cell → seconds until the water's in
var flood_mm: MultiMesh
var water_dirty := false
var mud_warned := false                      # packing teams: {cells, members, center, state: forming / ram, t, need, ram}                      # {pos, logs, reserved, node}: logs stacked near the cutting, carried to the yard once it's done
var logs_shown := 0
var fps_l: Label
var next_l: Label
var jobs_box: VBoxContainer                # the work list: one row per order, with how far along it is
var orders: Array = []                     # {kind, total, done, burn, at_done}
var toast_box: VBoxContainer               # short English notes at the top when something happens
var toasts: Array = []                     # [panel, seconds left]
var toast_w := 560.0
var flood_batch := 0                       # cells flooded in the last moment (one note for them all)
var flood_note_t := 0.0
var flood_total := 0
var jobs_t := 0.0
const JOB_EN := {"cut": "베기 · cutting brush & trees", "dig": "파기 · digging the trench", "pack": "다지기 · packing the trench", "drain": "물 빼기 · draining the mud", "build": "쌓기 · building the wall", "gate": "문 · building a gate", "tower": "망루 · building a watchtower", "floodgate": "수문 · building a floodgate"}
var next_t := 0.0
var dirty_tex := false
var paint_dirty := false
const CH := 32                              # cells per side of a land piece
const VC := 32                              # cells per side of a patch of plants
const TRENCH := 1.0                         # how deep the foundation trench goes (game metres; 4 m real)
var chunks := {}                            # Vector2i → MeshInstance3D
var dirty_chunks := {}
var land_mat: StandardMaterial3D
var index_cache := {}
var test := false
var W := 0
var H := 0
var STEP := 2.0
var hts := PackedFloat32Array()
var cam: Camera3D
var player: Node3D
var target := Vector3.ZERO
var yaw := 0.6
var pitch := -0.45
var dist := 26.0
var pressed := false
var press_at := Vector2.ZERO
var dragging := false
var touches := {}
var pinch_from := 0.0
var map_view := false
var dot: MeshInstance3D
var ground_l: Label
var map_b: Button
var ride_b: Button
var rider: Node3D                         # you: the body sits up on the saddle when you ride
var horse: Node3D                         # 말: stays where you got off; called, it trots over
var riding := false
var calling := false
var gait := 0.0
const WALK := 6.0
const GALLOP := 24.0                      # four times walking: the far side in about 20 s
var menu_b: Button
var mats := {}
var F_SONG: Font = load("res://fonts/SongMyung-Regular.ttf")
var F_GOWUN: Font = load("res://fonts/GowunBatang-Regular.ttf")


# ---------------------------------------------------------------- the land

func _mat(k: String, col: Color, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = rough; mats[k] = m; return m


func _sky() -> void:
	var env := WorldEnvironment.new(); var e := Environment.new()
	var sky := Sky.new(); var sm := ProceduralSkyMaterial.new(); sm.sky_top_color = Color(0.38, 0.55, 0.8); sm.sky_horizon_color = Color(0.78, 0.82, 0.86)
	sm.ground_horizon_color = Color(0.55, 0.55, 0.48); sky.sky_material = sm; e.sky = sky; e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.ambient_light_energy = 0.8; e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.fog_enabled = true; e.fog_light_color = Color(0.75, 0.8, 0.85); e.fog_density = 0.0005
	env.environment = e; add_child(env); env.name = "Env"
	sun = DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-48, -35, 0); sun.light_energy = 1.2; sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0; sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS; add_child(sun)   # (shadows only near you: the phone)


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
	if D.ground[i / W][i % W] == "m" and kind_of(i) == "f": return Color(0.46, 0.38, 0.25).lerp(Color(0.42, 0.35, 0.23), n)   # (drained and filled: firm, still a little dark)
	if D.ground[i / W][i % W] == "b" and kind_of(i) == "f": return Color(0.5, 0.44, 0.28).lerp(Color(0.44, 0.4, 0.26), n)   # (cleared: bare, a little darker)
	return _ground_color(kind_of(i), n)


func _recolor(i: int) -> void:
	ground_img.set_pixel(i % W, i / W, _cell_color(i))


func height_at(x: float, z: float) -> float:   # bilinear between the four samples round the point
	var fx := clampf(x / STEP, 0, W - 1.001); var fz := clampf(z / STEP, 0, H - 1.001)
	var c := int(fx); var r := int(fz); var tx := fx - c; var tz := fz - r
	var a := hts[r * W + c]; var b := hts[r * W + c + 1]; var d := hts[(r + 1) * W + c]; var e := hts[(r + 1) * W + c + 1]
	return lerpf(lerpf(a, b, tx), lerpf(d, e, tx), tz)


func _ground_color(k: String, n: float) -> Color:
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
			ground_img.set_pixel(c, r, _cell_color(i) if changed.has(i) else _ground_color(row[c], nimg.get_pixel(c, r).r))
	ground_tex = ImageTexture.create_from_image(ground_img)
	land_mat = StandardMaterial3D.new(); land_mat.albedo_texture = ground_tex; land_mat.roughness = 0.95
	for cz in range(0, ceili(float(H - 1) / CH)):
		for cx in range(0, ceili(float(W - 1) / CH)): _chunk(cx, cz)
	# the land's edge: drop it down to a skirt so it doesn't float
	var sk := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(W * STEP + 400, 1, H * STEP + 400); sk.mesh = bm
	sk.position = Vector3(W * STEP / 2, -4.0, H * STEP / 2); sk.material_override = _mat("far", Color(0.42, 0.46, 0.3)); add_child(sk)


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
	var wm := _mat("water", Color(0.25, 0.42, 0.52, 0.85), 0.15); wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; wm.metallic = 0.1; wm.cull_mode = BaseMaterial3D.CULL_DISABLED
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
				var t := Transform3D(Basis.from_scale(Vector3(s, s * 0.7, s)), Vector3(x, y + 0.3 * s, z))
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
	var sph := SphereMesh.new(); sph.radius = 0.6; sph.height = 1.2; sph.radial_segments = 6; sph.rings = 3
	var bx := SphereMesh.new(); bx.radius = 0.5; bx.height = 0.8; bx.radial_segments = 5; bx.rings = 2
	var cone := CylinderMesh.new(); cone.top_radius = 0.0; cone.bottom_radius = 1.1; cone.height = 3.6; cone.radial_segments = 6; cone.cap_top = false
	var tk := CylinderMesh.new(); tk.top_radius = 0.12; tk.bottom_radius = 0.16; tk.height = 1.0; tk.radial_segments = 4; tk.cap_top = false; tk.cap_bottom = false
	var disc := CylinderMesh.new(); disc.top_radius = 0.7; disc.bottom_radius = 0.7; disc.height = 0.02; disc.radial_segments = 8
	var bm := _mat("bush", Color(0.2, 0.32, 0.14)); var rm := _mat("boulder", Color(0.55, 0.54, 0.5)); var pmat := _mat("pine", Color(0.13, 0.27, 0.16))
	var tm := _mat("trunk", Color(0.4, 0.26, 0.16)); var pm := _mat("puddle", Color(0.3, 0.36, 0.38), 0.1); pm.metallic = 0.2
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
