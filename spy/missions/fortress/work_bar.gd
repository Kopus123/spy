extends Control
## The work bar, at the bottom of the map: the tools (cut, dig, pack, drain mark ground for Groundworks; build picks
## stretches and parts for Construction; erase), what's marked or picked and what it costs, and the order button. A finger
## on the map with a tool chosen paints (or picks); anything else goes on to the view. Plan mode puts its own bar here instead.

const TOOLS := ["cut", "dig", "pack", "drain", "build", "erase"]
const Groundworks = preload("res://missions/fortress/groundworks.gd")
const Construction = preload("res://missions/fortress/construction.gd")
const Treasury = preload("res://missions/fortress/treasury.gd")
const MapPlayer = preload("res://missions/fortress/map_player.gd")
const TalkBox = preload("res://gui/talk_box.gd")
var groundworks: Groundworks
var construction: Construction
var roads: Node3D                          # (picked roads are ordered from here too, with 닦다)
var view: MapPlayer
var box: TalkBox
var sb: Callable                           # (image, margin) → one of the site's panel styles
var tool := ""                             # "", or one of TOOLS
var tool_bs := {}
var order_b: Button
var cost_l: Label
var painting := false
var tap_at := Vector2(-1, -1)              # (packing: a finger down that hasn't moved yet; let go there and it's a tap: the whole dug patch)


func setup(button: Callable, style_fn: Callable, works: Groundworks, building: Construction, map_player: MapPlayer, talk_box: TalkBox) -> void:   # (the site adds it to the screen first, under the plan's switch)
	groundworks = works; construction = building; view = map_player; box = talk_box; sb = style_fn
	visible = false; mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := Panel.new(); var st := StyleBoxTexture.new(); st.texture = load("res://ui/dlg_frame.jpg")
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: st.set_texture_margin(side, 40)
	bg.add_theme_stylebox_override("panel", st); bg.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(bg)
	for k in TOOLS:
		var b: Button = button.call(self, {"cut": "베기\ncut", "dig": "파기\ndig", "pack": "다지기\npack", "drain": "물 빼기\ndrain", "build": "쌓기\nbuild", "erase": "지우기\nerase"}[k], 21, Vector2(120, 96))
		b.pressed.connect(func():
			tool = "" if tool == k else k; _tool_marks()
			if tool == "cut": groundworks.notes.announce("베기 · cut: the pines (소나무) stand on the grey hill and give timber; the green patches are brush (덤불), cleared for nothing.", false, "cut_how")   # (the playtester cut the brush for timber and got none)
			if tool == "pack": groundworks.notes.announce("다지기 · pack: tap a dug trench to mark all of it, or drag to paint part of it.", false, "pack_how"))
		tool_bs[k] = b
	cost_l = Label.new(); cost_l.add_theme_font_size_override("font_size", 18); cost_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; cost_l.add_theme_color_override("font_color", Color(0.96, 0.92, 0.82))
	cost_l.add_theme_color_override("font_outline_color", Color(0, 0, 0)); cost_l.add_theme_constant_override("outline_size", 4); add_child(cost_l)
	order_b = button.call(self, "명령하기\ngive the order", 22, Vector2(220, 96)); order_b.pressed.connect(_order)
	groundworks.marks_changed.connect(cost_text); construction.picks_changed.connect(cost_text)
	_tool_marks()


func layout(r: Vector2) -> void:
	position = Vector2(0, r.y - 120); size = Vector2(r.x, 120)
	var x := maxf(124.0, (r.x - (TOOLS.size() * 124 - 4 + 14 + 220)) / 2.0)   # (right of the plan / work switch)
	for k in TOOLS: tool_bs[k].position = Vector2(x, 12); x += 124
	order_b.position = Vector2(x + 10, 12)
	_place_cost()


func _place_cost() -> void:   # the cost over the map, right above 명령하기 (in the bar it was cut off by the button)
	cost_l.reset_size(); cost_l.position = Vector2(order_b.position.x + order_b.size.x - cost_l.size.x, -cost_l.size.y - 6)


func put_down() -> void:   # (the map closed: no tool in hand)
	tool = ""; _tool_marks()


func input(e: InputEvent) -> bool:   # a finger on the map with a tool: painting (press, drag, let go) or picking what to build; true if it used it
	if not view.map_view or tool == "" or view.touches.size() >= 2: return false
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if tool == "build":   # building: tap stretches of the plan to pick them
			if e.pressed: construction.toggle_pick(e.position)
			return true
		if tool == "pack":   # packing: a tap marks the whole dug patch under it; a drag paints, like the other tools
			if e.pressed: tap_at = e.position; painting = false
			elif tap_at.x >= 0: groundworks.fill_at(tap_at, tool); tap_at = Vector2(-1, -1)
			else: painting = false
			return true
		painting = e.pressed
		if e.pressed and groundworks.paint_at(e.position, tool): painting = false
		return true
	if e is InputEventMouseMotion and tool == "pack" and tap_at.x >= 0 and e.position.distance_to(tap_at) > 12.0:   # (it moved: a drag after all)
		painting = not groundworks.paint_at(tap_at, tool); tap_at = Vector2(-1, -1)
	if e is InputEventMouseMotion and painting and tool != "build":
		if groundworks.paint_at(e.position, tool): painting = false
		return true
	return false


func stop_painting() -> void:   # (two fingers came down: that's zoom and slide, never paint)
	painting = false; tap_at = Vector2(-1, -1)


func _tool_marks() -> void:   # the chosen tool lit; the cost of what's marked
	for k in tool_bs:
		var name := "btn_120x96%s.png" % ("_sel" if k == tool else "")
		var st: StyleBox
		if ResourceLoader.exists("res://ui/" + name): var t := StyleBoxTexture.new(); t.texture = load("res://ui/" + name); st = t
		else: st = sb.call("btn_sel.png" if k == tool else "btn.png", 16)
		for s in ["normal", "hover", "pressed", "focus"]: tool_bs[k].add_theme_stylebox_override(s, st)
	cost_text()


func cost_text() -> void:   # what's marked and picked, and what it costs
	var n: Dictionary = groundworks.marked()
	var lines: Array = []
	for k in n:
		if n[k] > 0: lines.append("%s %d칸 · %s냥 · 쌀 %d섬" % [String(Groundworks.NAMES[k]).split(" · ")[0], n[k], Treasury.fmt(groundworks.cost(k)), groundworks.treasury.rice_for(groundworks.cost(k))])
	if construction.has_picks():
		var tb := construction.picked_timber()
		lines.append("쌓기 %s\n%s냥 · 쌀 %d섬%s" % [construction.picks_text(), Treasury.fmt(construction.picked_cost()), construction.treasury.rice_for(construction.picked_cost()), (" · 목재 %d" % tb) if tb > 0 else ""])   # (the playtest: the timber it needed only showed once the order failed)
	if roads != null and roads.has_picks(): lines.append("%s\n%s냥 · 쌀 %d섬" % [roads.picks_text(), Treasury.fmt(roads.picked_cost()), construction.treasury.rice_for(roads.picked_cost())])
	cost_l.text = "\n".join(lines)
	cost_l.visible = not lines.is_empty()
	_place_cost()


func _order() -> void:   # what's marked (or picked), said to the foreman: the verb, then the ending
	if box.double_tap(): return   # (a fast second tap on 다음 that landed here as the box closed)
	if roads != null and roads.has_picks() and not groundworks.has_marks():   # roads are ordered on their own: 닦다, not 쌓다
		if construction.has_picks(): groundworks.notes.announce("Order the road on its own: walls and gates are stacked (쌓다), a road is made (닦다). Unpick one or the other.", true); return
		roads.order(); return
	if tool == "build" or (not groundworks.has_marks() and construction.has_picks()): construction.order(); return
	groundworks.order(tool)
