extends Control
## Endings game 1: Fix the slip (실수 고치기), as a wiretap console in a surveillance van. Someone asks Eric a question; his
## answer is on the monitor with one wrong ending in it. Find the slip (tap it: the console flags it ANOMALY), load the
## cartridge with the right ending, and PATCH IN before they notice. Tap a word that was fine, or run out of time, and
## they notice. The reels turn, the needle moves with the voice, a playhead sweeps the waveform: it's a machine, working.

const TIME := 12.0                 # before anyone notices
const ROUNDS := [
	{"k": "name", "who": "도어맨 · the doorman", "q": "성함이 어떻게 되세요?", "q_clip": "gala/doorman_q_name_0", "q_en": "May I ask your name?",
		"mean": "I'm Eric Shin. CEO Kim, the host, invited me.", "line": ["에릭", "신이야.", "김", "대표님이", "초대하셨어요."], "bad": 1,
		"opts": ["신이에요.", "신이야.", "신이세요."], "why": "신이야 is casual: for friends. To the doorman, polite: 신이에요. (신이세요 puts respect, 시, on yourself: never.)", "fix": "slip/name"},
	{"k": "car", "who": "최 사장님 · the broker", "q": "가져오셨어요?", "q_clip": "gala/broker_q_brought_0", "q_en": "Did you bring it? (the money)",
		"mean": "Yes, I brought it. It's in the car.", "line": ["네,", "가져왔습니다.", "차에", "있어."], "bad": 3,
		"opts": ["있습니다.", "있어.", "있었습니다."], "why": "You started formal with the man you're buying from: keep it up. 있어 is casual. (있었습니다: it WAS in the car, but isn't any more.)", "fix": "slip/car"},
	{"k": "invited", "who": "손님 · a guest", "q": "누가 초대했어요?", "q_clip": "gala/g1_q_invited_0", "q_en": "Who invited you?",
		"mean": "CEO Kim invited me. It's my first time here today.", "line": ["김", "대표님이", "초대했어요.", "오늘", "처음", "왔어요."], "bad": 2,
		"opts": ["초대하셨어요.", "초대했어요.", "초대하셨어."], "why": "The host is above you: when she's the one doing it, add 시: 초대하셨어요. (초대하셨어 has the respect, but it's casual, to a guest you've just met.)", "fix": "slip/invited"},
	{"k": "from", "who": "김 대표님 · the host", "q": "어디에서 오셨어요?", "q_clip": "gala/host_q_from_0", "q_en": "Where are you from?",
		"mean": "I came from LA. I'm here for a week.", "line": ["LA에서", "와요.", "일주일", "있어요."], "bad": 1,
		"opts": ["왔어요.", "와요.", "오셨어요."], "why": "You already came, so past: 왔어요. 와요 sounds like you're still on your way. (오셨어요 puts respect, 시, on yourself: never.)", "fix": "slip/from"},
	{"k": "stay", "who": "손님 · a guest", "q": "한국에 얼마나 계세요?", "q_clip": "gala/g1_q_stay_0", "q_en": "How long are you in Korea?",
		"mean": "I'm here for a week.", "line": ["일주일", "계세요."], "bad": 1,
		"opts": ["있어요.", "계세요.", "있었어요."], "why": "계세요 is the respectful 'to be': for other people, never yourself. You: 있어요. (있었어요: you WERE here.)", "fix": "say/stay_polite"},
	{"k": "parents", "who": "최 사장님 · the broker", "q": "한국어 잘하세요?", "q_clip": "gala/broker_q_korean_0", "q_en": "Is your Korean good?",
		"mean": "My parents are from Busan. My Korean isn't good.", "line": ["부모님은", "부산", "분입니다.", "한국어", "잘", "못합니다."], "bad": 2,
		"opts": ["분이십니다.", "분입니다.", "분이었습니다."], "why": "You're telling the broker about your parents. They're above you, so show them respect even when they're not here: 분이십니다. (분이었습니다: they WERE from Busan?)", "fix": "slip/parents"},
	{"k": "twice", "who": "김 대표님 · the host", "q": "한국에 처음 오셨어요?", "q_clip": "gala/host_q_twice_0", "q_en": "Is this your first time in Korea?",
		"mean": "No, I've been twice.", "line": ["아니요,", "두", "번", "와요."], "bad": 3,
		"opts": ["왔어요.", "와요.", "올 거예요."], "why": "You've already been twice, so past: 왔어요. 와요 sounds like you're arriving now. (올 거예요: you're GOING to come.)", "fix": "slip/twice"},
	{"k": "job", "who": "손님 · a guest", "q": "무슨 일 하세요?", "q_clip": "gala/g1_q_job_0", "q_en": "What do you do?",
		"mean": "I'm an investor. I'm here for a week.", "line": ["저는", "투자자세요.", "일주일", "있어요."], "bad": 1,
		"opts": ["투자자예요.", "투자자세요.", "투자자였어요."], "why": "투자자세요 puts respect (시) on yourself: never. You: 투자자예요. (투자자였어요: you USED to be one.)", "fix": "slip/job"},
]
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
var ph := 0.0                      # waveform playhead, 0..1
var clock := 0.0
var bars: Array = []               # this tape's waveform
var slip_span := Vector2(0.45, 0.6)  # where the slip sits on the waveform
var fixed_wave := false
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
var rec_l: Label
var leds: Array = []
var flash: ColorRect
var play_box: Control              # the console (hidden at the end)
var end_box: Control
var end_l: Label
var mono: SystemFont


func _ready() -> void:
	test = "--sliptest" in OS.get_cmdline_user_args()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mono = SystemFont.new(); mono.font_names = PackedStringArray(["Share Tech Mono", "Consolas", "DejaVu Sans Mono", "Droid Sans Mono", "monospace", "Courier New"])
	voice = AudioStreamPlayer.new(); add_child(voice)
	var bg := Control.new(); bg.set_anchors_preset(Control.PRESET_FULL_RECT); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bg.draw.connect(_draw_van.bind(bg)); add_child(bg)
	stage = Control.new(); stage.set_anchors_preset(Control.PRESET_CENTER); stage.offset_left = -W / 2; stage.offset_right = W / 2; stage.offset_top = -H / 2; stage.offset_bottom = H / 2
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(stage)
	play_box = Control.new(); play_box.size = Vector2(W, H); play_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; stage.add_child(play_box)
	_build_top(); _build_left(); _build_center(); _build_right()
	end_box = _build_end()
	flash = ColorRect.new(); flash.color = Color(1, 0.2, 0.15, 0.0); flash.set_anchors_preset(Control.PRESET_FULL_RECT); flash.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(flash)
	var back := _button("MENU", 18, Vector2(110, 44)); back.position = Vector2(24, 14); back.pressed.connect(func(): get_tree().change_scene_to_file("res://menu.tscn")); stage.add_child(back)
	_start()
	if test: _run_test()


# ---------------------------------------------------------------- building the console

func _label(s: String, size: int, col: Color, use_mono := false) -> Label:
	var l := Label.new(); l.text = s; l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", col)
	if use_mono: l.add_theme_font_override("font", mono)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE; return l


func _box(col: Color, edge: Color, radius: int, border := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new(); s.bg_color = col; s.border_color = edge; s.set_border_width_all(border); s.set_corner_radius_all(radius); return s


func _panel(pos: Vector2, size: Vector2, parent: Control) -> Panel:   # brushed steel with a screw in each corner
	var p := Panel.new(); p.position = pos; p.size = size; p.add_theme_stylebox_override("panel", _box(Color(0.082, 0.094, 0.106), STEEL_EDGE, 10)); p.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	var t1 := _label("RECORDER · RX-7", 12, GREY, true); t1.position = Vector2(18, 16); p.add_child(t1)
	var t2 := _label("S/N 0447-K", 11, Color(0.29, 0.33, 0.36), true); t2.position = Vector2(162, 17); p.add_child(t2)
	var reels := _animated(Control.new()); reels.position = Vector2(18, 44); reels.size = Vector2(214, 110); reels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reels.draw.connect(_draw_reels.bind(reels)); p.add_child(reels)
	var meter := _animated(Control.new()); meter.position = Vector2(18, 162); meter.size = Vector2(214, 104); meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.draw.connect(_draw_vu.bind(meter)); p.add_child(meter)
	var knobs := Control.new(); knobs.position = Vector2(18, 276); knobs.size = Vector2(214, 70); knobs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	knobs.draw.connect(_draw_knobs.bind(knobs)); p.add_child(knobs)
	var lr := HBoxContainer.new(); lr.position = Vector2(18, 352); lr.add_theme_constant_override("separation", 6); p.add_child(lr)
	for l in [["REC", RED], ["SYNC", AMBER], ["MUTE", Color(0.16, 0.18, 0.2)]]:
		var dot := ColorRect.new(); dot.custom_minimum_size = Vector2(9, 9); dot.color = l[1]; dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER; lr.add_child(dot); leds.append(dot)
		lr.add_child(_label(l[0] + "  ", 11, Color(0.36, 0.4, 0.43), true))
	var sticky := Label.new(); sticky.text = "시 = respect for THEM,\nnever me!"; sticky.add_theme_font_size_override("font_size", 17); sticky.add_theme_color_override("font_color", Color(0.17, 0.14, 0.09))
	var ss := _box(Color(0.91, 0.85, 0.54), Color(0.91, 0.85, 0.54), 2); ss.content_margin_left = 10; ss.content_margin_right = 10; ss.content_margin_top = 8; ss.content_margin_bottom = 8; ss.shadow_color = Color(0, 0, 0, 0.5); ss.shadow_size = 6; ss.shadow_offset = Vector2(0, 4)
	sticky.add_theme_stylebox_override("normal", ss); sticky.position = Vector2(18, 384); sticky.rotation = deg_to_rad(-3); p.add_child(sticky)
	timer_box = Panel.new(); timer_box.position = Vector2(18, 500); timer_box.size = Vector2(214, 106); timer_box.add_theme_stylebox_override("panel", _box(Color(0.043, 0.051, 0.059), Color(0.23, 0.09, 0.08), 6)); p.add_child(timer_box)
	var tl := _label("BEFORE THEY NOTICE", 11, Color(0.7, 0.14, 0.12), true); tl.position = Vector2(0, 8); tl.size = Vector2(214, 16); tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; timer_box.add_child(tl)
	timer_l = _label("12.0", 52, RED, true); timer_l.position = Vector2(0, 26); timer_l.size = Vector2(214, 70); timer_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_l.pivot_offset = Vector2(107, 35); timer_box.add_child(timer_l)


func _build_center() -> void:   # the monitor
	var title := _label("실수 고치기", 30, Color(0.91, 0.93, 0.95)); title.position = Vector2(290, 70); play_box.add_child(title)
	var sub := _label("// FIX THE SLIP", 17, GREY, true); sub.position = Vector2(450, 82); play_box.add_child(sub)
	round_l = _label("TAPE 1 / 8", 14, GREY, true); round_l.position = Vector2(860, 82); play_box.add_child(round_l)
	var crt := Panel.new(); crt.position = Vector2(290, 116); crt.size = Vector2(680, 532); crt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cs := _box(Color(0.07, 0.047, 0.02), Color(0.106, 0.122, 0.133), 22, 10); cs.shadow_color = Color(1.0, 0.6, 0.2, 0.08); cs.shadow_size = 18; crt.add_theme_stylebox_override("panel", cs); play_box.add_child(crt)
	var glow := _animated(Control.new()); glow.size = crt.size; glow.mouse_filter = Control.MOUSE_FILTER_IGNORE; glow.draw.connect(_draw_crt.bind(glow)); crt.add_child(glow)
	var v := VBoxContainer.new(); v.position = Vector2(30, 22); v.size = Vector2(620, 488); v.add_theme_constant_override("separation", 8); crt.add_child(v)
	tc_l = _label("LINE 03 · 42F PENTHOUSE · SEOUL", 11, AMBER_DIM, true); v.add_child(tc_l)
	who_l = _label("", 14, AMBER, true); v.add_child(who_l)
	var qrow := HBoxContainer.new(); qrow.add_theme_constant_override("separation", 14); v.add_child(qrow)
	q_l = _label("", 30, AMBER_TXT); qrow.add_child(q_l)
	var hear := _button("▶", 20, Vector2(52, 44)); hear.pressed.connect(func(): _say(order[n].q_clip)); hear.size_flags_vertical = Control.SIZE_SHRINK_CENTER; qrow.add_child(hear)
	q_en = _label("", 17, Color(0.79, 0.54, 0.21)); v.add_child(q_en)
	var div := ColorRect.new(); div.color = Color(0.29, 0.2, 0.09); div.custom_minimum_size = Vector2(0, 1); v.add_child(div)
	you_l = _label("", 14, Color(0.88, 0.71, 0.31), true); you_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; you_l.custom_minimum_size = Vector2(620, 0); v.add_child(you_l)
	var lwrap := Control.new(); lwrap.custom_minimum_size = Vector2(620, 96); v.add_child(lwrap)
	line_box = HBoxContainer.new(); line_box.position = Vector2(0, 26); line_box.add_theme_constant_override("separation", 14); lwrap.add_child(line_box)
	anomaly = _label("ANOMALY", 13, Color(0.04, 0.05, 0.06), true)
	var ast := _box(RED, RED, 0); ast.content_margin_left = 8; ast.content_margin_right = 8; anomaly.add_theme_stylebox_override("normal", ast); anomaly.visible = false; lwrap.add_child(anomaly)
	note = _label("", 18, Color(0.85, 0.8, 0.72)); note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; note.custom_minimum_size = Vector2(620, 0); v.add_child(note)
	var spacer := Control.new(); spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL; v.add_child(spacer)
	var wave := _animated(Control.new()); wave.custom_minimum_size = Vector2(620, 86); wave.mouse_filter = Control.MOUSE_FILTER_IGNORE; wave.draw.connect(_draw_wave.bind(wave)); v.add_child(wave)
	rec_l = _label("● REC", 13, RED, true); rec_l.position = Vector2(600, 20); crt.add_child(rec_l)
	var freq := Control.new(); freq.position = Vector2(290, 658); freq.size = Vector2(680, 40); freq.mouse_filter = Control.MOUSE_FILTER_IGNORE; freq.draw.connect(_draw_freq.bind(freq)); play_box.add_child(freq)
	var photo := Control.new(); photo.position = Vector2(238, 590); photo.size = Vector2(88, 110); photo.rotation = deg_to_rad(-8); photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	photo.draw.connect(_draw_photo.bind(photo)); play_box.add_child(photo)


func _build_right() -> void:   # the cartridges, the arm switch, the big red button
	var p := _panel(Vector2(988, 74), Vector2(270, 624), play_box)
	var t1 := _label("PATCH CARTRIDGES", 12, GREY, true); t1.position = Vector2(18, 16); p.add_child(t1)
	var clip := Control.new(); clip.position = Vector2(14, 44); clip.size = Vector2(242, 330); clip.clip_contents = true; p.add_child(clip)
	var slots := Control.new(); slots.size = clip.size; slots.mouse_filter = Control.MOUSE_FILTER_IGNORE; slots.draw.connect(_draw_slots.bind(slots)); clip.add_child(slots)
	slots_hint = _label("EMPTY\n\nFIND THE SLIP\nTO LOAD A FIX", 13, Color(0.29, 0.33, 0.36), true); slots_hint.size = Vector2(242, 330); slots_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; slots_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; clip.add_child(slots_hint)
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
	var st := _label("PROPERTY OF 탈 FIELD OFFICE · DO NOT REMOVE", 9, Color(0.29, 0.33, 0.36), true); st.position = Vector2(18, 596); p.add_child(st)


func _build_end() -> Control:   # the debrief, on the monitor
	var e := Panel.new(); e.position = Vector2(290, 116); e.size = Vector2(680, 532); e.add_theme_stylebox_override("panel", _box(Color(0.07, 0.047, 0.02), Color(0.106, 0.122, 0.133), 22, 10)); stage.add_child(e)
	var v := VBoxContainer.new(); v.position = Vector2(40, 60); v.size = Vector2(600, 420); v.add_theme_constant_override("separation", 22); e.add_child(v)
	v.add_child(_label("// DEBRIEF · TAPES REVIEWED", 16, AMBER, true))
	end_l = _label("", 34, AMBER_TXT); end_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; end_l.custom_minimum_size = Vector2(600, 0); v.add_child(end_l)
	var lamps := Control.new(); lamps.custom_minimum_size = Vector2(600, 70); lamps.draw.connect(_draw_lamps.bind(lamps)); v.add_child(lamps); _animated(lamps)
	for b in [["AGAIN", _start], ["BACK TO THE MENU", func(): get_tree().change_scene_to_file("res://menu.tscn")]]:
		var eb := _button(b[0], 24, Vector2(360, 74)); eb.pressed.connect(b[1]); v.add_child(eb)
	e.visible = false
	return e


# ---------------------------------------------------------------- the game

func _start() -> void:
	order = ROUNDS.duplicate(); order.shuffle()   # (the order changes; the rounds don't)
	n = 0; smooth = 0; results = []; end_box.visible = false; play_box.visible = true
	_round()


func _round() -> void:   # they ask; Eric's answer is on the monitor, with a slip in it
	var r: Dictionary = order[n]
	round_l.text = "TAPE %d / %d" % [n + 1, order.size()]
	who_l.text = "> INCOMING · " + r.who
	q_l.text = r.q
	q_en.text = "(%s)" % r.q_en
	you_l.text = "> OUTGOING · ERIC   means: \"%s\"" % r.mean
	for x in line_box.get_children(): line_box.remove_child(x); x.queue_free()
	for x in opt_box.get_children(): opt_box.remove_child(x); x.queue_free()
	for i in r.line.size():
		var b := Button.new(); b.text = r.line[i]; b.add_theme_font_size_override("font_size", 40); b.flat = true; b.custom_minimum_size = Vector2(0, 64)
		for st in ["normal", "hover", "pressed", "focus", "disabled"]: b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		_paint(b, AMBER_TXT)
		b.pressed.connect(_tap.bind(i, b)); b.draw.connect(_underline.bind(b)); line_box.add_child(b)
	_fit_line()
	anomaly.visible = false
	slots_hint.visible = true
	note.text = "One word has the wrong ending. Tap it, load the fix, PATCH IN. (Tap a word that's fine and they notice.)"; note.add_theme_color_override("font_color", Color(0.62, 0.58, 0.52))
	patch_btn.visible = true; patch_btn.disabled = true; next_btn.visible = false
	picking = false; chosen = ""; fixed_wave = false; t = TIME; live = true
	bars = []
	for i in 64: bars.append(randf_range(0.15, 1.0) * (0.6 + 0.4 * sin(i * 0.4)))
	var a: float = float(r.bad) / r.line.size(); var b2: float = float(r.bad + 1) / r.line.size()
	slip_span = Vector2(lerpf(0.05, 0.95, a), lerpf(0.05, 0.95, b2))
	_say(r.q_clip)


func _fit_line() -> void:   # the biggest size at which the whole line fits on the monitor
	var f := get_theme_default_font(); var words: Array = order[n].line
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
	if i != r.bad:
		_paint(b, RED)
		_end_round(false, "%s was fine: the slip was %s. They noticed." % [b.text, r.line[r.bad]]); return
	picking = true
	_paint(b, Color(1.0, 0.42, 0.36))
	var box := StyleBoxFlat.new(); box.bg_color = Color(1, 0.29, 0.24, 0.08); box.border_color = RED; box.set_border_width_all(2); box.shadow_color = Color(1, 0.29, 0.24, 0.4); box.shadow_size = 10
	for st in ["normal", "hover", "pressed", "focus", "disabled"]: b.add_theme_stylebox_override(st, box)
	anomaly.text = "ANOMALY · " + {"casual": "TOO CASUAL", "tense": "WRONG TIME", "respect": "RESPECT"}.get(_kind(r), "WRONG ENDING")
	anomaly.position = Vector2(b.position.x, 0); anomaly.visible = true
	anomaly.pivot_offset = anomaly.size / 2; anomaly.scale = Vector2(1.5, 1.5)
	create_tween().tween_property(anomaly, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_load_cartridges(r)
	note.text = "Slip found. Load the cartridge that fixes it, then PATCH IN."; note.add_theme_color_override("font_color", AMBER_TXT)


const KIND := {"name": "casual", "car": "casual", "invited": "respect", "from": "tense", "stay": "respect", "parents": "respect", "twice": "tense", "job": "respect"}


func _kind(r: Dictionary) -> String:   # what's wrong with the slip (for the flag), set by hand for each round
	return KIND.get(r.k, "")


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
	var r: Dictionary = order[n]
	for x in opt_box.get_children():   # the one you loaded stays lit: green if it was right, red if not
		var cb := x as Button; cb.disabled = true
		if cb.get_meta("opt") == chosen: cb.add_theme_stylebox_override("disabled", _box(Color(0.2, 0.15, 0.08), GREEN if ok else RED, 8, 3))
	for x in line_box.get_children(): (x as Button).disabled = true
	var bad: Button = line_box.get_child(r.bad)
	_glitch(bad, r.opts[0], GREEN if ok else Color(1, 0.75, 0.4))
	if ok:
		smooth += 1; fixed_wave = true
		note.text = "CLEAN.  " + r.why; note.add_theme_color_override("font_color", GREEN)
	else:
		note.text = ("COMPROMISED. They noticed.  " if why_lost == "" else why_lost + "  ") + r.why; note.add_theme_color_override("font_color", Color(1, 0.75, 0.5))
		shake = 0.35; flash.color.a = 0.35; create_tween().tween_property(flash, "color:a", 0.0, 0.5)
	anomaly.visible = false
	patch_btn.visible = false; next_btn.visible = true
	next_btn.text = "NEXT TAPE  ▸" if n < order.size() - 1 else "DEBRIEF  ▸"
	_say(r.fix)   # and you hear how it should have gone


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
	if n < order.size(): _round(); return
	play_box.visible = false; end_box.visible = true
	end_l.text = "%d of %d tapes clean.\n%s" % [smooth, order.size(), "Nobody suspected a thing." if smooth == order.size() else ("Not bad, agent." if smooth >= order.size() - 2 else "A few people are looking at you funny.")]


func _say(clip: String) -> void:
	said.append(clip)
	if not clips.has(clip): clips[clip] = load("res://voice/%s.mp3" % clip)
	voice.stream = clips[clip]; voice.play()


func _process(dt: float) -> void:
	clock += dt
	var talking := voice.playing
	reel_a += dt * (7.0 if talking else (1.6 if live else 0.3))
	var target := 0.0
	if talking: target = 0.55 + 0.35 * sin(clock * 23.0) * sin(clock * 7.3) + randf_range(-0.1, 0.1)
	vu = lerpf(vu, clampf(target, 0.0, 1.0), 1.0 - exp(-14.0 * dt))
	if live: ph = fmod(ph + dt * 0.12, 1.0)
	rec_l.modulate.a = 1.0 if fmod(clock, 1.0) < 0.6 else 0.25
	leds[0].modulate.a = 1.0 if fmod(clock, 1.0) < 0.6 else 0.3
	if live:
		t -= dt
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


func _draw_steel(c: Control) -> void:   # brushed lines, scratches, four screws
	var s := c.size
	for x in range(0, int(s.x), 3): c.draw_line(Vector2(x, 4), Vector2(x, s.y - 4), Color(1, 1, 1, 0.012))
	c.draw_line(Vector2(s.x * 0.2, s.y * 0.3), Vector2(s.x * 0.55, s.y * 0.22), Color(1, 1, 1, 0.05))
	c.draw_line(Vector2(s.x * 0.6, s.y * 0.7), Vector2(s.x * 0.9, s.y * 0.78), Color(1, 1, 1, 0.04))
	for p in [Vector2(11, 11), Vector2(s.x - 11, 11), Vector2(11, s.y - 11), Vector2(s.x - 11, s.y - 11)]:
		c.draw_circle(p, 5, Color(0.23, 0.25, 0.28)); c.draw_line(p - Vector2(3, 3), p + Vector2(3, 3), Color(0.1, 0.11, 0.12), 1.5)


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
		c.draw_rect(Rect2(o, Vector2(50, 40)), Color(0.086, 0.098, 0.11)); c.draw_rect(Rect2(o, Vector2(50, 40)), STEEL_EDGE, false, 1.0)
		for j in 6:
			var on := sin(clock * (3.0 + i) + j * 0.9) > (0.2 if i != 1 else -0.3)
			c.draw_rect(Rect2(o + Vector2(6 + j * 7, 10), Vector2(4, 6)), (RED if i == 0 else AMBER) if on else Color(0.16, 0.18, 0.2))
			c.draw_rect(Rect2(o + Vector2(6 + j * 7, 22), Vector2(4, 6)), Color(0.16, 0.18, 0.2))


func _draw_jack(c: Control) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.078, 0.09, 0.1)); c.draw_rect(Rect2(Vector2.ZERO, c.size), STEEL_EDGE, false, 1.0)
	c.draw_circle(Vector2(30, 26), 13, Color(0.14, 0.15, 0.17)); c.draw_arc(Vector2(30, 26), 13, 0, TAU, 24, Color(0.23, 0.25, 0.28), 2)
	c.draw_circle(Vector2(56, 26), 3, RED)
	c.draw_string(mono, Vector2(66, 30), "HDPHN", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.36, 0.4, 0.43))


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


func _draw_wave(c: Control) -> void:   # the tape's waveform; red where the slip is; a playhead sweeping it
	var s := c.size
	var n_b := bars.size()
	if n_b == 0: return
	var talking := voice.playing
	c.draw_line(Vector2(0, 14), Vector2(s.x, 14), Color(0.29, 0.2, 0.09), 1)
	c.draw_line(Vector2(0, s.y - 2), Vector2(s.x, s.y - 2), Color(0.29, 0.2, 0.09), 1)
	for k in 5: c.draw_string(mono, Vector2(k * s.x / 4.0 - (24 if k == 4 else 0), 10), "%d.0s" % k, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, AMBER_DIM)
	var mid := 14.0 + (s.y - 16) / 2.0
	var bw := s.x / n_b
	for i in n_b:
		var f := float(i) / n_b
		var hgt: float = bars[i] * (s.y - 20) * (0.85 + (0.15 * sin(clock * 9.0 + i) if talking else 0.0))
		var in_slip := f >= slip_span.x and f < slip_span.y
		var col := Color(0.85, 0.6, 0.27)
		if in_slip: col = GREEN if fixed_wave else RED
		elif f > ph: col = Color(0.42, 0.29, 0.13)
		c.draw_rect(Rect2(i * bw + 1, mid - hgt / 2, bw - 3, hgt), col)
	c.draw_line(Vector2(ph * s.x, 16), Vector2(ph * s.x, s.y), Color(1, 0.95, 0.86), 2)
	c.draw_circle(Vector2(ph * s.x, 16), 4, Color(1, 0.95, 0.86))


func _draw_freq(c: Control) -> void:
	var s := c.size
	c.draw_rect(Rect2(Vector2.ZERO, s), Color(0.082, 0.094, 0.106)); c.draw_rect(Rect2(Vector2.ZERO, s), STEEL_EDGE, false, 1.0)
	for x in range(60, int(s.x) - 60, 12): c.draw_line(Vector2(x, 13), Vector2(x, 27 if x % 60 == 0 else 22), Color(0.23, 0.25, 0.28), 2)
	c.draw_string(mono, Vector2(12, 25), "88.1", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.36, 0.4, 0.43))
	c.draw_string(mono, Vector2(s.x - 48, 25), "108.0", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.36, 0.4, 0.43))
	c.draw_string(mono, Vector2(s.x / 2 - 50, 25), "▼ 103.7 MHz", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.88, 0.71, 0.31))


func _draw_photo(c: Control) -> void:   # a taped-on snapshot of tonight's target
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.93, 0.9, 0.84))
	c.draw_rect(Rect2(5, 5, c.size.x - 10, 70), Color(0.29, 0.26, 0.23))
	c.draw_circle(Vector2(c.size.x / 2, 30), 14, Color(0.54, 0.49, 0.44))
	c.draw_rect(Rect2(c.size.x / 2 - 24, 46, 48, 29), Color(0.54, 0.49, 0.44))
	c.draw_string(mono, Vector2(10, 96), "target?", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.16, 0.14, 0.09))
	c.draw_rect(Rect2(c.size.x / 2 - 18, -7, 36, 13), Color(0.9, 0.86, 0.7, 0.7))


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
	c.draw_rect(r, RED.darkened(0.3) if armed else Color(0.16, 0.18, 0.2))
	c.draw_circle(Vector2(r.end.x - 11 if armed else r.position.x + 11, r.get_center().y), 8, Color(0.91, 0.93, 0.95))
	c.draw_string(mono, Vector2(60, 20), "ARMED" if armed else "SAFE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, RED if armed else Color(0.29, 0.33, 0.36))


# ---------------------------------------------------------------- tester (godot res://slip.tscn -- --sliptest)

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
	AudioServer.set_bus_mute(0, true)
	get_window().position = Vector2i(-3000, 60)
	await get_tree().process_frame
	print("== slip")
	var all_clips := true
	for r in ROUNDS:
		if not ResourceLoader.exists("res://voice/%s.mp3" % r.q_clip) or not ResourceLoader.exists("res://voice/%s.mp3" % r.fix): all_clips = false
		if r.opts[0] == r.line[r.bad] or not (r.line[r.bad] in r.opts) or r.opts.size() != 3: all_clips = false
		if r.q_en == "" or r.mean == "": all_clips = false
	_check(all_clips and q_en.text != "" and you_l.text.contains(order[0].mean), "every round: what they asked and what Eric means in English, both voiced, the slip among three choices but never the answer")
	var not_last := ROUNDS.filter(func(r): return r.bad != r.line.size() - 1).size()
	var formal := ROUNDS.filter(func(r): return r.opts[0].ends_with("니다.")).size()
	var formal_wrong := ROUNDS.filter(func(r): return r.opts.slice(1).any(func(o): return o.ends_with("니다."))).size()
	_check(ROUNDS.all(func(r): return KIND.has(r.k)), "every round says what kind of slip it is (casual, wrong time, or respect)")
	_check(not_last >= 4 and formal <= ROUNDS.size() / 2 and formal_wrong >= 2, "no shortcuts: the slip is often not the last word (%d of 8), the fix is formal only sometimes (%d of 8), some wrong choices are formal too (%d)" % [not_last, formal, formal_wrong])
	_check(play_box.visible and live and said.back() == order[0].q_clip and line_box.get_child_count() == order[0].line.size() and opt_box.get_child_count() == 0 and not anomaly.visible and patch_btn.disabled, "a tape: they ask (you hear it), Eric's line on the monitor, no cartridges and no flag yet, PATCH IN locked")
	var a0 := reel_a; var t0 := t; var p0 := ph
	await get_tree().create_timer(0.4).timeout
	_check(reel_a > a0 and t < t0 and ph != p0, "the machine runs: reels turn, the countdown ticks, the playhead sweeps")
	var widest := 0.0
	for r0 in ROUNDS:
		n = ROUNDS.find(r0); order = ROUNDS.duplicate(); _round()
		await get_tree().process_frame; await get_tree().process_frame
		widest = maxf(widest, line_box.get_combined_minimum_size().x)
	_check(widest <= 620.0, "every line fits on the monitor (widest %.0f of 620 px)" % widest)
	_start(); await get_tree().process_frame
	await _shot("slip_round")
	var fine: int = (order[0].bad + 1) % order[0].line.size()
	line_box.get_child(fine).pressed.emit(); await get_tree().process_frame
	_check(not live and smooth == 0 and note.text.contains("was fine") and next_btn.visible and shake > 0.0, "tap a word that's fine: they notice, and the van shakes (no tapping through every word)")
	_start(); await get_tree().process_frame
	line_box.get_child(order[0].bad).pressed.emit()
	await get_tree().create_timer(0.5).timeout
	_check(picking and anomaly.visible and opt_box.get_child_count() == 3 and opt_box.get_children().all(func(b): return b.modulate.a > 0.95 and absf(b.position.x) < 1.0), "tap the slip: it's flagged ANOMALY, and three cartridges slide in")
	_check(patch_btn.disabled, "PATCH IN stays locked until a cartridge is loaded")
	await _shot("slip_pick")
	_cart(order[0].opts[0]).pressed.emit(); await get_tree().process_frame
	_check(not patch_btn.disabled and chosen == order[0].opts[0], "load a cartridge: the switch arms, PATCH IN unlocks")
	patch_btn.pressed.emit()
	await get_tree().create_timer(0.6).timeout
	var fixed: Button = line_box.get_child(order[0].bad)
	_check(smooth == 1 and not live and next_btn.visible and said.back() == order[0].fix and fixed.text == order[0].opts[0] and note.text.begins_with("CLEAN"), "patch in the right one: the word glitches into the fix, CLEAN, and Eric says it properly")
	var col := fixed.get_theme_color("font_color")
	_check(fixed.get_theme_color("font_hover_color") == col and fixed.get_theme_color("font_disabled_color") == col and fixed.disabled, "the fixed word stays put whatever your finger does (no flicker)")
	await _shot("slip_right")
	next_btn.pressed.emit(); await get_tree().process_frame
	line_box.get_child(order[1].bad).pressed.emit(); await get_tree().process_frame
	var wrong: Button = opt_box.get_children().filter(func(b): return b.get_meta("opt") != order[1].opts[0])[0]
	wrong.pressed.emit(); patch_btn.pressed.emit(); await get_tree().process_frame
	_check(smooth == 1 and note.text.begins_with("COMPROMISED") and note.text.contains(order[1].why), "patch in the wrong one: compromised, and why")
	await _shot("slip_wrong")
	next_btn.pressed.emit(); await get_tree().process_frame
	t = 0.01; await get_tree().process_frame; await get_tree().process_frame
	_check(not live and note.text.begins_with("Too slow"), "out of time: too slow, they noticed")
	for i in order.size() - 3:
		next_btn.pressed.emit(); await get_tree().process_frame
		_end_round(true, "")
	next_btn.pressed.emit(); await get_tree().process_frame
	_check(end_box.visible and not play_box.visible and end_l.text.begins_with("%d of 8 tapes clean" % smooth), "after eight: the debrief on the monitor (%s)" % end_l.text.split("\n")[0])
	await _shot("slip_end")
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)
