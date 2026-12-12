extends Node3D
## The King's council at 창덕궁, Hanyang (the user's design): you walk up the hall between the officials (civil on the east,
## military on the west), the King gives you the fortress at Suwon: why, what it must have, the money and rice (the Minister
## of Revenue), and the war (the general). All in Korean; tap a word for its meaning. Then you go to the site.
## Lines in spy/data/court.json. No faces: everyone wears a mask that marks their rank.

const Lines = preload("res://core/lines.gd")
const TalkBox = preload("res://gui/talk_box.gd")
const Plea = preload("res://missions/fortress/plea.gd")
const PleaView = preload("res://missions/fortress/plea_view.gd")
var D: Dictionary = Lines.data("court")
var P: Dictionary = Lines.data("plea")       # the plea's lines and words (from the user's doc; empty: placeholders)
var pleading := false                        # you rode in from the site to plead for money (plea.gd), not the first council
var plea_view: PleaView
var gloss := {}
const KING_AT := Vector3(0, 0, -9)
const STAND := Vector3(0, 0, -3.2)           # where you stop, before the dais
const KING := "왕 · the King"
var test := false
var went := ""                               # (tester) where the scene would go next
var mats := {}
var cam: Camera3D
var player: Node3D
var king: Node3D
var minister: Node3D
var general: Node3D
var court: Array = []                        # everyone standing in the rows
var box: TalkBox
var skip_b: Button
var menu_b: Button
var fade: ColorRect
var walking := true
var F_SONG: Font = load("res://fonts/SongMyung-Regular.ttf")


func _ready() -> void:
	test = "--courttest" in OS.get_cmdline_user_args()
	pleading = not Plea.trip.is_empty()
	gloss = D.gloss.duplicate(); gloss.merge(P.get("gloss", {}))
	_materials(); _hall(); _throne(); _people(); _hud()
	cam.position = player.position + Vector3(0.8, 2.6, 4.5); cam.look_at(KING_AT + Vector3(0, 2.4, 0))
	var t := create_tween()   # you walk up the hall
	var walk := 1.0 if test else 2.5 if pleading else 5.5
	t.tween_property(player, "position", STAND, walk)
	t.parallel().tween_property(cam, "position", STAND + Vector3(0.8, 2.6, 4.5), walk)
	t.tween_callback(_arrive)
	if test: _run_test()


func _mat(k: String, col: Color, rough := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = rough; mats[k] = m; return m


func _materials() -> void:
	_mat("floor", Color(0.32, 0.31, 0.3)); _mat("seam", Color(0.22, 0.21, 0.2)); _mat("red", Color(0.55, 0.13, 0.1)); _mat("green", Color(0.16, 0.38, 0.32))
	_mat("plaster", Color(0.86, 0.82, 0.72)); _mat("lattice", Color(0.45, 0.2, 0.12)); _mat("paper", Color(0.93, 0.88, 0.74)); _mat("gold", Color(0.85, 0.66, 0.28), 0.4)
	_mat("wood", Color(0.42, 0.26, 0.15)); _mat("navy", Color(0.1, 0.16, 0.36)); _mat("peak", Color(0.2, 0.5, 0.32)); _mat("sun", Color(0.85, 0.18, 0.12)); _mat("moon", Color(0.95, 0.95, 0.92))
	_mat("stone", Color(0.6, 0.58, 0.54)); _mat("skin", Color(0.86, 0.68, 0.52)); _mat("hat", Color(0.08, 0.08, 0.09)); _mat("lacquer", Color(0.05, 0.05, 0.07), 0.25)
	_mat("cord", Color(0.62, 0.14, 0.12)); _mat("robe", Color(0.2, 0.32, 0.6)); _mat("king_robe", Color(0.72, 0.1, 0.1)); _mat("civil", Color(0.62, 0.16, 0.14)); _mat("civil_hi", Color(0.2, 0.3, 0.55))
	_mat("military", Color(0.18, 0.22, 0.32)); _mat("armor", Color(0.5, 0.12, 0.1)); _mat("plume", Color(0.85, 0.7, 0.2)); _mat("ceiling", Color(0.18, 0.3, 0.27)); _mat("beam", Color(0.5, 0.14, 0.1))


func _box(parent: Node3D, size: Vector3, at: Vector3, mat: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = size; mi.mesh = b; mi.material_override = mats[mat]; mi.position = at; parent.add_child(mi); return mi


func _ball(parent: Node3D, r: float, at: Vector3, mat: String, squash := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var s := SphereMesh.new(); s.radius = r; s.height = r * 2; mi.mesh = s; mi.material_override = mats[mat]; mi.position = at; mi.scale = squash; parent.add_child(mi); return mi


func _cyl(parent: Node3D, r: float, h: float, at: Vector3, mat: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var c := CylinderMesh.new(); c.top_radius = r; c.bottom_radius = r; c.height = h; mi.mesh = c; mi.material_override = mats[mat]; mi.position = at; parent.add_child(mi); return mi


func _prism(parent: Node3D, size: Vector3, at: Vector3, mat: String) -> void:
	var mi := MeshInstance3D.new(); var pr := PrismMesh.new(); pr.size = size; mi.mesh = pr; mi.material_override = mats[mat]; mi.position = at; parent.add_child(mi)


func _hall() -> void:   # the council hall: a stone-tiled floor, red columns, lattice doors of paper, a painted ceiling
	var env := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.1, 0.08, 0.06)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.95, 0.85, 0.7); e.ambient_light_energy = 0.55; e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e; add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-35, 160, 0); sun.light_energy = 0.9; sun.shadow_enabled = true; add_child(sun)   # daylight through the doors
	for z in [-7.0, 0.0, 7.0]:
		var o := OmniLight3D.new(); o.position = Vector3(0, 5.5, z); o.omni_range = 12; o.light_energy = 0.8; o.light_color = Color(1, 0.9, 0.75); add_child(o)
	_box(self, Vector3(14, 0.2, 26), Vector3(0, -0.1, 0), "floor")
	for i in range(-6, 7): _box(self, Vector3(14, 0.012, 0.04), Vector3(0, 0.005, i * 2.0), "seam")
	for i in range(-3, 4): _box(self, Vector3(0.04, 0.012, 26), Vector3(i * 2.0, 0.006, 0), "seam")
	_box(self, Vector3(1.6, 0.03, 15), Vector3(0, 0.015, 2.5), "stone")   # the raised walk up the middle (어도)
	for side in [-1, 1]:
		for z in [-10.0, -6.0, -2.0, 2.0, 6.0, 10.0]: _cyl(self, 0.32, 7.0, Vector3(side * 5.2, 3.5, z), "red")
		_box(self, Vector3(0.2, 7, 26), Vector3(side * 7, 3.5, 0), "plaster")
		for z in [-8.0, -4.0, 0.0, 4.0, 8.0]:   # lattice doors on the side walls, light coming through the paper
			_box(self, Vector3(0.08, 3.6, 3.0), Vector3(side * 6.88, 2.2, z), "paper")
			for k in 5: _box(self, Vector3(0.1, 3.6, 0.06), Vector3(side * 6.84, 2.2, z - 1.2 + k * 0.6), "lattice")
			for k in 6: _box(self, Vector3(0.1, 0.06, 3.0), Vector3(side * 6.84, 0.6 + k * 0.64, z), "lattice")
	_box(self, Vector3(14, 7, 0.2), Vector3(0, 3.5, -12.6), "plaster")
	_box(self, Vector3(14.4, 0.3, 26.4), Vector3(0, 7.15, 0), "ceiling")
	for z in [-10.0, -6.0, -2.0, 2.0, 6.0, 10.0]: _box(self, Vector3(14, 0.4, 0.4), Vector3(0, 6.8, z), "beam")
	for x in [-5.2, 5.2]: _box(self, Vector3(0.4, 0.4, 26), Vector3(x, 6.8, 0), "beam")


func _throne() -> void:   # 어좌: the dais, the throne, the sun-moon-five-peaks screen behind, a gilded canopy above
	var c := Node3D.new(); c.position = KING_AT; add_child(c)
	_box(c, Vector3(5, 0.5, 4), Vector3(0, 0.25, -0.5), "wood"); _box(c, Vector3(5.2, 0.08, 4.2), Vector3(0, 0.52, -0.5), "red")
	for k in 3: _box(c, Vector3(1.6, 0.17, 0.4), Vector3(0, 0.08 + k * 0.17, 1.7 - k * 0.3), "stone")
	_box(c, Vector3(1.8, 0.35, 1.3), Vector3(0, 0.75, -1.0), "red"); _box(c, Vector3(2.0, 1.8, 0.25), Vector3(0, 1.6, -1.7), "red")
	_box(c, Vector3(2.0, 0.12, 0.35), Vector3(0, 2.55, -1.7), "gold")
	for s in [-1, 1]: _box(c, Vector3(0.2, 0.55, 1.3), Vector3(s * 0.95, 1.05, -1.0), "red")
	_box(c, Vector3(6.4, 3.8, 0.2), Vector3(0, 2.6, -2.6), "wood"); _box(c, Vector3(6.0, 3.4, 0.2), Vector3(0, 2.6, -2.5), "navy")
	for k in 5: _prism(c, Vector3(1.4, 1.2 + (k % 2) * 0.7 + (0.5 if k == 2 else 0.0), 0.1), Vector3(-2.4 + k * 1.2, 0.9 + (0.6 + (k % 2) * 0.35 + (0.25 if k == 2 else 0.0)), -2.38), "peak")
	_ball(c, 0.38, Vector3(-1.9, 3.6, -2.36), "sun", Vector3(1, 1, 0.2)); _ball(c, 0.32, Vector3(1.9, 3.6, -2.36), "moon", Vector3(1, 1, 0.2))
	_box(c, Vector3(4.6, 0.5, 3.0), Vector3(0, 5.6, -1.2), "gold"); _box(c, Vector3(4.2, 0.3, 2.6), Vector3(0, 5.25, -1.2), "red")   # 닫집
	for s in [-1, 1]: _cyl(c, 0.12, 5.0, Vector3(s * 2.1, 3.0, 0.2), "red")


func _person(robe: String, hat: String, mask: String) -> Node3D:   # body, head, hat, a mask that says who they are (no faces, ever)
	var p := Node3D.new()
	var b := MeshInstance3D.new(); var cap := CapsuleMesh.new(); cap.radius = 0.38; cap.height = 1.5; b.mesh = cap; b.material_override = mats[robe]; b.position = Vector3(0, 0.75, 0); p.add_child(b)
	_ball(p, 0.24, Vector3(0, 1.72, 0), "skin")
	match hat:
		"gat":   # your black gat
			_box(p, Vector3(0.9, 0.04, 0.9), Vector3(0, 1.9, 0), "hat"); _cyl(p, 0.18, 0.3, Vector3(0, 2.06, 0), "hat")
		"samo":   # an official's 사모: a black cap with two wings out at the back
			_cyl(p, 0.22, 0.3, Vector3(0, 1.95, 0), "hat")
			for s in [-1, 1]: _box(p, Vector3(0.36, 0.12, 0.03), Vector3(s * 0.32, 2.0, -0.16), "hat")
		"jeollip":   # a commander's 전립: a wide felt hat with a gold plume
			_box(p, Vector3(0.95, 0.05, 0.95), Vector3(0, 1.9, 0), "hat"); _cyl(p, 0.2, 0.28, Vector3(0, 2.05, 0), "hat"); _ball(p, 0.1, Vector3(0, 2.28, 0), "plume", Vector3(1, 1.6, 1))
		"crown":   # the King's 익선관
			_cyl(p, 0.24, 0.32, Vector3(0, 1.95, 0), "hat")
			for s in [-1, 1]: _box(p, Vector3(0.18, 0.26, 0.04), Vector3(s * 0.14, 2.18, -0.14), "hat")
	var rim: String = {"lacquer": "gold", "gold": "red", "armor": "hat"}.get(mask, "gold")
	_ball(p, 0.25, Vector3(0, 1.7, 0.2), rim, Vector3(0.96, 1.12, 0.3))
	_ball(p, 0.25, Vector3(0, 1.7, 0.225), mask, Vector3(0.88, 1.04, 0.3))
	var cord := _cyl(p, 0.255, 0.035, Vector3(0, 1.78, 0), "cord")
	return p


func _people() -> void:
	king = _person("king_robe", "crown", "gold"); king.position = KING_AT + Vector3(0, 0.6, -1.0); add_child(king)
	for k in 4:   # civil officials on the east (+x), military on the west, facing the aisle; the first of each speaks
		var c := _person("civil" if k > 0 else "civil_hi", "samo", "lacquer"); c.position = Vector3(3.1, 0, -5.5 + k * 3.0); c.rotation.y = -PI / 2; add_child(c); court.append(c)
		var m := _person("military", "jeollip", "armor"); m.position = Vector3(-3.1, 0, -5.5 + k * 3.0); m.rotation.y = PI / 2; add_child(m); court.append(m)
		_box(m, Vector3(0.82, 0.7, 0.5), Vector3(0, 1.05, 0), "armor")   # (a red armour vest)
		if k == 0: minister = c; general = m
	player = _person("robe", "gat", "lacquer"); player.position = Vector3(0, 0, 10); player.rotation.y = PI; add_child(player)


func _hud() -> void:
	var layer := CanvasLayer.new(); add_child(layer)
	var cl := Control.new(); cl.set_anchors_preset(Control.PRESET_FULL_RECT); cl.mouse_filter = Control.MOUSE_FILTER_IGNORE; layer.add_child(cl)
	var title := PanelContainer.new(); var ts := StyleBoxTexture.new(); ts.texture = load("res://ui/tag.png")
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: ts.set_texture_margin(side, 10)
	ts.content_margin_left = 16; ts.content_margin_right = 16; ts.content_margin_top = 4; ts.content_margin_bottom = 4
	title.add_theme_stylebox_override("panel", ts); title.position = Vector2(20, 14); title.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(title)
	var tl := Label.new(); tl.text = "창덕궁 · the King's council, Hanyang"; tl.add_theme_font_size_override("font_size", 20); tl.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); title.add_child(tl)
	box = TalkBox.new(); cl.add_child(box); box.line_shown.connect(_look_at_speaker)
	menu_b = box.button(cl, "MENU", 22, Vector2(116, 52)); menu_b.pressed.connect(func(): Plea.trip = {}; _go("res://gui/menu.tscn"))
	plea_view = PleaView.new(); cl.add_child(plea_view); plea_view.setup(box.button)
	plea_view.pleaded.connect(_on_plea); plea_view.leave.connect(_back)
	skip_b = box.button(cl, "SKIP", 22, Vector2(116, 52)); skip_b.pressed.connect(_skip)
	box.chevron(skip_b, "chev2.png", Vector2(22, 16))
	fade = ColorRect.new(); fade.color = Color(0, 0, 0, 0); fade.set_anchors_preset(Control.PRESET_FULL_RECT); fade.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(fade)
	cam = Camera3D.new(); cam.fov = 50; add_child(cam)
	get_viewport().size_changed.connect(_layout); _layout()


func _layout() -> void:
	var r := get_viewport().get_visible_rect().size
	menu_b.position = Vector2(r.x - 130, 10); skip_b.position = Vector2(r.x - 130, 72)
	plea_view.layout(r)


func _arrive() -> void:   # you stop before the dais and bow; the King speaks
	walking = false
	var t := create_tween(); t.tween_property(player, "rotation:x", -0.35, 0.4); t.tween_property(player, "rotation:x", 0.0, 0.4)
	if pleading: box.say([{"who": KING, "ko": _pl("asks")}], "", gloss, plea_view.open)   # (he asks why you've come)
	else: box.say(D.lines, D.reply, D.gloss, _leave)


func _pl(key: String) -> String:   # one of the King's plea lines; not written yet: a placeholder
	var ko: String = P.get("lines", {}).get(key, "")
	return ko if ko != "" else "[ line to come ]"


func _has(text: String, key: String) -> bool:   # the plea has one of the doc's words for this (a reason; addressing him properly)
	return P.get("words", {}).get(key, []).any(func(w): return text.contains(String(w)))


func _on_plea(text: String) -> void:   # the King weighs it and answers
	var v := Plea.judge(Plea.trip, Plea.amount(text), _has(text, "reason"), _has(text, "polite"), P.get("words", {}))
	Plea.back = v
	plea_view.decided(Plea.english(v, Plea.trip))
	box.say([{"who": KING, "ko": _pl(v.verdict)}], "", gloss, Callable())


func _back() -> void:   # you bow out and ride back to Suwon (pleaded or not)
	Plea.trip = {}
	plea_view.visible = false
	_leave()


func _look_at_speaker(who: String) -> void:   # the camera turns to whoever's speaking, over your shoulder
	var head: Vector3; var from: Vector3
	if who.begins_with("호조판서"): head = minister.position + Vector3(0, 1.7, 0); from = STAND + Vector3(0.7, 1.95, 1.9)   # (behind you, on his side: your hat stays out of the way)
	elif who.begins_with("장군"): head = general.position + Vector3(0, 1.7, 0); from = STAND + Vector3(-0.7, 1.95, 1.9)
	else: head = king.position + Vector3(0, 1.8, 0); from = STAND + Vector3(0.9, 2.4, 3.2)
	var t := create_tween(); t.set_trans(Tween.TRANS_SINE)
	var q0 := cam.global_transform; var q1 := Transform3D(Basis.IDENTITY, from).looking_at(head, Vector3.UP)
	t.tween_method(func(f: float): cam.global_transform = q0.interpolate_with(q1, f), 0.0, 1.0, 0.05 if test else 0.8)


func _leave() -> void:   # you bow out; to the site
	var t := create_tween(); t.tween_property(fade, "color:a", 1.0, 0.05 if test else 1.2); t.tween_callback(func(): _go("res://missions/fortress/hwaseong.tscn"))


func _go(scene: String) -> void:
	if test: went = scene; return
	get_tree().change_scene_to_file(scene)


func _skip() -> void:   # (while developing) past the meeting
	if box.visible: box.skip()
	elif pleading: _back()
	else: _go("res://missions/fortress/hwaseong.tscn")


func _plea_test() -> void:   # riding in from the site to plead: the King asks, you plead in Korean, he decides, back to Suwon
	box.skip(); went = ""
	Plea.trip = {"money": 10000, "left": 400000, "spent": 300000, "wasted": 0, "budget": 520000, "since": 1.0e9, "anger": 0, "pleas": 0}
	pleading = true; _arrive(); await get_tree().process_frame
	_check(box.visible and box.who_l.text == "왕", "the King asks why you've come (a placeholder until the user writes it): " + box.ko_text)
	while box.visible: await _finger(box.next_b)
	_check(plea_view.visible and plea_view.pen.has_focus(), "then the paper to plead on, ready to type")
	plea_view.pen.text = "전하, 성벽을 쌓을 돈이 모자랍니다. 돈 십만 냥을 주십시오."
	await get_tree().process_frame; await _shot("court_plea")
	await _finger(plea_view.plead_b)
	_check(int(Plea.back.get("granted", 0)) == 100000 and plea_view.said_l.visible and plea_view.said_l.text.contains("100,000"), "he grants it, and says so in English too: " + plea_view.said_l.text)
	while box.visible: await _finger(box.next_b)
	await _finger(plea_view.leave_b); await get_tree().create_timer(0.3).timeout
	_check(went == "res://missions/fortress/hwaseong.tscn" and Plea.trip.is_empty() and not Plea.back.is_empty(), "back to Suwon, with his verdict")
	Plea.back = {}


# ---------------------------------------------------------------- tester (python tools/spy.py test court)

var _fails := 0
func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: _fails += 1


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://").path_join("../build/spy"); DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(nm + ".png"))


func _finger(b: Control) -> void:
	var at := b.get_global_rect().get_center()
	for down in [true, false]:
		var t := InputEventScreenTouch.new(); t.index = 0; t.position = at; t.pressed = down; Input.parse_input_event(t)
		await get_tree().create_timer(0.08).timeout
	await get_tree().process_frame


func _run_test() -> void:
	get_window().position = Vector2i(-3000, 60)
	print("== court")
	_check(court.size() == 8 and king != null, "the hall: the King on his throne, four civil officials and four military down the sides")
	await get_tree().create_timer(0.3).timeout
	await _shot("court_walk")
	await get_tree().create_timer(1.2).timeout
	_check(not walking and player.position.distance_to(STAND) < 0.1, "you walk up the hall to the dais")
	_check(box.visible and box.who_l.text == "왕" and box.ko_text.begins_with("그대가"), "the King speaks first: " + box.ko_text)
	await get_tree().create_timer(0.2).timeout
	await _finger(box.word_button(0))
	_check(box.card.visible and box.card_l.text == "you (said to a subject)", "tap a word: its meaning on a card")
	await _shot("court_king")
	await _finger(box.word_button(0))
	var heard: Array = []; var whos := {}; var untapped := 0
	while box.next_b.is_visible_in_tree():
		heard.append(box.ko_text); whos[box.who_l.text] = true
		for w in box.ko_text.split(" ", false):
			if not D.gloss.has(box.key_of(w)): untapped += 1
		if box.who_l.text == "호조판서" and not whos.has("_m"): whos["_m"] = true; await get_tree().create_timer(0.2).timeout; await _shot("court_minister")
		if box.who_l.text == "장군" and not whos.has("_g"): whos["_g"] = true; await get_tree().create_timer(0.2).timeout; await _shot("court_general")
		await _finger(box.next_b)
	var all := " ".join(heard)
	_check(whos.has("왕") and whos.has("호조판서") and whos.has("장군"), "the King, the Minister of Revenue and the general all speak")
	_check(all.contains("동서남북") and all.contains("장터") and all.contains("수문") and all.contains("오십이만") and all.contains("적군"), "the deal: four gates, a market, floodgates, 520,000냥 (less than it all costs: you'll plead for more), an enemy army")
	_check(untapped == 0, "every word has a meaning to tap")
	_check(box.reply_b.is_visible_in_tree() and box.reply_b.text.contains("분부대로"), "your reply: 분부대로 하겠습니다, 전하")
	await _shot("court_reply")
	await _finger(box.reply_b)
	await get_tree().create_timer(0.3).timeout
	_check(went == "res://missions/fortress/hwaseong.tscn", "then off to the site at Suwon")
	var size0 := get_window().size
	get_window().size = Vector2i(2000, 932); await get_tree().process_frame; await get_tree().process_frame
	box.say([D.lines[0]], "", D.gloss, Callable()); await get_tree().process_frame
	var r := get_viewport().get_visible_rect().size
	_check(absf(box.frame.position.x + box.frame.size.x - (r.x - 10)) < 1 and skip_b.position.x + skip_b.size.x <= r.x, "on the phone's wide screen the box spans the width")
	await _shot("court_wide")
	get_window().size = size0; await get_tree().process_frame; await get_tree().process_frame   # (a finger's touch is in window pixels: back to where they match the screen's)
	await _plea_test()
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)
