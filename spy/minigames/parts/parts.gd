extends Control
const Lines = preload("res://core/lines.gd")   # the Korean comes from spy/data/*.json
const Progress = preload("res://minigames/progress.gd")   # your mistake log: weak endings come back more often
const MID_KEYS := ["now", "did", "doing", "was_doing", "will", "want", "must"]
const STYLE_KEYS := ["casual", "polite", "formal"]
## Endings game: Build it (조립), the cipher machine. Control's order is on the paper: who you're telling, what you mean,
## who it's about. Spin the drums to build the word: WORD (locked) + TIME & MEANING (— · 았/었 · 고 있 · 고 있었 · ㄹ 거 ·
## 고 싶 · 아야) + the 시 RESPECT switch + SPEECH STYLE (casual · polite · formal: its pieces fit the middle you picked).
## Pull the lever to send before the transmission window closes; each order's window is a little shorter.
## The parts join for real (기다리 + ㄹ 거 + 예요 = 기다릴 거예요): see forms().

const ROUNDS_PER_GAME := 8
static var ROUNDS: Array = Lines.data("parts").rounds
static var TO: Array = Lines.data("parts").to
static var LEGEND: Array = Lines.data("parts").legend
const W := 1280.0
const H := 720.0
const MIDS := 7
const WINDOW_START := 30.0         # seconds to send the first order…
const WINDOW_STEP := 2.0           # …each next one a bit less
const TIME_LINE := ["now, or in general", "already happened", "happening right now", "back then (in the middle of it)", "hasn't happened yet", "hasn't happened yet", "hasn't happened yet"]
const COL := {"word": Color(0.43, 0.64, 0.94), "mid": Color(0.45, 0.83, 0.6), "resp": Color(1.0, 0.72, 0.35), "end": Color(0.78, 0.6, 0.91)}
const PAPER := Color(0.914, 0.875, 0.796)
const INK := Color(0.165, 0.141, 0.094)
const BRASS := Color(0.72, 0.58, 0.31)
const GOLD := Color(0.91, 0.78, 0.48)
const RED := Color(0.64, 0.21, 0.17)
const MACHINE := Rect2(362, 52, 892, 494)
const LEVER := Rect2(1100, 340, 70, 170)   # (on the stage)
var order: Array = []
var n := 0
var right := 0
var mid := 0                       # the drums
var style := 1
var resp := false
var mid_off := 0.0                 # (drums turning: how far a drum still has to roll)
var style_off := 0.0
var live := false
var t := 0.0                       # the window: seconds left
var window := WINDOW_START
var lever := 0.0                   # 0 up … 1 pulled
var lever_drag := false
var lever_from := 0.0
var lever_tw: Tween
var verdict := ""                  # "", "ok", "bad", "late"
var clock := 0.0
var test := false
var voice: AudioStreamPlayer
var clips := {}
var said: Array = []
var stage: Control
var paper: Panel
var who_l: Label
var mean_l: Label
var about_l: Label
var count_l: Label
var machine: Control
var drums: Control
var dial: Control
var lever_c: Control
var readout: RichTextLabel
var state_l: Label
var tx_l: Label
var note: Label
var next_btn: Button
var resp_btn: Button
var help_btn: Button
var legend: Control
var end_box: Panel
var end_l: Label
var wood: ImageTexture
var speck: ImageTexture


func _ready() -> void:
	test = "--partstest" in OS.get_cmdline_user_args()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	voice = AudioStreamPlayer.new(); add_child(voice)
	_make_textures()
	var bg := Control.new(); bg.set_anchors_preset(Control.PRESET_FULL_RECT); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bg.draw.connect(_draw_desk.bind(bg)); add_child(bg)
	stage = Control.new(); stage.size = Vector2(W, H); stage.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(stage)
	var desk := Control.new(); desk.size = Vector2(W, H); desk.mouse_filter = Control.MOUSE_FILTER_IGNORE; desk.draw.connect(_draw_lamp.bind(desk)); stage.add_child(desk)
	_build_paper(); _build_machine(); _build_readout()
	legend = _legend(); stage.add_child(legend)
	end_box = _build_end()
	var shade := Control.new(); shade.size = Vector2(W, H); shade.mouse_filter = Control.MOUSE_FILTER_IGNORE; shade.draw.connect(_draw_shade.bind(shade)); stage.add_child(shade)
	var back := _button("MENU", 16, Vector2(100, 36), Color(0.2, 0.17, 0.13), GOLD); back.position = Vector2(1164, 8)
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://gui/menu.tscn")); stage.add_child(back)
	_start()
	if test: _run_test()


func _process(dt: float) -> void:
	clock += dt
	var vp := get_viewport_rect().size
	stage.position = Vector2(vp.x / 2 - W / 2, vp.y / 2 - H / 2)
	mid_off = move_toward(mid_off, 0.0, dt * maxf(6.0, absf(mid_off) * 10.0))
	style_off = move_toward(style_off, 0.0, dt * maxf(6.0, absf(style_off) * 10.0))
	if live:
		t -= dt
		if t <= 0.0: t = 0.0; _send(true)
		tx_l.text = "MSG #%04d\nTX 00:%02d" % [347 + n, int(ceil(t))]
	drums.queue_redraw(); dial.queue_redraw(); lever_c.queue_redraw(); machine.queue_redraw()


# ---------------------------------------------------------------- the words: parts that really join

static func _syl(c: String) -> Array:   # a Hangul syllable as [initial, vowel, final]
	var k := c.unicode_at(0) - 0xAC00
	return [k / 588, (k % 588) / 28, k % 28]


static func _mk(l: int, v: int, f: int) -> String:
	return String.chr(0xAC00 + (l * 21 + v) * 28 + f)


static func _with_final(c: String, f: int) -> String:   # 기다리 + ㄹ = 기다릴 (finals: ㄹ 8 · ㅂ 17 · ㅆ 20)
	var s := _syl(c); return _mk(s[0], s[1], f)


static func a_form(stem: String) -> String:   # the 아/어 form: 찾아 · 먹어 · 기다려 · 만나 · 봐 · 해
	var last := stem.right(1); var s := _syl(last); var head := stem.left(stem.length() - 1)
	if last == "하": return head + "해"
	if s[2] != 0: return stem + ("아" if s[1] in [0, 8] else "어")
	match s[1]:
		8: return head + _mk(s[0], 9, 0)    # ㅗ → ㅘ
		13: return head + _mk(s[0], 14, 0)  # ㅜ → ㅝ
		20: return head + _mk(s[0], 6, 0)   # ㅣ → ㅕ
		18: return head + _mk(s[0], 4, 0)   # ㅡ → ㅓ
	return stem                             # ㅏ ㅓ ㅐ ㅔ: the 아/어 melts in


static func _common(a: String, b: String) -> int:
	var k := 0
	while k < mini(a.length(), b.length()) and a[k] == b[k]: k += 1
	return k


static func forms(stem: String, m: int, e: int, rs: bool) -> Array:   # [the word's part, the middle's part, the ending's part]: joined, the real word
	var batch: bool = _syl(stem.right(1))[2] != 0
	var head := stem.left(stem.length() - 1); var last := stem.right(1)
	if rs:   # respect: 시 on the verb (으시 after a final consonant)
		var si := "으" if batch else ""
		match m:
			0: return [[stem, si + "셔", ""], [stem, si + "세", "요"], [stem, si + "십", "니다"]][e]
			1: return [stem, si + "셨", ["어", "어요", "습니다"][e]]
			2: return [[stem, "고 계셔", ""], [stem, "고 계세", "요"], [stem, "고 계십", "니다"]][e]
			3: return [stem, "고 계셨", ["어", "어요", "습니다"][e]]
			4: return [stem, si + "실 거", ["야", "예요", ""][e]] if e < 2 else [stem, si + "실 ", "겁니다"]
			5: return [[stem, "고 싶으셔", ""], [stem, "고 싶으세", "요"], [stem, "고 싶으십", "니다"]][e]
			6: return [stem, si + "셔야 ", ["해", "해요", "합니다"][e]]
	match m:
		0:
			var a := a_form(stem); var k := _common(stem, a)
			if e == 2: return [stem, "", "습니다"] if batch else [head, "", _with_final(last, 17) + "니다"]
			return [a.left(k), "", a.substr(k) + ("요" if e == 1 else "")]
		1:
			var a := a_form(stem); var p := a.left(a.length() - 1) + _with_final(a.right(1), 20); var k := _common(stem, p)
			return [p.left(k), p.substr(k), ["어", "어요", "습니다"][e]]
		2: return [stem, "고 있", ["어", "어요", "습니다"][e]]
		3: return [stem, "고 있었", ["어", "어요", "습니다"][e]]
		4:
			var r := stem + "을" if batch else head + _with_final(last, 8); var k := _common(stem, r)
			return [r.left(k), r.substr(k) + " 거", ["야", "예요"][e]] if e < 2 else [r.left(k), r.substr(k) + " ", "겁니다"]
		5: return [stem, "고 싶", ["어", "어요", "습니다"][e]]
		6:
			var a := a_form(stem); var k := _common(stem, a)
			return [a.left(k), a.substr(k) + "야 ", ["해", "해요", "합니다"][e]]
	return [stem, "", ""]


static func word(stem: String, m: int, e: int, rs: bool) -> String:
	var f := forms(stem, m, e, rs); return f[0] + f[1] + f[2]


static func right_answer(r: Dictionary, m: int, e: int, rs: bool) -> bool:
	return (m == r.mid or m in r.get("also", [])) and e == r.to and rs == r.resp


# ---------------------------------------------------------------- building it

func _make_textures() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 11
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	for y in 256:
		for x in 256:
			var g := 0.5 + 0.5 * sin(y * 0.09 + sin(x * 0.013) * 3.0 + sin(y * 0.021) * 2.0)
			var k := 0.85 + 0.15 * g + rng.randf_range(-0.04, 0.04)
			img.set_pixel(x, y, Color(0.17 * k, 0.11 * k, 0.07 * k))
	wood = ImageTexture.create_from_image(img)
	var sp := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128: sp.set_pixel(x, y, Color(1, 0.9, 0.7, rng.randf() * 0.09) if rng.randf() > 0.5 else Color(0, 0, 0, rng.randf() * 0.18))
	speck = ImageTexture.create_from_image(sp)


func _label(s: String, size: int, col: Color) -> Label:
	var l := Label.new(); l.text = s; l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", col); l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _box(col: Color, edge: Color, radius: int, border := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new(); s.bg_color = col; s.border_color = edge; s.set_border_width_all(border); s.set_corner_radius_all(radius); return s


func _button(s: String, size: int, min: Vector2, bg: Color, fg: Color) -> Button:   # one colour whatever your finger does
	var b := Button.new(); b.text = s; b.add_theme_font_size_override("font_size", size); b.custom_minimum_size = min; b.size = min
	for st in ["normal", "hover", "focus"]:
		var sb := _box(bg, fg.darkened(0.4), 5, 1); sb.shadow_color = Color(0, 0, 0, 0.6); sb.shadow_size = 3; sb.shadow_offset = Vector2(0, 3); b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("pressed", _box(bg.darkened(0.3), fg.darkened(0.4), 5, 1))
	b.add_theme_stylebox_override("disabled", _box(bg.darkened(0.4), bg, 5, 1))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]: b.add_theme_color_override(c, fg)
	b.add_theme_color_override("font_disabled_color", fg.darkened(0.5))
	return b


func _build_paper() -> void:   # Control's order: a form clipped to the desk
	paper = Panel.new(); paper.position = Vector2(30, 40); paper.size = Vector2(300, 610); paper.rotation = deg_to_rad(-1.5); paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ps := _box(PAPER, PAPER, 2); ps.shadow_color = Color(0, 0, 0, 0.75); ps.shadow_size = 24; ps.shadow_offset = Vector2(0, 12); paper.add_theme_stylebox_override("panel", ps); stage.add_child(paper)
	var tex := Control.new(); tex.size = paper.size; tex.mouse_filter = Control.MOUSE_FILTER_IGNORE; tex.draw.connect(_draw_paper.bind(tex)); paper.add_child(tex)
	var v := VBoxContainer.new(); v.position = Vector2(22, 20); v.size = Vector2(256, 574); v.add_theme_constant_override("separation", 9); paper.add_child(v)
	var ttl := _label("조립", 30, INK); v.add_child(ttl)
	count_l = _label("", 15, Color(0.43, 0.38, 0.33)); v.add_child(count_l)
	var rule := ColorRect.new(); rule.color = INK; rule.custom_minimum_size = Vector2(0, 2); v.add_child(rule)
	v.add_child(_label("TO: AGENT E. SHIN · FROM: CONTROL", 12, Color(0.43, 0.38, 0.33)))
	who_l = _label("", 18, INK); who_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; who_l.custom_minimum_size = Vector2(256, 0); v.add_child(who_l)
	mean_l = _label("", 21, PAPER); mean_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; mean_l.custom_minimum_size = Vector2(256, 0)
	var ms := _box(INK, INK, 0); ms.content_margin_left = 10; ms.content_margin_right = 10; ms.content_margin_top = 8; ms.content_margin_bottom = 8; mean_l.add_theme_stylebox_override("normal", ms); v.add_child(mean_l)
	about_l = _label("", 15, Color(0.38, 0.33, 0.27)); about_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; about_l.custom_minimum_size = Vector2(256, 0); v.add_child(about_l)
	var gap := Control.new(); gap.size_flags_vertical = Control.SIZE_EXPAND_FILL; v.add_child(gap)
	var how := _label("1  Spin the drums  ▲ ▼
2  시 on: someone above you
3  Pull the lever in time", 18, INK); how.custom_minimum_size = Vector2(256, 0); how.add_theme_constant_override("line_spacing", 0)   # (big and gold: what to do, at a glance)
	var hs := _box(GOLD, Color(0.55, 0.42, 0.18), 4, 2); hs.content_margin_left = 12; hs.content_margin_right = 8; hs.content_margin_top = 8; hs.content_margin_bottom = 8
	how.add_theme_stylebox_override("normal", hs); v.add_child(how)
	help_btn = _button("?  WHAT THE PARTS MEAN", 16, Vector2(256, 50), Color(0.86, 0.81, 0.7), INK); help_btn.pressed.connect(func(): legend.visible = true); v.add_child(help_btn)
	var foot := HBoxContainer.new(); v.add_child(foot)
	var f1 := _label("FORM 27-B", 11, Color(0.54, 0.49, 0.42)); f1.size_flags_horizontal = Control.SIZE_EXPAND_FILL; foot.add_child(f1)
	foot.add_child(_label("BURN AFTER READING", 11, Color(0.54, 0.49, 0.42)))
	var stamp := _label("EYES ONLY", 15, RED); stamp.position = Vector2(196, 22); stamp.rotation = deg_to_rad(12)
	var ss := StyleBoxFlat.new(); ss.bg_color = Color(0, 0, 0, 0); ss.border_color = RED; ss.set_border_width_all(3); ss.content_margin_left = 8; ss.content_margin_right = 8; ss.content_margin_top = 2; ss.content_margin_bottom = 2
	stamp.add_theme_stylebox_override("normal", ss); stamp.modulate.a = 0.85; paper.add_child(stamp)


func _build_machine() -> void:   # the K-3: a wooden-cased cipher machine, three drums, the respect switch, the window dial, the lever
	machine = Control.new(); machine.position = MACHINE.position; machine.size = MACHINE.size; machine.mouse_filter = Control.MOUSE_FILTER_IGNORE; machine.draw.connect(_draw_machine.bind(machine)); stage.add_child(machine)
	drums = Control.new(); drums.size = machine.size; drums.mouse_filter = Control.MOUSE_FILTER_IGNORE; drums.draw.connect(_draw_drums.bind(drums)); machine.add_child(drums)
	for spec in [[262.0, "mid"], [506.0, "style"]]:   # ▲ ▼ under the two drums that turn; drag a drum to spin it too
		for k in 2:
			var b := _button(["▲", "▼"][k], 20, Vector2(64, 48), Color(0.26, 0.21, 0.16), GOLD); b.position = Vector2(spec[0] + 18 + k * 82, 368)
			b.pressed.connect(_spin.bind(spec[1], -1 if k == 0 else 1)); machine.add_child(b)
		var grab := Control.new(); grab.position = Vector2(spec[0], 104); grab.size = Vector2(200, 250); grab.gui_input.connect(_drum_drag.bind(spec[1])); machine.add_child(grab); grab.set_meta("acc", 0.0)
	resp_btn = Button.new(); resp_btn.position = Vector2(36, 368); resp_btn.size = Vector2(196, 48); resp_btn.toggle_mode = true; _flat(resp_btn)
	resp_btn.toggled.connect(func(on): resp = on; _refresh()); resp_btn.draw.connect(_draw_switch.bind(resp_btn)); machine.add_child(resp_btn)
	dial = Control.new(); dial.position = Vector2(724, 96); dial.size = Vector2(130, 170); dial.mouse_filter = Control.MOUSE_FILTER_IGNORE; dial.draw.connect(_draw_dial.bind(dial)); machine.add_child(dial)
	lever_c = Control.new(); lever_c.position = LEVER.position - MACHINE.position; lever_c.size = LEVER.size; lever_c.draw.connect(_draw_lever.bind(lever_c)); lever_c.gui_input.connect(_lever_input); machine.add_child(lever_c)
	note = _label("", 17, Color(0.93, 0.87, 0.75)); note.position = Vector2(30, 426); note.size = Vector2(656, 60); note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var nsb := _box(Color(0.06, 0.05, 0.04, 0.96), Color(0.42, 0.35, 0.27), 6, 1); nsb.content_margin_left = 12; nsb.content_margin_right = 12; note.add_theme_stylebox_override("normal", nsb); machine.add_child(note)
	next_btn = _button("NEXT ORDER  ▸", 18, Vector2(170, 56), Color(0.86, 0.81, 0.7), INK); next_btn.position = Vector2(700, 424); next_btn.pressed.connect(_next); machine.add_child(next_btn)


func _flat(b: Button) -> void:
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]: b.add_theme_stylebox_override(st, StyleBoxEmpty.new())


func _build_readout() -> void:   # what goes out: lit, each part in its drum's colour
	var p := Panel.new(); p.position = Vector2(362, 566); p.size = Vector2(892, 128); p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := _box(Color(0.04, 0.03, 0.027), Color(0.42, 0.35, 0.27), 12, 2); s.shadow_color = Color(0, 0, 0, 0.7); s.shadow_size = 16; s.shadow_offset = Vector2(0, 10); p.add_theme_stylebox_override("panel", s); stage.add_child(p)
	var glow := Control.new(); glow.size = p.size; glow.mouse_filter = Control.MOUSE_FILTER_IGNORE; glow.draw.connect(_draw_scan.bind(glow)); p.add_child(glow)
	state_l = _label("", 13, Color(0.72, 0.58, 0.31)); state_l.position = Vector2(26, 40); p.add_child(state_l)
	readout = RichTextLabel.new(); readout.bbcode_enabled = true; readout.scroll_active = false; readout.position = Vector2(150, 24); readout.size = Vector2(600, 84); readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	readout.add_theme_color_override("default_color", Color(1, 0.945, 0.84)); p.add_child(readout)
	tx_l = _label("", 13, Color(0.54, 0.48, 0.38)); tx_l.position = Vector2(770, 40); tx_l.size = Vector2(100, 40); tx_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; p.add_child(tx_l)


func _legend() -> Control:   # the ? panel: each part, and what it means
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.7); dim.size = Vector2(W, H); dim.visible = false
	dim.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: dim.visible = false)
	var card := PanelContainer.new(); var st := _box(PAPER, PAPER, 4); st.content_margin_left = 34; st.content_margin_right = 34; st.content_margin_top = 24; st.content_margin_bottom = 24
	card.add_theme_stylebox_override("panel", st); card.position = Vector2(250, 40); card.custom_minimum_size = Vector2(780, 0); dim.add_child(card)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 8); card.add_child(v)
	v.add_child(_label("WHAT THE PARTS MEAN", 24, INK))
	for sec in LEGEND:
		var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 12); v.add_child(h)
		h.add_child(_label(sec[0], 20, INK)); var hs := _label(sec[1], 15, Color(0.43, 0.38, 0.33)); hs.size_flags_vertical = Control.SIZE_SHRINK_CENTER; h.add_child(hs)
		var g := GridContainer.new(); g.columns = 2; g.add_theme_constant_override("h_separation", 18); g.add_theme_constant_override("v_separation", 4); v.add_child(g)
		for row in sec[2]:
			var chip := _label(row[0], 22, COL[row[1]].darkened(0.35)); chip.custom_minimum_size = Vector2(190, 0); g.add_child(chip)
			var m := _label(row[2], 18, INK); m.size_flags_vertical = Control.SIZE_SHRINK_CENTER; g.add_child(m)
	var ok := _button("GOT IT", 18, Vector2(200, 52), INK, PAPER); ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; ok.pressed.connect(func(): dim.visible = false); v.add_child(ok)
	return dim


func _build_end() -> Panel:
	var e := Panel.new(); e.position = Vector2(340, 120); e.size = Vector2(600, 460)
	var es := _box(PAPER, PAPER, 3); es.shadow_color = Color(0, 0, 0, 0.75); es.shadow_size = 30; e.add_theme_stylebox_override("panel", es); stage.add_child(e)
	var v := VBoxContainer.new(); v.position = Vector2(44, 40); v.size = Vector2(512, 320); v.add_theme_constant_override("separation", 20); e.add_child(v)
	v.add_child(_label("// CONTROL · END OF SHIFT", 15, RED))
	end_l = _label("", 30, INK); end_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; end_l.custom_minimum_size = Vector2(512, 0); v.add_child(end_l)
	var wl := _label("", 18, RED); wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; wl.custom_minimum_size = Vector2(512, 0); v.add_child(wl); e.set_meta("weak", wl)   # (your weak endings, if any)
	for b in [["AGAIN", _start], ["BACK TO THE MENU", func(): get_tree().change_scene_to_file("res://gui/menu.tscn")]]:
		var eb := _button(b[0], 22, Vector2(360, 62), INK, PAPER); eb.pressed.connect(b[1]); v.add_child(eb)
	e.visible = false
	return e


# ---------------------------------------------------------------- the game

func _start() -> void:
	order = Progress.pick(ROUNDS, ROUNDS_PER_GAME, func(r): return [MID_KEYS[r.mid], STYLE_KEYS[r.to]] + (["respect"] if r.resp else []))   # (weak endings more often)
	n = 0; right = 0; end_box.visible = false; machine.visible = true
	_round()


func _round() -> void:
	var r: Dictionary = order[n]
	count_l.text = "// BUILD IT · ORDER %d OF %d" % [n + 1, order.size()]
	who_l.text = "Tell %s (%s):" % [TO[r.to][0].split(" · ")[0], TO[r.to][1]]
	mean_l.text = "\"%s\"" % r.mean
	about_l.text = "About: %s\nTime: %s" % [r.about, TIME_LINE[r.mid]]
	mid = 0; style = 1; resp = false; resp_btn.set_pressed_no_signal(false); mid_off = 0.0; style_off = 0.0
	window = maxf(WINDOW_START - WINDOW_STEP * n, 10.0); t = window
	verdict = ""; live = true; lever = 0.0
	note.text = ""; note.visible = false; next_btn.visible = false
	_refresh()


func _spin(which: String, d: int) -> void:   # a drum turns one notch (and you see it roll)
	if not live: return
	if which == "mid": mid = posmod(mid + d, MIDS); mid_off += d   # (it starts where it was shown, then rolls to the middle)
	else: style = posmod(style + d, 3); style_off += d
	_refresh()


func _drum_drag(e: InputEvent, which: String) -> void:   # drag up or down on a drum: it turns a notch per 44 px
	if not (e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT): return
	var grab: Control = null
	for c in machine.get_children():
		if c.has_meta("acc") and c.get_global_rect().has_point(c.get_global_mouse_position()): grab = c
	if grab == null: return
	var acc: float = grab.get_meta("acc") + e.relative.y
	while absf(acc) >= 44.0:
		_spin(which, -1 if acc > 0 else 1); acc -= signf(acc) * 44.0
	grab.set_meta("acc", acc)


func _lever_input(e: InputEvent) -> void:   # pull it down (or just tap it): it goes all the way, sends, and springs back up
	if not live: return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			lever_drag = true; lever_from = e.position.y
			if lever_tw: lever_tw.kill()
		elif lever_drag:
			lever_drag = false
			if lever > 0.55 or absf(e.position.y - lever_from) < 6.0: _pull()
			else: _lever_home()
	elif e is InputEventMouseMotion and lever_drag:
		lever = clampf((e.position.y - lever_from) / 110.0, 0.0, 1.0)


func _pull() -> void:   # the rest of the way down, a clunk, the message goes; then back up, no bounce
	if lever_tw: lever_tw.kill()
	lever_tw = create_tween(); lever_tw.tween_property(self, "lever", 1.0, 0.12 * (1.0 - lever) + 0.02).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	lever_tw.tween_callback(func(): _send(false))
	lever_tw.tween_interval(0.12)
	lever_tw.tween_property(self, "lever", 0.0, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if test: lever = 1.0; _send(false)


func _lever_home() -> void:
	if lever_tw: lever_tw.kill()
	lever_tw = create_tween(); lever_tw.tween_property(self, "lever", 0.0, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _send(late: bool) -> void:
	if not live: return
	live = false
	var r: Dictionary = order[n]
	var ok := not late and right_answer(r, mid, style, resp)
	if not late:   # each part goes in your mistake log on its own
		Progress.note(MID_KEYS[r.mid], mid == r.mid or mid in r.get("also", []))
		Progress.note(STYLE_KEYS[r.to], style == r.to)
		if r.resp or resp: Progress.note("respect", resp == r.resp)
	if ok: right += 1
	verdict = "late" if late else ("ok" if ok else "bad")
	var want := word(r.stem, r.mid, r.to, r.resp)
	var why := []
	if late: why.append("The window closed before you sent it.")
	else:
		if not (mid == r.mid or mid in r.get("also", [])): why.append(["It's now, or in general: nothing in the middle.", "It already happened: 았/었.", "Right now, in the middle of it: 고 있.", "Back then, in the middle of it: 고 있었.", "Going to: ㄹ 거.", "Wants to: 고 싶.", "Has to: 아야/어야 해."][r.mid])
		if resp != r.resp: why.append("It's about %s: respect, 시." % r.about.split(" (")[0] if r.resp else "It's about you: never respect (시) for yourself.")
		if style != r.to: why.append(["Your handler's an old friend: casual.", "A guest you just met: polite 요.", "The broker, business: formal 습니다."][r.to])
	if ok and mid != r.mid: why.append("(고 있 would make 'right now' clearer.)")
	note.text = ("SENT CLEAN.  %s %s  %s" % [r.pre, want, " ".join(why)]) if ok else ("GARBLED.  It's %s %s.  %s" % [r.pre, want, " ".join(why)])
	note.add_theme_color_override("font_color", Color(0.6, 0.95, 0.65) if ok else Color(1, 0.7, 0.55)); note.visible = true
	if not ok: mid = r.mid; style = r.to; resp = r.resp; resp_btn.set_pressed_no_signal(resp)   # the drums roll to the right parts
	_say("build/" + r.k)
	next_btn.visible = true; next_btn.text = "NEXT ORDER  ▸" if n < order.size() - 1 else "END OF SHIFT  ▸"
	_refresh()


func _next() -> void:
	n += 1
	if n < order.size(): _round(); return
	machine.visible = false; end_box.visible = true
	end_l.text = "%d of %d sent clean.\n%s" % [right, order.size(), "Control's impressed." if right == order.size() else ("Nearly there." if right >= order.size() - 2 else "Keep at it: when is it, who's it about, who's listening?")]
	(end_box.get_meta("weak") as Label).text = Progress.weak_line()


func _refresh() -> void:   # the readout: the sentence as the drums say it now
	var r: Dictionary = order[n]
	var f := forms(r.stem, mid, style, resp)
	readout.text = "[center][font_size=46]%s [color=#%s]%s[/color][color=#%s]%s[/color][color=#%s]%s[/color][/font_size][/center]" % [r.pre, COL.word.to_html(false), f[0], (COL.resp if resp else COL.mid).to_html(false), f[1], COL.end.to_html(false), f[2]]
	var fnt := get_theme_default_font(); var size := 46
	while size > 26 and fnt.get_string_size(r.pre + " " + f[0] + f[1] + f[2], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > 580.0: size -= 2
	readout.text = readout.text.replace("font_size=46", "font_size=%d" % size)
	state_l.text = "READOUT\n" + {"": "● LIVE", "ok": "● SENT", "bad": "● GARBLED", "late": "● MISSED"}[verdict]
	state_l.add_theme_color_override("font_color", {"": Color(0.72, 0.58, 0.31), "ok": Color(0.5, 0.9, 0.55), "bad": Color(0.95, 0.4, 0.3), "late": Color(0.95, 0.4, 0.3)}[verdict])
	drums.queue_redraw(); resp_btn.queue_redraw()


func _say(clip: String) -> void:
	said.append(clip)
	if not ResourceLoader.exists("res://voice/%s.mp3" % clip): return
	if not clips.has(clip): clips[clip] = load("res://voice/%s.mp3" % clip)
	voice.stream = clips[clip]; voice.play()


# ---------------------------------------------------------------- drawing

func _draw_desk(c: Control) -> void:   # beyond the stage: dark wood
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.06, 0.045, 0.035))


func _draw_lamp(c: Control) -> void:   # the desk under a warm lamp: wood grain, the pool of light, a coffee ring, a pencil
	c.draw_texture_rect(wood, Rect2(0, 0, W, H), true, Color(1, 1, 1))
	for k in 16: c.draw_circle(Vector2(W * 0.56, 40), 900.0 - k * 52.0, Color(1, 0.78, 0.48, 0.016))
	c.draw_arc(Vector2(178, 690), 78, 0, TAU, 48, Color(0.43, 0.27, 0.12, 0.22), 7)
	c.draw_set_transform(Vector2(120, 640), deg_to_rad(-24), Vector2.ONE)
	c.draw_rect(Rect2(-80, -6, 190, 12), Color(0.16, 0.16, 0.18)); c.draw_rect(Rect2(110, -6, 14, 12), BRASS)
	c.draw_colored_polygon(PackedVector2Array([Vector2(-80, -6), Vector2(-98, 0), Vector2(-80, 6)]), Color(0.79, 0.65, 0.46))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	c.draw_texture_rect(speck, Rect2(0, 0, W, H), true)


func _draw_shade(c: Control) -> void:   # the lamp falls off toward the edges
	for k in 8:
		var g := 40.0 * k
		c.draw_rect(Rect2(-g, -g, W + 2 * g, H + 2 * g), Color(0, 0, 0, 0.1), false, 60.0)


func _draw_paper(c: Control) -> void:   # the order: paper fibre, a paperclip
	var rng := RandomNumberGenerator.new(); rng.seed = 4
	for k in 500: c.draw_circle(Vector2(rng.randf() * c.size.x, rng.randf() * c.size.y), 0.8, Color(0.47, 0.39, 0.27, 0.16))
	c.draw_arc(Vector2(55, 6), 13, PI, TAU, 16, Color(0.6, 0.63, 0.65), 4); c.draw_line(Vector2(42, 6), Vector2(42, 32), Color(0.6, 0.63, 0.65), 4); c.draw_line(Vector2(68, 6), Vector2(68, 24), Color(0.6, 0.63, 0.65), 4)


func _screw(c: Control, at: Vector2) -> void:
	c.draw_circle(at + Vector2(0, 1), 6.5, Color(0, 0, 0, 0.7)); c.draw_circle(at, 6, Color(0.55, 0.45, 0.28)); c.draw_circle(at - Vector2(1.5, 1.5), 3.5, Color(0.88, 0.76, 0.48))
	c.draw_line(at - Vector2(4, 1), at + Vector2(4, 1), Color(0.25, 0.2, 0.12), 1.5)


func _draw_machine(c: Control) -> void:   # the case: bakelite over wood, a bevel, brass screws and plate, lights, vents
	var s := c.size
	c.draw_style_box(_shadowed(), Rect2(Vector2.ZERO, s))
	c.draw_texture_rect(speck, Rect2(12, 12, s.x - 24, s.y - 24), true, Color(1, 1, 1, 0.6))
	for k in 10: c.draw_rect(Rect2(12, 12 + k * 4, s.x - 24, 4), Color(1, 0.85, 0.6, 0.012 * (10 - k)))
	c.draw_rect(Rect2(12, s.y - 70, s.x - 24, 58), Color(0, 0, 0, 0.18))
	c.draw_line(Vector2(60, 70), Vector2(260, 64), Color(0, 0, 0, 0.35), 1); c.draw_line(Vector2(61, 71), Vector2(261, 65), Color(1, 0.88, 0.7, 0.08), 1)
	for at in [Vector2(22, 22), Vector2(s.x - 22, 22), Vector2(22, s.y - 22), Vector2(s.x - 22, s.y - 22)]: _screw(c, at)
	var plate := Rect2(40, 20, 360, 22)
	c.draw_rect(Rect2(plate.position + Vector2(0, 2), plate.size), Color(0, 0, 0, 0.6)); c.draw_rect(plate, Color(0.82, 0.68, 0.4)); c.draw_rect(Rect2(plate.position, Vector2(plate.size.x, 6)), Color(1, 0.92, 0.7, 0.35))
	c.draw_string(get_theme_default_font(), plate.position + Vector2(10, 16), "탈 · MODEL K-3 CIPHER · S/N 0091", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.11, 0.09, 0.08))
	var lamps := [["PWR", GOLD, true], ["ARMED", RED.lightened(0.2), live], ["TX", Color(0.88, 0.35, 0.23), verdict != "" and fmod(clock, 0.5) < 0.3]]
	for i in 3:
		var at := Vector2(s.x - 210 + i * 62, 31)
		var on: bool = lamps[i][2]
		if on: c.draw_circle(at, 10, Color(lamps[i][1].r, lamps[i][1].g, lamps[i][1].b, 0.25))
		c.draw_circle(at, 5.5, lamps[i][1] if on else Color(0.23, 0.19, 0.15))
		c.draw_string(get_theme_default_font(), at + Vector2(9, 4), lamps[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.55, 0.49, 0.41))
	for k in 4: c.draw_rect(Rect2(560, 400 + k * 9, 120, 4), Color(0.07, 0.055, 0.045))   # a vent
	c.draw_string(get_theme_default_font(), Vector2(44, s.y - 22), "SIGNAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.55, 0.49, 0.41))
	for k in 5: c.draw_rect(Rect2(96 + k * 10, s.y - 22 - 6 - k * 4, 6, 6 + k * 4), GOLD if k < 3 else Color(0.29, 0.24, 0.19))
	c.draw_string(get_theme_default_font(), Vector2(230, s.y - 22), "⚠ DO NOT FORCE DRUMS", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.48, 0.42, 0.33))
	for l in [["WORD", 44.0, 150.0], ["TIME & MEANING", 262.0, 200.0], ["SPEECH STYLE", 506.0, 190.0]]:
		c.draw_string(get_theme_default_font(), Vector2(l[1], 94), l[0], HORIZONTAL_ALIGNMENT_CENTER, l[2], 12, Color(0.66, 0.59, 0.49))


func _shadowed() -> StyleBoxFlat:
	var b := _box(Color(0.165, 0.137, 0.11), Color(0.29, 0.24, 0.19), 20, 2)
	b.shadow_color = Color(0, 0, 0, 0.75); b.shadow_size = 28; b.shadow_offset = Vector2(0, 16)
	return b


func _drum(c: Control, r: Rect2, rows: Array, at: int, off: float, col: Color, rail: bool) -> void:   # a drum behind glass: the chosen part big and lit, its neighbours rolling away
	if rail:
		for x in [r.position.x - 14, r.end.x + 4]:
			for y in range(int(r.position.y) + 10, int(r.end.y) - 10, 6): c.draw_rect(Rect2(x, y, 10, 3), BRASS)
	c.draw_style_box(_box(Color(0.07, 0.063, 0.063), BRASS if rail else Color(0.42, 0.35, 0.27), 14, 3), r)
	var f := get_theme_default_font()
	var cy := r.get_center().y
	for k in range(-3, 4):
		if rows.size() == 1 and k != 0: continue   # (the word drum: just the word)
		var idx := posmod(at + k, rows.size())
		var y := cy + (k + off) * 58.0
		var d := absf(k + off)
		if d > 2.4: continue
		var size := int(lerpf(56.0, 22.0, clampf(d / 2.0, 0.0, 1.0)))
		var a := clampf(1.0 - d * 0.42, 0.12, 1.0)
		var txt: String = rows[idx]
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		while w > r.size.x - 16 and size > 20:   # (a long word still fits its window)
			size -= 2; w = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var yy := y + size * 0.36
		if yy - size < r.position.y + 4 or yy > r.end.y - 2: continue   # (clipped by the window)
		var cc := col if d < 0.5 else Color(0.5, 0.43, 0.35)
		c.draw_string(f, Vector2(r.get_center().x - w / 2, yy), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(cc.r, cc.g, cc.b, a))
	var band := Rect2(r.position.x + 3, cy - 36, r.size.x - 6, 72)
	c.draw_rect(band, Color(col.r, col.g, col.b, 0.06)); c.draw_line(band.position, Vector2(band.end.x, band.position.y), BRASS, 2); c.draw_line(Vector2(band.position.x, band.end.y), band.end, BRASS, 2)
	for k in 10:   # the glass: dark at top and bottom, where the drum turns away
		var a2 := 0.55 * pow(1.0 - k / 10.0, 1.6)
		c.draw_rect(Rect2(r.position.x + 3, r.position.y + 3 + k * 4, r.size.x - 6, 4), Color(0, 0, 0, a2))
		c.draw_rect(Rect2(r.position.x + 3, r.end.y - 7 - k * 4, r.size.x - 6, 4), Color(0, 0, 0, a2))
	c.draw_rect(Rect2(r.position.x + 3, r.position.y + 3, r.size.x - 6, r.size.y * 0.3), Color(1, 1, 1, 0.025))
	if rail: c.draw_colored_polygon(PackedVector2Array([Vector2(r.position.x + 3, cy - 8), Vector2(r.position.x + 13, cy), Vector2(r.position.x + 3, cy + 8)]), GOLD)


func _draw_drums(c: Control) -> void:
	if order.is_empty(): return
	var r: Dictionary = order[n]
	_drum(c, Rect2(44, 104, 150, 250), [r.stem], 0, 0.0, COL.word, false)
	c.draw_string(get_theme_default_font(), Vector2(44, 340), r.gloss, HORIZONTAL_ALIGNMENT_CENTER, 150, 12, Color(0.6, 0.53, 0.43))
	var mids := []
	for m in MIDS:
		var p: String = forms(r.stem, m, style, resp)[1].strip_edges()
		mids.append(p if p != "" else "—")
	_drum(c, Rect2(262, 104, 200, 250), mids, mid, mid_off, COL.resp if resp else COL.mid, true)
	var ends := []
	for e in 3:
		var p: String = forms(r.stem, mid, e, resp)[2]
		ends.append(p if p != "" else "—")
	_drum(c, Rect2(506, 104, 190, 250), ends, style, style_off, COL.end, true)


func _draw_switch(b: Button) -> void:   # the respect switch: a toggle that flips, a lamp when on
	var on := b.button_pressed
	var s := b.size
	b.draw_style_box(_box(Color(0.1, 0.085, 0.07), Color(0.42, 0.35, 0.27), 6, 2), Rect2(Vector2.ZERO, s))
	var tr := Rect2(10, 12, 48, 24)
	b.draw_style_box(_box(Color(0.35, 0.2, 0.08) if on else Color(0.05, 0.045, 0.04), Color(0, 0, 0), 12, 1), tr)
	b.draw_circle(Vector2(tr.end.x - 12 if on else tr.position.x + 12, tr.get_center().y), 10, Color(0.92, 0.9, 0.86))
	if on: b.draw_circle(Vector2(s.x - 18, s.y / 2), 9, Color(COL.resp.r, COL.resp.g, COL.resp.b, 0.3))
	b.draw_circle(Vector2(s.x - 18, s.y / 2), 5, COL.resp if on else Color(0.23, 0.19, 0.15))
	var f := get_theme_default_font()
	b.draw_string(f, Vector2(66, 30), "시", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, COL.resp if on else Color(0.6, 0.53, 0.43))
	b.draw_string(f, Vector2(92, 30), "RESPECT", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.6, 0.53, 0.43))


func _draw_dial(c: Control) -> void:   # the transmission window: a red arc that runs out, the seconds under it
	var ctr := Vector2(65, 62); var R := 52.0
	c.draw_string(get_theme_default_font(), Vector2(0, -2), "TX WINDOW", HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 12, Color(0.66, 0.59, 0.49))
	c.draw_circle(ctr + Vector2(0, 3), R + 6, Color(0, 0, 0, 0.6)); c.draw_circle(ctr, R + 5, Color(0.42, 0.35, 0.27)); c.draw_circle(ctr, R, Color(0.95, 0.91, 0.82))
	var frac := clampf(t / window, 0.0, 1.0) if window > 0.0 else 0.0
	if frac > 0.0:
		c.draw_arc(ctr, R - 9, -PI / 2, -PI / 2 + TAU * frac, 48, Color(0.64, 0.21, 0.17, 0.9), 7)
	for k in 12:
		var a := -PI / 2 + TAU * k / 12.0
		c.draw_line(ctr + Vector2.from_angle(a) * (R - 3), ctr + Vector2.from_angle(a) * (R - 8 if k % 3 else R - 13), Color(0.16, 0.14, 0.1), 1.5)
	var na := -PI / 2 + TAU * frac
	c.draw_line(ctr, ctr + Vector2.from_angle(na) * (R - 14), Color(0.11, 0.09, 0.08), 3); c.draw_circle(ctr, 6, Color(0.11, 0.09, 0.08))
	var hurry := live and t < 5.0
	var col := Color(0.94, 0.42, 0.36) if hurry or t < window * 0.35 else Color(0.91, 0.78, 0.48)
	c.draw_string(get_theme_default_font(), Vector2(0, 142), "%02d s LEFT" % int(ceil(t)), HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 20 + (2 if hurry and fmod(clock, 0.5) < 0.25 else 0), col)
	var nx := []
	for k in range(1, 4):
		if n + k < order.size(): nx.append("%d s" % int(maxf(WINDOW_START - WINDOW_STEP * (n + k), 10.0)))
	if not nx.is_empty(): c.draw_string(get_theme_default_font(), Vector2(0, 162), "NEXT: " + " · ".join(nx), HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 10, Color(0.55, 0.49, 0.41))


func _draw_lever(c: Control) -> void:   # a slot in the case, the red knob riding down it on a short arm
	var s := c.size
	var slot := Rect2(s.x / 2 - 9, 18, 18, s.y - 52)
	c.draw_style_box(_box(Color(0.04, 0.035, 0.03), Color(0.42, 0.35, 0.27), 9, 2), slot)
	c.draw_rect(Rect2(slot.position.x + 3, slot.position.y + 4, 4, slot.size.y - 8), Color(0, 0, 0, 0.6))
	var ky := lerpf(slot.position.y + 12, slot.end.y - 12, lever)
	var knob := Vector2(s.x / 2, ky)
	c.draw_rect(Rect2(knob.x - 4, knob.y, 8, slot.end.y - knob.y), Color(0.45, 0.38, 0.3))   # the arm, down into the case
	c.draw_circle(knob + Vector2(2, 6), 25, Color(0, 0, 0, 0.45))
	var a := 1.0 if live else 0.55
	c.draw_circle(knob, 24, Color(0.48, 0.12, 0.09, a)); c.draw_circle(knob - Vector2(4, 4), 19, Color(0.86, 0.33, 0.27, a)); c.draw_circle(knob - Vector2(9, 9), 6, Color(1, 0.8, 0.75, 0.6 * a))
	c.draw_rect(Rect2(s.x / 2 - 30, s.y - 30, 60, 14), Color(0.29, 0.24, 0.19))
	c.draw_string(get_theme_default_font(), Vector2(0, s.y), "PULL ▼", HORIZONTAL_ALIGNMENT_CENTER, s.x, 13, GOLD if live else Color(0.42, 0.35, 0.27))


func _draw_scan(c: Control) -> void:   # the readout's glass: faint lines, a glow
	for y in range(6, int(c.size.y) - 6, 4): c.draw_line(Vector2(8, y), Vector2(c.size.x - 8, y), Color(0.91, 0.78, 0.48, 0.035))
	for k in 6: c.draw_rect(Rect2(8 + k * 6, 8 + k * 6, c.size.x - 16 - k * 12, c.size.y - 16 - k * 12), Color(0.91, 0.78, 0.48, 0.012))


# ---------------------------------------------------------------- tester (godot res://minigames/parts/parts.tscn -- --partstest)

var _fails := 0
func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: _fails += 1


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://").path_join("../build/spy"); DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(nm + ".png"))


func _dial_to(r: Dictionary, m: int, e: int, rs: bool) -> void:   # (turn the drums to these)
	while mid != m: _spin("mid", 1)
	while style != e: _spin("style", 1)
	if resp != rs: resp_btn.button_pressed = rs


func _run_test() -> void:
	AudioServer.set_bus_mute(0, true)
	Progress.use("user://endings_test.json")
	get_window().position = Vector2i(-3000, 60)
	await get_tree().process_frame
	print("== parts")
	var bad := []
	for r in ROUNDS:
		var w := word(r.stem, r.mid, r.to, r.resp)
		if w != r.want: bad.append("%s: built %s, want %s" % [r.k, w, r.want])
		if not ResourceLoader.exists("res://voice/build/%s.mp3" % r.k): bad.append(r.k + ": no voice")
	_check(bad.is_empty(), "every order's parts join into the real word (기다리+ㄹ 거+예요 = 기다릴 거예요, 찾+으셨+어요 = 찾으셨어요…), and Eric says each one %s" % str(bad))
	var samples := {"찾|0|1|f": "찾아요", "먹|0|0|f": "먹어", "기다리|0|1|f": "기다려요", "기다리|0|2|f": "기다립니다", "보|1|1|f": "봤어요", "하|1|0|f": "했어", "만나|1|2|f": "만났습니다",
		"마시|1|1|f": "마셨어요", "가|4|2|f": "갈 겁니다", "읽|4|0|f": "읽을 거야", "보|6|1|f": "봐야 해요", "찾|0|1|t": "찾으세요", "가|0|2|t": "가십니다", "오|1|1|t": "오셨어요", "읽|2|1|t": "읽고 계세요", "찾|6|1|t": "찾으셔야 해요"}
	var bad2 := []
	for k in samples:
		var p: PackedStringArray = k.split("|")
		var w := word(p[0], int(p[1]), int(p[2]), p[3] == "t")
		if w != samples[k]: bad2.append("%s → %s (want %s)" % [k, w, samples[k]])
	_check(bad2.is_empty(), "every combination on the drums is real Korean, wrong ones too (봤어요, 갈 겁니다, 가십니다, 읽고 계세요…) %s" % str(bad2))
	var mids := {}; var tos := {}; var resps := 0
	for r in ROUNDS:
		mids[r.mid] = mids.get(r.mid, 0) + 1; tos[r.to] = tos.get(r.to, 0) + 1
		if r.resp: resps += 1
	_check(mids.size() == MIDS and tos.size() == 3 and tos.values().all(func(c): return c >= 4) and resps >= 4 and resps <= ROUNDS.size() / 3, "every middle is the answer somewhere, every style 4+ times, respect in some orders (%d) but not most" % resps)
	_check(ROUNDS.all(func(r): return not r.mean.to_lower().contains("respect") and not r.about.contains("respect")), "no shortcuts: the order never says 'respect' (only who it's about)")
	_check(live and t == WINDOW_START and mid == 0 and style == 1 and not resp and readout.text.contains(order[0].pre), "an order: the drums at rest, the window full (%d s), the readout shows what the drums say" % int(t))
	await _shot("parts_start")
	var r0: Dictionary = order[0]
	var below := posmod(mid + 1, MIDS)
	_spin("mid", 1)
	_check(mid == below and mid_off > 0.0, "▼: the part shown just below the window comes into it, rolling up from below")
	mid_off = 0.0; var above2 := posmod(mid - 1, MIDS)
	_spin("mid", -1)
	_check(mid == above2 and mid_off < 0.0, "▲: the part shown just above comes into the window, rolling down from above")
	_spin("mid", 1); _spin("mid", -1); mid = 1
	_spin("mid", -1); _spin("mid", -1)
	_check(mid == MIDS - 1, "drums wrap round")
	help_btn.pressed.emit(); await get_tree().process_frame
	_check(legend.visible, "? shows what each part means")
	await _shot("parts_help")
	legend.visible = false
	_dial_to(r0, r0.mid, r0.to, r0.resp); await get_tree().process_frame
	var f0 := forms(r0.stem, r0.mid, r0.to, r0.resp)
	_check(readout.get_parsed_text().contains(f0[0] + f0[1] + f0[2]), "the readout builds the word as you turn the drums (%s)" % readout.get_parsed_text().strip_edges())
	await _shot("parts_built")
	var t0 := t; _process(1.0)
	_check(t < t0, "the window runs down")
	_pull()
	_check(not live and verdict == "ok" and right == 1 and note.text.begins_with("SENT CLEAN") and said.back() == "build/" + r0.k and next_btn.visible, "pull the lever: sent clean, and Eric says it")
	await _shot("parts_right")
	next_btn.pressed.emit(); await get_tree().process_frame
	_check(n == 1 and window == WINDOW_START - WINDOW_STEP and t == window, "the next order's window is shorter (%d s)" % int(window))
	var r1: Dictionary = order[1]
	_dial_to(r1, (r1.mid + 3) % MIDS if not (((r1.mid + 3) % MIDS) in r1.get("also", [])) else (r1.mid + 4) % MIDS, r1.to, not r1.resp); _pull()
	_check(verdict == "bad" and right == 1 and note.text.begins_with("GARBLED") and note.text.contains(r1.want) and mid == r1.mid and resp == r1.resp, "wrong parts: garbled, the right word, why, and the drums roll to it")
	await _shot("parts_wrong")
	next_btn.pressed.emit(); await get_tree().process_frame
	_process(t + 0.1)
	_check(verdict == "late" and not live and note.text.contains("window closed"), "too slow: the window closes, the order's missed")
	for i in order.size() - 3:
		next_btn.pressed.emit(); await get_tree().process_frame
		var r: Dictionary = order[n]; _dial_to(r, r.mid, r.to, r.resp); _pull()
	next_btn.pressed.emit(); await get_tree().process_frame
	_check(end_box.visible and end_l.text.begins_with("%d of 8 sent clean" % right), "after eight: the shift's over (%s)" % end_l.text.split("\n")[0])
	var wl: Label = end_box.get_meta("weak")
	_check(wl.text.begins_with("Coming back more often"), "the debrief says which endings are coming back (%s)" % wl.text)
	await _shot("parts_end")
	Progress.use("user://endings_test.json")   # your mistake log: weak endings come back
	for k in 5: Progress.note("was_doing", false)
	var keys := func(r): return [MID_KEYS[r.mid], STYLE_KEYS[r.to]] + (["respect"] if r.resp else [])
	var hits := 0; var plain := 0
	for k in 300:
		hits += Progress.pick(ROUNDS, ROUNDS_PER_GAME, keys).filter(func(r): return r.mid == 3).size()
	Progress.use("user://endings_test.json")
	for k in 300:
		plain += Progress.pick(ROUNDS, ROUNDS_PER_GAME, keys).filter(func(r): return r.mid == 3).size()
	_check(hits > plain * 1.4, "slip on 고 있었 a lot, and its orders come up more (%d vs %d in 300 runs)" % [hits, plain])
	for k in 5: Progress.note("was_doing", false)
	Progress.note("was_doing", true)
	Progress._loaded = false
	_check(absf(Progress.miss("was_doing") - 4.5) < 0.01 and Progress.weak_line().contains("고 있었어요"), "it's saved on the phone (miss %.1f after reloading), and getting it right brings it down" % Progress.miss("was_doing"))
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)
