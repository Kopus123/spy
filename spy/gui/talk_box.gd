extends Control
## The dialog box from the fortress design: fret-wood frame, aged paper with the ink wireframe, a red lacquer name plaque,
## the line word by word in Song Myung with dashed underlines; tap a word and its meaning shows on a small card under it.
## 다음 goes on; on the last line, your reply (if any) is a button. Fits any screen: full width, about a third of the height.
##   var box := TalkBox.new(); layer.add_child(box)
##   box.say(lines, reply, gloss, func(): ...)     # lines: [{who: "왕 · the King", ko: "..."}]

const H := 250.0
var F_SONG: Font = load("res://fonts/SongMyung-Regular.ttf")
var F_GOWUN: Font = load("res://fonts/GowunBatang-Regular.ttf")
var F_GOWUN_B: Font = load("res://fonts/GowunBatang-Bold.ttf")
var F_SANS := SystemFont.new()
var frame: Panel
var paper: Control
var words: HFlowContainer
var who_l: Label
var who_en: Label
var next_b: Button
var reply_b: Button
var card: PanelContainer
var card_l: Label
var tip: Panel
var open_word: Variant = null
var queue: Array = []
var reply := ""
var gloss := {}
var then: Callable
var choices: HBoxContainer          # an order being given: the sentence with its blank, a question, big buttons
var ask_l: Label
var close_b: Button
var ko_text := ""                    # the line on screen, plain (for testers)
signal line_shown(who: String)       # each time a line comes up (who's speaking)
signal looked_up(word: String)       # a word was tapped for its meaning (as key_of gives it)
signal closed                        # the box went away (someone waiting to speak can now)
var opened := 0                      # counts say() / choose(): a choice whose answer opens nothing new closes the box
var taps: Array = [[-9999, Vector2(-999, -999)], [-9999, Vector2(-999, -999)]]   # the last two presses anywhere: [msec, where]


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_IGNORE; visible = false
	F_SANS.font_names = PackedStringArray(["Noto Sans KR", "Noto Sans CJK KR", "sans-serif"])
	var th := Theme.new(); th.default_font = F_GOWUN; theme = th
	frame = Panel.new(); var st := StyleBoxTexture.new(); st.texture = _ui("dlg_frame.jpg")
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: st.set_texture_margin(side, 40)
	frame.add_theme_stylebox_override("panel", st); add_child(frame)
	paper = Control.new(); paper.clip_contents = true; paper.position = Vector2(14, 14); frame.add_child(paper)
	var art := TextureRect.new(); art.texture = _ui("dlg_paper.jpg"); art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; art.stretch_mode = TextureRect.STRETCH_SCALE
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE; art.name = "art"; paper.add_child(art)
	var edge := Panel.new(); edge.mouse_filter = Control.MOUSE_FILTER_IGNORE; edge.name = "edge"; edge.z_index = 1
	var es := StyleBoxFlat.new(); es.draw_center = false; es.border_color = Color(0.165, 0.1, 0.055); es.set_border_width_all(2); edge.add_theme_stylebox_override("panel", es); paper.add_child(edge)
	words = HFlowContainer.new(); words.position = Vector2(44, 16)
	words.add_theme_constant_override("h_separation", 22); words.add_theme_constant_override("v_separation", 14); paper.add_child(words)
	next_b = button(paper, "다음", 36, Vector2(190, 84)); next_b.pressed.connect(_next); chevron(next_b, "chev.png", Vector2(16, 22))
	reply_b = button(paper, "", 28, Vector2(900, 76)); reply_b.visible = false; reply_b.pressed.connect(_end)
	var plq := PanelContainer.new(); plq.position = Vector2(36, -26); var pst := StyleBoxTexture.new(); pst.texture = _ui("plaque.jpg")
	pst.content_margin_left = 18; pst.content_margin_right = 18; pst.content_margin_top = 4; pst.content_margin_bottom = 4; plq.add_theme_stylebox_override("panel", pst); frame.add_child(plq)
	var prow := HBoxContainer.new(); prow.add_theme_constant_override("separation", 10); plq.add_child(prow)
	who_l = _label(prow, 27, Color(0.96, 0.92, 0.82)); who_l.add_theme_font_override("font", F_SONG)
	who_l.add_theme_color_override("font_outline_color", Color(0, 0, 0)); who_l.add_theme_constant_override("outline_size", 2)
	who_en = _label(prow, 17, Color(0.96, 0.92, 0.82)); who_en.add_theme_font_override("font", F_SANS); who_en.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card = PanelContainer.new(); var cst := StyleBoxFlat.new(); cst.bg_color = Color(0.973, 0.925, 0.808); cst.border_color = Color(0.42, 0.29, 0.165)
	cst.set_border_width_all(2); cst.set_corner_radius_all(6); cst.content_margin_left = 18; cst.content_margin_right = 18; cst.content_margin_top = 6; cst.content_margin_bottom = 8
	cst.shadow_color = Color(0.16, 0.1, 0.04, 0.35); cst.shadow_size = 6; cst.shadow_offset = Vector2(0, 3)
	card.add_theme_stylebox_override("panel", cst); card.visible = false; card.z_index = 5; card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip = Panel.new(); var tst := StyleBoxFlat.new(); tst.bg_color = cst.bg_color; tst.border_color = cst.border_color; tst.border_width_left = 2; tst.border_width_top = 2
	tip.add_theme_stylebox_override("panel", tst); tip.size = Vector2(14, 14); tip.rotation = PI / 4; tip.z_index = 6; tip.visible = false; tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(tip); frame.add_child(card)
	card_l = _label(card, 22, Color(0.137, 0.09, 0.063)); card_l.add_theme_font_override("font", F_GOWUN_B)
	ask_l = _label(paper, 22, Color(0.31, 0.2, 0.09)); ask_l.position = Vector2(46, 78); ask_l.visible = false
	choices = HBoxContainer.new(); choices.add_theme_constant_override("separation", 24); choices.position = Vector2(40, 112); paper.add_child(choices)
	choices.mouse_filter = Control.MOUSE_FILTER_IGNORE   # (the empty row mustn't swallow taps meant for 다음)
	close_b = button(paper, "✕", 30, Vector2(84, 76)); close_b.visible = false; close_b.pressed.connect(func(): _clear_choices(); visible = false)


func _ready() -> void:
	get_viewport().size_changed.connect(_layout); _layout()


func _ui(name: String) -> Texture2D:
	return load("res://ui/" + name)


func _label(parent: Node, size: int, col: Color) -> Label:
	var l := Label.new(); l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", col); parent.add_child(l); return l


func button(parent: Node, s: String, size: int, sz: Vector2) -> Button:
	var b := Button.new(); b.text = s; b.add_theme_font_size_override("font_size", size); b.size = sz; b.custom_minimum_size = sz
	var name := "btn_%dx%d.png" % [int(sz.x), int(sz.y)]
	var st: StyleBox
	if ResourceLoader.exists("res://ui/" + name):
		var t := StyleBoxTexture.new(); t.texture = _ui(name); t.content_margin_left = 14; t.content_margin_right = 14; t.content_margin_top = 8; t.content_margin_bottom = 8; st = t
	else:
		var t := StyleBoxTexture.new(); t.texture = _ui("btn.png")
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: t.set_texture_margin(side, 16)
		t.content_margin_left = 14; t.content_margin_right = 14; st = t
	for k in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(k, st)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: b.add_theme_color_override(k, Color(0.953, 0.89, 0.753))
	b.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.03)); b.add_theme_constant_override("outline_size", 3); b.add_theme_font_override("font", F_SONG)
	parent.add_child(b); return b


func chevron(b: Button, tex: String, sz: Vector2) -> void:   # a brass chevron right after the label; the pair centred together
	var c := TextureRect.new(); c.texture = _ui(tex); c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; c.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	c.size = sz; c.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(c)
	var fs: int = b.get_theme_font_size("font_size"); var tw: float = F_SONG.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var gap := 8.0; var x0 := (b.custom_minimum_size.x - (tw + gap + sz.x)) / 2.0
	var st: StyleBox = b.get_theme_stylebox("normal").duplicate(); st.content_margin_left = x0; st.content_margin_right = b.custom_minimum_size.x - x0 - tw
	for k in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(k, st)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	c.position = Vector2(x0 + tw + gap, (b.custom_minimum_size.y - sz.y) / 2.0 + 1)


func _layout() -> void:
	var r := get_viewport().get_visible_rect().size
	size = r
	frame.position = Vector2(10, r.y - H - 8); frame.size = Vector2(r.x - 20, H)
	paper.size = frame.size - Vector2(28, 28)
	var art: TextureRect = paper.get_node("art"); art.size = Vector2(paper.size.x, paper.size.x * 632.0 / 2464.0)
	(paper.get_node("edge") as Panel).size = paper.size
	words.size = Vector2(paper.size.x - 88, 120)
	next_b.position = Vector2(paper.size.x - 30 - 190, paper.size.y - 26 - 84)
	reply_b.size = Vector2(minf(900, paper.size.x - 100), 76); reply_b.custom_minimum_size = reply_b.size
	reply_b.position = Vector2(44, paper.size.y - 26 - 76)
	close_b.position = Vector2(paper.size.x - 100, 10)


func _input(e: InputEvent) -> void:
	if e.device == InputEvent.DEVICE_ID_EMULATION: return   # (a touch also makes a pretend mouse click, and a click a pretend touch: count each press once)
	if (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed) or (e is InputEventScreenTouch and e.pressed and e.index == 0):
		taps = [taps[1], [Time.get_ticks_msec(), e.position]]


func double_tap() -> bool:   # this press came right on top of the last one: a second tap that fell through onto whatever came up under it
	return taps[1][0] - taps[0][0] < 800 and (taps[1][1] as Vector2).distance_to(taps[0][1]) < 60   # (the playtest: tapping 다음 at a reading pace, one tap too many fired 검토 or a quiz choice; 0.4 s caught only fast taps)


func say(lines: Array, reply_text: String, gl: Dictionary, done: Callable) -> void:
	opened += 1
	_clear_choices()
	queue = lines.duplicate(); reply = reply_text; gloss = gl; then = done
	visible = true; _show()


func choose(who: String, frame_ko: String, ask_en: String, opts: Array, gl: Dictionary, done: Callable) -> void:   # opts: [[button text, value]]; done(value)
	opened += 1
	gloss = gl; visible = true; queue = []
	var wp: PackedStringArray = who.split(" · "); who_l.text = wp[0]; who_en.text = wp[1] if wp.size() > 1 else ""
	_words(frame_ko); next_b.visible = false; reply_b.visible = false
	ask_l.text = ask_en; ask_l.visible = true; close_b.visible = true
	for c in choices.get_children(): choices.remove_child(c); c.queue_free()
	var w := floorf(minf(376.0, (paper.size.x - 80 - (opts.size() - 1) * 24) / maxf(opts.size(), 1)))
	for o in opts:
		var b := button(choices, String(o[0]), 26, Vector2(w, 96))
		var v: Variant = o[1]
		b.pressed.connect(func():
			if double_tap(): return   # (a fast tap meant for the button that was here a moment ago)
			_clear_choices(); var n := opened; done.call(v)
			if opened == n: visible = false)   # (the answer led nowhere new: close, don't leave an empty box up)
	choices.position.x = (paper.size.x - opts.size() * w - (opts.size() - 1) * 24) / 2.0


func choice(text: String) -> Button:   # (testers) the choice button that starts with this
	for b in choices.get_children():
		if b is Button and String(b.text).begins_with(text): return b
	return null


func _clear_choices() -> void:   # (out of the row at once; freed after the tap that chose is done)
	for c in choices.get_children(): choices.remove_child(c); c.queue_free()
	ask_l.visible = false; close_b.visible = false; choices.size = Vector2.ZERO


func key_of(w: String) -> String:   # a word as the glossary knows it: no punctuation
	return RegEx.create_from_string("[.,!?'…\"]").sub(w, "", true)


func _show() -> void:
	var l: Dictionary = queue[0]
	var wp: PackedStringArray = String(l.who).split(" · ")
	who_l.text = wp[0]; who_en.text = wp[1] if wp.size() > 1 else ""
	_words(l.ko)
	var last := queue.size() == 1
	reply_b.visible = last and reply != ""; reply_b.text = "▶  " + reply; reply_b.add_theme_font_size_override("font_size", 28 if reply.length() < 24 else 22)
	next_b.visible = not reply_b.visible
	line_shown.emit(String(l.who))


func _words(ko: String) -> void:   # each word in ink with a dashed underline; tap it for its meaning
	ko_text = ko; card.visible = false; tip.visible = false; open_word = null
	for c in words.get_children(): c.free()
	for w in ko.split(" ", false):
		var g: String = gloss.get(key_of(w), "")
		var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 0); words.add_child(col)
		var b := Button.new(); b.text = w; b.flat = true; b.add_theme_font_size_override("font_size", 36); b.add_theme_font_override("font", F_SONG)
		for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: b.add_theme_color_override(st, Color(0.137, 0.09, 0.063))
		for k in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
		col.add_child(b)
		if g != "":
			var u := TextureRect.new(); u.texture = _ui("dash.png"); u.stretch_mode = TextureRect.STRETCH_TILE; u.custom_minimum_size = Vector2(0, 4); u.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			u.mouse_filter = Control.MOUSE_FILTER_IGNORE; col.add_child(u)
			b.pressed.connect(func(): tap_word(b, g))


func word_button(i: int) -> Button:   # (testers) the i-th word on screen
	return words.get_child(i).get_child(0)


func tap_word(b: Button, g: String) -> void:
	if open_word == b: card.visible = false; tip.visible = false; open_word = null; return
	looked_up.emit(key_of(b.text))
	open_word = b; card_l.text = g; card.visible = true; tip.visible = true; card.reset_size()
	var at := b.get_global_rect(); var base := frame.get_global_rect().position
	card.position = Vector2(clampf(at.get_center().x - base.x - card.size.x / 2, 16, frame.size.x - card.size.x - 16), at.end.y - base.y + 14)   # (kept on the paper)
	tip.position = Vector2(at.get_center().x - base.x, card.position.y - 8)


func _next() -> void:
	if queue.size() > 1: queue.pop_front(); _show()
	else: _end()


func skip() -> void:   # (while developing) straight to the end, as if you'd replied
	if visible: queue = [queue.back()]; _end()


func _end() -> void:
	visible = false; closed.emit()
	if then.is_valid(): then.call()
