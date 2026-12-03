extends Control
const Lines = preload("res://lines.gd")   # the Korean comes from spy/data/intercept.json
## Endings game: Intercept (엿보기). You've lifted someone's phone. Their texts sit on the desk; tonight's line is
## strung across the cork board with a NOW pin in the middle and nothing else to go on. Tap a text (tapping a word
## also shows what it means: verbs in their dictionary form, never the ending), then tap the line where it goes:
## before NOW, at NOW, or after. Some texts depend on each other, so their order counts too. Send it in and your
## handler asks two questions about what you read (before you see any answers); then the reveal, endings lit up.
## The look: the surveillance pinboard from the concepts.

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
var D: Dictionary
var phones: Array = []             # this game's phones, each with its drawn texts
var p_at := 0                      # which phone
var texts: Array = []              # this phone's texts: {m (from the data), x (where it's pinned on the line, or -1), card, bubble, ok, why}
var sel := -1                      # the text in your hand
var stage_at := "place"            # place · ask · seen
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
	end_box = _build_end()
	var shade := Control.new(); shade.size = Vector2(W, H); shade.mouse_filter = Control.MOUSE_FILTER_IGNORE; shade.draw.connect(_draw_shade.bind(shade)); stage.add_child(shade)
	_start()
	if test: _run_test()


func _process(dt: float) -> void:
	clock += dt
	var vp := get_viewport_rect().size
	stage.position = Vector2(vp.x / 2 - W / 2, vp.y / 2 - H / 2)
	board_btn.queue_redraw()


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


func _build_phone() -> void:   # the lifted phone, lying on the desk, its messages open
	var ph := Panel.new(); ph.position = Vector2(892, 34); ph.size = Vector2(352, 666); ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ps := _box(Color(0.05, 0.05, 0.055), Color(0.2, 0.2, 0.22), 34, 3); ps.shadow_color = Color(0, 0, 0, 0.75); ps.shadow_size = 26; ps.shadow_offset = Vector2(8, 14); ph.add_theme_stylebox_override("panel", ps); play_box.add_child(ph)
	var scr := Panel.new(); scr.position = Vector2(14, 16); scr.size = Vector2(324, 634); scr.mouse_filter = Control.MOUSE_FILTER_IGNORE; scr.add_theme_stylebox_override("panel", _box(Color(0.075, 0.08, 0.09), Color(0, 0, 0), 24)); ph.add_child(scr)
	var head := Panel.new(); head.position = Vector2(0, 0); head.size = Vector2(324, 66); head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hs := _box(Color(0.11, 0.115, 0.13), Color(0, 0, 0), 0); hs.corner_radius_top_left = 24; hs.corner_radius_top_right = 24; head.add_theme_stylebox_override("panel", hs); scr.add_child(head)
	phone_who = _label("", 22, Color(0.93, 0.94, 0.96)); phone_who.position = Vector2(0, 8); phone_who.size = Vector2(324, 30); phone_who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; head.add_child(phone_who)
	var sub := _label("messages", 12, Color(0.5, 0.53, 0.58)); sub.position = Vector2(0, 40); sub.size = Vector2(324, 16); sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; head.add_child(sub)
	bubbles = VBoxContainer.new(); bubbles.position = Vector2(14, 82); bubbles.size = Vector2(296, 540); bubbles.add_theme_constant_override("separation", 12); scr.add_child(bubbles)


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
	end_box.visible = false; play_box.visible = true
	_phone()


func _phone() -> void:
	var ph: Dictionary = phones[p_at]
	phone_who.text = ph.to
	title_l.text = "엿보기 // INTERCEPT · PHONE %d / %d · %s" % [p_at + 1, phones.size(), ph.who]
	for x in bubbles.get_children(): bubbles.remove_child(x); x.queue_free()
	for x in cards_box.get_children(): cards_box.remove_child(x); x.queue_free()
	texts = []
	for m in ph.msgs:
		var t := {"m": m, "x": -1.0, "card": null, "bubble": null, "ok": false, "why": ""}
		texts.append(t)
		t.bubble = _bubble(texts.size() - 1)
		bubbles.add_child(t.bubble)
	sel = -1; stage_at = "place"; qs = []; q_at = 0
	look_l.text = "Tap any word for what it means."
	result_l.text = ""; q_box.visible = false
	send_btn.visible = true; next_btn.visible = false
	_refresh()


func _bubble(i: int) -> Control:   # one sent text: its words are buttons (tap: pick up this text, and see what the word means)
	var m: Dictionary = texts[i].m
	var row := HBoxContainer.new(); row.alignment = BoxContainer.ALIGNMENT_END
	var pc := PanelContainer.new(); row.add_child(pc)
	var flow := HFlowContainer.new(); flow.add_theme_constant_override("h_separation", 6); pc.add_child(flow)
	var f := get_theme_default_font(); var need := 0.0
	for w in m.words: need += f.get_string_size(w[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 14.0
	flow.custom_minimum_size = Vector2(minf(need, 250.0), 0)
	for w in m.words:
		var b := Button.new(); b.text = w[0]; b.add_theme_font_size_override("font_size", 22); _flat(b); _paint(b, Color(0.96, 0.97, 1.0))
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
		var sb := _box(Color(0.18, 0.36, 0.78) if not placed else Color(0.15, 0.17, 0.2), GOLD, 16, 3 if i == sel else 0)
		sb.corner_radius_bottom_right = 4; sb.content_margin_left = 10; sb.content_margin_right = 10; sb.content_margin_top = 4; sb.content_margin_bottom = 4
		pc.add_theme_stylebox_override("panel", sb)
		t.bubble.modulate.a = 0.45 if placed and i != sel else 1.0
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
	else: s = "1   Tap a text on the phone"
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
	for t in pool.slice(0, QUESTIONS):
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
	play_box.visible = false; end_box.visible = true
	end_l.text = "%d of %d right.\n%s" % [right, total, "Perfect read. Your handler knows exactly where everyone stands." if right == total else ("Good enough to act on." if right >= total - 3 else "Your handler's not sure what to believe.")]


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
	_check(bubbles.get_child_count() == PER_PHONE and send_btn.disabled and banner.text.begins_with("1"), "a phone: six texts, SEND locked, the banner says step 1")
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
	_check(p_at == 1 and stage_at == "place" and bubbles.get_child_count() == PER_PHONE and cards_box.get_child_count() == 0, "next phone: someone else's texts, a clean board")
	for i in texts.size(): _put(i, D.kinds[texts[i].m.kind][1], float(i) * 30.0 if D.kinds[texts[i].m.kind][1] != "now" else 0.0)
	for t in texts:   # (keep any linked pair in order)
		for a in t.m.get("after", []):
			for o in texts:
				if o.m.id == a and o.x >= t.x:
					var tmp2: float = o.x; o.x = t.x; t.x = tmp2
	send_btn.pressed.emit()
	for q in qs.duplicate(): (q_grid.get_child(q.opts.find(D.kinds[q.t.m.kind][0])) as Button).pressed.emit(); await get_tree().process_frame
	next_btn.pressed.emit(); await get_tree().process_frame
	_check(end_box.visible and end_l.text.begins_with("%d of %d" % [right, total]) and total == 2 * (PER_PHONE + QUESTIONS), "after the last phone: the report (%s)" % end_l.text.split("\n")[0])
	await _shot("intercept_end")
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)
