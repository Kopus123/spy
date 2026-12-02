extends Control
## Endings game 1: Fix the slip (실수 고치기). Someone asks Eric a question; his answer is on its way out with the wrong
## ending (too casual for a stranger, present when it already happened, no respect for the host). Tap the word that's
## wrong and pick the right ending before they notice. Get it right and Eric says it properly.

const TIME := 12.0                 # before anyone notices
# Each round: who asks, what (Korean, its sound, its English), what Eric means (English), his answer word by word with ONE slip
# in it (anywhere, not always the last word), three choices for that word (the first is the fix: the only one right on every
# count; the others are wrong for a clear reason: casual to a stranger, the wrong tense, 시 for himself, or no 시 for someone
# above him; never "wrong" just for being 요 rather than 습니다), why, and Eric saying the whole thing right.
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
var order: Array = []
var n := 0                         # which round
var smooth := 0                    # fixed in time
var t := 0.0
var live := false                  # the clock's running
var picking := false               # you found the slip: choose its fix
var test := false
var voice: AudioStreamPlayer
var clips := {}
# screen
var round_l: Label
var who_l: Label
var q_l: Label
var q_en: Label
var you_l: Label
var line_box: HBoxContainer
var opt_box: HBoxContainer
var bar: ColorRect
var bar_back: ColorRect
var note: Label
var next_btn: Button
var play_box: VBoxContainer
var end_box: VBoxContainer
var end_l: Label
var said: Array = []               # (tester) what played


func _ready() -> void:
	test = "--sliptest" in OS.get_cmdline_user_args()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	voice = AudioStreamPlayer.new(); add_child(voice)
	var bg := ColorRect.new(); bg.color = Color(0.03, 0.04, 0.08); bg.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(bg)
	var c := CenterContainer.new(); c.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(c)
	play_box = VBoxContainer.new(); play_box.add_theme_constant_override("separation", 18); play_box.custom_minimum_size = Vector2(900, 0); c.add_child(play_box)
	var top := HBoxContainer.new(); play_box.add_child(top)
	var title := _label("실수 고치기 · Fix the slip", 30); title.add_theme_color_override("font_color", Color(1, 0.85, 0.45)); title.size_flags_horizontal = Control.SIZE_EXPAND_FILL; title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; top.add_child(title)
	round_l = _label("", 24); top.add_child(round_l)
	who_l = _label("", 24); who_l.modulate = Color(0.75, 0.8, 0.9); play_box.add_child(who_l)
	var qrow := HBoxContainer.new(); qrow.alignment = BoxContainer.ALIGNMENT_CENTER; qrow.add_theme_constant_override("separation", 14); play_box.add_child(qrow)
	q_l = _label("", 34); qrow.add_child(q_l)
	var hear := Button.new(); hear.text = "▶"; hear.add_theme_font_size_override("font_size", 24); hear.custom_minimum_size = Vector2(60, 52); hear.pressed.connect(func(): _say(order[n].q_clip)); qrow.add_child(hear)
	q_en = _label("", 20); q_en.modulate = Color(0.7, 0.7, 0.75); play_box.add_child(q_en)
	you_l = _label("", 22); you_l.modulate = Color(0.85, 0.85, 0.9); you_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; you_l.custom_minimum_size = Vector2(900, 0); play_box.add_child(you_l)
	line_box = HBoxContainer.new(); line_box.alignment = BoxContainer.ALIGNMENT_CENTER; line_box.add_theme_constant_override("separation", 6); play_box.add_child(line_box)
	bar_back = ColorRect.new(); bar_back.color = Color(0.15, 0.15, 0.2); bar_back.custom_minimum_size = Vector2(0, 10); play_box.add_child(bar_back)
	bar = ColorRect.new(); bar.color = Color(1, 0.75, 0.3); bar.size = Vector2(0, 10); bar_back.add_child(bar)
	opt_box = HBoxContainer.new(); opt_box.alignment = BoxContainer.ALIGNMENT_CENTER; opt_box.add_theme_constant_override("separation", 16); play_box.add_child(opt_box)
	note = _label("", 24); note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; note.custom_minimum_size = Vector2(900, 0); play_box.add_child(note)
	next_btn = Button.new(); next_btn.text = "Next  →"; next_btn.add_theme_font_size_override("font_size", 26); next_btn.custom_minimum_size = Vector2(240, 70)
	next_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; next_btn.pressed.connect(_next); play_box.add_child(next_btn)
	end_box = VBoxContainer.new(); end_box.add_theme_constant_override("separation", 20); c.add_child(end_box)
	end_l = _label("", 34); end_box.add_child(end_l)
	for b in [["Again", _start], ["Back to the menu", func(): get_tree().change_scene_to_file("res://menu.tscn")]]:
		var eb := Button.new(); eb.text = b[0]; eb.add_theme_font_size_override("font_size", 28); eb.custom_minimum_size = Vector2(380, 80); eb.pressed.connect(b[1]); end_box.add_child(eb)
	var back := Button.new(); back.text = "Menu"; back.add_theme_font_size_override("font_size", 20); back.custom_minimum_size = Vector2(110, 48)
	back.position = Vector2(24, 20); back.pressed.connect(func(): get_tree().change_scene_to_file("res://menu.tscn")); add_child(back)
	_start()
	if test: _run_test()


func _label(s: String, size: int) -> Label:
	var l := Label.new(); l.text = s; l.add_theme_font_size_override("font_size", size); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; return l


func _start() -> void:
	order = ROUNDS.duplicate(); order.shuffle()   # (the order changes; the rounds don't)
	n = 0; smooth = 0; end_box.visible = false; play_box.visible = true
	_round()


func _round() -> void:   # they ask; Eric's answer is on its way out, with a slip in it
	var r: Dictionary = order[n]
	round_l.text = "%d / %d" % [n + 1, order.size()]
	who_l.text = r.who + " asks:"
	q_l.text = r.q
	q_en.text = "(%s)" % r.q_en
	you_l.text = "Eric means: \"%s\"  He's about to say:" % r.mean
	for x in line_box.get_children(): line_box.remove_child(x); x.queue_free()
	for x in opt_box.get_children(): opt_box.remove_child(x); x.queue_free()
	for i in r.line.size():
		var b := Button.new(); b.text = r.line[i]; b.add_theme_font_size_override("font_size", 40); b.flat = true; b.custom_minimum_size = Vector2(0, 80)
		_paint(b, Color(0.92, 0.92, 0.95))
		b.pressed.connect(_tap.bind(i, b)); b.draw.connect(_underline.bind(b)); line_box.add_child(b)
	note.text = "One word has the wrong ending. Tap it and fix it before they notice. (Tap a word that's fine and they notice.)"; note.modulate = Color(0.75, 0.75, 0.8)
	next_btn.visible = false; picking = false; t = TIME; live = true
	_say(r.q_clip)


func _paint(b: Button, col: Color) -> void:   # the same colour whatever the button's doing (pressed, hovered, done): no flicker
	for s in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(s, col)


func _underline(b: Button) -> void:
	var f := b.get_theme_font("font"); var w := f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	var x := (b.size.x - w) / 2.0
	b.draw_line(Vector2(x, b.size.y - 12), Vector2(x + w, b.size.y - 12), Color(0.6, 0.75, 1.0, 0.8), 2.0)


func _process(dt: float) -> void:
	if not live: return
	t -= dt
	bar.size = Vector2(bar_back.size.x * maxf(t, 0.0) / TIME, 10)
	bar.color = Color(1, 0.75, 0.3) if t > TIME * 0.33 else Color(1, 0.35, 0.3)
	if t <= 0.0: _end_round(false, "Too slow: they noticed.")


func _tap(i: int, b: Button) -> void:   # the slip: pick its fix · a word that was fine: you changed the wrong word, and they notice
	if not live or picking: return
	if i != order[n].bad:
		_paint(b, Color(1, 0.5, 0.45))
		_end_round(false, "%s was fine: the slip was %s. They noticed." % [b.text, order[n].line[order[n].bad]]); return
	picking = true
	_paint(b, Color(1, 0.5, 0.45))
	var opts: Array = order[n].opts.duplicate(); opts.shuffle()
	for o in opts:
		var ob := Button.new(); ob.text = o; ob.add_theme_font_size_override("font_size", 32); ob.custom_minimum_size = Vector2(230, 80)
		ob.pressed.connect(_choose.bind(o)); opt_box.add_child(ob)
	note.text = "Which ending fixes it?"; note.modulate = Color(0.75, 0.75, 0.8)


func _choose(o: String) -> void:
	if not live: return
	_end_round(o == order[n].opts[0], "")


func _end_round(ok: bool, why_lost: String) -> void:
	live = false
	var r: Dictionary = order[n]
	for x in opt_box.get_children(): opt_box.remove_child(x); x.queue_free()
	for x in line_box.get_children(): (x as Button).disabled = true   # (done: the words stay as they are)
	var bad: Button = line_box.get_child(r.bad)
	bad.text = r.opts[0]; _paint(bad, Color(0.55, 1.0, 0.6) if ok else Color(1, 0.75, 0.4))
	if ok:
		smooth += 1; note.text = "Smooth.  " + r.why; note.modulate = Color(0.7, 1.0, 0.75)
	else:
		note.text = ("They noticed.  " if why_lost == "" else why_lost + "  ") + r.why; note.modulate = Color(1, 0.75, 0.5)
	_say(r.fix)   # and you hear how it should have gone
	next_btn.visible = true


func _next() -> void:
	n += 1
	if n < order.size(): _round(); return
	play_box.visible = false; end_box.visible = true
	end_l.text = "%d of %d smooth.\n%s" % [smooth, order.size(), "Nobody suspected a thing." if smooth == order.size() else ("Not bad." if smooth >= order.size() - 2 else "A few people are looking at you funny.")]


func _say(clip: String) -> void:
	said.append(clip)
	if not clips.has(clip): clips[clip] = load("res://voice/%s.mp3" % clip)
	voice.stream = clips[clip]; voice.play()


# ---------------------------------------------------------------- tester (godot res://slip.tscn -- --sliptest)

var _fails := 0
func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: _fails += 1


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://").path_join("../build/spy"); DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(nm + ".png"))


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
	# no cheese: the slip isn't always the last word, and the fix isn't always the formal one
	var not_last := ROUNDS.filter(func(r): return r.bad != r.line.size() - 1).size()
	var formal := ROUNDS.filter(func(r): return r.opts[0].ends_with("니다.")).size()
	var formal_wrong := ROUNDS.filter(func(r): return r.opts.slice(1).any(func(o): return o.ends_with("니다."))).size()
	_check(not_last >= 4 and formal <= ROUNDS.size() / 2 and formal_wrong >= 2, "no shortcuts: the slip is often not the last word (%d of 8), the fix is formal only sometimes (%d of 8), and some wrong choices are formal too (%d)" % [not_last, formal, formal_wrong])
	_check(play_box.visible and live and said.back() == order[0].q_clip and line_box.get_child_count() == order[0].line.size(), "round 1: they ask (you hear it), Eric's line with the slip, the clock running")
	await _shot("slip_round")
	var fine: int = (order[0].bad + 1) % order[0].line.size()
	line_box.get_child(fine).pressed.emit(); await get_tree().process_frame
	_check(not live and smooth == 0 and note.text.contains("was fine") and next_btn.visible, "tap a word that's fine: you changed the wrong word, they noticed (no tapping through every word)")
	_start(); await get_tree().process_frame
	line_box.get_child(order[0].bad).pressed.emit(); await get_tree().process_frame
	_check(picking and opt_box.get_child_count() == 3, "tap the slip: three endings to choose from")
	await _shot("slip_pick")
	var right: Button = opt_box.get_children().filter(func(b): return b.text == order[0].opts[0])[0]
	right.pressed.emit(); await get_tree().process_frame
	var fixed: Button = line_box.get_child(order[0].bad)
	_check(smooth == 1 and not live and next_btn.visible and said.back() == order[0].fix and fixed.text == order[0].opts[0], "the right ending: Smooth, the line's fixed, and Eric says it properly")
	var col := fixed.get_theme_color("font_color")
	_check(fixed.get_theme_color("font_hover_color") == col and fixed.get_theme_color("font_pressed_color") == col and fixed.get_theme_color("font_disabled_color") == col and fixed.disabled, "the fixed word stays green whatever your finger does (no flicker)")
	await _shot("slip_right")
	next_btn.pressed.emit(); await get_tree().process_frame
	line_box.get_child(order[1].bad).pressed.emit(); await get_tree().process_frame
	var wrong: Button = opt_box.get_children().filter(func(b): return b.text != order[1].opts[0])[0]
	wrong.pressed.emit(); await get_tree().process_frame
	_check(smooth == 1 and note.text.begins_with("They noticed.") and note.text.contains(order[1].why), "the wrong ending: they noticed, and why")
	next_btn.pressed.emit(); await get_tree().process_frame
	t = 0.01; await get_tree().process_frame; await get_tree().process_frame
	_check(not live and note.text.begins_with("Too slow"), "out of time: too slow, they noticed")
	for i in order.size() - 3:
		next_btn.pressed.emit(); await get_tree().process_frame
		_end_round(true, "")
	next_btn.pressed.emit(); await get_tree().process_frame
	_check(end_box.visible and not play_box.visible and end_l.text.begins_with("%d of 8 smooth" % smooth), "after eight: how many you fixed in time (%s)" % end_l.text.split("\n")[0])
	await _shot("slip_end")
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)
