extends Control
## Endings game 2: Who's listening (누구한테?). The same thing, said to three different people: your handler (an old
## friend: casual), a guest at the party (polite 요), the broker (business, just met: formal 습니다). Pick the ending that
## fits who you're talking to, and Eric says it. After all three you see the whole ladder for that line.

const PER_GAME := 4                # lines per game (each said to all three)
const LINES := [   # what you're saying · the blank · its three endings: casual, polite, formal · Eric's sound for each
	{"k": "name", "stem": "에릭 ___", "forms": ["신이야.", "신이에요.", "신입니다."]},
	{"k": "from", "stem": "LA에서 ___", "forms": ["왔어.", "왔어요.", "왔습니다."]},
	{"k": "stay", "stem": "일주일 ___", "forms": ["있어.", "있어요.", "있습니다."]},
	{"k": "korean", "stem": "한국어 잘 ___", "forms": ["못해.", "못해요.", "못합니다."]},
	{"k": "twice", "stem": "두 번 ___", "forms": ["왔어.", "왔어요.", "왔습니다."]},
	{"k": "job", "stem": "___", "forms": ["투자자야.", "투자자예요.", "투자자입니다."]},
]
const WHO := [   # who's listening, how well you know them, and why that ending
	{"who": "핸들러 · your handler", "about": "an old friend, in the car", "why": "Your handler's an old friend: casual, no 요.", "tag": "To a friend"},
	{"who": "손님 · a guest", "about": "someone your age, at the party", "why": "A guest at a party: polite but friendly, with 요.", "tag": "To a guest"},
	{"who": "최 사장님 · the broker", "about": "business, and you've only just met", "why": "Business with someone you've just met: the most formal ending, 습니다 / 입니다.", "tag": "To the broker"},
]
const MEAN := {"name": "I'm Eric Shin.", "from": "I came from LA.", "stay": "I'm here for a week.", "korean": "My Korean isn't good.", "twice": "I've been here twice.", "job": "I'm an investor."}
var lines: Array = []
var li := 0                        # which line
var steps: Array = []              # the three listeners for this line, in a random order
var si := 0
var right := 0
var total := 0
var answering := false
var test := false
var voice: AudioStreamPlayer
var clips := {}
var said: Array = []               # (tester) what played
# screen
var count_l: Label
var who_l: Label
var about_l: Label
var line_l: Label
var mean_l: Label
var opt_box: HBoxContainer
var note: Label
var next_btn: Button
var play_box: VBoxContainer
var end_box: VBoxContainer
var end_l: Label


func _ready() -> void:
	test = "--saytest" in OS.get_cmdline_user_args()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	voice = AudioStreamPlayer.new(); add_child(voice)
	var bg := ColorRect.new(); bg.color = Color(0.03, 0.04, 0.08); bg.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(bg)
	var c := CenterContainer.new(); c.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(c)
	play_box = VBoxContainer.new(); play_box.add_theme_constant_override("separation", 18); play_box.custom_minimum_size = Vector2(900, 0); c.add_child(play_box)
	var top := HBoxContainer.new(); play_box.add_child(top)
	var title := _label("누구한테? · Who's listening", 30); title.add_theme_color_override("font_color", Color(1, 0.85, 0.45)); title.size_flags_horizontal = Control.SIZE_EXPAND_FILL; title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; top.add_child(title)
	count_l = _label("", 24); top.add_child(count_l)
	var to := _label("You're talking to:", 20); to.modulate = Color(0.7, 0.7, 0.75); play_box.add_child(to)
	who_l = _label("", 40); who_l.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0)); play_box.add_child(who_l)
	about_l = _label("", 22); about_l.modulate = Color(0.7, 0.7, 0.75); play_box.add_child(about_l)
	mean_l = _label("", 24); mean_l.modulate = Color(0.85, 0.85, 0.9); play_box.add_child(mean_l)
	line_l = _label("", 48); play_box.add_child(line_l)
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
	lines = LINES.duplicate(); lines.shuffle(); lines.resize(PER_GAME)
	li = 0; right = 0; total = 0; end_box.visible = false; play_box.visible = true
	_line()


func _line() -> void:   # a new thing to say: you'll say it to all three, in a random order
	steps = [0, 1, 2]; steps.shuffle(); si = 0
	_step()


func _step() -> void:
	var l: Dictionary = lines[li]; var w: Dictionary = WHO[steps[si]]
	count_l.text = "%d / %d" % [li * 3 + si + 1, PER_GAME * 3]
	who_l.text = w.who; about_l.text = "(" + w.about + ")"
	line_l.text = l.stem; line_l.modulate = Color.WHITE
	mean_l.text = "You want to say: \"%s\"" % MEAN[l.k]
	for x in opt_box.get_children(): x.queue_free()
	var opts: Array = [0, 1, 2]; opts.shuffle()
	for o in opts:
		var b := Button.new(); b.text = l.forms[o]; b.add_theme_font_size_override("font_size", 32); b.custom_minimum_size = Vector2(240, 84)
		b.pressed.connect(_pick.bind(o)); opt_box.add_child(b)
	note.text = "Which ending fits who you're talking to?"; note.modulate = Color(0.75, 0.75, 0.8)
	next_btn.visible = false; answering = true


func _pick(o: int) -> void:
	if not answering: return
	answering = false; total += 1
	var l: Dictionary = lines[li]; var want: int = steps[si]
	for x in opt_box.get_children(): x.queue_free()
	line_l.text = l.stem.replace("___", l.forms[want])
	var ok := o == want
	if ok: right += 1
	line_l.modulate = Color(0.55, 1.0, 0.6) if ok else Color(1, 0.75, 0.4)
	note.text = ("Right.  " if ok else "Not quite: %s.  " % l.forms[want]) + WHO[want].why
	note.modulate = Color(0.7, 1.0, 0.75) if ok else Color(1, 0.75, 0.5)
	if si == 2:   # all three done: the whole ladder for this line
		note.text += "\n\n" + "\n".join([0, 1, 2].map(func(i): return "%s: %s" % [WHO[i].tag, l.stem.replace("___", l.forms[i])]))
	_say(["say/%s_casual" % l.k, "say/%s_polite" % l.k, "cover/a_%s" % l.k][want])   # Eric says it the right way
	next_btn.visible = true


func _next() -> void:
	si += 1
	if si < 3: _step(); return
	li += 1
	if li < lines.size(): _line(); return
	play_box.visible = false; end_box.visible = true
	end_l.text = "%d of %d right.\n%s" % [right, total, "You'd fit in anywhere." if right == total else ("Nearly there." if right >= total - 3 else "Keep practising who gets 요.")]


func _say(clip: String) -> void:
	said.append(clip)
	if not clips.has(clip): clips[clip] = load("res://voice/%s.mp3" % clip)
	voice.stream = clips[clip]; voice.play()


# ---------------------------------------------------------------- tester (godot res://say.tscn -- --saytest)

var _fails := 0
func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: _fails += 1


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://").path_join("../build/spy"); DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(nm + ".png"))


func _btn_for(o: int) -> Button:
	for b in opt_box.get_children():
		if b.text == lines[li].forms[o] and not b.is_queued_for_deletion(): return b
	return null


func _run_test() -> void:
	AudioServer.set_bus_mute(0, true)
	get_window().position = Vector2i(-3000, 60)
	await get_tree().process_frame
	print("== say")
	var voiced := LINES.all(func(l): return ResourceLoader.exists("res://voice/say/%s_casual.mp3" % l.k) and ResourceLoader.exists("res://voice/say/%s_polite.mp3" % l.k) and ResourceLoader.exists("res://voice/cover/a_%s.mp3" % l.k))
	_check(voiced, "every line is voiced three ways: casual, polite, formal")
	_check(LINES.all(func(l): return MEAN.has(l.k)) and mean_l.text.contains(MEAN[lines[0].k]), "it says what you want to say, in English")
	_check(play_box.visible and answering and opt_box.get_child_count() == 3 and line_l.text.contains("___"), "one line, a blank, three endings to choose from")
	await _shot("say_ask")
	var want: int = steps[0]
	_btn_for(want).pressed.emit(); await get_tree().process_frame
	_check(right == 1 and not line_l.text.contains("___") and note.text.begins_with("Right.") and said.back() == ["say/%s_casual" % lines[0].k, "say/%s_polite" % lines[0].k, "cover/a_%s" % lines[0].k][want], "the ending that fits: right, and Eric says it that way")
	await _shot("say_right")
	next_btn.pressed.emit(); await get_tree().process_frame
	var bad: int = (steps[1] + 1) % 3
	_btn_for(bad).pressed.emit(); await get_tree().process_frame
	_check(right == 1 and note.text.begins_with("Not quite") and note.text.contains(WHO[steps[1]].why), "the wrong one: not quite, the right ending, and why")
	next_btn.pressed.emit(); await get_tree().process_frame
	_btn_for(steps[2]).pressed.emit(); await get_tree().process_frame
	_check(note.text.contains("To a friend:") and note.text.contains("To a guest:") and note.text.contains("To the broker:"), "after all three: the whole ladder for that line")
	await _shot("say_ladder")
	_check(steps.duplicate().all(func(s): return s in [0, 1, 2]) and steps.size() == 3, "each line goes to all three listeners")
	while true:
		next_btn.pressed.emit(); await get_tree().process_frame
		if end_box.visible: break
		_btn_for(steps[si]).pressed.emit(); await get_tree().process_frame
	_check(end_box.visible and total == PER_GAME * 3 and end_l.text.begins_with("%d of 12 right" % right), "after four lines: your score (%s)" % end_l.text.split("\n")[0])
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)
