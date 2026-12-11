extends Node3D
## Planning the fortress (the user's design): on the map, draw the walls and place gates, watchtowers and floodgates.
## The King's four gates are already marked (north the biggest); walls should join them into a ring.
## Drawing: with 성벽 chosen, sketch a wall with your finger; it becomes a line of points. Drag a point to move it, tap the
## line to add a point there, finish on the first point to close the loop; ends snap onto gates and other walls.
## Tap a stretch of wall (or a part) to set it: every wall setting from the user's notes (height, thickness, material,
## brick pattern, parapet and its frequency; length and the loop come from the drawing). Parts placed on a wall snap to the
## middle of that stretch; a part standing on its own will fall. The master stonemason reviews it in Korean, then the
## trench can be marked along it (cut where things grow, drain the mud, dig the rest).

var site: Node3D
var notes: Node                 # the site's notes (set before setup)
const Treasury = preload("res://missions/fortress/treasury.gd")
var treasury: Treasury          # money (set before setup)
const Ground = preload("res://missions/fortress/ground.gd")
var ground: Ground              # the land (set before setup)
const MapPlayer = preload("res://missions/fortress/map_player.gd")
var view: MapPlayer             # the camera and the map (set before setup)
const Groundworks = preload("res://missions/fortress/groundworks.gd")
var groundworks: Groundworks     # marking the trench (set before setup)
var stores: Node3D              # timber, earth (set before setup)
var walls: Array = []          # {pts: [Vector2], closed: bool, segs: [settings]}: settings per stretch (pts[k] → pts[k+1])
var parts: Array = []          # {kind: gate / tower / floodgate, x, z, size, mat, king: bool, key, ko}
var tool := ""                 # "", wall, gate, tower, floodgate, delete
var sel := {}                  # {wall, seg} or {part}
var scope_all := false         # settings change the whole wall, not just the stretch
var history: Array = []        # undo
var next_id := 0               # each wall, stretch and part has an id (saved): Construction keeps its records by it, undo keeps the live ones by it
var legacy_built := {}         # (an old save had the building records inside the plan: id → record, for Construction to take)
var sketch := PackedVector2Array()
var drag := {}                 # {wall, pt}: a point being moved
var pressing := false
var press_at := Vector2.ZERO
var moved := false
var ghost: MeshInstance3D
var survey: MeshInstance3D
var handles: MultiMesh
var labels: Array = []
var bar: Control
var panel: PanelContainer
var panel_box: VBoxContainer
var info_l: Label
var tool_bs := {}
var mode_b: Button
var on := false                # plan mode (vs. the work tools)
const SNAP_PX := 28.0
const DEFAULT := {"h": 5, "t": 6, "mat": "stone", "pattern": 0, "parapet": "out", "gap": 3}   # real metres
const Q := 0.25                # real → game metres (a quarter of real size)
const FLOOD := {"arches": 5.0, "top": "arch", "grates": "yes", "roof": "yes"}   # a floodgate's own settings: how many water passages, arched or flat, iron grates in them, a pavilion on top
const TOWER := {"h": 8.0, "win": 0.0, "win_top": "arch", "guns": 3.0, "roof": "yes"}   # a watchtower's own settings (real metres; per face)


func setup(s: Node3D, cl: Control, work_bar: Control) -> void:
	site = s
	for g in ground.D.gates:
		parts.append({"id": _new_id(), "kind": "gate", "x": float(g.x), "z": float(g.z), "size": float(g.size), "mat": "stone", "king": true, "key": g.key, "ko": g.ko, "en": g.en})
	ghost = MeshInstance3D.new(); add_child(ghost)
	survey = MeshInstance3D.new(); add_child(survey)
	var sm := StandardMaterial3D.new(); sm.vertex_color_use_as_albedo = true; sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; survey.material_override = sm
	var gm := StandardMaterial3D.new(); gm.vertex_color_use_as_albedo = true; gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED; ghost.material_override = gm; ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cy := CylinderMesh.new(); cy.top_radius = 1.0; cy.bottom_radius = 1.0; cy.height = 0.2; cy.radial_segments = 12
	handles = MultiMesh.new(); handles.transform_format = MultiMesh.TRANSFORM_3D; handles.use_colors = true; handles.mesh = cy
	var hi := MultiMeshInstance3D.new(); hi.multimesh = handles; var hm := StandardMaterial3D.new(); hm.vertex_color_use_as_albedo = true; hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.no_depth_test = true; hi.material_override = hm; add_child(hi)
	# the plan bar: shares the bottom of the screen with the work tools; a switch between them
	mode_b = site._button(cl, "설계\nplan", 22, Vector2(110, 96)); mode_b.visible = false; mode_b.pressed.connect(func(): set_on(not on))
	bar = Control.new(); bar.visible = false; bar.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(bar)
	var bg := Panel.new(); var st := StyleBoxTexture.new(); st.texture = load("res://ui/dlg_frame.jpg")
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: st.set_texture_margin(side, 40)
	bg.add_theme_stylebox_override("panel", st); bg.set_anchors_preset(Control.PRESET_FULL_RECT); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bar.add_child(bg)
	var names := {"wall": "성벽\nwall", "gate": "문\ngate", "tower": "망루\ntower", "floodgate": "수문\nfloodgate", "delete": "지우기\ndelete"}
	for k in ["wall", "gate", "tower", "floodgate", "delete"]:
		var b: Button = site._button(bar, names[k], 21, Vector2(120, 96)); tool_bs[k] = b
		b.pressed.connect(func(): tool = "" if tool == k else k; _marks())
	var undo: Button = site._button(bar, "되돌리기\nundo", 20, Vector2(120, 96)); undo.pressed.connect(_undo); tool_bs["_undo"] = undo
	var rev: Button = site._button(bar, "검토\nreview", 22, Vector2(130, 96)); rev.pressed.connect(review); tool_bs["_review"] = rev
	cl.move_child(mode_b, -1)   # (on top of the bar, or the bar's background hides it)
	info_l = Label.new(); info_l.add_theme_font_size_override("font_size", 17); info_l.add_theme_color_override("font_color", Color(0.96, 0.92, 0.82))
	info_l.add_theme_color_override("font_outline_color", Color(0, 0, 0)); info_l.add_theme_constant_override("outline_size", 4); bar.add_child(info_l)
	# the settings panel: whatever you've tapped
	panel = PanelContainer.new(); panel.add_theme_stylebox_override("panel", site._sb("tag.png", 10, Vector4(16, 10, 16, 12))); panel.visible = false; cl.add_child(panel)
	panel_box = VBoxContainer.new(); panel_box.add_theme_constant_override("separation", 6); panel.add_child(panel_box)
	_marks(); redraw()


func layout(r: Vector2, work_bar: Control) -> void:
	mode_b.position = Vector2(8, r.y - 108)
	bar.position = Vector2(0, r.y - 120); bar.size = Vector2(r.x, 120)
	var x := 128.0
	for k in ["wall", "gate", "tower", "floodgate", "delete", "_undo"]: tool_bs[k].position = Vector2(x, 12); x += 126
	tool_bs["_review"].position = Vector2(x, 12); x += 140
	info_l.position = Vector2(x, 12)
	panel.position = Vector2(16, 14)   # (at the top: tall settings stay clear of the tool bar)


func show_bar(map: bool) -> void:   # on the map: the switch; plan mode: this bar instead of the work tools
	mode_b.visible = map
	bar.visible = map and on
	if not map: sel = {}; panel.visible = false
	handles_visible(map)
	if map and on and not site.told.has("plan_intro"):
		site.told.plan_intro = true; site.box.say(site.S.plan.intro, "", site.S.gloss, Callable())


func set_on(v: bool) -> void:
	on = v; mode_b.text = "작업\nwork" if on else "설계\nplan"
	site.bar.visible = view.map_view and not on
	show_bar(view.map_view)
	if not on: tool = ""; sel = {}; panel.visible = false
	_marks()


func handles_visible(v: bool) -> void:
	for c in get_children():
		if c is MultiMeshInstance3D: c.visible = v and on
	for l in labels: l.visible = v


func _marks() -> void:
	for k in tool_bs:
		if k.begins_with("_"): continue
		var b: Button = tool_bs[k]; b.modulate = Color(1.25, 1.15, 0.8) if k == tool else Color(1, 1, 1)
	_info()


# ---------------------------------------------------------------- geometry

func _scr(p: Vector2) -> Vector2:   # a map point on the screen
	return view.cam.unproject_position(Vector3(p.x, ground.height_at(p.x, p.y), p.y))


func _world(at: Vector2) -> Variant:
	var g: Variant = view.ground_hit(at)
	return null if g == null else Vector2(g.x, g.z)


func seg_count(w: Dictionary) -> int:
	return w.pts.size() if w.closed else w.pts.size() - 1


func seg_ends(w: Dictionary, k: int) -> Array:
	return [w.pts[k], w.pts[(k + 1) % w.pts.size()]]


func seg_len(w: Dictionary, k: int) -> float:   # game metres
	var e := seg_ends(w, k); return (e[0] as Vector2).distance_to(e[1])


func _dist_seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a; var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0, 1)
	return p.distance_to(a + ab * t)


func _hit_handle(at: Vector2) -> Dictionary:
	var best := {}; var bd := SNAP_PX
	for wi in walls.size():
		for pi in walls[wi].pts.size():
			var d := _scr(walls[wi].pts[pi]).distance_to(at)
			if d < bd: bd = d; best = {"wall": wi, "pt": pi}
	return best


func _hit_seg(at: Vector2) -> Dictionary:
	var best := {}; var bd := SNAP_PX
	for wi in walls.size():
		var w: Dictionary = walls[wi]
		for k in seg_count(w):
			var e := seg_ends(w, k)
			var d := _dist_seg(at, _scr(e[0]), _scr(e[1]))
			if d < bd: bd = d; best = {"wall": wi, "seg": k}
	return best


func _hit_part(at: Vector2) -> int:
	var best := -1; var bd := SNAP_PX * 1.3
	for i in parts.size():
		var d := _scr(Vector2(parts[i].x, parts[i].z)).distance_to(at)
		if d < bd: bd = d; best = i
	return best


func _snap(p: Vector2, skip_wall := -1, skip_pt := -1) -> Vector2:   # onto a gate or another wall's point, if close on the screen
	var s := _scr(p)
	for part in parts:
		var q := Vector2(part.x, part.z)
		if _scr(q).distance_to(s) < SNAP_PX: return q
	for wi in walls.size():
		for pi in walls[wi].pts.size():
			if wi == skip_wall and pi == skip_pt: continue
			if _scr(walls[wi].pts[pi]).distance_to(s) < SNAP_PX: return walls[wi].pts[pi]
	return p


func _simplify(pts: PackedVector2Array, eps: float) -> Array:   # Ramer–Douglas–Peucker: a sketch becomes a few points
	if pts.size() < 3: return Array(pts)
	var dmax := 0.0; var idx := 0
	for i in range(1, pts.size() - 1):
		var d := _dist_seg(pts[i], pts[0], pts[pts.size() - 1])
		if d > dmax: dmax = d; idx = i
	if dmax <= eps: return [pts[0], pts[pts.size() - 1]]
	var a := _simplify(pts.slice(0, idx + 1), eps); var b := _simplify(pts.slice(idx), eps)
	a.pop_back(); return a + b


# ---------------------------------------------------------------- input (only on the map, in plan mode)

func input(e: InputEvent) -> bool:   # true if it used the event
	if not (on and view.map_view) or site.box.visible: return false
	if view.touches.size() >= 2: sketch.clear(); drag = {}; pressing = false; return false   # (two fingers: zoom / slide)
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed: _press(e.position)
		else: _release(e.position)
		return tool != ""   # (no tool: one finger still slides the map; a tap selects)
	if e is InputEventMouseMotion and pressing:
		_move(e.position); return tool == "wall" or not drag.is_empty()
	return false


func _press(at: Vector2) -> void:
	pressing = true; press_at = at; moved = false; sketch.clear(); drag = {}
	if tool == "wall":
		var h := _hit_handle(at)
		if not h.is_empty():
			if _refuse_wall(walls[h.wall]): return
			drag = h; _save_undo(); return
		var w: Variant = _world(at)
		if w != null: sketch.append(w)


func _move(at: Vector2) -> void:
	if at.distance_to(press_at) > 12.0: moved = true
	if not drag.is_empty():   # moving a point
		var w: Variant = _world(at)
		if w != null: walls[drag.wall].pts[drag.pt] = w; redraw()
		return
	if tool == "wall" and not sketch.is_empty():
		var w: Variant = _world(at)
		if w != null and (w as Vector2).distance_to(sketch[sketch.size() - 1]) > 0.8: sketch.append(w); _draw_sketch()


func _release(at: Vector2) -> void:
	pressing = false
	var tap := not moved and at.distance_to(press_at) < 12.0   # (a loop drawn back to where it began isn't a tap)
	if not drag.is_empty():
		var wall: Dictionary = walls[drag.wall]
		wall.pts[drag.pt] = _snap(wall.pts[drag.pt], drag.wall, drag.pt)
		if not wall.closed and wall.pts.size() >= 3 and (drag.pt == 0 or drag.pt == wall.pts.size() - 1):   # an end dragged onto the other end: the loop closes
			if wall.pts[0].distance_to(wall.pts[wall.pts.size() - 1]) < 0.5: wall.pts.pop_back(); wall.closed = true; wall.segs.resize(wall.pts.size()); wall.segs[wall.pts.size() - 1] = _copy_seg(DEFAULT)
		drag = {}; redraw(); _changed(); return
	if tool == "wall" and not tap and sketch.size() >= 2:
		_finish_sketch(); return
	sketch.clear(); _draw_sketch()
	if not tap: return
	# a tap
	match tool:
		"gate", "tower", "floodgate": _place(tool, at)
		"delete": _delete_at(at)
		_:
			if tool == "wall":   # tap on the line: a new point there
				var s := _hit_seg(at)
				if not s.is_empty():
					if _refuse_wall(walls[s.wall]): return
					_save_undo(); var w: Dictionary = walls[s.wall]; var p: Variant = _world(at)
					if p != null:
						w.pts.insert(s.seg + 1, p); w.segs.insert(s.seg + 1, _copy_seg(w.segs[s.seg]))
						sel = {"wall": s.wall, "seg": s.seg}; redraw(); _changed(); _panel(); return
			_select(at)


func _finish_sketch() -> void:   # the finger's path becomes a wall: simplified to points, ends snapped, closed if it ends where it began
	var eps: float = 10.0 * view.m_per_px()
	var pts := _simplify(sketch, maxf(eps, 1.0))
	sketch.clear(); _draw_sketch()
	if pts.size() < 2: return
	_save_undo()
	var closed := false
	if pts.size() >= 3 and _scr(pts[0]).distance_to(_scr(pts[pts.size() - 1])) < SNAP_PX * 1.6: pts.pop_back(); closed = true
	for k in pts.size():   # every corner near a gate (or another wall's point) goes onto it
		pts[k] = _snap(pts[k])
	# drawn on from the end of an open wall: it carries that wall on
	for w in walls:
		if w.closed or wall_locked(w): continue   # (a wall that's being built keeps its line: this one starts a new wall)
		if (w.pts[w.pts.size() - 1] as Vector2).distance_to(pts[0]) < 0.01:
			for k in range(1, pts.size()): w.pts.append(pts[k]); w.segs.append(_copy_seg(w.segs[w.segs.size() - 1]))
			if (w.pts[0] as Vector2).distance_to(w.pts[w.pts.size() - 1]) < 0.01 and w.pts.size() > 3: w.pts.pop_back(); w.closed = true; w.segs.resize(w.pts.size()); w.segs[w.pts.size() - 1] = _copy_seg(w.segs[0])
			sel = {"wall": walls.find(w), "seg": w.segs.size() - 1 if not w.closed else 0}; redraw(); _changed(); _panel(); return
	var segs: Array = []
	for k in (pts.size() if closed else pts.size() - 1): segs.append(_copy_seg(DEFAULT))
	walls.append({"id": _new_id(), "pts": pts, "closed": closed, "segs": segs})
	sel = {"wall": walls.size() - 1, "seg": 0}; redraw(); _changed(); _panel()


func _place(kind: String, at: Vector2) -> void:   # tapped on a wall: it sits in the middle of the wall, right there; anywhere else: where you tapped
	var p: Variant = _world(at)
	if p == null: return
	var s := _hit_seg(at)
	if s.is_empty() and not sel.is_empty():   # (something's selected: a tap on empty ground just closes its panel)
		sel = {}; redraw(); _panel(); return
	if kind == "floodgate":   # near where a wall crosses the stream: it goes right over the water
		var best: Variant = null; var bd: float = maxf(15.0, 50.0 * view.m_per_px())
		for h in _crosses_stream():
			if (h as Vector2).distance_to(p) < bd: bd = (h as Vector2).distance_to(p); best = h
		if best != null: p = best; s = {}
	if not s.is_empty():
		var e := seg_ends(walls[s.wall], s.seg); var a: Vector2 = e[0]; var b: Vector2 = e[1]
		var t := clampf(((p as Vector2) - a).dot(b - a) / maxf((b - a).length_squared(), 0.0001), 0, 1); p = a + (b - a) * t
	_save_undo()
	parts.append({"id": _new_id(), "kind": kind, "x": p.x, "z": p.y, "size": 1.0, "mat": "stone", "king": false})
	if kind == "tower": parts.back().merge(TOWER.duplicate())
	if kind == "floodgate": parts.back().merge(FLOOD.duplicate())
	sel = {"part": parts.size() - 1}; redraw(); _changed(); _panel()


func _delete_at(at: Vector2) -> void:   # a part (not the King's gates), a point, or a whole wall
	var pk := _hit_part(at)
	if pk >= 0 and parts[pk].king: return   # (tapping the King's gate does nothing: not the gate, not the wall corner on it)
	if pk >= 0 and locked(parts[pk]): notes.announce("That's being built (or built): it stays."); return
	var h := _hit_handle(at)
	if not h.is_empty():
		if _refuse_wall(walls[h.wall]): return
		_save_undo(); var w: Dictionary = walls[h.wall]
		w.pts.remove_at(h.pt)
		if w.segs.size() > 0: w.segs.remove_at(mini(h.pt, w.segs.size() - 1))
		if w.pts.size() < 2 or (w.closed and w.pts.size() < 3): walls.erase(w)
		elif w.closed and w.segs.size() != w.pts.size(): w.segs.resize(w.pts.size())
		sel = {}; redraw(); _changed(); _panel(); return
	var pi := _hit_part(at)
	if pi >= 0:
		if parts[pi].king: return   # (the King's gates stay)
		_save_undo(); parts.remove_at(pi); sel = {}; redraw(); _changed(); _panel(); return
	var s := _hit_seg(at)
	if not s.is_empty():
		if _refuse_wall(walls[s.wall]): return
		_save_undo(); walls.remove_at(s.wall); sel = {}; redraw(); _changed(); _panel()


func _select(at: Vector2) -> void:
	var pi := _hit_part(at)
	if pi >= 0: sel = {"part": pi}
	else:
		var s := _hit_seg(at)
		sel = s if not s.is_empty() else {}
	redraw(); _panel()


func _save_undo() -> void:
	history.append(var_to_str({"walls": walls, "parts": parts}))
	if history.size() > 40: history.pop_front()


func _undo() -> void:   # the plan goes back a step; the building doesn't: what's built or under way stays exactly as it is
	if history.is_empty(): return
	var d: Dictionary = str_to_var(history.pop_back())
	var now_w := {}; var now_p := {}
	for w in walls: now_w[w.id] = w
	for p in parts: now_p[p.id] = p
	var ws: Array = []
	for w in d.walls:
		var cw: Dictionary = now_w.get(w.id, {}); now_w.erase(w.id)
		if not cw.is_empty() and wall_locked(cw):   # its line can't have changed: keep the live wall, take back the settings of its stretches not built
			for k in cw.segs.size():
				if k < w.segs.size() and not locked(cw.segs[k]): cw.segs[k] = w.segs[k]
			ws.append(cw)
		else: ws.append(w)
	for id in now_w:   # (built after that step was saved)
		if wall_locked(now_w[id]): ws.append(now_w[id])
	var ps: Array = []
	for p in d.parts:
		var cp: Dictionary = now_p.get(p.id, {}); now_p.erase(p.id)
		ps.append(cp if not cp.is_empty() and locked(cp) else p)
	for id in now_p:
		if locked(now_p[id]): ps.append(now_p[id])
	walls = ws; parts = ps; sel = {}
	site.construction.drop_picks()   # (picks point at walls and parts by place in the list: start them over)
	redraw(); _changed(); _panel()


func _new_id() -> int:
	next_id += 1; return next_id


func locked(d: Dictionary) -> bool:   # a stretch or a part being built, or built (fallen ones can be redrawn)
	var b: Dictionary = _rec(d)
	return not b.is_empty() and b.state != "fallen"


func _rec(d: Dictionary) -> Dictionary:   # Construction's record of a stretch or part ({} before Construction is up)
	return site.construction.state_of(d) if site.construction != null else {}


func wall_locked(w: Dictionary) -> bool:   # some of it is being built or built: its line stays
	return w.segs.any(locked)


func _refuse_wall(w: Dictionary) -> bool:   # true (and a note) if this wall's line can't change
	if not wall_locked(w): return false
	notes.announce("That wall is being built (or built): its line stays as it is. Draw a new wall to carry it on.", true)
	return true


func _copy_seg(s: Dictionary) -> Dictionary:   # a new stretch with the same settings (its own id: not the same building record)
	var c := s.duplicate(); c.id = _new_id(); return c


func _changed() -> void:
	site.dirty_save = true; _info()


# ---------------------------------------------------------------- the settings panel

func _panel() -> void:
	for c in panel_box.get_children(): c.queue_free()
	panel.visible = not sel.is_empty() and on and view.map_view
	if not panel.visible: return
	if sel.has("part"): _part_panel(parts[sel.part]); return
	var w: Dictionary = walls[sel.wall]; var s: Dictionary = w.segs[sel.seg]
	_title("성벽 · wall  (%s)" % ("한 바퀴 · loop" if w.closed else "%d개 구간 · stretches" % seg_count(w)))
	_line("길이 · length: 이 구간 %d m · 전체 %d m" % [roundi(seg_len(w, sel.seg) / Q), roundi(_wall_len(w) / Q)])
	_stepper("높이 · height", s, "h", 3, 9, "m")
	_stepper("두께 · thickness", s, "t", 3, 10, "m")
	_options("재료 · material", s, "mat", [["돌", "stone", "stone"], ["벽돌", "brick", "brick"], ["돌+벽돌", "both", "both"]])
	if s.mat != "stone": _options("벽돌 무늬 · brick pattern", s, "pattern", [["一", "rows", 0], ["井", "cross", 1], ["人", "herringbone", 2]])
	_options("여장 · parapet", s, "parapet", [["없음", "none", "none"], ["바깥", "outside", "out"], ["양쪽", "both", "both"]])
	if s.parapet != "none": _stepper("총안 간격 · gun-hole spacing", s, "gap", 2, 6, "m")
	var sc := Button.new(); sc.text = "적용: 성벽 전체 · applies to the whole wall" if scope_all else "적용: 이 구간만 · applies to this stretch"
	sc.add_theme_font_size_override("font_size", 16); sc.pressed.connect(func(): scope_all = not scope_all; _panel()); panel_box.add_child(sc)
	_line("예상 비용 · estimate: %s냥" % Treasury.fmt(roundi(_wall_cost(w))))


func _part_panel(p: Dictionary) -> void:
	var kinds := {"gate": "문 · gate", "tower": "망루 · watchtower", "floodgate": "수문 · floodgate"}
	_title(("%s · %s" % [p.ko, p.en]) if p.king else kinds[p.kind])
	if p.king: _line("전하께서 정하신 자리 · placed by the King")
	_line("성벽에 붙음 · on a wall" if _on_wall(p) else "성벽에 안 붙음: 무너짐 · not on a wall: it will fall")
	_stepper("크기 · size", p, "size", 0.6, 2.0, "×", 0.2)
	_options("재료 · material", p, "mat", [["돌", "stone", "stone"], ["벽돌", "brick", "brick"]])
	if p.kind == "tower":   # the watchtower's own settings (the user's list: height, material, windows, embrasures, a pavilion on top)
		_stepper("높이 · height", p, "h", 5, 14, "m")
		_stepper("총안 · gun holes (a face)", p, "guns", 0, 6, "")
		_stepper("창 · windows (a face)", p, "win", 0, 3, "")
		if float(p.win) > 0: _options("창 위 · window tops", p, "win_top", [["아치", "arch", "arch"], ["평평", "flat", "flat"]])
		_options("누각 · pavilion on top", p, "roof", [["있음", "yes", "yes"], ["없음", "none", "no"]])
	if p.kind == "floodgate":   # the user's list: frequency (how many you place), size, shape
		_stepper("물길 · water passages", p, "arches", 3, 9, "")
		_options("물길 위 · passage tops", p, "top", [["홍예", "arch", "arch"], ["평평", "flat", "flat"]])
		_options("쇠창살 · iron grates", p, "grates", [["있음", "yes", "yes"], ["없음", "none", "no"]])
		_options("누각 · pavilion on top", p, "roof", [["있음", "yes", "yes"], ["없음", "none", "no"]])
	_line("예상 비용 · estimate: %s냥" % Treasury.fmt(part_cost(p)))


func _title(t: String) -> void:   # the heading, and ✕ to close the panel
	var row := HBoxContainer.new(); panel_box.add_child(row)
	var l := Label.new(); l.text = t; l.add_theme_font_size_override("font_size", 22); l.add_theme_font_override("font", site.F_SONG); l.add_theme_color_override("font_color", Color(0.56, 0.16, 0.12))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(l)
	var x := Button.new(); x.text = "✕"; x.custom_minimum_size = Vector2(56, 48); x.add_theme_font_size_override("font_size", 24); row.add_child(x)
	x.pressed.connect(func(): sel = {}; redraw(); _panel())


func _line(t: String) -> void:
	var l := Label.new(); l.text = t; l.add_theme_font_size_override("font_size", 17); l.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); panel_box.add_child(l)


func _stepper(name: String, d: Dictionary, key: String, lo: float, hi: float, unit: String, step := 1.0) -> void:
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 8); panel_box.add_child(row)
	var l := Label.new(); l.text = name; l.custom_minimum_size.x = 210; l.add_theme_font_size_override("font_size", 17); l.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); row.add_child(l)
	for sgn in [-1, 1]:
		var b := Button.new(); b.text = "−" if sgn < 0 else "+"; b.custom_minimum_size = Vector2(52, 44); b.add_theme_font_size_override("font_size", 24)
		b.pressed.connect(func(): _apply_set(d, key, clampf(float(d[key]) + sgn * step, lo, hi)))
		row.add_child(b)
		if sgn < 0:
			var x := snappedf(float(d[key]), 0.1)
			var v := Label.new(); v.text = ("%d %s" % [int(x), unit] if is_equal_approx(x, roundf(x)) else "%s %s" % [str(x), unit]).strip_edges(); v.custom_minimum_size.x = 70; v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_theme_font_size_override("font_size", 20); v.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); row.add_child(v)


func _options(name: String, d: Dictionary, key: String, opts: Array) -> void:   # [korean, english, value]: on one row with its name
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 6); panel_box.add_child(row)
	var l := Label.new(); l.text = name; l.custom_minimum_size.x = 210; l.add_theme_font_size_override("font_size", 17); l.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); row.add_child(l)
	for o in opts:
		var b := Button.new(); b.text = "%s\n%s" % [o[0], o[1]]; b.custom_minimum_size = Vector2(104, 52); b.add_theme_font_size_override("font_size", 15)
		if d[key] == o[2]: b.modulate = Color(1.3, 1.15, 0.6)
		b.pressed.connect(func(): _apply_set(d, key, o[2])); row.add_child(b)


func _apply_set(d: Dictionary, key: String, v: Variant) -> void:   # one stretch, or the whole wall (the stretches not built yet)
	var all := sel.has("wall") and scope_all
	if (all and walls[sel.wall].segs.all(locked)) or (not all and locked(d)):
		notes.announce("That's being built (or built): its settings stay as they are.", true); _panel(); return
	_save_undo()
	if all:
		for s in walls[sel.wall].segs:
			if not locked(s): s[key] = v
	else: d[key] = v
	redraw(); _changed(); _panel()


# ---------------------------------------------------------------- what it costs, what's wrong with it

func _wall_len(w: Dictionary) -> float:
	var t := 0.0
	for k in seg_count(w): t += seg_len(w, k)
	return t


func _wall_cost(w: Dictionary) -> float:   # real metres × height × thickness × the material's rate
	var c: Dictionary = site.S.plan.cost; var t := 0.0
	for k in seg_count(w):
		var s: Dictionary = w.segs[k]; t += seg_len(w, k) / Q * float(s.h) * float(s.t) * float(c[s.mat])
	return t


func part_cost(p: Dictionary) -> int:   # a gate (the King's north and south ones are the big kind), a watchtower (taller costs more; windows and a pavilion add), a floodgate
	var c: Dictionary = site.S.plan.cost; var sz := float(p.size)
	match p.kind:
		"gate": return roundi(float(c.gate_big if p.get("king", false) and p.get("key", "") in ["north", "south"] else c.gate) * sz)
		"floodgate": return roundi(float(c.floodgate) * sz * float(p.get("arches", 5.0)) / 5.0 + float(c.flood_grate) * float(p.get("arches", 5.0)) * sz * (1.0 if p.get("grates", "yes") == "yes" else 0.0) + (float(c.flood_roof) * sz if p.get("roof", "yes") == "yes" else 0.0))
		"tower": return roundi(float(c.tower) * sz * float(p.get("h", 8.0)) / 8.0 + float(c.tower_window) * float(p.get("win", 0.0)) * 3 * sz + (float(c.tower_roof) * sz if p.get("roof", "yes") == "yes" else 0.0))
	return roundi(float(c[p.kind]) * sz)


func total_cost() -> int:
	var t := 0.0
	for w in walls: t += _wall_cost(w)
	for p in parts: t += part_cost(p)
	return roundi(t)


func _info() -> void:
	if info_l == null: return
	var n := 0.0
	for w in walls: n += _wall_len(w)
	info_l.text = "성벽 %d m (실제) · 문 %d\n예상 %s냥\nwall %d m, %d gates · estimate" % [roundi(n / Q), parts.filter(func(p): return p.kind == "gate").size(), Treasury.fmt(total_cost()), roundi(n / Q), parts.filter(func(p): return p.kind == "gate").size()]   # (the King's gates count from the start)


func wall_h_near(q: Vector2) -> float:   # the planned height of the wall where a part sits (real metres)
	var best := 0.0; var bd := 3.0
	for w in walls:
		for k in seg_count(w):
			var e := seg_ends(w, k); var d := _dist_seg(q, e[0], e[1])
			if d < bd: bd = d; best = float(w.segs[k].h)
	return best


func seg_near(q: Vector2) -> Dictionary:   # the stretch a part sits on (its settings), or {}
	var best := {}; var bd := 3.0
	for w in walls:
		for k in seg_count(w):
			var e := seg_ends(w, k); var d := _dist_seg(q, e[0], e[1])
			if d < bd: bd = d; best = w.segs[k]
	return best


func _on_wall(p: Dictionary) -> bool:   # a part touching some wall
	var q := Vector2(p.x, p.z)
	for w in walls:
		for k in seg_count(w):
			var e := seg_ends(w, k)
			if _dist_seg(q, e[0], e[1]) < 3.0: return true
	return false


func _has_loop() -> bool:   # a closed wall, or open walls whose ends join up into a ring
	var parent := {}
	var find := func(f: Callable, x: String) -> String: return x if parent.get(x, x) == x else f.call(f, parent[x])
	for w in walls:
		if w.closed and w.pts.size() >= 3: return true
		var a := "%d,%d" % [roundi(w.pts[0].x), roundi(w.pts[0].y)]; var b := "%d,%d" % [roundi(w.pts[w.pts.size() - 1].x), roundi(w.pts[w.pts.size() - 1].y)]
		var ra: String = find.call(find, a); var rb: String = find.call(find, b)
		if ra == rb: return true
		parent[ra] = rb
	return false


func flood_span(p: Dictionary) -> float:   # how far along the wall a floodgate's passages reach (game metres)
	var sz := float(p.size); var n := float(p.get("arches", 5.0))
	return n * 1.3 * sz + (n + 1) * 0.55 * sz


func has_floodgate_at(h: Vector2) -> bool:   # a floodgate whose passages span this crossing
	return parts.any(func(p): return p.kind == "floodgate" and Vector2(p.x, p.z).distance_to(h) < flood_span(p) / 2 + 1.0)


func seg_crossings(w: Dictionary, k: int) -> Array:   # where this stretch crosses the stream
	var out: Array = []; var line: Array = ground.D.stream[0]; var e := seg_ends(w, k)
	for i in range(line.size() - 1):
		var hit: Variant = Geometry2D.segment_intersects_segment(e[0], e[1], Vector2(line[i][0], line[i][1]), Vector2(line[i + 1][0], line[i + 1][1]))
		if hit != null: out.append(hit)
	return out


func _crosses_stream() -> Array:   # where a wall crosses the stream (game metres)
	var out: Array = []; var line: Array = ground.D.stream[0]
	for w in walls:
		for k in seg_count(w):
			var e := seg_ends(w, k)
			for i in range(line.size() - 1):
				var hit: Variant = Geometry2D.segment_intersects_segment(e[0], e[1], Vector2(line[i][0], line[i][1]), Vector2(line[i + 1][0], line[i + 1][1]))
				if hit != null: out.append(hit)
	return out


func footprint() -> Dictionary:   # cells under the walls (the trench is a little wider than the wall), each with its stretch's thickness
	var cells := {}
	for w in walls:
		for k in seg_count(w):
			var e := seg_ends(w, k); var half := float(w.segs[k].t) * Q / 2.0 + 1.0
			var a: Vector2 = e[0]; var b: Vector2 = e[1]
			var c0 := int(minf(a.x, b.x) / ground.STEP) - 3; var c1 := int(maxf(a.x, b.x) / ground.STEP) + 3
			var r0 := int(minf(a.y, b.y) / ground.STEP) - 3; var r1 := int(maxf(a.y, b.y) / ground.STEP) + 3
			for r in range(maxi(r0, 0), mini(r1, ground.H - 1) + 1):
				for c in range(maxi(c0, 0), mini(c1, ground.W - 1) + 1):
					if _dist_seg(Vector2(c * ground.STEP + ground.STEP / 2, r * ground.STEP + ground.STEP / 2), a, b) <= half: cells[r * ground.W + c] = true
	if site.construction != null:   # and under the gates on the walls: their bases are wider than the wall
		for p in parts:
			if p.kind in ["gate", "tower"] and _on_wall(p):
				for i in site.construction.part_cells(p): cells[i] = true
	return cells


func problems() -> Array:   # what the stonemason will say, in order
	return problem_list().map(func(p): return p[1])


func problem_list() -> Array:   # [english, korean]
	var R: Dictionary = site.S.plan.review; var out: Array = []
	if walls.is_empty(): return [["no walls drawn yet", R.no_walls]]
	if not _has_loop(): out.append(["the walls don't go all the way round (the King asked for a loop)", R.no_loop])
	for p in parts:
		if p.king and not _on_wall(p): out.append(["%s (%s) isn't joined to a wall: it would fall" % [p.ko, String(p.en).split(",")[0]], String(R.gate_loose).replace("{name}", p.ko)])
	if parts.any(func(p): return not p.king and not _on_wall(p)): out.append(["a part stands on its own, off the walls: it would fall", R.part_loose])
	var cross := _crosses_stream()
	if cross.any(func(h): return not has_floodgate_at(h)): out.append(["no floodgate where the wall crosses the stream", R.stream])   # (its arches have to span the water)
	if parts.any(func(p): return p.kind == "floodgate" and p.get("grates", "yes") != "yes"): out.append(["a floodgate has no iron grates: enemies could come in along the stream", R.no_grates])
	if parts.any(func(p): return p.kind == "floodgate" and p.get("top", "arch") == "flat"): out.append(["a floodgate has flat-topped passages with no arches: the stone over them will crack", R.flood_flat])
	if footprint().keys().any(func(i): return ground.kind_of(i) == "m"): out.append(["the wall runs over mud: drain it first", R.mud])
	if walls.any(func(w): return w.segs.any(func(s): return float(s.h) > float(s.t) * 1.3)): out.append(["a stretch is too tall for how thick it is: it could fall over", R.thin])
	if parts.any(func(p): return p.kind == "tower" and _on_wall(p) and float(p.get("h", 8.0)) <= wall_h_near(Vector2(p.x, p.z))): out.append(["a watchtower is no taller than the wall beside it: you can't see over the wall from it", R.tower_low])
	if parts.any(func(p): return p.kind == "tower" and float(p.get("win", 0.0)) > 0 and p.get("win_top", "arch") == "flat"): out.append(["a watchtower has flat-topped windows with no arch: the stone over them will crack", R.flat_windows])
	if not treasury.can_afford(total_cost()): out.append(["it costs more than you have (%s냥)" % Treasury.fmt(total_cost()), R.broke])
	return out


func review() -> void:   # the stonemason looks it over; then you can mark the trench along it
	var who: String = site.S.plan.who; var R: Dictionary = site.S.plan.review
	var found := problems()
	var pl := problem_list()
	if walls.is_empty(): notes.announce("Stonemason: draw the walls first (성벽).", true)
	elif pl.is_empty(): notes.announce("Stonemason: no problems. You can mark the trench along it.")
	else: notes.announce("Stonemason: %d problem%s — %s." % [pl.size(), "" if pl.size() == 1 else "s", "; ".join(pl.map(func(p): return p[0]))], true)
	var lines: Array = []
	for t in found: lines.append({"who": who, "ko": t})
	if found.is_empty(): lines.append({"who": who, "ko": R.good})
	if walls.is_empty(): site.box.say(lines, "", site.S.gloss, Callable()); return
	site.box.say(lines, "", site.S.gloss, func():
		site.box.choose(who, "어떻게 할까요?", "What now?", [[R.go, true], [R.keep, false]], site.S.gloss, func(go: bool):
			if go: mark_trench()))


func mark_trench() -> void:   # along the plan: cut where things grow, drain the mud, dig the rest (you still give each order)
	var n: Dictionary = groundworks.mark_trench(footprint().keys())
	set_on(false)   # (back to the work tools to give the orders)
	site.box.say([{"who": site.S.plan.who, "ko": site.S.plan.review.marked}], "", site.S.gloss, Callable())
	notes.announce("Trench marked along the plan: cut %d, drain %d, dig %d cells. Now 명령하기 (Order) each job; cut and drain before digging there." % [n.cut, n.drain, n.dig])


# ---------------------------------------------------------------- drawing it: a see-through model of the plan, in place

func _box(st: SurfaceTool, c: Vector3, along: Vector3, w: float, h: float, col: Color) -> void:   # a box from its bottom-centre, along a direction
	var d := along.normalized(); var side := Vector3(-d.z, 0, d.x) * w / 2; var half := along / 2
	var p := [c - half - side, c + half - side, c + half + side, c - half + side]
	var up := Vector3(0, h, 0)
	var faces := [[p[0], p[1], p[1] + up, p[0] + up], [p[1], p[2], p[2] + up, p[1] + up], [p[2], p[3], p[3] + up, p[2] + up], [p[3], p[0], p[0] + up, p[3] + up], [p[0] + up, p[1] + up, p[2] + up, p[3] + up]]
	for f in faces:
		for i in [0, 1, 2, 0, 2, 3]: st.set_color(col); st.add_vertex(f[i])


func redraw() -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := {"stone": Color(0.5, 0.72, 1.0, 0.2), "brick": Color(1.0, 0.6, 0.5, 0.22), "both": Color(0.5, 0.72, 1.0, 0.2)}   # (blueprint blue, faint: a plan, not a wall)
	var sv := SurfaceTool.new(); sv.begin(Mesh.PRIMITIVE_TRIANGLES)   # the surveyors' stakes and string along each wall's line
	var hcount := 0
	for wi in walls.size():
		var w: Dictionary = walls[wi]
		for k in seg_count(w):
			var s: Dictionary = w.segs[k]; var e := seg_ends(w, k); var a: Vector2 = e[0]; var b: Vector2 = e[1]
			var picked: bool = sel.get("wall", -1) == wi and (scope_all or sel.get("seg", -1) == k)
			var to_build: bool = site.construction != null and site.construction.selected.has([wi, k])
			var f0 := 0.0   # (the part already built shows as wall, not plan)
			var sb: Dictionary = _rec(s)
			if sb.get("state", "") in ["building", "done", "cracked"]: f0 = 1.0 if sb.state != "building" else float(sb.done) / maxf(site.construction.units_of(w, k), 1)
			var ns := maxi(1, ceili(a.distance_to(b) / 5.0))
			for j in ns + 1:   # a stake every 5 m, string between them at knee height
				var q := a.lerp(b, float(j) / ns); var qy: float = ground.height_at(q.x, q.y)
				_box(sv, Vector3(q.x, qy - 0.1, q.y), Vector3(0.09, 0, 0), 0.09, 1.0, Color(0.55, 0.38, 0.22))
				_box(sv, Vector3(q.x, qy + 0.9, q.y), Vector3(0.14, 0, 0), 0.14, 0.12, Color(0.85, 0.2, 0.15))   # (a red rag tied on top)
				if j < ns:
					var q2 := a.lerp(b, float(j + 1) / ns); var y2: float = ground.height_at(q2.x, q2.y)
					var mid3 := Vector3((q.x + q2.x) / 2, (qy + y2) / 2 + 0.7, (q.y + q2.y) / 2)
					_box(sv, mid3, Vector3(q2.x - q.x, 0, q2.y - q.y), 0.035, 0.035, Color(0.93, 0.9, 0.8))
			var n := maxi(1, ceili(a.distance_to(b) / 3.0))
			for j in n:   # in short pieces that follow the ground
				if (j + 0.5) / n < f0: continue
				var p0 := a.lerp(b, float(j) / n); var p1 := a.lerp(b, float(j + 1) / n); var m := (p0 + p1) / 2
				var y := minf(ground.height_at(p0.x, p0.y), ground.height_at(p1.x, p1.y)) - 0.2
				var h := float(s.h) * 0.6; var t := float(s.t) * Q   # (heights at human scale: see construction.HQ)
				var col: Color = Color(1, 0.85, 0.3, 0.45) if picked else (Color(1, 0.55, 0.1, 0.5) if to_build else cols[s.mat])
				var along := Vector3(p1.x - p0.x, 0, p1.y - p0.y)
				if s.mat == "both" and not picked:
					_box(st, Vector3(m.x, y, m.y), along, t, h * 0.55, cols.stone); _box(st, Vector3(m.x, y + h * 0.55, m.y), along, t, h * 0.45, cols.brick)
				else: _box(st, Vector3(m.x, y, m.y), along, t, h, col)
				if s.parapet != "none":   # merlons along the top, a gap (gun hole) every few metres
					var gap := float(s.gap) * Q; var L := p0.distance_to(p1); var cnt := maxi(1, floori(L / gap))
					for q in cnt:
						var mid := p0.lerp(p1, (q + 0.5) / cnt); var dd := (p1 - p0).normalized()
						var sides := [1.0] if s.parapet == "out" else [1.0, -1.0]
						for sg in sides:
							var off: Vector2 = Vector2(-dd.y, dd.x) * (t / 2 - 0.1) * sg
							_box(st, Vector3(mid.x + off.x, y + h, mid.y + off.y), Vector3(dd.x, 0, dd.y) * gap * 0.6, 0.18, 0.35, col.darkened(0.1))
	for i in parts.size():   # parts: a gate is a block with a passage, a tower a taller block, a floodgate a low block of arches
		var p: Dictionary = parts[i]; var c := Vector3(p.x, ground.height_at(p.x, p.z) - 0.2, p.z)
		if locked(p): continue   # (being built, or built: the real thing stands there)
		var col := Color(1, 0.85, 0.3, 0.5) if sel.get("part", -1) == i else (Color(1, 0.55, 0.1, 0.5) if site.construction != null and site.construction.psel.has(p) else (Color(0.5, 0.72, 1.0, 0.3) if _on_wall(p) else Color(0.95, 0.2, 0.15, 0.5)))
		var sz := float(p.size)
		var dir := _wall_dir_near(Vector2(p.x, p.z))
		match p.kind:
			"gate":
				for sgn in [-1, 1]: _box(st, c + Vector3(-dir.y, 0, dir.x) * 0.0 + Vector3(dir.x, 0, dir.y) * sgn * 1.6 * sz, Vector3(dir.x, 0, dir.y) * 1.6 * sz, 3.0 * sz, 2.2 * sz, col)
				_box(st, c + Vector3(0, 2.2 * sz, 0), Vector3(dir.x, 0, dir.y) * 4.8 * sz, 3.2 * sz, 1.0 * sz, col.darkened(0.25))   # (the gatehouse roof)
			"tower":   # jutting out from the wall's outer face, as tall as it's set
				var tc := c
				if site.construction != null:
					var rr: Array = site.construction.part_rect(p); tc = Vector3(rr[0].x, c.y, rr[0].y)
				_box(st, tc, Vector3(dir.x, 0, dir.y) * 3.0 * sz, 2.8 * sz, float(p.get("h", 8.0)) * 0.6, col)
			"floodgate":   # its piers across the water, the deck over them
				var n := int(p.get("arches", 5.0)); var span := flood_span(p); var d3 := Vector3(dir.x, 0, dir.y)
				for q in n + 1: _box(st, c + d3 * (-span / 2 + 0.275 * sz + q * 1.85 * sz), d3 * 0.55 * sz, 3.0 * sz, 1.8 * sz, col)
				_box(st, c + Vector3(0, 1.8 * sz, 0), d3 * span, 3.0 * sz, 0.5 * sz, col)
	ghost.mesh = st.commit()
	survey.mesh = sv.commit()
	_draw_handles(); _draw_labels(); _info()


func _wall_dir_near(q: Vector2) -> Vector2:   # which way the wall runs where a part sits (so the gate faces across it)
	var best := Vector2(1, 0); var bd := 6.0
	for w in walls:
		for k in seg_count(w):
			var e := seg_ends(w, k); var d := _dist_seg(q, e[0], e[1])
			if d < bd: bd = d; best = ((e[1] as Vector2) - (e[0] as Vector2)).normalized()
	return best


func _draw_handles() -> void:   # the points you can drag, sized to stay the same on the screen
	var r: float = 9.0 * view.m_per_px() if view.map_view else 0.6
	var pts: Array = []
	for wi in walls.size():
		for pi in walls[wi].pts.size(): pts.append([walls[wi].pts[pi], Color(1, 0.85, 0.3) if sel.get("wall", -1) == wi else Color(1, 1, 1), 1.0])
	if view.map_view:   # the parts, as markers you can find on the map: gold gates, orange towers, blue floodgates; red if off the walls
		var kc := {"gate": Color(0.95, 0.75, 0.2), "tower": Color(0.95, 0.5, 0.15), "floodgate": Color(0.25, 0.65, 1.0)}
		for i in parts.size():
			var p: Dictionary = parts[i]
			pts.append([Vector2(p.x, p.z), Color(1, 1, 0.6) if sel.get("part", -1) == i else (kc[p.kind] if _on_wall(p) else Color(0.95, 0.2, 0.15)), 1.5])
	handles.instance_count = pts.size()
	for i in pts.size():
		var p: Vector2 = pts[i][0]; var rr: float = r * float(pts[i][2])
		handles.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(rr, 1, rr)), Vector3(p.x, ground.height_at(p.x, p.y) + 2.5, p.y)))
		handles.set_instance_color(i, pts[i][1])


func _draw_labels() -> void:   # the King's gates, named
	if not labels.is_empty(): return
	for p in parts:
		if not p.king: continue
		var l := Label3D.new(); l.text = "%s\n%s" % [p.ko, String(p.en).split(",")[0]]; l.font = site.F_SONG; l.font_size = 96; l.outline_size = 18
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true; l.fixed_size = true; l.pixel_size = 0.00045; l.offset = Vector2(0, 150)   # (above its marker, not on it)
		l.position = Vector3(p.x, ground.height_at(p.x, p.z) + 6.0, p.z); add_child(l); labels.append(l)


var sketch_mi: MeshInstance3D
func _draw_sketch() -> void:   # the line under your finger while you draw
	if sketch_mi == null:
		sketch_mi = MeshInstance3D.new(); var m := StandardMaterial3D.new(); m.albedo_color = Color(1, 0.9, 0.4); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.no_depth_test = true
		sketch_mi.material_override = m; add_child(sketch_mi)
	if sketch.size() < 2: sketch_mi.mesh = null; return
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var w: float = 4.0 * view.m_per_px()
	for i in sketch.size() - 1:
		var a := sketch[i]; var b := sketch[i + 1]; var d := (b - a).normalized(); var s := Vector2(-d.y, d.x) * w
		var y := 3.0
		var q := [Vector3(a.x - s.x, ground.height_at(a.x, a.y) + y, a.y - s.y), Vector3(b.x - s.x, ground.height_at(b.x, b.y) + y, b.y - s.y), Vector3(b.x + s.x, ground.height_at(b.x, b.y) + y, b.y + s.y), Vector3(a.x + s.x, ground.height_at(a.x, a.y) + y, a.y + s.y)]
		for k in [0, 1, 2, 0, 2, 3]: st.add_vertex(q[k])
	sketch_mi.mesh = st.commit()


# ---------------------------------------------------------------- saving

func to_save() -> Dictionary:
	var ws: Array = []
	for w in walls: ws.append({"id": w.id, "pts": w.pts.map(func(p): return [p.x, p.y]), "closed": w.closed, "segs": w.segs})
	var ps: Array = []
	for p in parts:
		if not p.king:
			ps.append({"id": p.id, "kind": p.kind, "x": p.x, "z": p.z, "size": p.size, "mat": p.mat})
			if p.kind == "tower":
				for k in TOWER: ps.back()[k] = p.get(k, TOWER[k])
			if p.kind == "floodgate":
				for k in FLOOD: ps.back()[k] = p.get(k, FLOOD[k])
	var kg: Array = []
	for p in parts:
		if p.king: kg.append({"id": p.id, "key": p.key, "size": p.size, "mat": p.mat})
	return {"walls": ws, "parts": ps, "king": kg}


func from_save(d: Dictionary) -> void:   # (a save from before 3.21 has no ids, and its building records inside the walls and parts: they're given ids and handed to Construction through legacy_built)
	if d.is_empty(): return
	for w in d.get("walls", []): next_id = maxi(next_id, int(w.get("id", 0)))   # (new ids start past the saved ones)
	for w in d.get("walls", []):
		for s in w.segs: next_id = maxi(next_id, int(s.get("id", 0)))
	for p in d.get("parts", []) + d.get("king", []): next_id = maxi(next_id, int(p.get("id", 0)))
	walls = []
	for w in d.get("walls", []):
		var segs: Array = []
		for s in w.segs:
			var x: Dictionary = DEFAULT.duplicate(); x.merge(s, true); x.erase("b")
			x.id = int(s.id) if s.has("id") else _new_id(); _take_legacy(x.id, s); segs.append(x)
		walls.append({"id": int(w.id) if w.has("id") else _new_id(), "pts": w.pts.map(func(p): return Vector2(p[0], p[1])), "closed": w.closed, "segs": segs})
	for p in d.get("parts", []):
		parts.append({"id": int(p.id) if p.has("id") else _new_id(), "kind": p.kind, "x": float(p.x), "z": float(p.z), "size": float(p.size), "mat": p.mat, "king": false})
		if p.kind == "tower":
			for k in TOWER: parts.back()[k] = p.get(k, TOWER[k])
		if p.kind == "floodgate":
			for k in FLOOD: parts.back()[k] = p.get(k, FLOOD[k])
		_take_legacy(parts.back().id, p)
	for k in d.get("king", []):
		for p in parts:
			if p.king and p.key == k.key:
				p.size = float(k.size); p.mat = k.mat
				if k.has("id"): p.id = int(k.id)
				_take_legacy(p.id, k)
	redraw()


func _take_legacy(id: int, d: Dictionary) -> void:   # an old save's building record, for Construction
	if not d.get("b", {}).is_empty(): legacy_built[id] = d.b
