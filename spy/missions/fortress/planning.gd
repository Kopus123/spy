extends Node3D
## Planning the fortress (the user's design): on the map, draw the walls and place gates, watchtowers and floodgates.
## The King's four gates are already marked (north the biggest); walls should join them into a ring.
## Drawing: with 성벽 chosen, sketch a wall with your finger; it becomes a line of points. Drag a point to move it, tap the
## line to add a point there, finish on the first point to close the loop; ends snap onto gates and other walls.
## Tap a stretch of wall (or a part) to set it: every wall setting from the user's notes (height, thickness, material,
## brick pattern, parapet and its frequency; length and the loop come from the drawing). Parts placed on a wall snap to the
## middle of that stretch; a part standing on its own will fall. The master stonemason reviews it in Korean, then the
## trench can be marked along it (cut where things grow, drain the mud, dig the rest).

signal changed                             # the plan changed: something to save

const TalkBox = preload("res://gui/talk_box.gd")
const PlanningView = preload("res://missions/fortress/planning_view.gd")
const PlanningPanel = preload("res://missions/fortress/planning_panel.gd")
const Construction = preload("res://missions/fortress/construction.gd")
var construction: Construction   # what's being built (set once it's up): what's locked, what's picked
var S: Dictionary               # the site's lines and numbers (site.json)
var box: TalkBox
var told: Dictionary            # what's already been said (the site's, saved with it)
var button: Callable            # (parent, text, size, box size) → one of the site's buttons
var sb: Callable                # (image, margin, padding) → one of the site's panel styles
var font: Font                  # the site's display font
var work_bar: Control           # the work tools' bar: plan mode takes its place
var look: PlanningView          # the plan, drawn (planning_view.gd)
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
var roads: Node3D               # the roads: 길 · road draws one (set once it's up)
var walls: Array = []          # {pts: [Vector2], closed: bool, segs: [settings]}: settings per stretch (pts[k] → pts[k+1])
var parts: Array = []          # {kind: gate / tower / floodgate / market / shed, x, z, size, mat, king: bool, key, ko}
var tool := ""                 # "", wall, road, gate, tower, floodgate, market, shed, delete
var sel := {}                  # {wall, seg} or {part}
var scope_all := false         # settings change the whole wall, not just the stretch
var history: Array = []        # undo
var next_id := 0               # each wall, stretch and part has an id (saved): Construction keeps its records by it, undo keeps the live ones by it
var legacy_built := {}         # (an old save had the building records inside the plan: id → record, for Construction to take)
var sketch := PackedVector2Array()
var drag := {}                 # {wall, pt}: a point being moved
var pressing := false
var gate_end := {}             # {wall, pt}: the gate tool tapped an open wall's end; tap the end across the gap and a gate fills it
var press_at := Vector2.ZERO
var moved := false
var bar: Control
var panel: PlanningPanel        # the settings of whatever you've tapped (planning_panel.gd)
var info_l: Label
var tool_bs := {}
var mode_b: Button
var on := false                # plan mode (vs. the work tools)
const SNAP_PX := 28.0
const DEFAULT := {"h": 5, "t": 6, "mat": "stone", "pattern": 0, "parapet": "out", "gap": 3}   # real metres
const Q := Ground.Q            # real → game metres (a quarter of real size)
const FLOOD := {"arches": 5.0, "top": "arch", "grates": "yes", "roof": "yes"}   # a floodgate's own settings: how many water passages, arched or flat, iron grates in them, a pavilion on top
const TOWER := {"h": 8.0, "win": 0.0, "win_top": "arch", "guns": 3.0, "roof": "yes"}   # a watchtower's own settings (real metres; per face)


func setup(cl: Control, work_tools: Control, lines: Dictionary, talk_box: TalkBox, told_dict: Dictionary, button_fn: Callable, style_fn: Callable, display_font: Font) -> void:
	work_bar = work_tools; S = lines; box = talk_box; told = told_dict; button = button_fn; sb = style_fn; font = display_font
	for g in ground.D.gates:
		parts.append({"id": _new_id(), "kind": "gate", "x": float(g.x), "z": float(g.z), "size": float(g.size), "mat": "stone", "king": true, "key": g.key, "ko": g.ko, "en": g.en})
	look = PlanningView.new(); look.name = "Look"; add_child(look); look.setup(self, font)
	# the plan bar: shares the bottom of the screen with the work tools; a switch between them
	mode_b = button.call(cl, "설계\nplan", 22, Vector2(110, 96)); mode_b.visible = false; mode_b.pressed.connect(func(): set_on(not on))
	bar = Control.new(); bar.visible = false; bar.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(bar)
	var bg := Panel.new(); var st := StyleBoxTexture.new(); st.texture = load("res://ui/dlg_frame.jpg")
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: st.set_texture_margin(side, 40)
	bg.add_theme_stylebox_override("panel", st); bg.set_anchors_preset(Control.PRESET_FULL_RECT); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bar.add_child(bg)
	var names := {"wall": "성벽\nwall", "road": "길\nroad", "gate": "문\ngate", "tower": "망루\ntower", "floodgate": "수문\nfloodgate", "market": "장터\nmarket", "shed": "막사\nshed", "delete": "지우기\ndelete"}
	for k in ["wall", "road", "gate", "tower", "floodgate", "market", "shed", "delete"]:
		var b: Button = button.call(bar, names[k], 21, Vector2(108, 96)); tool_bs[k] = b
		b.pressed.connect(func(): tool = "" if tool == k else k; _marks())
	var undo: Button = button.call(bar, "되돌리기\nundo", 20, Vector2(108, 96)); undo.pressed.connect(_undo); tool_bs["_undo"] = undo
	var rev: Button = button.call(bar, "검토\nreview", 22, Vector2(130, 96)); rev.pressed.connect(func(): if not box.double_tap(): review()); tool_bs["_review"] = rev   # (not a second tap on 다음 that landed here as the box closed)
	cl.move_child(mode_b, -1)   # (on top of the bar, or the bar's background hides it)
	info_l = Label.new(); info_l.add_theme_font_size_override("font_size", 17); info_l.add_theme_color_override("font_color", Color(0.96, 0.92, 0.82))
	info_l.add_theme_color_override("font_outline_color", Color(0, 0, 0)); info_l.add_theme_constant_override("outline_size", 4); bar.add_child(info_l)
	# the settings panel: whatever you've tapped
	panel = PlanningPanel.new(); panel.setup(self, sb, font); cl.add_child(panel)
	_marks(); redraw()


func layout(r: Vector2) -> void:
	mode_b.position = Vector2(8, r.y - 108)
	bar.position = Vector2(0, r.y - 120); bar.size = Vector2(r.x, 120)
	var x := 128.0
	for k in ["wall", "road", "gate", "tower", "floodgate", "market", "shed", "delete", "_undo"]: tool_bs[k].position = Vector2(x, 12); x += 112
	tool_bs["_review"].position = Vector2(x, 12); x += 140
	_place_info()
	panel.position = Vector2(16, 14)   # (at the top: tall settings stay clear of the tool bar)


func show_bar(map: bool) -> void:   # on the map: the switch; plan mode: this bar instead of the work tools
	mode_b.visible = map
	bar.visible = map and on
	if not map: sel = {}; panel.visible = false
	look.show_handles(map, map)   # (the parts' markers on the map in every mode, so you can see the gates to pick; the points only in plan mode)
	if map and on and not told.has("plan_intro"):
		told.plan_intro = true; box.say(S.plan.intro, "", S.gloss, Callable())


func set_on(v: bool) -> void:
	on = v; mode_b.text = "작업\nwork" if on else "설계\nplan"
	work_bar.visible = view.map_view and not on
	show_bar(view.map_view)
	if not on: tool = ""; sel = {}; panel.visible = false
	_marks(); look.draw()   # (plan mode and the work tools colour the map differently: the stretches still to build, the markers)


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


func dist_seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a; var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0, 1)
	return p.distance_to(a + ab * t)


func _hit_handle(at: Vector2) -> Dictionary:
	var best := {}; var bd := SNAP_PX
	for wi in walls.size():
		for pi in walls[wi].pts.size():
			var d := _scr(walls[wi].pts[pi]).distance_to(at)
			if d < bd: bd = d; best = {"wall": wi, "pt": pi}
	return best


func hit_seg(at: Vector2) -> Dictionary:
	var best := {}; var bd := SNAP_PX
	for wi in walls.size():
		var w: Dictionary = walls[wi]
		for k in seg_count(w):
			var e := seg_ends(w, k)
			var d := dist_seg(at, _scr(e[0]), _scr(e[1]))
			if d < bd: bd = d; best = {"wall": wi, "seg": k}
	return best


const PICK_CORE_PX := 16.0   # a tap this close to a gate's dot is the gate, even on its wall line

func seg_px(s: Dictionary, at: Vector2) -> float:   # how far the finger is from this stretch, on the screen
	var e := seg_ends(walls[s.wall], s.seg)
	return dist_seg(at, _scr(e[0]), _scr(e[1]))


func hit_part(at: Vector2) -> int:
	var best := -1; var bd := SNAP_PX * 1.3
	for i in parts.size():
		var d := _scr(Vector2(parts[i].x, parts[i].z)).distance_to(at)
		if d < bd: bd = d; best = i
	return best


func hit_pick(at: Vector2) -> Dictionary:   # picking what to build: {part} or {wall, seg}; a gate only where you tap its dot, a stretch beside it where you tap the line
	var pi := hit_part(at); var s := hit_seg(at)
	if pi < 0 or s.is_empty(): return {"part": pi} if pi >= 0 else s
	var e := seg_ends(walls[s.wall], s.seg)
	var pd := _scr(Vector2(parts[pi].x, parts[pi].z)).distance_to(at); var sd := dist_seg(at, _scr(e[0]), _scr(e[1]))
	return {"part": pi} if pd < maxf(sd, PICK_CORE_PX) else s   # (the playtest: a short stretch between a gate and a floodgate could only be picked zoomed in; every tap toggled the gate)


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
		var d := dist_seg(pts[i], pts[0], pts[pts.size() - 1])
		if d > dmax: dmax = d; idx = i
	if dmax <= eps: return [pts[0], pts[pts.size() - 1]]
	var a := _simplify(pts.slice(0, idx + 1), eps); var b := _simplify(pts.slice(idx), eps)
	a.pop_back(); return a + b


# ---------------------------------------------------------------- input (only on the map, in plan mode)

func input(e: InputEvent) -> bool:   # true if it used the event
	if not (on and view.map_view) or box.visible: return false
	if view.touches.size() >= 2: sketch.clear(); drag = {}; pressing = false; return false   # (two fingers: zoom / slide)
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed: _press(e.position)
		else: _release(e.position)
		return tool != ""   # (no tool: one finger still slides the map; a tap selects)
	if e is InputEventMouseMotion and pressing:
		_move(e.position); return tool in ["wall", "road"] or not drag.is_empty()
	return false


func _press(at: Vector2) -> void:
	pressing = true; press_at = at; moved = false; sketch.clear(); drag = {}
	if tool == "road":   # a road: drawn like a wall, its own line
		var r: Variant = _world(at)
		if r != null: sketch.append(r)
		return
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
	if tool in ["wall", "road"] and not sketch.is_empty():
		var w: Variant = _world(at)
		if w != null and (w as Vector2).distance_to(sketch[sketch.size() - 1]) > 0.8: sketch.append(w); look.draw_sketch()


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
	if tool == "road" and not tap and sketch.size() >= 2:
		var pts := _simplify(sketch, maxf(10.0 * view.m_per_px(), 1.0)); sketch.clear(); look.draw_sketch()
		if pts.size() >= 2: roads.add(pts.map(func(p): return _snap(p)))
		return
	sketch.clear(); look.draw_sketch()
	if not tap: return
	# a tap
	if tool in ["gate", "tower", "floodgate", "market", "shed"] and hit_part(at) >= 0: _select(at); return   # (tapped on one that's there: it opens; never a second on top of it)
	match tool:
		"gate":
			if not _gate_end(at): _place(tool, at)
		"tower", "floodgate", "market", "shed": _place(tool, at)
		"delete": _delete_at(at)
		_:
			if tool == "wall":   # tap on the line: a new point there
				var s := hit_seg(at)
				if not s.is_empty():
					if _refuse_wall(walls[s.wall]): return
					_save_undo(); var w: Dictionary = walls[s.wall]; var p: Variant = _world(at)
					if p != null:
						w.pts.insert(s.seg + 1, p); w.segs.insert(s.seg + 1, _copy_seg(w.segs[s.seg]))
						sel = {"wall": s.wall, "seg": s.seg}; redraw(); _changed(); panel.refresh(); return
			_select(at)


func _finish_sketch() -> void:   # the finger's path becomes a wall: simplified to points, ends snapped, closed if it ends where it began
	var eps: float = 10.0 * view.m_per_px()
	var pts := _simplify(sketch, maxf(eps, 1.0))
	sketch.clear(); look.draw_sketch()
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
			sel = {"wall": walls.find(w), "seg": w.segs.size() - 1 if not w.closed else 0}; redraw(); _changed(); panel.refresh(); return
	var segs: Array = []
	for k in (pts.size() if closed else pts.size() - 1): segs.append(_copy_seg(DEFAULT))
	walls.append({"id": _new_id(), "pts": pts, "closed": closed, "segs": segs})
	sel = {"wall": walls.size() - 1, "seg": 0}; redraw(); _changed(); panel.refresh()


func _gate_end(at: Vector2) -> bool:   # the gate tool on an open wall's end: the first end, then the one across the gap (true: it was a wall end)
	var h := _hit_handle(at)
	var end_of_wall: bool = not h.is_empty() and not walls[h.wall].closed and (h.pt == 0 or h.pt == walls[h.wall].pts.size() - 1)
	if not end_of_wall: gate_end = {}; return false
	if gate_end.is_empty():
		gate_end = h; notes.announce("문 · gate: now tap the end of the wall across the gap. The gate fills it and joins the walls (up to %d m)." % roundi(Construction.GATE_L * Construction.SIZES.y / Q), false, "gate_gap"); return true
	if gate_end == h: gate_end = {}; return true   # (the same end again: never mind)
	var a := gate_end; gate_end = {}
	_gap_gate(a, h); return true


func _gap_gate(a: Dictionary, b: Dictionary) -> void:   # a gate across the gap between two wall ends, as wide as the gap; the walls join through it
	var wa: Dictionary = walls[a.wall]; var wb: Dictionary = walls[b.wall]
	var pa: Vector2 = wa.pts[a.pt]; var pb: Vector2 = wb.pts[b.pt]; var gap := pa.distance_to(pb)
	var widest: float = Construction.GATE_L * Construction.SIZES.y
	if gap > widest + 0.01:
		notes.announce("That gap is %d m: too wide for one gate (at most %d m). Bring the walls closer, or wall some of it." % [roundi(gap / Q), roundi(widest / Q)], true, "gate_gap"); return
	_save_undo()
	var edge: Dictionary = wa.segs[0 if a.pt == 0 else wa.segs.size() - 1]
	if wall_locked(wa) or wall_locked(wb):   # (a wall being built keeps its line: the gap gets a short wall of its own, the gate on it)
		walls.append({"id": _new_id(), "pts": [pa, pb], "closed": false, "segs": [_copy_seg(edge)]})
	elif is_same(wa, wb):   # both ends of one wall: the loop closes through the gate
		wa.closed = true; wa.segs.append(_copy_seg(edge))
	else:   # two walls become one: a's points ending at the gap, the gap, then b's from the gap on
		var pts: Array = wa.pts.duplicate(); var segs: Array = wa.segs.duplicate()
		if a.pt == 0: pts.reverse(); segs.reverse()
		var pts2: Array = wb.pts.duplicate(); var segs2: Array = wb.segs.duplicate()
		if b.pt != 0: pts2.reverse(); segs2.reverse()
		wa.pts = pts + pts2; wa.segs = segs + [_copy_seg(edge)] + segs2
		walls.erase(wb)
	var mid := (pa + pb) / 2
	parts.append({"id": _new_id(), "kind": "gate", "x": mid.x, "z": mid.y, "size": clampf(gap / Construction.GATE_L, Construction.SIZES.x, Construction.SIZES.y), "mat": "stone", "king": false})
	if construction != null: construction.drop_picks()   # (walls changed places in the list)
	notes.announce("A gate across the gap, %d m wide: the walls join through it." % roundi(gap / Q), false, "gate_gap")
	sel = {"part": parts.size() - 1}; redraw(); _changed(); panel.refresh()


func _place(kind: String, at: Vector2) -> void:   # tapped on a wall: it sits in the middle of the wall, right there; anywhere else: where you tapped
	var p: Variant = _world(at)
	if p == null: return
	var s := hit_seg(at)
	if s.is_empty() and not sel.is_empty():   # (something's selected: a tap on empty ground just closes its panel)
		sel = {}; redraw(); panel.refresh(); return
	if kind == "floodgate":   # near where a wall crosses the stream: it goes right over the water
		var best: Variant = null; var bd: float = maxf(15.0, 50.0 * view.m_per_px())
		for h in _crosses_stream():
			if (h as Vector2).distance_to(p) < bd: bd = (h as Vector2).distance_to(p); best = h
		if best != null: p = best; s = {}
	if not s.is_empty() and not kind in ["market", "shed"]:   # (onto the wall; a market stands on its own, inside)
		var e := seg_ends(walls[s.wall], s.seg); var a: Vector2 = e[0]; var b: Vector2 = e[1]
		var t := clampf(((p as Vector2) - a).dot(b - a) / maxf((b - a).length_squared(), 0.0001), 0, 1); p = a + (b - a) * t
	_save_undo()
	parts.append({"id": _new_id(), "kind": kind, "x": p.x, "z": p.y, "size": 1.0, "mat": "stone", "king": false})
	if kind == "tower": parts.back().merge(TOWER.duplicate())
	if kind == "floodgate": parts.back().merge(FLOOD.duplicate())
	sel = {"part": parts.size() - 1}; redraw(); _changed(); panel.refresh()


func _delete_at(at: Vector2) -> void:   # a part (not the King's gates), a point, or a whole wall
	var pk := hit_part(at)
	if pk >= 0 and parts[pk].king: return   # (tapping the King's gate does nothing: not the gate, not the wall corner on it)
	if pk >= 0 and locked(parts[pk]): notes.announce("That's being built (or built): it stays."); return
	if pk >= 0:   # (a part under the finger goes first: not the wall point beside it)
		_save_undo(); parts.remove_at(pk); sel = {}; redraw(); _changed(); panel.refresh(); return
	if roads != null and roads.delete_at(at): return   # (a road under the finger)
	var h := _hit_handle(at)
	if not h.is_empty():
		if _refuse_wall(walls[h.wall]): return
		_save_undo(); var w: Dictionary = walls[h.wall]
		w.pts.remove_at(h.pt)
		if w.segs.size() > 0: w.segs.remove_at(mini(h.pt, w.segs.size() - 1))
		if w.pts.size() < 2 or (w.closed and w.pts.size() < 3): walls.erase(w)
		elif w.closed and w.segs.size() != w.pts.size(): w.segs.resize(w.pts.size())
		sel = {}; redraw(); _changed(); panel.refresh(); return
	var s := hit_seg(at)
	if not s.is_empty():
		if _refuse_wall(walls[s.wall]): return
		_save_undo(); walls.remove_at(s.wall); sel = {}; redraw(); _changed(); panel.refresh()


func _select(at: Vector2) -> void:
	var pi := hit_part(at)
	if pi >= 0: sel = {"part": pi}
	else:
		var s := hit_seg(at)
		sel = s if not s.is_empty() else {}
	redraw(); panel.refresh()


func _save_undo(same_setting := "") -> void:   # same_setting: pressing + or − again on one setting of one thing is still the one change
	if same_setting != "" and same_setting == _last_setting: return
	_last_setting = same_setting
	history.append(var_to_str({"walls": walls, "parts": parts}))
	if history.size() > 40: history.pop_front()


var _last_setting := ""


func _undo() -> void:   # the plan goes back a step; the building doesn't: what's built or under way stays exactly as it is
	var now := var_to_str({"walls": walls, "parts": parts})
	while not history.is_empty() and history.back() == now: history.pop_back()   # (a step that changed nothing, like a tap on a point without moving it, isn't one to undo)
	if history.is_empty(): return
	_last_setting = ""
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
	construction.drop_picks()   # (picks point at walls and parts by place in the list: start them over)
	redraw(); _changed(); panel.refresh()


func _new_id() -> int:
	next_id += 1; return next_id


func locked(d: Dictionary) -> bool:   # a stretch or a part being built, or built (fallen ones can be redrawn)
	var b: Dictionary = record_of(d)
	return not b.is_empty() and b.state != "fallen"


func record_of(d: Dictionary) -> Dictionary:   # Construction's record of a stretch or part ({} before Construction is up)
	return construction.state_of(d) if construction != null else {}


func wall_locked(w: Dictionary) -> bool:   # some of it is being built or built: its line stays
	return w.segs.any(locked)


func _refuse_wall(w: Dictionary) -> bool:   # true (and a note) if this wall's line can't change
	if not wall_locked(w): return false
	notes.announce("That wall is being built (or built): its line stays as it is. Draw a new wall to carry it on.", true)
	return true


func _copy_seg(s: Dictionary) -> Dictionary:   # a new stretch with the same settings (its own id: not the same building record)
	var c := s.duplicate(); c.id = _new_id(); return c


func _changed() -> void:
	changed.emit(); _info()


# ---------------------------------------------------------------- settings (the panel, planning_panel.gd, shows them)

func deselect() -> void:   # nothing picked: the panel closes
	sel = {}; redraw(); panel.refresh()


func toggle_scope() -> void:   # settings change the whole wall, or just the stretch; to the whole wall: the rest of it takes this stretch's settings now (undo goes back)
	scope_all = not scope_all
	if scope_all and sel.has("wall") and sel.has("seg"):
		var from: Dictionary = walls[sel.wall].segs[sel.seg]
		if walls[sel.wall].segs.any(func(x): return not locked(x) and not is_same(x, from) and _settings(x) != _settings(from)):
			_save_undo()
			for x in walls[sel.wall].segs:
				if not locked(x):
					for key in _settings(from): x[key] = from[key]
			redraw(); _changed()
	panel.refresh()


func _settings(s: Dictionary) -> Dictionary:   # a stretch's settings (not which building record it is)
	var d := s.duplicate(); d.erase("id"); d.erase("b"); return d


func apply_set(d: Dictionary, key: String, v: Variant) -> void:   # one stretch, or the whole wall (the stretches not built yet)
	var all := sel.has("wall") and scope_all
	if (all and walls[sel.wall].segs.all(locked)) or (not all and locked(d)):
		notes.announce("That's being built (or built): its settings stay as they are.", true); panel.refresh(); return
	_save_undo("%s %s %s" % [d.get("id", -1), key, all])
	if all:
		for s in walls[sel.wall].segs:
			if not locked(s): s[key] = v
	else: d[key] = v
	redraw(); _changed(); panel.refresh()


# ---------------------------------------------------------------- what it costs, what's wrong with it

func wall_len(w: Dictionary) -> float:
	var t := 0.0
	for k in seg_count(w): t += seg_len(w, k)
	return t


func wall_cost(w: Dictionary) -> float:   # real metres × height × thickness × the material's rate
	var c: Dictionary = S.plan.cost; var t := 0.0
	for k in seg_count(w):
		var s: Dictionary = w.segs[k]; t += seg_len(w, k) / Q * float(s.h) * float(s.t) * float(c[s.mat])
	return t


func part_cost(p: Dictionary) -> int:   # a gate (the King's north and south ones are the big kind), a watchtower (taller costs more; windows and a pavilion add), a floodgate
	var c: Dictionary = S.plan.cost; var sz := float(p.size)
	match p.kind:
		"gate": return roundi(float(c.gate_big if p.get("king", false) and p.get("key", "") in ["north", "south"] else c.gate) * sz)
		"floodgate": return roundi(float(c.floodgate) * sz * float(p.get("arches", 5.0)) / 5.0 + float(c.flood_grate) * float(p.get("arches", 5.0)) * sz * (1.0 if p.get("grates", "yes") == "yes" else 0.0) + (float(c.flood_roof) * sz if p.get("roof", "yes") == "yes" else 0.0))
		"market": return roundi(float(c.market) * sz * sz)   # (its area: wider is deeper too)
		"shed": return roundi(float(c.shed) * sz)
		"tower": return roundi(float(c.tower) * sz * float(p.get("h", 8.0)) / 8.0 + float(c.tower_window) * float(p.get("win", 0.0)) * 3 * sz + (float(c.tower_roof) * sz if p.get("roof", "yes") == "yes" else 0.0))
	return roundi(float(c[p.kind]) * sz)


func total_cost() -> int:
	var t := 0.0
	for w in walls: t += wall_cost(w)
	for p in parts: t += part_cost(p)
	return roundi(t)


func earth_cost() -> int:   # the trench under it all, from the ground as it is now (worked out again only when the plan changed)
	footprint()
	if _ec_key != _fp_key: _ec = groundworks.trench_cost(_fp.keys()) if groundworks != null else 0; _ec_key = _fp_key
	return _ec


var _ec := 0
var _ec_key := -1


func _info() -> void:
	if info_l == null: return
	var n := 0.0
	for w in walls: n += wall_len(w)
	info_l.text = "성벽 %d m · 문 %d\n예상 %s냥 + 땅 %s냥\nestimate: building + earthworks" % [roundi(n / Q), parts.filter(func(p): return p.kind == "gate").size(), Treasury.fmt(total_cost()), Treasury.fmt(earth_cost())]   # (the King's gates count from the start; real metres)
	_place_info()


func _place_info() -> void:   # just above the bar, left of both columns of buttons (right of 검토 it ran off the screen)
	info_l.reset_size(); info_l.position = Vector2(get_viewport().get_visible_rect().size.x - info_l.size.x - 270, -info_l.size.y - 8)


func wall_h_near(q: Vector2) -> float:   # the planned height of the wall where a part sits (real metres)
	var best := 0.0; var bd := 3.0
	for w in walls:
		for k in seg_count(w):
			var e := seg_ends(w, k); var d := dist_seg(q, e[0], e[1])
			if d < bd: bd = d; best = float(w.segs[k].h)
	return best


func seg_near(q: Vector2) -> Dictionary:   # the stretch a part sits on (its settings), or {}
	var best := {}; var bd := 3.0
	for w in walls:
		for k in seg_count(w):
			var e := seg_ends(w, k); var d := dist_seg(q, e[0], e[1])
			if d < bd: bd = d; best = w.segs[k]
	return best


func loose(p: Dictionary) -> bool:   # a part that needs a wall and has none (it falls): not a market, which stands on its own
	return not p.kind in ["market", "shed"] and not on_wall(p)


func inside_walls(q: Vector2) -> bool:   # inside a closed ring of wall (the King's market must be)
	for w in walls:
		if not w.closed or w.pts.size() < 3: continue
		var inside := false; var n: int = w.pts.size()
		for i in n:
			var a: Vector2 = w.pts[i]; var b: Vector2 = w.pts[(i + 1) % n]
			if (a.y > q.y) != (b.y > q.y) and q.x < a.x + (q.y - a.y) / (b.y - a.y) * (b.x - a.x): inside = not inside
		if inside: return true
	return false


func on_wall(p: Dictionary) -> bool:   # a part touching some wall
	var q := Vector2(p.x, p.z)
	for w in walls:
		for k in seg_count(w):
			var e := seg_ends(w, k)
			if dist_seg(q, e[0], e[1]) < 3.0: return true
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
	return n * Construction.PASSAGE * sz + (n + 1) * 0.55 * sz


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


func only_a_spot(p: Dictionary) -> bool:   # the King's gate with no wall through it yet: just where he wants it, nothing to build or to fall
	return p.get("king", false) and not on_wall(p)


func footprint() -> Dictionary:   # cells under the walls (the trench is a little wider than the wall), each with its stretch's thickness
	var key := [walls, parts].hash()   # (worked out again only when the plan changed: the next-step line asks twice a second)
	if key != _fp_key: _fp = _footprint(); _fp_key = key
	return _fp


var _fp := {}
var _fp_key := 0


func _footprint() -> Dictionary:
	var cells := {}
	for w in walls:
		for k in seg_count(w):
			var e := seg_ends(w, k); var half := float(w.segs[k].t) * Q / 2.0 + 1.0
			var a: Vector2 = e[0]; var b: Vector2 = e[1]
			var c0 := int(minf(a.x, b.x) / ground.STEP) - 3; var c1 := int(maxf(a.x, b.x) / ground.STEP) + 3
			var r0 := int(minf(a.y, b.y) / ground.STEP) - 3; var r1 := int(maxf(a.y, b.y) / ground.STEP) + 3
			for r in range(maxi(r0, 0), mini(r1, ground.H - 1) + 1):
				for c in range(maxi(c0, 0), mini(c1, ground.W - 1) + 1):
					if dist_seg(Vector2(c * ground.STEP + ground.STEP / 2, r * ground.STEP + ground.STEP / 2), a, b) <= half: cells[r * ground.W + c] = true
	if construction != null:   # and under the gates on the walls: their bases are wider than the wall
		for p in parts:
			if p.kind in ["gate", "tower"] and on_wall(p):
				for i in construction.part_cells(p): cells[i] = true
	return cells


func problems() -> Array:   # what the stonemason will say, in order
	return problem_list().map(func(p): return p[1])


func problem_list() -> Array:   # [english, korean]
	var R: Dictionary = S.plan.review; var out: Array = []
	if walls.is_empty(): return [["no walls drawn yet", R.no_walls]]
	if not _has_loop(): out.append(["the walls don't go all the way round (the King asked for a loop)", R.no_loop])
	if parts.any(func(p): return not p.king and loose(p)): out.append(["a part stands on its own, off the walls: it would fall", R.part_loose])
	var cross := _crosses_stream()
	if cross.any(func(h): return not has_floodgate_at(h)): out.append(["no floodgate where the wall crosses the stream", R.stream])   # (its arches have to span the water)
	if parts.any(func(p): return p.kind == "floodgate" and p.get("grates", "yes") != "yes"): out.append(["a floodgate has no iron grates: enemies could come in along the stream", R.no_grates])
	if parts.any(func(p): return p.kind == "floodgate" and p.get("top", "arch") == "flat"): out.append(["a floodgate has flat-topped passages with no arches: the stone over them will crack", R.flood_flat])
	if footprint().keys().any(func(i): return ground.kind_of(i) == "m"): out.append(["the wall runs over mud: drain it first", R.mud])
	if walls.any(func(w): return w.segs.any(func(s): return float(s.h) > float(s.t) * 1.3)): out.append(["a stretch is too tall for how thick it is: it could fall over", R.thin])
	if parts.any(func(p): return p.kind == "tower" and on_wall(p) and float(p.get("h", 8.0)) <= wall_h_near(Vector2(p.x, p.z))): out.append(["a watchtower is no taller than the wall beside it: you can't see over the wall from it", R.tower_low])
	if parts.any(func(p): return p.kind == "tower" and float(p.get("win", 0.0)) > 0 and p.get("win_top", "arch") == "flat"): out.append(["a watchtower has flat-topped windows with no arch: the stone over them will crack", R.flat_windows])
	if not treasury.can_afford(total_cost()): out.append(["it costs more than you have (%s냥)" % Treasury.fmt(total_cost()), R.broke])
	return out


func review() -> void:   # the stonemason looks it over; then you can mark the trench along it
	var who: String = S.plan.who; var R: Dictionary = S.plan.review
	var found := problems()
	# (no English note repeating him: what people tell you stays in Korean, every word tappable)
	var lines: Array = []
	for t in found: lines.append({"who": who, "ko": t})
	if found.is_empty(): lines.append({"who": who, "ko": R.good})
	if walls.is_empty(): box.say(lines, "", S.gloss, Callable()); return
	box.say(lines, "", S.gloss, func():
		box.choose(who, "어떻게 할까요?", "What now?", [[R.go, true], [R.keep, false]], S.gloss, func(go: bool):
			if go: mark_trench()))


func mark_trench() -> void:   # along the plan: cut where things grow, drain the mud, dig the rest (you still give each order)
	var n: Dictionary = groundworks.mark_trench(footprint().keys())
	set_on(false)   # (back to the work tools to give the orders)
	box.say([{"who": S.plan.who, "ko": S.plan.review.marked}], "", S.gloss, Callable())
	notes.announce("Trench marked along the plan: cut %d, drain %d, dig %d cells. Now 명령하기 (Order) each job; cut and drain before digging there." % [n.cut, n.drain, n.dig])



func wall_dir_near(q: Vector2) -> Vector2:   # which way the wall runs where a part sits (so the gate faces across it)
	var best := Vector2(1, 0); var bd := 6.0
	for w in walls:
		for k in seg_count(w):
			var e := seg_ends(w, k); var d := dist_seg(q, e[0], e[1])
			if d < bd: bd = d; best = ((e[1] as Vector2) - (e[0] as Vector2)).normalized()
	return best


func redraw() -> void:   # (anything changed: the model on the map, the points, the totals)
	look.draw(); _info()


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
	return {"plan": {"walls": ws, "parts": ps, "king": kg}}


func from_save(sv: Dictionary) -> void:   # (a save from before 3.21 has no ids, and its building records inside the walls and parts: they're given ids and handed to Construction through legacy_built)
	var d: Dictionary = sv.get("plan", {})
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


func take_legacy_built() -> Dictionary:   # (for Construction, once, after loading an old save)
	var out := legacy_built; legacy_built = {}; return out


func _take_legacy(id: int, d: Dictionary) -> void:   # an old save's building record, for Construction
	if not d.get("b", {}).is_empty(): legacy_built[id] = d.b
