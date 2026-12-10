extends Control
const Lines = preload("res://core/lines.gd")   # the Korean comes from spy/data/night.json
const Progress = preload("res://minigames/progress.gd")   # your mistake log: weak endings come back more often
## Endings game: One night (하룻밤), watched on the building's CCTV. A branching night at the gala: someone says something,
## and you pick one of three replies that are the same sentence with different endings (the time, politeness, respect).
## Your handler cuts in on the earpiece too: an old friend, so casual (Who's listening, folded in). What you say changes
## what happens next: slip at the door and security checks your bag; tell your handler you already met the assistant and
## you walk into the broker's room cold. Every slip raises suspicion; three and you're blown. Get the broker right for the drive.

const TIME := 15.0                 # to answer before the silence gets awkward
const BLOWN := 3
const W := 1280.0
const H := 720.0
const AMBER := Color(1.0, 0.81, 0.29)
const INK := Color(0.84, 0.89, 0.92)
const DIM := Color(0.56, 0.64, 0.69)
const RED := Color(1.0, 0.29, 0.24)
const GREEN := Color(0.56, 0.82, 0.54)
const CAMS := ["CAM 01 · LOBBY · 1F", "CAM 02 · SECURITY DESK · 1F", "CAM 03 · BALLROOM · 42F", "CAM 04 · HALLWAY · 42F", "CAM 07 · BACK ROOM · 42F"]
static var D: Dictionary = Lines.data("night")
var at := ""                       # the beat you're in
var scene_no := 0
var sus := 0
var flags := {}
var got_drive := false
var t := 0.0
var live := false
var picked: Array = []             # the reply you gave [text, kind]
var path: Array = []               # (the beats you went through)
var clock := 0.0
var mic := 0.0
var test := false
var voice: AudioStreamPlayer
var clips := {}
var said: Array = []
var stage: Control
var feed: Control
var hud: Control
var who_l: Label
var line_l: Label
var en_l: Label
var hear_btn: Button
var want_l: Label
var timer_l: Label
var bar: Control
var opt_box: HBoxContainer
var result_l: RichTextLabel
var next_btn: Button
var end_box: Panel
var end_l: Label


func _ready() -> void:
	test = "--nighttest" in OS.get_cmdline_user_args()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	voice = AudioStreamPlayer.new(); add_child(voice)
	var bg := ColorRect.new(); bg.color = Color(0.024, 0.031, 0.04); bg.set_anchors_preset(Control.PRESET_FULL_RECT); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(bg)
	stage = Control.new(); stage.size = Vector2(W, H); stage.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(stage)
	feed = Control.new(); feed.size = Vector2(W, H); feed.mouse_filter = Control.MOUSE_FILTER_IGNORE; feed.draw.connect(_draw_feed.bind(feed)); stage.add_child(feed)
	hud = Control.new(); hud.size = Vector2(W, H); hud.mouse_filter = Control.MOUSE_FILTER_IGNORE; hud.draw.connect(_draw_hud.bind(hud)); stage.add_child(hud)
	_build_talk(); _build_reply()
	end_box = _build_end()
	var back := _button("MENU", 16, Vector2(100, 36)); back.position = Vector2(1164, 8); back.pressed.connect(func(): get_tree().change_scene_to_file("res://gui/menu.tscn")); stage.add_child(back)
	_start()
	if test: _run_test()


func _process(dt: float) -> void:
	clock += dt
	var vp := get_viewport_rect().size
	stage.position = Vector2(vp.x / 2 - W / 2, vp.y / 2 - H / 2)
	mic = lerpf(mic, (0.45 + 0.55 * absf(sin(clock * 17.0) * sin(clock * 5.3))) if voice.playing else 0.08, 1.0 - exp(-12.0 * dt))
	if live:
		t -= dt
		timer_l.text = "REPLY IN %ds" % int(ceil(maxf(t, 0.0)))
		timer_l.add_theme_color_override("font_color", AMBER if t > TIME * 0.33 else RED)
		if t <= 0.0: _reply(["", "silent"])
	feed.queue_redraw(); hud.queue_redraw(); bar.queue_redraw()


# ---------------------------------------------------------------- building it

func _label(s: String, size: int, col: Color) -> Label:
	var l := Label.new(); l.text = s; l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", col); l.mouse_filter = Control.MOUSE_FILTER_IGNORE; return l


func _box(col: Color, edge: Color, border := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new(); s.bg_color = col; s.border_color = edge; s.set_border_width_all(border); return s


func _button(s: String, size: int, min: Vector2) -> Button:   # one colour whatever your finger does
	var b := Button.new(); b.text = s; b.add_theme_font_size_override("font_size", size); b.custom_minimum_size = min; b.size = min
	for st in ["normal", "hover", "focus"]: b.add_theme_stylebox_override(st, _box(Color(0.03, 0.05, 0.06, 0.9), Color(0.27, 0.34, 0.42)))
	b.add_theme_stylebox_override("pressed", _box(Color(1, 0.81, 0.29, 0.15), AMBER))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]: b.add_theme_color_override(c, Color(0.9, 0.93, 0.95))
	return b


func _build_talk() -> void:   # the subtitle: who's speaking, their line, what it means
	var box := PanelContainer.new(); box.position = Vector2(240, 426); box.custom_minimum_size = Vector2(800, 0)
	var s := _box(Color(0.024, 0.031, 0.04, 0.82), Color(0, 0, 0, 0), 0); s.content_margin_left = 22; s.content_margin_right = 22; s.content_margin_top = 6; s.content_margin_bottom = 8
	box.add_theme_stylebox_override("panel", s); box.mouse_filter = Control.MOUSE_FILTER_IGNORE; stage.add_child(box); box.set_meta("box", true)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 0); v.mouse_filter = Control.MOUSE_FILTER_IGNORE; box.add_child(v)
	who_l = _label("", 13, AMBER); who_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(who_l)
	var row := HBoxContainer.new(); row.alignment = BoxContainer.ALIGNMENT_CENTER; row.add_theme_constant_override("separation", 14); v.add_child(row)
	line_l = _label("", 34, Color.WHITE); row.add_child(line_l)
	hear_btn = _button("▶", 18, Vector2(52, 44)); hear_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER; hear_btn.pressed.connect(func(): _say("night/%s_q" % at)); row.add_child(hear_btn)
	en_l = _label("", 16, DIM); en_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; en_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; en_l.custom_minimum_size = Vector2(756, 0); v.add_child(en_l)
	stage.set_meta("talk", box)


func _build_reply() -> void:   # the earpiece box: what you want to say, the clock, three replies (afterwards: how it went)
	var p := Panel.new(); p.position = Vector2(140, 542); p.size = Vector2(1000, 156); p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := _box(Color(0.03, 0.047, 0.059, 0.94), Color(0.17, 0.23, 0.27)); s.shadow_color = Color(0.03, 0.047, 0.059, 0.5); s.shadow_size = 4; p.add_theme_stylebox_override("panel", s); stage.add_child(p)
	want_l = _label("", 13, DIM); want_l.position = Vector2(20, 12); want_l.size = Vector2(800, 18); want_l.clip_text = true; p.add_child(want_l)
	timer_l = _label("", 13, AMBER); timer_l.position = Vector2(820, 12); timer_l.size = Vector2(160, 18); timer_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; p.add_child(timer_l)
	bar = Control.new(); bar.position = Vector2(20, 36); bar.size = Vector2(960, 3); bar.mouse_filter = Control.MOUSE_FILTER_IGNORE; bar.draw.connect(_draw_bar.bind(bar)); p.add_child(bar)
	opt_box = HBoxContainer.new(); opt_box.position = Vector2(20, 56); opt_box.size = Vector2(960, 76); opt_box.add_theme_constant_override("separation", 14); p.add_child(opt_box)
	result_l = RichTextLabel.new(); result_l.bbcode_enabled = true; result_l.scroll_active = false; result_l.position = Vector2(20, 46); result_l.size = Vector2(740, 106); result_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_l.add_theme_font_size_override("normal_font_size", 16); result_l.add_theme_font_size_override("bold_font_size", 16); result_l.add_theme_color_override("default_color", INK); p.add_child(result_l)
	next_btn = _button("CONTINUE  ▸", 20, Vector2(200, 62)); next_btn.position = Vector2(780, 66); next_btn.pressed.connect(_next); p.add_child(next_btn)


func _build_end() -> Panel:
	var e := Panel.new(); e.position = Vector2(320, 150); e.size = Vector2(640, 400)
	var es := _box(Color(0.03, 0.047, 0.059, 0.97), AMBER, 2); es.shadow_color = Color(0, 0, 0, 0.8); es.shadow_size = 30; e.add_theme_stylebox_override("panel", es); stage.add_child(e)
	var v := VBoxContainer.new(); v.position = Vector2(44, 36); v.size = Vector2(552, 330); v.add_theme_constant_override("separation", 20); e.add_child(v)
	v.add_child(_label("// FEED ENDS · 하룻밤", 15, AMBER))
	end_l = _label("", 28, Color.WHITE); end_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; end_l.custom_minimum_size = Vector2(552, 0); v.add_child(end_l)
	var wl := _label("", 18, AMBER); wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; wl.custom_minimum_size = Vector2(552, 0); v.add_child(wl); e.set_meta("weak", wl)   # (your weak endings, if any)
	for b in [["AGAIN", _start], ["BACK TO THE MENU", func(): get_tree().change_scene_to_file("res://gui/menu.tscn")]]:
		var eb := _button(b[0], 22, Vector2(360, 62)); eb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; eb.pressed.connect(b[1]); v.add_child(eb)
	e.visible = false
	return e


# ---------------------------------------------------------------- the night

func _beat() -> Dictionary:
	return D.beats[at]


func _start() -> void:
	at = D.start; scene_no = 0; sus = 0; flags = {}; got_drive = false; path = []
	end_box.visible = false
	_scene()


func _scene() -> void:   # someone speaks to you (or your handler, in your ear), and waits
	var b := _beat()
	scene_no += 1; path.append(at)
	who_l.text = b.who.split(" · ")[0] + ":" if not _is_handler() else "◉ " + b.who.split(" · ")[0] + "  (IN YOUR EAR)"
	who_l.add_theme_color_override("font_color", GREEN if _is_handler() else AMBER)
	line_l.text = b.line; en_l.text = "(%s)" % b.en
	want_l.text = "◉ EARPIECE // YOU WANT TO SAY: \"%s\"" % b.want
	for x in opt_box.get_children(): opt_box.remove_child(x); x.queue_free()
	var opts: Array = b.opts.duplicate(); opts.shuffle()
	for i in opts.size():
		var o: Array = opts[i]
		var ob := _button("", 24, Vector2(310, 76)); ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ob.alignment = HORIZONTAL_ALIGNMENT_LEFT; ob.text = "  " + o[0]
		ob.clip_text = true; ob.pressed.connect(_reply.bind(o)); ob.set_meta("opt", o); opt_box.add_child(ob)
	opt_box.visible = true; result_l.visible = false; next_btn.visible = false
	t = TIME; live = true
	_fit_opts()
	_say("night/%s_q" % at)


func _fit_opts() -> void:   # the longest reply still fits its button
	var f := get_theme_default_font(); var size := 24
	while size > 16 and opt_box.get_children().any(func(b): return f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > 300.0): size -= 1
	for b in opt_box.get_children(): (b as Button).add_theme_font_size_override("font_size", size)


func _is_handler() -> bool:
	return _beat().sp == "handler"


func _reply(o: Array) -> void:   # you say it; how it lands; where the night goes
	if not live: return
	live = false
	picked = o
	var b := _beat()
	var kind: String = o[1]
	var r: Array = b.react.get(kind, b.react.get("bad", []))
	if kind == "silent": r = ["...", "You say nothing. The silence gets awkward."]
	if kind == "ok":   # your mistake log: the ending you got right, or the one you slipped on
		Progress.note(b.time, true); Progress.note(b.style, true)
		if b.opts.any(func(x): return x[1] == "respect"): Progress.note("respect", true)
	elif kind == "tense": Progress.note(b.time, false)
	elif kind in ["casual", "polite"]: Progress.note(b.style, false)
	elif kind == "respect": Progress.note("respect", false)
	if kind == "ok":
		if b.has("flag"): flags[b.flag] = true
		if b.get("drive", false): got_drive = true
	else: sus += 1
	opt_box.visible = false; result_l.visible = true; next_btn.visible = true
	var you := "" if o[0] == "" else "[color=#%s]YOU:[/color] %s    " % [("8fd18a" if kind == "ok" else "ff8a6a"), o[0]]
	result_l.text = "%s[color=#8fa3b0]%s[/color]%s" % [you, r[1], "" if kind in ["ok", "silent"] else "\n[color=#ffcf4a]%s[/color]" % D.why[kind]]
	line_l.text = r[0]; en_l.text = ""
	who_l.text = b.who.split(" · ")[0] + ":" if not _is_handler() else "◉ " + b.who.split(" · ")[0] + "  (IN YOUR EAR)"
	var nxt := _next_beat(kind)
	next_btn.text = "CONTINUE  ▸" if (nxt != "" and sus < BLOWN) else "END OF FEED  ▸"
	if o[0] != "": _say("night/%s_%s" % [at, kind])
	_react_later("night/%s_r_%s" % [at, kind if b.react.has(kind) else "bad"], o[0] != "")


func _next_beat(kind: String) -> String:
	var nx: Dictionary = _beat().next
	if nx.has(kind): return nx[kind]
	return nx.get("ok" if kind == "ok" else "bad", "")


func _react_later(clip: String, after_you: bool) -> void:   # they answer once you've finished
	if after_you and not test:
		await voice.finished
		if not is_inside_tree(): return
	_say(clip)


func _next() -> void:
	var nxt := _next_beat(picked[1])
	if sus >= BLOWN or nxt == "": _end(); return
	at = nxt; _scene()


func _end() -> void:
	end_box.visible = true; live = false
	if sus >= BLOWN: end_l.text = "BLOWN.\nToo many people started to wonder about you. Security walks you out."
	elif got_drive: end_l.text = "You got the drive.\n%s" % ("Not one slip all night." if sus == 0 else "%d slip%s, but you got out with it." % [sus, "" if sus == 1 else "s"])
	else: end_l.text = "No drive.\nYou made it to the broker, but he kept it in his pocket."
	(end_box.get_meta("weak") as Label).text = Progress.weak_line()


func _say(clip: String) -> void:
	said.append(clip)
	if not ResourceLoader.exists("res://voice/%s.mp3" % clip): return
	if not clips.has(clip): clips[clip] = load("res://voice/%s.mp3" % clip)
	voice.stream = clips[clip]; voice.play()


# ---------------------------------------------------------------- the feed

func _cam() -> int:
	return maxi(CAMS.find(_beat().cam), 0)


func _person(c: Control, at_x: float, head_y: float, r: float, col: Color) -> void:   # a silhouette: head, shoulders, body
	c.draw_circle(Vector2(at_x, head_y), r, col)
	c.draw_rect(Rect2(at_x - r * 0.32, head_y + r * 0.8, r * 0.64, r * 0.5), col)
	var sw := r * 1.75
	var top := head_y + r * 1.15
	var pts := PackedVector2Array()
	for k in 13:   # rounded shoulders
		var a := PI + PI * k / 12.0
		pts.append(Vector2(at_x + cos(a) * sw, top + sw * 0.55 + sin(a) * sw * 0.55))
	pts.append(Vector2(at_x + sw, 720)); pts.append(Vector2(at_x - sw, 720))
	c.draw_colored_polygon(pts, col)


func _draw_feed(c: Control) -> void:   # what the camera sees: the room for this camera, the person talking, someone else
	c.draw_rect(Rect2(0, 0, W, H), Color(0.063, 0.086, 0.106))
	var floor_y := 330.0
	c.draw_rect(Rect2(0, floor_y, W, H - floor_y), Color(0.047, 0.067, 0.082))
	for k in range(-10, 12):   # the floor's tiles, running away from the camera
		c.draw_line(Vector2(640 + k * 60, floor_y), Vector2(640 + k * 200, H), Color(1, 1, 1, 0.025), 2)
	for k in 6: c.draw_line(Vector2(0, floor_y + pow(k / 6.0, 1.8) * 390), Vector2(W, floor_y + pow(k / 6.0, 1.8) * 390), Color(1, 1, 1, 0.022), 2)
	match _cam():
		0:   # the lobby: lift doors with the floor lit above, a plant, the reception desk, red carpet and rope
			c.draw_rect(Rect2(160, 160, 260, 260), Color(0.094, 0.13, 0.16)); c.draw_rect(Rect2(160, 160, 260, 260), Color(0.13, 0.19, 0.23), false, 2)
			c.draw_rect(Rect2(165, 165, 123, 250), Color(0.114, 0.157, 0.196)); c.draw_line(Vector2(290, 165), Vector2(290, 415), Color(0.047, 0.067, 0.082), 2)
			c.draw_rect(Rect2(232, 132, 120, 22), Color(0.047, 0.067, 0.082)); c.draw_string(get_theme_default_font(), Vector2(232, 149), "▲ 42F", HORIZONTAL_ALIGNMENT_CENTER, 120, 12, Color(0.71, 0.6, 0.32))
			c.draw_rect(Rect2(950, 120, 220, 300), Color(0.08, 0.11, 0.137)); c.draw_rect(Rect2(980, 150, 160, 130), Color(0.05, 0.07, 0.09))
			c.draw_circle(Vector2(92, 356), 26, Color(0.11, 0.18, 0.13)); c.draw_rect(Rect2(70, 360, 44, 110), Color(0.086, 0.133, 0.1))
			c.draw_colored_polygon(PackedVector2Array([Vector2(608, floor_y), Vector2(672, floor_y), Vector2(720, H), Vector2(560, H)]), Color(0.16, 0.1, 0.1, 0.55))
			for x in [470.0, 790.0]: c.draw_rect(Rect2(x, 400, 8, 90), Color(0.71, 0.6, 0.32, 0.5))
			c.draw_arc(Vector2(634, 400), 156, 0.15, PI - 0.15, 24, Color(0.42, 0.11, 0.13, 0.7), 5)
		1:   # the security desk: an x-ray belt, a bank of monitors
			c.draw_rect(Rect2(80, 250, 520, 120), Color(0.08, 0.11, 0.137)); c.draw_rect(Rect2(80, 300, 520, 18), Color(0.04, 0.05, 0.06))
			c.draw_rect(Rect2(250, 190, 150, 110), Color(0.11, 0.15, 0.19)); c.draw_rect(Rect2(270, 210, 110, 60), Color(0.15, 0.3, 0.35, 0.6))
			for k in 6: c.draw_rect(Rect2(880 + (k % 3) * 100, 110 + (k / 3) * 80, 90, 66), Color(0.08, 0.16, 0.2) if (k + int(clock)) % 4 else Color(0.12, 0.24, 0.28))
			c.draw_rect(Rect2(860, 280, 330, 70), Color(0.07, 0.1, 0.12))
		2:   # the ballroom: a chandelier, tall windows with the city, round tables
			for k in 4: c.draw_rect(Rect2(80 + k * 300, 70, 200, 250), Color(0.07, 0.1, 0.16));
			for k in 4:
				for j in 12: c.draw_rect(Rect2(90 + k * 300 + (j * 37) % 180, 160 + (j * 53) % 140, 4, 4), Color(1, 0.8, 0.5, 0.35))
			for k in 14: c.draw_circle(Vector2(640, 40), 200.0 - k * 13.0, Color(1, 0.85, 0.55, 0.012))
			for x in [190.0, 1080.0]: c.draw_colored_polygon(PackedVector2Array([Vector2(x - 110, 430), Vector2(x + 110, 430), Vector2(x + 90, 470), Vector2(x - 90, 470)]), Color(0.1, 0.13, 0.16))
		3:   # the hallway: doors on both sides running to a far wall, ceiling lights
			c.draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(500, 150), Vector2(500, 330), Vector2(0, H)]), Color(0.075, 0.1, 0.125))
			c.draw_colored_polygon(PackedVector2Array([Vector2(W, 0), Vector2(780, 150), Vector2(780, 330), Vector2(W, H)]), Color(0.075, 0.1, 0.125))
			c.draw_rect(Rect2(500, 150, 280, 180), Color(0.09, 0.12, 0.15))
			for k in 3:
				var x0 := 60.0 + k * 140.0; var y0 := 60.0 + k * 30.0
				c.draw_colored_polygon(PackedVector2Array([Vector2(x0, y0 + 40), Vector2(x0 + 70, y0 + 60), Vector2(x0 + 70, 500 - k * 50), Vector2(x0, 560 - k * 70)]), Color(0.16, 0.12, 0.09))
				c.draw_colored_polygon(PackedVector2Array([Vector2(W - x0, y0 + 40), Vector2(W - x0 - 70, y0 + 60), Vector2(W - x0 - 70, 500 - k * 50), Vector2(W - x0, 560 - k * 70)]), Color(0.16, 0.12, 0.09))
			for k in 4: c.draw_rect(Rect2(600, 40 + k * 30, 80, 6), Color(1, 0.9, 0.7, 0.2 - k * 0.04))
		4:   # the back room: a lamp, a bookcase, the table between you
			c.draw_rect(Rect2(880, 70, 300, 300), Color(0.09, 0.07, 0.055))
			for k in 5: c.draw_rect(Rect2(890, 80 + k * 58, 280, 6), Color(0.15, 0.11, 0.08))
			for k in 14: c.draw_circle(Vector2(300, 200), 180.0 - k * 12.0, Color(1, 0.75, 0.4, 0.016))
			c.draw_rect(Rect2(280, 150, 40, 40), Color(0.5, 0.38, 0.2, 0.6)); c.draw_rect(Rect2(296, 190, 8, 150), Color(0.2, 0.16, 0.12))
			c.draw_colored_polygon(PackedVector2Array([Vector2(300, 470), Vector2(980, 470), Vector2(1060, 560), Vector2(220, 560)]), Color(0.14, 0.1, 0.07))
	var handler := _is_handler()
	_person(c, 880, 220, 50, Color(0.08, 0.11, 0.137))   # someone else in the room
	if not handler: _person(c, 580, 210, 60, Color(0.118, 0.165, 0.2))   # the one talking to you
	else: _person(c, 600, 236, 46, Color(0.1, 0.14, 0.17))   # (your handler isn't here: just the hallway, a guest passing)


func _draw_hud(c: Control) -> void:   # the camera's own marks: tracking box, labels, REC, the corner brackets, scanlines; the suspicion panel; the camera grid
	var f := get_theme_default_font()
	var b := _beat() if at != "" else {}
	if not b.is_empty() and not _is_handler():   # face tracking on whoever's talking to you
		var box := Rect2(500, 110, 160, 200)
		for k in 8: c.draw_line(Vector2(box.position.x + k * 20, box.position.y), Vector2(box.position.x + k * 20, box.end.y), Color(1, 0.81, 0.29, 0.18))
		for k in 10: c.draw_line(Vector2(box.position.x, box.position.y + k * 20), Vector2(box.end.x, box.position.y + k * 20), Color(1, 0.81, 0.29, 0.18))
		c.draw_rect(box, AMBER, false, 2)
		for p in [Vector2(540, 170), Vector2(610, 170), Vector2(576, 214)]: c.draw_rect(Rect2(p, Vector2(6, 6)), AMBER)
		var tag := "%s · %s · ID 99%%" % [b.who.split(" · ")[0], b.who.split(" · ")[1].to_upper().replace("THE ", "")]
		var tw := f.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 16
		c.draw_rect(Rect2(500, 84, tw, 22), AMBER); c.draw_string(f, Vector2(508, 100), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.024, 0.031, 0.04))
		c.draw_string(f, Vector2(666, 124), "THREAT: LOW", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, AMBER); c.draw_string(f, Vector2(666, 142), "HR %d" % (70 + sus * 9 + int(sin(clock) * 2)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, AMBER)
	c.draw_rect(Rect2(815, 150, 130, 140), Color(0.56, 0.64, 0.69), false, 1); c.draw_string(f, Vector2(815, 144), "UNKNOWN · 34%", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DIM)
	for y in range(0, int(H), 3): c.draw_line(Vector2(0, y), Vector2(W, y), Color(1, 1, 1, 0.03))
	var roll := fmod(clock * 60.0, H + 60.0) - 30.0
	c.draw_rect(Rect2(0, roll, W, 3), Color(1, 1, 1, 0.05))
	for k in 10: c.draw_rect(Rect2(-k * 30, -k * 30, W + k * 60, H + k * 60), Color(0, 0, 0, 0.09), false, 60.0)
	for cr in [[Vector2(30, 26), 1, 1], [Vector2(W - 30, 26), -1, 1], [Vector2(30, H - 26), 1, -1], [Vector2(W - 30, H - 26), -1, -1]]:
		c.draw_line(cr[0], cr[0] + Vector2(50 * cr[1], 0), INK, 3); c.draw_line(cr[0], cr[0] + Vector2(0, 50 * cr[2]), INK, 3)
	c.draw_line(Vector2(628, 353), Vector2(652, 353), Color(INK.r, INK.g, INK.b, 0.5), 2); c.draw_line(Vector2(640, 341), Vector2(640, 365), Color(INK.r, INK.g, INK.b, 0.5), 2)
	if not b.is_empty(): c.draw_string(f, Vector2(100, 54), b.cam, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, INK)
	var secs := int(clock) + 41 * 60 + 7
	c.draw_string(f, Vector2(880, 54), "● REC", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, RED if fmod(clock, 1.0) < 0.6 else Color(0.5, 0.15, 0.12))
	c.draw_string(f, Vector2(960, 54), "23:%02d:%02d" % [(secs / 60) % 60, secs % 60], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, INK)
	c.draw_string(f, Vector2(100, 92), "하룻밤", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, AMBER)
	c.draw_string(f, Vector2(190, 90), "// ONE NIGHT · SCENE %d" % scene_no, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, DIM)
	c.draw_string(f, Vector2(100, 118), "ZOOM 2.4×  ·  F/1.8  ·  ISO 3200  ·  IR: AUTO", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DIM)
	c.draw_string(f, Vector2(36, 196), "MIC", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, DIM)   # the mic meter follows the voice
	for k in 6:
		var on := mic * 6.0 > 5 - k
		c.draw_rect(Rect2(40, 204 + k * 14, 12, 10), (RED if k == 0 else (AMBER if k < 2 else GREEN)) if on else Color(0.17, 0.23, 0.27))
	var p := Rect2(960, 90, 250, 150)   # suspicion: a trace that jumps with each slip
	c.draw_rect(p, Color(0.024, 0.031, 0.04, 0.8)); c.draw_rect(p, Color(0.17, 0.23, 0.27), false, 1)
	c.draw_string(f, p.position + Vector2(12, 20), "SUSPICION", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, DIM)
	c.draw_string(f, p.position + Vector2(p.size.x - 60, 20), "%d / %d" % [sus, BLOWN], HORIZONTAL_ALIGNMENT_RIGHT, 48, 12, RED)
	var trace := PackedVector2Array()
	for k in 57:
		var x := p.position.x + 12 + k * 4.0
		var ph := fmod(k * 4.0 + clock * 90.0, 80.0)
		var y := p.position.y + 62
		if ph > 30 and ph < 46: y += (sin((ph - 30) / 16.0 * TAU) * (6 + sus * 9))
		trace.append(Vector2(x, y))
	c.draw_polyline(trace, RED if sus > 0 else GREEN, 2.5)
	for k in BLOWN: c.draw_rect(Rect2(p.position.x + 12 + k * 78, p.position.y + 92, 70, 8), RED if k < sus else Color(0.17, 0.23, 0.27))
	c.draw_string(f, p.position + Vector2(12, 122), "COVER: ERIC SHIN · INVESTOR", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, DIM)
	c.draw_string(f, p.position + Vector2(12, 138), "DRIVE: " + ("IN HAND" if got_drive else "NOT YET"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, GREEN if got_drive else DIM)
	for k in 5:   # the camera grid: this one lit
		var r := Rect2(960 + k * 50, 250, 46, 38)
		var on := k == _cam() if at != "" else false
		c.draw_rect(r, Color(0.114, 0.157, 0.196) if on else Color(0.08, 0.11, 0.137)); c.draw_rect(r, AMBER if on else Color(0.17, 0.23, 0.27), false, 2 if on else 1)
		c.draw_string(f, r.position + Vector2(4, 12), CAMS[k].substr(4, 2), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, AMBER if on else DIM)
	c.draw_string(f, Vector2(100, H - 36), "37.5172°N 127.0473°E", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.36, 0.43, 0.48))
	c.draw_string(f, Vector2(W - 270, H - 36), "FEED 0x3F · ENC AES-256", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.36, 0.43, 0.48))


func _draw_bar(c: Control) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.17, 0.23, 0.27))
	if live: c.draw_rect(Rect2(0, 0, c.size.x * clampf(t / TIME, 0, 1), c.size.y), AMBER if t > TIME * 0.33 else RED)


# ---------------------------------------------------------------- tester (godot res://minigames/night/night.tscn -- --nighttest)

var _fails := 0
func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: _fails += 1


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://").path_join("../build/spy"); DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(nm + ".png"))


func _pick(kind: String) -> void:   # (tap the reply of this kind; "bad": any wrong one)
	for b in opt_box.get_children():
		var o: Array = b.get_meta("opt")
		if o[1] == kind or (kind == "bad" and o[1] != "ok"): (b as Button).pressed.emit(); return


func _run_test() -> void:
	AudioServer.set_bus_mute(0, true)
	get_window().position = Vector2i(-3000, 60)
	await get_tree().process_frame
	print("== night")
	Progress.use("user://endings_test.json")
	var bad := []
	for k in D.beats:
		var b: Dictionary = D.beats[k]
		if b.opts.filter(func(o): return o[1] == "ok").size() != 1 or b.opts.size() != 3: bad.append(k + ": one right reply of three")
		for o in b.opts:
			if not (o[1] == "ok" or D.why.has(o[1])): bad.append(k + ": kind " + o[1])
			if not b.react.has(o[1]) and not b.react.has("bad"): bad.append(k + ": no reaction to " + o[1])
			if not ResourceLoader.exists("res://voice/night/%s_%s.mp3" % [k, o[1]]): bad.append(k + ": Eric's " + o[1] + " not recorded")
		if not ResourceLoader.exists("res://voice/night/%s_q.mp3" % k): bad.append(k + ": their line not recorded")
		for nk in b.next:
			if not D.beats.has(b.next[nk]): bad.append(k + ": goes to missing " + b.next[nk])
		if not CAMS.has(b.cam): bad.append(k + ": camera " + b.cam)
		if b.opts.any(func(o): return o[0].left(2) != b.opts[0][0].left(2) and o[1] != "casual" and o[1] != "polite"): bad.append(k + ": replies should be the same sentence")
	_check(bad.is_empty(), "every beat: three replies (one right), each voiced, each with a reaction and a reason, branches lead somewhere real %s" % str(bad))
	var ends := 0; var reach := {}
	var todo := [D.start]
	while not todo.is_empty():
		var k: String = todo.pop_back()
		if reach.has(k): continue
		reach[k] = true
		if D.beats[k].next.is_empty(): ends += 1
		for nk in D.beats[k].next: todo.append(D.beats[k].next[nk])
	_check(reach.size() == D.beats.size() and ends >= 1, "every beat can be reached from the door (%d beats), and the night ends" % reach.size())
	_check(D.beats.values().filter(func(b): return b.sp == "handler").size() >= 2 and D.beats.values().filter(func(b): return b.sp == "handler").all(func(b): return b.opts.any(func(o): return o[1] == "polite")), "your handler cuts in (2+ times), and there being too polite is the slip")
	_check(at == "door" and live and opt_box.get_child_count() == 3 and said.back() == "night/door_q" and want_l.text.contains(D.beats.door.want), "the door: the doorman asks, you hear it, three replies, the clock running")
	await _shot("night_ask")
	_pick("ok"); await get_tree().process_frame
	_check(sus == 0 and said.has("night/door_ok") and result_l.text.contains("YOU:") and _next_beat("ok") == "host", "the right ending: Eric says it, the doorman lets you up, the host is next")
	next_btn.pressed.emit(); await get_tree().process_frame
	_check(at == "host" and live, "the ballroom: the host")
	_pick("ok"); await get_tree().process_frame
	_check(flags.has("intro"), "get the host right: she'll introduce you to Choi")
	next_btn.pressed.emit(); await get_tree().process_frame
	_check(at == "handler1" and who_l.text.contains("IN YOUR EAR") and opt_box.get_children().any(func(b): return b.get_meta("opt")[1] == "polite"), "your handler in your ear: one of the replies is too polite for a friend")
	await _shot("night_handler")
	_pick("polite"); await get_tree().process_frame
	_check(sus == 1 and result_l.text.contains("Too polite"), "too polite to your handler: someone notices, and why")
	await _shot("night_wrong")
	next_btn.pressed.emit(); await get_tree().process_frame
	_check(at == "assistant", "then the assistant")
	_start(); await get_tree().process_frame
	_pick("bad"); await get_tree().process_frame; next_btn.pressed.emit(); await get_tree().process_frame
	_check(at == "guard" and sus == 1, "slip at the door: security checks your bag instead")
	await _shot("night_guard")
	_pick("ok"); await get_tree().process_frame; next_btn.pressed.emit(); await get_tree().process_frame
	_pick("tense"); await get_tree().process_frame; next_btn.pressed.emit(); await get_tree().process_frame
	_check(at == "cold" and sus == 2, "tell your handler you already met the assistant: you walk into the broker's room cold")
	t = 0.01; _process(0.05)
	_check(sus == 3 and not live and next_btn.text.begins_with("END"), "say nothing: that counts too, and that's three")
	next_btn.pressed.emit(); await get_tree().process_frame
	_check(end_box.visible and end_l.text.begins_with("BLOWN"), "blown: the feed ends")
	await _shot("night_blown")
	_start(); await get_tree().process_frame
	var guard := 0
	while not end_box.visible and guard < 20:
		_pick("ok"); await get_tree().process_frame; next_btn.pressed.emit(); await get_tree().process_frame; guard += 1
	_check(end_box.visible and got_drive and end_l.text.contains("Not one slip") and path == ["door", "host", "handler1", "assistant", "handler2", "broker", "leave"], "all right: door, host, handler, assistant, handler, broker, goodbye; you got the drive (%s)" % str(path))
	await _shot("night_end")
	_start(); await get_tree().process_frame
	for k in ["ok", "ok", "ok", "ok", "tense"]:
		_pick(k); await get_tree().process_frame; next_btn.pressed.emit(); await get_tree().process_frame
	_check(at == "recover" and who_l.text.contains("IN YOUR EAR"), "tell your handler you're GOING to bring the USB: they panic, and you have to calm them down")
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)
