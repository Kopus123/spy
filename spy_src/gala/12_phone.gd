# ---------------------------------------------------------------- the phone's log: the last lines you heard, to play again

# Every line said close enough for you to read it goes on your phone, newest first, ten at most (the oldest drop off).
# Who said it is written the way you'd describe them in Korean, by what they're wearing: follow it, and you know who's who.
const HEARD_MAX := 10
const COLOR_KO := {"pale grey": "연회색", "black": "검은", "navy": "남색", "charcoal": "진회색", "white": "흰", "red": "빨간",
	"slate blue": "청회색", "brown": "갈색", "lavender": "연보라색", "teal": "청록색", "amber": "주황색"}
var heard: Array = []              # [{who, text, clip}], newest first
var heard_box: VBoxContainer
var log_voice: AudioStreamPlayer
var phone_scroll: ScrollContainer
var phone_pages := {}              # heard · who · cover
var phone_tab_btns := {}
var phone_tab := ""


func _phone_tab(k: String) -> void:
	phone_tab = k
	for p in phone_pages: phone_pages[p].visible = p == k; phone_tab_btns[p].button_pressed = p == k
	phone_scroll.scroll_vertical = 0


func _drag_through(n: Node) -> void:   # buttons in a scrolling list: a drag that starts on one still scrolls the list (a tap still taps)
	for c in n.get_children():
		if c is BaseButton and not (c in phone_tab_btns.values()): (c as Control).mouse_filter = Control.MOUSE_FILTER_PASS
		_drag_through(c)


func _who_ko(p: Dictionary) -> String:   # 빨간 옷 여자 · 가면 쓴 남자 · 바텐더
	if p.role in ["security", "guard", "doorman"]: return "가면 쓴 남자"
	if p.role == "bartender": return "바텐더"
	if p.role == "buyer": return "하늘색 옷 남자"
	return "%s 옷 %s" % [COLOR_KO.get(look_names.get(p.id, ""), "검은"), "여자" if p.id in FEMALE else "남자"]


func _hear(p: Dictionary, text: String, clip: String) -> void:   # they said it: if you were close enough to read it, it's on your phone
	if text == "" or p.get("gone", false) or player.position.distance_to(p.body.position) >= HEAR: return
	heard.push_front({"who": _who_ko(p), "text": text, "clip": clip})
	if heard.size() > HEARD_MAX: heard.resize(HEARD_MAX)
	_heard_ui()


func _heard_ui() -> void:
	if heard_box == null: return
	for c in heard_box.get_children(): c.queue_free()
	if heard.is_empty():
		var e := _label(18); e.text = "Nothing yet. Stand close enough to read what people say."; e.modulate = Color(0.7, 0.7, 0.7)
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; heard_box.add_child(e); return
	for h in heard:
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 8); heard_box.add_child(row)
		var play := _btn("▶", 22, Vector2(56, 52)); play.pressed.connect(_replay.bind(h.clip)); row.add_child(play)
		var fl := HFlowContainer.new(); fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; fl.add_theme_constant_override("h_separation", 0); fl.add_theme_constant_override("v_separation", 0); row.add_child(fl)
		var w := _label(24); w.text = h.who + ": "; w.modulate = Color(1, 0.85, 0.5); w.custom_minimum_size.y = 56; w.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; fl.add_child(w)
		for wd in _words_of(h.text):   # it reads as a sentence: each word underlined, and tapping it looks it up (a translation beside it isn't tappable)
			var b := _btn(wd[0], 26, Vector2(0, 56)); b.add_theme_stylebox_override("normal", _word_style(0.0))
			b.add_theme_stylebox_override("hover", _word_style(0.0)); b.add_theme_stylebox_override("pressed", _word_style(0.18)); b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			b.draw.connect(_underline.bind(b))
			b.pressed.connect(_search.bind(wd[0])); fl.add_child(b)
			if wd[1] != "":
				var g := _label(16); g.text = "(%s) " % wd[1]; g.modulate = Color(0.75, 0.75, 0.8); g.custom_minimum_size.y = 56; g.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; fl.add_child(g)
	_drag_through(heard_box)


func _word_style(a: float) -> StyleBoxFlat:   # invisible, but the tap area is bigger than the word (and a soft flash when pressed)
	var s := StyleBoxFlat.new(); s.bg_color = Color(1, 1, 1, a); s.set_corner_radius_all(8)
	s.content_margin_left = 5; s.content_margin_right = 5; s.content_margin_top = 8; s.content_margin_bottom = 8; return s


func _underline(b: Button) -> void:   # a line under the word itself, like a link
	var f := b.get_theme_font("font"); var tw := f.get_string_size(b.text.trim_suffix(".").trim_suffix(",").trim_suffix("?"), HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	var x := (b.size.x - f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x) / 2.0
	b.draw_line(Vector2(x, b.size.y - 10), Vector2(x + tw, b.size.y - 10), Color(0.6, 0.75, 1.0, 0.8), 2.0)


func _words_of(text: String) -> Array:   # "최 사장님[President Choi]이 저" → [["최", ""], ["사장님이", "President Choi"], ["저", ""]]
	var out := []; var word := ""; var gloss := ""; var inside := false
	for ch in text + " ":
		if ch == "[": inside = true
		elif ch == "]": inside = false
		elif inside: gloss += ch
		elif ch == " ":
			if word != "": out.append([word, gloss])
			word = ""; gloss = ""
		else: word += ch
	return out


func _replay(clip: String) -> void:
	log_voice.stream = _clip(clip); log_voice.play(); played.append("replay_" + clip)


# ---------------------------------------------------------------- tap a word: the phone "searches" it, and shows its parts in colour

const PART_COLOR := {"word": Color(0.35, 0.62, 1.0), "particle": Color(1.0, 0.45, 0.45), "honor": Color(0.4, 0.85, 0.5),
	"tense": Color(1.0, 0.66, 0.25), "end": Color(0.76, 0.5, 1.0)}
const PART_NAME := {"word": "the word", "particle": "particle", "honor": "respect", "tense": "tense", "end": "ending"}
var words := {}                    # what every word people say is made of (spy/words.json)
var search_ui: PanelContainer
var search_box: Label
var search_body: VBoxContainer
var looked: Array = []             # (tester) words you searched


func _load_words() -> void:
	var f := FileAccess.open("res://words.json", FileAccess.READ)
	if f: words = JSON.parse_string(f.get_as_text())


func _word_key(tok: String) -> String:   # "방[room]에" → 방에 · "들어가셨어요." → 들어가셨어요
	var r := RegEx.new(); r.compile("\\[[^\\]]*\\]|[^가-힣A-Za-z0-9]")
	return r.sub(tok, "", true)


func _search_screen(root: Control) -> void:   # a search engine, on your phone
	search_ui = PanelContainer.new(); root.add_child(search_ui)
	var st := StyleBoxFlat.new(); st.bg_color = Color(0.98, 0.98, 0.99); st.set_corner_radius_all(14); st.set_content_margin_all(16)
	search_ui.add_theme_stylebox_override("panel", st)
	search_ui.anchor_left = 1; search_ui.anchor_right = 1; search_ui.anchor_top = 0; search_ui.anchor_bottom = 1
	search_ui.offset_left = -520; search_ui.offset_right = -16; search_ui.offset_top = 100; search_ui.offset_bottom = -16
	var sc := ScrollContainer.new(); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; search_ui.add_child(sc)
	var box := VBoxContainer.new(); box.size_flags_horizontal = Control.SIZE_EXPAND_FILL; box.add_theme_constant_override("separation", 10); sc.add_child(box)
	var top := HBoxContainer.new(); box.add_child(top)
	var back := _btn("←", 26, Vector2(56, 50)); back.pressed.connect(func(): search_ui.visible = false); top.add_child(back)
	var logo := RichTextLabel.new(); logo.bbcode_enabled = true; logo.fit_content = true; logo.scroll_active = false
	logo.size_flags_horizontal = Control.SIZE_EXPAND_FILL; logo.add_theme_font_size_override("normal_font_size", 40)
	logo.text = "[center][color=#4285f4]구[/color][color=#ea4335]골[/color][/center]"   # (구골: a search engine, in Korean)
	top.add_child(logo)
	var bar := PanelContainer.new(); var bs := StyleBoxFlat.new(); bs.bg_color = Color.WHITE; bs.border_color = Color(0.85, 0.86, 0.88)
	bs.set_border_width_all(2); bs.set_corner_radius_all(24); bs.content_margin_left = 20; bs.content_margin_right = 20; bs.content_margin_top = 8; bs.content_margin_bottom = 8
	bar.add_theme_stylebox_override("panel", bs); box.add_child(bar)
	search_box = Label.new(); search_box.add_theme_font_size_override("font_size", 24); search_box.add_theme_color_override("font_color", Color(0.15, 0.15, 0.2)); bar.add_child(search_box)
	search_body = VBoxContainer.new(); search_body.add_theme_constant_override("separation", 10); box.add_child(search_body)
	search_ui.visible = false


func _search(tok: String) -> void:   # "searching…", then the result
	var k := _word_key(tok)
	if k == "": return
	looked.append(k)
	search_box.text = "⌕  " + k
	for c in search_body.get_children(): c.queue_free()
	search_ui.visible = true
	var d: Dictionary = words.get(k, {})
	var dark := Color(0.15, 0.15, 0.2)
	if d.is_empty():
		var n := Label.new(); n.text = "No results for \"%s\"." % k; n.add_theme_font_size_override("font_size", 22); n.add_theme_color_override("font_color", dark); search_body.add_child(n)
		return
	var hd := Label.new(); hd.text = "%s  ·  %s" % [d.base, d.en]; hd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hd.add_theme_font_size_override("font_size", 24); hd.add_theme_color_override("font_color", Color(0.1, 0.2, 0.6)); search_body.add_child(hd)
	var pic := Control.new(); pic.set_meta("parts", d.parts); pic.custom_minimum_size = Vector2(0, 260)
	pic.draw.connect(_draw_parts.bind(pic)); search_body.add_child(pic)


func _draw_parts(c: Control) -> void:   # the word big, each part in its colour, an arrow down from each to what it means
	var parts: Array = c.get_meta("parts")
	var font := c.get_theme_default_font(); var big := 64; var small := 20
	var widths := parts.map(func(p): return font.get_string_size(p[0], HORIZONTAL_ALIGNMENT_LEFT, -1, big).x)
	var total := 0.0
	for w in widths: total += w
	var x := (c.size.x - total) / 2.0
	var col_w := c.size.x / parts.size()   # each meaning gets its own column, in the same order as the parts: arrows never cross a label
	var top := 175.0; var bottom := top
	for i in parts.size():
		var p: Array = parts[i]; var col: Color = PART_COLOR[p[2]]; var w: float = widths[i]
		c.draw_string(font, Vector2(x, 70), p[0], HORIZONTAL_ALIGNMENT_LEFT, -1, big, col)
		c.draw_line(Vector2(x + 3, 84), Vector2(x + w - 3, 84), col, 4.0)   # underline: this much is this part
		var from := Vector2(x + w / 2.0, 92); var to := Vector2(col_w * (i + 0.5), top - 28)
		c.draw_line(from, to, col, 2.0)   # (straight down, or slanting off to its column)
		var dir := (to - from).normalized(); var side := Vector2(-dir.y, dir.x) * 7.0
		c.draw_colored_polygon(PackedVector2Array([to - dir * 12.0 + side, to - dir * 12.0 - side, to]), col)
		var y := top
		for line in _wrap(font, p[1], small, col_w - 8.0):   # what it means, wrapped to fit its column
			var tw := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
			c.draw_string(font, Vector2(col_w * (i + 0.5) - tw / 2.0, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, small, col.darkened(0.25))
			y += 24.0
		bottom = maxf(bottom, y)
		x += w
	if c.custom_minimum_size.y < bottom: c.custom_minimum_size.y = bottom + 8.0


func _wrap(font: Font, text: String, size: int, width: float) -> Array:   # split into lines no wider than width
	var lines := []; var cur := ""
	for wd in text.split(" ", false):
		var t := wd if cur == "" else cur + " " + wd
		if cur != "" and font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width: lines.append(cur); cur = wd
		else: cur = t
	if cur != "": lines.append(cur)
	return lines
