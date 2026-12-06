extends Node3D
const Lines = preload("res://lines.gd")   # the Korean comes from spy/data/fortress.json
## Mission 2 (the user's idea): building Hwaseong Fortress at Suwon, in three builds that grow with your reputation.
## Build 1 is a watchtower. This piece: the King, on his throne at the empty site with his servants, orders it; the master
## stonemason (석수) teaches you how to order workers (-아라/-어라, 오다 → -너라, never -세요/-십시오 to them); then you stand
## on the roped-off spot and order the stone brought: pick the verb, then the ending. Wrong Korean wastes money; run out
## and the work stops. Walk up to someone and their button pops up. Grey-box shapes; everyone masked by rank (no faces).

static var D: Dictionary = Lines.data("fortress")
const BLOCK := Vector3(1.6, 0.8, 1.4)     # one building stone
const KING_AT := Vector3(0, 0, -14)       # the royal dais (the King faces the site, +z)
const QUARRY := Vector3(-16, 0, 8)        # the stone pile, where the stonemason and the workers wait
const SITE := Vector3(14, 0, 4)           # the watchtower's spot, roped off
const REACH := 4.5                        # walk this close and their button pops up
var test := false
var cam: Camera3D
var yaw := 0.0
var pitch := -0.5
var dist := 24.0
var player: Node3D
var king: Node3D
var craftsman: Node3D
var target := Vector3.ZERO
var workers: Array = []                   # {node, state: idle / to_pile / to_site, carry, wait}
var stone_pile: Node3D
var site_pile: Node3D
var pressed := false
var press_at := Vector2.ZERO
var dragging := false
var touches := {}
var pinch_from := 0.0
var mats := {}
# the story so far: king → craftsman → order → hauling → done (or failed: the money ran out)
var stage := "king"
var money := 0
var picked_up := 0                        # stones taken from the pile for the site
var delivered := 0                        # stones set down at the site
# screen
var money_l: Label
var goal_l: Label
var tip_l: Label
var near_b: Button
var near := ""
var talk_p: Panel
var who_l: Label
var ko_l: RichTextLabel
var note_l: Label
var next_b: Button
var reply_b: Button
var talk_q: Array = []
var talk_reply := ""
var talk_then: Callable
var order_p: Panel
var order_frame: Label
var order_ask: Label
var order_row: HBoxContainer
var order_verb: Dictionary = {}
var fail_p: Panel


func _ready() -> void:
	test = "--fortresstest" in OS.get_cmdline_user_args()
	money = D.money
	_materials()
	_world()
	_build_court()
	_build_site()
	_build_people()
	_build_hud()
	_set_goal()
	_place_camera()
	if test: _run_test()


func _mat(k: String, col: Color, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = rough; mats[k] = m; return m


func _materials() -> void:
	_mat("ground", Color(0.42, 0.46, 0.3)); _mat("dirt", Color(0.52, 0.42, 0.3)); _mat("hill", Color(0.26, 0.36, 0.24))
	_mat("stone", Color(0.72, 0.7, 0.66)); _mat("stone_new", Color(0.82, 0.8, 0.74)); _mat("brick", Color(0.42, 0.42, 0.44))
	_mat("wood", Color(0.45, 0.28, 0.16)); _mat("red", Color(0.62, 0.17, 0.12)); _mat("green", Color(0.2, 0.45, 0.36))
	_mat("roof", Color(0.2, 0.21, 0.23)); _mat("cloth", Color(0.86, 0.82, 0.72)); _mat("skin", Color(0.86, 0.68, 0.52))
	_mat("hat", Color(0.08, 0.08, 0.09)); _mat("robe", Color(0.2, 0.32, 0.6)); _mat("pole", Color(0.6, 0.45, 0.28))
	_mat("rag", Color(0.74, 0.68, 0.56)); _mat("rag_seam", Color(0.5, 0.44, 0.34)); _mat("lacquer", Color(0.05, 0.05, 0.07), 0.25); _mat("gold", Color(0.85, 0.66, 0.28), 0.4); _mat("cord", Color(0.62, 0.14, 0.12))
	_mat("king_robe", Color(0.72, 0.1, 0.1)); _mat("servant", Color(0.24, 0.4, 0.3)); _mat("craft_robe", Color(0.55, 0.5, 0.42))
	_mat("mask_white", Color(0.93, 0.91, 0.86), 0.5); _mat("mask_wood", Color(0.55, 0.37, 0.2), 0.6)
	_mat("navy", Color(0.1, 0.16, 0.36)); _mat("peak", Color(0.2, 0.5, 0.32)); _mat("moon", Color(0.95, 0.95, 0.92)); _mat("sun", Color(0.85, 0.18, 0.12))
	_mat("rope", Color(0.85, 0.75, 0.5)); _mat("flag_y", Color(0.9, 0.75, 0.2)); _mat("rubble", Color(0.6, 0.58, 0.55))


func _box(parent: Node3D, size: Vector3, at: Vector3, mat: String, rot := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = size; mi.mesh = b; mi.material_override = mats[mat]
	mi.position = at; mi.rotation.y = rot; parent.add_child(mi); return mi


func _ball(parent: Node3D, r: float, at: Vector3, mat: String, squash := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var s := SphereMesh.new(); s.radius = r; s.height = r * 2; mi.mesh = s; mi.material_override = mats[mat]
	mi.position = at; mi.scale = squash; parent.add_child(mi); return mi


func _world() -> void:
	var env := WorldEnvironment.new(); var e := Environment.new()
	var sky := Sky.new(); var sm := ProceduralSkyMaterial.new(); sm.sky_top_color = Color(0.38, 0.55, 0.8); sm.sky_horizon_color = Color(0.78, 0.82, 0.86)
	sm.ground_horizon_color = Color(0.6, 0.6, 0.55); sky.sky_material = sm; e.sky = sky; e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.ambient_light_energy = 0.8; e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e; add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, -35, 0); sun.light_energy = 1.2; sun.shadow_enabled = true; add_child(sun)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(400, 400); g.mesh = pm; g.material_override = mats.ground; add_child(g)
	var d := MeshInstance3D.new(); var dm := PlaneMesh.new(); dm.size = Vector2(20, 16); d.mesh = dm; d.material_override = mats.dirt; d.position = SITE + Vector3(-2, 0.01, 0); add_child(d)
	for h in [[Vector3(-40, 0, -95), 42.0], [Vector3(25, 0, -110), 55.0], [Vector3(80, 0, -85), 35.0], [Vector3(-95, 0, -40), 38.0]]:   # 팔달산 and the hills round Suwon
		_ball(self, h[1], h[0], "hill", Vector3(1, 0.32, 1))


func _prism(parent: Node3D, size: Vector3, at: Vector3, mat: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var pr := PrismMesh.new(); pr.size = size; mi.mesh = pr; mi.material_override = mats[mat]; mi.position = at; parent.add_child(mi); return mi


func _roof(parent: Node3D, at: Vector3, size: Vector3) -> void:   # a tiled roof: a low wide prism with eaves curling up at the corners (for the builds to come)
	_prism(parent, size, at, "roof")
	_box(parent, Vector3(size.x + 0.6, 0.18, size.z + 0.6), at - Vector3(0, size.y / 2 - 0.05, 0), "roof")
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			var tip := _box(parent, Vector3(1.0, 0.18, 0.4), at + Vector3(sx * (size.x / 2 + 0.2), -size.y / 2 + 0.25, sz * (size.z / 2 + 0.2)), "roof")
			tip.rotation = Vector3(0, PI / 4 * sx * sz, 0.35 * sx)


func _build_court() -> void:   # the King's dais: two stone steps, the throne, the sun-moon-five-peaks screen behind, a red canopy, servants with flags
	var c := Node3D.new(); c.position = KING_AT; add_child(c)
	_box(c, Vector3(11, 0.6, 8), Vector3(0, 0.3, 0), "stone"); _box(c, Vector3(7, 0.6, 5), Vector3(0, 0.9, -1.0), "stone")
	_box(c, Vector3(3, 0.3, 1.0), Vector3(0, 0.15, 4.4), "stone")
	_box(c, Vector3(6.4, 3.8, 0.2), Vector3(0, 3.1, -3.3), "wood")   # the screen's frame…
	_box(c, Vector3(6.0, 3.4, 0.2), Vector3(0, 3.1, -3.2), "navy")   # …its night-blue sky…
	for k in 5: _prism(c, Vector3(1.4, 1.2 + (k % 2) * 0.7 + (0.5 if k == 2 else 0.0), 0.1), Vector3(-2.4 + k * 1.2, 1.4 + (0.6 + (k % 2) * 0.35 + (0.25 if k == 2 else 0.0)), -3.08), "peak")   # …five peaks
	_ball(c, 0.38, Vector3(-1.9, 4.1, -3.06), "sun", Vector3(1, 1, 0.2)); _ball(c, 0.32, Vector3(1.9, 4.1, -3.06), "moon", Vector3(1, 1, 0.2))
	_box(c, Vector3(1.8, 0.3, 1.3), Vector3(0, 1.65, -1.6), "red")   # the throne
	_box(c, Vector3(2.0, 2.0, 0.25), Vector3(0, 2.5, -2.3), "red"); _box(c, Vector3(2.0, 0.12, 0.35), Vector3(0, 3.55, -2.3), "gold")
	for s in [-1, 1]: _box(c, Vector3(0.2, 0.6, 1.3), Vector3(s * 0.95, 2.0, -1.6), "red")
	var pole := MeshInstance3D.new(); var pc := CylinderMesh.new(); pc.top_radius = 0.08; pc.bottom_radius = 0.08; pc.height = 4.6; pole.mesh = pc; pole.material_override = mats.wood
	pole.position = Vector3(1.4, 3.5, -0.4); c.add_child(pole)
	var can := MeshInstance3D.new(); var cc := CylinderMesh.new(); cc.top_radius = 0.3; cc.bottom_radius = 2.0; cc.height = 0.6; can.mesh = cc; can.material_override = mats.red
	can.position = Vector3(0.4, 5.6, -1.2); c.add_child(can); _ball(c, 0.25, Vector3(0.4, 6.0, -1.2), "gold")
	king = _person("king_robe", "crown", "king"); king.position = KING_AT + Vector3(0, 1.35, -1.5); add_child(king)   # sat on the throne
	for at in [Vector3(-4.3, 0.6, 2.2), Vector3(4.3, 0.6, 2.2), Vector3(-4.3, 0.6, -1.2), Vector3(4.3, 0.6, -1.2)]:
		var s := _person("servant", "band", "servant"); s.position = KING_AT + at; add_child(s)
		if at.z > 0:   # the front two hold banners
			_box(s, Vector3(0.08, 3.6, 0.08), Vector3(0.45, 1.8, 0.2), "wood")
			_box(s, Vector3(0.05, 1.0, 0.8), Vector3(0.45, 3.1, 0.6), "flag_y" if at.x < 0 else "red")


func _build_site() -> void:   # the watchtower's spot roped off on bare earth, and the stone pile across the field
	var half := 3.0
	for sx in [-1, 1]:
		for sz in [-1, 1]: _box(self, Vector3(0.15, 1.0, 0.15), SITE + Vector3(sx * half, 0.5, sz * half), "pole")
	for k in 2:
		_box(self, Vector3(half * 2, 0.06, 0.06), SITE + Vector3(0, 0.85, (k * 2 - 1) * half), "rope")
		_box(self, Vector3(0.06, 0.06, half * 2), SITE + Vector3((k * 2 - 1) * half, 0.85, 0), "rope")
	site_pile = Node3D.new(); site_pile.position = SITE + Vector3(-5.0, 0, -2.2); add_child(site_pile)
	stone_pile = Node3D.new(); stone_pile.position = QUARRY; add_child(stone_pile)
	for k in 20: _box(stone_pile, BLOCK * 0.95, Vector3((k % 4) * 1.7 - 2.5, 0.4 + (k / 8) * 0.8, ((k / 4) % 2) * 1.5), "stone_new", 0.1 * (k % 3))


func _person(col: String, head: String, role: String) -> Node3D:   # a figure: body, head, headwear, and a mask that says who they are (no faces, ever)
	var p := Node3D.new()
	var b := MeshInstance3D.new(); var cap := CapsuleMesh.new(); cap.radius = 0.38; cap.height = 1.5; b.mesh = cap; b.material_override = mats[col]; b.position = Vector3(0, 0.75, 0); p.add_child(b)
	_ball(p, 0.24, Vector3(0, 1.72, 0), "skin")
	match head:
		"gat":   # an official's black gat: a wide brim and a crown
			_box(p, Vector3(0.9, 0.04, 0.9), Vector3(0, 1.9, 0), "hat")
			var c := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.16; cy.bottom_radius = 0.2; cy.height = 0.3; c.mesh = cy; c.material_override = mats.hat; c.position = Vector3(0, 2.06, 0); p.add_child(c)
		"crown":   # the King's 익선관: a black cap with two wings standing up at the back
			var c := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.22; cy.bottom_radius = 0.26; cy.height = 0.32; c.mesh = cy; c.material_override = mats.hat; c.position = Vector3(0, 1.95, 0); p.add_child(c)
			for s in [-1, 1]: _box(p, Vector3(0.18, 0.26, 0.04), Vector3(s * 0.14, 2.18, -0.14), "hat")
		_: _box(p, Vector3(0.5, 0.08, 0.5), Vector3(0, 1.93, 0), "cloth")   # a headband
	_mask(p, role)
	return p


func _mask(p: Node3D, role: String) -> void:   # masks mark rank: you can tell who someone is from across the site
	if role == "worker":   # a rag: a sheet of rough cloth hung from the headband over the face, seams sewn across
		_box(p, Vector3(0.5, 0.56, 0.05), Vector3(0, 1.66, 0.25), "rag")
		for s in [-1, 1]: _box(p, Vector3(0.05, 0.5, 0.36), Vector3(s * 0.25, 1.68, 0.08), "rag")   # (it wraps round the sides)
		for y in [1.56, 1.76]: _box(p, Vector3(0.5, 0.025, 0.06), Vector3(0, y, 0.255), "rag_seam")
		return
	# the rest: a smooth mask on a rim, tied on with a cord. Official: black lacquer, gold rim. King: gold, red rim.
	# Stonemason: carved wood on dark. Servant: plain white.
	var face: String = {"official": "lacquer", "king": "gold", "craftsman": "mask_wood", "servant": "mask_white"}[role]
	var rim: String = {"official": "gold", "king": "red", "craftsman": "hat", "servant": "cloth"}[role]
	_ball(p, 0.25, Vector3(0, 1.7, 0.2), rim, Vector3(0.96, 1.12, 0.3))
	_ball(p, 0.25, Vector3(0, 1.7, 0.225), face, Vector3(0.88, 1.04, 0.3))
	var cord := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.255; cy.bottom_radius = 0.255; cy.height = 0.035; cord.mesh = cy; cord.material_override = mats.cord
	cord.position = Vector3(0, 1.78, 0); p.add_child(cord)


func _build_people() -> void:
	player = _person("robe", "gat", "official"); player.position = Vector3(1, 0, 4); add_child(player); target = player.position
	craftsman = _person("craft_robe", "band", "craftsman"); craftsman.position = QUARRY + Vector3(3.5, 0, -3.0); craftsman.rotation.y = 0.6; add_child(craftsman)
	for k in 6:
		var w := _person("cloth", "band", "worker"); w.position = QUARRY + Vector3(-4.0 + k * 1.6, 0, 4.0 + (k % 2) * 0.8); add_child(w)
		workers.append({"node": w, "state": "idle", "carry": null, "wait": 0.0})


# ---------------------------------------------------------------- the screen

func _label(parent: Node, s: String, size: int, col: Color, at: Vector2) -> Label:
	var l := Label.new(); l.text = s; l.position = at; l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0)); l.add_theme_constant_override("outline_size", 6); parent.add_child(l); return l


func _button(parent: Node, s: String, size: int, at: Vector2, sz: Vector2) -> Button:
	var b := Button.new(); b.text = s; b.add_theme_font_size_override("font_size", size); b.position = at; b.size = sz; b.custom_minimum_size = sz
	var st := StyleBoxFlat.new(); st.bg_color = Color(0.16, 0.12, 0.08, 0.95); st.border_color = Color(0.85, 0.66, 0.28); st.set_border_width_all(3); st.set_corner_radius_all(10)
	for k in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(k, st)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: b.add_theme_color_override(k, Color(1, 0.95, 0.82))
	parent.add_child(b); return b


func _panel(parent: Node, at: Vector2, sz: Vector2, a := 0.9) -> Panel:
	var p := Panel.new(); p.position = at; p.size = sz
	var st := StyleBoxFlat.new(); st.bg_color = Color(0.05, 0.05, 0.07, a); st.border_color = Color(0.85, 0.66, 0.28); st.border_width_top = 3; p.add_theme_stylebox_override("panel", st)
	parent.add_child(p); return p


func _build_hud() -> void:
	var cl := CanvasLayer.new(); add_child(cl)
	_label(cl, "화성 · Hwaseong  ·  수원 · Suwon", 22, Color(0.95, 0.9, 0.8), Vector2(24, 12))
	money_l = _label(cl, "", 34, Color(1, 0.85, 0.4), Vector2(24, 44))
	goal_l = _label(cl, "", 24, Color(1, 1, 1), Vector2(24, 92))
	tip_l = _label(cl, "Drag to look around  ·  tap the ground to walk  ·  pinch or + / − to zoom", 18, Color(1, 1, 1), Vector2(24, 680))
	var menu := _button(cl, "MENU", 20, Vector2(1150, 10), Vector2(116, 52))
	menu.pressed.connect(func(): get_tree().change_scene_to_file("res://menu.tscn"))
	for k in 2:
		var z := _button(cl, ["+", "−"][k], 34, Vector2(1190, 250 + k * 84), Vector2(76, 76))
		z.pressed.connect(func(): dist = clampf(dist * (0.8 if k == 0 else 1.25), 8.0, 70.0); _place_camera())
	near_b = _button(cl, "", 30, Vector2(400, 560), Vector2(480, 100)); near_b.visible = false
	near_b.pressed.connect(_on_near)
	# talking: who, their line (hard words glossed), a teaching note, then next (or your reply)
	talk_p = _panel(cl, Vector2(0, 430), Vector2(1280, 290)); talk_p.visible = false
	who_l = _label(talk_p, "", 24, Color(1, 0.8, 0.4), Vector2(40, 14))
	ko_l = RichTextLabel.new(); ko_l.bbcode_enabled = true; ko_l.position = Vector2(40, 52); ko_l.size = Vector2(1200, 110); ko_l.add_theme_font_size_override("normal_font_size", 34)
	ko_l.mouse_filter = Control.MOUSE_FILTER_IGNORE; talk_p.add_child(ko_l)
	note_l = _label(talk_p, "", 23, Color(1, 0.95, 0.65), Vector2(40, 162))
	next_b = _button(talk_p, "다음 ▶", 30, Vector2(1060, 196), Vector2(190, 84)); next_b.pressed.connect(_talk_next)
	reply_b = _button(talk_p, "", 30, Vector2(40, 196), Vector2(980, 84)); reply_b.visible = false; reply_b.pressed.connect(_talk_end)
	# ordering: the sentence with its blank, the question, three big choices
	order_p = _panel(cl, Vector2(0, 400), Vector2(1280, 320)); order_p.visible = false
	order_frame = _label(order_p, "", 44, Color(1, 1, 1), Vector2(40, 14))
	order_ask = _label(order_p, "", 24, Color(1, 0.95, 0.65), Vector2(40, 82))
	order_row = HBoxContainer.new(); order_row.position = Vector2(40, 140); order_row.add_theme_constant_override("separation", 24); order_p.add_child(order_row)
	var x := _button(order_p, "✕", 30, Vector2(1170, 14), Vector2(84, 76)); x.pressed.connect(func(): order_p.visible = false)
	# out of money
	fail_p = _panel(cl, Vector2(0, 0), Vector2(1280, 720), 0.85); fail_p.visible = false
	var fl := _label(fail_p, D.fail, 34, Color(1, 0.8, 0.7), Vector2(120, 220)); fl.size = Vector2(1040, 200); fl.autowrap_mode = TextServer.AUTOWRAP_WORD; fl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var again := _button(fail_p, "다시 하기 · Try again", 32, Vector2(440, 470), Vector2(400, 100)); again.pressed.connect(func(): get_tree().reload_current_scene())
	cam = Camera3D.new(); cam.fov = 55; add_child(cam)


func _busy() -> bool:
	return talk_p.visible or order_p.visible or fail_p.visible


func _set_goal() -> void:
	money_l.text = "돈 %d냥" % money
	goal_l.text = {"king": "The King has come to the site. Walk up to him.", "craftsman": "Find the master stonemason (석수) by the stone pile.",
		"order": "Stand on the roped-off spot and order the stone brought.", "hauling": "The workers are bringing the stone: %d of %d." % [delivered, D.haul],
		"done": D.done, "failed": ""}[stage]


func _gloss(s: String) -> String:   # 성[fortress] → 성 (fortress), small and blue
	return RegEx.create_from_string("\\[([^\\]]+)\\]").sub(s, "[color=#8fc7ff][font_size=22] ($1)[/font_size][/color]", true)


# ---------------------------------------------------------------- walking up to people

func _on_near() -> void:
	match near:
		"king": _talk(D.king, D.king_reply, func(): stage = "craftsman"; _set_goal())
		"craftsman": _talk(D.craftsman, D.craftsman_reply, func(): stage = "order"; _set_goal())
		"order": _open_order()


func _near_now() -> String:   # who (or what) you're close enough to, for the stage you're at
	var at := player.position
	match stage:
		"king": return "king" if at.distance_to(KING_AT + Vector3(0, 0, 5.5)) < REACH else ""
		"craftsman": return "craftsman" if at.distance_to(craftsman.position) < REACH else ""
		"order": return "order" if at.distance_to(SITE) < REACH else ""
	return ""


func _talk(lines: Array, reply: String, then: Callable) -> void:
	talk_q = lines.duplicate(); talk_reply = reply; talk_then = then
	talk_p.visible = true; near_b.visible = false; tip_l.visible = false
	_talk_show()


func _talk_show() -> void:
	var l: Dictionary = talk_q[0]
	who_l.text = l.who; ko_l.text = _gloss(l.ko); note_l.text = l.get("note", "")
	var last := talk_q.size() == 1
	reply_b.visible = last and talk_reply != ""; reply_b.text = "▶  " + talk_reply.replace("[", " (").replace("]", ")")
	next_b.visible = not reply_b.visible; next_b.text = "다음 ▶" if not last else "OK ▶"


func _talk_next() -> void:
	if talk_q.size() > 1: talk_q.pop_front(); _talk_show()
	else: _talk_end()


func _talk_end() -> void:
	talk_p.visible = false; tip_l.visible = true
	if talk_then.is_valid(): talk_then.call()
	if money <= 0 and stage != "failed": stage = "failed"; fail_p.visible = true
	_set_goal()


# ---------------------------------------------------------------- giving an order: the verb, then the ending

func _open_order() -> void:
	order_p.visible = true; near_b.visible = false; order_verb = {}
	order_frame.text = D.order.frame; order_ask.text = D.order.ask_verb
	var verbs: Array = D.order.verbs.duplicate(); verbs.shuffle()
	_choices(verbs.map(func(v): return [v.stem + "\n" + v.en, v]), _pick_verb)


func _choices(opts: Array, then: Callable) -> void:   # three big buttons: [text, what it means]
	for c in order_row.get_children(): c.queue_free()
	for o in opts:
		var b := _button(order_row, o[0], 32, Vector2.ZERO, Vector2(376, 130))
		b.pressed.connect(func(): then.call(o[1]))


func _pick_verb(v: Dictionary) -> void:
	order_verb = v
	order_frame.text = D.order.frame.replace("___", "___  (" + v.en + ")"); order_ask.text = D.order.ask_ending
	var forms := [0, 1, 2]; forms.shuffle()
	_choices(forms.map(func(i): return [v.forms[i], i]), _give)


func _give(ending: int) -> void:   # you call it out; how it lands
	order_p.visible = false
	var v := order_verb; var said: String = D.order.frame.replace("___", v.forms[ending]) + "!"
	var lines: Array = [{"who": "나 · you", "ko": said}]
	if ending != 0:   # -세요 / -십시오 to workers: they just stand there
		money -= D.cost_ending
		lines.append({"who": D.order.confused[0], "ko": D.order.confused[1], "note": "−%d냥   %s" % [D.cost_ending, D.order.confused[2]]})
		_talk(lines, "", Callable())
	elif v.get("right", false):
		lines.append({"who": D.order.yes[0], "ko": D.order.yes[1]})
		_talk(lines, "", _start_hauling)
	else:   # the right way to say the wrong thing: they do it
		money -= D.cost_verb
		lines.append({"who": D.order.yes[0], "ko": D.order.yes[1]})
		lines.append({"who": v.wrong[0], "ko": v.wrong[1], "note": "−%d냥   %s" % [D.cost_verb, v.wrong[2]]})
		if v.stem == "깨다": _smash()
		_talk(lines, "", Callable())
	_set_goal()


func _smash() -> void:   # two good stones off the pile, a heap of rubble in their place
	for k in 2:
		var n := stone_pile.get_child_count()
		if n > 4: stone_pile.get_child(n - 1).free()
	for k in 6: _box(stone_pile, Vector3(0.4, 0.3, 0.4), Vector3(randf_range(-3, 3), 0.15, randf_range(2.5, 3.5)), "rubble", randf())


func _start_hauling() -> void:
	stage = "hauling"
	for w in workers: w.state = "to_pile"; w.wait = randf() * 1.5


# ---------------------------------------------------------------- the camera, walking, the workers

func _place_camera() -> void:   # orbit round you
	if cam == null or player == null: return
	var focus := player.position + Vector3(0, 1.5, 0)
	var off := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.position = focus + off; cam.look_at(focus, Vector3.UP)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed: touches[e.index] = e.position
		else: touches.erase(e.index)
		if touches.size() == 2: pinch_from = touches.values()[0].distance_to(touches.values()[1])
	elif e is InputEventScreenDrag and touches.size() == 2:   # pinch: zoom
		touches[e.index] = e.position
		var d: float = touches.values()[0].distance_to(touches.values()[1])
		if pinch_from > 0.0: dist = clampf(dist * pinch_from / d, 8.0, 70.0); _place_camera()
		pinch_from = d
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: dist = clampf(dist * 0.9, 8.0, 70.0); _place_camera()
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: dist = clampf(dist * 1.1, 8.0, 70.0); _place_camera()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed: pressed = true; dragging = false; press_at = e.position
			else:
				if pressed and not dragging and touches.size() < 2 and not _busy(): _tap(e.position)
				pressed = false
	elif e is InputEventMouseMotion and pressed and touches.size() < 2:   # one finger: look around
		if not dragging and e.position.distance_to(press_at) > 12.0: dragging = true
		if dragging:
			yaw -= e.relative.x * 0.006; pitch = clampf(pitch - e.relative.y * 0.004, -1.35, -0.12); _place_camera()


func _tap(at: Vector2) -> void:   # walk where you tapped on the ground
	var from := cam.project_ray_origin(at); var dir := cam.project_ray_normal(at)
	if absf(dir.y) < 0.001: return
	var t := -from.y / dir.y
	if t > 0: target = from + dir * t; target.y = 0


func _process(dt: float) -> void:
	var to := target - player.position; to.y = 0
	if to.length() > 0.15:
		var step := minf(to.length(), 6.0 * dt)
		player.position += to.normalized() * step; player.rotation.y = atan2(to.x, to.z)
		player.position.y = absf(sin(Time.get_ticks_msec() * 0.012)) * 0.08
		_place_camera()
	for w in workers: _work(w, dt)
	near = _near_now()
	near_b.visible = near != "" and not _busy()
	tip_l.visible = not _busy()
	near_b.text = {"king": "전하께 가기 · Speak with the King", "craftsman": "석수와 이야기 · Talk", "order": "명령하기 · Give an order", "": ""}[near]
	if stage == "hauling": _set_goal()


func _site_stone(i: int) -> Vector3:   # where the i-th delivered stone sits: rows of four, stacked three high
	return Vector3(0, 0.4 + (i / 4) * 0.8, (i % 4) * 1.5)


func _work(w: Dictionary, dt: float) -> void:   # fetch a stone from the pile, carry it to the watchtower's spot, set it down, go back
	if w.state == "idle": return
	var n: Node3D = w.node
	if w.wait > 0.0: w.wait -= dt; return
	var goal: Vector3 = QUARRY + Vector3(0, 0, -2.2) if w.state == "to_pile" else site_pile.position + Vector3(-1.5, 0, 2.2)
	var to := goal - n.position; to.y = 0
	if to.length() > 0.4:
		n.position += to.normalized() * minf(to.length(), (3.2 if w.carry else 4.0) * dt); n.rotation.y = atan2(to.x, to.z)
		n.position.y = absf(sin(Time.get_ticks_msec() * 0.01 + n.get_instance_id())) * 0.07
		return
	if w.state == "to_pile":
		if picked_up >= D.haul: w.state = "idle"; return   # enough's on its way
		picked_up += 1
		w.carry = _box(n, BLOCK * 0.55, Vector3(0, 2.0, 0), "stone_new"); w.state = "to_site"; w.wait = 0.5
	else:
		if w.carry: w.carry.free(); w.carry = null
		_box(site_pile, BLOCK * 0.95, _site_stone(delivered), "stone_new", 0.05 * (delivered % 3)); delivered += 1
		w.state = "to_pile"; w.wait = 0.6
		if delivered >= D.haul: stage = "done"; _set_goal()


# ---------------------------------------------------------------- tester (python tools/spy.py test fortress)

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
	for down in [true, false]:
		var t := InputEventScreenTouch.new(); t.index = 0; t.position = at; t.pressed = down; Input.parse_input_event(t)
		await get_tree().create_timer(0.08).timeout
	await get_tree().process_frame


func _choice(text: String) -> Button:   # (tester) the order button that says this
	for b in order_row.get_children():
		if b is Button and not b.is_queued_for_deletion() and b.text.begins_with(text): return b
	return null


func _walk_to(at: Vector3) -> void:   # (tester) put you there and let a frame see it
	player.position = at; target = at; _place_camera()
	await get_tree().process_frame; await get_tree().process_frame


func _say(verb: String, form: String) -> void:   # (tester) open the order, pick the verb, then the form, and read through what happens
	await _finger(near_b)
	await _finger(_choice(verb)); await get_tree().process_frame
	await _finger(_choice(form))
	while talk_p.visible: await _finger(next_b)


func _run_test() -> void:
	get_window().position = Vector2i(-3000, 60)
	await get_tree().process_frame
	print("== fortress")
	_check(stage == "king" and money == 300 and workers.size() == 6 and workers.all(func(w): return w.state == "idle"), "the empty site at Suwon: the King on his throne, 300냥, workers waiting by the stone")
	await _shot("fortress_start")
	_check(not near_b.visible, "far from everyone: no button")
	await _walk_to(KING_AT + Vector3(0, 0, 6)); player.rotation.y = PI
	yaw = 0.25; pitch = -0.3; dist = 12.0; _place_camera()
	await get_tree().process_frame
	_check(near_b.visible and near == "king", "walk up to the King: his button pops up")
	await _shot("fortress_king")
	await _finger(near_b)
	_check(talk_p.visible and who_l.text.begins_with("왕") and not near_b.visible, "the King speaks")
	await _shot("fortress_king_talk")
	for k in D.king.size() - 1: await _finger(next_b)
	_check(reply_b.visible and not next_b.visible, "after his last line: your reply, 습니다 to the King")
	await _finger(reply_b)
	_check(stage == "craftsman" and not talk_p.visible, "you answer him; next, the stonemason")
	await _walk_to(craftsman.position + Vector3(0, 0, 2.5)); yaw = 0.3; dist = 10.0; _place_camera()
	await get_tree().process_frame
	_check(near == "craftsman", "walk up to the stonemason")
	await _finger(near_b); await _finger(next_b); await _finger(next_b)
	_check(note_l.text.contains("-아라"), "he teaches the order ending, with a note")
	await _shot("fortress_craftsman")
	while next_b.visible: await _finger(next_b)
	await _finger(reply_b)
	_check(stage == "order", "you thank him (요); next, the order")
	await _walk_to(SITE + Vector3(-1, 0, 1)); yaw = -0.6; pitch = -0.4; dist = 16.0; _place_camera()
	await get_tree().process_frame
	_check(near == "order", "on the roped-off spot: Give an order")
	await _finger(near_b)
	_check(order_p.visible and order_row.get_child_count() == 3, "three verbs")
	await _shot("fortress_order_verb")
	await _finger(_choice("가져오다")); await get_tree().process_frame
	_check(_choice("가져오너라") != null and _choice("가져오세요") != null and _choice("가져오십시오") != null, "then three endings for 'bring'")
	await _shot("fortress_order_ending")
	await _finger(_choice("가져오세요"))
	_check(money == 280 and stage == "order", "-세요 to workers: they stand there confused, −20냥")
	await _shot("fortress_confused")
	while talk_p.visible: await _finger(next_b)
	var pile0 := stone_pile.get_child_count()
	await _say("깨다", "깨라")
	_check(money == 220 and stage == "order" and stone_pile.get_child_count() > pile0, "right ending, wrong verb: they smash stone, −60냥")
	await _say("가져오다", "가져오너라")
	_check(stage == "hauling" and workers.all(func(w): return w.state != "idle"), "가져오너라: 예, 나리! The workers go for the stone")
	for k in 1500:
		_process(1.0 / 30.0)
		if stage == "done": break
	_check(stage == "done" and delivered == D.haul and site_pile.get_child_count() == D.haul, "the stone is carried over and stacked by the spot (%d)" % delivered)
	for k in 200: _process(1.0 / 30.0)
	_check(workers.all(func(w): return w.state == "idle" and w.carry == null), "then the workers stop")
	yaw = -0.9; pitch = -0.45; dist = 22.0; _place_camera()
	await _shot("fortress_done")
	# running out of money
	stage = "order"; money = 50; _set_goal()
	await get_tree().process_frame
	await _say("씻다", "씻어라")
	_check(stage == "failed" and fail_p.visible, "spend it all: the work stops, the King's displeased")
	await _shot("fortress_failed")
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)
