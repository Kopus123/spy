extends Control
const Lines = preload("res://lines.gd")   # the Korean comes from spy/data/intercept.json
## Endings game: Intercept (엿보기). You've lifted someone's phone. Their texts sit on the desk; tonight's timeline is
## pinned to the cork board. Tap a text (tapping a word also shows what it means: verbs in their dictionary form,
## never the ending), then tap where it goes on the timeline. Only the ending says when it happened. Send it to your
## handler and see what you got right, with the endings lit up. The look: the surveillance pinboard from the concepts.

const W := 1280.0
const H := 720.0
const PER_PHONE := 6
const BOARD := Rect2(36, 26, 836, 448)
const CARD := Vector2(188, 74)
const PAPER := Color(0.93, 0.9, 0.84)
const INK := Color(0.11, 0.1, 0.09)
const PEN_RED := Color(0.7, 0.14, 0.12)
const GOLD := Color(1.0, 0.81, 0.29)
const GREEN := Color(0.3, 0.75, 0.35)
var D: Dictionary
var phones: Array = []             # this game's phones, each with its drawn texts
var p_at := 0                      # which phone
var texts: Array = []              # this phone's texts: {m (from the data), zone ("" or a zone id), card, bubble}
var sel := -1                      # the text in your hand
var checked := false
var right := 0
var total := 0
var test := false
var clock := 0.0
var cork: ImageTexture
var grain: ImageTexture
# screen
var stage: Control
var play_box: Control
var zone_btns := {}                # zone id -> its tappable area on the board
var cards_box: Control             # the pinned cards
var bubbles: VBoxContainer         # the texts on the phone
var phone_who: Label
var banner: Label
var banner_sb: StyleBoxFlat
var look_l: Label                  # the sticky note: what the last word you tapped means
var send_btn: Button
var next_btn: Button
var result_l: RichTextLabel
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
	for z in zone_btns.values(): z.queue_redraw()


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
	var zs: Array = D.zones
	var zw := (BOARD.size.x - 60) / zs.size()
	for i in zs.size():   # each part of the timeline is a place you can tap
		var z := Button.new(); z.position = BOARD.position + Vector2(30 + i * zw, 120); z.size = Vector2(zw, BOARD.size.y - 140); _flat(z)
		z.pressed.connect(_drop.bind(zs[i][0])); z.draw.connect(_draw_zone.bind(z, zs[i][0])); play_box.add_child(z); zone_btns[zs[i][0]] = z
	cards_box = Control.new(); cards_box.size = Vector2(W, H); cards_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; play_box.add_child(cards_box)


func _build_desk() -> void:
	title_l = _label("", 14, Color(0.56, 0.5, 0.45)); title_l.position = Vector2(44, 486); play_box.add_child(title_l)
	banner = _label("", 24, Color(0.1, 0.08, 0.05)); banner.position = Vector2(40, 512); banner.size = Vector2(560, 50); banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner_sb = _box(GOLD, GOLD, 4); banner_sb.content_margin_left = 16; banner_sb.shadow_color = Color(0, 0, 0, 0.5); banner_sb.shadow_size = 8; banner_sb.shadow_offset = Vector2(0, 4)
	banner.add_theme_stylebox_override("normal", banner_sb); play_box.add_child(banner)
	look_l = _label("", 20, Color(0.17, 0.14, 0.09)); look_l.position = Vector2(624, 508); look_l.size = Vector2(230, 0); look_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; look_l.rotation = deg_to_rad(2)
	var ls := _box(Color(0.91, 0.85, 0.54), Color(0.91, 0.85, 0.54), 2); ls.content_margin_left = 10; ls.content_margin_right = 10; ls.content_margin_top = 8; ls.content_margin_bottom = 8; ls.shadow_color = Color(0, 0, 0, 0.5); ls.shadow_size = 6; ls.shadow_offset = Vector2(0, 4)
	look_l.add_theme_stylebox_override("normal", ls); play_box.add_child(look_l)
	result_l = RichTextLabel.new(); result_l.bbcode_enabled = true; result_l.fit_content = true; result_l.scroll_active = false; result_l.position = Vector2(40, 572); result_l.size = Vector2(570, 120)
	result_l.add_theme_font_size_override("normal_font_size", 18); result_l.add_theme_color_override("default_color", Color(0.85, 0.8, 0.72)); result_l.mouse_filter = Control.MOUSE_FILTER_IGNORE; play_box.add_child(result_l)
	send_btn = _desk_button("SEND TO HANDLER  ▸", Vector2(624, 620)); send_btn.pressed.connect(_send); play_box.add_child(send_btn)
	next_btn = _desk_button("NEXT PHONE  ▸", Vector2(624, 620)); next_btn.pressed.connect(_next); play_box.add_child(next_btn)
	var back := Button.new(); back.text = "MENU"; back.add_theme_font_size_override("font_size", 16); back.position = Vector2(40, 676); back.size = Vector2(90, 34)
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://menu.tscn")); play_box.add_child(back)


func _desk_button(s: String, at: Vector2) -> Button:
	var b := Button.new(); b.text = s; b.add_theme_font_size_override("font_size", 22); b.position = at; b.size = Vector2(240, 70)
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

func _start() -> void:   # two phones; each gets 6 texts, with at least two from each part of the timeline
	phones = []
	for src in D.phones:
		var by := {}
		for m in src.msgs: by[m.when] = by.get(m.when, []) + [m]
		var zs: Array = by.keys()
		var counts := {}
		for z in zs: counts[z] = 2
		while counts.values().reduce(func(a, b): return a + b) < PER_PHONE: counts[zs[randi() % zs.size()]] += 1
		var got: Array = []
		for z in zs:
			var pool: Array = by[z].duplicate(); pool.shuffle()
			got += pool.slice(0, counts[z])
		got.shuffle()
		phones.append({"who": src.who, "to": src.to, "msgs": got})
	p_at = 0; right = 0; total = 0
	end_box.visible = false; play_box.visible = true
	_phone()


func _phone() -> void:
	var ph: Dictionary = phones[p_at]
	phone_who.text = ph.to
	title_l.text = "엿보기 // INTERCEPT · PHONE %d / %d · %s, texting %s" % [p_at + 1, phones.size(), ph.who, ph.to]
	for x in bubbles.get_children(): bubbles.remove_child(x); x.queue_free()
	for x in cards_box.get_children(): cards_box.remove_child(x); x.queue_free()
	texts = []
	for m in ph.msgs:
		var t := {"m": m, "zone": "", "card": null, "bubble": null}
		texts.append(t)
		t.bubble = _bubble(texts.size() - 1)
		bubbles.add_child(t.bubble)
	sel = -1; checked = false
	look_l.text = "Tap any word for what it means."
	result_l.text = ""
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
	if checked: return
	look_l.text = "%s\n= %s" % [w[0], w[1]]
	if texts[i].zone != "": _unpin(i)
	sel = i
	_refresh()


func _drop(zone: String) -> void:   # put the text in your hand on that part of the timeline
	if checked or sel < 0: return
	var t: Dictionary = texts[sel]
	t.zone = zone
	sel = -1
	_layout_cards(); _refresh()


func _unpin(i: int) -> void:   # take a card back off the board
	var t: Dictionary = texts[i]
	t.zone = ""
	if t.card: cards_box.remove_child(t.card); t.card.queue_free(); t.card = null
	_layout_cards()


func _layout_cards() -> void:   # cards in each part of the timeline: two columns, top down, in the order you pinned them
	var counts := {}
	for i in texts.size():
		var t: Dictionary = texts[i]
		if t.zone == "": continue
		if t.card == null:
			t.card = _card(i); cards_box.add_child(t.card)
		var k: int = counts.get(t.zone, 0); counts[t.zone] = k + 1
		var z: Button = zone_btns[t.zone]
		t.card.position = z.position + Vector2(8 + (k % 2) * (CARD.x + 12), 44 + (k / 2) * (CARD.y + 22))
		t.card.rotation = deg_to_rad([-2.0, 1.5, 2.5, -1.0, 1.0, -2.5][(i + k) % 6])


func _card(i: int) -> Control:   # an index card with the text on it, pinned
	var t: Dictionary = texts[i]
	var b := Button.new(); b.size = CARD; b.custom_minimum_size = CARD
	var cs := _box(PAPER, PAPER, 1); cs.shadow_color = Color(0, 0, 0, 0.55); cs.shadow_size = 8; cs.shadow_offset = Vector2(2, 6)
	for st in ["normal", "hover", "pressed", "focus", "disabled"]: b.add_theme_stylebox_override(st, cs)
	b.pressed.connect(func(): if not checked: _unpin(i); _refresh())
	var tx := RichTextLabel.new(); tx.bbcode_enabled = true; tx.scroll_active = false; tx.position = Vector2(10, 14); tx.size = CARD - Vector2(20, 18); tx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tx.add_theme_font_size_override("normal_font_size", 18); tx.add_theme_color_override("default_color", INK); tx.text = _said(t.m); b.add_child(tx); b.set_meta("text", tx)
	var pin := Control.new(); pin.position = Vector2(CARD.x / 2, 0); pin.mouse_filter = Control.MOUSE_FILTER_IGNORE; pin.draw.connect(_draw_pin.bind(pin, b)); b.add_child(pin)
	return b


func _said(m: Dictionary, lit := false) -> String:   # the text; afterwards, its ending lit up
	var s := " ".join(m.words.map(func(w): return w[0]))
	if not lit: return s
	var bare := s.trim_suffix(".")
	var at := bare.rfind(m.mark)
	if at < 0: return s
	return "%s[color=#b3241f][u]%s[/u][/color]%s" % [bare.substr(0, at), m.mark, s.substr(at + m.mark.length())]


func _refresh() -> void:   # the bubbles, the banner, the send button: what to do now
	for i in texts.size():
		var t: Dictionary = texts[i]
		var pc: PanelContainer = t.bubble.get_child(0)
		var placed: bool = t.zone != ""
		var sb := _box(Color(0.18, 0.36, 0.78) if not placed else Color(0.15, 0.17, 0.2), GOLD, 16, 3 if i == sel else 0)
		sb.corner_radius_bottom_right = 4; sb.content_margin_left = 10; sb.content_margin_right = 10; sb.content_margin_top = 4; sb.content_margin_bottom = 4
		pc.add_theme_stylebox_override("panel", sb)
		t.bubble.modulate.a = 0.45 if placed else 1.0
	var left := texts.filter(func(t): return t.zone == "").size()
	send_btn.disabled = left > 0
	var s := ""; var col := GOLD
	if checked:
		s = "%d of %d right  ·  NEXT PHONE  →" % [texts.filter(func(t): return t.zone == t.m.when).size(), texts.size()]; col = Color(0.55, 0.85, 0.55)
	elif left == 0: s = "3   Send it to your handler  →"
	elif sel >= 0: s = "2   Tap where it goes on the timeline"
	else: s = "1   Tap a text on the phone"
	banner.text = s; banner_sb.bg_color = col; banner_sb.border_color = col


func _send() -> void:   # in it goes: right and wrong, and the endings lit up
	if checked or texts.any(func(t): return t.zone == ""): return
	checked = true
	var got := 0
	for t in texts:
		var ok: bool = t.zone == t.m.when
		if ok: got += 1
		var tx: RichTextLabel = t.card.get_meta("text"); tx.text = _said(t.m, true)
		t.card.set_meta("ok", ok); t.card.queue_redraw()
		for c in t.card.get_children(): c.queue_redraw()
	right += got; total += texts.size()
	var lines := []
	for z in D.zones: lines.append("[color=#e8d9a0]%s[/color]  ←  %s" % [z[1], D.ending[z[0]]])
	var wrong := texts.filter(func(t): return t.zone != t.m.when)
	var head := "[b]All %d right.[/b]" % texts.size() if wrong.is_empty() else "[b]%d of %d right.[/b] The red-pinned ones are in the wrong place." % [got, texts.size()]
	result_l.text = head + "\n" + "\n".join(lines)
	send_btn.visible = false; next_btn.visible = true
	next_btn.text = "NEXT PHONE  ▸" if p_at < phones.size() - 1 else "REPORT  ▸"
	_refresh()


func _next() -> void:
	p_at += 1
	if p_at < phones.size(): _phone(); return
	play_box.visible = false; end_box.visible = true
	end_l.text = "%d of %d texts placed right.\n%s" % [right, total, "Perfect read. Your handler knows exactly where everyone stands." if right == total else ("Good enough to act on." if right >= total - 2 else "Your handler's not sure what to believe.")]


# ---------------------------------------------------------------- drawing

func _draw_room(c: Control) -> void:   # the dark office, beyond the stage
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.07, 0.06, 0.05))


func _draw_board(c: Control) -> void:   # cork in a wooden frame, the timeline strung across it, lamp light, blind shadows
	var s := c.size
	c.draw_rect(Rect2(Vector2.ZERO, s), Color(0.1, 0.08, 0.06))
	var inner := Rect2(12, 12, s.x - 24, s.y - 24)
	c.draw_texture_rect(cork, inner, true)
	for k in 12:   # the lamp: a warm pool on the board
		c.draw_circle(Vector2(s.x * 0.5, s.y * 0.2), 420.0 - k * 30.0, Color(1, 0.8, 0.55, 0.018))
	var stripes := 18
	for k in stripes:   # light through the blinds, falling off away from the window
		var x0 := -200.0 + k * 70.0
		var a := 0.32 * clampf(1.0 - absf(x0 - s.x * 0.6) / (s.x * 0.8), 0.0, 1.0)
		var poly := PackedVector2Array([Vector2(x0, 12), Vector2(x0 + 24, 12), Vector2(x0 + 24 + 150, s.y - 12), Vector2(x0 + 150, s.y - 12)])
		c.draw_colored_polygon(poly, Color(0, 0, 0, a))
	c.draw_rect(Rect2(Vector2.ZERO, s), Color(0.13, 0.1, 0.075), false, 12.0)   # the frame
	c.draw_rect(Rect2(6, 6, s.x - 12, s.y - 12), Color(0.2, 0.15, 0.11), false, 1.5)
	c.draw_rect(Rect2(Vector2(-2, -2), s + Vector2(4, 4)), Color(0.03, 0.025, 0.02), false, 2.0)
	# the timeline: red string, pinned at both ends and at NOW
	var zs: Array = D.zones
	var y := 92.0
	var x0b := 40.0; var x1b := s.x - 40.0
	var pts := PackedVector2Array()
	for i in 41:
		var f := i / 40.0
		pts.append(Vector2(lerpf(x0b, x1b, f), y + 10.0 * sin(f * PI * zs.size())))   # sags between pins
	c.draw_polyline(pts, Color(0.7, 0.12, 0.1), 2.5, true)
	var zw := (s.x - 60) / zs.size()
	for i in zs.size() + 1:
		var px := 30 + i * zw
		_pushpin(c, Vector2(clampf(px, x0b, x1b), y), Color(0.85, 0.2, 0.16))
	for i in zs.size():   # each part's tag, hanging off the string
		var r := Rect2(30 + i * zw + zw / 2 - 90, y + 14, 180, 34)
		c.draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0, 0, 0, 0.4)); c.draw_rect(r, Color(0.85, 0.8, 0.68))
		c.draw_string(get_theme_default_font(), Vector2(r.position.x, r.position.y + 24), zs[i][1], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 18, INK)
	if zs.size() == 2:   # NOW, where the two halves meet
		var nx := 30 + zw
		c.draw_string(get_theme_default_font(), Vector2(nx - 40, y - 16), "NOW", HORIZONTAL_ALIGNMENT_CENTER, 80, 16, Color(1, 0.88, 0.6))
	c.draw_string(get_theme_default_font(), Vector2(30, 46), "TONIGHT", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.85, 0.78, 0.65, 0.8))
	c.draw_texture_rect(grain, inner, true, Color(1, 1, 1, 0.12))


func _pushpin(c: CanvasItem, at: Vector2, col: Color) -> void:
	c.draw_circle(at + Vector2(2, 3), 8, Color(0, 0, 0, 0.45))
	c.draw_circle(at, 8, col.darkened(0.35)); c.draw_circle(at - Vector2(2, 2), 5.5, col); c.draw_circle(at - Vector2(3.5, 3.5), 2, Color(1, 1, 1, 0.55))


func _draw_zone(z: Button, id: String) -> void:   # where a text can go: glows when you're holding one
	var r := Rect2(Vector2.ZERO, z.size)
	if sel >= 0 and not checked:
		var a := 0.35 + 0.3 * absf(sin(clock * 4.0))
		z.draw_rect(r.grow(-4), Color(GOLD.r, GOLD.g, GOLD.b, 0.06))
		z.draw_rect(r.grow(-4), Color(GOLD.r, GOLD.g, GOLD.b, a), false, 2.5)


func _draw_pin(p: Control, card: Button) -> void:   # red until it's checked; then green right, red wrong (and a cross)
	var col := Color(0.85, 0.2, 0.16)
	if checked and card.has_meta("ok"): col = GREEN if card.get_meta("ok") else Color(0.85, 0.2, 0.16)
	_pushpin(p, Vector2.ZERO, col)
	if checked and card.has_meta("ok") and not card.get_meta("ok"):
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


func _run_test() -> void:
	get_window().position = Vector2i(-3000, 60)
	await get_tree().process_frame
	print("== intercept")
	var bad := []
	var words_ok := true
	var stop := ["아침", "저녁", "어제", "내일", "오늘", "이따", "나중", "아까", "밤에", "벌써", "곧", "지금", "방금"]
	for ph in D.phones:
		var seen := {}
		for m in ph.msgs:
			var s := " ".join(m.words.map(func(w): return w[0]))
			if not s.trim_suffix(".").ends_with(m.mark): bad.append(s)
			if stop.any(func(x): return s.contains(x)): bad.append("time word: " + s)
			if not D.ending.has(m.when): bad.append("no zone: " + s)
			var verb: String = m.words[-2][1] if m.when == "later" else m.words[-1][1]
			if seen.has(verb): bad.append("same verb twice: " + s)
			seen[verb] = 1
			for w in m.words:
				if w[1] == "" : words_ok = false
	_check(bad.is_empty(), "every text: no time words, its ending is the end of the text, a different verb each time %s" % str(bad))
	_check(words_ok, "every word means something when tapped")
	_check(phones.size() == D.phones.size() and phones.all(func(p): return p.msgs.size() == PER_PHONE), "a game: %d phones, %d texts each" % [phones.size(), PER_PHONE])
	_check(phones.all(func(p): return D.zones.all(func(z): return p.msgs.filter(func(m): return m.when == z[0]).size() >= 2)), "every phone has at least two texts for each part of the timeline")
	_check(bubbles.get_child_count() == PER_PHONE and send_btn.disabled and banner.text.begins_with("1"), "a phone: six texts, SEND locked, the banner says step 1")
	await _shot("intercept_start")
	_tap_word(0); await get_tree().process_frame
	var verb_gloss: String = texts[0].m.words[-1][1]
	_check(sel == 0 and look_l.text.contains(verb_gloss) and banner.text.begins_with("2"), "tap a word: that text is in your hand, and the note says what the word means (never the ending)")
	_drop(texts[0].m.when); await get_tree().process_frame
	_check(texts[0].zone == texts[0].m.when and texts[0].card != null and sel == -1, "tap the timeline: the text goes up on the board as a pinned card")
	texts[0].card.pressed.emit(); await get_tree().process_frame
	_check(texts[0].zone == "" and texts[0].card == null, "tap a pinned card before sending: it comes back off the board")
	var other := {"done": "later", "later": "done"}
	for i in texts.size():   # all right but the first
		_tap_word(i)
		_drop(texts[i].m.when if i > 0 else other[texts[i].m.when])
	await get_tree().process_frame
	_check(not send_btn.disabled and banner.text.begins_with("3"), "all six placed: SEND unlocks")
	await _shot("intercept_placed")
	send_btn.pressed.emit(); await get_tree().process_frame
	var lit: String = (texts[1].card.get_meta("text") as RichTextLabel).text
	_check(checked and right == PER_PHONE - 1 and next_btn.visible and lit.contains("[u]" + texts[1].m.mark), "send: %d of 6 right, the endings lit up, NEXT PHONE" % right)
	_check(result_l.text.contains(D.ending.done) and result_l.text.contains(D.ending.later), "afterwards: what each ending means")
	await _shot("intercept_checked")
	_tap_word(2); _drop("done"); await get_tree().process_frame
	_check(texts[2].zone == texts[2].m.when, "after sending, cards stay put")
	next_btn.pressed.emit(); await get_tree().process_frame
	_check(p_at == 1 and not checked and bubbles.get_child_count() == PER_PHONE and cards_box.get_child_count() == 0, "next phone: someone else's texts, a clean board")
	for i in texts.size(): _tap_word(i); _drop(texts[i].m.when)
	send_btn.pressed.emit(); next_btn.pressed.emit(); await get_tree().process_frame
	_check(end_box.visible and end_l.text.begins_with("%d of %d" % [PER_PHONE * 2 - 1, PER_PHONE * 2]), "after the last phone: the report (%s)" % end_l.text.split("\n")[0])
	await _shot("intercept_end")
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)
