extends Control
const Lines = preload("res://lines.gd")   # the Korean comes from spy/data/intercept.json
## Endings game: Intercept (엿보기). Two scenes per phone.
## 1. Their office at night: you're holding their phone in a gloved hand. Tap a text to jot it in your notebook
##    (it takes a moment; one at a time). Hold still and the screen dims. The lift is coming up: put the phone back on
##    its charger before the door opens, or you're caught and that phone counts for nothing.
## 2. The safehouse: tonight's line on the cork board, a NOW pin in the middle and nothing else to go on. Pin what you
##    jotted (tap a word for what it means: verbs in dictionary form, never the ending): before NOW, at NOW, or after;
##    linked texts in order. Your handler asks two questions first, then the reveal, endings lit up.
## The look: the office board and the pinboard on the minigame concepts canvas.

const W := 1280.0
const H := 720.0
const PER_PHONE := 6
const QUESTIONS := 2
const BOARD := Rect2(36, 26, 836, 448)
const CARD := Vector2(188, 74)
const LINE_Y := 118.0              # the red line, across the board
const NOW_X := 454.0               # the NOW pin
const NOW_BAND := 50.0             # this close to NOW counts as now
const LANES := [162.0, 258.0, 354.0]   # where cards hang below the line
const PAPER := Color(0.93, 0.9, 0.84)
const INK := Color(0.11, 0.1, 0.09)
const PEN_RED := Color(0.7, 0.14, 0.12)
const GOLD := Color(1.0, 0.81, 0.29)
const GREEN := Color(0.3, 0.75, 0.35)
const LIFT_FROM := 30              # the floor the lift starts at; their office is on the top floor
const LIFT_TO := 42
const LIFT_TIME := 40.0            # seconds for the lift to come up
const DOOR_GRACE := 4.0            # it's arrived: this long until the door opens
const JOT_TIME := 1.8              # writing one text down
const DIM_AFTER := 3.5             # hold still this long and the screen starts to dim…
const DARK_AFTER := 6.0            # …and by now it's dark (a tap wakes it)
const PHONE_AT := Vector2(190, 120)   # the phone in your hand (it's tilted a little)
const CHARGER := Rect2(830, 530, 140, 120)
var D: Dictionary
var phones: Array = []             # this game's phones, each with its drawn texts
var p_at := 0                      # which phone
var texts: Array = []              # this phone's texts: {m (from the data), x (where it's pinned on the line, or -1), card, bubble, ok, why}
var sel := -1                      # the text in your hand
var stage_at := "place"            # grab (the office) · caught · place · ask · seen
var grab: Array = []               # in the office: this phone's texts {m, jot (written down), bubble}
var jotting := -1                  # the text being written down
var jot_t := 0.0
var idle := 0.0                    # since you last touched the phone (it dims)
var lift_t := 0.0
var door_t := -1.0                 # the lift's here: until the door opens
var back_on := false               # the phone's back on its charger
var missed := 0                    # texts you never wrote down
var hand_out: Array = []           # the glove (art/hand.json), in the phone's own coordinates
var hand_creases: Array = []
var knit: ImageTexture
var qs: Array = []                 # the handler's questions: {t (the text), opts, got (-1 until answered)}
var q_at := 0
var right := 0
var total := 0
var test := false
var clock := 0.0
var cork: ImageTexture
var grain: ImageTexture
# screen
var stage: Control
var play_box: Control
var board_btn: Button              # the whole board: tap where the text goes
var cards_box: Control             # the pinned cards, and the threads they hang from
var bubbles: VBoxContainer         # the texts on the phone
var phone_who: Label
var banner: Label
var banner_sb: StyleBoxFlat
var look_l: Label                  # the sticky note: what the last word you tapped means
var send_btn: Button
var next_btn: Button
var result_l: RichTextLabel
var q_box: VBoxContainer           # the handler's question and its answers
var q_l: Label
var q_grid: GridContainer
var title_l: Label
var end_box: Control
var end_l: Label
var office_box: Control            # scene 1
var office_bg: Control
var o_phone: Control
var o_bubbles: VBoxContainer
var o_dim: ColorRect
var o_banner: Label
var o_banner_sb: StyleBoxFlat
var o_title: Label
var o_next: Button
var o_caught: Label
var city: Array = []               # the skyline's towers and lit windows (made once)


func _ready() -> void:
	test = "--intercepttest" in OS.get_cmdline_user_args()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	D = Lines.data("intercept")
	_make_textures()
	var bg := Control.new(); bg.set_anchors_preset(Control.PRESET_FULL_RECT); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bg.draw.connect(_draw_room.bind(bg)); add_child(bg)
	stage = Control.new(); stage.size = Vector2(W, H); stage.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(stage)
	var desk := Control.new(); desk.size = Vector2(W, H); desk.mouse_filter = Control.MOUSE_FILTER_IGNORE; desk.draw.connect(_draw_desk.bind(desk)); stage.add_child(desk)
	play_box = Control.new(); play_box.size = Vector2(W, H); play_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; stage.add_child(play_box)
	_build_board(); _build_desk(); _build_phone()
	_build_office()
	end_box = _build_end()
	var shade := Control.new(); shade.size = Vector2(W, H); shade.mouse_filter = Control.MOUSE_FILTER_IGNORE; shade.draw.connect(_draw_shade.bind(shade)); stage.add_child(shade)
	_start()
	if test: _run_test()


func _process(dt: float) -> void:
	clock += dt
	var vp := get_viewport_rect().size
	stage.position = Vector2(vp.x / 2 - W / 2, vp.y / 2 - H / 2)
	board_btn.queue_redraw()
	if stage_at == "grab": _grab_tick(dt)


# ---------------------------------------------------------------- building it

func _label(s: String, size: int, col: Color) -> Label:
	var l := Label.new(); l.text = s; l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", col); l.mouse_filter = Control.MOUSE_FILTER_IGNORE; return l


func _box(col: Color, edge: Color, radius: int, border := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new(); s.bg_color = col; s.border_color = edge; s.set_border_width_all(border); s.set_corner_radius_all(radius); return s


func _paint(b: Button, col: Color) -> void:   # the same colour whatever the button's doing: no flicker
	for s in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]: b.add_theme_color_override(s, col)


func _flat(b: Button) -> void:
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]: b.add_theme_stylebox_override(st, StyleBoxEmpty.new())


func _make_textures() -> void:   # cork: brown flecks and pits; grain: film speckle over everything
	var rng := RandomNumberGenerator.new(); rng.seed = 31
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	for y in 256:
		for x in 256:
			var k := rng.randf()
			var c := Color(0.17, 0.12, 0.085)
			if k > 0.86: c = Color(0.27, 0.19, 0.12)
			elif k > 0.7: c = Color(0.21, 0.15, 0.1)
			elif k < 0.08: c = Color(0.08, 0.055, 0.04)
			img.set_pixel(x, y, c)
	cork = ImageTexture.create_from_image(img)
	var g := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128: g.set_pixel(x, y, Color(1, 0.94, 0.82, rng.randf() * 0.5) if rng.randf() > 0.5 else Color(0, 0, 0, rng.randf() * 0.6))
	grain = ImageTexture.create_from_image(g)


func _build_board() -> void:
	var board := Control.new(); board.position = BOARD.position; board.size = BOARD.size; board.mouse_filter = Control.MOUSE_FILTER_IGNORE; board.draw.connect(_draw_board.bind(board)); play_box.add_child(board)
	board_btn = Button.new(); board_btn.position = BOARD.position + Vector2(14, 14); board_btn.size = BOARD.size - Vector2(28, 28); _flat(board_btn)
	board_btn.pressed.connect(func(): _drop_at(board_btn.get_local_mouse_position().x + board_btn.position.x)); board_btn.draw.connect(_draw_hold.bind(board_btn)); play_box.add_child(board_btn)
	cards_box = Control.new(); cards_box.size = Vector2(W, H); cards_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; cards_box.draw.connect(_draw_threads.bind(cards_box)); play_box.add_child(cards_box)


func _build_desk() -> void:
	title_l = _label("", 14, Color(0.56, 0.5, 0.45)); title_l.position = Vector2(132, 486); play_box.add_child(title_l)
	banner = _label("", 24, Color(0.1, 0.08, 0.05)); banner.position = Vector2(40, 512); banner.size = Vector2(560, 50); banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner_sb = _box(GOLD, GOLD, 4); banner_sb.content_margin_left = 16; banner_sb.shadow_color = Color(0, 0, 0, 0.5); banner_sb.shadow_size = 8; banner_sb.shadow_offset = Vector2(0, 4)
	banner.add_theme_stylebox_override("normal", banner_sb); play_box.add_child(banner)
	look_l = _label("", 14, Color(0.17, 0.14, 0.09)); look_l.position = Vector2(620, 496); look_l.size = Vector2(250, 0); look_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; look_l.rotation = deg_to_rad(2)
	var ls := _box(Color(0.91, 0.85, 0.54), Color(0.91, 0.85, 0.54), 2); ls.content_margin_left = 10; ls.content_margin_right = 10; ls.content_margin_top = 8; ls.content_margin_bottom = 8; ls.shadow_color = Color(0, 0, 0, 0.5); ls.shadow_size = 6; ls.shadow_offset = Vector2(0, 4)
	look_l.add_theme_stylebox_override("normal", ls); play_box.add_child(look_l)
	result_l = RichTextLabel.new(); result_l.bbcode_enabled = true; result_l.fit_content = true; result_l.scroll_active = false; result_l.position = Vector2(40, 572); result_l.size = Vector2(570, 120)
	result_l.add_theme_font_size_override("normal_font_size", 18); result_l.add_theme_color_override("default_color", Color(0.85, 0.8, 0.72)); result_l.mouse_filter = Control.MOUSE_FILTER_IGNORE; play_box.add_child(result_l)
	q_box = VBoxContainer.new(); q_box.position = Vector2(40, 572); q_box.size = Vector2(570, 120); q_box.add_theme_constant_override("separation", 6); play_box.add_child(q_box)
	q_l = _label("", 18, Color(0.95, 0.9, 0.8)); q_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; q_l.custom_minimum_size = Vector2(570, 0); q_box.add_child(q_l)
	q_grid = GridContainer.new(); q_grid.columns = 2; q_grid.add_theme_constant_override("h_separation", 8); q_grid.add_theme_constant_override("v_separation", 6); q_box.add_child(q_grid)
	send_btn = _desk_button("SEND TO HANDLER  ▸", Vector2(624, 652)); send_btn.pressed.connect(_send); play_box.add_child(send_btn)
	next_btn = _desk_button("NEXT PHONE  ▸", Vector2(624, 652)); next_btn.pressed.connect(_next); play_box.add_child(next_btn)
	var back := Button.new(); back.text = "MENU"; back.add_theme_font_size_override("font_size", 16); back.position = Vector2(40, 480); back.size = Vector2(80, 28); back.add_theme_font_size_override("font_size", 13)
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://menu.tscn")); play_box.add_child(back)


func _desk_button(s: String, at: Vector2) -> Button:
	var b := Button.new(); b.text = s; b.add_theme_font_size_override("font_size", 22); b.position = at; b.size = Vector2(240, 54)
	for st in ["normal", "hover", "focus"]:
		var sb := _box(Color(0.94, 0.9, 0.82), Color(0.94, 0.9, 0.82), 3); sb.shadow_color = Color(0, 0, 0, 0.6); sb.shadow_size = 10; sb.shadow_offset = Vector2(0, 6); b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("pressed", _box(Color(0.85, 0.8, 0.7), Color(0.85, 0.8, 0.7), 3))
	b.add_theme_stylebox_override("disabled", _box(Color(0.3, 0.27, 0.23), Color(0.3, 0.27, 0.23), 3)); _paint(b, INK); b.add_theme_color_override("font_disabled_color", Color(0.55, 0.5, 0.44))
	return b


func _build_phone() -> void:   # your notebook, open on the desk: what you jotted in their office
	var ph := Panel.new(); ph.position = Vector2(892, 34); ph.size = Vector2(352, 666); ph.mouse_filter = Control.MOUSE_FILTER_IGNORE; ph.rotation = deg_to_rad(1.5)
	var ps := _box(Color(0.91, 0.88, 0.8), Color(0.75, 0.7, 0.6), 3, 1); ps.shadow_color = Color(0, 0, 0, 0.7); ps.shadow_size = 22; ps.shadow_offset = Vector2(6, 12); ph.add_theme_stylebox_override("panel", ps); play_box.add_child(ph)
	var lines := Control.new(); lines.size = ph.size; lines.mouse_filter = Control.MOUSE_FILTER_IGNORE; lines.draw.connect(_draw_notes.bind(lines)); ph.add_child(lines)
	phone_who = _label("", 20, Color(0.12, 0.17, 0.33)); phone_who.position = Vector2(46, 26); phone_who.size = Vector2(290, 30); ph.add_child(phone_who)
	var sub := _label("YOUR NOTES", 12, Color(0.55, 0.5, 0.42)); sub.position = Vector2(46, 8); ph.add_child(sub)
	bubbles = VBoxContainer.new(); bubbles.position = Vector2(40, 74); bubbles.size = Vector2(296, 560); bubbles.add_theme_constant_override("separation", 10); ph.add_child(bubbles)


func _build_end() -> Control:
	var e := Panel.new(); e.position = Vector2(300, 150); e.size = Vector2(680, 400)
	var es := _box(PAPER, PAPER, 3); es.shadow_color = Color(0, 0, 0, 0.7); es.shadow_size = 30; e.add_theme_stylebox_override("panel", es); stage.add_child(e)
	var v := VBoxContainer.new(); v.position = Vector2(50, 40); v.size = Vector2(580, 320); v.add_theme_constant_override("separation", 22); e.add_child(v)
	v.add_child(_label("REPORT TO HANDLER", 16, PEN_RED))
	end_l = _label("", 30, INK); end_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; end_l.custom_minimum_size = Vector2(580, 0); v.add_child(end_l)
	for b in [["AGAIN", _start], ["BACK TO THE MENU", func(): get_tree().change_scene_to_file("res://menu.tscn")]]:
		var eb := _desk_button(b[0], Vector2.ZERO); eb.custom_minimum_size = Vector2(360, 66); eb.pressed.connect(b[1]); v.add_child(eb)
	e.visible = false
	return e


# ---------------------------------------------------------------- the game

func _kind(t: Dictionary) -> Array:   # [label, before/now/later, ending, meaning]
	return D.kinds[t.m.kind]


func _start() -> void:   # two phones; 6 texts each: two or more before NOW and after, at most one now, and a linked pair
	phones = []
	for src in D.phones:
		var msgs: Array = src.msgs
		var by_id := {}
		for m in msgs: by_id[m.id] = m
		var got: Array = []
		var pairs := msgs.filter(func(m): return m.has("after"))
		var pr: Dictionary = pairs[randi() % pairs.size()]
		got.append(by_id[pr.after[0]]); got.append(pr)
		var pool := msgs.filter(func(m): return not m in got); pool.shuffle()
		var side := func(m): return D.kinds[m.kind][1]
		for want in ["before", "before", "later", "later"]:   # make sure of two each side
			if got.filter(func(m): return side.call(m) == want).size() >= (2 if true else 0): continue
			for m in pool:
				if side.call(m) == want: got.append(m); pool.erase(m); break
		for m in pool:   # then fill up, with at most one 'now'
			if got.size() >= PER_PHONE: break
			if side.call(m) == "now" and got.any(func(g): return side.call(g) == "now"): continue
			got.append(m)
		got.shuffle()
		phones.append({"who": src.who, "they": src.they, "to": src.to, "msgs": got})
	p_at = 0; right = 0; total = 0
	end_box.visible = false
	_phone()


func _phone() -> void:   # their office: their phone in your hand, the lift on its way up
	var ph: Dictionary = phones[p_at]
	o_title.text = "엿보기 // INTERCEPT · %s's phone · %d / %d" % [ph.who.split(" · ")[0], p_at + 1, phones.size()]
	for x in o_bubbles.get_children(): o_bubbles.remove_child(x); x.queue_free()
	grab = []
	for m in ph.msgs:
		var g := {"m": m, "jot": false, "bubble": null}
		grab.append(g)
		g.bubble = _o_bubble(grab.size() - 1); o_bubbles.add_child(g.bubble)
	(o_phone.get_meta("who") as Label).text = ph.to
	jotting = -1; jot_t = 0.0; idle = 0.0; lift_t = 0.0; door_t = -1.0; back_on = false
	o_phone.visible = true; o_caught.visible = false; o_next.visible = false
	stage_at = "grab"
	office_box.visible = true; play_box.visible = false; end_box.visible = false
	_o_refresh()


func _to_board() -> void:   # back at the safehouse: pin what you wrote down
	var ph: Dictionary = phones[p_at]
	office_box.visible = false; play_box.visible = true
	phone_who.text = ph.who.split(" · ")[0] + " → " + ph.to
	title_l.text = "엿보기 // INTERCEPT · PHONE %d / %d · %s" % [p_at + 1, phones.size(), ph.who]
	for x in bubbles.get_children(): bubbles.remove_child(x); x.queue_free()
	for x in cards_box.get_children(): cards_box.remove_child(x); x.queue_free()
	texts = []
	for g in grab:
		if not g.jot: continue
		var t := {"m": g.m, "x": -1.0, "card": null, "bubble": null, "ok": false, "why": ""}
		texts.append(t)
		t.bubble = _bubble(texts.size() - 1)
		bubbles.add_child(t.bubble)
	missed = grab.size() - texts.size()
	sel = -1; stage_at = "place"; qs = []; q_at = 0
	if texts.is_empty():   # nothing written down: nothing to pin
		look_l.text = ""; result_l.text = "[b]Your notebook's empty.[/b] Nothing to go on from this phone."; q_box.visible = false
		total += PER_PHONE + QUESTIONS
		stage_at = "seen"; send_btn.visible = false; next_btn.visible = true
		next_btn.text = "NEXT PHONE  ▸" if p_at < phones.size() - 1 else "REPORT  ▸"
		_refresh(); return
	look_l.text = "Tap any word for what it means."
	result_l.text = ""; q_box.visible = false
	send_btn.visible = true; next_btn.visible = false
	_refresh()


func _bubble(i: int) -> Control:   # one sent text: its words are buttons (tap: pick up this text, and see what the word means)
	var m: Dictionary = texts[i].m
	var row := HBoxContainer.new()
	var pc := PanelContainer.new(); row.add_child(pc)
	var flow := HFlowContainer.new(); flow.add_theme_constant_override("h_separation", 4); pc.add_child(flow)
	var f := get_theme_default_font(); var need := 0.0
	for w in m.words: need += f.get_string_size(w[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x + 12.0
	flow.custom_minimum_size = Vector2(minf(need, 280.0), 0)
	for w in m.words:
		var b := Button.new(); b.text = w[0]; b.add_theme_font_size_override("font_size", 21); _flat(b); _paint(b, Color(0.12, 0.17, 0.33))
		b.pressed.connect(_pick.bind(i, w)); flow.add_child(b)
	return row


func _pick(i: int, w: Array) -> void:   # a text in your hand, and what that word means
	look_l.text = "%s\n= %s" % [w[0], w[1]]
	if stage_at != "place": return
	sel = i
	_refresh()


func _drop_at(x: float) -> void:   # pin the text in your hand here on the line (or move it here)
	if stage_at != "place" or sel < 0: return
	texts[sel].x = clampf(x, BOARD.position.x + 30, BOARD.end.x - 30)
	sel = -1
	_layout_cards(); _refresh()


func _layout_cards() -> void:   # each card hangs below its spot on the line, in the first lane where it doesn't cover another
	var placed := []
	var order := range(texts.size()); order.sort_custom(func(a, b): return texts[a].x < texts[b].x)
	for i in order:
		var t: Dictionary = texts[i]
		if t.x < 0: continue
		if t.card == null:
			t.card = _card(i); cards_box.add_child(t.card)
		var want := clampf(t.x - CARD.x / 2, BOARD.position.x + 16, BOARD.end.x - 16 - CARD.x)
		var best := Vector2(want, 0); var best_d := INF
		for k in LANES.size():   # the free spot nearest its pin: straight below if it can, else slid along (a top lane wins ties)
			for step in range(0, 80):
				var found := false
				for sgn in [1.0, -1.0]:
					var x: float = want + sgn * step * 10.0
					if x < BOARD.position.x + 16 or x > BOARD.end.x - 16 - CARD.x: continue
					if placed.any(func(r): return r.y == k and absf(r.x - x) < CARD.x + 8): continue
					var dd: float = absf(x - want) + k * 40.0
					if dd < best_d: best_d = dd; best = Vector2(x, k)
					found = true
				if found: break
		placed.append(best)
		t.card.position = Vector2(best.x, LANES[int(best.y)])
		t.card.rotation = deg_to_rad([-2.0, 1.5, 2.5, -1.0, 1.0, -2.5][i % 6])
	cards_box.queue_redraw()


func _card(i: int) -> Control:   # an index card with the text on it, hanging from the line (tap it to move it)
	var t: Dictionary = texts[i]
	var b := Button.new(); b.size = CARD; b.custom_minimum_size = CARD
	b.pressed.connect(func(): if stage_at == "place": sel = i; _refresh())
	var tx := RichTextLabel.new(); tx.bbcode_enabled = true; tx.scroll_active = false; tx.position = Vector2(10, 14); tx.size = CARD - Vector2(20, 18); tx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tx.add_theme_font_size_override("normal_font_size", 18); tx.add_theme_color_override("default_color", INK); tx.text = _said(t.m); b.add_child(tx); b.set_meta("text", tx)
	var pin := Control.new(); pin.position = Vector2(CARD.x / 2, 0); pin.mouse_filter = Control.MOUSE_FILTER_IGNORE; pin.draw.connect(_draw_pin.bind(pin, i)); b.add_child(pin)
	return b


func _said(m: Dictionary, lit := false) -> String:   # the text; afterwards, its ending lit up
	var s := " ".join(m.words.map(func(w): return w[0]))
	if not lit: return s
	var bare := s.trim_suffix(".")
	var at := bare.rfind(m.mark)
	if at < 0: return s
	return "%s[color=#b3241f][u]%s[/u][/color]%s" % [bare.substr(0, at), m.mark, s.substr(at + m.mark.length())]


func _side(x: float) -> String:
	if absf(x - NOW_X) <= NOW_BAND: return "now"
	return "before" if x < NOW_X else "later"


func _refresh() -> void:   # the bubbles, the cards, the banner, the buttons: what to do now
	for i in texts.size():
		var t: Dictionary = texts[i]
		var pc: PanelContainer = t.bubble.get_child(0)
		var placed: bool = t.x >= 0
		var sb := _box(Color(1.0, 0.85, 0.35, 0.45) if i == sel else Color(0, 0, 0, 0), Color(0.75, 0.55, 0.1), 3, 2 if i == sel else 0)
		sb.content_margin_left = 6; sb.content_margin_right = 6; sb.content_margin_top = 2; sb.content_margin_bottom = 2
		pc.add_theme_stylebox_override("panel", sb)
		t.bubble.modulate.a = 0.35 if placed and i != sel else 1.0
		if t.card:
			var cs := _box(PAPER, GOLD, 1, 4 if i == sel else 0); cs.shadow_color = Color(0, 0, 0, 0.55); cs.shadow_size = 8; cs.shadow_offset = Vector2(2, 6)
			for st in ["normal", "hover", "pressed", "focus", "disabled"]: t.card.add_theme_stylebox_override(st, cs)
			for c in t.card.get_children(): c.queue_redraw()
	var left := texts.filter(func(t): return t.x < 0).size()
	send_btn.disabled = left > 0 or stage_at != "place"
	var s := ""; var col := GOLD
	if stage_at == "seen":
		s = "%d of %d right  ·  NEXT PHONE  →" % [_got_here(), PER_PHONE + QUESTIONS]; col = Color(0.55, 0.85, 0.55)
	elif stage_at == "ask": s = "4   Your handler's asking (%d of %d)" % [q_at + 1, qs.size()]
	elif left == 0 and sel < 0: s = "3   Happy with it? Send it in  →"
	elif sel >= 0: s = "2   Tap the line: before NOW, at NOW, or after"
	else: s = "1   Tap something in your notes"
	banner.text = s; banner_sb.bg_color = col; banner_sb.border_color = col


func _got_here() -> int:
	return texts.filter(func(t): return t.ok).size() + qs.filter(func(q): return q.got == q.opts.find(_kind(q.t)[0])).size()


func _send() -> void:   # in it goes; first the handler's questions, then what you got right
	if stage_at != "place" or texts.any(func(t): return t.x < 0): return
	for t in texts:   # right side of NOW, and after whatever it depends on
		var want: String = _kind(t)[1]
		var side := _side(t.x)
		t.ok = side == want
		t.why = "" if t.ok else {"before": "goes before NOW", "now": "is happening now", "later": "goes after NOW"}[want]
		for a in t.m.get("after", []):
			for o in texts:
				if o.m.id == a and o.x >= t.x:
					t.ok = false; t.why = "comes after %s" % o.m.ask
	var pool := texts.duplicate(); pool.shuffle()
	pool.sort_custom(func(a, b): return (a.m.kind == "did") and not (b.m.kind == "did"))   # (not always the easy kind)
	pool.reverse()
	for t in pool.slice(0, mini(QUESTIONS, pool.size())):
		var labels: Array = D.kinds.values().map(func(k): return k[0])
		labels.erase(_kind(t)[0]); labels.shuffle()
		var opts: Array = [_kind(t)[0]] + labels.slice(0, 3); opts.shuffle()
		qs.append({"t": t, "opts": opts, "got": -1})
	stage_at = "ask"; q_at = 0
	send_btn.visible = false
	_ask()


func _ask() -> void:   # one question: what about one of the things they texted?
	var q: Dictionary = qs[q_at]
	q_box.visible = true; result_l.text = ""
	q_l.text = "HANDLER: \"%s texted about %s. What's the story?\"" % [_cap(phones[p_at].they), q.t.m.ask]
	for x in q_grid.get_children(): q_grid.remove_child(x); x.queue_free()
	for k in q.opts.size():
		var b := _desk_button(q.opts[k], Vector2.ZERO); b.custom_minimum_size = Vector2(280, 40); b.add_theme_font_size_override("font_size", 17)
		b.pressed.connect(_answer.bind(k)); q_grid.add_child(b)
	_refresh()


func _answer(k: int) -> void:
	if stage_at != "ask": return
	qs[q_at].got = k
	q_at += 1
	if q_at < qs.size(): _ask(); return
	_reveal()


func _reveal() -> void:   # the pins go green or red, the endings light up, and what each one means
	stage_at = "seen"
	q_box.visible = false
	for t in texts:
		var tx: RichTextLabel = t.card.get_meta("text"); tx.text = _said(t.m, true)
	var here := _got_here()
	right += here; total += PER_PHONE + QUESTIONS
	var lines := []   # the key, on the sticky note: each ending here, and what it means
	for k in D.kinds:
		if texts.any(func(t): return t.m.kind == k): lines.append("%s = %s" % [D.kinds[k][2], D.kinds[k][4]])
	look_l.text = "\n".join(lines)
	var wrong := texts.filter(func(t): return not t.ok)
	var qwrong := qs.filter(func(q): return q.got != q.opts.find(_kind(q.t)[0]))
	var head := "[b]%d of %d right.[/b]" % [here, PER_PHONE + QUESTIONS]
	if missed > 0: head += "  (%d text%s you never wrote down.)" % [missed, "" if missed == 1 else "s"]
	for w in wrong: head += "\n[color=#ff8a7a]✗[/color] %s %s." % [_said(w.m), w.why]
	for q in qwrong: head += "\n[color=#ff8a7a]✗[/color] %s: %s." % [_cap(q.t.m.ask), _kind(q.t)[0].to_lower()]
	result_l.text = head
	next_btn.visible = true
	next_btn.text = "NEXT PHONE  ▸" if p_at < phones.size() - 1 else "REPORT  ▸"
	_refresh()


func _cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)


func _next() -> void:
	p_at += 1
	if p_at < phones.size(): _phone(); return
	play_box.visible = false; office_box.visible = false; end_box.visible = true
	end_l.text = "%d of %d right.\n%s" % [right, total, "Perfect read. Your handler knows exactly where everyone stands." if right == total else ("Good enough to act on." if right >= total - 3 else "Your handler's not sure what to believe.")]



# ---------------------------------------------------------------- scene 1: their office

func _build_office() -> void:
	var f := FileAccess.open("res://art/hand.json", FileAccess.READ)
	var hd: Dictionary = JSON.parse_string(f.get_as_text()) if f else {}
	for key in ["outline", "creases"]:
		for flat in hd.get(key, []):
			var pts := PackedVector2Array()
			for k in range(0, flat.size(), 2): pts.append(Vector2(flat[k], flat[k + 1]))
			(hand_out if key == "outline" else hand_creases).append(pts)
	var kimg := Image.create(8, 8, false, Image.FORMAT_RGBA8)   # the glove's knit
	for y in 8:
		for x in 8: kimg.set_pixel(x, y, Color(1, 1, 1, 0.07) if (x + y) % 4 == 0 else (Color(0, 0, 0, 0.18) if (x + y) % 4 == 2 else Color(0, 0, 0, 0)))
	knit = ImageTexture.create_from_image(kimg)
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	for spec in [[0, 290, 60, true], [70, 260, 50, true], [150, 300, 70, true], [260, 250, 55, true], [380, 280, 80, true], [470, 240, 50, true], [560, 300, 60, true], [640, 270, 60, true],
			[20, 210, 95, false], [140, 300, 80, false], [240, 170, 105, false], [380, 230, 90, false], [490, 150, 85, false], [600, 220, 100, false]]:
		var lit := []
		var far: bool = spec[3]
		var gx := 7 if far else 11; var gy := 8 if far else 13
		var y: int = spec[1] + 10
		while y < 460:
			var x: int = spec[0] + 6
			while x < spec[0] + spec[2] - 8:
				if rng.randf() < (0.22 if far else 0.3): lit.append([Vector2(x, y), [Color(1, 0.81, 0.54), Color(1, 0.85, 0.63), Color(0.73, 0.82, 1.0)][rng.randi() % 3]])
				x += gx
			y += gy
		city.append({"r": Rect2(spec[0], spec[1], spec[2], 470 - spec[1]), "far": far, "lit": lit, "mast": rng.randf() < 0.5})
	office_box = Control.new(); office_box.size = Vector2(W, H); office_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; stage.add_child(office_box)
	office_bg = Control.new(); office_bg.size = Vector2(W, H); office_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; office_bg.draw.connect(_draw_office.bind(office_bg)); office_box.add_child(office_bg)
	var put := Button.new(); put.position = CHARGER.position; put.size = CHARGER.size; _flat(put); put.pressed.connect(_put_back); office_box.add_child(put)
	o_phone = Control.new(); o_phone.position = PHONE_AT; o_phone.size = Vector2(260, 520); o_phone.rotation = deg_to_rad(-4); o_phone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	o_phone.draw.connect(_draw_o_phone.bind(o_phone)); office_box.add_child(o_phone)
	var who := _label("", 17, Color(0.93, 0.95, 0.96)); who.position = Vector2(12, 20); who.size = Vector2(236, 24); who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; o_phone.add_child(who); o_phone.set_meta("who", who)
	var sub := _label("messages", 10, Color(0.42, 0.46, 0.51)); sub.position = Vector2(12, 44); sub.size = Vector2(236, 14); sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; o_phone.add_child(sub)
	o_bubbles = VBoxContainer.new(); o_bubbles.position = Vector2(20, 76); o_bubbles.size = Vector2(222, 420); o_bubbles.add_theme_constant_override("separation", 9); o_phone.add_child(o_bubbles)
	o_dim = ColorRect.new(); o_dim.position = Vector2(12, 12); o_dim.size = Vector2(236, 496); o_dim.color = Color(0, 0, 0, 0); o_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE; o_phone.add_child(o_dim)
	var wake := Button.new(); wake.position = Vector2(12, 12); wake.size = Vector2(236, 496); _flat(wake); wake.pressed.connect(func(): idle = 0.0; _o_refresh()); o_phone.add_child(wake); o_phone.set_meta("wake", wake)
	var hand := Control.new(); hand.size = o_phone.size; hand.mouse_filter = Control.MOUSE_FILTER_IGNORE; hand.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED; hand.draw.connect(_draw_hand.bind(hand)); o_phone.add_child(hand)
	o_title = _label("", 13, Color(0.49, 0.53, 0.58)); o_title.position = Vector2(24, 18); office_box.add_child(o_title)
	o_banner = _label("", 22, Color(0.08, 0.07, 0.04)); o_banner.position = Vector2(24, 42)
	o_banner_sb = _box(GOLD, GOLD, 2); o_banner_sb.content_margin_left = 16; o_banner_sb.content_margin_right = 16; o_banner_sb.content_margin_top = 8; o_banner_sb.content_margin_bottom = 8; o_banner_sb.shadow_color = Color(0, 0, 0, 0.6); o_banner_sb.shadow_size = 10
	o_banner.add_theme_stylebox_override("normal", o_banner_sb); office_box.add_child(o_banner)
	o_caught = _label("CAUGHT\nThe door opened with their phone still in your hand.", 30, Color(1, 0.86, 0.82)); o_caught.position = Vector2(300, 250); o_caught.size = Vector2(680, 180)
	o_caught.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; o_caught.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; o_caught.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var cs := _box(Color(0.45, 0.05, 0.04, 0.92), Color(0.9, 0.2, 0.15), 4, 3); cs.shadow_color = Color(0, 0, 0, 0.7); cs.shadow_size = 30; o_caught.add_theme_stylebox_override("normal", cs); office_box.add_child(o_caught)
	o_next = _desk_button("NEXT PHONE  ▸", Vector2(520, 450)); o_next.pressed.connect(_next); office_box.add_child(o_next)
	var back := Button.new(); back.text = "MENU"; back.add_theme_font_size_override("font_size", 13); back.position = Vector2(1170, 676); back.size = Vector2(80, 28)
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://menu.tscn")); office_box.add_child(back)


func _o_bubble(i: int) -> Control:   # one of their sent texts, on their screen (tap: write it down)
	var m: Dictionary = grab[i].m
	var row := HBoxContainer.new(); row.alignment = BoxContainer.ALIGNMENT_END
	var b := Button.new(); b.text = _said(m); b.add_theme_font_size_override("font_size", 15); b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var f := get_theme_default_font(); b.custom_minimum_size = Vector2(minf(f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 26.0, 214.0), 0)
	b.pressed.connect(_o_tap.bind(i)); row.add_child(b)
	return row


func _o_tap(i: int) -> void:   # tap a text: write it down (or, if the screen's gone dark, just wake it)
	if stage_at != "grab": return
	var dark := idle > DIM_AFTER
	idle = 0.0
	if dark or jotting >= 0 or grab[i].jot: _o_refresh(); return
	jotting = i; jot_t = 0.0
	_o_refresh()


func _grab_tick(dt: float) -> void:
	idle += dt
	if jotting >= 0:
		jot_t += dt
		if jot_t >= JOT_TIME: grab[jotting].jot = true; jotting = -1; _o_refresh()
	if door_t < 0.0:
		lift_t += dt
		if lift_t >= LIFT_TIME: door_t = DOOR_GRACE; _o_refresh()
	else:
		door_t -= dt
		if door_t <= 0.0 and not back_on: _caught(); return
	o_dim.color.a = 0.85 * clampf((idle - DIM_AFTER) / (DARK_AFTER - DIM_AFTER), 0.0, 1.0)
	(o_phone.get_meta("wake") as Button).visible = idle > DIM_AFTER
	office_bg.queue_redraw()
	_o_refresh_banner()


func _floor() -> int:
	return mini(LIFT_TO, LIFT_FROM + int((LIFT_TO - LIFT_FROM) * lift_t / LIFT_TIME))


func _put_back() -> void:   # the phone goes back on the charger, exactly where it was; then out
	if stage_at != "grab" or back_on: return
	back_on = true; jotting = -1
	o_phone.visible = false; office_bg.queue_redraw(); _o_refresh_banner()
	if test: _to_board(); return
	await get_tree().create_timer(0.9).timeout
	if stage_at == "grab": _to_board()


func _caught() -> void:   # the door opens with their phone in your hand
	stage_at = "caught"
	total += PER_PHONE + QUESTIONS
	o_caught.visible = true; o_next.visible = true
	o_next.text = "NEXT PHONE  ▸" if p_at < phones.size() - 1 else "REPORT  ▸"
	_o_refresh_banner()


func _o_refresh() -> void:   # the texts on their screen: written down ones ticked, the one being written lit
	for i in grab.size():
		var g: Dictionary = grab[i]
		var b: Button = g.bubble.get_child(0)
		var jot: bool = g.jot
		var col := Color(0.16, 0.18, 0.22) if jot else Color(0.18, 0.36, 0.78)
		var sb := _box(col, GOLD, 12, 3 if i == jotting else 0); sb.corner_radius_bottom_right = 3; sb.content_margin_left = 9; sb.content_margin_right = 9; sb.content_margin_top = 4; sb.content_margin_bottom = 4
		for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]: b.add_theme_stylebox_override(st, sb)
		_paint(b, Color(0.6, 0.64, 0.68) if jot else Color(1, 1, 1))
		b.text = _said(g.m) + ("  ✓" if jot else "")
	_o_refresh_banner()


func _o_refresh_banner() -> void:
	var s := "Tap a text to jot it down"; var col := GOLD
	if stage_at == "caught": s = "CAUGHT"; col = Color(0.9, 0.25, 0.2)
	elif back_on: s = "Back on the charger. Out you go."; col = Color(0.55, 0.85, 0.55)
	elif door_t >= 0.0: s = "THE DOOR'S OPENING. Tap the charger, now!"; col = Color(1, 0.45, 0.3)
	elif idle > DIM_AFTER: s = "The screen's dimming: tap it"
	elif jotting >= 0: s = "Writing it down…"
	elif grab.all(func(g): return g.jot) or _floor() >= LIFT_TO - 2: s = "Put it back: tap the charger"
	o_banner.text = s; o_banner_sb.bg_color = col; o_banner_sb.border_color = col


func _ellipse(c: Vector2, rx: float, ry: float, n := 40) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in n: pts.append(c + Vector2(cos(TAU * k / n) * rx, sin(TAU * k / n) * ry))
	return pts


func _draw_office(c: Control) -> void:   # the office at night: the window and the city, the door and the lift, the desk and what's on it
	var font := get_theme_default_font()
	c.draw_rect(Rect2(0, 0, W, H), Color(0.035, 0.045, 0.06))
	# the window: night sky, the city, the raised blinds, the frame
	c.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(700, 0), Vector2(700, 470), Vector2(0, 470)]), PackedColorArray([Color(0.04, 0.08, 0.16), Color(0.04, 0.08, 0.16), Color(0.2, 0.15, 0.2), Color(0.2, 0.15, 0.2)]))
	for b in city:
		var r: Rect2 = b.r
		c.draw_rect(r, Color(0.086, 0.125, 0.18) if b.far else Color(0.043, 0.067, 0.1))
		if b.mast:
			c.draw_rect(Rect2(r.position.x + r.size.x / 2, r.position.y - 26, 2, 26), Color(0.05, 0.07, 0.1))
			c.draw_circle(Vector2(r.position.x + r.size.x / 2 + 1, r.position.y - 27), 2.5, Color(1, 0.3, 0.23, 0.6 + 0.4 * sin(clock * 2.0 + r.position.x)))
		var ws := Vector2(3, 3) if b.far else Vector2(5, 6)
		for w in b.lit: c.draw_rect(Rect2(w[0], ws), Color(w[1].r, w[1].g, w[1].b, 0.55 if b.far else 0.85))
	c.draw_rect(Rect2(0, 430, 700, 40), Color(1, 0.67, 0.35, 0.06))
	for y in range(0, 104, 11): c.draw_rect(Rect2(0, y, 700, 9), Color(0.1, 0.125, 0.16))
	c.draw_rect(Rect2(0, 104, 700, 8), Color(0.165, 0.19, 0.23))
	c.draw_line(Vector2(300, 112), Vector2(300, 230), Color(0.23, 0.25, 0.29), 2)
	for r in [Rect2(0, 0, 12, 470), Rect2(688, 0, 12, 470), Rect2(0, 0, 700, 12), Rect2(345, 0, 12, 470), Rect2(0, 280, 700, 10)]: c.draw_rect(r, Color(0.106, 0.13, 0.157))
	c.draw_rect(Rect2(-10, 462, 720, 14), Color(0.137, 0.165, 0.196))
	# their computer: a big monitor on the left, off, the window faint in its glass
	c.draw_rect(Rect2(24, 140, 520, 312), Color(0.04, 0.043, 0.05)); c.draw_rect(Rect2(24, 140, 520, 312), Color(0.09, 0.094, 0.11), false, 10.0)
	c.draw_colored_polygon(PackedVector2Array([Vector2(60, 150), Vector2(150, 150), Vector2(80, 442), Vector2(34, 442)]), Color(0.6, 0.7, 0.95, 0.05))
	c.draw_circle(Vector2(520, 445), 2.5, Color(1, 0.6, 0.16))
	# the corridor door: wood in a frame, frosted glass lit warm from the corridor, the lift glowing through it
	c.draw_rect(Rect2(900, 558, 380, 162), Color(0.04, 0.05, 0.06)); c.draw_rect(Rect2(900, 556, 380, 3), Color(0.1, 0.12, 0.14))
	c.draw_rect(Rect2(912, 44, 296, 514), Color(0.2, 0.15, 0.11)); c.draw_rect(Rect2(930, 62, 260, 496), Color(0.1, 0.075, 0.055))
	c.draw_rect(Rect2(952, 336, 216, 200), Color(0.16, 0.12, 0.09), false, 2.0)
	var near := door_t >= 0.0
	c.draw_polygon(PackedVector2Array([Vector2(952, 84), Vector2(1168, 84), Vector2(1168, 298), Vector2(952, 298)]), PackedColorArray([Color(0.91, 0.77, 0.55), Color(0.91, 0.77, 0.55), Color(0.48, 0.38, 0.27), Color(0.48, 0.38, 0.27)]))
	c.draw_rect(Rect2(1010, 134, 100, 170), Color(0.43, 0.35, 0.27, 0.6))
	var fl := str(_floor())
	for k in 3: c.draw_string(font, Vector2(1018 + k - 1, 122), fl + " ▲", HORIZONTAL_ALIGNMENT_CENTER, 84, 22, Color(1, 0.6, 0.15, 0.3))
	if near: c.draw_rect(Rect2(952, 84, 216, 214), Color(1, 0.9, 0.7, 0.15 + 0.1 * sin(clock * 12.0)))
	c.draw_rect(Rect2(952, 84, 216, 214), Color(0.16, 0.12, 0.09), false, 4.0)
	c.draw_rect(Rect2(1004, 312, 112, 26), Color(0.7, 0.56, 0.3)); c.draw_string(font, Vector2(1004, 331), "4201 · 재무팀", HORIZONTAL_ALIGNMENT_CENTER, 112, 13, Color(0.16, 0.11, 0.03))
	c.draw_rect(Rect2(1118, 293, 40, 8), Color(0.75, 0.78, 0.8)); c.draw_circle(Vector2(1157, 297), 7, Color(0.8, 0.83, 0.85))
	c.draw_rect(Rect2(930, 553, 260, 5), Color(1, 0.75, 0.43, 0.55 if near else 0.3))
	# the desk: a surface you look down onto, grain running away from you
	c.draw_polygon(PackedVector2Array([Vector2(-20, 455), Vector2(930, 455), Vector2(1075, 720), Vector2(-20, 720)]), PackedColorArray([Color(0.165, 0.125, 0.1), Color(0.165, 0.125, 0.1), Color(0.063, 0.047, 0.035), Color(0.063, 0.047, 0.035)]))
	for k in range(-6, 22):
		var fx := -300.0 + k * 80.0; var tx := 560.0 + (fx - 560.0) * 0.43
		var b := Vector2(fx, 760.0)
		var edge_x := func(y): return 930.0 + (y - 455.0) * 145.0 / 265.0
		if tx > 930.0: continue
		if fx > edge_x.call(720.0):   # cut where it would run off the desk's right edge
			var lo := 455.0; var hi := 760.0
			for it in 20:
				var mid := (lo + hi) / 2.0
				if tx + (fx - tx) * (mid - 455.0) / 305.0 > edge_x.call(mid): hi = mid
				else: lo = mid
			b = Vector2(tx + (fx - tx) * (lo - 455.0) / 305.0, lo)
		c.draw_line(Vector2(tx, 455), b, Color(1, 0.8, 0.55, 0.05), 1.5)
	c.draw_colored_polygon(PackedVector2Array([Vector2(930, 455), Vector2(1075, 720), Vector2(1100, 720), Vector2(948, 455)]), Color(0.047, 0.035, 0.027))
	c.draw_line(Vector2(-20, 455), Vector2(930, 455), Color(0.23, 0.17, 0.13), 2); c.draw_line(Vector2(930, 455), Vector2(1075, 720), Color(0.29, 0.22, 0.16), 2)
	# the monitor's foot and the keyboard, lying on the desk
	c.draw_colored_polygon(_ellipse(Vector2(287, 476), 74, 11), Color(0, 0, 0, 0.5)); c.draw_colored_polygon(_ellipse(Vector2(287, 472), 72, 10), Color(0.106, 0.118, 0.133))
	c.draw_colored_polygon(PackedVector2Array([Vector2(274, 452), Vector2(300, 452), Vector2(302, 472), Vector2(272, 472)]), Color(0.08, 0.09, 0.1))
	c.draw_colored_polygon(PackedVector2Array([Vector2(132, 492), Vector2(476, 492), Vector2(470, 522), Vector2(100, 522)]), Color(0.08, 0.086, 0.1))
	# the charger: an oval on the desk, its cable running over the edge; their phone lies on it once you put it back
	c.draw_colored_polygon(_ellipse(Vector2(900, 602), 56, 22), Color(0, 0, 0, 0.5))
	c.draw_colored_polygon(_ellipse(Vector2(898, 588), 52, 20), Color(0.12, 0.137, 0.157))
	var cable := PackedVector2Array()
	for k in 13:
		var u := k / 12.0
		cable.append(Vector2(948, 588).lerp(Vector2(996, 577), u) if u < 0.8 else Vector2(996, 577).lerp(Vector2(1003, 581), (u - 0.8) / 0.2))
	c.draw_polyline(cable, Color(0.05, 0.06, 0.07), 5); c.draw_polyline(cable, Color(0.27, 0.3, 0.34), 1.5)
	var quad := PackedVector2Array([Vector2(866, 548), Vector2(926, 546), Vector2(948, 630), Vector2(846, 634)])
	if back_on:
		c.draw_colored_polygon(quad, Color(0.03, 0.035, 0.04)); c.draw_polyline(PackedVector2Array([quad[0], quad[1], quad[2], quad[3], quad[0]]), Color(0.2, 0.22, 0.25), 2)
	else:
		var a := 0.5 + 0.4 * sin(clock * 4.0)
		c.draw_polyline(_ellipse(Vector2(898, 588), 16, 6), Color(0.25, 0.66, 1, a), 2)
		for k in 4: c.draw_dashed_line(quad[k], quad[(k + 1) % 4], Color(0.47, 0.78, 1, 0.65), 2, 7)
		c.draw_string(font, Vector2(820, 670), "EMPTY CHARGER · PUT IT BACK HERE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.44, 0.71, 0.92))
	# your notebook, lying open on the desk: what you've jotted, in your handwriting
	var nb := PackedVector2Array([Vector2(505, 545), Vector2(770, 522), Vector2(800, 712), Vector2(478, 722)])
	c.draw_colored_polygon(PackedVector2Array([nb[0] + Vector2(4, 10), nb[1] + Vector2(4, 10), nb[2] + Vector2(4, 10), nb[3] + Vector2(4, 10)]), Color(0, 0, 0, 0.55))
	c.draw_colored_polygon(nb, Color(0.91, 0.88, 0.81))
	for k in range(1, 9):
		var u := k / 9.0
		c.draw_line(nb[0].lerp(nb[3], u), nb[1].lerp(nb[2], u), Color(0.27, 0.39, 0.67, 0.3), 1)
	c.draw_line(nb[0].lerp(nb[1], 0.1), nb[3].lerp(nb[2], 0.1), Color(0.78, 0.24, 0.24, 0.45), 1)
	for k in 12: c.draw_circle(nb[0].lerp(nb[1], 0.06 + k * 0.08) + Vector2(0, -4), 3, Color(0.42, 0.44, 0.46))
	var row := 0
	c.draw_set_transform(nb[0] + Vector2(62, 14), -0.087, Vector2(1.0, 0.82))   # (clear of your hand)
	var ink := Color(0.12, 0.17, 0.33)
	for g in grab:   # long ones wrap onto the next line
		if not g.jot: continue
		var s := _said(g.m)
		c.draw_multiline_string(font, Vector2(0, 22 + row * 21), s, HORIZONTAL_ALIGNMENT_LEFT, 205, 15, -1, ink)
		row += int(ceil(font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x / 205.0))
	if jotting >= 0:
		var s := _said(grab[jotting].m)
		c.draw_multiline_string(font, Vector2(0, 22 + row * 21), s.substr(0, int(s.length() * jot_t / JOT_TIME)), HORIZONTAL_ALIGNMENT_LEFT, 205, 15, -1, ink)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	c.draw_string(font, nb[2] + Vector2(-110, -12), "%d / %d jotted" % [grab.filter(func(g): return g.jot).size(), grab.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.54, 0.5, 0.44))
	var pen := Vector2(712, 680) + (Vector2(6 * sin(clock * 30.0), 3 * cos(clock * 23.0)) if jotting >= 0 else Vector2.ZERO)
	c.draw_line(pen, pen + Vector2(130, -70), Color(0.11, 0.11, 0.125), 9); c.draw_line(pen, pen + Vector2(8, -4), Color(0.79, 0.65, 0.29), 5)
	# the phone's light on the desk, and the lift counter: the clock
	if o_phone.visible:   # the phone's glow, soft
		for k in 10: c.draw_circle(Vector2(330, 400), 60.0 + k * 18.0, Color(0.27, 0.47, 0.9, 0.012))
	var badge := ("LIFT %d → %d · SOMEONE'S COMING UP" % [_floor(), LIFT_TO]) if not near else "LIFT AT %d · THE DOOR'S OPENING" % LIFT_TO
	var bw := font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 24
	c.draw_rect(Rect2(1260 - bw, 20, bw, 30), Color(0.04, 0.03, 0.02, 0.88)); c.draw_rect(Rect2(1260 - bw, 20, bw, 30), Color(0.29, 0.2, 0.09), false, 1)
	c.draw_string(font, Vector2(1272 - bw, 41), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.4, 0.3) if near else Color(1, 0.7, 0.28))


func _draw_o_phone(c: Control) -> void:   # their phone: body, screen, its header (the texts are buttons on top)
	var body := _box(Color(0.02, 0.024, 0.03), Color(0.13, 0.15, 0.17), 34, 3)
	body.shadow_color = Color(0, 0, 0, 0.7); body.shadow_size = 30; body.shadow_offset = Vector2(0, 20)
	c.draw_style_box(body, Rect2(0, 0, 260, 520))
	c.draw_style_box(_box(Color(0.047, 0.059, 0.08), Color(0, 0, 0), 26), Rect2(12, 12, 236, 496))
	var hs := _box(Color(0.075, 0.09, 0.114), Color(0, 0, 0), 0); hs.corner_radius_top_left = 26; hs.corner_radius_top_right = 26
	c.draw_style_box(hs, Rect2(12, 12, 236, 52))


func _draw_hand(c: Control) -> void:   # your gloved left hand: thumb up the left side, fingers round the right edge (in front of the phone, never on the screen)
	for pts in hand_out:
		var uv := PackedVector2Array()
		for v in pts: uv.append(v / 8.0)
		c.draw_colored_polygon(pts, Color(0.075, 0.08, 0.09))
		c.draw_colored_polygon(pts, Color(1, 1, 1), uv, knit)
		var shade := PackedColorArray()
		for v in pts: shade.append(Color(0, 0, 0, clampf((v.y - 300.0) / 500.0, 0.0, 0.6)))
		c.draw_polygon(pts, shade)
		var loop: PackedVector2Array = pts.duplicate(); loop.append(pts[0])
		c.draw_polyline(loop, Color(0.31, 0.35, 0.45, 0.5), 1.4, true)
	for pts in hand_creases: c.draw_colored_polygon(pts, Color(0.01, 0.01, 0.012, 0.85))


func _draw_notes(c: Control) -> void:   # the notebook's ruled lines and margin
	for k in range(0, 20): c.draw_line(Vector2(10, 70 + k * 30), Vector2(c.size.x - 10, 70 + k * 30), Color(0.27, 0.39, 0.67, 0.25), 1)
	c.draw_line(Vector2(36, 0), Vector2(36, c.size.y), Color(0.78, 0.24, 0.24, 0.4), 1)
	for k in 14: c.draw_circle(Vector2(30 + k * 22, 0), 4, Color(0.42, 0.44, 0.46))

# ---------------------------------------------------------------- drawing

func _draw_room(c: Control) -> void:   # the dark office, beyond the stage
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.07, 0.06, 0.05))


func _draw_board(c: Control) -> void:   # cork in a wooden frame, tonight's line strung across it, lamp light, blind shadows
	var s := c.size
	c.draw_rect(Rect2(Vector2.ZERO, s), Color(0.1, 0.08, 0.06))
	var inner := Rect2(12, 12, s.x - 24, s.y - 24)
	c.draw_texture_rect(cork, inner, true)
	for k in 12:   # the lamp: a warm pool on the board
		c.draw_circle(Vector2(s.x * 0.5, s.y * 0.2), 420.0 - k * 30.0, Color(1, 0.8, 0.55, 0.018))
	for k in 18:   # light through the blinds, falling off away from the window
		var x0 := -200.0 + k * 70.0
		var a := 0.32 * clampf(1.0 - absf(x0 - s.x * 0.6) / (s.x * 0.8), 0.0, 1.0)
		c.draw_colored_polygon(PackedVector2Array([Vector2(x0, 12), Vector2(x0 + 24, 12), Vector2(x0 + 174, s.y - 12), Vector2(x0 + 150, s.y - 12)]), Color(0, 0, 0, a))
	c.draw_rect(Rect2(Vector2.ZERO, s), Color(0.13, 0.1, 0.075), false, 12.0)   # the frame
	c.draw_rect(Rect2(6, 6, s.x - 12, s.y - 12), Color(0.2, 0.15, 0.11), false, 1.5)
	c.draw_rect(Rect2(Vector2(-2, -2), s + Vector2(4, 4)), Color(0.03, 0.025, 0.02), false, 2.0)
	var y := LINE_Y - BOARD.position.y   # the line: red string pinned at both ends and at NOW, sagging between
	var a0 := 40.0; var nx := NOW_X - BOARD.position.x; var a1 := s.x - 40.0
	for seg in [[a0, nx], [nx, a1]]:
		var pts := PackedVector2Array()
		for i in 21:
			var f := i / 20.0
			pts.append(Vector2(lerpf(seg[0], seg[1], f), y + 9.0 * sin(f * PI)))
		c.draw_polyline(pts, Color(0.7, 0.12, 0.1), 2.5, true)
	_pushpin(c, Vector2(a0, y), Color(0.85, 0.2, 0.16)); _pushpin(c, Vector2(a1, y), Color(0.85, 0.2, 0.16))
	_pushpin(c, Vector2(nx, y), GOLD)
	var tag := Rect2(nx - 34, y - 46, 68, 26)   # the only label on the line
	c.draw_rect(Rect2(tag.position + Vector2(2, 3), tag.size), Color(0, 0, 0, 0.4)); c.draw_rect(tag, Color(0.85, 0.8, 0.68))
	c.draw_string(get_theme_default_font(), Vector2(tag.position.x, tag.position.y + 20), "NOW", HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, 16, INK)
	c.draw_line(Vector2(nx, tag.end.y), Vector2(nx, y - 8), Color(0.3, 0.25, 0.2), 1.5)
	c.draw_string(get_theme_default_font(), Vector2(30, 46), "TONIGHT", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.85, 0.78, 0.65, 0.8))
	c.draw_texture_rect(grain, inner, true, Color(1, 1, 1, 0.12))


func _pushpin(c: CanvasItem, at: Vector2, col: Color) -> void:
	c.draw_circle(at + Vector2(2, 3), 8, Color(0, 0, 0, 0.45))
	c.draw_circle(at, 8, col.darkened(0.35)); c.draw_circle(at - Vector2(2, 2), 5.5, col); c.draw_circle(at - Vector2(3.5, 3.5), 2, Color(1, 1, 1, 0.55))


func _draw_hold(b: Button) -> void:   # holding a text: the line glows where it would go
	if sel < 0 or stage_at != "place": return
	var a := 0.35 + 0.3 * absf(sin(clock * 4.0))
	var y := LINE_Y - b.position.y
	b.draw_line(Vector2(0, y), Vector2(b.size.x, y), Color(GOLD.r, GOLD.g, GOLD.b, a), 6.0)
	var mx := b.get_local_mouse_position().x
	if mx > 0 and mx < b.size.x and not test: b.draw_circle(Vector2(mx, y), 7, Color(GOLD.r, GOLD.g, GOLD.b, 0.8))


func _draw_threads(c: Control) -> void:   # each card hangs from its spot on the line
	for t in texts:
		if t.x < 0 or t.card == null: continue
		var top: Vector2 = t.card.position + Vector2(CARD.x / 2, 0)
		c.draw_line(Vector2(t.x, LINE_Y), top, Color(0.85, 0.82, 0.74, 0.8), 1.2)
		c.draw_circle(Vector2(t.x, LINE_Y), 4, Color(0.85, 0.82, 0.74))


func _draw_pin(p: Control, i: int) -> void:   # red until the reveal; then green right, red wrong (and a cross)
	var t: Dictionary = texts[i] if i < texts.size() else {}
	var seen := stage_at == "seen" and not t.is_empty()
	var col := Color(0.85, 0.2, 0.16)
	if seen: col = GREEN if t.ok else Color(0.85, 0.2, 0.16)
	_pushpin(p, Vector2.ZERO, col)
	if seen and not t.ok:
		var c := Vector2(CARD.x / 2 - 4, 2)
		p.draw_line(c - Vector2(14, 14), c + Vector2(14, 14), PEN_RED, 4); p.draw_line(c + Vector2(-14, 14), c + Vector2(14, -14), PEN_RED, 4)


func _draw_desk(c: Control) -> void:   # the desk under the board, the phone, your notes
	var s := c.size
	var desk := Rect2(0, 474, s.x, s.y - 474)
	c.draw_rect(desk, Color(0.106, 0.082, 0.066)); c.draw_line(Vector2(0, 474), Vector2(s.x, 474), Color(0.23, 0.17, 0.13), 2)
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	for k in 60:   # wood grain
		var y := 478.0 + rng.randf() * (s.y - 480)
		c.draw_line(Vector2(0, y), Vector2(s.x, y + rng.randf_range(-6, 6)), Color(1, 0.8, 0.55, rng.randf_range(0.01, 0.035)), rng.randf_range(1, 2.5))
	c.draw_arc(Vector2(560, 700), 34, 0, TAU, 32, Color(0.43, 0.27, 0.12, 0.3), 4)   # a coffee ring


func _draw_shade(c: Control) -> void:   # a vignette over everything
	var s := c.size
	for k in 8:   # vignette
		var g := 40.0 * k
		c.draw_rect(Rect2(-g, -g, s.x + 2 * g, s.y + 2 * g), Color(0, 0, 0, 0.09), false, 60.0)


# ---------------------------------------------------------------- tester (godot res://intercept.tscn -- --intercepttest)

var _fails := 0
func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: _fails += 1


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://").path_join("../build/spy"); DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(nm + ".png"))


func _tap_word(i: int) -> void:
	var flow: HFlowContainer = texts[i].bubble.get_child(0).get_child(0)
	(flow.get_child(flow.get_child_count() - 1) as Button).pressed.emit()


func _put(i: int, side: String, nudge := 0.0) -> void:
	_tap_word(i)
	_drop_at({"before": NOW_X - 220.0, "now": NOW_X, "later": NOW_X + 220.0}[side] + nudge)


func _run_test() -> void:
	get_window().position = Vector2i(-3000, 60)
	await get_tree().process_frame
	print("== intercept")
	var bad := []
	var stop := ["아침", "저녁", "어제", "내일", "오늘", "이따", "나중", "아까", "밤에", "벌써", "곧", "지금", "방금"]
	for ph in D.phones:
		var verbs := {}; var ids := {}
		for m in ph.msgs: ids[m.id] = m
		for m in ph.msgs:
			var s := " ".join(m.words.map(func(w): return w[0]))
			if not D.kinds.has(m.kind): bad.append("kind: " + s)
			elif not s.trim_suffix(".").ends_with(m.mark): bad.append("mark: " + s)
			if stop.any(func(x): return s.contains(x)): bad.append("time word: " + s)
			var vs: Array = m.words.filter(func(w): return w[1].contains("다 · to "))
			if vs.size() != 1: bad.append("one verb: " + s)
			elif verbs.has(vs[0][1]): bad.append("verb twice: " + s)
			else: verbs[vs[0][1]] = 1
			if m.words.any(func(w): return w[1] == ""): bad.append("no meaning: " + s)
			if not m.has("ask") or not m.has("topic"): bad.append("ask/topic: " + s)
			for a in m.get("after", []):
				if not ids.has(a) or D.kinds[ids[a].kind][1] != D.kinds[m.kind][1]: bad.append("pair: " + s)
	_check(bad.is_empty(), "every text: one verb (never twice a phone), no time words, ending at the end, linked pairs on the same side %s" % str(bad))
	var draws_ok := true
	for k in 30:   # many games: the draw always holds
		_start()
		for ph in phones:
			var sides: Array = ph.msgs.map(func(m): return D.kinds[m.kind][1])
			var ids: Array = ph.msgs.map(func(m): return m.id)
			if ph.msgs.size() != PER_PHONE or sides.count("before") < 2 or sides.count("later") < 2 or sides.count("now") > 1: draws_ok = false
			if not ph.msgs.any(func(m): return m.has("after") and m.after.all(func(a): return a in ids)): draws_ok = false
	_check(draws_ok, "every draw (30 games): 6 texts, two or more before NOW and after, at most one now, a linked pair")
	# scene 1: their office
	_check(stage_at == "grab" and office_box.visible and not play_box.visible and o_bubbles.get_child_count() == PER_PHONE and o_banner.text.begins_with("Tap a text"), "a phone: first their office, their phone in your hand, six texts on its screen")
	_check(hand_out.size() >= 1 and hand_out.all(func(h): return h.size() > 10), "the gloved hand is loaded (%d outline pieces, %d creases)" % [hand_out.size(), hand_creases.size()])
	await _shot("intercept_office")
	_o_tap(0); _grab_tick(0.5)
	_check(jotting == 0 and not grab[0].jot and o_banner.text.begins_with("Writing"), "tap a text: you start writing it down")
	_o_tap(1)
	_check(jotting == 0, "one at a time: tapping another while writing does nothing")
	await _shot("intercept_jotting")
	_grab_tick(JOT_TIME)
	_check(grab[0].jot and jotting == -1, "a moment later it's in your notebook, ticked on their screen")
	idle = DARK_AFTER + 0.5; _grab_tick(0.0)
	_check(o_dim.color.a > 0.6 and o_banner.text.contains("dimming"), "hold still: the screen goes dark")
	_o_tap(1)
	_check(jotting == -1 and idle == 0.0, "tapping a dark screen only wakes it (no writing)")
	for k in range(1, PER_PHONE): grab[k].jot = true
	var t0 := lift_t; _grab_tick(1.0)
	_check(lift_t > t0 and door_t < 0.0, "the lift climbs while you read (floor %d)" % _floor())
	lift_t = LIFT_TIME - 0.01; _grab_tick(0.1)
	_check(door_t > 0.0 and o_banner.text.contains("DOOR"), "the lift arrives: the door's about to open")
	await _shot("intercept_door")
	_put_back()
	_check(back_on and stage_at == "place" and play_box.visible and not office_box.visible and texts.size() == PER_PHONE and missed == 0, "tap the charger: the phone's back, and you're at the board with what you wrote down")
	_check(bubbles.get_child_count() == PER_PHONE and send_btn.disabled and banner.text.begins_with("1"), "the board: your six notes, SEND locked, the banner says step 1")
	await _shot("intercept_start")
	_tap_word(0); await get_tree().process_frame
	_check(sel == 0 and look_l.text.contains(texts[0].m.words[-1][1]) and banner.text.begins_with("2"), "tap a word: that text is in your hand, and the note says what the word means")
	_drop_at(NOW_X + 220.0); await get_tree().process_frame
	_check(texts[0].x > NOW_X and texts[0].card != null and sel == -1, "tap the line: the text hangs there as a card")
	texts[0].card.pressed.emit(); _drop_at(NOW_X - 220.0); await get_tree().process_frame
	_check(texts[0].x < NOW_X, "tap a card, then the line: it moves")
	var pair := -1   # put everything right, but the linked pair the wrong way round
	for i in texts.size():
		if texts[i].m.has("after"): pair = i
	var first := texts.map(func(t): return t.m.id).find(texts[pair].m.after[0])
	for i in texts.size():
		var side: String = D.kinds[texts[i].m.kind][1]
		var nudge := float(i) * 12.0
		if i == pair: nudge = -60.0
		if i == first: nudge = 60.0
		if side == "now": nudge = 0.0
		_put(i, side, nudge)
	for t in texts:   # (any other linked pair in order: only the chosen one's wrong)
		if t == texts[pair]: continue
		for a in t.m.get("after", []):
			for o in texts:
				if o.m.id == a and o.x >= t.x:
					var tmp: float = o.x; o.x = t.x; t.x = tmp
	_layout_cards()
	await get_tree().process_frame
	_check(not send_btn.disabled and banner.text.begins_with("3"), "all six on the line: SEND unlocks")
	var lanes_ok := true
	for a in texts:
		for b in texts:
			if a != b and a.card.position.y == b.card.position.y and absf(a.card.position.x - b.card.position.x) < CARD.x - 1: lanes_ok = false
	var xs: Array = texts.map(func(t): return t.x)
	for t in texts: t.x = NOW_X + 200.0   # all six tapped on one spot
	_layout_cards()
	for a in texts:
		for b in texts:
			if a != b and a.card.position.y == b.card.position.y and absf(a.card.position.x - b.card.position.x) < CARD.x - 1: lanes_ok = false
	for i in texts.size(): texts[i].x = xs[i]
	_layout_cards()
	_check(lanes_ok, "cards never cover each other (even all six tapped on one spot)")
	await _shot("intercept_placed")
	send_btn.pressed.emit(); await get_tree().process_frame
	_check(stage_at == "ask" and q_box.visible and q_grid.get_child_count() == 4 and banner.text.begins_with("4"), "send: your handler asks first (4 answers), before anything is shown")
	_check(qs.all(func(q): return q.opts.has(D.kinds[q.t.m.kind][0]) and q.opts.size() == 4), "each question has the right answer among four")
	_check((texts[0].card.get_meta("text") as RichTextLabel).text.find("[u]") < 0, "no endings lit up yet (no peeking while you answer)")
	await _shot("intercept_ask")
	var q0: Dictionary = qs[0]
	(q_grid.get_child(q0.opts.find(D.kinds[q0.t.m.kind][0])) as Button).pressed.emit(); await get_tree().process_frame
	var q1: Dictionary = qs[1]
	(q_grid.get_child((q1.opts.find(D.kinds[q1.t.m.kind][0]) + 1) % 4) as Button).pressed.emit(); await get_tree().process_frame
	_check(stage_at == "seen" and next_btn.visible, "two answers: then the reveal")
	_check(not texts[pair].ok and texts[pair].why.begins_with("comes after") and texts.filter(func(t): return t.ok).size() == PER_PHONE - 1, "the linked pair the wrong way round: that card's wrong, and why; the rest right")
	_check(_got_here() == PER_PHONE - 1 + 1 and look_l.text.contains(D.kinds[texts[1].m.kind][2]), "score: %d of 8 (5 cards, 1 question), and what the endings mean" % _got_here())
	var lit: String = (texts[1].card.get_meta("text") as RichTextLabel).text
	_check(lit.contains("[u]" + texts[1].m.mark), "the endings light up")
	await _shot("intercept_checked")
	next_btn.pressed.emit(); await get_tree().process_frame
	_check(p_at == 1 and stage_at == "grab" and office_box.visible and o_bubbles.get_child_count() == PER_PHONE and not o_caught.visible, "next phone: someone else's, back in the office")
	var before := right
	grab[0].jot = true
	lift_t = LIFT_TIME; _grab_tick(0.1); _grab_tick(DOOR_GRACE)
	_check(stage_at == "caught" and o_caught.visible and o_next.visible and right == before, "too slow: the door opens with their phone in your hand, caught, and this phone counts for nothing")
	await _shot("intercept_caught")
	o_next.pressed.emit(); await get_tree().process_frame
	_check(end_box.visible and end_l.text.begins_with("%d of %d" % [right, total]) and total == 2 * (PER_PHONE + QUESTIONS), "after the last phone: the report (%s)" % end_l.text.split("\n")[0])
	_start(); await get_tree().process_frame   # (a phone where you only got some of it down)
	grab[0].jot = true; grab[1].jot = true
	_put_back()
	_check(texts.size() == 2 and missed == PER_PHONE - 2 and bubbles.get_child_count() == 2, "only what you wrote down makes it to the board (%d of 6; the rest count as missed)" % texts.size())
	await _shot("intercept_end")
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)
