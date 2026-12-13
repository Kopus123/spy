extends Control
## The King's orders (what he asked for at the council, court.json "requirements"), and how far the fortress meets
## each: a list you open from the site (어명 · King's orders). Each order counts only once it's built and standing, not
## just planned. It reads Planning and Construction and changes nothing.
## What he adds when a visit didn't please him comes from the visits (royal_visit.gd).
## At the bottom, 완공: you say the fortress is finished (tap twice), and the big attack is coming (war.gd).

const Planning = preload("res://missions/fortress/planning.gd")
const Construction = preload("res://missions/fortress/construction.gd")
const INK := Color(0.137, 0.09, 0.063)
const GOOD := Color(0.2, 0.42, 0.16)
const RED := Color(0.6, 0.1, 0.06)

var plan: Planning
var construction: Construction
var paper: PanelContainer
var rows: VBoxContainer
var finish: Callable                        # (the site) you've said it's finished: War plans the big attack
var is_finished: Callable                   # → said already
var finish_b: Button
var extra: Callable                         # → what the King added at a visit (royal_visit.gd), the same shape as orders()


func setup(the_plan: Planning, the_construction: Construction, stylebox: Callable, button: Callable) -> void:
	plan = the_plan; construction = the_construction
	visible = false; z_index = 30; mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper = PanelContainer.new(); paper.add_theme_stylebox_override("panel", stylebox.call("tag.png", 10, Vector4(22, 14, 22, 16))); add_child(paper)
	var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 8); paper.add_child(col)
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 14); col.add_child(top)
	var t := Label.new(); t.text = "어명 · the King's orders"; t.add_theme_font_size_override("font_size", 23); t.add_theme_color_override("font_color", RED); t.size_flags_horizontal = Control.SIZE_EXPAND_FILL; t.size_flags_vertical = Control.SIZE_SHRINK_CENTER; top.add_child(t)
	var x: Button = button.call(top, "닫기\nclose", 16, Vector2(100, 52)); x.pressed.connect(func(): visible = false)
	rows = VBoxContainer.new(); rows.add_theme_constant_override("separation", 6); col.add_child(rows)
	finish_b = button.call(col, "완공\nit's finished", 16, Vector2(150, 56)); finish_b.pressed.connect(_finish)


func _finish() -> void:   # tap twice: from then on the big attack is coming
	if is_finished.call(): return
	if finish_b.text.begins_with("완공\n"): finish_b.text = "정말?\nsure? tap again"; return
	finish.call(); show_list()

func layout(r: Vector2) -> void:
	paper.position = Vector2(184, 70); paper.custom_minimum_size.x = minf(760.0, r.x - 340.0)


func toggle() -> void:
	visible = not visible
	if visible: show_list()


func show_list() -> void:
	if is_finished.is_valid(): finish_b.visible = true; finish_b.disabled = is_finished.call(); finish_b.text = "완공을 알림\nsaid it's finished" if is_finished.call() else "완공\nit's finished"
	for c in rows.get_children(): c.queue_free()
	for o in orders():
		var l := Label.new(); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.text = ("✓  " if o[1] else "·  ") + o[0] + ("" if o[1] or o[2] == "" else "\n      " + o[2])
		l.add_theme_font_size_override("font_size", 18); l.add_theme_color_override("font_color", GOOD if o[1] else INK); rows.add_child(l)


func orders() -> Array:   # [the order (Korean only: the King said it; the user: no English giving it away), met?, what's still missing]
	var out: Array = []
	# 성벽은 성을 빙 둘러야 한다: a ring of wall, every stretch of it standing
	var ring := not plan.walls.is_empty() and plan.problem_list().all(func(p): return not String(p[0]).begins_with("the walls don't go all the way round"))
	var standing := 0; var all_segs := 0
	for w in plan.walls:
		for k in w.segs.size():
			all_segs += 1
			if _standing(w.segs[k]): standing += 1
	out.append(["성벽이 성을 빙 두름", ring and all_segs > 0 and standing == all_segs,
		"the plan isn't a closed ring yet" if not ring else "%d of %d stretches built and standing" % [standing, all_segs]])
	# 문은 동서남북에 하나씩: the King's four gates
	var kings: Array = plan.parts.filter(func(p): return p.get("king", false) and p.kind == "gate")
	var up: Array = kings.filter(func(p): return _standing(p))
	out.append(["동서남북에 문", kings.size() >= 4 and up.size() == kings.size(),
		"built: %s" % (", ".join(up.map(func(p): return String(p.get("key", "")))) if not up.is_empty() else "none yet")])
	# 북문이 가장 커야 한다: the north gate the biggest
	var north: Array = kings.filter(func(p): return p.get("key", "") == "north")
	var biggest: bool = not north.is_empty() and plan.parts.filter(func(p): return p.kind == "gate").all(func(p): return float(p.size) <= float(north[0].size) + 0.001)
	out.append(["북문이 가장 큼", biggest and not north.is_empty() and _standing(north[0]),
		"another gate is wider than the north gate" if not biggest else "the north gate isn't built yet"])
	# 성 안에 장터: a market inside the walls
	var markets: Array = plan.parts.filter(func(p): return p.kind == "market")
	var inside: Array = markets.filter(func(p): return plan.inside_walls(Vector2(p.x, p.z)))
	out.append(["성 안에 장터", inside.any(func(p): return _standing(p)),
		"none planned (설계 → 장터)" if markets.is_empty() else ("it's outside the walls" if inside.is_empty() else "not built yet")])
	# 물길에는 수문: a floodgate wherever the wall crosses the stream
	var crossing := plan.problem_list().any(func(p): return String(p[0]).begins_with("no floodgate where the wall crosses"))
	var gates: Array = plan.parts.filter(func(p): return p.kind == "floodgate")
	out.append(["물길에 수문", not crossing and not gates.is_empty() and gates.all(func(p): return _standing(p)),
		"a crossing has no floodgate planned" if crossing else ("none planned" if gates.is_empty() else "not all built yet")])
	# 품삯을 제대로 주어라: wages paid properly (every job pays the proper wage, in money and rice)
	out.append(["품삯을 제대로 줌", true, ""])
	if extra.is_valid(): out.append_array(extra.call())
	return out


func all_met() -> bool:
	return orders().all(func(o): return o[1])


func _standing(d: Dictionary) -> bool:   # built, and not fallen (cracked or damaged still stands)
	return construction.standing(d)
