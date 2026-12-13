extends Node3D
## The plan, drawn: a see-through blueprint model of the walls and parts standing in place (what's already being built shows
## as the real thing instead), the surveyors' stakes and string along each line, the points you can drag, the King's gates
## named, and the line under your finger while you sketch. It reads the plan and changes nothing.

const Planning = preload("res://missions/fortress/planning.gd")
const V: float = preload("res://missions/fortress/construction_meshes.gd").V   # (gates, towers and floodgates: their heights, brought to the land's quarter)
var plan: Planning
var font: Font
var ghost: MeshInstance3D
var survey: MeshInstance3D
var handles: MultiMesh
var handles_mi: MultiMeshInstance3D
var labels: Array = []
var sketch_mi: MeshInstance3D


func setup(planning: Planning, display_font: Font) -> void:
	plan = planning; font = display_font
	ghost = MeshInstance3D.new(); add_child(ghost)
	survey = MeshInstance3D.new(); add_child(survey)
	var sm := StandardMaterial3D.new(); sm.vertex_color_use_as_albedo = true; sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; survey.material_override = sm
	var gm := StandardMaterial3D.new(); gm.vertex_color_use_as_albedo = true; gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED; ghost.material_override = gm; ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cy := CylinderMesh.new(); cy.top_radius = 1.0; cy.bottom_radius = 1.0; cy.height = 0.2; cy.radial_segments = 12
	handles = MultiMesh.new(); handles.transform_format = MultiMesh.TRANSFORM_3D; handles.use_colors = true; handles.mesh = cy
	handles_mi = MultiMeshInstance3D.new(); handles_mi.multimesh = handles; var hm := StandardMaterial3D.new(); hm.vertex_color_use_as_albedo = true; hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.no_depth_test = true; handles_mi.material_override = hm; add_child(handles_mi)


func show_handles(markers: bool, names: bool) -> void:   # the markers (on the map: the parts; in plan mode the points too); the King's gates' names (on the map)
	handles_mi.visible = markers
	for l in labels: l.visible = names


func _box(st: SurfaceTool, c: Vector3, along: Vector3, w: float, h: float, col: Color) -> void:   # a box from its bottom-centre, along a direction
	var d := along.normalized(); var side := Vector3(-d.z, 0, d.x) * w / 2; var half := along / 2
	var p := [c - half - side, c + half - side, c + half + side, c - half + side]
	var up := Vector3(0, h, 0)
	var faces := [[p[0], p[1], p[1] + up, p[0] + up], [p[1], p[2], p[2] + up, p[1] + up], [p[2], p[3], p[3] + up, p[2] + up], [p[3], p[0], p[0] + up, p[3] + up], [p[0] + up, p[1] + up, p[2] + up, p[3] + up]]
	for f in faces:
		for i in [0, 1, 2, 0, 2, 3]: st.set_color(col); st.add_vertex(f[i])


const HURT := Color(0.85, 0.08, 0.05, 0.6)   # damaged by an attack: to mend
const BUILT := Color(0.5, 0.48, 0.45, 0.9)   # (on the map) built and standing: stone grey
const GOING_UP := Color(0.62, 0.55, 0.42, 0.75)   # (on the map) a gate, tower or floodgate being built
const TO_PICK := Color(0.3, 0.6, 1.0, 0.8)   # (on the map, picking what to build) a stretch not built yet: strong blue, so the last one is easy to find

func draw() -> void:   # the walls as a see-through model in place, the surveyors' stakes and string, the parts; the points and the names
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := {"stone": Color(0.5, 0.72, 1.0, 0.2), "brick": Color(1.0, 0.6, 0.5, 0.22), "both": Color(0.5, 0.72, 1.0, 0.2)}   # (blueprint blue, faint: a plan, not a wall)
	var sv := SurfaceTool.new(); sv.begin(Mesh.PRIMITIVE_TRIANGLES)   # the surveyors' stakes and string along each wall's line
	var hcount := 0
	var on_map: bool = plan.view != null and plan.view.map_view   # (the user: on the map, what's built shows solid grey; on the site the real walls stand there instead)
	var wmin: float = 5.0 * plan.view.m_per_px_out() if on_map else 0.0   # (and nothing thinner than a few pixels, or it can't be seen)
	for wi in plan.walls.size():
		var w: Dictionary = plan.walls[wi]
		for k in plan.seg_count(w):
			var s: Dictionary = w.segs[k]; var e := plan.seg_ends(w, k); var a: Vector2 = e[0]; var b: Vector2 = e[1]
			var picked: bool = plan.sel.get("wall", -1) == wi and (plan.scope_all or plan.sel.get("seg", -1) == k)
			var to_build: bool = plan.construction != null and plan.construction.is_picked(wi, k)
			var f0 := 0.0   # (the part already built shows as wall, not plan)
			var sb: Dictionary = plan.record_of(s)
			if sb.get("state", "") in ["building", "stopped", "done", "cracked", "damaged", "repairing"]: f0 = float(sb.done) / maxf(plan.construction.units_of(w, k), 1) if plan.construction.unfinished(sb) else 1.0
			var hurt: bool = sb.get("state", "") == "damaged"   # (an attack damaged it: shown red over the wall, to pick and mend)
			var to_pick: bool = on_map and not plan.on and sb.is_empty() and not to_build   # (the playtest: the one stretch left unbuilt was a faint line nobody could find)
			if hurt: f0 = 0.0
			var ns := maxi(1, ceili(a.distance_to(b) / 5.0))
			for j in ns + 1:   # a stake every 5 m, string between them at knee height
				var q := a.lerp(b, float(j) / ns); var qy: float = plan.ground.height_at(q.x, q.y)
				_box(sv, Vector3(q.x, qy - 0.05, q.y), Vector3(0.04, 0, 0), 0.04, 0.35, Color(0.55, 0.38, 0.22))   # (a stake, 1.2 m real)
				_box(sv, Vector3(q.x, qy + 0.27, q.y), Vector3(0.06, 0, 0), 0.06, 0.05, Color(0.85, 0.2, 0.15))   # (a red rag tied on top)
				if j < ns:
					var q2 := a.lerp(b, float(j + 1) / ns); var y2: float = plan.ground.height_at(q2.x, q2.y)
					var mid3 := Vector3((q.x + q2.x) / 2, (qy + y2) / 2 + 0.2, (q.y + q2.y) / 2)
					_box(sv, mid3, Vector3(q2.x - q.x, 0, q2.y - q.y), 0.02, 0.02, Color(0.93, 0.9, 0.8))
			var n := maxi(1, ceili(a.distance_to(b) / 3.0))
			for j in n:   # in short pieces that follow the ground
				var built_here := (j + 0.5) / n < f0
				if built_here and not on_map: continue
				var p0 := a.lerp(b, float(j) / n); var p1 := a.lerp(b, float(j + 1) / n); var m := (p0 + p1) / 2
				var y := minf(plan.ground.height_at(p0.x, p0.y), plan.ground.height_at(p1.x, p1.y)) - 0.2
				var h := float(s.h) * plan.Q; var t := maxf(float(s.t) * plan.Q, wmin)   # (true to scale, like the people)
				var col: Color = Color(1, 0.85, 0.3, 0.45) if picked else (Color(1, 0.55, 0.1, 0.5) if to_build else (HURT if hurt else (BUILT if built_here else (TO_PICK if to_pick else cols[s.mat]))))
				var along := Vector3(p1.x - p0.x, 0, p1.y - p0.y)
				if s.mat == "both" and not (picked or to_build or hurt or built_here or to_pick):
					_box(st, Vector3(m.x, y, m.y), along, t, h * 0.55, cols.stone); _box(st, Vector3(m.x, y + h * 0.55, m.y), along, t, h * 0.45, cols.brick)
				else: _box(st, Vector3(m.x, y, m.y), along, t, h, col)
				if s.parapet != "none" and not built_here:   # merlons along the top, a gap (gun hole) every few metres
					var gap := float(s.gap) * plan.Q; var L := p0.distance_to(p1); var cnt := maxi(1, floori(L / gap))
					for q in cnt:
						var mid := p0.lerp(p1, (q + 0.5) / cnt); var dd := (p1 - p0).normalized()
						var sides := [1.0] if s.parapet == "out" else [1.0, -1.0]
						for sg in sides:
							var off: Vector2 = Vector2(-dd.y, dd.x) * (t / 2 - 0.1) * sg
							_box(st, Vector3(mid.x + off.x, y + h, mid.y + off.y), Vector3(dd.x, 0, dd.y) * gap * 0.6, 0.18, 0.35 * V, col.darkened(0.1))
	for i in plan.parts.size():   # parts: a gate is a block with a passage, a tower a taller block, a floodgate a low block of arches
		var p: Dictionary = plan.parts[i]; var c := Vector3(p.x, plan.ground.height_at(p.x, p.z) - 0.2, p.z)
		var rec: Dictionary = plan.record_of(p); var hurt_p: bool = rec.get("state", "") == "damaged"
		if plan.locked(p) and not hurt_p and not on_map: continue   # (being built, or built: the real thing stands there; damaged: shown red over it)
		var col := Color(1, 0.85, 0.3, 0.5) if plan.sel.get("part", -1) == i else (Color(1, 0.55, 0.1, 0.5) if plan.construction != null and plan.construction.is_picked_part(p) else (HURT if hurt_p else (Color(0.5, 0.72, 1.0, 0.3) if not plan.loose(p) else (Color(0.9, 0.88, 0.8, 0.22) if plan.only_a_spot(p) else Color(0.95, 0.2, 0.15, 0.5)))))
		if plan.locked(p) and not hurt_p and plan.sel.get("part", -1) != i and not plan.construction.is_picked_part(p): col = GOING_UP if rec.get("state", "") in ["building", "stopped"] else BUILT   # (not picked: built grey, going up tan)
		var sz := float(p.size)
		var dir := plan.wall_dir_near(Vector2(p.x, p.z))
		match p.kind:
			"gate":
				for sgn in [-1, 1]: _box(st, c + Vector3(dir.x, 0, dir.y) * sgn * 1.6 * sz, Vector3(dir.x, 0, dir.y) * 1.6 * sz, 3.0 * sz, 2.2 * sz * V, col)
				_box(st, c + Vector3(0, 2.2 * sz * V, 0), Vector3(dir.x, 0, dir.y) * plan.Construction.GATE_L * sz, 3.2 * sz, 1.0 * sz * V, col.darkened(0.25))   # (the gatehouse roof)
			"tower":   # jutting out from the wall's outer face, as tall as it's set
				var tc := c
				if plan.construction != null:
					var rr: Array = plan.construction.part_rect(p); tc = Vector3(rr[0].x, c.y, rr[0].y)
				_box(st, tc, Vector3(dir.x, 0, dir.y) * 3.0 * sz, 2.8 * sz, float(p.get("h", 8.0)) * plan.Q, col)
			"floodgate":   # its piers across the water, the deck over them
				var n := int(p.get("arches", 5.0)); var span := plan.flood_span(p); var d3 := Vector3(dir.x, 0, dir.y)
				for q in n + 1: _box(st, c + d3 * (-span / 2 + 0.275 * sz + q * 1.85 * sz), d3 * 0.55 * sz, 3.0 * sz, 1.8 * sz * V, col)
				_box(st, c + Vector3(0, 1.8 * sz * V, 0), d3 * span, 3.0 * sz, 0.5 * sz * V, col)
			"shed":   # a long low hut: posts and a thatched roof
				_box(st, c, Vector3(plan.Construction.SHED_L * sz, 0, 0), plan.Construction.SHED_D * sz, 0.9 * V, col)
			"market":   # its square, and the two rows of stalls along its street
				var L := plan.Construction.MARKET_L * sz; var D := plan.Construction.MARKET_D * sz
				_box(st, c, Vector3(L, 0, 0), D, 0.1, col)
				for sg in [-1, 1]: _box(st, c + Vector3(0, 0, sg * D * 0.3), Vector3(L * 0.9, 0, 0), D * 0.25, 0.8 * V, col.darkened(0.2))
	ghost.mesh = st.commit()
	survey.mesh = sv.commit()
	draw_handles(); _draw_labels()


func draw_handles() -> void:   # the points you can drag, sized to stay the same on the screen
	var r: float = 9.0 * plan.view.m_per_px() if plan.view.map_view else 0.6
	var pts: Array = []
	for wi in plan.walls.size():
		if not plan.on: continue
		for pi in plan.walls[wi].pts.size(): pts.append([plan.walls[wi].pts[pi], Color(1, 0.85, 0.3) if plan.sel.get("wall", -1) == wi else Color(1, 1, 1), 1.0])
	if plan.view.map_view:   # the parts, as markers you can find on the map: gold gates, orange towers, blue floodgates; red if off the walls (the King's spots with no wall yet: pale)
		var kc := {"gate": Color(0.95, 0.75, 0.2), "tower": Color(0.95, 0.5, 0.15), "floodgate": Color(0.25, 0.65, 1.0), "market": Color(0.45, 0.85, 0.35), "shed": Color(0.75, 0.55, 0.35)}
		for i in plan.parts.size():
			var p: Dictionary = plan.parts[i]
			var big := 1.5; var col: Color = Color(1, 1, 0.6) if plan.sel.get("part", -1) == i else (kc[p.kind] if not plan.loose(p) else (Color(0.85, 0.8, 0.65) if plan.only_a_spot(p) else Color(0.95, 0.2, 0.15)))
			if not plan.on and plan.construction != null:   # (picking what to build: picked orange like the stretches, built grey, going up tan, the rest still to pick in their colour)
				if plan.construction.is_picked_part(p): col = Color(1, 0.55, 0.1); big = 2.2   # (bigger: a tower's marker is orange too)
				elif plan.locked(p): col = Color(GOING_UP if plan.record_of(p).get("state", "") in ["building", "stopped"] else BUILT, 1.0)
			pts.append([Vector2(p.x, p.z), col, big])
	handles.instance_count = pts.size()
	for i in pts.size():
		var p: Vector2 = pts[i][0]; var rr: float = r * float(pts[i][2])
		handles.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(rr, 1, rr)), Vector3(p.x, plan.ground.height_at(p.x, p.y) + 2.5, p.y)))
		handles.set_instance_color(i, pts[i][1])


func _draw_labels() -> void:   # the King's gates, named
	if not labels.is_empty(): return
	for p in plan.parts:
		if not p.king: continue
		var l := Label3D.new(); l.text = "%s\n%s" % [p.ko, String(p.en).split(",")[0]]; l.font = font; l.font_size = 96; l.outline_size = 18
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true; l.fixed_size = true; l.pixel_size = 0.00045; l.offset = Vector2(0, 150)   # (above its marker, not on it)
		l.position = Vector3(p.x, plan.ground.height_at(p.x, p.z) + 6.0, p.z); add_child(l); labels.append(l)


func draw_sketch() -> void:   # the line under your finger while you draw
	if sketch_mi == null:
		sketch_mi = MeshInstance3D.new(); var m := StandardMaterial3D.new(); m.albedo_color = Color(1, 0.9, 0.4); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.no_depth_test = true
		sketch_mi.material_override = m; add_child(sketch_mi)
	if plan.sketch.size() < 2: sketch_mi.mesh = null; return
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var w: float = 4.0 * plan.view.m_per_px()
	for i in plan.sketch.size() - 1:
		var a := plan.sketch[i]; var b := plan.sketch[i + 1]; var d := (b - a).normalized(); var s := Vector2(-d.y, d.x) * w
		var y := 3.0
		var q := [Vector3(a.x - s.x, plan.ground.height_at(a.x, a.y) + y, a.y - s.y), Vector3(b.x - s.x, plan.ground.height_at(b.x, b.y) + y, b.y - s.y), Vector3(b.x + s.x, plan.ground.height_at(b.x, b.y) + y, b.y + s.y), Vector3(a.x + s.x, plan.ground.height_at(a.x, a.y) + y, a.y + s.y)]
		for k in [0, 1, 2, 0, 2, 3]: st.add_vertex(q[k])
	sketch_mi.mesh = st.commit()
