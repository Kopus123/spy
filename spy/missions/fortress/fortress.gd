extends Node3D
const Lines = preload("res://core/lines.gd")   # the Korean comes from spy/data/fortress.json
## Mission 2 (the user's idea): building Hwaseong Fortress at Suwon, in three builds that grow with your reputation.
## Build 1 is a watchtower. This piece: the King, on his throne at the empty site with his servants, orders it; the master
## stonemason (석수) teaches you how to order workers (-아라/-어라, 오다 → -너라, never -세요/-십시오 to them); then you stand
## on the roped-off spot and order the stone brought: pick the verb, then the ending. Wrong Korean wastes money; run out
## and the work stops. Walk up to someone and their button pops up. Grey-box shapes; everyone masked by rank (no faces).
## The King leaves once he's given his order. Then the foundation: the camera looks straight down on the spot and you drag
## out rectangles and ovals in four materials (a smaller shape on top changes the inside). The stonemason looks it over and
## warns you, in Korean, about what's wrong; change it or build it as it is. Then one order per material, and the workers
## lay it cell by cell. A bad foundation doesn't fail now: its flaws are kept for when the tower goes up on top.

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
var order_frame_s := ""                  # the sentence being ordered, with its blank
var fail_p: Panel
var court: Array = []                     # the King and his servants (they leave once he's spoken)
# the foundation plan: a 16 × 16 grid of 1 m cells round the spot (the rope is cells 5–10 both ways)
const GRID := 16
var plan_shapes: Array = []               # {kind: rect / oval, a, b: grid corners (Vector2i), mat: index into D.materials}
var plan_drag: Variant = null             # the shape your finger is dragging out
var plan_mat := 3
var plan_kind := "rect"
var plan_vis: Node3D                      # the plan, chalked on the ground
var plan_grid: Node3D
var plan_p: Panel
var plan_cost_l: Label
var mat_bs: Array = []
var kind_bs: Array = []
var undo_b: Button
var done_b: Button
var cam_top := false
var intro_done := false
var cells := {}                           # the plan you built: Vector2i → material
var to_order: Array = []                  # materials still to order, in order: earth, rubble, brick, cut stone
var build_q: Array = []                   # cells waiting for a worker
var laid_n := 0
var built: Node3D
var flaws: Array = []                     # what the stonemason warned about and you built anyway (for when the tower goes up)
# the tower's stone part, drawn from the front: columns over the foundation, rows of 1 m going up
const ROWS := 10
var el_shapes: Array = []                 # {kind: a tower_tools key, a, b: corners (Vector2i col,row)}
var el_drag: Variant = null
var el_tool := 0
var el_vis: Node3D
var el_grid: Node3D
var el_p: Panel
var el_bs: Array = []
var el_undo: Button
var el_done: Button
var x0 := 0                               # the foundation's first column, and how many
var ncols := 0
var z_face := 0.0                         # where the front of the foundation is
var wall := {}                            # the drawing you built: Vector2i(col,row) → stone / brick / hole / parapet
var tower: Node3D
var tower_q: Array = []                   # blocks waiting: {cell, row, kind}
var tower_order: Array = []               # stone, brick: still to order
var tower_n := 0
var tower_total := 0
var tower_top := -1
var severity := 0                         # how badly it'll go: the foundation's flaws plus the wall's own
var cracked := false
var tower_notes: Array = []               # what's missing that the King might mind (no door, no parapet…)
var fail_l: Label
var ko_text := ""                         # the line on screen, plain (for the tester)
var words_box: HFlowContainer             # the line, word by word, each new word with its meaning under it
var seen := {}                            # word → times you've been shown its meaning (kept between plays)
const SEEN_PATH := "user://fortress_seen.json"
var skip_b: Button
var def_l: Label                          # what the chosen material or tool is
var dot: MeshInstance3D                   # where you tapped to walk
var note_row: HBoxContainer
var word_card: PanelContainer             # the meaning of the word you tapped
var card_l: Label
var open_word: Variant = null
var zoom_bs: Array = []
var F_SONG: Font = load("res://fonts/SongMyung-Regular.ttf")
var F_GOWUN: Font = load("res://fonts/GowunBatang-Regular.ttf")
var F_GOWUN_B: Font = load("res://fonts/GowunBatang-Bold.ttf")
var F_SANS: SystemFont = _sans()


static func _sans() -> SystemFont:
	var f := SystemFont.new(); f.font_names = PackedStringArray(["Noto Sans KR", "Noto Sans CJK KR", "sans-serif"]); f.font_weight = 500; return f
var who_en: Label
var card_tip: Panel
var note_hair: ColorRect
var ui_root: Control
var talk_pp: Control
var order_pp: Control
var menu_b: Button
var again_b: Button
const TALK_H := 250.0                     # the dialog box: about a third of the screen
const ORDER_H := 290.0
var review_go: Callable                   # (skip) what "build it" does at a review
var has := {}                             # supplies the state has delivered: scaffold, crane, tools → true
var stone_left := 0                       # stone at the site for the tower
var mad := 0                              # how annoyed the officials are (casual letters)
var letter := {}                          # the letter you're writing: to, item, amount
var letter_on := false
var write_b: Button
var carts: Array = []                     # {node, key, n, goal, back}
var told := {}                            # stall lines the stonemason has already said
var stall := ""                           # why the workers stopped: stone / scaffold
var heavy := 0                            # heavy stone lifted up high without a crane
var later: Array = []                     # lines to say once nothing else is on screen
var scaffold_vis: Node3D
const CART_FROM := Vector3(48, 0, 26)     # where the state's carts come in from


func _ready() -> void:
	test = "--fortresstest" in OS.get_cmdline_user_args()
	money = D.money
	if FileAccess.file_exists(SEEN_PATH) and not test:
		var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(SEEN_PATH))
		if got is Dictionary: seen = got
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
	_mat("rope", Color(0.85, 0.75, 0.5)); _mat("flag_y", Color(0.9, 0.75, 0.2)); _mat("rubble", Color(0.6, 0.58, 0.55)); _mat("chalk", Color(0.95, 0.95, 0.9), 1.0); _mat("ox", Color(0.42, 0.28, 0.17))
	for k in D.materials.size(): var c: Array = D.materials[k].color; _mat("m%d" % k, Color(c[0], c[1], c[2]))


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
	king = _person("king_robe", "crown", "king"); king.position = KING_AT + Vector3(0, 1.35, -1.5); add_child(king); court.append(king)   # sat on the throne
	for at in [Vector3(-4.3, 0.6, 2.2), Vector3(4.3, 0.6, 2.2), Vector3(-4.3, 0.6, -1.2), Vector3(4.3, 0.6, -1.2)]:
		var s := _person("servant", "band", "servant"); s.position = KING_AT + at; add_child(s); court.append(s)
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
	site_pile = Node3D.new(); site_pile.position = SITE + Vector3(-10.0, 0, -2.2); add_child(site_pile)
	plan_vis = Node3D.new(); add_child(plan_vis); built = Node3D.new(); add_child(built)
	plan_grid = Node3D.new(); plan_grid.visible = false; add_child(plan_grid)   # chalk lines every metre, while you plan
	for g in GRID + 1:
		_box(plan_grid, Vector3(GRID, 0.02, 0.05), SITE + Vector3(0, 0.03, g - GRID / 2.0), "chalk")
		_box(plan_grid, Vector3(0.05, 0.02, GRID), SITE + Vector3(g - GRID / 2.0, 0.03, 0), "chalk")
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

func _label(parent: Node, s: String, size: int, col: Color, at: Vector2, outline := 6) -> Label:
	var l := Label.new(); l.text = s; l.position = at; l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", col)
	if outline > 0: l.add_theme_color_override("font_outline_color", Color(0, 0, 0)); l.add_theme_constant_override("outline_size", outline)
	parent.add_child(l); return l


func _ui(name: String) -> Texture2D:
	return load("res://ui/" + name)


func _sb(name: String, margin: int, pad := Vector4(10, 6, 10, 6)) -> StyleBoxTexture:   # a 9-sliced texture: the edges keep their detail, the middle tiles
	var st := StyleBoxTexture.new(); st.texture = _ui(name)
	st.texture_margin_left = margin; st.texture_margin_right = margin; st.texture_margin_top = margin; st.texture_margin_bottom = margin
	st.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT; st.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	st.content_margin_left = pad.x; st.content_margin_top = pad.y; st.content_margin_right = pad.z; st.content_margin_bottom = pad.w
	return st


func _style_button(b: Button, sel := false) -> void:   # carved fret wood, brass inlay and studs: the design's own button art
	var name := "btn_%dx%d%s.png" % [int(b.custom_minimum_size.x), int(b.custom_minimum_size.y), "_sel" if sel else ""]
	var st: StyleBox
	if ResourceLoader.exists("res://ui/" + name):
		var t := StyleBoxTexture.new(); t.texture = _ui(name); t.content_margin_left = 14; t.content_margin_right = 14; t.content_margin_top = 8; t.content_margin_bottom = 8; st = t
	else: st = _sb("btn_sel.png" if sel else "btn.png", 16, Vector4(14, 8, 14, 8))
	for k in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(k, st)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: b.add_theme_color_override(k, Color(0.953, 0.89, 0.753))
	b.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.03)); b.add_theme_constant_override("outline_size", 3)
	b.add_theme_font_override("font", F_SONG); b.add_theme_constant_override("icon_max_width", 18); b.add_theme_constant_override("h_separation", 8)


func _button(parent: Node, s: String, size: int, at: Vector2, sz: Vector2) -> Button:
	var b := Button.new(); b.text = s; b.add_theme_font_size_override("font_size", size); b.position = at; b.size = sz; b.custom_minimum_size = sz
	_style_button(b); parent.add_child(b); return b


func _panel(parent: Node, at: Vector2, sz: Vector2, a := 0.9) -> Panel:   # the fret-wood frame (or, with a < 0.9, a plain dark cover)
	var p := Panel.new(); p.position = at; p.size = sz
	if a < 0.9:
		var st := StyleBoxFlat.new(); st.bg_color = Color(0.05, 0.04, 0.03, a); p.add_theme_stylebox_override("panel", st)
	else:
		var st := StyleBoxTexture.new(); st.texture = _ui("dlg_frame.jpg")
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: st.set_texture_margin(side, 40)
		p.add_theme_stylebox_override("panel", st)
	parent.add_child(p); return p


func _paper(frame: Panel) -> Control:   # the aged paper with its ink drawing, set into a frame; cropped from the bottom, never squashed
	var c := Control.new(); c.clip_contents = true; c.position = Vector2(14, 14); frame.add_child(c)
	var t := TextureRect.new(); t.texture = _ui("dlg_paper.jpg"); t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; t.stretch_mode = TextureRect.STRETCH_SCALE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE; t.name = "art"; c.add_child(t)
	var edge := Panel.new(); edge.mouse_filter = Control.MOUSE_FILTER_IGNORE; edge.name = "edge"; edge.z_index = 1
	var st := StyleBoxFlat.new(); st.draw_center = false; st.border_color = Color(0.165, 0.1, 0.055); st.set_border_width_all(2); edge.add_theme_stylebox_override("panel", st); c.add_child(edge)
	return c


func _fit_paper(frame: Panel, c: Control) -> void:
	c.size = frame.size - Vector2(28, 28)
	var t: TextureRect = c.get_node("art"); t.position = Vector2.ZERO; t.size = Vector2(c.size.x, c.size.x * 632.0 / 2464.0)
	var e: Panel = c.get_node("edge"); e.size = c.size


func _chevron(b: Button, tex: String, sz: Vector2) -> void:   # a brass chevron right after the label; the pair is centred together
	var c := TextureRect.new(); c.texture = _ui(tex); c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; c.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	c.size = sz; c.mouse_filter = Control.MOUSE_FILTER_IGNORE; c.name = "chev"; b.add_child(c)
	b.set_meta("chev_w", sz.x); b.text = b.text
	var place := func():
		var fs: int = b.get_theme_font_size("font_size"); var tw: float = F_SONG.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var gap := 8.0; var total := tw + gap + sz.x; var x0 := (b.custom_minimum_size.x - total) / 2.0
		b.add_theme_constant_override("h_separation", 0)
		var st: StyleBox = b.get_theme_stylebox("normal").duplicate(); st.content_margin_left = x0; st.content_margin_right = b.custom_minimum_size.x - x0 - tw
		for k in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(k, st)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		c.position = Vector2(x0 + tw + gap, (b.custom_minimum_size.y - sz.y) / 2.0 + 1)
	place.call(); b.set_meta("place_chev", place)


func _tag(parent: Node, at: Vector2, size: int, col: Color) -> Label:   # a scrap of paper with a line of text on it
	var pc := PanelContainer.new(); pc.position = at; pc.add_theme_stylebox_override("panel", _sb("tag.png", 10, Vector4(14, 2, 14, 2))); parent.add_child(pc)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE   # (taps go through to the game)
	var l := Label.new(); l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", col); pc.add_child(l)
	return l


func _build_hud() -> void:
	var layer := CanvasLayer.new(); add_child(layer)
	var cl := Control.new(); cl.size = Vector2(1280, 720); cl.set_anchors_preset(Control.PRESET_FULL_RECT); cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new(); th.default_font = F_GOWUN; cl.theme = th; layer.add_child(cl); ui_root = cl
	money_l = _tag(cl, Vector2(20, 14), 32, Color(0.56, 0.16, 0.12)); money_l.add_theme_font_override("font", F_SONG)
	goal_l = _tag(cl, Vector2(20, 66), 20, Color(0.137, 0.09, 0.063)); goal_l.add_theme_font_override("font", F_SANS)
	tip_l = _label(cl, "Drag to look around  ·  tap the ground to walk  ·  pinch or + / − to zoom", 18, Color(1, 1, 1), Vector2(24, 680))
	var menu := _button(cl, "MENU", 22, Vector2(1150, 10), Vector2(116, 52)); menu_b = menu
	menu.pressed.connect(func(): get_tree().change_scene_to_file("res://gui/menu.tscn"))
	for k in 2:
		var z := _button(cl, ["+", "−"][k], 34, Vector2(1190, 250 + k * 84), Vector2(76, 76)); zoom_bs.append(z)
		z.pressed.connect(func(): dist = clampf(dist * (0.8 if k == 0 else 1.25), 8.0, 70.0); _place_camera())
	skip_b = _button(cl, "SKIP", 22, Vector2(1150, 72), Vector2(116, 52)); skip_b.pressed.connect(_skip)
	_chevron(skip_b, "chev2.png", Vector2(22, 16))   # (while developing) jump past whatever's happening
	write_b = _button(cl, "글 쓰기", 22, Vector2(1150, 134), Vector2(116, 52)); write_b.visible = false; write_b.pressed.connect(_open_letter)   # write to the state for supplies
	def_l = _label(cl, "", 22, Color(1, 0.95, 0.7), Vector2(16, 566)); def_l.visible = false
	near_b = _button(cl, "", 30, Vector2(400, 560), Vector2(480, 100)); near_b.visible = false
	near_b.pressed.connect(_on_near)
	# talking: who, their line (hard words glossed), a teaching note, then next (or your reply)
	talk_p = _panel(cl, Vector2(10, 720 - TALK_H - 8), Vector2(1260, TALK_H)); talk_p.visible = false
	var pp := _paper(talk_p); talk_pp = pp
	words_box = HFlowContainer.new(); words_box.position = Vector2(44, 16); words_box.size = Vector2(1100, 120)
	words_box.add_theme_constant_override("h_separation", 22); words_box.add_theme_constant_override("v_separation", 14); pp.add_child(words_box)
	var hair := ColorRect.new(); hair.color = Color(0.788, 0.678, 0.502); hair.position = Vector2(44, 150); hair.size = Vector2(860, 1); pp.add_child(hair); note_hair = hair
	var nrow := HBoxContainer.new(); nrow.position = Vector2(44, 162); nrow.add_theme_constant_override("separation", 12); pp.add_child(nrow); note_row = nrow
	var seal := Panel.new(); seal.custom_minimum_size = Vector2(34, 34); var sst := StyleBoxFlat.new(); sst.bg_color = Color(0.56, 0.16, 0.12); sst.set_corner_radius_all(3)
	sst.border_color = Color(0.95, 0.86, 0.68); sst.set_border_width_all(1); seal.add_theme_stylebox_override("panel", sst); seal.rotation = -0.09; nrow.add_child(seal)
	var sl := _label(seal, "訓", 19, Color(0.96, 0.92, 0.82), Vector2(7, 3), 0); sl.add_theme_font_override("font", F_SONG)
	note_l = _label(nrow, "", 21, Color(0.31, 0.2, 0.09), Vector2.ZERO, 0); note_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER; note_l.add_theme_font_override("font", F_GOWUN_B)
	next_b = _button(pp, "다음", 36, Vector2(1010, 122), Vector2(190, 84)); next_b.pressed.connect(_talk_next)
	_chevron(next_b, "chev.png", Vector2(16, 22))
	reply_b = _button(pp, "", 28, Vector2(44, 136), Vector2(900, 76)); reply_b.visible = false; reply_b.pressed.connect(_talk_end)
	var plq := PanelContainer.new(); plq.position = Vector2(36, -26); var pst := StyleBoxTexture.new(); pst.texture = _ui("plaque.jpg")
	pst.content_margin_left = 18; pst.content_margin_right = 18; pst.content_margin_top = 4; pst.content_margin_bottom = 4; plq.add_theme_stylebox_override("panel", pst); talk_p.add_child(plq)
	var prow := HBoxContainer.new(); prow.add_theme_constant_override("separation", 10); plq.add_child(prow)
	who_l = _label(prow, "", 27, Color(0.96, 0.92, 0.82), Vector2.ZERO, 2); who_l.add_theme_font_override("font", F_SONG)
	who_en = _label(prow, "", 17, Color(0.96, 0.92, 0.82), Vector2.ZERO, 0); who_en.add_theme_font_override("font", F_SANS); who_en.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	word_card = PanelContainer.new(); var cst := StyleBoxFlat.new(); cst.bg_color = Color(0.973, 0.925, 0.808); cst.border_color = Color(0.42, 0.29, 0.165)
	cst.set_border_width_all(2); cst.set_corner_radius_all(6); cst.content_margin_left = 18; cst.content_margin_right = 18; cst.content_margin_top = 6; cst.content_margin_bottom = 8
	cst.shadow_color = Color(0.16, 0.1, 0.04, 0.35); cst.shadow_size = 6; cst.shadow_offset = Vector2(0, 3)
	word_card.add_theme_stylebox_override("panel", cst); word_card.visible = false; word_card.z_index = 5
	card_tip = Panel.new(); var tst := StyleBoxFlat.new(); tst.bg_color = cst.bg_color; tst.border_color = cst.border_color; tst.border_width_left = 2; tst.border_width_top = 2
	card_tip.add_theme_stylebox_override("panel", tst); card_tip.size = Vector2(14, 14); card_tip.rotation = PI / 4; card_tip.z_index = 6; card_tip.visible = false
	card_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE; talk_p.add_child(card_tip)
	word_card.mouse_filter = Control.MOUSE_FILTER_IGNORE; talk_p.add_child(word_card)
	card_l = _label(word_card, "", 22, Color(0.137, 0.09, 0.063), Vector2.ZERO, 0); card_l.add_theme_font_override("font", F_GOWUN_B)
	# ordering: the sentence with its blank, the question, three big choices
	order_p = _panel(cl, Vector2(10, 720 - ORDER_H - 8), Vector2(1260, ORDER_H)); order_p.visible = false
	var op := _paper(order_p); order_pp = op
	order_frame = _label(op, "", 40, Color(0.137, 0.09, 0.063), Vector2(36, 8), 0); order_frame.add_theme_font_override("font", F_SONG)
	order_ask = _label(op, "", 22, Color(0.31, 0.2, 0.09), Vector2(36, 64), 0)
	order_row = HBoxContainer.new(); order_row.position = Vector2(30, 106); order_row.add_theme_constant_override("separation", 24); op.add_child(order_row)
	var x := _button(op, "✕", 30, Vector2(1126, 12), Vector2(84, 76)); x.pressed.connect(func(): order_p.visible = false)
	# out of money
	fail_p = _panel(cl, Vector2(0, 0), Vector2(1280, 720), 0.85); fail_p.visible = false
	var fl := _label(fail_p, D.fail, 34, Color(1, 0.8, 0.7), Vector2(120, 220)); fl.size = Vector2(1040, 200); fl.autowrap_mode = TextServer.AUTOWRAP_WORD; fl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; fail_l = fl
	var again := _button(fail_p, "다시 하기 · Try again", 32, Vector2(440, 470), Vector2(400, 100)); again_b = again; again.pressed.connect(func(): get_tree().reload_current_scene())
	# planning the foundation from above: the materials, rectangle or oval, undo, done
	plan_cost_l = _label(cl, "", 28, Color(1, 1, 1), Vector2(24, 134)); plan_cost_l.visible = false
	plan_p = _panel(cl, Vector2(0, 600), Vector2(1280, 120)); plan_p.visible = false
	for k in D.materials.size():
		var m: Dictionary = D.materials[k]
		var b := _button(plan_p, "%s · %d냥\n%s" % [m.ko, m.price, m.short], 24, Vector2(14 + k * 178, 10), Vector2(170, 96))
		var sw := ColorRect.new(); sw.color = mats["m%d" % k].albedo_color; sw.position = Vector2(8, 8); sw.size = Vector2(14, 80); sw.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(sw)
		b.pressed.connect(func(): plan_mat = k; _plan_marks()); mat_bs.append(b)
	for k in 2:
		var b := _button(plan_p, ["▭", "◯"][k], 40, Vector2(734 + k * 92, 10), Vector2(84, 96))
		b.pressed.connect(func(): plan_kind = ["rect", "oval"][k]; _plan_marks()); kind_bs.append(b)
	undo_b = _button(plan_p, "되돌리기\nUndo", 22, Vector2(926, 10), Vector2(130, 96))
	undo_b.pressed.connect(func(): if not plan_shapes.is_empty(): plan_shapes.pop_back(); _redraw_plan())
	done_b = _button(plan_p, "다 됐어요 ✓\nDone", 24, Vector2(1066, 10), Vector2(200, 96)); done_b.pressed.connect(_plan_done)
	_plan_marks()
	# drawing the tower from the front: walls, door, gun holes, parapet; undo, done
	el_p = _panel(cl, Vector2(0, 600), Vector2(1280, 120)); el_p.visible = false
	for k in D.tower_tools.size():
		var t: Dictionary = D.tower_tools[k]
		var b := _button(el_p, "%s\n%s" % [t.ko, t.short if t.price == 0 else "%s · %d냥" % [t.short, t.price]], 20, Vector2(14 + k * 176, 10), Vector2(172, 96))
		var sw := ColorRect.new(); sw.color = _tool_color(t.key); sw.position = Vector2(8, 8); sw.size = Vector2(12, 80); sw.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(sw)
		b.pressed.connect(func(): el_tool = k; _el_marks()); el_bs.append(b)
	el_undo = _button(el_p, "되돌리기\nUndo", 22, Vector2(906, 10), Vector2(140, 96))
	el_undo.pressed.connect(func(): if not el_shapes.is_empty(): el_shapes.pop_back(); _redraw_el())
	el_done = _button(el_p, "다 됐어요 ✓\nDone", 24, Vector2(1066, 10), Vector2(200, 96)); el_done.pressed.connect(_el_done)
	_el_marks()
	cam = Camera3D.new(); cam.fov = 55; add_child(cam)
	get_viewport().size_changed.connect(_layout); _layout()
	dot = MeshInstance3D.new(); var dm := CylinderMesh.new(); dm.top_radius = 0.35; dm.bottom_radius = 0.35; dm.height = 0.04; dot.mesh = dm
	var dmat := StandardMaterial3D.new(); dmat.albedo_color = Color(1, 0.85, 0.3); dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; dot.material_override = dmat
	dot.visible = false; add_child(dot)


func _layout() -> void:   # everything pinned to the real screen's edges: full-width panels at the bottom, buttons at the right
	var r := get_viewport().get_visible_rect().size; var W := r.x; var H := r.y
	ui_root.size = r
	talk_p.position = Vector2(10, H - TALK_H - 8); talk_p.size = Vector2(W - 20, TALK_H); _fit_paper(talk_p, talk_pp)
	var pw := talk_pp.size.x; var ph := talk_pp.size.y
	words_box.size = Vector2(pw - 88, 120)
	next_b.position = Vector2(pw - 30 - 190, ph - 26 - 84)
	reply_b.size = Vector2(minf(900, pw - 100), 76); reply_b.position = Vector2(44, ph - 26 - 76)
	note_hair.position.y = ph - 74; note_row.position.y = ph - 62
	order_p.position = Vector2(10, H - ORDER_H - 8); order_p.size = Vector2(W - 20, ORDER_H); _fit_paper(order_p, order_pp)
	order_row.position.x = (order_pp.size.x - 3 * 376 - 2 * 24) / 2.0
	for c in order_pp.get_children():
		if c is Button and c.text == "✕": c.position = Vector2(order_pp.size.x - 100, 10)
	fail_p.size = r; fail_l.position = Vector2((W - 1040) / 2.0, H * 0.3); again_b.position = Vector2((W - 400) / 2.0, H * 0.65)
	for bar in [plan_p, el_p]:
		bar.position = Vector2(0, H - 120); bar.size = Vector2(W, 120)
		var kids: Array = bar.get_children()
		if not bar.has_meta("x0"): bar.set_meta("x0", true); bar.set_meta("dx", 0.0)
		var shift: float = (W - 1280) / 2.0 - float(bar.get_meta("dx"))
		for k in kids: k.position.x += shift
		bar.set_meta("dx", (W - 1280) / 2.0)
	menu_b.position = Vector2(W - 130, 10); skip_b.position = Vector2(W - 130, 72); write_b.position = Vector2(W - 130, 134)
	for k in zoom_bs.size(): zoom_bs[k].position = Vector2(W - 90, H * 0.35 + k * 84)
	near_b.position = Vector2((W - 480) / 2.0, H - 160)
	tip_l.position = Vector2(24, H - 40); def_l.position = Vector2(16, H - 154); plan_cost_l.position.y = 134


func _busy() -> bool:
	return talk_p.visible or order_p.visible or fail_p.visible or stage in ["drawing", "elev"]


func _mark(b: Button, on: bool) -> void:   # the chosen one gets a bright, thick brass inlay
	_style_button(b, on)


func _plan_marks() -> void:
	for k in mat_bs.size(): _mark(mat_bs[k], k == plan_mat)
	for k in kind_bs.size(): _mark(kind_bs[k], ["rect", "oval"][k] == plan_kind)


func _set_goal() -> void:
	money_l.text = "돈 %d냥" % money + ("    돌 %d개" % stone_left if el_grid != null else "")
	goal_l.get_parent().visible = true
	goal_l.text = {"king": "The King has come to the site. Walk up to him.", "craftsman": "Find the master stonemason (석수) by the stone pile.",
		"order": "Stand on the roped-off spot and order the stone brought.", "hauling": "The workers are bringing the stone: %d of %d." % [delivered, D.haul],
		"plan": D.done, "drawing": "Drag to draw the foundation. Tap Done when it's ready.",
		"build": _build_goal(), "laid": D.laid, "failed": "", "elev": "Drag to draw the tower's walls from the front. Tap Done when it's ready.",
		"raise": _raise_goal(), "raised": D.raised_lean if cracked else D.raised, "collapsed": ""}[stage]


func _plain(s: String) -> String:   # drop the old [bracket] glosses
	return RegEx.create_from_string("\\[[^\\]]*\\]").sub(s, "", true)


func _key(word: String) -> String:   # a word as the glossary knows it: no punctuation
	return RegEx.create_from_string("[.,!?'…\"]").sub(word, "", true)


func _meanings(s: String) -> Array:
	var out: Array = []
	for w in s.split(" ", false):
		var g: String = D.gloss.get(_key(w), "")
		if g != "": out.append(g)
	return out


func _show_words(ko: String) -> void:   # each word in ink with a dashed underline; tap it and its meaning shows on a card under it
	ko_text = _plain(ko); word_card.visible = false; card_tip.visible = false; open_word = null
	for c in words_box.get_children(): c.free()
	for w in ko_text.split(" ", false):
		var g: String = D.gloss.get(_key(w), "")
		var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 0); words_box.add_child(col)
		var b := Button.new(); b.text = w; b.flat = true; b.add_theme_font_size_override("font_size", 36); b.add_theme_font_override("font", F_SONG)
		for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: b.add_theme_color_override(st, Color(0.137, 0.09, 0.063))
		for k in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
		col.add_child(b)
		if g != "":
			var u := TextureRect.new(); u.texture = _ui("dash.png"); u.stretch_mode = TextureRect.STRETCH_TILE; u.custom_minimum_size = Vector2(0, 4); u.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			u.mouse_filter = Control.MOUSE_FILTER_IGNORE; col.add_child(u)
			b.pressed.connect(func(): _tap_word(b, g))


func _tap_word(b: Button, g: String) -> void:
	if open_word == b: word_card.visible = false; card_tip.visible = false; open_word = null; return
	open_word = b; card_l.text = g; word_card.visible = true; card_tip.visible = true; word_card.reset_size()
	var at := b.get_global_rect(); var base := talk_p.get_global_rect().position
	word_card.position = Vector2(at.get_center().x - base.x - word_card.size.x / 2, at.end.y - base.y + 14)
	card_tip.position = Vector2(at.get_center().x - base.x, word_card.position.y - 8)


# ---------------------------------------------------------------- walking up to people

func _on_near() -> void:
	match near:
		"king": _talk(D.king, D.king_reply, func(): stage = "craftsman"; _set_goal(); _court_leaves())
		"craftsman": _talk(D.craftsman, D.craftsman_reply, func(): stage = "order"; _set_goal())
		"order": _open_order()
		"plan": _start_plan()
		"tower": _start_elev()


func _near_now() -> String:   # who (or what) you're close enough to, for the stage you're at
	var at := player.position
	match stage:
		"king": return "king" if at.distance_to(KING_AT + Vector3(0, 0, 5.5)) < REACH else ""
		"craftsman": return "craftsman" if at.distance_to(craftsman.position) < REACH else ""
		"order": return "order" if at.distance_to(SITE) < REACH else ""
		"plan": return "plan" if at.distance_to(SITE) < REACH else ""
		"build":
			var ready := build_q.is_empty() and not to_order.is_empty() and workers.all(func(w): return w.state == "idle")
			return "order" if ready and at.distance_to(SITE) < REACH + 1.5 else ""
		"laid": return "tower" if at.distance_to(SITE) < REACH + 1.5 else ""
		"raise":
			var ready := tower_q.is_empty() and not tower_order.is_empty() and workers.all(func(w): return w.state == "idle")
			return "order" if ready and at.distance_to(SITE) < REACH + 3.0 else ""
	return ""


func _talk(lines: Array, reply: String, then: Callable) -> void:
	talk_q = lines.duplicate(); talk_reply = reply; talk_then = then
	talk_p.visible = true; near_b.visible = false; tip_l.visible = false
	_talk_show()


func _talk_show() -> void:
	var l: Dictionary = talk_q[0]
	var wp: PackedStringArray = l.who.split(" · ")
	who_l.text = wp[0]; who_en.text = wp[1] if wp.size() > 1 else ""; note_l.text = l.get("note", ""); note_row.visible = note_l.text != ""; note_hair.visible = note_row.visible
	_show_words(l.ko)
	var last := talk_q.size() == 1
	reply_b.visible = last and talk_reply != ""
	var r := _plain(talk_reply)
	reply_b.text = "▶  " + r
	next_b.visible = not reply_b.visible; next_b.text = "다음" if not last else "OK"; next_b.get_meta("place_chev").call()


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
	var verbs: Array
	if stage == "build":   # the next material: its right verb, and two that do the wrong thing
		var m: Dictionary = D.materials[to_order[0]]
		order_frame_s = m.ko + "을 ___"; order_ask.text = "What should the workers do with the %s?" % m.en
		var r: Dictionary = m.right.duplicate(); r.right = true; verbs = [r]
		for w in m.wrong: verbs.append({"stem": w.stem, "en": w.en, "forms": w.forms, "wrong": [D.review.who, w.says, w.what]})
	elif stage == "raise":   # the walls: stone or brick, both stacked (쌓다)
		var m: Dictionary = D.materials[3 if tower_order[0] == "stone" else 2]
		var ko: String = "돌" if tower_order[0] == "stone" else "벽돌"
		order_frame_s = ko + "을 ___"; order_ask.text = "What should the workers do with the %s?" % ("stone" if tower_order[0] == "stone" else "brick")
		var r: Dictionary = D.tower_right.duplicate(); r.right = true; verbs = [r]
		for w in m.wrong: verbs.append({"stem": w.stem, "en": w.en, "forms": w.forms, "wrong": [D.review.who, w.says, w.what]})
	else:
		order_frame_s = D.order.frame; order_ask.text = D.order.ask_verb; verbs = D.order.verbs.duplicate()
	order_frame.text = order_frame_s; verbs.shuffle()
	_choices(verbs.map(func(v): return [v.stem + "\n" + v.en, v]), _pick_verb)


func _choices(opts: Array, then: Callable, fs := 32) -> void:   # three big buttons: [text, what it means]
	for c in order_row.get_children(): c.queue_free()
	order_row.position.x = (order_pp.size.x - 3 * 376 - 2 * 24) / 2.0
	for o in opts:
		var b := _button(order_row, o[0], fs, Vector2.ZERO, Vector2(376, 130))
		b.pressed.connect(func(): then.call(o[1]))


func _pick_verb(v: Dictionary) -> void:
	order_verb = v
	order_frame.text = order_frame_s.replace("___", "___  (" + v.en + ")"); order_ask.text = D.order.ask_ending
	var forms := [0, 1, 2]; forms.shuffle()
	_choices(forms.map(func(i): return [v.forms[i] + "\n" + D.order.endings[i], i]), _give, 28)


func _give(ending: int) -> void:   # you call it out; how it lands
	order_p.visible = false
	var v := order_verb; var said: String = order_frame_s.replace("___", v.forms[ending]) + "!"
	var lines: Array = [{"who": "나 · you", "ko": said}]
	if ending != 0:   # -세요 / -십시오 to workers: they just stand there
		money -= D.cost_ending
		lines.append({"who": D.order.confused[0], "ko": D.order.confused[1], "note": "−%d냥   %s" % [D.cost_ending, D.order.confused[2]]})
		_talk(lines, "", Callable())
	elif v.get("right", false):
		lines.append({"who": D.order.yes[0], "ko": D.order.yes[1]})
		_talk(lines, "", {"build": _lay_next, "raise": _raise_next}.get(stage, _start_hauling))
	else:   # the right way to say the wrong thing: they do it
		money -= D.cost_verb
		lines.append({"who": D.order.yes[0], "ko": D.order.yes[1]})
		lines.append({"who": v.wrong[0], "ko": v.wrong[1], "note": "−%d냥   %s" % [D.cost_verb, v.wrong[2]]})
		if v.stem == "깨다" and stage == "order": _smash()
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


func _court_leaves() -> void:   # the King's done here: he and his servants walk off behind the dais and away
	for p in court:
		if not is_instance_valid(p): continue   # (already gone)
		var n: Node3D = p
		var side := -1.0 if n.position.x < KING_AT.x - 0.1 else 1.0
		var t := create_tween()
		t.tween_property(n, "position", Vector3(KING_AT.x + side * 7.5, 0, n.position.z), 2.5)
		t.tween_property(n, "position", Vector3(KING_AT.x + side * 9.0, 0, KING_AT.z - 45), 9.0)
		t.tween_callback(n.queue_free)
		n.rotation.y = side * PI / 2
		get_tree().create_timer(2.5).timeout.connect(func(): if is_instance_valid(n): n.rotation.y = PI)


# ---------------------------------------------------------------- the foundation: plan it from above, hear the stonemason, build it

func _cell_at(c: Vector2i) -> Vector3:   # the middle of a grid cell, on the ground
	return SITE + Vector3(c.x - GRID / 2.0 + 0.5, 0, c.y - GRID / 2.0 + 0.5)


func _to_grid(p: Vector3) -> Vector2i:   # the nearest grid corner
	return Vector2i(clampi(roundi(p.x - SITE.x + GRID / 2.0), 0, GRID), clampi(roundi(p.z - SITE.z + GRID / 2.0), 0, GRID))


func _ground(at: Vector2) -> Variant:   # where a point on the screen lands on the ground (or null)
	var from := cam.project_ray_origin(at); var dir := cam.project_ray_normal(at)
	if absf(dir.y) < 0.001: return null
	var t := -from.y / dir.y
	return from + dir * t if t > 0 else null


func _raster(shapes: Array) -> Dictionary:   # shapes → cells; a later shape covers an earlier one
	var out := {}
	for sh in shapes:
		var a: Vector2i = sh.a; var b: Vector2i = sh.b
		var x0 := mini(a.x, b.x); var x1 := maxi(a.x, b.x); var z0 := mini(a.y, b.y); var z1 := maxi(a.y, b.y)
		if x1 == x0 or z1 == z0: continue
		var cx := (x0 + x1) / 2.0; var cz := (z0 + z1) / 2.0; var rx := (x1 - x0) / 2.0; var rz := (z1 - z0) / 2.0
		for i in range(x0, x1):
			for j in range(z0, z1):
				if sh.kind == "oval":
					var dx := (i + 0.5 - cx) / rx; var dz := (j + 0.5 - cz) / rz
					if dx * dx + dz * dz > 1.0: continue
				out[Vector2i(i, j)] = sh.mat
	return out


func _cost(c: Dictionary) -> int:
	var n := 0
	for k in c: n += int(D.materials[c[k]].price)
	return n


func _redraw_plan() -> void:
	for ch in plan_vis.get_children(): ch.free()
	var shapes := plan_shapes.duplicate()
	if plan_drag != null: shapes.append(plan_drag)
	var c := _raster(shapes)
	for k in c: _box(plan_vis, Vector3(0.94, 0.06, 0.94), _cell_at(k) + Vector3(0, 0.05, 0), "m%d" % c[k])
	plan_cost_l.text = "기초 비용 · cost: %d냥   (돈 %d냥)" % [_cost(c), money]
	plan_cost_l.add_theme_color_override("font_color", Color(1, 0.55, 0.5) if _cost(c) > money else Color(1, 1, 1))


func _top_view() -> Transform3D:   # straight down on the spot (the grid sits above the buttons)
	var t := Transform3D(Basis(), SITE + Vector3(0, 23, 2.4))
	return t.looking_at(SITE + Vector3(0, 0, 2.4), Vector3(0, 0, -1))


func _orbit_view() -> Transform3D:
	var focus := player.position + Vector3(0, 1.5, 0)
	var off := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch)) * dist
	return Transform3D(Basis(), focus + off).looking_at(focus, Vector3.UP)


func _swing_camera(top: bool) -> void:   # glide between walking about and looking down on the plan
	cam_top = top
	var from := cam.global_transform; var to := _top_view() if top else _orbit_view()
	create_tween().tween_method(func(t: float): cam.global_transform = from.interpolate_with(to, t), 0.0, 1.0, 0.9)


func _start_plan() -> void:
	stage = "drawing"; target = player.position; plan_grid.visible = true
	_swing_camera(true); _redraw_plan(); _set_goal()
	if not intro_done: intro_done = true; _talk(D.plan_intro, "", Callable())


func _plan_done() -> void:   # the stonemason looks it over
	var c := _raster(plan_shapes)
	var r: Dictionary = D.review
	if c.is_empty(): _talk([{"who": r.who, "ko": r.empty}], "", Callable()); return
	var found := _flaws(c)
	var lines: Array = []
	for f in found: lines.append({"who": r.who, "ko": r[f]})
	if found.is_empty(): lines.append({"who": r.who, "ko": r.good})
	var cost := _cost(c)
	if cost > money: lines.append({"who": r.who, "ko": r.broke})
	lines.append({"who": r.who, "ko": r.teach, "note": r.teach_note})
	review_go = func(): _start_build(c, found, cost)
	_talk(lines, "", func(): _review_choice(c, found, cost))


func _flaws(c: Dictionary) -> Array:   # what's wrong with a plan, in the order he'd say it
	var out: Array = []
	var cut := 3; var earth := 0; var brick := 2
	var small := false; var edge_bad := false; var dear := 0; var big := false
	for i in range(5, 11):
		for j in range(5, 11):
			if not c.has(Vector2i(i, j)): small = true
	for k in c:
		var edge := false
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not c.has(k + d): edge = true
		if edge and c[k] != cut: edge_bad = true
		if not edge and c[k] == cut: dear += 1
		if k.x < 4 or k.x >= 12 or k.y < 4 or k.y >= 12: big = true
	if small: out.append("small")
	if edge_bad: out.append("edge")
	if c.values().has(earth): out.append("earth")
	if c.values().has(brick): out.append("brick")
	if dear >= 4: out.append("dear")
	if big: out.append("big")
	return out


func _review_choice(c: Dictionary, found: Array, cost: int) -> void:   # change it, or build it as it is
	order_p.visible = true; order_frame.text = "어떻게 할까요?"; order_ask.text = "Cost: %d냥 of your %d냥" % [cost, money]
	var opts: Array = [[D.review.change, false]]
	if cost <= money: opts.append([D.review.build, true])
	_choices(opts, func(go: bool):
		order_p.visible = false
		if go: _start_build(c, found, cost))


func _start_build(c: Dictionary, found: Array, cost: int) -> void:
	cells = c; money -= cost
	flaws = found.filter(func(f): return f in ["small", "edge", "earth", "brick"])   # the ones that bring the tower down later
	to_order = []
	for k in D.materials.size():
		if c.values().has(k): to_order.append(k)
	stage = "build"; plan_grid.visible = false
	_swing_camera(false); _set_goal()


func _lay_next() -> void:   # the order for this material is given: queue its cells
	var m: int = to_order.pop_front()
	build_q = []
	for k in cells:
		if cells[k] == m: build_q.append(k)
	build_q.sort_custom(func(a, b): return _cell_at(a).distance_to(site_pile.position) < _cell_at(b).distance_to(site_pile.position))
	for w in workers: w.state = "to_pile"; w.wait = randf() * 1.0


func _work_cell(w: Dictionary) -> void:   # a worker has reached the pile (pick up) or their cell (lay it)
	var n: Node3D = w.node
	if w.state == "to_pile":
		if build_q.is_empty(): w.state = "idle"; return
		w.cell = build_q.pop_front()
		w.carry = _box(n, Vector3(0.7, 0.35, 0.7), Vector3(0, 2.0, 0), "m%d" % cells[w.cell]); w.state = "to_cell"; w.wait = 0.4
	else:
		if w.carry: w.carry.free(); w.carry = null
		_box(built, Vector3(0.98, 0.5, 0.98), _cell_at(w.cell) + Vector3(0, 0.25, 0), "m%d" % cells[w.cell])
		laid_n += 1; w.state = "to_pile"; w.wait = 0.4
		if laid_n >= cells.size(): stage = "laid"; _set_goal()


func _build_goal() -> String:
	if stage != "build": return ""
	var busy := workers.filter(func(w): return w.state != "idle").size() > 0
	if busy or not build_q.is_empty(): return "The workers are laying the foundation: %d of %d." % [laid_n, cells.size()]
	if to_order.is_empty(): return ""
	return "Stand on the spot and order the %s (%s)." % [D.materials[to_order[0]].ko, D.materials[to_order[0]].en]


# ---------------------------------------------------------------- the tower's stone part: draw it from the front, hear him, raise it

func _tool_color(k: String) -> Color:
	return {"stone": mats.m3.albedo_color, "brick": mats.m2.albedo_color, "open": Color(0.1, 0.1, 0.12), "hole": Color(0.35, 0.18, 0.12), "parapet": Color(0.75, 0.42, 0.3)}[k]


func _el_marks() -> void:
	for k in el_bs.size(): _mark(el_bs[k], k == el_tool)


func _el_cell(c: int, r: int) -> Vector3:   # the middle of a drawing cell, on the front face
	return Vector3(SITE.x - GRID / 2.0 + x0 + c + 0.5, 0.5 + r + 0.5, z_face)


func _el_corner(at: Vector2) -> Variant:   # the drawing's nearest corner under a point on the screen (or null)
	var from := cam.project_ray_origin(at); var dir := cam.project_ray_normal(at)
	if absf(dir.z) < 0.001: return null
	var t := (z_face - from.z) / dir.z
	if t <= 0: return null
	var p := from + dir * t
	return Vector2i(clampi(roundi(p.x - (SITE.x - GRID / 2.0) - x0), 0, ncols), clampi(roundi(p.y - 0.5), 0, ROWS))


func _el_raster(shapes: Array) -> Dictionary:   # later shapes win; a door cuts out; a gun hole only goes in a wall
	var out := {}
	var opens := {}   # cells a door cut out of a wall: they keep their space (the wall above rests on the lintel)
	for sh in shapes:
		var a: Vector2i = sh.a; var b: Vector2i = sh.b
		for c in range(mini(a.x, b.x), maxi(a.x, b.x)):
			for r in range(mini(a.y, b.y), maxi(a.y, b.y)):
				var k := Vector2i(c, r)
				match sh.kind:
					"open":
						if out.has(k): out.erase(k); opens[k] = true
					"hole": if out.get(k, "") in ["stone", "brick"]: out[k] = "hole"
					_: out[k] = sh.kind; opens.erase(k)
	# nothing hangs in the air: each column's blocks drop onto what's below (the foundation, a block, or a doorway's top)
	var fell := {}
	for c in ncols:
		var floor_r := 0
		for r in ROWS:
			var k := Vector2i(c, r)
			if opens.has(k): floor_r = maxi(floor_r, r + 1)
			elif out.has(k): fell[Vector2i(c, floor_r)] = out[k]; floor_r += 1
	return fell


func _el_cost(w: Dictionary) -> int:
	var n := 0
	for k in w:
		for t in D.tower_tools:
			if t.key == w[k]: n += int(t.price)
	return n


func _redraw_el() -> void:
	for ch in el_vis.get_children(): ch.free()
	var shapes := el_shapes.duplicate()
	if el_drag != null: shapes.append(el_drag)
	var w := _el_raster(shapes)
	for k in w:
		var at := _el_cell(k.x, k.y) + Vector3(0, 0, 0.1)
		match w[k]:
			"stone": _box(el_vis, Vector3(0.94, 0.94, 0.08), at, "m3")
			"brick": _box(el_vis, Vector3(0.94, 0.94, 0.08), at, "m2")
			"hole": _box(el_vis, Vector3(0.94, 0.94, 0.08), at, "m2"); _box(el_vis, Vector3(0.3, 0.3, 0.1), at + Vector3(0, 0, 0.03), "hat")
			"parapet":
				var low: bool = k.x % 2 == 1 and not w.has(k + Vector2i(0, 1))   # only the top row gets the gaps
				_box(el_vis, Vector3(0.94, 0.45 if low else 0.94, 0.08), at - Vector3(0, 0.25 if low else 0.0, 0), "m2")
	plan_cost_l.text = "망루 비용 · cost: %d냥   (돈 %d냥)" % [_el_cost(w), money]
	plan_cost_l.add_theme_color_override("font_color", Color(1, 0.55, 0.5) if _el_cost(w) > money else Color(1, 1, 1))


func _side_view() -> Transform3D:   # square on to the front of the foundation, the drawing above the buttons
	var cx := SITE.x - GRID / 2.0 + x0 + ncols / 2.0
	return Transform3D(Basis(), Vector3(cx, 4.4, z_face + 16.5)).looking_at(Vector3(cx, 4.4, z_face), Vector3.UP)


func _swing_to(to: Transform3D, fixed: bool) -> void:
	cam_top = fixed
	var from := cam.global_transform
	create_tween().tween_method(func(t: float): cam.global_transform = from.interpolate_with(to, t), 0.0, 1.0, 0.9)


func _start_elev() -> void:
	var xs := cells.keys().map(func(k): return k.x); var zs := cells.keys().map(func(k): return k.y)
	x0 = xs.min(); ncols = xs.max() - x0 + 1
	z_face = SITE.z - GRID / 2.0 + zs.max() + 1 + 0.3
	if el_grid == null:   # the chalk grid stands up in front of the foundation, a metre a square
		el_grid = Node3D.new(); add_child(el_grid); el_vis = Node3D.new(); add_child(el_vis)
		for c in ncols + 1: _box(el_grid, Vector3(0.04, ROWS, 0.02), Vector3(SITE.x - GRID / 2.0 + x0 + c, 0.5 + ROWS / 2.0, z_face), "chalk")
		for r in ROWS + 1: _box(el_grid, Vector3(ncols, 0.04, 0.02), Vector3(SITE.x - GRID / 2.0 + x0 + ncols / 2.0, 0.5 + r, z_face), "chalk")
		money += int(D.funds); stone_left += int(D.stone_start)   # the office sends money for the walls (and there's a little stone)
		_talk(D.tower_intro, "", Callable())
	el_grid.visible = true; el_vis.visible = true
	stage = "elev"; target = player.position
	_swing_to(_side_view(), true); _redraw_el(); _set_goal()


func _el_flaws(w: Dictionary) -> Dictionary:   # {say: what he says, bad: what will crack it, notes: what the King might mind}
	var say: Array = []; var bad := 0; var notes: Array = []
	if w.is_empty(): return {"say": ["empty"], "bad": 0, "notes": []}
	var height := 0
	for k in w: height = maxi(height, k.y + 1)
	var floating := false; var brick_low := false
	for k in w:
		if k.y > 0 and not (w.has(k + Vector2i(0, -1)) or w.has(k + Vector2i(-1, -1)) or w.has(k + Vector2i(1, -1))): floating = true
		if k.y < 2 and w[k] in ["brick", "hole"]: brick_low = true
	var doors: Array = []   # gaps in the bottom row with wall on both sides: [width, height]
	var c := 0
	while c < ncols:
		if not w.has(Vector2i(c, 0)):
			var e := c
			while e < ncols and not w.has(Vector2i(e, 0)): e += 1
			if c > 0 and e < ncols:
				var h := 0
				while h < height and range(c, e).all(func(i): return not w.has(Vector2i(i, h))): h += 1
				doors.append([e - c, h])
			c = e
		else: c += 1
	var door_big := doors.any(func(d): return d[0] > 2 or d[1] > 3)
	if height < 4: say.append("short")
	if floating: say.append("floating"); bad += 1
	if brick_low: say.append("brick_low"); bad += 1
	if door_big: say.append("door_big"); bad += 1
	if doors.is_empty(): say.append("no_door"); notes.append("no_door")
	if not w.values().has("parapet"): say.append("no_parapet"); notes.append("no_parapet")
	if not w.values().has("hole"): say.append("no_holes"); notes.append("no_holes")
	if not flaws.is_empty() and height > 5: say.append("weak_base")
	if height < 4: notes.append("short")
	return {"say": say, "bad": bad, "notes": notes}


func _el_done() -> void:
	var w := _el_raster(el_shapes)
	var r: Dictionary = D.tower_review; var who: String = D.review.who
	var f := _el_flaws(w)
	if w.is_empty(): _talk([{"who": who, "ko": r.empty}], "", Callable()); return
	var lines: Array = []
	for k in f.say: lines.append({"who": who, "ko": r[k]})
	if f.say.is_empty(): lines.append({"who": who, "ko": r.good})
	var cost := _el_cost(w)
	if cost > money: lines.append({"who": who, "ko": D.review.broke})
	_talk(lines, "", func():
		order_p.visible = true; order_frame.text = "어떻게 할까요?"; order_ask.text = "Cost: %d냥 of your %d냥" % [cost, money]
		var opts: Array = [[D.review.change, false]]
		if cost <= money: opts.append([D.review.build, true])
		_choices(opts, func(go: bool):
			order_p.visible = false
			if go:
				money -= cost; tower_notes = f.notes
				_begin_raise(w, flaws.size() + f.bad)))
	review_go = func(): money -= cost; tower_notes = f.notes; _begin_raise(w, flaws.size() + f.bad)


func _begin_raise(w: Dictionary, sev: int) -> void:   # the drawing becomes blocks round the foundation's edge, waiting to be ordered
	wall = w; severity = sev; cracked = false; tower_top = -1; tower_n = 0; tower_q = []
	el_grid.visible = false; el_vis.visible = false
	if tower != null: tower.free()
	var mid := Vector3.ZERO
	for k in cells: mid += _cell_at(k)
	mid /= cells.size()
	tower = Node3D.new(); tower.position = mid + Vector3(0, 0.5, 0); add_child(tower)
	var blocks: Array = []
	for p in cells:
		var edge := false
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not cells.has(p + d): edge = true
		if not edge: continue
		var front: bool = not cells.has(p + Vector2i(0, 1))
		for r in ROWS:
			var k: String = w.get(Vector2i(p.x - x0, r), "")
			if k == "" and not front:   # the door is only in the front: elsewhere, fill the gap like the row around it
				if _in_gap(w, p.x - x0, r): k = "stone" if _row_has(w, r, "stone") else "brick"
			if k != "": blocks.append({"cell": p, "row": r, "kind": k})
	blocks.sort_custom(func(a, b): return a.row < b.row)
	tower_total = blocks.size()
	tower_order = []
	for m in ["stone", "brick"]:
		if blocks.any(func(b): return _block_mat(b.kind) == m): tower_order.append(m)
	set_meta("blocks", blocks)
	stall = ""
	if has.get("scaffold", false): _show_scaffold()
	stage = "raise"; _swing_to(_orbit_view(), false); _set_goal()


func _row_has(w: Dictionary, r: int, kind: String) -> bool:
	for kk in w:
		if kk.y == r and w[kk] == kind: return true
	return false


func _in_gap(w: Dictionary, c: int, r: int) -> bool:   # wall on both sides of this cell, in its row
	var left := false; var right := false
	for kk in w:
		if kk.y == r and kk.x < c: left = true
		if kk.y == r and kk.x > c: right = true
	return left and right


func _block_mat(kind: String) -> String:
	return "stone" if kind == "stone" else "brick"


func _raise_next() -> void:   # the order for this material is given: queue its blocks, lowest first
	var m: String = tower_order.pop_front()
	tower_q = get_meta("blocks").filter(func(b): return _block_mat(b.kind) == m)
	stall = ""
	for w in workers: w.state = "to_pile"; w.wait = randf() * 1.0


func _work_tower(w: Dictionary) -> void:   # two blocks a trip
	var n: Node3D = w.node
	if stage != "raise":   # done, or it came down: stop
		w.state = "idle"
		if w.carry: w.carry.free(); w.carry = null
		return
	if w.state == "to_pile":
		if tower_q.is_empty(): w.state = "idle"; return
		var why := _blocked(tower_q[0])
		if why != "": w.state = "idle"; _stalled(why); return
		w.load = [_take()]
		if not tower_q.is_empty() and _blocked(tower_q[0]) == "": w.load.append(_take())
		w.cell = w.load[0].cell
		w.carry = _box(n, Vector3(0.7, 0.5, 0.7), Vector3(0, 2.0, 0), "m3" if _block_mat(w.load[0].kind) == "stone" else "m2"); w.state = "to_cell"; w.wait = 0.3
		if not has.get("tools", false):   # no chisels and hammers: the stone takes long to dress, and the wages run on
			w.wait = 1.6; money -= int(D.wage_slow); _stalled("tools")
			if money <= 0: stage = "failed"; fail_p.visible = true
	else:
		if w.carry: w.carry.free(); w.carry = null
		var hurt := false
		for b in w.load:
			_place_block(b)
			if _block_mat(b.kind) == "stone" and b.row >= 2 and not has.get("crane", false):   # heavy stone hauled up by hand
				heavy += 1
				if (heavy - 1) % int(D.hurt_every) == 0: hurt = true
		w.load = []; w.state = "to_pile"; w.wait = 0.3
		if hurt: _hurt(w)
		_settle()


func _place_block(b: Dictionary) -> void:
	var at: Vector3 = _cell_at(b.cell) + Vector3(0, 0.5 + b.row + 0.5, 0) - tower.position
	var front: bool = not cells.has(b.cell + Vector2i(0, 1))
	match b.kind:
		"stone": _box(tower, Vector3(0.98, 0.98, 0.98), at, "m3")
		"brick": _box(tower, Vector3(0.98, 0.98, 0.98), at, "m2")
		"hole":
			_box(tower, Vector3(0.98, 0.98, 0.98), at, "m2")
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:   # the hole shows on each outside face
				if not cells.has(b.cell + d): _box(tower, Vector3(0.32, 0.32, 0.32), at + Vector3(d.x, 0, d.y) * 0.4, "hat")
		"parapet":
			var low: bool = (b.cell.x + b.cell.y) % 2 == 1 and not wall.has(Vector2i(b.cell.x - x0, b.row + 1))   # only the top row gets the gaps
			_box(tower, Vector3(0.98, 0.5 if low else 0.98, 0.98), at - Vector3(0, 0.24 if low else 0.0, 0), "m2")
	tower_n += 1; tower_top = maxi(tower_top, b.row)


func _settle() -> void:   # as it rises, a weak foundation shows: cracks and a lean, then (if it's bad enough) it comes down
	var height := 0
	for k in wall: height = maxi(height, k.y + 1)
	if severity >= 1 and not cracked and tower_top >= mini(3, height - 1):
		cracked = true
		var front_z := z_face - 0.3 - tower.position.z + 0.02
		for k in 4: _box(tower, Vector3(0.06, 1.4, 0.06), Vector3(randf_range(-2, 2), 2.0 + k * 0.6, front_z), "hat", 0.0).rotation.z = randf_range(-0.6, 0.6)
		create_tween().tween_property(tower, "rotation:x", 0.035 * severity, 3.0)
		_talk([{"who": D.crack[0], "ko": D.crack[1], "note": D.crack[2]}], "", Callable())
	if severity >= 3 and tower_top >= mini(6, height - 1):
		_collapse(); return
	if tower_n >= tower_total: stage = "raised"; _set_goal()


func _collapse() -> void:   # every block falls and scatters; the money's gone
	stage = "collapsed"; tower_q = []
	for b in tower.get_children():
		var n: Node3D = b
		var to: Vector3 = n.position * Vector3(1, 0, 1) + Vector3(randf_range(-3, 3), 0.3, randf_range(-1, 4))
		var t := create_tween(); t.tween_property(n, "position", to, randf_range(0.8, 1.6)).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(n, "rotation", Vector3(randf_range(-1, 1), randf(), randf_range(-1, 1)), 1.4)
	get_tree().create_timer(2.2).timeout.connect(func(): fail_l.text = D.collapse; fail_l.size = Vector2(1040, 260); fail_p.visible = true)
	_set_goal()


func _raise_goal() -> String:
	if stage != "raise": return ""
	var busy := workers.any(func(w): return w.state != "idle")
	if not busy and not tower_q.is_empty() and stall in ["stone", "scaffold"]: return D.stall[stall][1] + "  Tap 글 쓰기 to write to the state."
	if busy or not tower_q.is_empty(): return "The workers are raising the tower: %d of %d blocks." % [tower_n, tower_total] + ("" if has.get("tools", false) else "  (No 정과 망치: slow, +%d냥 a trip.)" % D.wage_slow)
	if tower_order.is_empty(): return ""
	return "Stand by the tower and order the %s." % ("stone (돌)" if tower_order[0] == "stone" else "brick (벽돌)")


# ---------------------------------------------------------------- supplies: write to the state, a cart brings them, and what goes wrong without

func _take() -> Dictionary:   # the next block off the queue (stone comes out of what's at the site)
	var b: Dictionary = tower_q.pop_front()
	if _block_mat(b.kind) == "stone": stone_left -= 1
	return b


func _blocked(b: Dictionary) -> String:   # why this block can't go up yet
	if _block_mat(b.kind) == "stone" and stone_left <= 0: return "stone"
	if b.row >= 2 and not has.get("scaffold", false): return "scaffold"   # above head height you need something to stand on
	return ""


func _stalled(why: String) -> void:   # the stonemason tells you, once each
	if why != "tools": stall = why
	if told.has(why): return
	told[why] = true
	var note: String = D.stall[why][1]
	if why == "tools": note = note % D.wage_slow
	_tell([{"who": D.review.who, "ko": D.stall[why][0], "note": note}])


func _hurt(w: Dictionary) -> void:   # a worker drops heavy stone: the doctor's paid, and he's out for the rest of the build
	w.hurt = true; w.state = "idle"; money -= int(D.doctor)
	var n: Node3D = w.node
	n.rotation = Vector3(PI / 2, randf() * TAU, 0); n.position = n.position + Vector3(0, 0.38, 2.2)
	_tell([{"who": D.review.who, "ko": D.stall.hurt[0], "note": D.stall.hurt[1] % D.doctor}])
	if money <= 0: stage = "failed"; fail_p.visible = true


func _tell(lines: Array) -> void:   # said as soon as nothing else is on screen
	later.append_array(lines)


func _open_letter() -> void:   # to whom, what, (how many), and how you end it
	order_p.visible = true; near_b.visible = false; letter_on = true; letter = {}
	var R: Dictionary = D.request
	order_frame.text = "___에 올립니다."; order_ask.text = R.ask_to
	var opts: Array = R.to.duplicate(); opts.shuffle()
	_choices(opts.map(func(t): return [t.ko + "\n" + t.en, t]), func(t: Dictionary):
		letter.to = t
		order_frame.text = "%s에 올립니다.  ___" % t.ko; order_ask.text = R.ask_item
		_choices(R.items.map(func(it): return [it.ko + "\n" + it.en + "\n" + ("%d냥 a stone" % it.price if it.key == "stone" else "%d냥" % it.price), it]), _letter_item, 24)
		_letter_rows())
	_letter_rows()


func _letter_rows() -> void:   # five items don't fit in a row of three: smaller buttons
	var bs := order_row.get_children().filter(func(b): return not b.is_queued_for_deletion())
	var n := bs.size()
	var w := floorf(minf(376.0, (order_pp.size.x - 60 - (n - 1) * 24) / maxf(n, 1)))
	for b in bs: b.custom_minimum_size = Vector2(w, 130); b.size = Vector2(w, 130); _style_button(b)
	order_row.position.x = (order_pp.size.x - n * w - (n - 1) * 24) / 2.0


func _letter_item(it: Dictionary) -> void:
	letter.item = it; letter.n = 1
	var R: Dictionary = D.request
	if it.key == "stone":
		order_frame.text = "%s에 올립니다.  %s ___ 보내 ___" % [letter.to.ko, it.obj]; order_ask.text = R.ask_amount
		_choices(R.amounts.map(func(a): return [a.ko + " · " + a.en + "\n%d냥" % (a.n * it.price), a]), func(a: Dictionary): letter.n = a.n; letter.amount = a.ko; _letter_end(), 28)
		_letter_rows()
	else: _letter_end()


func _letter_end() -> void:
	var R: Dictionary = D.request
	order_frame.text = "%s에 올립니다.  %s %s___" % [letter.to.ko, letter.item.obj, letter.get("amount", "") + " " if letter.has("amount") else ""]
	order_ask.text = R.ask_ending
	var opts: Array = R.endings.duplicate(); opts.shuffle()
	_choices(opts.map(func(e): return [e.ko + "\n" + e.en, e]), _send_letter, 28)
	_letter_rows()


func _send_letter(e: Dictionary) -> void:   # off it goes; how it's received
	order_p.visible = false; letter_on = false
	var R: Dictionary = D.request; var it: Dictionary = letter.item; var to: Dictionary = letter.to
	var said := "%s에 올립니다. %s %s%s." % [to.ko, it.obj, letter.get("amount", "") + " " if letter.has("amount") else "", e.ko]
	var lines: Array = [{"who": "나 · you", "ko": said}]
	var cost: int = R.reject_cost
	if not to.get("right", false):   # the wrong office sends it back
		money -= cost; lines.append({"who": to.who, "ko": to.says, "note": "−%d냥   %s" % [cost, to.what]})
	elif not e.get("right", false):   # too casual for the state
		money -= cost; mad += int(e.mad); lines.append({"who": R.who, "ko": e.says, "note": "−%d냥   %s" % [cost, e.what]})
	else:
		var price: int = it.price * letter.n
		if price > money: lines.append({"who": R.who, "ko": R.broke})
		else:
			money -= price
			lines.append({"who": R.who, "ko": R.yes, "note": "−%d냥   %s%s is on its way by cart." % [price, it.ko, " × %d" % letter.n if it.key == "stone" else ""]})
			_send_cart(it.key, letter.n)
	_talk(lines, "", Callable()); _set_goal()


func _cyl(parent: Node3D, r: float, h: float, at: Vector3, mat: String, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var c := CylinderMesh.new(); c.top_radius = r; c.bottom_radius = r; c.height = h; mi.mesh = c
	mi.material_override = mats[mat]; mi.position = at; mi.rotation = rot; parent.add_child(mi); return mi


func _send_cart(key: String, n: int) -> void:   # an ox cart, loaded, comes in across the field to the site
	var c := Node3D.new(); c.position = CART_FROM; add_child(c)
	_box(c, Vector3(1.5, 0.35, 2.6), Vector3(0, 0.95, 0), "wood")
	for s in [-1, 1]:
		_cyl(c, 0.6, 0.12, Vector3(s * 0.85, 0.6, -0.3), "wood", Vector3(0, 0, PI / 2))
		_box(c, Vector3(0.08, 0.08, 1.8), Vector3(s * 0.45, 0.95, 2.1), "wood")   # the shafts
	var ox := Node3D.new(); ox.position = Vector3(0, 0, 3.4); c.add_child(ox)   # (no face: a plain block of a head)
	_box(ox, Vector3(0.95, 0.9, 1.9), Vector3(0, 1.25, 0), "ox"); _box(ox, Vector3(0.5, 0.5, 0.6), Vector3(0, 1.5, 1.15), "ox")
	for s in [-1, 1]:
		_box(ox, Vector3(0.3, 0.06, 0.06), Vector3(s * 0.35, 1.8, 1.05), "cloth")   # horns
		for f in [-1, 1]: _box(ox, Vector3(0.18, 0.8, 0.18), Vector3(s * 0.3, 0.4, f * 0.7), "ox")
	match key:   # the load
		"scaffold": for k in 6: _box(c, Vector3(0.12, 0.12, 3.4), Vector3(-0.5 + k * 0.2, 1.2 + (k % 2) * 0.12, 0), "pole")
		"crane":
			_box(c, Vector3(0.2, 0.2, 3.0), Vector3(-0.4, 1.25, 0), "wood"); _box(c, Vector3(0.2, 0.2, 3.0), Vector3(0.4, 1.25, 0), "wood")
			_cyl(c, 0.55, 0.15, Vector3(0, 1.75, -0.4), "wood", Vector3(0, 0, PI / 2))
		"tools": _box(c, Vector3(0.9, 0.45, 0.7), Vector3(0, 1.35, 0), "pole"); _box(c, Vector3(0.95, 0.05, 0.75), Vector3(0, 1.6, 0), "hat")
		"stone": for k in 6: _box(c, BLOCK * 0.5, Vector3(-0.4 + (k % 2) * 0.8, 1.35 + (k / 4) * 0.4, -0.8 + (k % 3) * 0.8), "stone_new")
		"tiles": for k in 4: _box(c, Vector3(1.2, 0.12, 0.8), Vector3(0, 1.2 + k * 0.13, 0), "roof")
	carts.append({"node": c, "key": key, "n": n, "goal": SITE + Vector3(-7, 0, 9), "back": false})


func _drive(c: Dictionary, dt: float) -> void:
	var n: Node3D = c.node
	var to: Vector3 = c.goal - n.position; to.y = 0
	if to.length() > 0.3:
		n.position += to.normalized() * minf(to.length(), 5.0 * dt); n.rotation.y = atan2(to.x, to.z); return
	if not c.back: _unload(c); c.back = true; c.goal = CART_FROM
	else: carts.erase(c); n.queue_free()


func _unload(c: Dictionary) -> void:   # the load comes off; now the work can use it
	var n: Node3D = c.node
	for k in n.get_children():
		if k is MeshInstance3D and k.position.y > 1.1: k.queue_free()   # (the load sits on the bed)
	var it: Dictionary = {}
	for i in D.request.items:
		if i.key == c.key: it = i
	var lines: Array = [{"who": D.review.who, "ko": D.request.arrived, "note": "Delivered: %s%s" % [it.ko, " × %d" % c.n if c.key == "stone" else ""]}]
	var depot := SITE + Vector3(-6.5, 0, 6.5)
	match c.key:
		"scaffold": has.scaffold = true; _show_scaffold()
		"crane": has.crane = true; _build_crane()
		"tools": has.tools = true; _box(self, Vector3(0.9, 0.45, 0.7), depot + Vector3(1.2, 0.22, 0), "pole"); _box(self, Vector3(0.95, 0.05, 0.75), depot + Vector3(1.2, 0.47, 0), "hat")
		"stone":
			stone_left += c.n
			for k in mini(c.n / 10, 10): _box(self, BLOCK * 0.95, depot + Vector3(-1.2 - (k % 2) * 1.7, 0.4 + (k / 4) * 0.8, ((k / 2) % 2) * 1.5), "stone_new")
		"tiles":
			for k in 5: _box(self, Vector3(1.2, 0.12, 0.8), depot + Vector3(0, 0.06 + k * 0.13, -2.0), "roof")
			lines.append({"who": D.review.who, "ko": D.request.tiles, "note": D.request.tiles_note})
	_tell(lines)
	if stage == "raise" and not tower_q.is_empty():   # back to work
		stall = ""
		for w in workers:
			if w.state == "idle": w.state = "to_pile"; w.wait = randf() * 0.8
	_set_goal()


func _show_scaffold() -> void:   # poles round the tower's footprint, ledgers every two metres (before there's a foundation: a stack of poles)
	if scaffold_vis != null: scaffold_vis.free()
	scaffold_vis = Node3D.new(); add_child(scaffold_vis)
	if cells.is_empty():
		for k in 8: _box(scaffold_vis, Vector3(0.12, 0.12, 4.0), SITE + Vector3(-6.5 + k * 0.18, 0.06 + (k % 2) * 0.12, 4.5), "pole")
		return
	var lo := Vector3(INF, 0, INF); var hi := Vector3(-INF, 0, -INF)
	for k in cells:
		var p := _cell_at(k); lo = Vector3(minf(lo.x, p.x), 0, minf(lo.z, p.z)); hi = Vector3(maxf(hi.x, p.x), 0, maxf(hi.z, p.z))
	lo -= Vector3(1.2, 0, 1.2); hi += Vector3(1.2, 0, 1.2)
	var top := float(ROWS) + 1.5
	var sx := hi.x - lo.x; var sz := hi.z - lo.z
	for i in int(sx / 2.0) + 1:
		for z in [lo.z, hi.z]: _box(scaffold_vis, Vector3(0.1, top, 0.1), Vector3(lo.x + i * sx / int(sx / 2.0), top / 2, z), "pole")
	for i in range(1, int(sz / 2.0)):
		for x in [lo.x, hi.x]: _box(scaffold_vis, Vector3(0.1, top, 0.1), Vector3(x, top / 2, lo.z + i * sz / int(sz / 2.0)), "pole")
	for h in range(2, int(top), 2):
		for z in [lo.z, hi.z]: _box(scaffold_vis, Vector3(sx, 0.08, 0.08), Vector3((lo.x + hi.x) / 2, h, z), "pole")
		for x in [lo.x, hi.x]: _box(scaffold_vis, Vector3(0.08, 0.08, sz), Vector3(x, h, (lo.z + hi.z) / 2), "pole")


func _build_crane() -> void:   # 거중기: two tall posts and a beam with the pulleys, a windlass wheel at each side below
	var c := Node3D.new(); c.position = SITE + Vector3(9.5, 0, -1.0); c.rotation.y = PI / 2; add_child(c)
	_box(c, Vector3(3.0, 0.25, 2.2), Vector3(0, 0.12, 0), "wood")
	for s in [-1, 1]:
		var p := _box(c, Vector3(0.22, 7.0, 0.22), Vector3(s * 1.0, 3.6, 0), "wood"); p.rotation.z = s * 0.06
		_cyl(c, 0.9, 0.14, Vector3(s * 1.35, 1.0, 0.6), "pole", Vector3(0, 0, PI / 2))
	_box(c, Vector3(2.8, 0.26, 0.3), Vector3(0, 7.1, 0), "wood")
	for k in 2: _cyl(c, 0.22, 0.2, Vector3(-0.4 + k * 0.8, 6.6, 0), "pole", Vector3(0, 0, PI / 2))
	_box(c, Vector3(0.04, 4.6, 0.04), Vector3(0, 4.2, 0), "rope"); _box(c, Vector3(0.5, 0.4, 0.5), Vector3(0, 1.9, 0), "pole")


# ---------------------------------------------------------------- (while developing) skip whatever's happening

func _skip() -> void:
	if talk_p.visible:   # the whole conversation, with your reply
		talk_q = [talk_q.back()]; _talk_end(); return
	if order_p.visible and letter_on: order_p.visible = false; letter_on = false; return
	if order_p.visible:
		if order_frame.text == "어떻게 할까요?":   # a review: build it as it is
			order_p.visible = false
			if review_go.is_valid(): review_go.call()
			return
		_skip_order(); return
	match stage:
		"king": stage = "craftsman"; _court_leaves()
		"craftsman": stage = "order"
		"order": _skip_order()
		"hauling":
			for w in workers: _drop_carry(w)
			while delivered < D.haul: _box(site_pile, BLOCK * 0.95, _site_stone(delivered), "stone_new"); delivered += 1
			picked_up = D.haul; stage = "plan"
		"plan", "drawing":   # a sound foundation: cut stone round the rope, rubble inside
			plan_grid.visible = true; plan_shapes = [{"kind": "rect", "a": Vector2i(5, 5), "b": Vector2i(11, 11), "mat": 3}, {"kind": "rect", "a": Vector2i(6, 6), "b": Vector2i(10, 10), "mat": 1}]
			var c := _raster(plan_shapes); _redraw_plan()
			_start_build(c, [], 0)
		"build":
			for w in workers: _drop_carry(w)
			build_q = []; to_order = []
			for ch in built.get_children(): ch.free()
			for k in cells: _box(built, Vector3(0.98, 0.5, 0.98), _cell_at(k) + Vector3(0, 0.25, 0), "m%d" % cells[k])
			laid_n = cells.size(); stage = "laid"
		"laid", "elev":   # a sound tower: stone low, brick above, a door, two gun holes, a parapet
			if stage == "laid": _start_elev(); talk_p.visible = false
			var top := ncols
			el_shapes = [{"kind": "stone", "a": Vector2i(0, 0), "b": Vector2i(top, 3)}, {"kind": "brick", "a": Vector2i(0, 3), "b": Vector2i(top, 7)},
				{"kind": "parapet", "a": Vector2i(0, 7), "b": Vector2i(top, 8)}, {"kind": "open", "a": Vector2i(top / 2 - 1, 0), "b": Vector2i(top / 2 + 1, 2)},
				{"kind": "hole", "a": Vector2i(1, 5), "b": Vector2i(2, 6)}, {"kind": "hole", "a": Vector2i(top - 2, 5), "b": Vector2i(top - 1, 6)}]
			_begin_raise(_el_raster(el_shapes), flaws.size())
		"raise":
			for w in workers: _drop_carry(w)
			tower_order = []
			for ch in tower.get_children(): ch.free()
			tower_n = 0; tower_top = -1; tower_q = []
			for b in get_meta("blocks"): _place_block(b)
			stage = "raised"
	_set_goal()


func _drop_carry(w: Dictionary) -> void:
	if w.carry: w.carry.free(); w.carry = null
	w.state = "idle"


func _skip_order() -> void:   # give the right order, said right
	order_p.visible = false
	if stage == "build": _lay_next()
	elif stage == "raise": _raise_next()
	else: _start_hauling()


# ---------------------------------------------------------------- the camera, walking, the workers

func _place_camera() -> void:   # orbit round you
	if cam == null or player == null or cam_top: return
	var focus := player.position + Vector3(0, 1.5, 0)
	var off := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.position = focus + off; cam.look_at(focus, Vector3.UP)


func _unhandled_input(e: InputEvent) -> void:
	if stage == "elev":   # drawing the tower: drag out a block of the chosen tool
		if talk_p.visible or order_p.visible: return
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			var g: Variant = _el_cell_under(e.position)
			if e.pressed and g != null: el_drag = {"kind": D.tower_tools[el_tool].key, "s": g}; _span(el_drag, g)
			elif not e.pressed and el_drag != null:
				if g != null: _span(el_drag, g)
				el_shapes.append(el_drag)
				el_drag = null
			_redraw_el()
		elif e is InputEventMouseMotion and el_drag != null:
			var g: Variant = _el_cell_under(e.position)
			if g != null: _span(el_drag, g); _redraw_el()
		return
	if stage == "drawing":   # planning: drag out a shape in the chosen material
		if talk_p.visible or order_p.visible: return
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			var g: Variant = _plan_cell_under(e.position)
			if e.pressed and g != null: plan_drag = {"kind": plan_kind, "s": g, "mat": plan_mat}; _span(plan_drag, g)
			elif not e.pressed and plan_drag != null:
				if g != null: _span(plan_drag, g)
				plan_shapes.append(plan_drag)
				plan_drag = null
			_redraw_plan()
		elif e is InputEventMouseMotion and plan_drag != null:
			var g: Variant = _plan_cell_under(e.position)
			if g != null: _span(plan_drag, g); _redraw_plan()
		return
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


func _tap(at: Vector2) -> void:   # walk where you tapped on the ground; a dot marks the spot
	var from := cam.project_ray_origin(at); var dir := cam.project_ray_normal(at)
	if absf(dir.y) < 0.001: return
	var t := -from.y / dir.y
	if t > 0: target = from + dir * t; target.y = 0; dot.position = target + Vector3(0, 0.03, 0); dot.visible = true


func _span(sh: Dictionary, e: Vector2i) -> void:   # from the cell you pressed to the cell you're on, both included
	var st: Vector2i = sh.s
	sh.a = Vector2i(mini(st.x, e.x), mini(st.y, e.y)); sh.b = Vector2i(maxi(st.x, e.x), maxi(st.y, e.y)) + Vector2i(1, 1)


func _plan_cell_under(at: Vector2) -> Variant:   # the foundation cell under a point on the screen
	var g: Variant = _ground(at)
	if g == null: return null
	return Vector2i(clampi(floori(g.x - SITE.x + GRID / 2.0), 0, GRID - 1), clampi(floori(g.z - SITE.z + GRID / 2.0), 0, GRID - 1))


func _el_cell_under(at: Vector2) -> Variant:   # the tower-drawing cell under a point on the screen
	var from := cam.project_ray_origin(at); var dir := cam.project_ray_normal(at)
	if absf(dir.z) < 0.001: return null
	var t := (z_face - from.z) / dir.z
	if t <= 0: return null
	var p := from + dir * t
	return Vector2i(clampi(floori(p.x - (SITE.x - GRID / 2.0) - x0), 0, ncols - 1), clampi(floori(p.y - 0.5), 0, ROWS - 1))


func _process(dt: float) -> void:
	var to := target - player.position; to.y = 0
	if to.length() > 0.15:
		var step := minf(to.length(), 6.0 * dt)
		player.position += to.normalized() * step; player.rotation.y = atan2(to.x, to.z)
		if to.length() <= step + 0.15: dot.visible = false
		player.position.y = absf(sin(Time.get_ticks_msec() * 0.012)) * 0.08
		_place_camera()
	for w in workers: _work(w, dt)
	workers = workers.filter(func(w): return not w.get("hurt", false))   # (a hurt worker is out for the rest of the build)
	for c in carts.duplicate(): _drive(c, dt)
	if not later.is_empty() and not _busy() and not fail_p.visible:
		var ls := later; later = []; _talk(ls, "", Callable())
	write_b.visible = stage not in ["king", "craftsman", "failed", "collapsed"] and not _busy() and not fail_p.visible
	near = _near_now()
	near_b.visible = near != "" and not _busy()
	tip_l.visible = not _busy()
	for z in zoom_bs: z.visible = not (talk_p.visible or order_p.visible)
	near_b.text = {"king": "전하께 가기 · Speak with the King", "craftsman": "석수와 이야기 · Talk", "order": "명령하기 · Give an order", "plan": "기초 설계 · Plan the foundation", "tower": "망루 설계 · Design the tower", "": ""}[near]
	plan_p.visible = stage == "drawing" and not talk_p.visible and not order_p.visible
	el_p.visible = stage == "elev" and not talk_p.visible and not order_p.visible
	def_l.visible = plan_p.visible or el_p.visible
	if stage in ["drawing", "elev"]: dot.visible = false
	if plan_p.visible: def_l.text = D.defs[D.materials[plan_mat].key]
	elif el_p.visible: def_l.text = D.defs[{"brick": "brickw"}.get(D.tower_tools[el_tool].key, D.tower_tools[el_tool].key)]
	skip_b.visible = stage not in ["laid_wait", "raised", "collapsed", "failed"] and not fail_p.visible
	player.visible = stage not in ["drawing", "elev"]   # out of the way of the drawing
	plan_cost_l.visible = plan_p.visible or el_p.visible
	if stage in ["hauling", "build", "raise"]: _set_goal()


func _site_stone(i: int) -> Vector3:   # where the i-th delivered stone sits: rows of four, stacked three high
	return Vector3(0, 0.4 + (i / 4) * 0.8, (i % 4) * 1.5)


func _work(w: Dictionary, dt: float) -> void:   # fetch a stone from the pile, carry it to the watchtower's spot, set it down, go back
	if w.state == "idle": return
	var n: Node3D = w.node
	if w.wait > 0.0: w.wait -= dt; return
	var goal: Vector3 = QUARRY + Vector3(0, 0, -2.2) if w.state == "to_pile" else site_pile.position + Vector3(-1.5, 0, 2.2)
	if stage in ["raise", "raised", "collapsed"]:   # the tower: fetch from the pile, carry it to the foot of its wall
		goal = site_pile.position + Vector3(1.5, 0, 2.2) if w.state == "to_pile" else _cell_at(w.get("cell", Vector2i.ZERO)) + Vector3(0, 0.5, 0)
	elif stage == "build" or stage == "laid":   # laying the foundation: fetch from the pile by the spot, carry it to a cell
		goal = site_pile.position + Vector3(1.5, 0, 2.2) if w.state == "to_pile" else _cell_at(w.get("cell", Vector2i.ZERO)) + Vector3(0, 0, 0.6)
	var to := goal - n.position; to.y = 0
	if to.length() > 0.4:
		n.position += to.normalized() * minf(to.length(), (3.2 if w.carry else 4.0) * dt); n.rotation.y = atan2(to.x, to.z)
		n.position.y = absf(sin(Time.get_ticks_msec() * 0.01 + n.get_instance_id())) * 0.07
		return
	if stage in ["raise", "raised", "collapsed"]:
		_work_tower(w); return
	if stage == "build" or stage == "laid":
		_work_cell(w); return
	if w.state == "to_pile":
		if picked_up >= D.haul: w.state = "idle"; return   # enough's on its way
		picked_up += 1
		w.carry = _box(n, BLOCK * 0.55, Vector3(0, 2.0, 0), "stone_new"); w.state = "to_site"; w.wait = 0.5
	else:
		if w.carry: w.carry.free(); w.carry = null
		_box(site_pile, BLOCK * 0.95, _site_stone(delivered), "stone_new", 0.05 * (delivered % 3)); delivered += 1
		w.state = "to_pile"; w.wait = 0.6
		if delivered >= D.haul: stage = "plan"; _set_goal()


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


func _drag(a: Vector2i, b: Vector2i) -> void:   # (tester) drag a finger from one grid corner to another, on the screen
	var pa := cam.unproject_position(_cell_at(a))
	var pb := cam.unproject_position(_cell_at(b - Vector2i(1, 1)))
	var d := InputEventMouseButton.new(); d.button_index = MOUSE_BUTTON_LEFT; d.pressed = true; d.position = pa; Input.parse_input_event(d)
	await get_tree().process_frame
	var m := InputEventMouseMotion.new(); m.position = pb; m.relative = pb - pa; m.button_mask = MOUSE_BUTTON_MASK_LEFT; Input.parse_input_event(m)
	await get_tree().process_frame
	var u := InputEventMouseButton.new(); u.button_index = MOUSE_BUTTON_LEFT; u.pressed = false; u.position = pb; Input.parse_input_event(u)
	await get_tree().process_frame


func _el_drag(tool: int, _unused: int, a: Vector2i, b: Vector2i) -> void:   # (tester) pick a tool and drag out a block on the tower drawing
	await _finger(el_bs[tool])
	var pa := cam.unproject_position(_el_cell(a.x, a.y))
	var pb := cam.unproject_position(_el_cell(b.x - 1, b.y - 1))
	var d := InputEventMouseButton.new(); d.button_index = MOUSE_BUTTON_LEFT; d.pressed = true; d.position = pa; Input.parse_input_event(d)
	await get_tree().process_frame
	var m := InputEventMouseMotion.new(); m.position = pb; m.relative = pb - pa; m.button_mask = MOUSE_BUTTON_MASK_LEFT; Input.parse_input_event(m)
	await get_tree().process_frame
	var u := InputEventMouseButton.new(); u.button_index = MOUSE_BUTTON_LEFT; u.pressed = false; u.position = pb; Input.parse_input_event(u)
	await get_tree().process_frame


func _say(verb: String, form: String) -> void:   # (tester) open the order, pick the verb, then the form, and read through what happens
	await _finger(near_b)
	await _finger(_choice(verb)); await get_tree().process_frame
	await _finger(_choice(form))
	while talk_p.visible: await _finger(next_b)


func _run_until(done: Callable) -> void:   # (tester) run the site fast until something's true; talk boxes are read through
	for k in 12000:
		if done.call(): return
		_process(1.0 / 30.0)
		if talk_p.visible: talk_p.visible = false
	print("  (timed out)")


func _write(picks: Array) -> void:   # (tester) write a letter: to, item, (amount), ending; read the reply
	while talk_p.visible: await _finger(next_b)
	await get_tree().process_frame
	await _finger(write_b)
	for p in picks:
		if p == "": continue
		await _finger(_choice(p)); await get_tree().process_frame
	while talk_p.visible: await _finger(next_b)


func _run_test() -> void:
	get_window().position = Vector2i(-3000, 60)
	await get_tree().process_frame
	print("== fortress")
	_check(stage == "king" and money == D.money and workers.size() == 6 and workers.all(func(w): return w.state == "idle"), "the empty site at Suwon: the King on his throne, %d냥, workers waiting" % D.money + " by the stone")
	await _shot("fortress_start")
	_check(not near_b.visible, "far from everyone: no button")
	_tap(get_viewport().get_visible_rect().size * Vector2(0.5, 0.75))
	_check(dot.visible and dot.position.distance_to(target) < 0.1, "tap the ground: a dot marks where you'll walk")
	await _walk_to(KING_AT + Vector3(0, 0, 6)); player.rotation.y = PI
	yaw = 0.25; pitch = -0.3; dist = 12.0; _place_camera()
	await get_tree().process_frame
	_check(near_b.visible and near == "king", "walk up to the King: his button pops up")
	await _shot("fortress_king")
	await _finger(near_b)
	_check(talk_p.visible and who_l.text.begins_with("왕") and not near_b.visible, "the King speaks")
	var w0: Button = words_box.get_child(0).get_child(0)
	_check(words_box.get_child_count() >= 4 and not word_card.visible, "the King's words, meanings hidden")
	await _finger(w0)
	_check(word_card.visible and card_l.text == "you (said to a subject)", "tap a word: its meaning shows on a card under it")
	await _shot("fortress_word_card")
	await _finger(w0)
	_check(not word_card.visible, "tap it again: the card closes")
	await _shot("fortress_king_talk")
	for sz in [Vector2i(2000, 932), Vector2i(1024, 768)]:   # other screens: the phone's (wide) and a tablet's (4:3)
		get_window().size = sz; await get_tree().process_frame; await get_tree().process_frame
		var r := get_viewport().get_visible_rect().size
		_check(absf(talk_p.position.x + talk_p.size.x - (r.x - 10)) < 1 and absf(talk_p.position.y + talk_p.size.y - (r.y - 8)) < 1 and menu_b.position.x + menu_b.size.x <= r.x, "on a %dx%d screen the box spans the width and the buttons hug the right edge" % [sz.x, sz.y])
		await _shot("fortress_king_talk_%dx%d" % [sz.x, sz.y])
	get_window().size = Vector2i(1280, 720); await get_tree().process_frame; await get_tree().process_frame
	for k in D.king.size() - 1: await _finger(next_b)
	_check(reply_b.visible and not next_b.visible, "after his last line: your reply, 습니다 to the King")
	await _finger(reply_b)
	_check(stage == "craftsman" and not talk_p.visible, "you answer him; next, the stonemason")
	await _walk_to(craftsman.position + Vector3(0, 0, 2.5)); yaw = 0.3; dist = 10.0; _place_camera()
	await get_tree().process_frame
	_check(near == "craftsman", "walk up to the stonemason")
	await _finger(near_b); await _finger(next_b); await _finger(next_b)
	_check(note_l.text.contains("-아라"), "he teaches the order ending, with a note")
	await _finger(words_box.get_child(1).get_child(0))   # (the canvas shows 짧게's card open)
	await _shot("fortress_craftsman")
	await _finger(words_box.get_child(1).get_child(0))
	while next_b.is_visible_in_tree(): await _finger(next_b)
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
	_check(money == D.money - 20 and stage == "order", "-세요 to workers: they stand there confused, −20냥")
	await _shot("fortress_confused")
	while talk_p.visible: await _finger(next_b)
	var pile0 := stone_pile.get_child_count()
	await _say("깨다", "깨라")
	_check(money == D.money - 80 and stage == "order" and stone_pile.get_child_count() > pile0, "right ending, wrong verb: they smash stone, −60냥")
	await _say("가져오다", "가져오너라")
	_check(stage == "hauling" and workers.all(func(w): return w.state != "idle"), "가져오너라: 예, 나리! The workers go for the stone")
	for k in 1500:
		_process(1.0 / 30.0)
		if stage == "done": break
	_check(stage == "plan" and delivered == D.haul and site_pile.get_child_count() == D.haul, "the stone is carried over and stacked by the spot (%d)" % delivered)
	for k in 200: _process(1.0 / 30.0)
	_check(workers.all(func(w): return w.state == "idle" and w.carry == null), "then the workers stop")
	yaw = -0.9; pitch = -0.45; dist = 22.0; _place_camera()
	await _shot("fortress_done")
	_check(not is_instance_valid(king) or king.position.distance_to(KING_AT) > 3.0, "the King has left the site")
	# the foundation: plan it from above
	await _walk_to(SITE + Vector3(-1, 0, 1))
	_check(near == "plan", "back on the spot: Plan the foundation")
	await _finger(near_b)
	_check(stage == "drawing" and talk_p.visible, "the camera goes up; the stonemason says draw it")
	await _finger(next_b)
	await get_tree().create_timer(1.1).timeout
	_check(plan_p.visible and cam.global_position.y > 20.0, "looking straight down, with the materials and shapes")
	await _finger(mat_bs[2]); await _drag(Vector2i(1, 1), Vector2i(2, 2))
	_check(plan_shapes.size() == 1 and _raster(plan_shapes).size() == 1 and def_l.text.begins_with("벽돌"), "tap one cell: one block; the material's meaning shows")
	await _finger(undo_b)
	await _finger(mat_bs[0]); await _drag(Vector2i(6, 6), Vector2i(10, 10))
	_check(plan_shapes.size() == 1 and plan_vis.get_child_count() == 16, "drag out a rectangle of packed earth (4 × 4)")
	await _shot("fortress_plan_bad")
	await _finger(done_b)
	var heard := ""
	while next_b.is_visible_in_tree():
		heard += ko_text; await _finger(next_b)
	_check(heard.contains("작습니다") and heard.contains("흙만") and heard.contains("바깥쪽"), "the stonemason warns: too small, earth sinks, cut stone outside")
	_check(order_p.visible and order_row.get_child_count() == 2, "change it or build it")
	await _finger(_choice("고칠게요"))
	await _finger(undo_b)
	_check(plan_shapes.is_empty(), "undo")
	await _finger(mat_bs[3]); await _drag(Vector2i(5, 5), Vector2i(11, 11))
	await _finger(mat_bs[1]); await _drag(Vector2i(6, 6), Vector2i(10, 10))
	_check(_raster(plan_shapes).size() == 36 and _cost(_raster(plan_shapes)) == 20 * 5 + 16 * 2, "cut stone round the edge, rubble inside: 132냥")
	await _shot("fortress_plan")
	await _finger(kind_bs[1]); await _drag(Vector2i(1, 1), Vector2i(4, 4)); await _finger(undo_b); await _finger(kind_bs[0])
	await _finger(done_b)
	_check(ko_text.contains("좋습니다"), "a good plan: 좋습니다")
	while next_b.is_visible_in_tree(): await _finger(next_b)
	await _finger(_choice("이대로"))
	_check(stage == "build" and money == D.money - 80 - 132 and to_order == [1, 3] and flaws.is_empty(), "build it: 132냥 paid, rubble then cut stone to order")
	await get_tree().create_timer(1.1).timeout
	await _walk_to(SITE + Vector3(-1, 0, 1))
	_check(near == "order" and goal_l.text.contains("잡석"), "order the rubble")
	await _say("깔다", "까세요")
	_check(money == D.money - 232 and to_order == [1, 3], "-세요 to workers again: −20냥")
	await _say("깔다", "깔아라")
	for k in 3000:
		_process(1.0 / 30.0)
		if build_q.is_empty() and workers.all(func(w): return w.state == "idle"): break
	_check(laid_n == 16, "the rubble goes down inside (%d)" % laid_n)
	await get_tree().process_frame
	await _say("놓다", "놓아라")
	for k in 3000:
		_process(1.0 / 30.0)
		if stage == "laid": break
	_check(stage == "laid" and built.get_child_count() == 36, "then the cut stone round the edge: the foundation is laid")
	yaw = -0.7; pitch = -0.7; dist = 20.0; player.position = SITE + Vector3(0, 0, 8); _place_camera()
	await _shot("fortress_laid")
	# the tower's stone part, drawn from the front
	await _walk_to(SITE + Vector3(-1, 0, 4.5))
	_check(near == "tower", "by the foundation: Design the tower")
	await _finger(near_b)
	_check(stage == "elev" and money == D.money - 232 + D.funds, "the office sends more money; the camera faces the front")
	while next_b.is_visible_in_tree(): await _finger(next_b)
	await get_tree().create_timer(1.1).timeout
	_check(el_p.visible and ncols == 6, "six columns over the foundation, tools along the bottom")
	await _el_drag(0, D.tower_tools.size() - 5, Vector2i(0, 0), Vector2i(6, 3))   # stone, three rows
	await _el_drag(1, 0, Vector2i(0, 3), Vector2i(6, 7))   # brick above
	await _el_drag(4, 0, Vector2i(0, 7), Vector2i(6, 8))   # the parapet on top
	await _el_drag(2, 0, Vector2i(2, 0), Vector2i(4, 2))   # a door
	await _el_drag(3, 0, Vector2i(1, 5), Vector2i(2, 6)); await _el_drag(3, 0, Vector2i(4, 5), Vector2i(5, 6))   # two gun holes
	var w := _el_raster(el_shapes)
	_check(w.size() == 44 and w.values().count("hole") == 2 and not w.has(Vector2i(2, 0)), "stone, brick, parapet, a door, two gun holes (%d cells)" % w.size())
	await _shot("fortress_tower_draw")
	var dropped := _el_raster([{"kind": "brick", "a": Vector2i(0, 2), "b": Vector2i(2, 4)}])
	_check(dropped.has(Vector2i(0, 0)) and dropped.has(Vector2i(1, 1)) and not dropped.has(Vector2i(0, 2)), "a wall drawn in the air drops onto the foundation")
	var arch := _el_raster([{"kind": "stone", "a": Vector2i(0, 0), "b": Vector2i(3, 4)}, {"kind": "open", "a": Vector2i(1, 0), "b": Vector2i(2, 2)}])
	_check(arch.has(Vector2i(1, 2)) and not arch.has(Vector2i(1, 0)), "but a doorway keeps its space: the wall above rests on it")
	await _finger(el_done)
	_check(ko_text.contains("좋습니다"), "the stonemason likes it")
	while next_b.is_visible_in_tree(): await _finger(next_b)
	var cost := _el_cost(w)
	await _finger(_choice("이대로"))
	_check(stage == "raise" and money == D.money - 232 + D.funds - cost and tower_order == ["stone", "brick"] and severity == 0, "build it: %d냥, stone then brick to order" % cost)
	await get_tree().create_timer(1.1).timeout
	await _walk_to(SITE + Vector3(-1, 0, 6))
	for k in 600:
		if workers.all(func(w2): return w2.state == "idle"): break
		_process(1.0 / 30.0)
	await get_tree().process_frame
	_check(near == "order", "order the stone")
	_check(stone_left == D.stone_start and has.is_empty() and write_b.visible, "only 30 stones, no supplies yet; 글 쓰기 is on the screen")
	var m0 := money
	await _say("쌓다", "쌓아라")
	await _run_until(func(): return stall != "" and workers.all(func(w2): return w2.state == "idle"))
	_check(stall == "stone" and tower_n == D.stone_start and stone_left == 0, "they run out of stone after %d blocks" % tower_n)
	_check(money < m0 and told.has("tools"), "no 정과 망치: slow, and the wages run on (−%d냥)" % (m0 - money))
	await _shot("fortress_stalled")
	m0 = money
	await _write(["호조", "돌", "쉰 개", "보내 주십시오"])
	_check(money == m0 - D.request.reject_cost and carts.is_empty(), "a letter to 호조 (taxes) comes back: −30냥")
	await _write(["공조", "돌", "쉰 개", "보내 주세요"])
	_check(money == m0 - 60 and mad == 1 and carts.is_empty(), "-세요 to the state: sent back, officials annoyed")
	await _finger(write_b); await _finger(_choice("공조")); await get_tree().process_frame
	_check(order_row.get_child_count() >= 5 and _choice("정과 망치") != null, "the letter: five things you can ask for")
	await _shot("fortress_letter")
	await _finger(_choice("기와")); await get_tree().process_frame; await _finger(_choice("보내 주십시오"))
	while talk_p.visible: await _finger(next_b)
	_check(money == m0 - 120 and carts.size() == 1, "기와 (roof tiles) by mistake: they send what you wrote, −60냥")
	await _write(["공조", "돌", "쉰 개", "보내 주십시오"])
	_check(money == m0 - 220 and carts.size() == 2, "공조, 돌 쉰 개, 보내 주십시오: fifty stones on the way, −100냥")
	for k in 200: _process(1.0 / 30.0)
	yaw = 0.9; pitch = -0.3; dist = 26.0; player.position = SITE + Vector3(-2, 0, 10); _place_camera()
	await _shot("fortress_cart")
	await _run_until(func(): return carts.all(func(c): return c.back))
	_check(stall == "" and told.has("stone"), "the carts come in (the tiles, the stone) and the work goes on")
	await _run_until(func(): return stall == "scaffold" and workers.all(func(w2): return w2.state == "idle"))
	_check(stall == "scaffold" and tower_top == 1, "back to work, until head height: no 비계")
	m0 = money
	await _write(["공조", "비계", "", "보내 주십시오"])
	await _run_until(func(): return has.get("scaffold", false))
	_check(scaffold_vis != null and scaffold_vis.get_child_count() > 20, "the scaffolding goes up round the tower")
	await _run_until(func(): return workers.size() < 6)
	_check(workers.size() == 5 and money <= m0 - 80 - D.doctor, "heavy stone up high with no 거중기: a worker is hurt (doctor, and one fewer)")
	await _write(["공조", "거중기", "", "보내 주십시오"]); await _write(["공조", "정과 망치", "", "보내 주십시오"])
	await _run_until(func(): return carts.is_empty())
	_check(has.get("crane", false) and has.get("tools", false), "the crane and the tools arrive")
	await _run_until(func(): return tower_q.is_empty() and workers.all(func(w2): return w2.state == "idle"))
	yaw = -0.5; pitch = -0.35; dist = 24.0; player.position = SITE + Vector3(0, 0, 9); _place_camera()
	await _shot("fortress_supplies")
	await _walk_to(SITE + Vector3(-1, 0, 6))
	await _say("쌓다", "쌓아라")
	for k in 9000:
		_process(1.0 / 30.0)
		if stage == "raised": break
	_check(stage == "raised" and not cracked and tower_n == tower_total and tower_total > 100, "the tower goes up, straight (%d blocks)" % tower_n)
	yaw = -0.5; pitch = -0.35; dist = 22.0; player.position = SITE + Vector3(0, 0, 9); _place_camera()
	await _shot("fortress_tower")
	# a weak foundation: it cracks and leans as it rises, then comes down
	_begin_raise(w, 3); tower_order = []; tower_q = get_meta("blocks").duplicate()
	stone_left = 999   # (enough stone: this one is about the foundation)
	for w2 in workers: w2.state = "to_pile"; w2.wait = 0.0
	_check(stage == "raise" and tower_n == 0, "(again, on a bad foundation)")
	var saw_crack := false
	for k in 9000:
		_process(1.0 / 30.0)
		if cracked: saw_crack = true
		if talk_p.visible: talk_p.visible = false
		if stage != "raise": break
	_check(saw_crack and stage == "collapsed", "cracks and a lean, then it collapses at %d m" % (tower_top + 1))
	await get_tree().create_timer(2.6).timeout
	_check(fail_p.visible and fail_l.text.contains("무너졌다"), "the tower collapsed: reputation drops")
	await _shot("fortress_collapsed")
	fail_p.visible = false; fail_l.text = D.fail
	# running out of money
	# skipping, while developing: a fresh run, skipped all the way to a standing tower
	for k in workers: _drop_carry(k)
	stage = "king"; money = 5000; cells = {}; laid_n = 0; delivered = 0; picked_up = 0
	var steps := 0
	while stage != "raised" and steps < 30:
		await _finger(skip_b); steps += 1
	_check(stage == "raised" and tower_n == tower_total and tower_total > 50, "SKIP gets through every scene (%d taps)" % steps)
	await _walk_to(SITE + Vector3(-1, 0, 1))
	stage = "order"; money = 50; _set_goal()
	await get_tree().process_frame
	await _say("씻다", "씻어라")
	_check(stage == "failed" and fail_p.visible, "spend it all: the work stops, the King's displeased")
	await _shot("fortress_failed")
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)
