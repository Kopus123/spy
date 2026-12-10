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


func _ready() -> void:
	test = "--hwaseongtest" in OS.get_cmdline_user_args() and not reloaded
	if test or reloaded: save_path = "user://hwaseong_test_save.json"
	if test and FileAccess.file_exists(save_path): DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))   # (each test starts clean)
	W = D.w; H = D.h; STEP = D.step
	var t0 := Time.get_ticks_msec()
	hts.resize(W * H)
	for i in W * H: hts[i] = float(D.heights[i]) / 10.0
	var sv: Dictionary = _read_save()   # (what you'd done last time: the ground first, so the land is built with it)
	for k in sv.get("changed", {}):
		changed[int(k)] = sv.changed[k]
		if sv.changed[k] in ["d", "p", "x"]: _sink(int(k))
	var t1 := Time.get_ticks_msec(); _sky()
	_land(); var t2 := Time.get_ticks_msec()
	_stream()
	_plants(); var t3 := Time.get_ticks_msec()
	_player()
	_hud()
	if test: print("  load: data %d ms, land %d ms, plants %d ms, all %d ms" % [t1 - t0, t2 - t1, t3 - t2, Time.get_ticks_msec() - t0])
	money = S.money; rice = S.rice
	_crew()
	_restore(sv)
	_place_camera()
	if test: _run_test()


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
# ---------------------------------------------------------------- you (the official: black gat, lacquer mask; no faces)

func _player() -> void:
	player = Node3D.new(); add_child(player); rider = Node3D.new(); player.add_child(rider)
	var b := MeshInstance3D.new(); var cap := CapsuleMesh.new(); cap.radius = 0.38; cap.height = 1.5; b.mesh = cap; b.material_override = _mat("robe", Color(0.2, 0.32, 0.6)); b.position = Vector3(0, 0.75, 0); rider.add_child(b)
	_ball(rider, 0.24, Vector3(0, 1.72, 0), _mat("skin", Color(0.86, 0.68, 0.52)))
	var hat := _mat("hat", Color(0.08, 0.08, 0.09))
	var brim := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.9, 0.04, 0.9); brim.mesh = bm; brim.material_override = hat; brim.position = Vector3(0, 1.9, 0); rider.add_child(brim)
	var cr := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.16; cy.bottom_radius = 0.2; cy.height = 0.3; cr.mesh = cy; cr.material_override = hat; cr.position = Vector3(0, 2.06, 0); rider.add_child(cr)
	_ball(rider, 0.25, Vector3(0, 1.7, 0.2), _mat("gold", Color(0.85, 0.66, 0.28), 0.4), Vector3(0.96, 1.12, 0.3))
	_ball(rider, 0.25, Vector3(0, 1.7, 0.225), _mat("lacquer", Color(0.05, 0.05, 0.07), 0.25), Vector3(0.88, 1.04, 0.3))
	var start := Vector3(W * STEP * 0.55, 0, H * STEP * 0.5)   # just east of the stream, mid-site
	player.position = Vector3(start.x, height_at(start.x, start.z), start.z); target = player.position
	dot = MeshInstance3D.new(); var dm := CylinderMesh.new(); dm.top_radius = 0.35; dm.bottom_radius = 0.35; dm.height = 0.04; dot.mesh = dm
	var dmat := StandardMaterial3D.new(); dmat.albedo_color = Color(1, 0.85, 0.3); dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; dot.material_override = dmat
	dot.visible = false; add_child(dot)
	_horse()


func _horse() -> void:   # a bay horse with a red saddle (a plain block of a head: no face)
	horse = Node3D.new(); add_child(horse)
	var coat := _mat("horse", Color(0.42, 0.26, 0.15)); var dark := _mat("mane", Color(0.12, 0.08, 0.06)); var red := _mat("saddle", Color(0.62, 0.17, 0.12))
	_blk(horse, Vector3(0.62, 0.75, 1.8), Vector3(0, 1.25, 0), coat)
	var neck := _blk(horse, Vector3(0.36, 0.95, 0.42), Vector3(0, 1.75, 0.95), coat); neck.rotation.x = 0.55
	_blk(horse, Vector3(0.3, 0.36, 0.72), Vector3(0, 2.12, 1.35), coat)
	var mane := _blk(horse, Vector3(0.1, 0.8, 0.2), Vector3(0, 1.95, 0.78), dark); mane.rotation.x = 0.55
	var tail := _blk(horse, Vector3(0.12, 0.8, 0.14), Vector3(0, 1.15, -1.0), dark); tail.rotation.x = -0.35
	_blk(horse, Vector3(0.7, 0.12, 0.7), Vector3(0, 1.66, -0.05), red)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			var leg := Node3D.new(); leg.position = Vector3(sx * 0.2, 0.95, sz * 0.68); leg.name = "leg"; horse.add_child(leg)
			_blk(leg, Vector3(0.17, 0.95, 0.17), Vector3(0, -0.47, 0), coat)
	var at := player.position + Vector3(2.0, 0, 1.0)
	horse.position = Vector3(at.x, height_at(at.x, at.z), at.z)


func _blk(parent: Node3D, size: Vector3, at: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = size; mi.mesh = b; mi.material_override = m; mi.position = at; parent.add_child(mi); return mi


func _ride() -> void:   # 말 타기: get on (if he's far off, he comes to you first); 내리기: get off, he stays there
	if riding:
		riding = false; rider.position = Vector3.ZERO
		var off := player.global_transform.basis.x * 1.2
		player.position += off; target = player.position
	elif player.position.distance_to(horse.position) < 2.5: _mount()
	else: calling = true
	_ride_text()


func _mount() -> void:
	riding = true; calling = false
	player.position = Vector3(horse.position.x, player.position.y, horse.position.z); target = player.position; player.rotation.y = horse.rotation.y
	rider.position = Vector3(0, 1.3, 0)
	_ride_text()


func _ride_text() -> void:
	ride_b.text = "내리기\nget off" if riding else ("오는 중…\ncoming" if calling else "말 타기\nride")


func _ball(parent: Node3D, r: float, at: Vector3, m: Material, squash := Vector3.ONE) -> void:
	var mi := MeshInstance3D.new(); var s := SphereMesh.new(); s.radius = r; s.height = r * 2; mi.mesh = s; mi.material_override = m
	mi.position = at; mi.scale = squash; parent.add_child(mi)


# ---------------------------------------------------------------- the screen

func _sb(name: String, margin: int, pad := Vector4(14, 8, 14, 8)) -> StyleBoxTexture:
	var st := StyleBoxTexture.new(); st.texture = load("res://ui/" + name)
	st.texture_margin_left = margin; st.texture_margin_right = margin; st.texture_margin_top = margin; st.texture_margin_bottom = margin
	st.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT; st.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	st.content_margin_left = pad.x; st.content_margin_top = pad.y; st.content_margin_right = pad.z; st.content_margin_bottom = pad.w
	return st


func _button(parent: Node, s: String, size: int, sz: Vector2) -> Button:   # the fortress's carved-wood buttons
	var b := Button.new(); b.text = s; b.add_theme_font_size_override("font_size", size); b.size = sz; b.custom_minimum_size = sz
	var name := "btn_%dx%d.png" % [int(sz.x), int(sz.y)]
	var st: StyleBox
	if ResourceLoader.exists("res://ui/" + name):
		var t := StyleBoxTexture.new(); t.texture = load("res://ui/" + name); st = t
	else: st = _sb("btn.png", 16)
	for k in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(k, st)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: b.add_theme_color_override(k, Color(0.953, 0.89, 0.753))
	b.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.03)); b.add_theme_constant_override("outline_size", 3); b.add_theme_font_override("font", F_SONG)
	parent.add_child(b); return b


func _hud() -> void:
	var layer := CanvasLayer.new(); add_child(layer)
	var cl := Control.new(); cl.set_anchors_preset(Control.PRESET_FULL_RECT); cl.mouse_filter = Control.MOUSE_FILTER_IGNORE; layer.add_child(cl)
	var th := Theme.new(); th.default_font = F_GOWUN; cl.theme = th
	var tag := PanelContainer.new(); tag.add_theme_stylebox_override("panel", _sb("tag.png", 10, Vector4(16, 6, 16, 6))); tag.position = Vector2(20, 14); tag.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(tag)
	ground_l = Label.new(); ground_l.add_theme_font_size_override("font_size", 26); ground_l.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); tag.add_child(ground_l)
	var title := PanelContainer.new(); title.add_theme_stylebox_override("panel", _sb("tag.png", 10, Vector4(16, 4, 16, 4))); title.position = Vector2(20, 70); title.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(title)
	var tl := Label.new(); tl.text = "화성 터 · the site at Suwon"; tl.add_theme_font_size_override("font_size", 18); tl.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); title.add_child(tl)
	menu_b = _button(cl, "MENU", 22, Vector2(116, 52)); menu_b.pressed.connect(func(): get_tree().change_scene_to_file("res://gui/menu.tscn"))
	map_b = _button(cl, "지도\nmap", 16, Vector2(116, 52)); map_b.pressed.connect(_toggle_map)
	ride_b = _button(cl, "말 타기\nride", 16, Vector2(116, 52)); ride_b.pressed.connect(_ride)
	log_b = _button(cl, "기록
log", 16, Vector2(116, 52)); log_b.pressed.connect(_show_log)   # the notes so far (at 20× they go by fast)
	log_pc = PanelContainer.new(); log_pc.add_theme_stylebox_override("panel", _sb("tag.png", 10, Vector4(18, 12, 18, 12))); log_pc.visible = false; log_pc.z_index = 30; cl.add_child(log_pc)
	log_l = Label.new(); log_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; log_l.custom_minimum_size.x = 560; log_l.add_theme_font_size_override("font_size", 17); log_l.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); log_pc.add_child(log_l)
	log_pc.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: log_pc.visible = false)
	speed_b = _button(cl, "1×", 22, Vector2(116, 52))   # (while developing: run the site 1×, 10× or 20× as fast)
	speed_b.pressed.connect(func():
		Engine.time_scale = {1.0: 10.0, 10.0: 20.0}.get(Engine.time_scale, 1.0); speed_b.text = "%d×" % int(Engine.time_scale))
	reset_b = _button(cl, "RESET", 20, Vector2(116, 52))   # (while developing: start the site over; tap twice)
	reset_b.pressed.connect(func():
		if reset_b.text == "RESET": reset_b.text = "SURE?\ntap again"; reset_b.add_theme_font_size_override("font_size", 16); get_tree().create_timer(6.0, true, false, true).timeout.connect(func(): if is_instance_valid(reset_b): reset_b.text = "RESET"; reset_b.add_theme_font_size_override("font_size", 20))
		else: reset_game())
	var rt := PanelContainer.new(); rt.add_theme_stylebox_override("panel", _sb("tag.png", 10, Vector4(16, 4, 16, 4))); rt.position = Vector2(20, 112); rt.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(rt)
	nt = PanelContainer.new(); nt.add_theme_stylebox_override("panel", _sb("tag.png", 10, Vector4(16, 4, 16, 4))); nt.position = Vector2(20, 154); nt.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(nt)
	next_l = Label.new(); next_l.add_theme_font_size_override("font_size", 19); next_l.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); nt.add_child(next_l)   # what to do next
	jobs_box = VBoxContainer.new(); jobs_box.position = Vector2(20, 198); jobs_box.add_theme_constant_override("separation", 4); jobs_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(jobs_box)
	toast_box = VBoxContainer.new(); toast_box.add_theme_constant_override("separation", 6); toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; toast_box.z_index = 20; cl.add_child(toast_box)
	res_l = Label.new(); res_l.add_theme_font_size_override("font_size", 22); res_l.add_theme_color_override("font_color", Color(0.56, 0.16, 0.12)); res_l.add_theme_font_override("font", F_SONG); rt.add_child(res_l)
	_prep_bar(cl)
	plan = SitePlan.new(); add_child(plan); plan.setup(self, cl, bar)
	build = SiteBuild.new(); add_child(build); build.setup(self, plan)
	fps_l = Label.new(); fps_l.add_theme_font_size_override("font_size", 20); fps_l.add_theme_color_override("font_color", Color(1, 1, 1))   # (while developing: how fast it runs)
	fps_l.add_theme_color_override("font_outline_color", Color(0, 0, 0)); fps_l.add_theme_constant_override("outline_size", 5); fps_l.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(fps_l)
	box = TalkBox.new(); cl.add_child(box)
	cam = Camera3D.new(); cam.fov = 55; cam.far = 2000; add_child(cam)
	get_viewport().size_changed.connect(_layout); _layout()


func _show_log(keep := false) -> void:   # 기록: the notes so far, newest first; tap it (or 기록 again) to close
	if log_pc.visible and not keep: log_pc.visible = false; return
	var r := get_viewport().get_visible_rect().size
	var lines: Array = log_lines.map(func(x): return "• " + String(x[0])); lines.reverse()
	log_l.text = "기록 · notes so far (newest first)

" + ("
".join(lines) if not lines.is_empty() else "(nothing yet)")
	log_pc.visible = true; log_pc.reset_size(); log_pc.position = Vector2(r.x - 150 - 600, 14)


func _set_next(t: String) -> void:   # the next-step line: wrapped short of the buttons on the right; the work list and notes go under it
	var r := get_viewport().get_visible_rect().size; var maxw := r.x - 20 - 150 - 32
	if next_l.text != t:
		next_l.text = t
		var w := next_l.get_theme_font("font").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
		next_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if w > maxw else TextServer.AUTOWRAP_OFF
		next_l.custom_minimum_size.x = maxw if w > maxw else 0.0
		nt.reset_size()
	var below := nt.position.y + nt.size.y + 8
	jobs_box.position.y = below; toast_box.position.y = below


func _layout() -> void:
	var r := get_viewport().get_visible_rect().size
	fps_l.position = Vector2(r.x - 250, 22)
	toast_box.position = Vector2(470, 198); toast_box.size.x = r.x - 470 - 150   # (under the next-step line, right of the work list, left of the buttons)
	toast_w = toast_box.size.x
	menu_b.position = Vector2(r.x - 130, 10); map_b.position = Vector2(r.x - 130, 72); ride_b.position = Vector2(r.x - 130, 134); reset_b.position = Vector2(r.x - 130, 196); speed_b.position = Vector2(r.x - 130, 258); log_b.position = Vector2(r.x - 130, 320)
	bar.position = Vector2(0, r.y - 120); bar.size = Vector2(r.x, 120)
	var x := maxf(124.0, (r.x - (TOOLS.size() * 124 - 4 + 14 + 150 + 16 + 220)) / 2.0)   # (right of the plan / work switch)
	for k in TOOLS: tool_bs[k].position = Vector2(x, 12); x += 124
	x += 10; cost_l.position = Vector2(x, 10); x += 150 + 16
	order_b.position = Vector2(x, 12)
	if plan != null: plan.layout(r, bar)


func _toggle_map() -> void:   # the whole site from above, and back; on the map you can mark ground to clear
	map_view = not map_view; map_b.text = "돌아가기\nback" if map_view else "지도\nmap"
	if map_view: map_h = _map_top(); map_at = Vector2(W, H) * STEP / 2
	for p in plant_mis: p[0].visibility_range_end = 0.0 if map_view else p[1]   # every tree shows on the map
	sun.shadow_enabled = not map_view
	paint_dirty = true
	if not map_view: tool = ""; _tool_marks()
	bar.visible = map_view and not plan.on
	_place_camera()
	plan.show_bar(map_view); plan.redraw()
	if map_view and not told.has("intro"): told.intro = true; box.say(S.intro, "", S.gloss, Callable())


func _place_camera() -> void:
	if cam == null or player == null: return
	($Env as WorldEnvironment).environment.fog_enabled = not map_view   # (no haze over the map)
	if map_view:   # straight down over map_at, map_h up; the map sits in the space above the tool bar
		var top := _map_top()
		map_h = clampf(map_h, 40.0, top)
		var half := (top - map_h) / top * Vector2(W, H) * STEP / 2   # (zoomed in, you can slide to the edges, not past them)
		var mid := Vector2(W, H) * STEP / 2
		map_at = Vector2(clampf(map_at.x, mid.x - half.x, mid.x + half.x), clampf(map_at.y, mid.y - half.y, mid.y + half.y))
		var down := 60.0 * _m_per_px()   # (half the bar's height: what's at map_at shows in the middle of the open space, not behind the bar)
		cam.position = Vector3(map_at.x, map_h, map_at.y + down + 0.01); cam.look_at(Vector3(map_at.x, 0, map_at.y + down), Vector3(0, 0, -1)); return
	var focus := player.position + Vector3(0, 1.5, 0)
	var off := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.position = focus + off
	cam.position.y = maxf(cam.position.y, height_at(cam.position.x, cam.position.z) + 1.0)   # never under the hill
	cam.look_at(focus, Vector3.UP)


func _map_top() -> float:   # zoomed all the way out: the whole site fits between the top of the screen and the bar
	var vp := get_viewport().get_visible_rect().size
	var mpp := maxf(H * STEP * 1.04 / (vp.y - 120.0), W * STEP * 1.04 / vp.x)
	return mpp * vp.y / (2.0 * tan(deg_to_rad(cam.fov / 2.0)))


func _m_per_px() -> float:   # on the map: how many metres one screen pixel covers
	return 2.0 * map_h * tan(deg_to_rad(cam.fov / 2.0)) / get_viewport().get_visible_rect().size.y


func _zoom(f: float, at := Vector2(-1, -1)) -> void:   # on the map, towards the point under your fingers (or the mouse), not the middle
	if map_view:
		var before: Variant = _flat(at) if at.x >= 0 else null
		map_h *= f; _place_camera()
		if before != null: map_at += (before as Vector2) - (_flat(at) as Vector2)
	else: dist = clampf(dist * f, 8.0, 140.0)
	_place_camera()
	if map_view and plan != null: plan._draw_handles()


func _input(e: InputEvent) -> void:   # fingers counted here, before any button sees them (a finger lifted off a button must still count as lifted)
	if e is InputEventScreenTouch:
		if e.pressed: touches[e.index] = e.position
		else: touches.erase(e.index)


func _unhandled_input(e: InputEvent) -> void:
	if map_view and plan.input(e): return
	if e is InputEventScreenTouch:
		if touches.size() == 2:
			pinch_from = touches.values()[0].distance_to(touches.values()[1]); pinch_mid = (touches.values()[0] + touches.values()[1]) / 2
			painting = false; pressed = false   # (two fingers: zoom and slide, never paint)
	elif e is InputEventScreenDrag and touches.size() == 2:
		touches[e.index] = e.position
		var d: float = touches.values()[0].distance_to(touches.values()[1]); var mid: Vector2 = (touches.values()[0] + touches.values()[1]) / 2
		if pinch_from > 0.0 and d > 0.0: _zoom(pinch_from / d, mid if map_view else Vector2(-1, -1))
		if map_view: map_at -= (mid - pinch_mid) * _m_per_px(); _place_camera()
		pinch_from = d; pinch_mid = mid
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: _zoom(0.9, e.position)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: _zoom(1.1, e.position)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if box.visible: return
			if map_view and tool == "build" and touches.size() < 2:   # building: tap stretches of the plan to pick them
				if e.pressed: build.toggle_pick(e.position)
				return
			if map_view and tool != "" and touches.size() < 2:   # painting: press, drag, let go
				painting = e.pressed
				if e.pressed: _paint_at(e.position)
				return
			if e.pressed: pressed = true; dragging = false; press_at = e.position
			else:
				if pressed and not dragging and touches.size() < 2: _tap(e.position)
				pressed = false
	elif e is InputEventMouseMotion and painting and map_view and tool != "" and tool != "build" and touches.size() < 2:
		_paint_at(e.position)
	elif e is InputEventMouseMotion and pressed and touches.size() < 2:
		if not dragging and e.position.distance_to(press_at) > 12.0: dragging = true
		if not dragging: return
		if map_view: map_at -= e.relative * _m_per_px(); _place_camera()   # one finger on the map (no tool): slide it
		else: yaw -= e.relative.x * 0.006; pitch = clampf(pitch - e.relative.y * 0.004, -1.35, -0.08); _place_camera()


func _flat(at: Vector2) -> Vector2:   # the map point under a spot on the screen (the camera looks straight down)
	var from := cam.project_ray_origin(at); var dir := cam.project_ray_normal(at)
	var p := from + dir * (-from.y / minf(dir.y, -0.001))
	return Vector2(p.x, p.z)


func ground_hit(at: Vector2) -> Variant:   # where a point on the screen meets the land (marching down the ray), or null
	var from := cam.project_ray_origin(at); var dir := cam.project_ray_normal(at)
	var t := 0.0
	while t < 1500.0:
		var p := from + dir * t
		if p.x >= 0 and p.z >= 0 and p.x <= (W - 1) * STEP and p.z <= (H - 1) * STEP and p.y <= height_at(p.x, p.z):
			return Vector3(p.x, height_at(p.x, p.z), p.z)
		t += 0.5 if t < 80 else 2.0
	return null


func _tap(at: Vector2) -> void:   # walk there (from the map: go there and come back down)
	if map_view and plan.on: return   # (planning: a tap picks things, it doesn't take you anywhere)
	var g: Variant = ground_hit(at)
	if g == null: return
	target = g; dot.position = target + Vector3(0, 0.05, 0); dot.visible = true
	if map_view: player.position = target; _toggle_map()


func _process(dt: float) -> void:
	var to := target - player.position; to.y = 0
	var k := kind_at(player.position.x, player.position.z)
	if to.length() > 0.15:
		var step := minf(to.length(), (GALLOP if riding else WALK) * float(GROUND[k][2]) * dt)   # mud, brush and rock slow you down (the horse too)
		player.position += to.normalized() * step; player.rotation.y = atan2(to.x, to.z)
		if to.length() <= step + 0.15: dot.visible = false
		_place_camera()
	player.position.y = height_at(player.position.x, player.position.z)
	var moving := to.length() > 0.15
	if riding:   # he's under you
		horse.position = player.position; horse.rotation.y = player.rotation.y
	elif calling:   # he trots over
		var h := player.position - horse.position; h.y = 0
		if h.length() < 1.6: _mount()
		else:
			horse.position += h.normalized() * minf(h.length(), GALLOP * 0.8 * dt); horse.rotation.y = atan2(h.x, h.z)
			horse.position.y = height_at(horse.position.x, horse.position.z); moving = true
	if moving and (riding or calling): gait += dt * (14.0 if riding else 10.0)
	var swing := sin(gait) * 0.6 if moving and (riding or calling) else 0.0
	var n := 0
	for leg in horse.get_children():
		if leg.name.begins_with("leg"):
			leg.rotation.x = swing * (1 if n in [0, 3] else -1); n += 1
	rider.position.y = (1.3 + absf(sin(gait)) * 0.08) if riding else 0.0
	for w in workers: _work(w, dt)
	_teams(dt)
	build.tick(dt)
	_flood(dt)
	if water_dirty: water_dirty = false; _draw_flood()
	if mounds_dirty: mounds_dirty = false; _draw_mounds()
	if dirty_tex: ground_tex.update(ground_img); dirty_tex = false
	if paint_dirty: paint_dirty = false; _redraw_paint()
	for ck in dirty_chunks: _chunk(ck.x, ck.y)
	dirty_chunks.clear()
	fps_l.text = "FPS %d" % Engine.get_frames_per_second()
	_toasts_tick(dt)
	if flood_batch > 0:
		flood_note_t -= dt
		if flood_note_t <= 0 or floods.is_empty():
			flood_total += flood_batch; flood_batch = 0
			toast("⚠ Flooded: %d cells dug in mud without draining filled with water and caved in. Drain them (물 빼기), then dig again." % flood_total, true, "flood")
	jobs_t -= dt
	if jobs_t <= 0.0: jobs_t = 0.25; _jobs()
	next_t -= dt
	if next_t <= 0.0: next_t = 0.5; _set_next("다음 · next:  " + _next_step())
	save_t += dt
	if save_t > 5.0:   # every few seconds, if anything changed
		save_t = 0.0
		if dirty_save: save_game()
	var waiting := 0
	for p in piles: waiting += int(p.logs)
	for w in workers: waiting += int(w.get("logs", 0))
	res_l.text = "돈 %s냥 · 쌀 %s섬 · 목재 %d · 흙 %d" % [_n(money), _n(rice), timber, earth] + ("  (+%d to haul)" % (waiting * int(S.timber_per_pine)) if waiting > 0 else "")
	ground_l.text = "%s · %s" % [GROUND[k][0], GROUND[k][1]]


# ---------------------------------------------------------------- site prep (the user's design): paint on the map, order in Korean, the crew clears and digs

func _n(v: int) -> String:   # 870000 → 870,000
	var s := str(v); var out := ""
	while s.length() > 3: out = "," + s.substr(s.length() - 3) + out; s = s.substr(0, s.length() - 3)
	return s + out


func _prep_bar(cl: Control) -> void:   # on the map: cut, dig, erase, what it costs, give the order
	bar = Control.new(); bar.visible = false; bar.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(bar)
	var bg := Panel.new(); var st := StyleBoxTexture.new(); st.texture = load("res://ui/dlg_frame.jpg")
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: st.set_texture_margin(side, 40)
	bg.add_theme_stylebox_override("panel", st); bg.set_anchors_preset(Control.PRESET_FULL_RECT); bar.add_child(bg)
	for k in TOOLS:
		var b := _button(bar, {"cut": "베기\ncut", "dig": "파기\ndig", "pack": "다지기\npack", "drain": "물 빼기\ndrain", "build": "쌓기\nbuild", "erase": "지우기\nerase"}[k], 21, Vector2(120, 96))
		b.pressed.connect(func(): tool = "" if tool == k else k; _tool_marks()); tool_bs[k] = b
	cost_l = Label.new(); cost_l.add_theme_font_size_override("font_size", 20); cost_l.add_theme_color_override("font_color", Color(0.96, 0.92, 0.82))
	cost_l.add_theme_color_override("font_outline_color", Color(0, 0, 0)); cost_l.add_theme_constant_override("outline_size", 4); bar.add_child(cost_l)
	order_b = _button(bar, "명령하기\ngive the order", 22, Vector2(220, 96)); order_b.pressed.connect(_order)
	var pm := PlaneMesh.new(); pm.size = Vector2(STEP, STEP)
	paint_mm = MultiMesh.new(); paint_mm.transform_format = MultiMesh.TRANSFORM_3D; paint_mm.use_colors = true; paint_mm.mesh = pm
	var mi := MultiMeshInstance3D.new(); mi.multimesh = paint_mm
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.vertex_color_use_as_albedo = true; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m; add_child(mi)
	_tool_marks()


func _tool_marks() -> void:   # the chosen tool lit; the cost of what's marked
	for k in tool_bs:
		var name := "btn_120x96%s.png" % ("_sel" if k == tool else "")
		var st: StyleBox
		if ResourceLoader.exists("res://ui/" + name): var t := StyleBoxTexture.new(); t.texture = load("res://ui/" + name); st = t
		else: st = _sb("btn_sel.png" if k == tool else "btn.png", 16)
		for s in ["normal", "hover", "pressed", "focus"]: tool_bs[k].add_theme_stylebox_override(s, st)
	_cost_text()


func _cost_text() -> void:
	var n := {"cut": 0, "dig": 0, "pack": 0, "drain": 0}
	for i in painted: n[painted[i]] += 1
	var lines: Array = []
	for k in ["cut", "dig", "pack", "drain"]:
		if n[k] > 0: lines.append("%s %d칸 · %s냥" % [{"cut": "베기", "dig": "파기", "pack": "다지기", "drain": "물 빼기"}[k], n[k], _n(_cost(k))])
	if build != null and build.has_picks(): lines.append("쌓기 %s\n%s냥" % [build.picks_text(), _n(build.picked_cost())])
	cost_l.text = "\n".join(lines) if not lines.is_empty() else "칠한 곳 없음\nnothing marked"
	cost_l.add_theme_font_size_override("font_size", 17)


func _cost(kind: String) -> int:   # wages for what's marked: trees cost more than brush; rock is slow to dig, mud quick
	var c: Dictionary = S.cost; var t := 0
	for i in painted:
		if painted[i] != kind: continue
		if kind == "cut": t += int(c.trees) if pine_at.has(i) else int(c.brush)
		elif kind == "pack": t += int(c.pack)
		elif kind == "drain": t += int(c.drain)
		else: t += int({"r": c.dig_rock, "m": c.dig_mud}.get(kind_of(i), c.dig))
	return t


func _plant_near(i: int) -> bool:   # a bush or pine right next to this cell (digging would leave it hanging over the trench)
	var r := i / W; var c := i % W
	for dr in [-1, 0, 1]:
		for dc in [-1, 0, 1]:
			var rr: int = r + dr; var cc: int = c + dc
			if rr < 0 or cc < 0 or rr >= H or cc >= W: continue
			if bush_at.has(rr * W + cc) or pine_at.has(rr * W + cc): return true
	return false


func has_plants(i: int) -> bool:   # anything to cut: a bush, a pine, or brush ground
	return bush_at.has(i) or pine_at.has(i) or kind_of(i) == "b"


func _paint_at(at: Vector2) -> void:   # a round brush, the same size on the screen at any zoom (cut: only where something grows; dig: only bare ground)
	var g: Variant = ground_hit(at)
	if g == null: return
	var c0 := int(g.x / STEP); var r0 := int(g.z / STEP); var R := maxi(0, roundi(BRUSH_PX * _m_per_px() / STEP))
	var refused := false; var mud_marked := false; var flood_refused := false
	for dr in range(-R, R + 1):
		for dc in range(-R, R + 1):
			if dr * dr + dc * dc > R * R + 1: continue
			var r := r0 + dr; var c := c0 + dc
			if r < 0 or c < 0 or r >= H or c >= W: continue
			var i := r * W + c
			if queued.has(i): continue
			match tool:
				"erase": painted.erase(i)
				"cut": if has_plants(i): painted[i] = "cut"
				"dig":
					if has_plants(i) or _plant_near(i): refused = true
					elif not kind_of(i) in ["d", "p", "x"]:
						painted[i] = "dig"
						if kind_of(i) == "m": mud_marked = true
				"pack":
					if kind_of(i) == "d": painted[i] = "pack"
					elif kind_of(i) == "x": flood_refused = true
					elif kind_of(i) != "p": refused = true
				"drain":
					if kind_of(i) in ["m", "x"]: painted[i] = "drain"
					else: refused = true
	if mud_marked and not mud_warned:   # the warning: digging in mud floods (you can still do it)
		mud_warned = true; painting = false
		box.say([{"who": "십장 · the foreman", "ko": S.mud_warn}], "", S.gloss, Callable())
		toast("⚠ That's mud: dug without draining it floods and caves in. Drain it first (물 빼기), or dig anyway.", true, "mud")
	if flood_refused:
		toast("Flooded pits can't be packed: drain them first (물 빼기).", true, "no_pack_flood")
		if not told.has("no_pack_flood"):
			told.no_pack_flood = true; painting = false
			box.say([{"who": "십장 · the foreman", "ko": S.no_pack_flood}], "", S.gloss, Callable())
	var why: String = {"dig": "need_cut", "pack": "need_dig", "drain": "need_mud"}.get(tool, "need_cut")
	if refused: toast({"need_cut": "Can't dig there yet: trees or brush in the way. Cut it first (베기).", "need_dig": "Packing (다지기) only works on ground that's been dug: some of that wasn't marked.", "need_mud": "Draining (물 빼기) only works on mud or flooded pits: some of that wasn't marked."}[why], true, why)
	if refused and not told.has(why):
		told[why] = true; painting = false
		box.say([{"who": "십장 · the foreman", "ko": S[why]}], "", S.gloss, Callable())
	paint_dirty = true   # (redrawn once a frame, not on every finger move)


func _redraw_paint() -> void:   # marked cells tinted on the ground: amber to cut, blue to dig, faint once ordered
	var cells: Array = painted.keys() + (queued.keys() if map_view else [])   # (ordered ground is tinted only on the map: on the ground you watch the work)
	paint_mm.instance_count = cells.size()
	for k in cells.size():
		var i: int = cells[k]; var x := (i % W) * STEP + STEP / 2; var z := (i / W) * STEP + STEP / 2
		paint_mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, Vector3(x, height_at(x, z) + 0.25, z)))
		var kind: String = painted[i] if painted.has(i) else queued[i].kind
		var col: Color = {"cut": Color(1, 0.62, 0.15), "dig": Color(0.25, 0.55, 1), "pack": Color(0.85, 0.3, 0.9), "drain": Color(0.2, 0.9, 0.85)}[kind]
		col.a = 0.55 if painted.has(i) else 0.12   # (ordered: just a hint, so you can watch the work)
		paint_mm.set_instance_color(k, col)
	_cost_text()


func _order() -> void:   # what's marked, said to the foreman: the verb, then the ending
	if box.double_tap(): return   # (a fast second tap on 다음 that landed here as the box closed)
	if tool == "build" or (painted.is_empty() and build.has_picks()): build.order(); return
	var kind := tool if tool in ["cut", "dig", "pack", "drain"] else ""
	if kind == "" or not painted.values().has(kind):
		kind = ""
		for k in ["cut", "dig", "pack", "drain"]:
			if kind == "" and painted.values().has(k): kind = k
	if kind == "":   # nothing marked: say so, don't just sit there
		box.say([{"who": "십장 · the foreman", "ko": S.nothing_marked}], "", S.gloss, Callable()); return
	var j: Dictionary = S.jobs[kind]
	var frame: String = j.frame if kind != "cut" else (j.frame_trees if painted.keys().any(func(i): return painted[i] == "cut" and pine_at.has(i)) else j.frame_brush)
	var verbs: Array = [j.right.duplicate()]; verbs[0].right = true
	for w in j.wrong: verbs.append(w)
	verbs.shuffle()
	box.choose("나 · you", frame, S.ask_verb, verbs.map(func(v): return [v.stem + "\n" + v.en, v]), S.gloss, func(v: Dictionary):
		var forms := [0, 1, 2]; forms.shuffle()
		box.choose("나 · you", frame.replace("___", "___  (" + v.en + ")"), S.ask_ending, forms.map(func(f): return [v.forms[f] + "\n" + S.endings_en[f], f]), S.gloss, func(f: int): _give(kind, frame, v, f)))


func _give(kind: String, frame: String, v: Dictionary, f: int) -> void:   # you call it out; how it lands
	dirty_save = true
	var said := frame.replace("___", v.forms[f]) + "!"
	var lines: Array = [{"who": "나 · you", "ko": said}]
	var cost := _cost(kind); var F := "십장 · the foreman"
	if f != 0:   # -세요 / -십시오 to workers: they don't know what to do with it
		money -= int(S.confused_cost); lines.append({"who": F, "ko": S.confused})
		toast("They didn't follow: %s is too polite for workers (use -아라/-어라). −%d냥, nothing done." % [v.forms[f], int(S.confused_cost)], true)
	elif cost > money:
		lines.append({"who": F, "ko": S.broke}); toast("Not enough money: that costs %s냥, you have %s냥." % [_n(cost), _n(money)], true)
	elif kind == "drain" and (v.get("right", false)) and earth < painted.values().count("drain") * int(S.earth_per_drain):   # filling takes earth from the mounds
		lines.append({"who": F, "ko": S.no_earth}); toast("Not enough earth to fill the mud (needs %d 흙, you have %d). Dig somewhere dry first." % [painted.values().count("drain") * int(S.earth_per_drain), earth], true)
	elif v.get("right", false) or v.get("kind", "") == "burn":
		money -= cost
		lines.append({"who": F, "ko": S.yes})
		var ordered: Array = painted.keys().filter(func(i): return painted[i] == kind)
		if kind == "cut" and v.get("kind", "") != "burn" and ordered.any(func(i): return pine_at.has(i)):
			_new_pile(_pile_spot(ordered.filter(func(i): return pine_at.has(i))))
		for i in ordered: queued[i] = {"kind": kind, "burn": v.get("kind", "") == "burn"}; painted.erase(i)
		orders.append({"kind": kind, "total": ordered.size(), "done": 0, "burn": v.get("kind", "") == "burn", "at_done": 0})
		if v.get("kind", "") == "burn": toast("태우다 = burn: they'll burn it. It gets cleared, but you get no timber. Paid %s냥." % _n(cost), true)
		else: toast("Ordered: %s, %d cells. Paid %s냥 in wages." % [String(JOB_EN[kind]).split(" · ")[1], ordered.size(), _n(cost)])
		for w in workers:
			if w.state == "idle": w.state = "pick"
		if v.get("kind", "") == "burn": told["burn_pending"] = true
		mud_warned = false   # (a new dig in mud gets the warning again)
	else:   # the wrong job, done properly: the wages are gone
		money -= cost; lines.append({"who": F, "ko": v.says})   # (no "yes sir, right away" first: he's reporting what they did)
		toast("Wrong word: %s means \"%s\", so that's what they did. −%s냥 wasted%s. Mark it again to have it done right." % [v.stem, v.en, _n(cost), "; the trench is filled back in" if v.get("kind", "") == "fill" else ""], true)
		for i in painted.keys():
			if painted[i] != kind: continue
			painted.erase(i)
			if v.get("kind", "") == "fill" and earth >= int(S.earth_per_dig):   # 메우다: the trench filled back in with its own earth
				_take_earth(Vector3((i % W) * STEP, 0, (i / W) * STEP), int(S.earth_per_dig)); _unsink(i); _recolor(i); dirty_tex = true
	_redraw_paint()
	box.say(lines, "", S.gloss, Callable())


func _person(robe: Color, mask: String) -> Node3D:   # a worker (a rag over the face) or the foreman (a carved wooden mask): no faces
	var p := Node3D.new()
	var b := MeshInstance3D.new(); var cap := CapsuleMesh.new(); cap.radius = 0.36; cap.height = 1.45; b.mesh = cap; b.material_override = _mat("r%s" % robe.to_html(), robe); b.position = Vector3(0, 0.72, 0); p.add_child(b)
	_ball(p, 0.23, Vector3(0, 1.66, 0), mats.skin)
	var band := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.5, 0.08, 0.5); band.mesh = bm; band.material_override = _mat("band", Color(0.86, 0.82, 0.72)); band.position = Vector3(0, 1.86, 0); p.add_child(band)
	var face := MeshInstance3D.new(); var fm := BoxMesh.new(); fm.size = Vector3(0.48, 0.5, 0.05); face.mesh = fm; face.position = Vector3(0, 1.62, 0.24); p.add_child(face)
	face.material_override = _mat("rag", Color(0.74, 0.68, 0.56)) if mask == "rag" else _mat("mask_wood", Color(0.55, 0.37, 0.2))
	if mask != "rag": return p
	var hand := Node3D.new(); hand.position = Vector3(0.36, 1.05, 0.12); hand.name = "tool"; p.add_child(hand)   # swings from the shoulder
	var wood := _mat("handle", Color(0.5, 0.36, 0.2)); var iron := _mat("iron", Color(0.3, 0.3, 0.32), 0.5)
	var axe := Node3D.new(); axe.name = "axe"; hand.add_child(axe)   # 도끼: a long handle, an iron head
	_blk(axe, Vector3(0.06, 0.95, 0.06), Vector3(0, 0.1, 0.2), wood).rotation.x = 1.0
	_blk(axe, Vector3(0.05, 0.16, 0.24), Vector3(0, 0.38, 0.58), iron)
	var spade := Node3D.new(); spade.name = "spade"; spade.visible = false; hand.add_child(spade)   # 삽: a handle and a flat iron blade
	_blk(spade, Vector3(0.06, 1.0, 0.06), Vector3(0, -0.1, 0.25), wood).rotation.x = 0.7
	_blk(spade, Vector3(0.24, 0.3, 0.03), Vector3(0, -0.45, 0.55), iron).rotation.x = 0.7
	var jige := Node3D.new(); jige.name = "jige"; jige.visible = false; jige.position = Vector3(0, 0.95, -0.36); p.add_child(jige)   # 지게: the A-frame carrier on the back
	for sx in [-1, 1]: _blk(jige, Vector3(0.06, 1.4, 0.06), Vector3(sx * 0.2, 0, 0), wood).rotation.z = -sx * 0.1
	for y in [-0.3, 0.2]: _blk(jige, Vector3(0.42, 0.05, 0.05), Vector3(0, y, 0), wood)
	var logm := _mat("log", Color(0.52, 0.36, 0.22))
	for k in 3:
		var lg := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.1; cy.bottom_radius = 0.1; cy.height = 1.4; cy.radial_segments = 6; lg.mesh = cy
		lg.material_override = logm; lg.rotation.z = PI / 2; lg.position = Vector3(0, 0.05 + k * 0.17, -0.14 - (k % 2) * 0.1); jige.add_child(lg)
	return p


func _crew() -> void:   # eight workers and their foreman at the camp, east of the stream; the timber yard beside it
	var camp := Vector3(W * STEP * CAMP.x, 0, H * STEP * CAMP.y)
	var spot := camp + Vector3(16, 0, 4); var best := spot; var bd := INF   # the nearest firm, flat ground east of the camp (not the mud by the stream)
	for r in range(int(spot.z / STEP) - 12, int(spot.z / STEP) + 12):
		for c in range(int(spot.x / STEP) - 12, int(spot.x / STEP) + 12):
			var ok := true
			for dr in range(-3, 4):
				for dc in range(-4, 5):
					if r + dr < 0 or c + dc < 0 or r + dr >= H or c + dc >= W or D.ground[r + dr][c + dc] != "f": ok = false
			var p := Vector3(c * STEP, 0, r * STEP)
			if ok and p.distance_to(spot) < bd: bd = p.distance_to(spot); best = p
	yard = Node3D.new(); yard.position = best; yard.position.y = height_at(best.x, best.z); add_child(yard)
	var wood := _mat("yard_post", Color(0.4, 0.27, 0.16))
	for sx in [-1, 1]:
		for sz in [-1, 1]: _blk(yard, Vector3(0.12, 1.2, 0.12), Vector3(sx * 3.2, 0.6, sz * 2.2), wood)   # four posts and a rope: the yard
	for k in 2:
		_blk(yard, Vector3(6.4, 0.04, 0.04), Vector3(0, 1.0, (k * 2 - 1) * 2.2), _mat("rope", Color(0.85, 0.75, 0.5)))
		_blk(yard, Vector3(0.04, 0.04, 4.4), Vector3((k * 2 - 1) * 3.2, 1.0, 0), mats.rope)
	foreman = _person(Color(0.4, 0.33, 0.24), "wood"); foreman.position = camp + Vector3(-2, 0, -2); foreman.position.y = height_at(foreman.position.x, foreman.position.z); add_child(foreman)
	for k in 8:
		var n := _person(Color(0.8, 0.76, 0.66), "rag"); var at := camp + Vector3((k % 4) * 1.4, 0, (k / 4) * 1.4)
		n.position = Vector3(at.x, height_at(at.x, at.z), at.z); add_child(n)
		workers.append({"node": n, "state": "idle", "cells": [], "t": 0.0, "home": n.position})


func _walk(w: Dictionary, goal: Vector3, dt: float) -> bool:   # a step towards goal; true once there
	var n: Node3D = w.node
	var to := goal - n.position; to.y = 0
	if to.length() < 0.5: return true
	n.position += to.normalized() * minf(to.length(), 12.0 * dt); n.rotation.y = atan2(to.x, to.z)
	n.position.y = height_at(n.position.x, n.position.z) + absf(sin(Time.get_ticks_msec() * 0.012 + n.get_instance_id())) * 0.06
	return false


func _work(w: Dictionary, dt: float) -> void:   # the crew: work the nearest ordered patch; logs go on the pile at the foot of the work, and to the yard once the cutting's done
	var n: Node3D = w.node
	if String(w.state).begins_with("b_"): build.work(w, dt); return   # (carrying stone for the walls)
	match w.state:
		"pick":
			if queued.is_empty():   # nothing left to cut or dig: carry what's piled up to the yard, build the walls, then home
				var p := _pile_to_fetch(n.position)
				if p.is_empty():
					if build.assign(w): return
					w.state = "home"; return
				var take := mini(3, int(p.logs) - int(p.reserved)); p.reserved += take; w.fetch = take; w.pile = p; w.state = "fetch"; return
			var best := -1; var bd := INF
			for i in queued:
				if queued[i].get("taken", false): continue
				var d := Vector2((i % W) * STEP - n.position.x, (i / W) * STEP - n.position.z).length_squared()
				if d < bd: bd = d; best = i
			if best < 0:   # nothing left to start: help a packing team that's short a pair of hands, or go home
				for t in teams:
					if t.state == "forming" and t.members.size() < _team_size(): t.members.append(w); w.team = t; w.state = "team_go"; _hands(w, false); return
				w.state = "home"; return
			if queued[best].kind == "pack": _join_team(w, best); return
			w.cells = []
			for dr in range(-1, 2):
				for dc in range(-1, 2):
					var i := best + dr * W + dc
					if queued.has(i) and not queued[i].get("taken", false) and queued[i].kind == queued[best].kind and absi((i % W) - (best % W)) <= 1:
						queued[i].taken = true; w.cells.append(i)
			w.state = "go"
		"go":
			if _walk(w, Vector3((w.cells[0] % W) * STEP + STEP / 2, 0, (w.cells[0] / W) * STEP + STEP / 2), dt):
				w.state = "work"; w.t = 0.9 if queued[w.cells[0]].kind == "cut" else 1.3
				var cut_job: bool = queued[w.cells[0]].kind == "cut"
				n.get_node("tool/axe").visible = cut_job; n.get_node("tool/spade").visible = not cut_job
		"work":
			w.t -= dt
			var tl: Node3D = n.get_node("tool"); tl.rotation.x = sin(w.t * 14.0) * 0.8   # chopping / digging
			if w.t <= 0:
				tl.rotation.x = 0
				var logs := 0
				for i in w.cells:
					if pine_at.has(i) and queued.has(i) and not queued[i].burn: logs += 1
					_apply(i)
				w.cells = []; w.state = "pick"
				if logs > 0:   # the trunks go on the 지게, a short walk down to this job's pile
					w.logs = logs; n.get_node("jige").visible = true; w.pile = _nearest_pile(n.position); w.state = "stack"
		"stack":
			var p: Dictionary = w.pile
			if _walk(w, p.pos + Vector3(randf_range(-1, 1), 0, 1.6), dt):
				p.logs += int(w.logs); w.logs = 0; n.get_node("jige").visible = false; _show_pile(p); dirty_save = true; w.state = "pick"
		"fetch":   # to a pile, load up
			var p: Dictionary = w.pile
			if _walk(w, p.pos + Vector3(randf_range(-1, 1), 0, 1.6), dt):
				p.logs -= int(w.fetch); p.reserved -= int(w.fetch); w.logs = w.fetch; w.fetch = 0; n.get_node("jige").visible = true; _show_pile(p); w.state = "haul"
		"haul":   # loaded: to the yard
			if _walk(w, yard.position + Vector3(randf_range(-2, 2), 0, 2.6), dt):
				_deliver(int(w.logs)); w.logs = 0; n.get_node("jige").visible = false; w.state = "pick"
				_drop_empty_piles()
				if piles.is_empty() and not workers.any(func(x): return int(x.get("logs", 0)) > 0): toast("✓ All the logs are in the yard: timber %d." % timber)
		"team_go":   # to their place round the 달구
			var t: Dictionary = w.team
			var k: int = t.members.find(w)
			var spot: Vector3 = t.center + Vector3(cos(k * TAU / 4) * 1.0, 0, sin(k * TAU / 4) * 1.0)
			if _walk(w, spot, dt): w.state = "team"; n.look_at(Vector3(t.center.x, n.position.y, t.center.z), Vector3.UP); n.rotate_y(PI)
		"team": pass   # (the team does the work together: _teams)
		"home":
			if queued.keys().any(func(i): return not queued[i].get("taken", false)) or not _pile_to_fetch(n.position).is_empty() or teams.any(func(t): return t.state == "forming" and t.members.size() < _team_size()) or (queued.is_empty() and build.has_work()):
				w.state = "pick"; return
			if _walk(w, w.home, dt): w.state = "idle"


func _pile_spot(cells: Array) -> Vector3:   # where this job's logs get stacked: from the ordered tree nearest the yard, walk towards the yard until off the rock and clear of the work (the foot of the hill)
	var best: int = cells[0]; var bd := INF
	for i in cells:
		var d := Vector2((i % W) * STEP, (i / W) * STEP).distance_to(Vector2(yard.position.x, yard.position.z))
		if d < bd: bd = d; best = i
	var p := Vector3((best % W) * STEP + 1, 0, (best / W) * STEP + 1)
	var dir := (yard.position - p); dir.y = 0; dir = dir.normalized()
	var at := p
	for k in 40:   # up to 80 m
		at = p + dir * (k * 2.0)
		var i := int(at.z / STEP) * W + int(at.x / STEP)
		var flat := absf(height_at(at.x + 2, at.z) - height_at(at.x - 2, at.z)) + absf(height_at(at.x, at.z + 2) - height_at(at.x, at.z - 2)) < 1.2
		if k > 2 and kind_of(i) in ["f", "b"] and not has_plants(i) and not painted.has(i) and not queued.has(i) and flat: break
	at.y = height_at(at.x, at.z)
	return at


func _nearest_pile(at: Vector3) -> Dictionary:
	var best: Dictionary = {}; var bd := INF
	for p in piles:
		var d: float = at.distance_to(p.pos)
		if d < bd: bd = d; best = p
	return best


func _pile_to_fetch(at: Vector3) -> Dictionary:   # the nearest pile with logs nobody's come for yet
	var best: Dictionary = {}; var bd := INF
	for p in piles:
		if int(p.logs) - int(p.reserved) <= 0: continue
		var d: float = at.distance_to(p.pos)
		if d < bd: bd = d; best = p
	return best


func _new_pile(at: Vector3) -> Dictionary:
	for p in piles:   # (a job right next to an old pile adds to it)
		if p.pos.distance_to(at) < 12.0: return p
	var node := Node3D.new(); node.position = at; add_child(node)
	var p := {"pos": at, "logs": 0, "reserved": 0, "node": node}
	piles.append(p); return p


func _show_pile(p: Dictionary) -> void:   # a log for each load, in a little stack
	var node: Node3D = p.node
	for c in node.get_children(): c.queue_free()
	var logm: Material = mats.log
	for k in mini(int(p.logs), 40):
		var lg := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.14; cy.bottom_radius = 0.14; cy.height = 2.2; cy.radial_segments = 6
		lg.mesh = cy; lg.material_override = logm; lg.rotation.z = PI / 2
		var layer := k / 5
		lg.position = Vector3(0, 0.14 + layer * 0.26, -0.6 + (k % 5) * 0.3 + (layer % 2) * 0.15); node.add_child(lg)


func _drop_empty_piles() -> void:
	for p in piles.duplicate():
		if int(p.logs) <= 0 and int(p.reserved) <= 0 and not workers.any(func(w): return w.get("pile", {}) == p and w.state in ["stack", "fetch"]):
			p.node.queue_free(); piles.erase(p)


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
				if kind_of(j) in ["d", "p"] or queued.has(j) or has_plants(j): continue
				var dd := float(dr * dr + dc * dc)
				if dd < bd: bd = dd; best = j
		if best >= 0: return best
	return i


func _throw_earth(i: int) -> void:   # the cell's earth goes up on the bank beside the trench (the nearest free ground), not carried anywhere
	_clear_mounds_in(i)
	var best := _bank_near(i)
	var at := Vector3((best % W) * STEP + STEP / 2, 0, (best / W) * STEP + STEP / 2)
	earth += int(S.earth_per_dig); mounds_dirty = true
	for m in mounds:   # (onto a mound already there, if close)
		if Vector2(m.x, m.z).distance_to(Vector2(at.x, at.z)) < 1.5: m.amt += int(S.earth_per_dig); return
	mounds.append({"x": at.x, "z": at.z, "amt": int(S.earth_per_dig)})


func _clear_mounds_in(i: int) -> void:   # a mound sitting where new trench goes is shovelled over to the nearest free bank
	var cx := (i % W) * STEP + STEP / 2; var cz := (i / W) * STEP + STEP / 2
	var moved := false
	for m in mounds:
		if absf(m.x - cx) < STEP / 2 + 0.01 and absf(m.z - cz) < STEP / 2 + 0.01:
			var j := _bank_near(i)
			if j == i: continue
			m.x = (j % W) * STEP + STEP / 2; m.z = (j / W) * STEP + STEP / 2; moved = true
	if moved: mounds_dirty = true


func _take_earth(at: Vector3, n: int) -> void:   # from the nearest mounds
	earth -= n; mounds_dirty = true
	while n > 0 and not mounds.is_empty():
		var best: Dictionary = mounds[0]; var bd := INF
		for m in mounds:
			var d := Vector2(m.x, m.z).distance_to(Vector2(at.x, at.z))
			if d < bd: bd = d; best = m
		var t := mini(n, int(best.amt)); best.amt -= t; n -= t
		if best.amt <= 0: mounds.erase(best)


func _draw_mounds() -> void:   # low brown heaps, bigger the more earth in them
	if mound_mm == null:
		var sp := SphereMesh.new(); sp.radius = 1.0; sp.height = 1.0; sp.radial_segments = 8; sp.rings = 3; sp.is_hemisphere = true
		mound_mm = MultiMesh.new(); mound_mm.transform_format = MultiMesh.TRANSFORM_3D; mound_mm.mesh = sp
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mound_mm; mi.material_override = _mat("spoil", Color(0.45, 0.33, 0.2)); add_child(mi)
	mound_mm.instance_count = mounds.size()
	for k in mounds.size():
		var m: Dictionary = mounds[k]; var s := clampf(0.5 + float(m.amt) * 0.09, 0.5, 1.6)
		mound_mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3(s * 1.15, s * 0.7, s * 1.15)), Vector3(m.x, height_at(m.x, m.z) - 0.05, m.z)))


func _unsink(i: int) -> void:   # filled back in: back to how it was (a corner stays down if the cell beside it is still dug)
	changed.erase(i)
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


func _join_team(w: Dictionary, cell: int) -> void:   # packing takes four round one rammer: join a team that's short, or start one on this patch
	for t in teams:
		if t.members.size() < _team_size() and t.state == "forming": t.members.append(w); w.team = t; w.state = "team_go"; _hands(w, false); return
	var cells: Array = []
	for dr in range(-1, 2):
		for dc in range(-1, 2):
			var i := cell + dr * W + dc
			if queued.has(i) and not queued[i].get("taken", false) and queued[i].kind == "pack" and absi((i % W) - (cell % W)) <= 1: cells.append(i)
	var need := cells.size() * int(S.earth_per_pack)
	if earth - earth_reserved < need:   # not enough earth on the mounds: they stop, the foreman says so
		w.state = "home"
		if not told.has("no_earth") and not box.visible: told.no_earth = true; box.say([{"who": "십장 · the foreman", "ko": S.no_earth}], "", S.gloss, Callable())
		if not told.has("no_earth_toast"):
			told.no_earth_toast = true; toast("⚠ Packing stopped: not enough earth on the mounds (each cell needs %d 흙). Dig more trench to get earth." % int(S.earth_per_pack), true)
			get_tree().create_timer(8.0).timeout.connect(func(): told.erase("no_earth_toast"))
		return
	for i in cells: queued[i].taken = true
	earth_reserved += need
	var c := Vector3.ZERO
	for i in cells: c += Vector3((i % W) * STEP + STEP / 2, 0, (i / W) * STEP + STEP / 2)
	c /= cells.size(); c.y = height_at(c.x, c.z)
	var t := {"cells": cells, "members": [w], "center": c, "state": "forming", "t": 0.0, "need": need, "ram": null}
	teams.append(t); w.team = t; w.state = "team_go"; _hands(w, false)


func _team_size() -> int:
	return mini(int(S.team), workers.size())


func _hands(w: Dictionary, show: bool) -> void:   # (round the 달구 they hold its ropes, not a tool)
	var tl: Node3D = w.node.get_node("tool"); tl.visible = show


func _teams(dt: float) -> void:   # each team: all four in place, then the 달구 goes up and down; then the patch is packed
	for t in teams.duplicate():
		if t.state == "forming":
			if t.members.size() >= _team_size() and t.members.all(func(m): return m.state == "team"):
				t.state = "ram"; t.t = 3.2
				var ram := Node3D.new(); ram.position = t.center; add_child(ram); t.ram = ram   # 달구: a heavy stone with four rope handles
				var stone := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.4; cy.bottom_radius = 0.46; cy.height = 0.7; cy.radial_segments = 8
				stone.mesh = cy; stone.material_override = _mat("ram_stone", Color(0.42, 0.41, 0.39)); stone.name = "stone"; ram.add_child(stone)
				for k in 4:
					var rope := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.04, 0.04, 0.85); rope.mesh = bm; rope.material_override = _mat("rope", Color(0.85, 0.75, 0.5))
					rope.position = Vector3(cos(k * TAU / 4) * 0.55, 0.35, sin(k * TAU / 4) * 0.55); rope.rotation.y = -k * TAU / 4 + PI / 2; rope.name = "rope%d" % k; stone.add_child(rope)
		elif t.state == "ram":
			t.t -= dt
			var lift := absf(sin(t.t * 4.0)) * 0.9   # up… thump
			(t.ram.get_node("stone") as Node3D).position.y = 0.28 + lift
			for m in t.members: m.node.position.y = height_at(m.node.position.x, m.node.position.z) + lift * 0.12
			if t.t <= 0:
				t.ram.queue_free()
				earth_reserved -= int(t.need); _take_earth(t.center, int(t.need))
				for i in t.cells: _apply(i)
				for m in t.members: m.state = "pick"; _hands(m, true); m.erase("team")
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
		if kind_of(i) in ["d", "p"]:   # (packed or not: packing doesn't hold in wet ground)
			changed[i] = "x"; _recolor(i); dirty_tex = true; water_dirty = true; dirty_save = true
			if queued.has(i) and queued[i].kind == "pack": queued.erase(i)
	if not now.is_empty():
		if flood_batch == 0: flood_note_t = 1.5
		if not toasts.any(func(t): return t.size() > 2 and t[2] == "flood"): flood_total = 0   # (a new flood counts from zero)
		flood_batch += now.size()
	if not now.is_empty() and not told.has("flooded_now"):
		told.flooded_now = true
		get_tree().create_timer(6.0).timeout.connect(func(): told.erase("flooded_now"))   # (one shout per flood, not one per cell)
		var say := func(): box.say([{"who": "십장 · the foreman", "ko": S.flooded}], "", S.gloss, Callable())
		if box.visible: box.hidden.connect(say, CONNECT_ONE_SHOT)
		else: say.call()


func _draw_flood() -> void:   # muddy water standing in the flooded pits
	if flood_mm == null:
		var pm := PlaneMesh.new(); pm.size = Vector2(STEP, STEP)
		flood_mm = MultiMesh.new(); flood_mm.transform_format = MultiMesh.TRANSFORM_3D; flood_mm.mesh = pm
		var mi := MultiMeshInstance3D.new(); mi.multimesh = flood_mm
		var m := _mat("floodwater", Color(0.3, 0.33, 0.3, 0.85), 0.1); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mi.material_override = m; add_child(mi)
	var cells: Array = changed.keys().filter(func(i): return changed[i] == "x")
	flood_mm.instance_count = cells.size()
	for k in cells.size():
		var i: int = cells[k]; var x := (i % W) * STEP + STEP / 2; var z := (i / W) * STEP + STEP / 2
		flood_mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, Vector3(x, float(D.heights[i]) / 10.0 - 0.3, z)))


func _sink(i: int) -> void:   # a dug cell: its four corners go down (a trench wall slopes into the cell next to it)
	for v in [i, i + 1, i + W, i + W + 1]:
		if v < W * H: hts[v] = minf(hts[v], float(D.heights[v]) / 10.0 - TRENCH)


func toast(text: String, warn := false, key := "") -> void:   # a short note at the top: what just happened, in English (even if you skip every Korean line)
	if key != "" and not log_lines.is_empty() and log_lines.back()[1] == key: log_lines.back()[0] = ("⚠ " if warn else "") + text
	elif log_lines.is_empty() or log_lines.back()[0] != ("⚠ " if warn else "") + text: log_lines.append([("⚠ " if warn else "") + text, key])   # (not the same note twice in a row)
	if log_lines.size() > 14: log_lines.pop_front()
	if log_pc != null and log_pc.visible: _show_log(true)
	for t in toasts:   # (the same kind of note, or the very same note, still showing: update it rather than stack another)
		if (key != "" and t.size() > 2 and t[2] == key) or (t[0].get_child(0) as Label).text == text: (t[0].get_child(0) as Label).text = text; t[1] = 5.0; t[0].modulate.a = 1.0; return
	var pc := PanelContainer.new(); pc.add_theme_stylebox_override("panel", _sb("tag.png", 10, Vector4(16, 6, 16, 6))); pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new(); l.text = text; l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x = toast_w - 32; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 20); l.add_theme_color_override("font_color", Color(0.6, 0.1, 0.06) if warn else Color(0.137, 0.09, 0.063)); pc.add_child(l)
	toast_box.add_child(pc); toasts.append([pc, 5.0 if warn else 4.0, key])
	while toasts.size() > 3: toasts[0][0].queue_free(); toasts.pop_front()


func _toasts_tick(dt: float) -> void:
	for t in toasts.duplicate():
		t[1] -= dt / maxf(Engine.time_scale, 1.0)   # (real seconds, even at 20×)
		if t[1] < 0.6: t[0].modulate.a = maxf(t[1] / 0.6, 0.0)
		if t[1] <= 0: t[0].queue_free(); toasts.erase(t)


func _order_done(kind: String) -> void:   # one cell of this kind finished: count it on its order
	for o in orders:
		if o.kind == kind and int(o.done) < int(o.total):
			o.done += 1
			if int(o.done) == int(o.total):
				o.at_done = Time.get_ticks_msec()
				toast("✓ Done: %s (%d %s)%s" % [String(JOB_EN[kind]).split(" · ")[1], o.total, "sections" if kind == "build" else ("loads" if kind in ["gate", "tower", "floodgate"] else "cells"), ", no timber (burned)" if o.burn else ""])
			return


func _jobs() -> void:   # the work list
	for c in jobs_box.get_children(): c.queue_free()
	var now := Time.get_ticks_msec()
	orders = orders.filter(func(o): return int(o.get("at_done", 0)) == 0 or now - int(o.at_done) < 5000)
	var rows: Array = []
	for o in orders: rows.append([("✓ " if int(o.done) >= int(o.total) else "") + "%s  %d / %d" % ["태우기 · burning brush & trees (no timber)" if o.get("burn", false) else JOB_EN[o.kind], o.done, o.total], float(o.done) / maxf(float(o.total), 1.0), false])
	var waiting := 0
	for p in piles: waiting += int(p.logs)
	for w in workers: waiting += int(w.get("logs", 0))
	if waiting > 0: rows.append(["목재 운반 · logs waiting to be hauled to the yard: %d" % (waiting * int(S.timber_per_pine)), -1.0, false])
	var at_piles := 0; var on_carts := 0
	var wood_at := 0
	for j in build.jobs:
		if j.has("part") and j.part.b.stage == "wood": wood_at += int(j.part.b.stone)
		else: at_piles += int(build._b(j).stone)
		on_carts += maxi(int(j.due), 0)
	if not build.jobs.is_empty(): rows.append(["돌 · stone at the work: %d loads%s%s" % [at_piles, (", timber waiting for pavilions: %d" % wood_at) if wood_at > 0 else "", (", %d more on the ox carts" % on_carts) if on_carts > 0 else ""], -1.0, false])
	if build.has_picks(): rows.append(["쌓기 · picked to build, not ordered yet: %s" % build.picks_en(), -1.0, false])
	if not floods.is_empty():
		var soon := 99.0
		for i in floods: soon = minf(soon, floods[i])
		rows.append(["⚠ 물이 차는 중 · water is seeping into %d cells dug in mud: they'll flood in %d s" % [floods.size(), ceili(soon)], -1.0, true])
	if not painted.is_empty():
		var n := {}
		for i in painted: n[painted[i]] = n.get(painted[i], 0) + 1
		var parts: Array = []
		for k in n: parts.append("%s %d" % [String(JOB_EN[k]).split(" · ")[0], n[k]])
		rows.append(["칠함 · marked, not ordered yet: " + ", ".join(parts), -1.0, false])
	for r in rows:
		var pc := PanelContainer.new(); pc.add_theme_stylebox_override("panel", _sb("tag.png", 10, Vector4(14, 3, 14, 5))); pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 2); pc.add_child(v)
		var l := Label.new(); l.text = r[0]; l.add_theme_font_size_override("font_size", 17); l.add_theme_color_override("font_color", Color(0.6, 0.1, 0.06) if r[2] else Color(0.137, 0.09, 0.063)); v.add_child(l)
		if r[1] >= 0.0:
			var bar_ := ProgressBar.new(); bar_.show_percentage = false; bar_.custom_minimum_size = Vector2(360, 8); bar_.value = r[1] * 100.0
			var bg := StyleBoxFlat.new(); bg.bg_color = Color(0.3, 0.22, 0.14, 0.35); bar_.add_theme_stylebox_override("background", bg)
			var fg := StyleBoxFlat.new(); fg.bg_color = Color(0.36, 0.55, 0.25) if r[1] >= 1.0 else Color(0.62, 0.42, 0.16); bar_.add_theme_stylebox_override("fill", fg)
			v.add_child(bar_)
		jobs_box.add_child(pc)


func _next_step() -> String:   # what to do now, so there's never a dead end
	if plan.walls.is_empty(): return "지도 → 설계 → 성벽: 성벽을 그리세요 · draw the walls on the map (Plan)"
	if not painted.is_empty(): return "지도 → 명령하기: 칠한 일을 시키세요 · give the marked jobs (Order)"
	if not queued.is_empty() or not teams.is_empty() or not piles.is_empty(): return "일꾼들이 일하는 중 · the crew is working"
	var fp: Dictionary = plan.footprint()
	if fp.keys().any(func(i): return not kind_of(i) in ["d", "p", "x"]): return "설계 → 검토 → 이대로 파기: 석수에게 보이세요 · show the stonemason the plan (Review), then mark the trench"
	if fp.keys().any(func(i): return kind_of(i) == "x"): return "물 빼기: 물 찬 곳을 빼세요 · drain the flooded pits"
	if fp.keys().any(func(i): return kind_of(i) == "d") and not told.has("built_any"): return "다지기: 판 곳을 다지세요 · pack the trench (or build on it unpacked, and it cracks)"
	var left := 0; var all := 0
	for w in plan.walls:
		for k in plan.seg_count(w):
			all += 1
			if not (w.segs[k].has("b") and w.segs[k].b.state in ["done", "cracked", "building"]): left += 1
	var gates: Array = plan.parts.filter(func(p): return p.kind in ["gate", "tower", "floodgate"]); var g_left: int = gates.filter(func(p): return not (p.has("b") and p.b.state in ["done", "cracked", "building"])).size()
	if left > 0 or g_left > 0: return "쌓기 → 고르고 명령하기 · Build: pick stretches, gates, towers or floodgates on the map, then Order (%d of %d stretches, %d of %d gates, towers and floodgates left)" % [left, all, g_left, gates.size()]
	return "성이 다 섰습니다 · the walls, gates, towers and floodgates are all up"


func _deliver(n: int) -> void:   # logs into the yard: timber you can use, stacked where you can see it
	timber += n * int(S.timber_per_pine); dirty_save = true
	_stack_logs()


func _stack_logs() -> void:   # a log in the yard for every 2 timber, in rows of six, piled up
	var logm: Material = mats.log
	while logs_shown < mini(timber / 2, 120):
		var k := logs_shown; var lg := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.16; cy.bottom_radius = 0.16; cy.height = 2.6; cy.radial_segments = 6
		lg.mesh = cy; lg.material_override = logm; lg.rotation.z = PI / 2
		var layer: int = (k / 6) % 5 + (k / 60) * 5
		lg.position = Vector3(-1.6 + ((k / 30) % 2) * 3.2, 0.16 + layer * 0.3, -1.6 + (k % 6) * 0.34 + (layer % 2) * 0.17)
		yard.add_child(lg); logs_shown += 1


func _apply(i: int) -> void:   # one cell done
	var j: Dictionary = queued[i]; queued.erase(i)
	_order_done(j.kind)
	if j.kind == "drain":   # the water dug out to the stream, the cell filled with earth and trodden firm
		if kind_of(i) == "x": _unsink(i); water_dirty = true
		changed[i] = "f"; floods.erase(i); dirty_save = true
		if earth >= int(S.earth_per_drain): _take_earth(Vector3((i % W) * STEP, 0, (i / W) * STEP), int(S.earth_per_drain))
		_recolor(i); dirty_tex = true
		if queued.is_empty() and not box.visible: box.say([{"who": "십장 · the foreman", "ko": S.done_drain}], "", S.gloss, Callable())
		return
	if j.kind == "pack":
		changed[i] = "p"; dirty_save = true
		_recolor(i); dirty_tex = true
		if queued.is_empty() and not box.visible: box.say([{"who": "십장 · the foreman", "ko": S.done_pack}], "", S.gloss, Callable())
		return
	if j.kind == "cut":
		var gone := Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -50, 0))
		if bush_at.has(i) or pine_at.has(i): cut[i] = true; dirty_save = true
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
		if kind_of(i) == "b": changed[i] = "f"
	else:
		if kind_of(i) == "m": floods[i] = float(S.flood_time)   # dug in undrained mud: the water's coming in
		changed[i] = "d"; dirty_save = true
		_sink(i)
		_throw_earth(i)
		var r := i / W; var c := i % W
		for dr in [-1, 0, 1]:
			for dc in [-1, 0, 1]:
				var rr: int = r + dr; var cc: int = c + dc
				if rr >= 0 and cc >= 0 and rr < H and cc < W: dirty_chunks[Vector2i(mini(cc / CH, ceili(float(W - 1) / CH) - 1), mini(rr / CH, ceili(float(H - 1) / CH) - 1))] = true
	_recolor(i); dirty_tex = true
	if queued.is_empty():
		_redraw_paint()
		var burned: bool = told.get("burn_pending", false)
		told.erase("burn_pending")
		var line: String = S.jobs.cut.wrong[1].says if burned else (S.done_cut if j.kind == "cut" else S.done_dig)
		var said: Array = [{"who": "십장 · the foreman", "ko": line}]
		if j.kind == "dig" and not told.has("pack_hint"): told.pack_hint = true; said.append({"who": "십장 · the foreman", "ko": S.pack_hint})   # (the first trench: he says it needs packing)
		if not box.visible: box.say(said, "", S.gloss, Callable())
	elif queued.size() % 40 == 0: _redraw_paint()


# ---------------------------------------------------------------- saving: the site as you left it (the user: "every time I leave, my progress resets")

func _read_save() -> Dictionary:
	if not FileAccess.file_exists(save_path): return {}
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	return got if got is Dictionary else {}


func save_game() -> void:
	dirty_save = false
	var q := {}
	for i in queued: q[str(i)] = {"kind": queued[i].kind, "burn": queued[i].burn}
	var ch := {}
	for i in changed: ch[str(i)] = changed[i]
	var pt := {}
	for i in painted: pt[str(i)] = painted[i]
	var carrying := 0   # (logs on someone's back go back on the pile they were nearest)
	var ps: Array = []
	for p in piles: ps.append({"x": p.pos.x, "z": p.pos.z, "logs": int(p.logs)})
	for w in workers:
		if int(w.get("logs", 0)) > 0:
			if ps.is_empty(): carrying += int(w.logs)
			else: ps[0].logs += int(w.logs)
	var d := {"money": money, "rice": rice, "timber": timber + carrying * int(S.timber_per_pine), "changed": ch, "cut": cut.keys(), "queued": q, "painted": pt,
		"piles": ps, "plan": plan.to_save(), "floods": floods.keys().map(func(i): return [i, floods[i]]), "earth": earth, "mounds": mounds, "told": told.keys().filter(func(k): return k != "burn_pending"), "player": [player.position.x, player.position.z], "horse": [horse.position.x, horse.position.z], "riding": riding}
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(d))


func _restore(sv: Dictionary) -> void:   # after the land and plants are built: take away what was cut, put back the money, the jobs, where you were
	if sv.is_empty(): return
	money = int(sv.get("money", money)); rice = int(sv.get("rice", rice)); timber = int(sv.get("timber", 0))
	var gone := Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -50, 0))
	for k in sv.get("cut", []):
		var i := int(k); cut[i] = true
		if bush_at.has(i): mm["bush%s" % bush_at[i][0]].set_instance_transform(bush_at[i][1], gone); bush_at.erase(i)
		if pine_at.has(i):
			var p: Array = pine_at[i]; mm["cone%s" % p[0]].set_instance_transform(p[1], gone); mm["trunk%s" % p[0]].set_instance_transform(p[1], gone); pine_at.erase(i)
	for k in sv.get("queued", {}): queued[int(k)] = {"kind": sv.queued[k].kind, "burn": sv.queued[k].burn}
	for k in sv.get("painted", {}): painted[int(k)] = sv.painted[k]
	for k in sv.get("told", []): told[k] = true
	if sv.has("player"):
		var p := Vector3(sv.player[0], 0, sv.player[1]); p.y = height_at(p.x, p.z); player.position = p; target = p
		var h := Vector3(sv.horse[0], 0, sv.horse[1]); h.y = height_at(h.x, h.z); horse.position = h
		if sv.get("riding", false): _mount()
	earth = int(sv.get("earth", 0))
	plan.from_save(sv.get("plan", {}))
	build.restore()
	for f in sv.get("floods", []): floods[int(f[0])] = float(f[1])
	water_dirty = true
	for m in sv.get("mounds", []): mounds.append({"x": float(m.x), "z": float(m.z), "amt": int(m.amt)})
	mounds_dirty = true
	for pd in sv.get("piles", []):
		var p := _new_pile(Vector3(pd.x, height_at(pd.x, pd.z), pd.z)); p.logs += int(pd.logs); _show_pile(p)
	_stack_logs(); _redraw_paint()
	for w in workers:
		if not queued.is_empty() or not piles.is_empty(): w.state = "pick"


func _notification(what: int) -> void:   # leaving: to the menu, the app sent to the background, or closed
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT] and player != null and not reloaded:
		save_game()


func _exit_tree() -> void:   # off to the menu
	Engine.time_scale = 1.0   # (the speed-up is only for the site)
	if player != null and not reloaded: save_game()


func reset_game() -> void:   # (while developing) start the site over
	if FileAccess.file_exists(save_path): DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	reloaded = true   # (so leaving doesn't save it straight back)
	get_tree().reload_current_scene()
# ---------------------------------------------------------------- tester (python tools/spy.py test hwaseong)

var _fails := 0
func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: _fails += 1


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://").path_join("../build/spy"); DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(nm + ".png"))


func _finger(b: Control) -> void:   # (tester) a real touch on the middle of a button: down, up
	var at := b.get_global_rect().get_center()
	if b != box.next_b and Time.get_ticks_msec() - int(box.taps[1][0]) < 450 and at.distance_to(box.taps[1][1]) < 60:
		await get_tree().create_timer(0.45, true, false, true).timeout   # (a person doesn't tap the same spot twice that fast; the game ignores it if they do)
	for down in [true, false]:
		var t := InputEventScreenTouch.new(); t.index = 0; t.position = at; t.pressed = down; Input.parse_input_event(t)
		await get_tree().create_timer(0.08).timeout
	await get_tree().process_frame


func _sketch(pts: Array) -> void:   # (tester) draw with a finger through these map points
	var sp: Array = pts.map(func(p): return cam.unproject_position(Vector3(p.x, height_at(p.x, p.y), p.y)))
	var d := InputEventMouseButton.new(); d.button_index = MOUSE_BUTTON_LEFT; d.pressed = true; d.position = sp[0]; Input.parse_input_event(d)
	await get_tree().process_frame
	for k in range(1, sp.size()):
		for j in 8:
			var m := InputEventMouseMotion.new(); m.position = (sp[k - 1] as Vector2).lerp(sp[k], (j + 1) / 8.0); m.button_mask = MOUSE_BUTTON_MASK_LEFT; Input.parse_input_event(m)
			await get_tree().process_frame
	var u := InputEventMouseButton.new(); u.button_index = MOUSE_BUTTON_LEFT; u.pressed = false; u.position = sp[sp.size() - 1]; Input.parse_input_event(u)
	await get_tree().process_frame


func _tap_world(p: Vector2) -> void:   # (tester) a tap on the map here
	var at := cam.unproject_position(Vector3(p.x, height_at(p.x, p.y), p.y))
	for down in [true, false]:
		var b := InputEventMouseButton.new(); b.button_index = MOUSE_BUTTON_LEFT; b.pressed = down; b.position = at; Input.parse_input_event(b)
		await get_tree().process_frame


func talk_box_open() -> bool:
	return box.visible


func _find(kind: String, near: Vector3) -> Vector3:   # (tester) the nearest cell of this ground
	var best := Vector3.ZERO; var bd := INF
	for r in H:
		for c in W:
			if D.ground[r][c] != kind: continue
			var p := Vector3(c * STEP + STEP / 2, 0, r * STEP + STEP / 2); var d := p.distance_to(near)
			if d < bd: bd = d; best = p
	best.y = height_at(best.x, best.z); return best


func _run_test() -> void:
	get_window().position = Vector2i(-3000, 60)
	await get_tree().process_frame
	print("== hwaseong")
	for v in ["start", "map"]:
		if v == "map": _toggle_map()
		for k in 5: await get_tree().process_frame
		print("  perf %s: draw calls %d, objects %d, primitives %d, fps %d" % [v, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Engine.get_frames_per_second()])
		if v == "map": _toggle_map(); told.erase("intro")
	box.skip()   # (the foreman's hello: heard properly later)
	_check(W * H == D.heights.size() and W * STEP > 400 and H * STEP > 400, "the site: %d × %d m, a quarter of real size" % [W * STEP, H * STEP])
	var hill := Vector2(D.hill[0], D.hill[1])
	var inside: Array = []   # the stream's points on the site
	for line in D.stream:
		for p in line:
			if p[0] > 0 and p[1] > 0 and p[0] < W * STEP and p[1] < H * STEP: inside.append(p)
	var sx: float = inside[inside.size() / 2][0]; var sz: float = inside[inside.size() / 2][1]
	_check(inside.all(func(p): return kind_at(p[0], p[1]) == "m"), "mud all along the stream (%d points)" % inside.size())
	_check(inside.all(func(p): return p[2] > height_at(p[0], p[1]) + 0.2), "the water runs the whole way through, above its bed everywhere")
	var down := true
	for i in range(1, D.stream[0].size()): down = down and D.stream[0][i][2] <= D.stream[0][i - 1][2]
	_check(down, "and it never runs uphill (north to south)")
	_check(hill.x < W * STEP * 0.4 and height_at(hill.x, hill.y) > height_at(sx, sz) + 12.0, "팔달산 on the west, well above the stream (%.0f m vs %.0f m)" % [height_at(hill.x, hill.y), height_at(sx, sz)])
	_check(kind_at(sx, sz) == "m" and sx > hill.x, "수원천 runs east of the hill, with mud on its banks")
	var counts := {"f": 0, "m": 0, "r": 0, "b": 0}
	for row in D.ground:
		for ch in row: counts[ch] += 1
	_check(counts.values().all(func(v): return v > 500), "four kinds of ground: %s" % str(counts))
	await _shot("hwaseong_start")
	_toggle_map(); box.skip(); await get_tree().process_frame
	await _shot("hwaseong_map")
	_check(map_view and cam.position.y > 400, "지도: the whole site from above")
	var vp := get_viewport().get_visible_rect().size
	var g: Variant = ground_hit(Vector2(vp.x / 2, (vp.y - 120) / 2))
	_check(g != null and absf(g.x - W * STEP / 2) < 30 and absf(g.z - H * STEP / 2) < 30, "tap the map: it finds the ground under your finger")
	var lo := cam.unproject_position(Vector3(W * STEP / 2, 0, (H - 1) * STEP)); var hi := cam.unproject_position(Vector3(W * STEP / 2, 0, 0))
	_check(lo.y < vp.y - 120 and hi.y > 0, "the whole map shows above the tool bar (bottom edge at %d px, bar at %d)" % [lo.y, vp.y - 120])
	_toggle_map()
	# mud slows you
	var m := _find("m", player.position); var f := _find("f", player.position)
	var speeds := {}
	for at in [m, f]:
		player.position = at; target = at + Vector3(3, 0, 0)
		var before := player.position
		_process(0.1)
		speeds[kind_at(at.x, at.z)] = player.position.distance_to(before) / 0.1
	_check(speeds.get("m", 9.0) < speeds.get("f", 0.0) * 0.6, "mud is slow going (%.1f vs %.1f m/s)" % [speeds.get("m", 0.0), speeds.get("f", 0.0)])
	player.position = m; target = m; _process(0.01)
	_check(ground_l.text.begins_with("진흙"), "the tag says what's under you: " + ground_l.text)
	yaw = 0.9; pitch = -0.35; dist = 30.0; _place_camera()
	await _shot("hwaseong_stream")
	var sp2: Array = inside[int(inside.size() * 0.8)]; player.position = Vector3(sp2[0] + 12, height_at(sp2[0] + 12, sp2[1]), sp2[1]); target = player.position
	yaw = 0.2; pitch = -0.5; dist = 70.0; _place_camera()
	await _shot("hwaseong_stream_south")
	var hp := Vector3(hill.x + 20, 0, hill.y); player.position = Vector3(hp.x, height_at(hp.x, hp.z), hp.z); target = player.position
	yaw = 1.3; pitch = -0.3; dist = 40.0; _place_camera(); _process(0.01)
	_check(cam.position.y > height_at(cam.position.x, cam.position.z), "the camera never goes under the hill")
	await _shot("hwaseong_hill")
	yaw = -2.2; pitch = -0.35; dist = 60.0; _place_camera()
	await _shot("hwaseong_from_hill")
	# the horse: far off, he comes; ride at four times walking; get off and he stays
	var a := _find("f", Vector3(W * STEP * 0.8, 0, H * STEP * 0.3)); player.position = a; target = a
	_check(player.position.distance_to(horse.position) > 50, "the horse is far away (%.0f m)" % player.position.distance_to(horse.position))
	_ride()
	_check(calling and not riding and ride_b.text.begins_with("오는 중…"), "말 타기: he's called over")
	for k in 600:
		_process(1.0 / 30.0)
		if riding: break
	_check(riding and horse.position.distance_to(player.position) < 0.1 and rider.position.y > 1.0, "he trots over and you get on")
	target = player.position + Vector3(-20, 0, 0); var p0 := player.position
	_process(0.1)
	var sp := Vector2(player.position.x - p0.x, player.position.z - p0.z).length() / 0.1
	_check(sp > WALK * 2.5 * float(GROUND[kind_at(p0.x, p0.z)][2]), "riding: %.1f m/s (walking is %.0f)" % [sp, WALK])
	for k in 60: _process(1.0 / 30.0)
	yaw = 2.2; pitch = -0.25; dist = 12.0; _place_camera()
	await _shot("hwaseong_horse")
	_ride()
	_check(not riding and rider.position.y == 0.0 and player.position.distance_to(horse.position) > 0.8 and ride_b.text.begins_with("말 타기"), "내리기: you get off beside him; he stays")
	# site prep: paint on the map, order the crew in Korean
	told.erase("intro")   # (the earlier map looks skipped his hello)
	_check(workers.size() == 8 and foreman != null and money == S.money and res_l.text.contains("870,000"), "the crew waits at the camp; 870,000냥, 1,500 sacks of rice, no timber")
	await _finger(map_b)
	_check(map_view and bar.visible and box.visible and box.ko_text.begins_with("나리"), "지도: the foreman says paint where to clear; the cut / dig / erase bar")
	while box.next_b.is_visible_in_tree(): await _finger(box.next_b)
	await _finger(order_b)
	_check(box.visible and box.ko_text.contains("칠한 곳이 없습니다"), "명령하기 with nothing marked: the foreman says so (it doesn't just sit there)")
	box.skip()
	_process(0.6)
	_check(next_l.text.contains("성벽을 그리세요"), "the next-step line: " + next_l.text)
	var camp := Vector3(W * STEP * CAMP.x, 0, H * STEP * CAMP.y)
	var bc := _find("b", camp); var bi := int(bc.z / STEP) * W + int(bc.x / STEP)
	await _finger(tool_bs.cut)
	for o in [Vector3(0, 0, 0), Vector3(3, 0, 0), Vector3(0, 0, 3), Vector3(3, 0, 3)]: _paint_at(cam.unproject_position(bc + o))
	var n_cut := painted.size()
	_check(n_cut > 4 and painted.has(bi) and painted.values().all(func(k): return k == "cut") and _cost("cut") > 0, "베기: paint the brush (%d cells, %s냥)" % [n_cut, _n(_cost("cut"))])
	await _shot("hwaseong_paint")
	var m0 := money
	await _finger(order_b)
	_check(box.choices.get_child_count() == 3 and box.choice("베다") != null, "명령하기: three verbs (베다 cut, 심다 plant, 태우다 burn)")
	await _shot("hwaseong_order")
	await _finger(box.choice("베다")); await get_tree().process_frame
	_check(box.choice("베어라") != null and box.choice("베세요") != null, "then the endings, with what each one is")
	await _finger(box.choice("베세요"))
	_check(money == m0 - int(S.confused_cost) and painted.size() == n_cut and queued.is_empty(), "-세요 to workers: they're confused, −30냥, nothing happens")
	while box.visible: await _finger(box.next_b)
	m0 = money; var cost := _cost("cut")
	await _finger(order_b); await _finger(box.choice("베다")); await get_tree().process_frame; await _finger(box.choice("베어라"))
	_check(money == m0 - cost and painted.is_empty() and queued.size() == n_cut, "베어라: 예, 나리! The wages are paid (%s냥)" % _n(cost))
	_check(toasts.any(func(t): return (t[0].get_child(0) as Label).text.begins_with("Ordered: cutting")), "a note at the top says it in English: " + (toasts.back()[0].get_child(0) as Label).text)
	_jobs(); await get_tree().process_frame
	_check(orders.size() == 1 and jobs_box.get_child_count() >= 1 and (jobs_box.get_child(0).get_child(0).get_child(0) as Label).text.contains("0 / %d" % n_cut), "and the work list shows it: " + (jobs_box.get_child(0).get_child(0).get_child(0) as Label).text)
	while box.visible: await _finger(box.next_b)
	_toggle_map(); player.position = bc + Vector3(10, 0, 10); target = player.position; yaw = 0.7; pitch = -0.4; dist = 22.0; _place_camera()
	for k in 20: _process(1.0 / 30.0)
	await get_tree().process_frame
	_jobs(); await get_tree().process_frame
	await _shot("hwaseong_crew")
	for k in 3000:
		if queued.is_empty(): break
		_process(1.0 / 30.0)
	_check(queued.is_empty() and not has_plants(bi) and kind_of(bi) == "f", "the crew cuts it: the brush is gone, firm ground")
	_check(int(orders[0].done) == n_cut and toasts.any(func(t): return (t[0].get_child(0) as Label).text.begins_with("✓ Done")), "✓ Done: the list fills up and a note says it's finished")
	_check(box.visible and box.ko_text.contains("베었습니다"), "the foreman: 다 베었습니다")
	box.skip()
	await _shot("hwaseong_cleared")
	# dig where it's cleared; refused where it isn't (zoomed in: a smaller brush, clear of the mud by the stream)
	_toggle_map(); await get_tree().process_frame
	if box.visible: box.skip()
	_zoom(0.3); map_at = Vector2(bc.x, bc.z); _place_camera(); await get_tree().process_frame
	await _finger(tool_bs.dig)
	var oi := -1; var od := INF   # a bush that's still standing
	for i in bush_at:
		var d := Vector2((i % W) * STEP - camp.x - 40, (i / W) * STEP - camp.z - 40).length()
		if d < od: od = d; oi = i
	var other := Vector3((oi % W) * STEP + 1, 0, (oi / W) * STEP + 1); other.y = height_at(other.x, other.z)
	_paint_at(cam.unproject_position(other))
	_check(told.has("need_cut") and box.visible and box.ko_text.contains("나무부터") and not painted.has(oi), "dig where things still grow: the foreman says cut first")
	box.skip(); painted.clear()
	_paint_at(cam.unproject_position(bc + Vector3(1.5, 0, 1.5)))
	if box.visible: box.skip()   # (if the patch reaches the mud by the stream, the foreman warns about it)
	var n_dig := painted.size()
	_check(n_dig > 0 and painted.has(bi) and painted.values().all(func(k): return k == "dig"), "파기: paint the cleared ground (%d cells)" % n_dig)
	await _finger(order_b); await _finger(box.choice("파다")); await get_tree().process_frame; await _finger(box.choice("파라"))
	while box.visible: await _finger(box.next_b)
	for k in 3000:
		if queued.is_empty(): break
		_process(1.0 / 30.0)
	_check(queued.is_empty() and kind_of(bi) == "d" and GROUND["d"][0] == "파낸 땅", "파라: they dig the trench")
	var cx := (bi % W) * STEP + STEP / 2; var cz := (bi / W) * STEP + STEP / 2
	_check(earth == n_dig * int(S.earth_per_dig) and not mounds.is_empty() and mounds.all(func(m): return not kind_of(int(m.z / STEP) * W + int(m.x / STEP)) in ["d", "p"]),
		"the earth goes up on mounds beside the trench, not in it: 흙 %d" % earth)
	_check(told.has("pack_hint") and box.visible and box.ko_text.begins_with("나리, 다 팠습니다") , "the foreman: it's dug; then that it has to be packed with a 달구")
	_check(float(D.heights[bi]) / 10.0 - hts[bi] > TRENCH - 0.01 and chunks.size() > 30, "and the ground really goes down: a %.1f m trench" % TRENCH)
	if box.visible: box.skip()
	_toggle_map(); player.position = Vector3(cx + 14, 0, cz + 12); player.position.y = height_at(player.position.x, player.position.z); target = player.position
	yaw = 0.85; pitch = -0.28; dist = 18.0; _place_camera(); _process(0.01)
	await get_tree().process_frame
	await _shot("hwaseong_trench")
	_toggle_map(); await get_tree().process_frame
	if box.visible: box.skip()
	# packing: teams of four ram the trench with a 달구, using the earth from the mounds
	if box.visible: box.skip()
	await _finger(tool_bs.pack)
	_paint_at(cam.unproject_position(other))
	_check(told.has("need_dig") and box.visible and box.ko_text.contains("판 곳에서만"), "다지기 where nothing's dug: only dug ground can be packed")
	box.skip(); painted.clear()
	_paint_at(cam.unproject_position(bc + Vector3(1.5, 0, 1.5)))
	var n_pack := painted.size(); var e0 := earth; var m0p := money
	_check(n_pack > 0 and painted.values().all(func(k): return k == "pack") and _cost("pack") == n_pack * int(S.cost.pack), "paint the trench to pack (%d cells, %s냥)" % [n_pack, _n(_cost("pack"))])
	await _finger(order_b)
	_check(box.ko_text.begins_with("판 땅을") and box.choice("다지다") != null, "판 땅을 ___ : 다지다 (ram down), 파다, 메우다")
	await _finger(box.choice("다지다")); await get_tree().process_frame; await _finger(box.choice("다져라"))
	while box.visible: await _finger(box.next_b)
	_check(money == m0p - n_pack * int(S.cost.pack) and queued.size() == n_pack, "다져라: the wages are paid")
	_toggle_map(); player.position = bc + Vector3(9, 0, 9); player.position.y = height_at(player.position.x, player.position.z); target = player.position; yaw = 0.8; pitch = -0.35; dist = 16.0; _place_camera()
	var saw_team := false; var shot_done := false
	for k in 9000:
		if queued.is_empty() and teams.is_empty(): break
		_process(1.0 / 30.0)
		if teams.any(func(t): return t.state == "ram" and t.members.size() == 4): saw_team = true
		if saw_team and not shot_done:
			shot_done = true; await get_tree().process_frame; await _shot("hwaseong_pack")
	if box.visible: box.skip()
	var used := n_pack * int(S.earth_per_pack)
	_check(saw_team and kind_of(bi) == "p" and GROUND["p"][0] == "다진 땅", "four to a 달구, up and down: the trench is packed (다진 땅)")
	_check(earth == e0 - used, "and the mounds give up their earth: 흙 %d → %d" % [e0, earth])
	_toggle_map(); await get_tree().process_frame
	if box.visible: box.skip()
	# mud: dig it undrained and it floods; drain it and it's firm
	var mi_ := -1; var md := INF
	for i in W * H:
		if D.ground[i / W][i % W] != "m" or kind_of(i) != "m" or _plant_near(i): continue
		var d := Vector2((i % W) * STEP - camp.x, (i / W) * STEP - camp.z).length()
		if d < md: md = d; mi_ = i
	var mp := Vector3((mi_ % W) * STEP + 1, 0, (mi_ / W) * STEP + 1); mp.y = height_at(mp.x, mp.z)
	_zoom(0.35); map_at = Vector2(mp.x, mp.z); _place_camera(); await get_tree().process_frame
	await _finger(tool_bs.dig)
	_paint_at(cam.unproject_position(mp))
	_check(painted.has(mi_) and box.visible and box.ko_text.contains("물이 차서"), "파기 on mud: the foreman warns it'll flood (you can still do it)")
	box.skip()
	var mud_cells: Array = painted.keys()
	await _finger(order_b); await _finger(box.choice("파다")); await get_tree().process_frame; await _finger(box.choice("파라"))
	while box.visible: await _finger(box.next_b)
	for k in 6000:
		if queued.is_empty(): break
		_process(1.0 / 30.0)
	if box.visible: box.skip()
	_check(kind_of(mi_) == "d" and floods.has(mi_), "they dig it; the water's on its way")
	for k in int(float(S.flood_time) * 30) + 30: _process(1.0 / 30.0)
	_check(kind_of(mi_) == "x" and GROUND["x"][0] == "물 찬 구덩이" and flood_mm != null and flood_mm.instance_count >= mud_cells.filter(func(i): return D.ground[i / W][i % W] == "m").size(), "and it floods: 물 찬 구덩이 (%d cells)" % flood_mm.instance_count)
	_check(box.visible and box.ko_text.contains("무너졌습니다"), "the foreman: it's flooded, it's all caved in")
	box.skip()
	_toggle_map(); player.position = mp + Vector3(8, 0, 8); player.position.y = height_at(player.position.x, player.position.z); target = player.position; yaw = 0.8; pitch = -0.4; dist = 18.0; _place_camera()
	await get_tree().process_frame; await _shot("hwaseong_flooded"); _toggle_map(); _zoom(0.35); map_at = Vector2(mp.x, mp.z); _place_camera(); await get_tree().process_frame
	if box.visible: box.skip()
	await _finger(tool_bs.pack); _paint_at(cam.unproject_position(mp))
	_check(not painted.has(mi_) and box.visible and box.ko_text.contains("물부터"), "you can't pack a flooded pit: drain it first")
	box.skip(); painted.clear()
	await _finger(tool_bs.drain); _paint_at(cam.unproject_position(mp))
	_check(told.has("need_mud"), "the brush reaches firm ground too: only the mud and the flooded pit get marked (the foreman says so once)")
	if box.visible: box.skip()
	var n_dr := painted.size(); var e1 := earth
	_check(painted.has(mi_) and painted.values().all(func(k): return k == "drain"), "물 빼기: paint the flooded pit and the mud round it (%d cells)" % n_dr)
	await _finger(order_b)
	_check(box.ko_text.begins_with("물을") and box.choice("빼다") != null, "물을 ___ : 빼다 (drain), 붓다 (pour), 막다 (block)")
	await _finger(box.choice("빼다")); await get_tree().process_frame; await _finger(box.choice("빼라"))
	while box.visible: await _finger(box.next_b)
	for k in 6000:
		if queued.is_empty(): break
		_process(1.0 / 30.0)
	if box.visible: box.skip()
	_check(kind_of(mi_) == "f" and absf(hts[mi_] - float(D.heights[mi_]) / 10.0) < 0.01 and flood_mm.instance_count == 0 and earth == e1 - n_dr * int(S.earth_per_drain),
		"빼라: the water's out, the pit filled with earth from the mounds: firm ground (흙 %d → %d)" % [e1, earth])
	await _finger(tool_bs.dig); _paint_at(cam.unproject_position(mp))
	_check(painted.has(mi_) and not box.visible, "dig there now: no warning")
	await _finger(order_b); await _finger(box.choice("파다")); await get_tree().process_frame; await _finger(box.choice("파라"))
	while box.visible: await _finger(box.next_b)
	for k in 6000:
		if queued.is_empty(): break
		_process(1.0 / 30.0)
	if box.visible: box.skip()
	_check(kind_of(mi_) == "d" and not floods.has(mi_), "and it stays dry")
	_zoom(10.0); map_at = Vector2(W, H) * STEP / 2; _place_camera()
	# pines on the hill give timber; burning them gives none
	var pi: int = -1; var bd := INF
	for i in pine_at:
		var d := Vector2((i % W) * STEP - hill.x, (i / W) * STEP - hill.y).length()
		if d < bd: bd = d; pi = i
	var pp := Vector3((pi % W) * STEP + 1, 0, (pi / W) * STEP + 1); pp.y = height_at(pp.x, pp.z)
	await _finger(tool_bs.cut)
	_paint_at(cam.unproject_position(pp)); _paint_at(cam.unproject_position(pp + Vector3(4, 0, 0)))
	var pine_cells: Array = painted.keys().filter(func(i): return pine_at.has(i))
	var pines := pine_cells.size()
	await _finger(order_b)
	_check(box.ko_text.begins_with("나무를"), "on the hill it's 나무를 ___ (the trees)")
	await _finger(box.choice("베다")); await get_tree().process_frame; await _finger(box.choice("베어라"))
	while box.visible: await _finger(box.next_b)
	var near_cut := INF
	if not piles.is_empty():
		for i in pine_cells: near_cut = minf(near_cut, piles[0].pos.distance_to(Vector3((i % W) * STEP, piles[0].pos.y, (i / W) * STEP)))
	_check(piles.size() == 1 and near_cut < piles[0].pos.distance_to(yard.position) and kind_of(int(piles[0].pos.z / STEP) * W + int(piles[0].pos.x / STEP)) != "r",
		"the logs will be stacked at the foot of the hill (%.0f m from the nearest felled tree, %.0f m from the yard)" % [near_cut, piles[0].pos.distance_to(yard.position)] if not piles.is_empty() else "a pile near the cutting")
	var saw_jige := false; var most := 0; var hauled_during := false
	for k in 12000:
		if queued.is_empty() and piles.is_empty() and workers.all(func(w): return w.get("logs", 0) == 0): break
		if not piles.is_empty(): most = maxi(most, int(piles[0].logs))
		if not queued.is_empty() and workers.any(func(w): return w.state == "haul"): hauled_during = true
		_process(1.0 / 30.0)
		if workers.any(func(w): return w.node.get_node("jige").visible): saw_jige = true
		if not piles.is_empty() and int(piles[0].logs) >= 12 and not told.has("_shot"):
			told["_shot"] = true
			player.position = piles[0].pos + Vector3(6, 0, 9); target = player.position; yaw = 0.8; pitch = -0.35; dist = 16.0
			_toggle_map(); await get_tree().process_frame; await _shot("hwaseong_haul"); _toggle_map()
	_check(saw_jige and most > 0 and not hauled_during, "logs go on 지게 to the pile while they chop (%d at most); nobody crosses the map until the cutting's done" % most)
	told.erase("_shot")
	_check(logs_shown > 0 and piles.is_empty(), "then they carry the pile to the timber yard (%d logs there)" % logs_shown)
	_check(pines > 0 and timber == pines * int(S.timber_per_pine) and not pine_at.has(pi), "the pines come down: %d timber" % timber)
	await _finger(speed_b)
	_check(Engine.time_scale == 10.0 and speed_b.text == "10×", "the speed button: 10×")
	await _finger(speed_b); await _finger(speed_b)
	_check(Engine.time_scale == 1.0 and speed_b.text == "1×", "then 20×, then back to 1×")
	# saving: leave and come back, it's all still there
	save_game()
	var copy: Node3D = load("res://missions/fortress/hwaseong.tscn").instantiate(); copy.reloaded = true; get_tree().root.add_child(copy)
	await get_tree().process_frame
	_check(copy.timber == timber and copy.money == money and copy.kind_of(bi) == kind_of(bi) and copy.earth == earth and copy.mounds.size() == mounds.size() and copy.cut.size() == cut.size() and not copy.pine_at.has(pi) and copy.logs_shown == logs_shown,
		"saved: come back and the money, timber, earth mounds, cut trees, packed trench and log pile are as you left them (%d cells cut)" % cut.size())
	_check(absf(copy.hts[bi] - hts[bi]) < 0.01 and copy.player.position.distance_to(player.position) < 0.5, "and the trench is still dug, you're where you were")
	copy.queue_free(); await get_tree().process_frame
	if box.visible: box.skip()
	await _shot("hwaseong_map_after")
	_check(plant_mis.all(func(p): return p[0].visibility_range_end == 0.0), "on the map every tree shows, however far")
	var r_far := roundi(BRUSH_PX * _m_per_px() / STEP)
	_zoom(0.25); map_at = Vector2(hill.x + 30, hill.y); _place_camera(); await get_tree().process_frame
	var r_near := roundi(BRUSH_PX * _m_per_px() / STEP)
	_check(map_h < 200 and r_near < r_far, "pinch in on the map: the brush stays the same size on screen, so it covers less ground (%d → %d cells)" % [r_far, r_near])
	await _shot("hwaseong_map_zoom")
	# planning the fortress: the King's gates are marked; draw the walls through them, set them, place parts, the stonemason's review
	_toggle_map(); _toggle_map(); await get_tree().process_frame
	if box.visible: box.skip()
	_check(plan.mode_b.visible and not plan.on and plan.parts.filter(func(p): return p.king).size() == 4 and plan.labels.size() == 4, "on the map: a plan / work switch; the King's four gates are marked and named")
	await _finger(plan.mode_b)
	_check(plan.on and plan.bar.visible and not bar.visible and box.visible and box.who_l.text == "석수", "설계: the plan tools; the master stonemason explains (in Korean)")
	while box.visible: await _finger(box.next_b)
	await _shot("hwaseong_plan_start")
	var G := {}
	for p in plan.parts: if p.king: G[p.key] = Vector2(p.x, p.z)
	await _finger(plan.tool_bs.wall)
	await _sketch([G.north, G.north.lerp(G.east, 0.5) + Vector2(0, -6), G.east, G.east.lerp(G.south, 0.5) + Vector2(18, 0), G.south, G.south.lerp(G.west, 0.5) + Vector2(-60, 10), G.west, G.north + Vector2(-3, 2)])
	var w0: Dictionary = plan.walls[0] if not plan.walls.is_empty() else {}
	_check(plan.walls.size() == 1 and w0.closed and w0.pts.size() >= 6, "sketch a loop with your finger: it becomes a closed wall of %d points" % (w0.pts.size() if not w0.is_empty() else 0))
	_check(plan.parts.all(func(p): return not p.king or plan._on_wall(p)), "its corners snap onto the four gates")
	await _shot("hwaseong_plan_loop")
	var found: Array = plan.problems()
	_check(found.has(S.plan.review.stream) and not found.has(S.plan.review.no_loop), "it loops, but it crosses the stream with no floodgate")
	# a floodgate where it crosses: tap on the wall at the stream
	await _finger(plan.tool_bs.floodgate)
	for h in plan._crosses_stream(): await _tap_world(h + Vector2(6, 4))   # (a little off: it snaps onto the water)
	var n_parts: int = plan.parts.size()
	await _tap_world(G.north.lerp(G.south, 0.5) + Vector2(30, 0))   # (empty ground, with the last floodgate's panel open)
	_check(plan.parts.size() == n_parts and not plan.panel.visible, "with a part's panel open, tapping empty ground just closes it (no stray floodgate)")
	_check(plan.parts.filter(func(p): return p.kind == "floodgate").size() == plan._crosses_stream().size() and not plan.problems().has(S.plan.review.stream), "수문: tap the wall where the stream crosses: a floodgate sits on the wall there (%d)" % plan._crosses_stream().size())
	# settings: tap a stretch
	await _finger(plan.tool_bs.floodgate)   # (tool off)
	var e: Array = plan.seg_ends(w0, 0)
	await _tap_world(((e[0] as Vector2) + (e[1] as Vector2)) / 2 + ((e[1] as Vector2) - (e[0] as Vector2)).normalized() * 6.0)
	_check(plan.sel.get("wall", -1) == 0 and plan.panel.visible, "tap a stretch of wall: its settings")
	await _shot("hwaseong_plan_panel")
	var h0 := int(w0.segs[plan.sel.seg].h)
	plan._apply_set(w0.segs[plan.sel.seg], "h", h0 + 2); plan._apply_set(w0.segs[plan.sel.seg], "mat", "brick"); plan._apply_set(w0.segs[plan.sel.seg], "parapet", "both")
	_check(int(w0.segs[plan.sel.seg].h) == h0 + 2 and w0.segs[plan.sel.seg].mat == "brick" and w0.segs.filter(func(x): return x.mat == "brick").size() == 1, "height, material, parapet: just this stretch")
	plan.scope_all = true; plan._apply_set(w0.segs[plan.sel.seg], "t", 8); plan.scope_all = false
	_check(w0.segs.all(func(x): return int(x.t) == 8), "or the whole wall at once")
	plan._apply_set(w0.segs[plan.sel.seg], "h", 9); plan._apply_set(w0.segs[plan.sel.seg], "t", 3)
	_check(plan.problems().has(S.plan.review.thin), "tall and thin: the stonemason says it'll fall over")
	plan._undo(); plan._undo()
	_check(plan.problems().has(S.plan.review.thin) == false, "되돌리기: undo")
	w0 = plan.walls[0]
	# a watchtower on its own falls; on the wall it's fine; the King's gates can't be deleted
	await _finger(plan.tool_bs.tower); await _tap_world((G.north + G.south) / 2 + Vector2(25, 0))   # (the middle of the fortress, nowhere near a wall)
	_check(plan.problems().has(S.plan.review.part_loose), "a watchtower placed away from the walls: it'll fall")
	await _finger(plan.tool_bs.delete); await _tap_world(Vector2(plan.parts.back().x, plan.parts.back().z)); await _tap_world(G.north)
	_check(not plan.parts.any(func(p): return p.kind == "tower") and plan.parts.filter(func(p): return p.king).size() == 4 and plan.parts.all(func(p): return not p.king or plan._on_wall(p)), "지우기: the tower goes; the King's gates stay (and the wall on them)")
	await _finger(plan.tool_bs.delete)
	# review → keep planning: the box closes
	plan.review()
	while box.next_b.is_visible_in_tree(): await _finger(box.next_b)
	await _finger(box.choice("더 고칠게요"))
	_check(not box.visible and plan.bar.visible, "검토 → 더 고칠게요 · keep planning: the box goes away, the plan tools are back")
	# review → mark the trench
	var n_before := painted.size()
	plan.review()
	_check(box.visible and box.who_l.text == "석수", "검토: the stonemason looks it over")
	while box.next_b.is_visible_in_tree(): await _finger(box.next_b)
	await _finger(box.choice("이대로 파기"))
	var fp: Dictionary = plan.footprint()
	_check(not plan.on and bar.visible and painted.size() > n_before and fp.keys().all(func(i): return painted.has(i) or queued.has(i) or kind_of(i) in ["d", "p"]), "이대로 파기: the trench along the walls is marked (%d cells: cut where things grow, drain the mud, dig the rest)" % (painted.size() - n_before))
	_check(painted.values().has("cut") and painted.values().has("dig"), "…cutting and digging, ready to order")
	_process(0.6)
	_check(next_l.text.contains("명령하기"), "next step: " + next_l.text)
	if box.visible: box.skip()
	await _shot("hwaseong_plan_marked")
	_toggle_map(); player.position = G.east + Vector2(14, 14) if false else Vector3(G.east.x + 14, 0, G.east.y + 16); player.position.y = height_at(player.position.x, player.position.z); target = player.position
	yaw = 0.6; pitch = -0.3; dist = 30.0; _place_camera(); await get_tree().process_frame
	await _shot("hwaseong_plan_3d")
	var wp: Vector2 = plan.walls[0].pts[1].lerp(plan.walls[0].pts[2], 0.4)
	player.position = Vector3(wp.x + 5, 0, wp.y + 6); player.position.y = height_at(player.position.x, player.position.z); target = player.position
	yaw = 0.9; pitch = -0.25; dist = 9.0; _place_camera(); await get_tree().process_frame
	await _shot("hwaseong_plan_close")
	_toggle_map()
	# building: stretch 0 on packed trench, stretch 1 on unpacked trench, stretch 2 not dug at all
	if not map_view: _toggle_map()
	await get_tree().process_frame
	if box.visible: box.skip()
	var wl: Dictionary = plan.walls[0]
	for i in build._seg_cells(wl, 0): changed[i] = "p"; _sink(i)
	for i in build._seg_cells(wl, 1): if not changed.get(i, "") in ["p"]: changed[i] = "d"; _sink(i)
	painted.clear(); queued.clear()
	for i in build._seg_cells(wl, 2): if changed.get(i, "") in ["d", "p"]: changed.erase(i)
	money = 2000000; var tb0 := timber
	await _finger(tool_bs.build)
	for k in 3:
		var ee: Array = plan.seg_ends(wl, k); var best_q := Vector2.ZERO; var best_d := -1.0
		for fr in [0.5, 0.35, 0.65, 0.2, 0.8]:   # (a spot on the stretch clear of gates and floodgates: tapping those picks them instead)
			var q: Vector2 = (ee[0] as Vector2).lerp(ee[1], fr); var dmin := INF
			for part_q in plan.parts: dmin = minf(dmin, q.distance_to(Vector2(part_q.x, part_q.z)))
			if dmin > best_d: best_d = dmin; best_q = q
		await _tap_world(best_q)
	_check(build.selected.size() == 3 and cost_l.text.contains("쌓기 3구간"), "쌓기: tap three stretches of the plan to pick them (%s)" % cost_l.text.split("
")[-1])
	await _shot("hwaseong_build_pick")
	var mb := money
	await _finger(order_b)
	_check(box.ko_text.begins_with("성벽을") and box.choice("쌓다") != null, "명령하기: 성벽을 ___ : 쌓다 (build), 허물다 (tear down), 옮기다 (move)")
	await _finger(box.choice("쌓다")); await get_tree().process_frame; await _finger(box.choice("쌓아라"))
	var heard_b := ""
	while box.visible: heard_b += box.ko_text; await _finger(box.next_b)
	_check(build.jobs.size() == 2 and wl.segs[0].b.state == "building" and wl.segs[1].b.state == "building" and not wl.segs[2].has("b"), "two stretches start; the undug one can't (the trench isn't there)")
	_check(heard_b.contains("기초부터") and heard_b.contains("금이 갑니다") and money == mb - build.seg_cost(wl, 0) - build.seg_cost(wl, 1) and timber == tb0 - build.timber_need(wl, 0) - build.timber_need(wl, 1),
		"the foreman: dig the foundation first there; the unpacked one will crack. Paid for two (and %d timber for the brick stretch)" % (tb0 - timber))
	_check(build.carts.size() >= 2, "ox carts set off from the quarry with stone (%d)" % build.carts.size())
	_toggle_map(); var mid0: Array = plan.seg_ends(wl, 0); var mp0: Vector2 = ((mid0[0] as Vector2) + (mid0[1] as Vector2)) / 2
	player.position = Vector3(mp0.x + 12, 0, mp0.y + 12); player.position.y = height_at(player.position.x, player.position.z); target = player.position; yaw = 0.7; pitch = -0.3; dist = 22.0; _place_camera()
	var shot_mid := false
	for k in 40000:
		_process(1.0 / 30.0)
		if talk_box_open(): box.skip()
		if not shot_mid and int(wl.segs[0].b.done) > build.units_of(wl, 0) / 2: shot_mid = true; await get_tree().process_frame; await _shot("hwaseong_build_rising")
		if wl.segs[0].b.state != "building" and wl.segs[1].b.state != "building": break
	_check(wl.segs[0].b.state == "done" and int(wl.segs[0].b.done) == build.units_of(wl, 0), "the crew carries the stone up and the wall rises section by section: built (%d sections)" % int(wl.segs[0].b.done))
	_check(build.wall_mi.mesh != null and build.wall_mi.mesh.get_surface_count() > 0, "a real wall stands there now, earth bank behind it")
	await get_tree().process_frame; await _shot("hwaseong_built")
	for k in 3000:
		_process(1.0 / 30.0)
		if talk_box_open(): box.skip()
		if wl.segs[1].b.state == "fallen": break
	_check(wl.segs[0].b.state == "done" and wl.segs[1].b.state == "fallen", "the stretch on unpacked trench cracks, then falls; the packed one stands")
	# gates: the King's north gate (big: an urn wall, a two-storey pavilion) on packed ground; a gate off the walls falls once it's up
	if not map_view: _toggle_map()
	await get_tree().process_frame
	if box.visible: box.skip()
	var gn: Dictionary = plan.parts.filter(func(p): return p.king and p.key == "north")[0]
	plan.parts.append({"kind": "gate", "x": G.north.x + 30.0, "z": G.north.y + 70.0, "size": 1.0, "mat": "stone", "king": false})
	var gl: Dictionary = plan.parts.back(); plan.redraw()
	for q in [gn, gl]:
		for i in build.part_cells(q): changed[i] = "p"; _sink(i)
	timber = 200; money = 2000000
	if tool != "build": await _finger(tool_bs.build)
	await _tap_world(G.north); await _tap_world(Vector2(gl.x, gl.z))
	_check(build.psel.size() == 2 and cost_l.text.contains("문 2"), "쌓기: tap two gates to pick them (%s)" % cost_l.text.split("
")[-1])
	var mg := money; var tg := timber
	await _finger(order_b)
	_check(box.ko_text.begins_with("성벽과 성문을") and box.choice("쌓다") != null, "명령하기 with the gates (and the undug stretch still picked): 성벽과 성문을 ___")
	await _finger(box.choice("쌓다")); await get_tree().process_frame; await _finger(box.choice("쌓아라"))
	var heard_g := ""
	while box.visible: heard_g += box.ko_text; await _finger(box.next_b)
	_check(gn.has("b") and gl.has("b") and build.jobs.filter(func(j): return j.has("part")).size() == 2 and money == mg - build.part_cost(gn) - build.part_cost(gl) and timber == tg - build.gate_timber(gn) - build.gate_timber(gl),
		"both gates start; paid %s냥 and %d timber" % [_n(mg - money), tg - timber])
	_check(heard_g.contains("목재를") and heard_g.contains("혼자 서면 무너집니다"), "the foreman: stone and timber are coming; the gate off the walls will fall")
	_toggle_map()
	player.position = Vector3(G.north.x + 10, 0, G.north.y + 14); player.position.y = height_at(player.position.x, player.position.z); target = player.position; yaw = 0.5; pitch = -0.28; dist = 20.0; _place_camera()
	var shot_arch := false; var saw_wood := false
	for k in 60000:
		_process(1.0 / 30.0)
		if talk_box_open(): box.skip()
		if gn.b.get("stage", "") == "wood": saw_wood = true
		if not shot_arch and saw_wood: shot_arch = true; await get_tree().process_frame; await _shot("hwaseong_gate_base")
		if gn.b.state != "building" and gl.b.state != "building": break
	_check(saw_wood and gn.b.state == "done" and int(gn.b.done) == build.gate_stone(gn) and int(gn.b.wood) == build.gate_timber(gn), "the stone base and arch go up, then timber comes from the yard for the pavilion: the north gate is built (%d stone, %d timber)" % [int(gn.b.done), int(gn.b.wood)])
	player.position = Vector3(gn.x, height_at(gn.x, gn.z), gn.z); target = player.position; dist = 30.0; pitch = -0.32
	for yy in [0.3, 0.3 + PI]:   # (from inside, then from outside: the urn wall)
		yaw = yy; _place_camera(); await get_tree().process_frame; await _shot("hwaseong_gate_built" if yy < 1 else "hwaseong_gate_outside")
	for k in 1200:
		_process(1.0 / 30.0)
		if talk_box_open(): box.skip()
		if gl.b.state == "fallen": break
	_check(gl.b.state == "fallen" and gn.b.state == "done", "the gate standing on its own falls; the King's gate on the wall stands")
	_toggle_map()
	# watchtowers: their settings; one with arched windows and a pavilion; a brick one with flat-topped windows and no pavilion (it cracks over them)
	if not map_view: _toggle_map()
	await get_tree().process_frame
	if box.visible: box.skip()
	build.selected.clear(); build.psel.clear()
	var ew: Array = plan.seg_ends(plan.walls[0], 0)
	var tq1: Vector2 = (ew[0] as Vector2).lerp(ew[1], 0.35); var tq2: Vector2 = (ew[0] as Vector2).lerp(ew[1], 0.7)
	plan.parts.append({"kind": "tower", "x": tq1.x, "z": tq1.y, "size": 1.0, "mat": "stone", "king": false}); var t1: Dictionary = plan.parts.back(); t1.merge(plan.TOWER.duplicate())
	plan.parts.append({"kind": "tower", "x": tq2.x, "z": tq2.y, "size": 1.0, "mat": "brick", "king": false}); var t2: Dictionary = plan.parts.back(); t2.merge(plan.TOWER.duplicate())
	t1.win = 2.0; t1.h = 9.0; t2.win = 2.0; t2.win_top = "flat"; t2.roof = "no"
	for c in plan.panel_box.get_children(): c.free()
	plan._part_panel(t1)
	var texts := ""
	for c in plan.panel_box.find_children("*", "", true, false):
		if c is Label or c is Button: texts += c.text + " | "
	_check(texts.contains("높이") and texts.contains("총안") and texts.contains("창 · windows") and texts.contains("창 위") and texts.contains("누각"), "a watchtower's settings: height, gun holes, windows, arched or flat window tops, a pavilion on top")
	for c in plan.panel_box.get_children(): c.free()
	t1.h = 4.0
	_check(plan.problems().has(S.plan.review.tower_low), "a watchtower lower than the wall: the stonemason says you can't see over it")
	t1.h = 9.0
	_check(not plan.problems().has(S.plan.review.tower_low) and plan.problems().has(S.plan.review.flat_windows), "flat-topped windows: he warns they'll crack")
	_check(plan.part_cost(t1) > plan.part_cost(t2), "the taller tower with a pavilion costs more (%s냥 vs %s냥)" % [_n(plan.part_cost(t1)), _n(plan.part_cost(t2))])
	for q in [t1, t2]:
		for i in build.part_cells(q): changed[i] = "p"; _sink(i)
	timber = 200; money = 2000000; plan.redraw()
	if tool != "build": await _finger(tool_bs.build)
	await _tap_world(tq1); await _tap_world(tq2)
	_check(build.psel.size() == 2 and cost_l.text.contains("망루 2"), "쌓기: tap two watchtowers to pick them (%s)" % cost_l.text.replace("\n", " "))
	var tt := timber
	await _finger(order_b)
	_check(box.ko_text.begins_with("망루를") and box.choice("쌓다") != null, "명령하기: 망루를 ___")
	await _finger(box.choice("쌓다")); await get_tree().process_frame; await _finger(box.choice("쌓아라"))
	while box.visible: await _finger(box.next_b)
	_check(t1.has("b") and t2.has("b") and timber == tt - build.part_timber(t1) - build.part_timber(t2), "both start; timber paid: the pavilion's, and the kilns for the brick one (%d)" % (tt - timber))
	_toggle_map()
	var rt: Array = build.part_rect(t1); var tc: Vector2 = rt[0]; var tout: Vector2 = tc - tq1
	var mid_t: Vector2 = (tq1 + tq2) / 2 + tout.normalized() * 2.0
	player.position = Vector3(mid_t.x, 0, mid_t.y); player.position.y = height_at(mid_t.x, mid_t.y); target = player.position
	yaw = atan2(tout.x, tout.y) + 0.5; pitch = -0.32; dist = 30.0; _place_camera()   # (from outside the wall, looking along it at both towers)
	var saw_t := false; var t2_wood := false
	for k in 60000:
		_process(1.0 / 30.0)
		if talk_box_open(): box.skip()
		if t2.b.get("stage", "") == "wood": t2_wood = true
		if not saw_t and t1.b.get("stage", "") == "wood": saw_t = true; await get_tree().process_frame; await _shot("hwaseong_tower_body")
		if t1.b.state != "building" and t2.b.state != "building": break
	_check(saw_t and t1.b.state == "done" and int(t1.b.wood) == build.gate_timber(t1), "the body rises, then the pavilion goes up on top: built")
	_check(not t2_wood and t2.b.state in ["done", "cracked"], "no pavilion: the brick tower is done when its body is")
	var hud_c: CanvasItem = order_b.get_parent().get_parent() as CanvasItem
	var to2 := tout.normalized(); var al2: Vector2 = ((ew[1] as Vector2) - (ew[0] as Vector2)).normalized()
	for vv in [[t1, 1.0], [t2, -1.0]]:   # (each tower up close from outside, a little to one side; the HUD hidden for the picture)
		var rq: Array = build.part_rect(vv[0]); var cq: Vector2 = rq[0]
		player.position = Vector3(cq.x, height_at(cq.x, cq.y), cq.y); target = player.position
		var cam_dir: Vector2 = (to2 + al2 * 0.6 * float(vv[1])).normalized(); yaw = atan2(cam_dir.x, cam_dir.y); pitch = -0.22; dist = 12.0; _place_camera()
		if hud_c: hud_c.visible = false
		await get_tree().process_frame; await _shot("hwaseong_tower_built" if vv[1] > 0 else "hwaseong_tower_flat")
		if hud_c: hud_c.visible = true
	for k in 1500:
		_process(1.0 / 30.0)
		if talk_box_open(): box.skip()
		if t2.b.state == "cracked": break
	_check(t2.b.state == "cracked" and t2.b.get("why", "") == "flat" and t1.b.state == "done", "the flat-topped windows crack over the top; the arched ones hold")
	await get_tree().process_frame; await _shot("hwaseong_tower_cracked")
	_toggle_map()
	# floodgates: the two at the crossings; one arched with grates and a pavilion, one flat-topped with neither (the stonemason warns; it cracks)
	if not map_view: _toggle_map()
	await get_tree().process_frame
	if box.visible: box.skip()
	build.selected.clear(); build.psel.clear()
	var fgs: Array = plan.parts.filter(func(p): return p.kind == "floodgate")
	var f1: Dictionary = fgs[0]; var f2: Dictionary = fgs[1]
	f2.top = "flat"; f2.grates = "no"; f2.roof = "no"
	for c in plan.panel_box.get_children(): c.free()
	plan._part_panel(f1)
	var ftexts := ""
	for c in plan.panel_box.find_children("*", "", true, false):
		if c is Label or c is Button: ftexts += c.text + " | "
	for c in plan.panel_box.get_children(): c.free()
	_check(ftexts.contains("물길 · water passages") and ftexts.contains("홍예") and ftexts.contains("쇠창살") and ftexts.contains("누각"), "a floodgate's settings: how many passages, arched or flat, iron grates, a pavilion")
	_check(plan.problems().has(S.plan.review.no_grates) and plan.problems().has(S.plan.review.flood_flat) and not plan.problems().has(S.plan.review.stream), "no grates and flat tops: the stonemason warns about both (and the crossings are covered)")
	mounds.append({"x": f1.x + 12.0, "z": f1.z + 12.0, "amt": 80}); earth += 80; mounds_dirty = true
	money = 2000000; timber = 200; var fe0 := earth
	if tool != "build": await _finger(tool_bs.build)
	await _tap_world(Vector2(f1.x, f1.z)); await _tap_world(Vector2(f2.x, f2.z))
	_check(build.psel.size() == 2 and cost_l.text.contains("수문 2"), "쌓기: tap both floodgates (%s)" % cost_l.text.replace("\n", " "))
	await _finger(order_b)
	_check(box.ko_text.begins_with("수문을"), "명령하기: 수문을 ___")
	await _finger(box.choice("쌓다")); await get_tree().process_frame; await _finger(box.choice("쌓아라"))
	var heard_f := ""
	while box.visible: heard_f += box.ko_text; await _finger(box.next_b)
	_check(f1.has("b") and f1.b.stage == "dam" and heard_f.contains("물막이를"), "they start with a cofferdam: 먼저 물막이를 쌓아 물길을 돌리겠습니다")
	_toggle_map()
	var fs1: Array = build.stream_at(Vector2(f1.x, f1.z)); var fdn: Vector2 = fs1[1]
	player.position = Vector3(f1.x, 0, f1.z) + Vector3(fdn.x, 0, fdn.y) * 10.0; player.position.y = height_at(player.position.x, player.position.z); target = player.position
	yaw = atan2(fdn.x, fdn.y); pitch = -0.3; dist = 16.0; _place_camera()
	var shot_dam := false; var f2_wood := false
	for k in 80000:
		_process(1.0 / 30.0)
		if talk_box_open(): box.skip()
		if f2.b.get("stage", "") == "wood": f2_wood = true
		if not shot_dam and f1.b.get("stage", "") == "stone" and int(f1.b.done) > build.gate_stone(f1) / 2: shot_dam = true; await get_tree().process_frame; await _shot("hwaseong_flood_building")
		if f1.b.state != "building" and f2.b.state != "building": break
	_check(earth <= fe0 - 2 * int(S.build.dam_units) * int(S.build.dam_earth), "the dams take earth from the mounds (%d used)" % (fe0 - earth))
	_check(f1.b.state == "done" and f1.b.get("dam_gone", false) and int(f1.b.wood) == build.gate_timber(f1), "dam, then piers and arches, then the pavilion; the dam comes down: built")
	_check(not f2_wood and f2.b.state in ["done", "cracked"], "no pavilion: the second is done when its stone is")
	var hud_f: CanvasItem = order_b.get_parent().get_parent() as CanvasItem
	player.position = Vector3(f1.x, 0, f1.z) + Vector3(fdn.x, 0, fdn.y) * 4.0; player.position.y = height_at(player.position.x, player.position.z); target = player.position
	yaw = atan2(fdn.x, fdn.y) + 0.4; pitch = -0.18; dist = 14.0; _place_camera()
	hud_f.visible = false; await get_tree().process_frame; await _shot("hwaseong_flood_built"); hud_f.visible = true
	for k in 1500:
		_process(1.0 / 30.0)
		if talk_box_open(): box.skip()
		if f2.b.state == "cracked": break
	_check(f2.b.state == "cracked" and f2.b.get("why", "") == "flat", "the flat-topped floodgate cracks over its passages")
	# a wall across the stream with no floodgate: the water backs up and washes it out
	_toggle_map()
	await get_tree().process_frame
	if box.visible: box.skip()
	var wsl: Array = D.stream[0]; var wsi := 110
	var wsp := Vector2(wsl[wsi][0], wsl[wsi][1]); var wsd := (Vector2(wsl[wsi + 1][0], wsl[wsi + 1][1]) - wsp).normalized(); var wsx := Vector2(-wsd.y, wsd.x)
	plan.walls.append({"pts": [wsp - wsx * 9.0, wsp + wsx * 9.0], "closed": false, "segs": [plan.DEFAULT.duplicate()]})
	var wx: Dictionary = plan.walls.back(); var wxi: int = plan.walls.size() - 1
	for i in build._seg_cells(wx, 0): changed[i] = "p"; _sink(i)
	plan.redraw(); build.selected.clear(); build.psel.clear(); build.selected.append([wxi, 0])
	await _finger(order_b); await _finger(box.choice("쌓다")); await get_tree().process_frame; await _finger(box.choice("쌓아라"))
	var heard_w := ""
	while box.visible: heard_w += box.ko_text; await _finger(box.next_b)
	_check(heard_w.contains("수문이 없습니다") and wx.segs[0].has("b"), "a wall across the stream with no floodgate: the foreman warns, it goes up anyway")
	_toggle_map()
	for k in 40000:
		_process(1.0 / 30.0)
		if talk_box_open(): box.skip()
		if wx.segs[0].has("b") and wx.segs[0].b.state == "fallen": break
	_check(wx.segs[0].b.state == "fallen" and wx.segs[0].b.get("why", "") == "stream", "the water backs up behind it and washes it out")
	plan.walls.remove_at(wxi); plan.redraw()
	_toggle_map()
	_toggle_map()
	# saved with everything else
	save_game()
	var copy2: Node3D = load("res://missions/fortress/hwaseong.tscn").instantiate(); copy2.reloaded = true; get_tree().root.add_child(copy2)
	await get_tree().process_frame
	_check(copy2.plan.walls[0].segs[0].has("b") and copy2.plan.walls[0].segs[0].b.state == "done", "the built wall is saved too")
	_check(copy2.plan.parts.any(func(p): return p.king and p.key == "north" and p.has("b") and p.b.state == "done"), "and the built gate")
	_check(copy2.plan.parts.any(func(p): return p.kind == "tower" and p.get("win_top", "") == "flat" and p.get("roof", "") == "no" and p.has("b") and p.b.state == "cracked"), "and the towers, with their settings")
	_check(copy2.plan.walls.size() == plan.walls.size() and copy2.plan.walls[0].pts.size() == plan.walls[0].pts.size() and copy2.plan.parts.size() == plan.parts.size() and copy2.plan.walls[0].closed, "the plan is saved: walls, their settings, the parts")
	copy2.queue_free(); await get_tree().process_frame
	_toggle_map()
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)
