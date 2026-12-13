extends PanelContainer
## The plan's settings panel: whatever you've tapped on the plan (a stretch of wall, or a part), its settings, built again
## each time the plan or the pick changes. It reads the plan and changes it only through Planning's functions
## (`apply_set`, `deselect`, `toggle_scope`).

const Planning = preload("res://missions/fortress/planning.gd")
const Construction = preload("res://missions/fortress/construction.gd")
const Treasury = preload("res://missions/fortress/treasury.gd")
const Q := preload("res://missions/fortress/ground.gd").Q   # real → game metres
var plan: Planning
var font: Font                  # the site's display font
var box: VBoxContainer          # the rows


func setup(planning: Planning, style_fn: Callable, display_font: Font) -> void:
	plan = planning; font = display_font
	add_theme_stylebox_override("panel", style_fn.call("tag.png", 10, Vector4(16, 10, 16, 12))); visible = false
	box = VBoxContainer.new(); box.add_theme_constant_override("separation", 6); add_child(box)


func refresh() -> void:
	for c in box.get_children(): c.queue_free()
	visible = not plan.sel.is_empty() and plan.on and plan.view.map_view
	if not visible: return
	if plan.sel.has("part"): _part_panel(plan.parts[plan.sel.part]); return
	var w: Dictionary = plan.walls[plan.sel.wall]; var s: Dictionary = w.segs[plan.sel.seg]
	_title("성벽 · wall  (%s)" % ("한 바퀴 · loop" if w.closed else "%d개 구간 · stretches" % plan.seg_count(w)))
	_line("길이 · length: 이 구간 %d m · 전체 %d m" % [roundi(plan.seg_len(w, plan.sel.seg) / Q), roundi(plan.wall_len(w) / Q)])
	_stepper("높이 · height", s, "h", 3, 9, "m")
	_stepper("두께 · thickness", s, "t", 3, 10, "m")
	_options("재료 · material", s, "mat", [["돌", "stone", "stone"], ["벽돌", "brick", "brick"], ["돌+벽돌", "both", "both"]])
	if s.mat != "stone": _options("벽돌 무늬 · brick pattern", s, "pattern", [["一", "rows", 0], ["井", "cross", 1], ["人", "herringbone", 2]])
	_options("여장 · parapet", s, "parapet", [["없음", "none", "none"], ["바깥", "outside", "out"], ["양쪽", "both", "both"]])
	if s.parapet != "none": _stepper("총안 간격 · gun-hole spacing", s, "gap", 2, 6, "m")
	var sc := Button.new(); sc.text = "적용: 성벽 전체 · applies to the whole wall" if plan.scope_all else "적용: 이 구간만 · applies to this stretch"
	sc.add_theme_font_size_override("font_size", 16); sc.pressed.connect(plan.toggle_scope); box.add_child(sc)
	_line("예상 비용 · estimate: %s냥" % Treasury.fmt(roundi(plan.wall_cost(w))))


func _part_panel(p: Dictionary) -> void:
	var kinds := {"gate": "문 · gate", "tower": "망루 · watchtower", "floodgate": "수문 · floodgate", "market": "장터 · market", "shed": "막사 · shed"}
	_title(("%s · %s" % [p.ko, p.en]) if p.king else kinds[p.kind])
	if p.king: _line("전하께서 정하신 자리 · placed by the King")
	if p.kind == "shed": _line("일꾼 %d명이 잠 · sleeps %d workers; keeps the timber and rice by it dry" % [plan.construction.beds(p), plan.construction.beds(p)])
	elif p.kind == "market": _line("성 안 · inside the walls" if plan.inside_walls(Vector2(p.x, p.z)) else "성 밖 · outside the walls: the King wants it inside")
	else: _line("성벽에 붙음 · on a wall" if plan.on_wall(p) else "성벽에 안 붙음: 무너짐 · not on a wall: it will fall")
	var base: float = {"gate": Construction.GATE_L, "tower": Construction.TOWER_L, "floodgate": Construction.PASSAGE, "market": Construction.MARKET_L, "shed": Construction.SHED_L}[p.kind] / Q   # real metres at size 1
	_stepper_m("너비 · width" if p.kind != "floodgate" else "물길 너비 · passage width", p, base)
	if not p.kind in ["market", "shed"]: _options("재료 · material", p, "mat", [["돌", "stone", "stone"], ["벽돌", "brick", "brick"]])   # (a market's stalls are timber)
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
	_line("예상 비용 · estimate: %s냥" % Treasury.fmt(plan.part_cost(p)))


func _title(t: String) -> void:   # the heading, and ✕ to close the panel
	var row := HBoxContainer.new(); box.add_child(row)
	var l := Label.new(); l.text = t; l.add_theme_font_size_override("font_size", 22); l.add_theme_font_override("font", font); l.add_theme_color_override("font_color", Color(0.56, 0.16, 0.12))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(l)
	var x := Button.new(); x.text = "✕"; x.custom_minimum_size = Vector2(56, 48); x.add_theme_font_size_override("font_size", 24); row.add_child(x)
	x.pressed.connect(plan.deselect)


func _line(t: String) -> void:
	var l := Label.new(); l.text = t; l.add_theme_font_size_override("font_size", 17); l.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); box.add_child(l)


func _stepper(name: String, d: Dictionary, key: String, lo: float, hi: float, unit: String, step := 1.0) -> void:
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 8); box.add_child(row)
	var l := Label.new(); l.text = name; l.custom_minimum_size.x = 210; l.add_theme_font_size_override("font_size", 17); l.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); row.add_child(l)
	for sgn in [-1, 1]:
		var b := Button.new(); b.text = "−" if sgn < 0 else "+"; b.custom_minimum_size = Vector2(52, 44); b.add_theme_font_size_override("font_size", 24)
		b.pressed.connect(func(): plan.apply_set(d, key, clampf(float(d[key]) + sgn * step, lo, hi)))
		row.add_child(b)
		if sgn < 0:
			var x := snappedf(float(d[key]), 0.1)
			var v := Label.new(); v.text = ("%d %s" % [int(x), unit] if is_equal_approx(x, roundf(x)) else "%s %s" % [str(x), unit]).strip_edges(); v.custom_minimum_size.x = 70; v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_theme_font_size_override("font_size", 20); v.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); row.add_child(v)


func _stepper_m(name: String, p: Dictionary, base: float) -> void:   # a part's size, in real metres (it's kept as × its usual size): 2 m a press
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 8); box.add_child(row)
	var l := Label.new(); l.text = name; l.custom_minimum_size.x = 210; l.add_theme_font_size_override("font_size", 17); l.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); row.add_child(l)
	var lo := ceilf(base * Construction.SIZES.x); var hi := floorf(base * Construction.SIZES.y)
	for sgn in [-1, 1]:
		var b := Button.new(); b.text = "−" if sgn < 0 else "+"; b.custom_minimum_size = Vector2(52, 44); b.add_theme_font_size_override("font_size", 24)
		b.pressed.connect(func(): plan.apply_set(p, "size", clampf(roundf(float(p.size) * base) + sgn * 2.0, lo, hi) / base))
		row.add_child(b)
		if sgn < 0:
			var v := Label.new(); v.text = "%d m" % roundi(float(p.size) * base); v.custom_minimum_size.x = 70; v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_theme_font_size_override("font_size", 20); v.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); row.add_child(v)


func _options(name: String, d: Dictionary, key: String, opts: Array) -> void:   # [korean, english, value]: on one row with its name
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 6); box.add_child(row)
	var l := Label.new(); l.text = name; l.custom_minimum_size.x = 210; l.add_theme_font_size_override("font_size", 17); l.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); row.add_child(l)
	for o in opts:
		var b := Button.new(); b.text = "%s\n%s" % [o[0], o[1]]; b.custom_minimum_size = Vector2(104, 52); b.add_theme_font_size_override("font_size", 15)
		if d[key] == o[2]: b.modulate = Color(1.3, 1.15, 0.6)
		b.pressed.connect(func(): plan.apply_set(d, key, o[2])); row.add_child(b)
