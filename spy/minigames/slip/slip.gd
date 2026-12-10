extends Control
const Lines = preload("res://core/lines.gd")   # the Korean comes from spy/data/*.json
const Progress = preload("res://minigames/progress.gd")   # your mistake log: weak endings come back more often
## Endings game 1: Fix the slip (실수 고치기), as a wiretap console in a surveillance van. Someone asks Eric a question; his
## answer is on the monitor, usually with one wrong ending in it: the wrong time (했어요 for 할 거예요…), wants vs has to,
## or too casual / too respectful. Find the slip (tap it: the console flags it ANOMALY), load the cartridge with the right
## ending, and PATCH IN before they notice. Some tapes are clean (random, never most): press NO SLIP. Tap a word that was
## fine, let a slip through, or run out of time, and suspicion goes up; three and Eric's cover is blown.

const TIME := 25.0                 # before anyone notices (the clock starts once they've finished asking)
const PER_RUN := 8                 # tapes in a run (from the whole pool)
const CLEAN_CHANCE := 0.25         # each tape might have no slip at all…
const CLEAN_MAX := 3               # …but most always do
const COVER := 3                   # mistakes before Eric's cover is blown
const COLS := 206                  # a voice strip: one thin line per slice of the recording
static var ROUNDS: Array = Lines.data("slip").rounds
const W := 1280.0
const H := 720.0
const AMBER := Color(1.0, 0.64, 0.24)
const AMBER_TXT := Color(1.0, 0.9, 0.75)
const AMBER_DIM := Color(0.48, 0.35, 0.18)
const RED := Color(1.0, 0.29, 0.24)
const GREEN := Color(0.55, 1.0, 0.6)
const STEEL := Color(0.08, 0.09, 0.11)
const STEEL_EDGE := Color(0.16, 0.18, 0.2)
const GREY := Color(0.49, 0.53, 0.56)
var order: Array = []
var n := 0                         # which round
var smooth := 0                    # fixed in time
var results: Array = []            # each tape: clean or not (the debrief's lights)
var clean: Array = []              # each tape in this run: true if Eric got it right (no slip)
var cur_line: Array = []           # the words on the monitor this tape
var suspicion := 0
var noslip_btn: Button
var t := 0.0
var live := false                  # the clock's running
var picking := false               # you found the slip: load a cartridge
var chosen := ""                   # the cartridge you loaded
var test := false
var voice: AudioStreamPlayer
var clips := {}
var said: Array = []               # (tester) what played
# the machine's moving parts
var reel_a := 0.0
var vu := 0.0                      # needle, 0..1
var clock := 0.0
var level := 0.0                   # how loud the voice is right now, 0..1 (measured off the audio)
var analyzer: AudioEffectSpectrumAnalyzerInstance
var speaking := ""                 # whose voice is on: "them" or "eric"
var waves := {"them": PackedFloat32Array(), "eric": PackedFloat32Array()}   # what's been recorded (-1: not yet)
var wave_at := -1                  # the column being recorded
var hold := false                  # the clock waits while they ask
var briefed := false               # the briefing's been read
var step := ""                     # what the banner is telling you to do
var shake := 0.0
# screen
var stage: Control
var anim: Array = []               # controls redrawn every frame
var round_l: Label
var who_l: Label
var q_l: Label
var q_en: Label
var you_l: Label
var tc_l: Label
var line_box: HBoxContainer
var anomaly: Label
var opt_box: VBoxContainer
var slots_hint: Label
var patch_btn: Button
var next_btn: Button
var arm: Control
var note: Label
var timer_l: Label
var timer_box: Panel
var brushed: ImageTexture            # brushed-metal streaks (made once)
var grain: ImageTexture              # fine speckle
var tune := 103.7                  # the tuning drum: the frequency under the needle
var tune_tw: Tween
var rec_l: Label
var leds: Array = []
var flash: ColorRect
var play_box: Control              # the console (hidden at the end)
var end_box: Control
var end_l: Label
var mono: SystemFont
var banner: Label                  # the step you're on, big, over the monitor
var banner_sb: StyleBoxFlat
var brief: Panel                   # how to play, before the first tape
var wave_them: Control
var wave_eric: Control
var start_btn: Button
var was_row: HBoxContainer          # after the tape: what Eric actually said, to compare
var was_l: RichTextLabel
var focus: Control                 # a pulsing frame round the part you use next


func _ready() -> void:
	test = "--sliptest" in OS.get_cmdline_user_args()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mono = SystemFont.new(); mono.font_names = PackedStringArray(["Share Tech Mono", "Consolas", "DejaVu Sans Mono", "Droid Sans Mono", "monospace", "Courier New"])
	voice = AudioStreamPlayer.new(); add_child(voice)
	var bi := AudioServer.get_bus_index("SlipVoice")   # its own bus, with a meter on it, so the strips follow the real voice
	if bi == -1:
		AudioServer.add_bus(); bi = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bi, "SlipVoice"); AudioServer.set_bus_send(bi, "Master")
		var sa := AudioEffectSpectrumAnalyzer.new(); sa.buffer_length = 0.1; AudioServer.add_bus_effect(bi, sa)
	voice.bus = "SlipVoice"
	analyzer = AudioServer.get_bus_effect_instance(bi, 0) as AudioEffectSpectrumAnalyzerInstance
	var bg := Control.new(); bg.set_anchors_preset(Control.PRESET_FULL_RECT); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bg.draw.connect(_draw_van.bind(bg)); add_child(bg)
	stage = Control.new(); stage.set_anchors_preset(Control.PRESET_CENTER); stage.offset_left = -W / 2; stage.offset_right = W / 2; stage.offset_top = -H / 2; stage.offset_bottom = H / 2
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(stage)
	play_box = Control.new(); play_box.size = Vector2(W, H); play_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; stage.add_child(play_box)
	_make_textures()
	_build_top(); _build_left(); _build_center(); _build_right()
	end_box = _build_end()
	focus = _animated(Control.new()); focus.size = Vector2(W, H); focus.mouse_filter = Control.MOUSE_FILTER_IGNORE; focus.draw.connect(_draw_focus.bind(focus)); stage.add_child(focus)
	brief = _build_brief()
	flash = ColorRect.new(); flash.color = Color(1, 0.2, 0.15, 0.0); flash.set_anchors_preset(Control.PRESET_FULL_RECT); flash.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(flash)
	var back := _button("MENU", 18, Vector2(110, 44)); back.position = Vector2(24, 14); back.pressed.connect(func(): get_tree().change_scene_to_file("res://gui/menu.tscn")); stage.add_child(back)
	_start()
	if test: _run_test()


# ---------------------------------------------------------------- building the console

func _make_textures() -> void:   # brushed streaks run along the metal; speckle breaks up the flat colour
	var rng := RandomNumberGenerator.new(); rng.seed = 447
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	for y in 256:
		var v := rng.randf(); var row := rng.randf_range(0.25, 1.0)
		for x in 256:
			v = lerpf(v, rng.randf(), 0.05)
			img.set_pixel(x, y, Color(1, 1, 1, row * v))
	brushed = ImageTexture.create_from_image(img)
	var g := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var k := rng.randf()
			g.set_pixel(x, y, Color(1, 1, 1, rng.randf() * 0.6) if k > 0.5 else Color(0, 0, 0, rng.randf() * 0.8))
	grain = ImageTexture.create_from_image(g)


func _metal(c: Control, r: Rect2, base: Color, screws := false) -> void:   # a plate of real-looking metal: light from above, brushed, speckled, bevelled, worn
	c.draw_rect(r, base)
	var top := base.lightened(0.1); var bot := base.darkened(0.35)
	c.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), PackedColorArray([top, top, bot, bot]))
	c.draw_texture_rect(brushed, r, false, Color(1, 1, 1, 0.07))
	c.draw_texture_rect(grain, r, true, Color(1, 1, 1, 0.09))
	var rng := RandomNumberGenerator.new(); rng.seed = int(r.position.x * 13 + r.position.y * 7 + r.size.x)
	for k in int(r.size.x * r.size.y / 9000.0) + 2:   # scuffs and scratches
		var a := r.position + Vector2(rng.randf() * r.size.x, rng.randf() * r.size.y)
		c.draw_line(a, a + Vector2.from_angle(rng.randf_range(-0.5, 0.5)) * rng.randf_range(8, 40), Color(1, 1, 1, rng.randf_range(0.02, 0.06)), 1.0)
	c.draw_line(r.position + Vector2(1, 1), Vector2(r.end.x - 1, r.position.y + 1), Color(1, 1, 1, 0.16), 1.0)   # bevel: lit top and left edge,
	c.draw_line(r.position + Vector2(1, 1), Vector2(r.position.x + 1, r.end.y - 1), Color(1, 1, 1, 0.07), 1.0)
	c.draw_line(Vector2(r.position.x + 1, r.end.y - 1), r.end - Vector2(1, 1), Color(0, 0, 0, 0.6), 1.5)   # shadowed bottom and right
	c.draw_line(Vector2(r.end.x - 1, r.position.y + 1), r.end - Vector2(1, 1), Color(0, 0, 0, 0.4), 1.5)
	if screws:
		var i := 0
		for sp in [r.position + Vector2(11, 11), Vector2(r.end.x - 11, r.position.y + 11), Vector2(r.position.x + 11, r.end.y - 11), r.end - Vector2(11, 11)]:
			_screw(c, sp, 0.4 + i * 1.3); i += 1


func _screw(c: Control, at: Vector2, ang: float) -> void:   # recessed, domed, a slot at its own angle
	c.draw_circle(at + Vector2(0.5, 1.5), 6.5, Color(0, 0, 0, 0.55))
	c.draw_circle(at, 5.5, Color(0.3, 0.32, 0.34))
	c.draw_circle(at - Vector2(1.2, 1.2), 3.6, Color(0.42, 0.44, 0.46))
	c.draw_arc(at, 5.5, PI * 0.9, PI * 1.6, 8, Color(1, 1, 1, 0.3), 1.0)
	var d := Vector2.from_angle(ang) * 4.5
	c.draw_line(at - d, at + d, Color(0.08, 0.09, 0.1), 1.8)


func _label(s: String, size: int, col: Color, use_mono := false) -> Label:
	var l := Label.new(); l.text = s; l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", col)
	if use_mono: l.add_theme_font_override("font", mono)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE; return l


func _box(col: Color, edge: Color, radius: int, border := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new(); s.bg_color = col; s.border_color = edge; s.set_border_width_all(border); s.set_corner_radius_all(radius); return s


func _panel(pos: Vector2, size: Vector2, parent: Control) -> Panel:   # brushed steel with a screw in each corner
	var p := Panel.new(); p.position = pos; p.size = size; var ps := _box(Color(0.082, 0.094, 0.106), Color(0.03, 0.035, 0.04), 3, 1); ps.shadow_color = Color(0, 0, 0, 0.6); ps.shadow_size = 10; ps.shadow_offset = Vector2(0, 4)
	p.add_theme_stylebox_override("panel", ps); p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	var d := Control.new(); d.size = size; d.mouse_filter = Control.MOUSE_FILTER_IGNORE; d.draw.connect(_draw_steel.bind(d)); p.add_child(d)
	return p


func _button(s: String, size: int, min: Vector2) -> Button:
	var b := Button.new(); b.text = s; b.add_theme_font_size_override("font_size", size); b.custom_minimum_size = min; b.size = min
	b.add_theme_font_override("font", mono)
	for st in ["normal", "hover", "focus"]: b.add_theme_stylebox_override(st, _box(Color(0.12, 0.14, 0.15), Color(0.23, 0.25, 0.28), 6, 2))
	b.add_theme_stylebox_override("pressed", _box(Color(0.18, 0.2, 0.22), Color(0.35, 0.38, 0.4), 6, 2))
	b.add_theme_stylebox_override("disabled", _box(Color(0.09, 0.1, 0.11), Color(0.16, 0.18, 0.2), 6, 2))
	return b


func _animated(c: Control) -> Control:
	anim.append(c); return c


func _build_top() -> void:   # the van's window, the rack, a label
	var win := _animated(Control.new()); win.position = Vector2(330, 10); win.size = Vector2(620, 46); win.mouse_filter = Control.MOUSE_FILTER_IGNORE
	win.draw.connect(_draw_window.bind(win)); play_box.add_child(win)
	var rack := _animated(Control.new()); rack.position = Vector2(150, 12); rack.size = Vector2(160, 44); rack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rack.draw.connect(_draw_rack.bind(rack)); play_box.add_child(rack)
	var van := _label("VAN 2 · PARKED B2\n● ENGINE OFF", 11, Color(0.36, 0.4, 0.43), true); van.position = Vector2(966, 14); play_box.add_child(van)
	var hp := Control.new(); hp.position = Vector2(1120, 10); hp.size = Vector2(120, 52); hp.mouse_filter = Control.MOUSE_FILTER_IGNORE; hp.draw.connect(_draw_jack.bind(hp)); play_box.add_child(hp)


func _build_left() -> void:   # recorder: reels, VU meter, knobs, lights, a sticky note, the countdown
	var p := _panel(Vector2(22, 74), Vector2(250, 624), play_box)
	var t1 := _label("TAPE RECORDER", 12, GREY, true); t1.position = Vector2(26, 16); p.add_child(t1)
	var t2 := _label("S/N 0447-K", 11, Color(0.29, 0.33, 0.36), true); t2.position = Vector2(150, 17); p.add_child(t2)
	var reels := _animated(Control.new()); reels.position = Vector2(18, 44); reels.size = Vector2(214, 110); reels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reels.draw.connect(_draw_reels.bind(reels)); p.add_child(reels)
	var meter := _animated(Control.new()); meter.position = Vector2(18, 162); meter.size = Vector2(214, 104); meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.draw.connect(_draw_vu.bind(meter)); p.add_child(meter)
	var cover := _animated(Control.new()); cover.position = Vector2(18, 272); cover.size = Vector2(214, 74); cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.draw.connect(_draw_cover.bind(cover)); p.add_child(cover)
	var lr := HBoxContainer.new(); lr.position = Vector2(18, 352); lr.add_theme_constant_override("separation", 6); p.add_child(lr)
	for l in [["REC", RED], ["SYNC", AMBER], ["MUTE", Color(0.16, 0.18, 0.2)]]:
		var dot := ColorRect.new(); dot.custom_minimum_size = Vector2(9, 9); dot.color = l[1]; dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER; lr.add_child(dot); leds.append(dot)
		lr.add_child(_label(l[0] + "  ", 11, Color(0.36, 0.4, 0.43), true))
	timer_box = Panel.new(); timer_box.position = Vector2(18, 384); timer_box.size = Vector2(214, 118); timer_box.add_theme_stylebox_override("panel", _box(Color(0.043, 0.051, 0.059), Color(0.23, 0.09, 0.08), 6)); p.add_child(timer_box)
	var tl := _label("BEFORE THEY NOTICE", 13, Color(0.8, 0.2, 0.17), true); tl.position = Vector2(0, 8); tl.size = Vector2(214, 16); tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; timer_box.add_child(tl)
	timer_l = _label("25.0", 60, RED, true); timer_l.position = Vector2(0, 28); timer_l.size = Vector2(214, 80); timer_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_l.pivot_offset = Vector2(107, 40); timer_box.add_child(timer_l)
	var grille := Control.new(); grille.position = Vector2(18, 518); grille.size = Vector2(214, 88); grille.mouse_filter = Control.MOUSE_FILTER_IGNORE; grille.draw.connect(_draw_grille.bind(grille)); p.add_child(grille)


func _build_center() -> void:   # the monitor
	banner = _label("", 24, Color(0.08, 0.06, 0.03)); banner.position = Vector2(290, 64); banner.size = Vector2(560, 48); banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner_sb = _box(AMBER, AMBER, 6, 0); banner_sb.content_margin_left = 16; banner_sb.shadow_color = Color(1, 0.64, 0.24, 0.5); banner_sb.shadow_size = 12
	banner.add_theme_stylebox_override("normal", banner_sb); banner.pivot_offset = Vector2(280, 24); play_box.add_child(banner)
	var title := _label("실수 고치기", 12, GREY, true); title.position = Vector2(862, 68); play_box.add_child(title)
	round_l = _label("TAPE 1 / 8", 16, Color(0.7, 0.74, 0.77), true); round_l.position = Vector2(862, 86); play_box.add_child(round_l)
	var crt := Panel.new(); crt.position = Vector2(290, 116); crt.size = Vector2(680, 532); crt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cs := _box(Color(0.07, 0.047, 0.02), Color(0.106, 0.122, 0.133), 22, 10); cs.shadow_color = Color(1.0, 0.6, 0.2, 0.08); cs.shadow_size = 18; crt.add_theme_stylebox_override("panel", cs); play_box.add_child(crt)
	var glow := _animated(Control.new()); glow.size = crt.size; glow.mouse_filter = Control.MOUSE_FILTER_IGNORE; glow.draw.connect(_draw_crt.bind(glow)); crt.add_child(glow)
	var v := VBoxContainer.new(); v.position = Vector2(30, 22); v.size = Vector2(620, 488); v.add_theme_constant_override("separation", 5); crt.add_child(v)
	tc_l = _label("LINE 03 · 42F PENTHOUSE · SEOUL", 11, AMBER_DIM, true); v.add_child(tc_l)
	who_l = _label("", 14, AMBER, true); v.add_child(who_l)
	var qrow := HBoxContainer.new(); qrow.add_theme_constant_override("separation", 14); v.add_child(qrow)
	q_l = _label("", 30, AMBER_TXT); qrow.add_child(q_l)
	var hear := _button("▶", 20, Vector2(52, 44)); hear.pressed.connect(func(): _say(order[n].q_clip)); hear.size_flags_vertical = Control.SIZE_SHRINK_CENTER; qrow.add_child(hear)
	wave_them = _wave_strip("them"); v.add_child(wave_them)
	q_en = _label("", 17, Color(0.79, 0.54, 0.21)); v.add_child(q_en)
	var div := ColorRect.new(); div.color = Color(0.29, 0.2, 0.09); div.custom_minimum_size = Vector2(0, 1); v.add_child(div)
	var yrow := HBoxContainer.new(); yrow.add_theme_constant_override("separation", 10); v.add_child(yrow)
	var hear_e := _button("▶", 16, Vector2(44, 34)); hear_e.size_flags_vertical = Control.SIZE_SHRINK_CENTER; yrow.add_child(hear_e)
	hear_e.pressed.connect(func(): _say(order[n].fix if (not live or clean[n]) else "slip/said_" + order[n].k))   # as he said it (slip and all); after the tape, how it should go
	you_l = _label("", 14, Color(0.88, 0.71, 0.31), true); you_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; you_l.custom_minimum_size = Vector2(566, 0); yrow.add_child(you_l)
	var lwrap := Control.new(); lwrap.custom_minimum_size = Vector2(620, 96); v.add_child(lwrap)
	line_box = HBoxContainer.new(); line_box.position = Vector2(0, 26); line_box.add_theme_constant_override("separation", 14); lwrap.add_child(line_box)
	anomaly = _label("ANOMALY", 13, Color(0.04, 0.05, 0.06), true)
	var ast := _box(RED, RED, 0); ast.content_margin_left = 8; ast.content_margin_right = 8; anomaly.add_theme_stylebox_override("normal", ast); anomaly.visible = false; lwrap.add_child(anomaly)
	wave_eric = _wave_strip("eric"); v.add_child(wave_eric)
	was_row = HBoxContainer.new(); was_row.add_theme_constant_override("separation", 10); v.add_child(was_row)
	var hear_w := _button("▶", 16, Vector2(44, 34)); hear_w.pressed.connect(func(): _say("slip/said_" + order[n].k)); was_row.add_child(hear_w)
	was_l = RichTextLabel.new(); was_l.bbcode_enabled = true; was_l.fit_content = true; was_l.scroll_active = false; was_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	was_l.custom_minimum_size = Vector2(566, 0); was_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER; was_l.add_theme_font_size_override("normal_font_size", 22); was_l.mouse_filter = Control.MOUSE_FILTER_IGNORE; was_row.add_child(was_l)
	was_row.visible = false
	note = _label("", 15, Color(0.85, 0.8, 0.72)); note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; note.custom_minimum_size = Vector2(620, 0); v.add_child(note)
	rec_l = _label("● REC", 13, RED, true); rec_l.position = Vector2(600, 20); crt.add_child(rec_l)
	var freq := _animated(Control.new()); freq.position = Vector2(290, 654); freq.size = Vector2(680, 48); freq.draw.connect(_draw_freq.bind(freq)); play_box.add_child(freq)
	freq.gui_input.connect(_spin_dial)   # (you can spin it: it does nothing, like a fidget)


func _wave_strip(who: String) -> Control:   # a voice recording: thin lines, drawn as that person speaks
	var w := _animated(Control.new()); w.custom_minimum_size = Vector2(620, 40); w.mouse_filter = Control.MOUSE_FILTER_IGNORE
	w.draw.connect(_draw_wave.bind(w, who)); return w


func _build_brief() -> Panel:   # how to play, on the monitor, before the first tape
	var e := Panel.new(); e.position = Vector2(290, 64); e.size = Vector2(680, 584)
	var bs := _box(Color(0.07, 0.047, 0.02), AMBER, 14, 3); bs.shadow_color = Color(0, 0, 0, 0.7); bs.shadow_size = 30; e.add_theme_stylebox_override("panel", bs); stage.add_child(e)
	var v := VBoxContainer.new(); v.position = Vector2(44, 34); v.size = Vector2(592, 520); v.add_theme_constant_override("separation", 16); e.add_child(v)
	v.add_child(_label("// BRIEFING", 16, AMBER, true))
	var top := _label("Eric is wearing a wire. People at the gala ask him things.\nMost answers have ONE word with the wrong ending: the wrong time, or too casual. Some are fine.", 22, AMBER_TXT)
	top.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; top.custom_minimum_size = Vector2(592, 0); v.add_child(top)
	for s in [["1", "Tap the wrong word (nothing wrong? NO SLIP)."], ["2", "Pick the right fix (it appears on the right)."], ["3", "Press the red PATCH IN button."]]:
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 16); v.add_child(row)
		var num := _label(s[0], 26, Color(0.08, 0.06, 0.03)); num.custom_minimum_size = Vector2(46, 46); num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num.add_theme_stylebox_override("normal", _box(AMBER, AMBER, 23, 0)); row.add_child(num)
		var tx := _label(s[1], 24, Color(0.95, 0.92, 0.86)); tx.size_flags_vertical = Control.SIZE_SHRINK_CENTER; row.add_child(tx)
	var warn := _label("Tap a word that was fine, let a slip through, or run out of time: suspicion goes up. Three and his cover's blown.", 18, Color(1, 0.6, 0.5)); warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; warn.custom_minimum_size = Vector2(592, 0); v.add_child(warn)
	var go := Button.new(); go.text = "START  ▸"; go.add_theme_font_size_override("font_size", 28); go.custom_minimum_size = Vector2(300, 78); go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var gs := _box(AMBER, AMBER, 8, 0); for st in ["normal", "hover", "focus"]: go.add_theme_stylebox_override(st, gs)
	go.add_theme_stylebox_override("pressed", _box(AMBER.darkened(0.2), AMBER, 8, 0)); _paint(go, Color(0.08, 0.06, 0.03))
	go.pressed.connect(func(): briefed = true; brief.visible = false; _round()); v.add_child(go); start_btn = go
	e.visible = false
	return e


func _build_right() -> void:   # the cartridges, the arm switch, the big red button
	var p := _panel(Vector2(988, 74), Vector2(270, 624), play_box)
	var t1 := _label("PATCH CARTRIDGES", 12, GREY, true); t1.position = Vector2(26, 16); p.add_child(t1)
	var clip := Control.new(); clip.position = Vector2(14, 44); clip.size = Vector2(242, 330); clip.clip_contents = true; p.add_child(clip)
	var slots := Control.new(); slots.size = clip.size; slots.mouse_filter = Control.MOUSE_FILTER_IGNORE; slots.draw.connect(_draw_slots.bind(slots)); clip.add_child(slots)
	slots_hint = _label("EMPTY\n\nTAP THE WRONG WORD\nAND THE FIXES\nLOAD IN HERE", 15, Color(0.29, 0.33, 0.36), true); slots_hint.size = Vector2(242, 330); slots_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; slots_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; clip.add_child(slots_hint)
	opt_box = VBoxContainer.new(); opt_box.position = Vector2(4, 4); opt_box.size = Vector2(234, 320); opt_box.add_theme_constant_override("separation", 14); clip.add_child(opt_box)
	arm = _animated(Control.new()); arm.position = Vector2(18, 392); arm.size = Vector2(234, 30); arm.mouse_filter = Control.MOUSE_FILTER_IGNORE; arm.draw.connect(_draw_arm.bind(arm)); p.add_child(arm)
	patch_btn = Button.new(); patch_btn.text = "PATCH IN"; patch_btn.add_theme_font_override("font", mono); patch_btn.add_theme_font_size_override("font_size", 24)
	patch_btn.position = Vector2(18, 436); patch_btn.size = Vector2(234, 84)
	var ps := _box(Color(0.7, 0.14, 0.12), Color(0.35, 0.07, 0.06), 8, 0); ps.border_width_bottom = 6
	patch_btn.add_theme_stylebox_override("normal", ps); patch_btn.add_theme_stylebox_override("hover", ps); patch_btn.add_theme_stylebox_override("focus", ps)
	var pp := _box(Color(0.55, 0.1, 0.09), Color(0.35, 0.07, 0.06), 8, 0); pp.border_width_top = 6; patch_btn.add_theme_stylebox_override("pressed", pp)
	patch_btn.add_theme_stylebox_override("disabled", _box(Color(0.25, 0.08, 0.07), Color(0.18, 0.05, 0.05), 8, 0)); patch_btn.add_theme_color_override("font_disabled_color", Color(0.5, 0.3, 0.28))
	patch_btn.pressed.connect(_patch); p.add_child(patch_btn)
	next_btn = _button("NEXT TAPE  ▸", 22, Vector2(234, 84)); next_btn.position = Vector2(18, 436); next_btn.pressed.connect(_next); p.add_child(next_btn)
	noslip_btn = _button("NO SLIP  ✓", 22, Vector2(234, 60)); noslip_btn.position = Vector2(18, 530); noslip_btn.pressed.connect(_no_slip); p.add_child(noslip_btn)
	var st := _label("PROPERTY OF 탈 FIELD OFFICE · DO NOT REMOVE", 9, Color(0.29, 0.33, 0.36), true); st.position = Vector2(18, 600); p.add_child(st)


func _build_end() -> Control:   # the debrief, on the monitor
	var e := Panel.new(); e.position = Vector2(290, 116); e.size = Vector2(680, 532); e.add_theme_stylebox_override("panel", _box(Color(0.07, 0.047, 0.02), Color(0.106, 0.122, 0.133), 22, 10)); stage.add_child(e)
	var v := VBoxContainer.new(); v.position = Vector2(40, 60); v.size = Vector2(600, 420); v.add_theme_constant_override("separation", 14); e.add_child(v)
	v.add_child(_label("// DEBRIEF · TAPES REVIEWED", 16, AMBER, true))
	end_l = _label("", 28, AMBER_TXT); end_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; end_l.custom_minimum_size = Vector2(600, 0); v.add_child(end_l)
	var wl := _label("", 18, Color(1, 0.75, 0.5)); wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; wl.custom_minimum_size = Vector2(600, 0); v.add_child(wl); e.set_meta("weak", wl)   # (your weak endings, if any)
	var lamps := Control.new(); lamps.custom_minimum_size = Vector2(600, 70); lamps.draw.connect(_draw_lamps.bind(lamps)); v.add_child(lamps); _animated(lamps)
	for b in [["AGAIN", _start], ["BACK TO THE MENU", func(): get_tree().change_scene_to_file("res://gui/menu.tscn")]]:
		var eb := _button(b[0], 24, Vector2(360, 74)); eb.pressed.connect(b[1]); v.add_child(eb)
	e.visible = false
	return e


# ---------------------------------------------------------------- the game

func _start() -> void:
	order = Progress.pick(ROUNDS, PER_RUN, func(r): return [r.key])   # (weak endings more often)
	clean = []
	for i in order.size(): clean.append(randf() < CLEAN_CHANCE and clean.count(true) < CLEAN_MAX)
	n = 0; smooth = 0; results = []; suspicion = 0; end_box.visible = false; play_box.visible = true
	if briefed: _round(); return
	brief.visible = true; live = false; step = ""; next_btn.visible = false; patch_btn.visible = true; patch_btn.disabled = true; timer_l.text = "%04.1f" % TIME   # first time: how to play, then START


func _round() -> void:   # they ask; Eric's answer is on the monitor, with a slip in it
	var r: Dictionary = order[n]
	round_l.text = "TAPE %d / %d" % [n + 1, order.size()]
	who_l.text = "> INCOMING · " + r.who
	q_l.text = r.q
	q_en.text = "(%s)" % r.q_en
	you_l.text = "> OUTGOING · ERIC   means: \"%s\"" % r.mean
	for x in line_box.get_children(): line_box.remove_child(x); x.queue_free()
	for x in opt_box.get_children(): opt_box.remove_child(x); x.queue_free()
	cur_line = r.line.duplicate()
	if clean[n]: cur_line[r.bad] = r.opts[0]   # a clean tape: he got it right
	for i in cur_line.size():
		var b := Button.new(); b.text = cur_line[i]; b.add_theme_font_size_override("font_size", 40); b.flat = true; b.custom_minimum_size = Vector2(0, 64)
		for st in ["normal", "hover", "pressed", "focus", "disabled"]: b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		_paint(b, AMBER_TXT)
		b.pressed.connect(_tap.bind(i, b)); b.draw.connect(_underline.bind(b)); line_box.add_child(b)
	_fit_line()
	anomaly.visible = false
	slots_hint.visible = true
	note.text = "Careful: tap a word that's fine and they notice."; note.add_theme_color_override("font_color", Color(0.62, 0.58, 0.52))
	patch_btn.visible = true; patch_btn.disabled = true; next_btn.visible = false; noslip_btn.visible = true
	picking = false; chosen = ""; t = TIME; live = true; hold = true
	waves.eric = PackedFloat32Array(); was_row.visible = false
	_tune_to(88.5 + fmod(ROUNDS.find(r) * 2.37 + 1.3, 19.0))
	_say(r.q_clip)


func _fit_line() -> void:   # the biggest size at which the whole line fits on the monitor
	var f := get_theme_default_font(); var words: Array = cur_line
	var size := 40
	while size > 22:
		var w := 14.0 * (words.size() - 1)
		for s in words: w += f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 8.0
		if w <= 610.0: break
		size -= 2
	for b in line_box.get_children(): b.add_theme_font_size_override("font_size", size)


func _paint(b: Button, col: Color) -> void:   # the same colour whatever the button's doing: no flicker
	for s in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(s, col)


func _underline(b: Button) -> void:
	var f := b.get_theme_font("font"); var w := f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
	var x := (b.size.x - w) / 2.0
	b.draw_line(Vector2(x, b.size.y - 8), Vector2(x + w, b.size.y - 8), Color(1.0, 0.75, 0.4, 0.5), 2.0)


func _tap(i: int, b: Button) -> void:   # the slip: flag it, load the cartridges · a word that was fine: they notice
	if not live or picking: return
	var r: Dictionary = order[n]
	if clean[n]:
		_paint(b, RED)
		_end_round(false, "%s was fine, and so was the whole line: nothing to fix. Fiddling with a clean line got you noticed." % b.text); return
	if i != r.bad:
		_paint(b, RED)
		_end_round(false, "%s was fine: the slip was %s. They noticed." % [b.text, r.line[r.bad]]); return
	picking = true
	_paint(b, Color(1.0, 0.42, 0.36))
	var box := StyleBoxFlat.new(); box.bg_color = Color(1, 0.29, 0.24, 0.08); box.border_color = RED; box.set_border_width_all(2); box.shadow_color = Color(1, 0.29, 0.24, 0.4); box.shadow_size = 10
	for st in ["normal", "hover", "pressed", "focus", "disabled"]: b.add_theme_stylebox_override(st, box)
	anomaly.text = "ANOMALY · " + {"casual": "TOO CASUAL", "tense": "WRONG TIME", "respect": "RESPECT", "mood": "WANTS / HAS TO"}.get(_kind(r), "WRONG ENDING")
	anomaly.position = Vector2(b.position.x, 0); anomaly.visible = true
	anomaly.pivot_offset = anomaly.size / 2; anomaly.scale = Vector2(1.5, 1.5)
	create_tween().tween_property(anomaly, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_load_cartridges(r); noslip_btn.visible = false
	note.text = "Slip found. Load the cartridge that fixes it, then PATCH IN."; note.add_theme_color_override("font_color", AMBER_TXT)




func _no_slip() -> void:   # nothing wrong with this one: let it through
	if not live or picking: return
	var r: Dictionary = order[n]
	_end_round(clean[n], "" if clean[n] else "There was a slip: %s went out just as he said it. They noticed." % r.line[r.bad])


func _kind(r: Dictionary) -> String:   # what's wrong with the slip (for the flag), set by hand for each round
	return r.get("kind", "")


func _load_cartridges(r: Dictionary) -> void:   # they slide in one after another
	slots_hint.visible = false
	var opts: Array = r.opts.duplicate(); opts.shuffle()
	var tags := ["A", "B", "C"]
	for i in opts.size():
		var o: String = opts[i]
		var b := Button.new(); b.text = "   " + o; b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.custom_minimum_size = Vector2(234, 96)
		b.add_theme_font_size_override("font_size", 26)
		b.add_theme_stylebox_override("normal", _box(Color(0.12, 0.137, 0.153), Color(0.23, 0.255, 0.28), 8, 2))
		b.add_theme_stylebox_override("hover", _box(Color(0.12, 0.137, 0.153), Color(0.23, 0.255, 0.28), 8, 2))
		b.add_theme_stylebox_override("focus", _box(Color(0.12, 0.137, 0.153), Color(0.23, 0.255, 0.28), 8, 2))
		b.add_theme_stylebox_override("pressed", _box(Color(0.2, 0.15, 0.08), AMBER, 8, 3))
		_paint(b, Color(0.92, 0.97, 0.96))
		b.toggle_mode = true; b.set_meta("opt", o)
		b.pressed.connect(_choose.bind(o, b))
		var tag := _label("CART %s" % tags[i], 11, GREY, true); tag.position = Vector2(172, 72); b.add_child(tag)
		var grip := ColorRect.new(); grip.color = Color(0.23, 0.255, 0.28); grip.position = Vector2(10, 18); grip.size = Vector2(6, 60); b.add_child(grip)
		opt_box.add_child(b)
		b.modulate.a = 0.0
		var tw := b.create_tween(); tw.tween_interval(0.08 * i); tw.tween_property(b, "modulate:a", 1.0, 0.15)
		var slide := b.create_tween(); slide.tween_interval(0.08 * i); slide.tween_method(func(x): b.position.x = x, 260.0, 0.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _choose(o: String, b: Button) -> void:   # load one cartridge (the others pop back out)
	if not live: return
	chosen = o
	for x in opt_box.get_children(): (x as Button).button_pressed = x == b
	patch_btn.disabled = false


func _patch() -> void:   # the big red button: the fix goes out on the line
	if not live or chosen == "": return
	var tw := create_tween(); tw.tween_property(patch_btn, "position:y", 440.0, 0.06); tw.tween_property(patch_btn, "position:y", 436.0, 0.1)
	_end_round(chosen == order[n].opts[0], "")


func _end_round(ok: bool, why_lost: String) -> void:
	live = false
	results.append(ok)
	Progress.note(order[n].key, ok)
	if not ok: suspicion += 1
	noslip_btn.visible = false
	var r: Dictionary = order[n]
	for x in opt_box.get_children():   # the one you loaded stays lit: green if it was right, red if not
		var cb := x as Button; cb.disabled = true
		if cb.get_meta("opt") == chosen: cb.add_theme_stylebox_override("disabled", _box(Color(0.2, 0.15, 0.08), GREEN if ok else RED, 8, 3))
	for x in line_box.get_children(): (x as Button).disabled = true
	var bad: Button = line_box.get_child(r.bad)
	if clean[n]:   # nothing to patch: say so, and hear it as it went
		if ok: note.text = "CLEAN. Nothing wrong with it: good call."; note.add_theme_color_override("font_color", GREEN)
		else:
			note.text = why_lost; note.add_theme_color_override("font_color", Color(1, 0.75, 0.5))
			shake = 0.35; flash.color.a = 0.35; create_tween().tween_property(flash, "color:a", 0.0, 0.5)
		_after_tape()
		was_row.visible = false
		_say(r.fix); return
	_glitch(bad, r.opts[0], GREEN if ok else Color(1, 0.75, 0.4))
	if ok:
		smooth += 1
		note.text = "CLEAN.  " + r.why; note.add_theme_color_override("font_color", GREEN)
	else:
		note.text = ("COMPROMISED. They noticed.  " if why_lost == "" else why_lost + "  ") + r.why; note.add_theme_color_override("font_color", Color(1, 0.75, 0.5))
		shake = 0.35; flash.color.a = 0.35; create_tween().tween_property(flash, "color:a", 0.0, 0.5)
	_after_tape()
	var was := []   # what he actually said, the slip in red, to compare with the fixed line above
	for i in r.line.size(): was.append("[color=#ff6a5c][u]%s[/u][/color]" % r.line[i] if i == r.bad else r.line[i])
	was_l.text = "[color=#8a7a62]WAS:[/color]  [color=#d9c7a8]%s[/color]" % " ".join(was); was_row.visible = true
	_say(r.fix)   # and you hear how it should have gone


func _after_tape() -> void:   # the buttons for what's next; the cover might be blown
	anomaly.visible = false
	patch_btn.visible = false; next_btn.visible = true
	var blown := suspicion >= COVER
	if blown: note.text += "  COVER BLOWN."
	next_btn.text = "DEBRIEF  ▸" if blown or n >= order.size() - 1 else "NEXT TAPE  ▸"


func _glitch(b: Button, final: String, col: Color) -> void:   # the word scrambles, then settles on the fix
	var chars := "ㄱㄴㄷㄹㅁㅂㅅㅇㅈㅊㅋㅌㅍㅎ#%&@"
	var tw := b.create_tween()   # (tied to the word: it stops if the word goes)
	for i in 6:
		tw.tween_callback(func():
			var s := ""
			for c in final.length(): s += chars[randi() % chars.length()]
			b.text = s; _paint(b, RED if i % 2 == 0 else AMBER))
		tw.tween_interval(0.05)
	tw.tween_callback(func(): b.text = final; _paint(b, col); b.queue_redraw())


func _next() -> void:
	n += 1
	if n < order.size() and suspicion < COVER: _round(); return
	play_box.visible = false; end_box.visible = true
	if suspicion >= COVER: end_l.text = "COVER BLOWN on tape %d.\n%d of %d tapes clean before they made him." % [n, smooth, n]
	else: end_l.text = "%d of %d tapes clean.\n%s" % [smooth, order.size(), "Nobody suspected a thing." if smooth == order.size() else ("Not bad, agent." if smooth >= order.size() - 2 else "A few people are looking at you funny.")]
	(end_box.get_meta("weak") as Label).text = Progress.weak_line()


func _say(clip: String) -> void:
	said.append(clip)
	if not clips.has(clip): clips[clip] = load("res://voice/%s.mp3" % clip)
	voice.stream = clips[clip]; voice.play()
	speaking = "them" if clip == order[n].q_clip else "eric"   # the strip under that person's line records them
	var w := PackedFloat32Array(); w.resize(COLS); w.fill(-1.0); waves[speaking] = w; wave_at = -1


func _listen(dt: float) -> void:   # measure the voice and record it into the strip of whoever's speaking
	var lv := 0.0
	if voice.playing and analyzer:
		var m := analyzer.get_magnitude_for_frequency_range(80.0, 6000.0, AudioEffectSpectrumAnalyzerInstance.MAGNITUDE_MAX)
		lv = clampf((linear_to_db(maxf(m.x, m.y)) + 60.0) / 60.0, 0.0, 1.0)
	level = lerpf(level, lv, 1.0 - exp(-30.0 * dt))
	if not voice.playing or speaking == "" or voice.stream == null: return
	var len := voice.stream.get_length()
	if len <= 0.0: return
	var at := clampi(int(voice.get_playback_position() / len * COLS), 0, COLS - 1)
	var w: PackedFloat32Array = waves[speaking]
	for i in range(maxi(wave_at + 1, 0), at + 1): w[i] = maxf(w[i], lv)   # (fills any columns a slow frame skipped)
	w[at] = maxf(w[at], lv); waves[speaking] = w; wave_at = at


func _banner() -> void:   # the step you're on, in big letters; it pops when it changes
	var s := ""; var col := AMBER
	if brief.visible: s = "READ THE BRIEFING"
	elif end_box.visible: s = "DEBRIEF"
	elif not live:
		var ok: bool = results.size() > 0 and results.back()
		s = "CLEAN  ·  tap NEXT TAPE  →" if ok else "COMPROMISED  ·  tap NEXT TAPE  →"; col = GREEN if ok else RED
	elif chosen != "": s = "3   Press PATCH IN  →"
	elif picking: s = "2   Pick the right fix  →"
	elif hold: s = "LISTEN..."
	else: s = "1   Tap the wrong word, or NO SLIP"
	if s == step: return
	step = s; banner.text = s; banner_sb.bg_color = col; banner_sb.border_color = col; banner_sb.shadow_color = Color(col.r, col.g, col.b, 0.5)
	banner.scale = Vector2(1.06, 1.06); banner.create_tween().tween_property(banner, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(dt: float) -> void:
	clock += dt
	var talking := voice.playing
	reel_a += dt * (7.0 if talking else (1.6 if live else 0.3))
	_listen(dt)
	vu = lerpf(vu, level, 1.0 - exp(-14.0 * dt))   # the needle follows the real voice
	_banner()
	rec_l.modulate.a = 1.0 if fmod(clock, 1.0) < 0.6 else 0.25
	leds[0].modulate.a = 1.0 if fmod(clock, 1.0) < 0.6 else 0.3
	if live and hold and not voice.playing: hold = false   # they've finished asking: the clock starts
	if live and not hold:
		t -= dt
	if live:
		timer_l.text = "%04.1f" % maxf(t, 0.0)
		var hurry := t < 4.0
		timer_l.scale = Vector2.ONE * (1.0 + (0.06 * absf(sin(clock * 8.0)) if hurry else 0.0))
		if t <= 0.0: _end_round(false, "Too slow: they noticed.")
	tc_l.text = "LINE 03 · 42F PENTHOUSE · SEOUL          IN 00:%02d:%05.2f" % [int(clock / 60.0) % 60, fmod(clock, 60.0)]
	if shake > 0.0:
		shake -= dt
		stage.position = Vector2(randf_range(-6, 6), randf_range(-4, 4)) * (shake / 0.35) + Vector2(get_viewport_rect().size.x / 2 - W / 2, get_viewport_rect().size.y / 2 - H / 2)
	elif stage.position != Vector2(get_viewport_rect().size.x / 2 - W / 2, get_viewport_rect().size.y / 2 - H / 2):
		stage.position = Vector2(get_viewport_rect().size.x / 2 - W / 2, get_viewport_rect().size.y / 2 - H / 2)
	for c in anim: c.queue_redraw()


# ---------------------------------------------------------------- drawing the gear

func _draw_van(c: Control) -> void:   # acoustic foam walls, warm light from above
	var s := c.size
	c.draw_rect(Rect2(Vector2.ZERO, s), Color(0.047, 0.055, 0.063))
	var k := 34.0
	for y in range(0, int(s.y / k) + 1):
		for x in range(0, int(s.x / k) + 1):
			var o := Vector2(x * k, y * k)
			c.draw_colored_polygon(PackedVector2Array([o, o + Vector2(k, 0), o + Vector2(k / 2, k / 2)]), Color(1, 1, 1, 0.03))
			c.draw_colored_polygon(PackedVector2Array([o + Vector2(0, k), o + Vector2(k, k), o + Vector2(k / 2, k / 2)]), Color(0, 0, 0, 0.35))
			c.draw_colored_polygon(PackedVector2Array([o, o + Vector2(0, k), o + Vector2(k / 2, k / 2)]), Color(0, 0, 0, 0.18))
	for i in 10:
		c.draw_circle(Vector2(s.x / 2, -40), 600.0 - i * 50.0, Color(1.0, 0.66, 0.3, 0.012))
	c.draw_arc(Vector2(s.x / 2 - 470, s.y + 10), 80, 0, TAU, 40, Color(0.43, 0.27, 0.12, 0.18), 10)   # a coffee ring on the bench


func _draw_steel(c: Control) -> void:   # the cover plate
	_metal(c, Rect2(Vector2(1, 1), c.size - Vector2(2, 2)), Color(0.13, 0.145, 0.16), true)


func _draw_window(c: Control) -> void:   # a slit onto the city at night, lights twinkling
	var s := c.size
	c.draw_rect(Rect2(Vector2.ZERO, s), Color(0.02, 0.027, 0.04))
	var lights := [[30, 14, 7, Color(1, 0.7, 0.28)], [90, 24, 5, Color(1, 0.42, 0.36)], [160, 12, 9, Color(1, 0.82, 0.48)], [250, 20, 4, Color(0.62, 0.76, 1)],
		[320, 10, 11, Color(1, 0.7, 0.28)], [420, 22, 6, Color(1, 0.42, 0.36)], [500, 14, 8, Color(1, 0.89, 0.66)], [570, 26, 5, Color(0.62, 0.76, 1)]]
	for i in lights.size():
		var l: Array = lights[i]
		var a := 0.45 + 0.35 * sin(clock * (0.7 + i * 0.13) + i)
		for r in 4: c.draw_circle(Vector2(l[0], l[1]), l[2] * (1.0 + r * 0.6), Color(l[3].r, l[3].g, l[3].b, a * (0.5 - r * 0.11)))
	for x in range(102, int(s.x), 106): c.draw_rect(Rect2(x, 0, 4, s.y), Color(0.13, 0.15, 0.16))
	c.draw_rect(Rect2(Vector2.ZERO, s), Color(0.13, 0.15, 0.16), false, 4.0)


func _draw_rack(c: Control) -> void:   # three boxes of blinking level lights
	for i in 3:
		var o := Vector2(i * 54, 0)
		_metal(c, Rect2(o, Vector2(50, 40)), Color(0.11, 0.12, 0.135))
		for j in 6:
			var on := sin(clock * (3.0 + i) + j * 0.9) > (0.2 if i != 1 else -0.3)
			c.draw_rect(Rect2(o + Vector2(6 + j * 7, 10), Vector2(4, 6)), (RED if i == 0 else AMBER) if on else Color(0.03, 0.035, 0.04))
			c.draw_rect(Rect2(o + Vector2(6 + j * 7, 22), Vector2(4, 6)), Color(0.03, 0.035, 0.04))


func _draw_jack(c: Control) -> void:
	_metal(c, Rect2(Vector2.ZERO, c.size), Color(0.11, 0.12, 0.135))
	c.draw_circle(Vector2(30, 26), 13, Color(0.14, 0.15, 0.17)); c.draw_arc(Vector2(30, 26), 13, 0, TAU, 24, Color(0.23, 0.25, 0.28), 2)
	c.draw_circle(Vector2(56, 26), 3, RED)
	c.draw_string(mono, Vector2(66, 30), "HDPHN", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.36, 0.4, 0.43))


func _draw_grille(c: Control) -> void:   # the recorder's little speaker: punched holes
	var s := c.size
	c.draw_rect(Rect2(Vector2.ZERO, s), Color(0.06, 0.065, 0.07)); c.draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.6), false, 2.0)
	for y in range(10, int(s.y) - 4, 9):
		for x in range(10 + (4 if (y / 9) % 2 else 0), int(s.x) - 6, 9):
			c.draw_circle(Vector2(x, y), 2.4, Color(0.01, 0.01, 0.012)); c.draw_arc(Vector2(x, y), 2.4, PI * 0.1, PI * 0.9, 4, Color(1, 1, 1, 0.08), 1.0)


func _draw_reels(c: Control) -> void:   # two reels turning, tape running between them
	for i in 2:
		var ctr := Vector2(50 + i * 114, 50); var full := 30.0 if i == 0 else 20.0
		c.draw_circle(ctr, 46, Color(0.114, 0.13, 0.145)); c.draw_arc(ctr, 46, 0, TAU, 40, Color(0.23, 0.25, 0.28), 3)
		c.draw_circle(ctr, full + 6, Color(0.29, 0.15, 0.086)); c.draw_circle(ctr, 14, Color(0.145, 0.16, 0.18))
		for k in 3:
			var ang := reel_a * (1.0 if i == 0 else 1.4) + k * TAU / 3.0
			c.draw_line(ctr + Vector2.from_angle(ang) * 10, ctr + Vector2.from_angle(ang) * 40, Color(0.54, 0.58, 0.61), 4)
		c.draw_circle(ctr, 7, Color(0.54, 0.58, 0.61))
	c.draw_line(Vector2(50, 96 + 4), Vector2(164, 96 + 4), Color(0.29, 0.15, 0.086), 3)
	c.draw_line(Vector2(14, 60), Vector2(50, 100), Color(0.29, 0.15, 0.086), 2); c.draw_line(Vector2(200, 60), Vector2(164, 100), Color(0.29, 0.15, 0.086), 2)


func _draw_vu(c: Control) -> void:   # cream face, red zone, a needle that moves with the voice
	var s := c.size
	c.draw_rect(Rect2(Vector2.ZERO, s), Color(0.91, 0.87, 0.77)); c.draw_rect(Rect2(Vector2.ZERO, s), Color(0.72, 0.67, 0.55), false, 3.0)
	var ctr := Vector2(s.x / 2, s.y - 6)
	c.draw_arc(ctr, 78, deg_to_rad(-150), deg_to_rad(-30), 30, Color(0.29, 0.26, 0.2), 1.5)
	c.draw_arc(ctr, 78, deg_to_rad(-55), deg_to_rad(-30), 10, RED.darkened(0.2), 5)
	for k in 9:
		var a := deg_to_rad(-150 + k * 15)
		c.draw_line(ctr + Vector2.from_angle(a) * 72, ctr + Vector2.from_angle(a) * 82, Color(0.29, 0.26, 0.2), 1.5)
	c.draw_string(mono, Vector2(10, 16), "VU", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.29, 0.26, 0.2))
	c.draw_string(mono, Vector2(s.x - 28, 16), "+3", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, RED.darkened(0.2))
	var na := deg_to_rad(-145 + vu * 110)
	c.draw_line(ctr, ctr + Vector2.from_angle(na) * 84, Color(0.1, 0.1, 0.1), 2.5)
	c.draw_circle(ctr, 8, Color(0.16, 0.16, 0.16))


func _draw_cover(c: Control) -> void:   # suspicion: one segment per mistake; all three and the cover's blown
	c.draw_string(mono, Vector2(0, 13), "SUSPICION", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.8, 0.2, 0.17))
	c.draw_string(mono, Vector2(c.size.x - 70, 13), "%d / %d" % [suspicion, COVER], HORIZONTAL_ALIGNMENT_RIGHT, 70, 13, Color(0.8, 0.2, 0.17))
	var w := (c.size.x - 2 * 8.0) / COVER
	for i in COVER:
		var r := Rect2(i * (w + 8.0), 24, w, 44)
		var on := i < suspicion
		var a := 1.0 if not (on and i == suspicion - 1) else 0.7 + 0.3 * absf(sin(clock * 6.0))
		c.draw_rect(r, Color(RED.r, RED.g, RED.b, a) if on else Color(0.1, 0.04, 0.035))
		if on: c.draw_rect(r.grow(3), Color(RED.r, RED.g, RED.b, 0.25), false, 3.0)
		c.draw_rect(r, Color(0, 0, 0, 0.8), false, 2.0)


func _draw_knobs(c: Control) -> void:
	var names := ["GAIN", "FILTER", "SLIP"]; var turns := [0.0, 1.05, -0.7]
	for i in 3:
		var ctr := Vector2(36 + i * 72, 24); var hot := i == 2
		c.draw_circle(ctr, 20, Color(0.1, 0.11, 0.125)); c.draw_arc(ctr, 20, 0, TAU, 30, RED if hot else Color(0.23, 0.25, 0.28), 2)
		c.draw_line(ctr, ctr + Vector2.from_angle(-PI / 2 + turns[i]) * 15, Color(1, 0.54, 0.5) if hot else Color(0.81, 0.84, 0.86), 3)
		c.draw_string(mono, Vector2(ctr.x - 20, 62), names[i], HORIZONTAL_ALIGNMENT_CENTER, 40, 10, Color(0.36, 0.4, 0.43))


func _draw_crt(c: Control) -> void:   # scanlines and a faint flicker
	var s := c.size
	var fl := 0.03 + 0.01 * sin(clock * 50.0)
	for y in range(12, int(s.y) - 12, 4): c.draw_line(Vector2(12, y), Vector2(s.x - 12, y), Color(1.0, 0.75, 0.43, fl))


func _draw_wave(c: Control, who: String) -> void:   # thin bars: small when nobody's talking, tall with the voice
	var s := c.size
	var mid := s.y / 2.0
	var w: PackedFloat32Array = waves[who]
	var ok: bool = results.size() > n and results[n]
	var col := AMBER if who == "them" else (GREEN if ok else AMBER_TXT)
	var rest := Color(col.r, col.g, col.b, 0.35)
	var dx := s.x / COLS
	for i in COLS:
		var v: float = w[i] if i < w.size() else -1.0
		var h := 6.0; var cc := rest
		if v >= 0.06: h = maxf(6.0, v * (s.y - 2)); cc = col
		c.draw_rect(Rect2(i * dx, mid - h / 2.0, maxf(dx - 1.0, 1.0), h), cc)
	if voice.playing and speaking == who and wave_at >= 0:
		var x := wave_at * dx + dx
		c.draw_line(Vector2(x, 0), Vector2(x, s.y), Color(1, 0.95, 0.86, 0.9), 1.5)


func _spin_dial(e: InputEvent) -> void:
	var dx := 0.0
	if e is InputEventScreenDrag: dx = e.relative.x
	elif e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT: dx = e.relative.x
	if dx == 0.0: return
	if tune_tw: tune_tw.kill()
	tune = clampf(tune - dx * 0.02, 87.5, 108.0)


func _tune_to(f: float) -> void:   # each tape is a different line: the drum rolls round to it
	if tune_tw: tune_tw.kill()
	tune_tw = create_tween(); tune_tw.tween_property(self, "tune", f, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _draw_freq(c: Control) -> void:   # a long tuning drum behind glass: the numbers roll past a needle that stays put
	var s := c.size
	_metal(c, Rect2(Vector2.ZERO, s), Color(0.12, 0.13, 0.145))
	var win := Rect2(96, 7, s.x - 210, s.y - 14)
	var cx := win.get_center().x; var R := win.size.x / 2.0
	c.draw_rect(win, Color(0.86, 0.82, 0.7))
	var ppm := 64.0   # pixels per MHz on the drum's surface
	var lo := tune - R / ppm * 1.6; var hi := tune + R / ppm * 1.6
	var f := floorf(lo * 10.0) / 10.0
	while f <= hi:
		var d := (f - tune) * ppm
		if absf(d) < R * 1.5:
			var x := cx + R * sin(clampf(d / R, -PI / 2, PI / 2))   # wrapped round a cylinder: squashed toward the edges
			var tenth := int(round(f * 10.0))
			var big := tenth % 10 == 0; var mid := tenth % 5 == 0
			var h := 14.0 if big else (9.0 if mid else 5.0)
			c.draw_line(Vector2(x, win.position.y + 2), Vector2(x, win.position.y + 2 + h), Color(0.18, 0.15, 0.1), 1.6 if big else 1.0)
			if big and absf(d) < R * 0.9: c.draw_string(mono, Vector2(x - 14, win.end.y - 5), str(tenth / 10), HORIZONTAL_ALIGNMENT_CENTER, 28, 13, Color(0.16, 0.13, 0.09))
		f += 0.1
	var steps := 14   # shading: the drum turns away from you at both ends
	for k in steps:
		var a0 := float(k) / steps; var a1 := float(k + 1) / steps
		var dark0 := pow(1.0 - a0, 2.2) * 0.85; var dark1 := pow(1.0 - a1, 2.2) * 0.85
		for side in [-1.0, 1.0]:
			var x0: float = cx + side * R * (1.0 - a0); var x1: float = cx + side * R * (1.0 - a1)
			c.draw_polygon(PackedVector2Array([Vector2(x0, win.position.y), Vector2(x1, win.position.y), Vector2(x1, win.end.y), Vector2(x0, win.end.y)]),
				PackedColorArray([Color(0, 0, 0, dark0), Color(0, 0, 0, dark1), Color(0, 0, 0, dark1), Color(0, 0, 0, dark0)]))
	c.draw_rect(Rect2(win.position, Vector2(win.size.x, win.size.y * 0.35)), Color(1, 1, 1, 0.07))   # glass glare
	c.draw_line(Vector2(cx, win.position.y - 3), Vector2(cx, win.end.y + 3), RED, 2.0)   # the needle stays put
	c.draw_colored_polygon(PackedVector2Array([Vector2(cx - 6, win.position.y - 4), Vector2(cx + 6, win.position.y - 4), Vector2(cx, win.position.y + 4)]), RED)
	c.draw_rect(win, Color(0.02, 0.02, 0.02), false, 2.0)
	c.draw_string(mono, Vector2(14, 22), "FM TUNE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.5, 0.54, 0.57))
	c.draw_string(mono, Vector2(14, 38), "◂ drag ▸", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.36, 0.4, 0.43))
	var rd := Rect2(win.end.x + 12, 9, 96, s.y - 18)   # the readout
	c.draw_rect(rd, Color(0.04, 0.03, 0.015)); c.draw_rect(rd, Color(0, 0, 0), false, 2.0)
	c.draw_string(mono, Vector2(rd.position.x + 8, rd.end.y - 9), "%5.1f" % tune, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, AMBER)
	c.draw_string(mono, Vector2(rd.end.x - 30, rd.position.y + 12), "MHz", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, AMBER_DIM)


func _draw_focus(c: Control) -> void:   # a pulsing frame round whatever you use next
	var target: Control = null
	if brief.visible or end_box.visible: return
	if live and not hold and not picking: target = line_box
	elif live and picking and chosen == "": target = opt_box
	elif live and chosen != "": target = patch_btn
	elif not live and next_btn.visible: target = next_btn
	if target == null or not target.is_visible_in_tree(): return
	var inv := stage.get_global_transform().affine_inverse()
	var r := Rect2(inv * target.global_position, target.size).grow(8)
	if target == line_box: r.size.x = maxf(r.size.x, 120)
	var a := 0.45 + 0.45 * absf(sin(clock * 4.0))
	var col: Color = (GREEN if results.size() and results.back() else RED) if not live else AMBER
	for k in 3: c.draw_rect(r.grow(k * 3), Color(col.r, col.g, col.b, a * (0.35 - k * 0.1)), false, 3.0)
	c.draw_rect(r, Color(col.r, col.g, col.b, a), false, 2.5)


func _draw_slots(c: Control) -> void:   # three empty bays until the slip is found
	for i in 3:
		var r := Rect2(4, 4 + i * 110, 234, 96)
		c.draw_rect(r, Color(0.05, 0.055, 0.06)); c.draw_rect(r, Color(0.16, 0.18, 0.2), false, 2.0)
		for k in 4: c.draw_line(Vector2(20, r.position.y + 20 + k * 18), Vector2(220, r.position.y + 20 + k * 18), Color(0.1, 0.11, 0.12), 2)


func _draw_lamps(c: Control) -> void:   # one lamp per tape: green clean, red compromised
	for i in results.size():
		var ctr := Vector2(30 + i * 72, 26); var col: Color = GREEN if results[i] else RED
		for r in 3: c.draw_circle(ctr, 14.0 + r * 6.0, Color(col.r, col.g, col.b, 0.12 - r * 0.03))
		c.draw_circle(ctr, 12, col)
		c.draw_string(mono, Vector2(ctr.x - 20, 62), "TAPE %d" % (i + 1), HORIZONTAL_ALIGNMENT_CENTER, 40, 10, AMBER_DIM)


func _draw_arm(c: Control) -> void:   # the ARM switch flips when a cartridge is loaded
	var armed := chosen != "" and live
	c.draw_string(mono, Vector2(0, 20), "ARM ▸", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.36, 0.4, 0.43))
	var r := Rect2(c.size.x - 50, 4, 46, 22)
	c.draw_rect(r, RED.darkened(0.3) if armed else Color(0.03, 0.035, 0.04)); c.draw_rect(r, Color(0, 0, 0, 0.8), false, 1.5)
	c.draw_circle(Vector2(r.end.x - 11 if armed else r.position.x + 11, r.get_center().y), 8, Color(0.91, 0.93, 0.95))
	c.draw_string(mono, Vector2(60, 20), "ARMED" if armed else "SAFE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, RED if armed else Color(0.29, 0.33, 0.36))


# ---------------------------------------------------------------- tester (godot res://minigames/slip/slip.tscn -- --sliptest)

var _fails := 0
func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: _fails += 1


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://").path_join("../build/spy"); DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(nm + ".png"))


func _cart(text: String) -> Button:
	for b in opt_box.get_children():
		if b.get_meta("opt") == text: return b
	return null


func _run_test() -> void:
	AudioServer.set_bus_volume_db(0, -80.0)   # (silent, but the voice still runs through the meter)
	Progress.use("user://endings_test.json")
	get_window().position = Vector2i(-3000, 60)
	await get_tree().process_frame
	print("== slip")
	await get_tree().process_frame
	_check(brief.visible and not live and banner.text == "READ THE BRIEFING" and line_box.get_child_count() == 0, "first: a briefing says how to play (three steps), nothing runs until START")
	await _shot("slip_brief")
	start_btn.pressed.emit(); await get_tree().process_frame; await get_tree().process_frame
	_check(not brief.visible and live and hold and banner.text == "LISTEN...", "START: the first tape; the clock waits while they ask")
	var all_clips := true
	for r in ROUNDS:
		if not ResourceLoader.exists("res://voice/%s.mp3" % r.q_clip) or not ResourceLoader.exists("res://voice/%s.mp3" % r.fix): all_clips = false
		if r.opts[0] == r.line[r.bad] or not (r.line[r.bad] in r.opts) or r.opts.size() != 3: all_clips = false
		if r.q_en == "" or r.mean == "": all_clips = false
	_check(all_clips and q_en.text != "" and you_l.text.contains(order[0].mean), "every round: what they asked and what Eric means in English, both voiced, the slip among three choices but never the answer")
	var not_last := ROUNDS.filter(func(r): return r.bad != r.line.size() - 1).size()
	var formal := ROUNDS.filter(func(r): return r.opts[0].ends_with("니다.")).size()
	var formal_wrong := ROUNDS.filter(func(r): return r.opts.slice(1).any(func(o): return o.ends_with("니다."))).size()
	_check(ROUNDS.all(func(r): return r.get("kind", "") in ["casual", "tense", "respect", "mood"]), "every round says what kind of slip it is (casual, wrong time, wants/has to, or respect)")
	_check(ROUNDS.filter(func(r): return r.kind in ["tense", "mood"]).size() >= 6 and ROUNDS.filter(func(r): return r.kind in ["casual", "respect"]).size() >= 6, "a mix: time endings and politeness, six or more of each")
	_check(not_last >= 4 and formal <= ROUNDS.size() / 2 and formal_wrong >= 2, "no shortcuts: the slip is often not the last word (%d of %d), the fix is formal only sometimes (%d), some wrong choices are formal too (%d)" % [not_last, ROUNDS.size(), formal, formal_wrong])
	var runs_ok := true
	for k in 200:
		_start()
		if order.size() != PER_RUN or clean.count(true) > CLEAN_MAX: runs_ok = false
	_check(runs_ok, "every run: %d tapes from the pool of %d, never more than %d clean" % [PER_RUN, ROUNDS.size(), CLEAN_MAX])
	_start(); clean.fill(false); _round(); await get_tree().process_frame
	_check(play_box.visible and live and said.back() == order[0].q_clip and line_box.get_child_count() == order[0].line.size() and opt_box.get_child_count() == 0 and not anomaly.visible and patch_btn.disabled, "a tape: they ask (you hear it), Eric's line on the monitor, no cartridges and no flag yet, PATCH IN locked")
	var a0 := reel_a
	await get_tree().create_timer(0.4).timeout
	var drawn := Array(waves.them).filter(func(x): return x >= 0.0).size()
	_check(reel_a > a0 and voice.playing and speaking == "them" and drawn > 10 and drawn < COLS and waves.eric.is_empty(), "while they ask: reels turn, and the strip under their line records as they speak (%d of %d lines so far)" % [drawn, COLS])
	var waited := 0
	while voice.playing and waited < 60: await get_tree().create_timer(0.1).timeout; waited += 1   # let them finish asking
	var got := Array(waves.them).filter(func(x): return x >= 0.0)
	_check(got.max() - got.min() > 0.3, "the strip follows the real voice: loud and quiet parts (%.2f to %.2f), not made-up bars" % [got.min(), got.max()])
	await _shot("slip_listen")
	hold = false; var t0 := t
	await get_tree().create_timer(0.2).timeout
	_check(t < t0 and banner.text.begins_with("1"), "once they've finished: the clock runs, and the banner says step 1")
	var widest := 0.0
	for r0 in ROUNDS:
		n = ROUNDS.find(r0); order = ROUNDS.duplicate(); clean.resize(order.size()); clean.fill(false); _round()
		await get_tree().process_frame; await get_tree().process_frame
		widest = maxf(widest, line_box.get_combined_minimum_size().x)
	_check(widest <= 620.0, "every line fits on the monitor (widest %.0f of 620 px)" % widest)
	var worst := 0.0; var room := 0.0
	for r0 in ROUNDS:   # the longest ending: a fine word tapped, then the explanation, with WAS showing
		n = ROUNDS.find(r0); order = ROUNDS.duplicate(); clean.resize(order.size()); clean.fill(false); _round()
		var fine0: int = (r0.bad + 1) % r0.line.size()
		_end_round(false, "%s was fine: the slip was %s. They noticed." % [r0.line[fine0], r0.line[r0.bad]])
		await get_tree().process_frame; await get_tree().process_frame
		var crt: Control = note.get_parent().get_parent()
		worst = maxf(worst, note.get_global_rect().end.y); room = crt.get_global_rect().end.y - 12.0
	_check(worst <= room, "the longest explanation still fits on the monitor (bottom %.0f, room to %.0f)" % [worst, room])
	voice.stop()
	_start(); clean.fill(false); suspicion = 0; _round(); await get_tree().process_frame
	await _shot("slip_round")
	var fine: int = (order[0].bad + 1) % order[0].line.size()
	line_box.get_child(fine).pressed.emit(); await get_tree().process_frame
	_check(not live and smooth == 0 and note.text.contains("was fine") and next_btn.visible and shake > 0.0 and suspicion == 1, "tap a word that's fine: they notice, suspicion goes up, the van shakes")
	_start(); clean.fill(false); _round(); await get_tree().process_frame
	noslip_btn.pressed.emit(); await get_tree().process_frame
	_check(not live and suspicion == 1 and note.text.begins_with("There was a slip"), "NO SLIP when there was one: it goes out, suspicion goes up")
	_start(); clean.fill(false); clean[0] = true; _round(); await get_tree().process_frame
	_check((line_box.get_child(order[0].bad) as Button).text == order[0].opts[0] and noslip_btn.visible, "a clean tape: Eric got it right (the right ending is on the monitor)")
	await _shot("slip_clean")
	noslip_btn.pressed.emit(); await get_tree().process_frame
	_check(not live and results.back() and suspicion == 0 and note.text.begins_with("CLEAN") and said.back() == order[0].fix, "NO SLIP on a clean tape: clean, no suspicion")
	_start(); clean.fill(false); clean[0] = true; _round(); await get_tree().process_frame
	line_box.get_child(0).pressed.emit(); await get_tree().process_frame
	_check(not live and suspicion == 1 and note.text.contains("nothing to fix"), "tapping a word on a clean tape: they notice")
	_start(); clean.fill(false); _round(); await get_tree().process_frame
	line_box.get_child(order[0].bad).pressed.emit()
	await get_tree().create_timer(0.5).timeout
	_check(picking and anomaly.visible and opt_box.get_child_count() == 3 and opt_box.get_children().all(func(b): return b.modulate.a > 0.95 and absf(b.position.x) < 1.0), "tap the slip: it's flagged ANOMALY, and three cartridges slide in")
	_check(patch_btn.disabled and banner.text.begins_with("2"), "PATCH IN stays locked until a cartridge is loaded; the banner says step 2")
	await _shot("slip_pick")
	_cart(order[0].opts[0]).pressed.emit(); await get_tree().process_frame; await get_tree().process_frame
	_check(not patch_btn.disabled and chosen == order[0].opts[0] and banner.text.begins_with("3"), "load a cartridge: the switch arms, PATCH IN unlocks, the banner says step 3")
	patch_btn.pressed.emit()
	await get_tree().create_timer(0.6).timeout
	var fixed: Button = line_box.get_child(order[0].bad)
	_check(speaking == "eric" and banner.text.begins_with("CLEAN"), "Eric's right line plays, recorded in the strip under his line")
	_check(was_row.visible and was_l.get_parsed_text().contains(order[0].line[order[0].bad]) and not was_row.get_parent().get_children().filter(func(x): return x == was_row).is_empty(), "after the tape: WAS shows what he actually said (the slip in red) to compare with the fixed line")
	var all_said := ROUNDS.all(func(r): return ResourceLoader.exists("res://voice/slip/said_%s.mp3" % r.k))
	_check(all_said, "every line is recorded as Eric said it (slip and all), for his ▶")
	_check(smooth == 1 and not live and next_btn.visible and said.back() == order[0].fix and fixed.text == order[0].opts[0] and note.text.begins_with("CLEAN"), "patch in the right one: the word glitches into the fix, CLEAN, and Eric says it properly")
	var col := fixed.get_theme_color("font_color")
	_check(fixed.get_theme_color("font_hover_color") == col and fixed.get_theme_color("font_disabled_color") == col and fixed.disabled, "the fixed word stays put whatever your finger does (no flicker)")
	await _shot("slip_right")
	next_btn.pressed.emit(); await get_tree().process_frame
	line_box.get_child(order[1].bad).pressed.emit(); await get_tree().process_frame
	var wrong: Button = opt_box.get_children().filter(func(b): return b.get_meta("opt") != order[1].opts[0])[0]
	wrong.pressed.emit(); patch_btn.pressed.emit(); await get_tree().process_frame
	_check(smooth == 1 and note.text.begins_with("COMPROMISED") and note.text.contains(order[1].why) and suspicion == 1, "patch in the wrong one: compromised, and why; suspicion 1")
	await _shot("slip_wrong")
	next_btn.pressed.emit(); await get_tree().process_frame
	hold = false; t = 0.01; await get_tree().process_frame; await get_tree().process_frame
	_check(not live and note.text.begins_with("Too slow") and suspicion == 2, "out of time: too slow, they noticed; suspicion 2")
	await _shot("slip_wrong")
	for i in order.size() - 3:
		next_btn.pressed.emit(); await get_tree().process_frame
		_end_round(true, "")
	next_btn.pressed.emit(); await get_tree().process_frame
	_check(end_box.visible and not play_box.visible and end_l.text.begins_with("%d of 8 tapes clean" % smooth), "after eight: the debrief on the monitor (%s)" % end_l.text.split("\n")[0])
	await _shot("slip_end")
	_start(); clean.fill(false); _round(); await get_tree().process_frame
	for k in COVER:
		_end_round(false, "Too slow: they noticed.")
		if k < COVER - 1: next_btn.pressed.emit(); await get_tree().process_frame
	_check(next_btn.text.begins_with("DEBRIEF") and note.text.contains("COVER BLOWN"), "three mistakes: the cover's blown")
	next_btn.pressed.emit(); await get_tree().process_frame
	_check(end_box.visible and end_l.text.begins_with("COVER BLOWN on tape 3"), "and the run ends early (%s)" % end_l.text.split("\n")[0])
	await _shot("slip_blown")
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)
