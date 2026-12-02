extends Control
## Endings game 4: Build it (조립). Put a word together from coloured parts, the same colours as the phone's search page:
## the word (blue) + what happened (none: now · past 았/었 · respect + past 으셨) + the ending (casual · polite 요 · formal 습니다).
## The card says who you're talking to, who it's about, and when: build the word that fits, then say it.

const ROUNDS_PER_GAME := 8
const ROUNDS := [   # what you mean · the sentence with its blank · the word's stem (and whether it takes 아 or 어) · the right middle and ending · Eric's sound
	{"k": "room", "mean": "I found the room.", "pre": "방을", "stem": "찾", "a": true, "to": 0, "about": "you", "when": "past", "mid": 1, "end": 0},
	{"k": "looking", "mean": "President Choi was looking for you.", "pre": "최 사장님이", "stem": "찾", "a": true, "to": 1, "about": "him", "when": "past", "mid": 2, "end": 1},
	{"k": "invite", "mean": "I received the invitation.", "pre": "초대장을", "stem": "받", "a": true, "to": 2, "about": "you", "when": "past", "mid": 1, "end": 2},
	{"k": "sat", "mean": "The host has sat down.", "pre": "대표님이", "stem": "앉", "a": true, "to": 2, "about": "her", "when": "past", "mid": 2, "end": 2},
	{"k": "week", "mean": "I'm here for a week.", "pre": "일주일", "stem": "있", "a": false, "to": 1, "about": "you", "when": "now", "mid": 0, "end": 1},
	{"k": "eat", "mean": "I'm eating right now.", "pre": "지금", "stem": "먹", "a": false, "to": 0, "about": "you", "when": "now", "mid": 0, "end": 0},
	{"k": "docs", "mean": "I'm reading the documents.", "pre": "서류를", "stem": "읽", "a": false, "to": 2, "about": "you", "when": "now", "mid": 0, "end": 2},
	{"k": "hostread", "mean": "The host has already read it.", "pre": "대표님이", "stem": "읽", "a": false, "to": 1, "about": "her", "when": "past", "mid": 2, "end": 1},
	{"k": "drive", "mean": "I got the drive.", "pre": "드라이브", "stem": "받", "a": true, "to": 0, "about": "you", "when": "past", "mid": 1, "end": 0},
]
const TO := [["핸들러 · your handler", "an old friend: casual"], ["손님 · a guest", "you just met at the party: polite but friendly"], ["최 사장님 · the broker", "a formal business meeting: most formal"]]   # (how you speak to them is part of the brief: 요 and 습니다 are both fine Korean with a stranger, so it has to be said which is wanted)
const LEGEND := [   # the ? panel: each row of parts, and what each part means
	["Tense & respect", "goes straight after the word", [["—", "mid", "it's happening now"], ["았 / 었", "past", "it already happened"], ["으셨", "mid", "someone above you did it (respect + past)"]]],
	["Speech style", "how the word ends", [["아 / 어", "end", "casual: an old friend"], ["아요 / 어요", "end", "polite: someone you've just met"], ["습니다", "end", "formal: business, the most formal"]]],
]
const COL := {"word": Color(0.35, 0.62, 1.0), "mid": Color(0.4, 0.85, 0.5), "past": Color(1.0, 0.66, 0.25), "end": Color(0.76, 0.5, 1.0)}
var order: Array = []
var n := 0
var right := 0
var mid := -1                      # what you've picked so far (-1: nothing yet)
var end := -1
var done_round := false
var help_btn: Button
var legend: Control
var test := false
var voice: AudioStreamPlayer
var clips := {}
var said: Array = []
# screen
var count_l: Label
var to_l: Label
var cue_l: Label
var mean_l: Label
var word_l: RichTextLabel
var mid_box: HBoxContainer
var end_box_row: HBoxContainer
var say_btn: Button
var note: Label
var next_btn: Button
var play_box: VBoxContainer
var end_box: VBoxContainer
var end_l: Label


func _ready() -> void:
	test = "--partstest" in OS.get_cmdline_user_args()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	voice = AudioStreamPlayer.new(); add_child(voice)
	var bg := ColorRect.new(); bg.color = Color(0.03, 0.04, 0.08); bg.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(bg)
	var c := CenterContainer.new(); c.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(c)
	play_box = VBoxContainer.new(); play_box.add_theme_constant_override("separation", 12); play_box.custom_minimum_size = Vector2(980, 0); c.add_child(play_box)
	var top := HBoxContainer.new(); play_box.add_child(top)
	var title := _label("조립 · Build it", 30); title.add_theme_color_override("font_color", Color(1, 0.85, 0.45)); title.size_flags_horizontal = Control.SIZE_EXPAND_FILL; title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; top.add_child(title)
	count_l = _label("", 24); top.add_child(count_l)
	to_l = _label("", 28); to_l.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0)); play_box.add_child(to_l)
	cue_l = _label("", 22); cue_l.modulate = Color(0.75, 0.75, 0.8); play_box.add_child(cue_l)
	mean_l = _label("", 24); mean_l.modulate = Color(0.9, 0.9, 0.95); play_box.add_child(mean_l)
	word_l = RichTextLabel.new(); word_l.bbcode_enabled = true; word_l.fit_content = true; word_l.scroll_active = false; word_l.custom_minimum_size = Vector2(980, 0)
	word_l.add_theme_font_size_override("normal_font_size", 52); play_box.add_child(word_l)
	var r1 := HBoxContainer.new(); r1.alignment = BoxContainer.ALIGNMENT_CENTER; r1.add_theme_constant_override("separation", 10); play_box.add_child(r1)
	var l1 := _label("Tense & respect", 20); l1.custom_minimum_size = Vector2(170, 0); l1.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; l1.modulate = Color(0.7, 0.7, 0.75); r1.add_child(l1)
	mid_box = HBoxContainer.new(); mid_box.add_theme_constant_override("separation", 10); r1.add_child(mid_box)
	var r2 := HBoxContainer.new(); r2.alignment = BoxContainer.ALIGNMENT_CENTER; r2.add_theme_constant_override("separation", 10); play_box.add_child(r2)
	var l2 := _label("Speech style", 20); l2.custom_minimum_size = Vector2(170, 0); l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; l2.modulate = Color(0.7, 0.7, 0.75); r2.add_child(l2)
	end_box_row = HBoxContainer.new(); end_box_row.add_theme_constant_override("separation", 10); r2.add_child(end_box_row)
	help_btn = Button.new(); help_btn.text = "?"; help_btn.add_theme_font_size_override("font_size", 26); help_btn.custom_minimum_size = Vector2(64, 64)
	r1.add_child(help_btn)   # (at the end of the middles: what the parts mean, if you need it)
	var pad := Control.new(); pad.custom_minimum_size = Vector2(64, 0); r2.add_child(pad)   # (keeps the two rows lined up)
	cue_l.visible = false
	legend = _legend(); add_child(legend)
	help_btn.pressed.connect(func(): legend.visible = not legend.visible)
	say_btn = Button.new(); say_btn.text = "Say it"; say_btn.add_theme_font_size_override("font_size", 28); say_btn.custom_minimum_size = Vector2(240, 70)
	say_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; say_btn.pressed.connect(_say_it); play_box.add_child(say_btn)
	note = _label("", 23); note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; note.custom_minimum_size = Vector2(980, 0); play_box.add_child(note)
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


func _legend() -> Control:   # the ? panel: a card over a dimmed screen, each part as a coloured chip beside what it means
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.65); dim.set_anchors_preset(Control.PRESET_FULL_RECT); dim.visible = false
	dim.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: dim.visible = false)   # (tap outside to close)
	var cc := CenterContainer.new(); cc.set_anchors_preset(Control.PRESET_FULL_RECT); cc.mouse_filter = Control.MOUSE_FILTER_IGNORE; dim.add_child(cc)
	var card := PanelContainer.new(); var st := StyleBoxFlat.new(); st.bg_color = Color(0.09, 0.1, 0.14); st.set_corner_radius_all(20)
	st.border_color = Color(0.35, 0.4, 0.55); st.set_border_width_all(2); st.content_margin_left = 36; st.content_margin_right = 36; st.content_margin_top = 28; st.content_margin_bottom = 28
	card.add_theme_stylebox_override("panel", st); cc.add_child(card)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 14); card.add_child(v)
	var t := _label("What the parts mean", 30); t.add_theme_color_override("font_color", Color(1, 0.85, 0.45)); v.add_child(t)
	for sec in LEGEND:
		var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 12); v.add_child(h)
		var hn := _label(sec[0], 24); hn.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0)); h.add_child(hn)
		var hs := _label(sec[1], 18); hs.modulate = Color(0.6, 0.62, 0.7); hs.size_flags_vertical = Control.SIZE_SHRINK_CENTER; h.add_child(hs)
		var g := GridContainer.new(); g.columns = 2; g.add_theme_constant_override("h_separation", 18); g.add_theme_constant_override("v_separation", 10); v.add_child(g)
		for row in sec[2]:
			var chip := PanelContainer.new(); var cs := StyleBoxFlat.new(); cs.bg_color = Color(0.14, 0.15, 0.2); cs.set_corner_radius_all(12)
			cs.content_margin_left = 14; cs.content_margin_right = 14; cs.content_margin_top = 6; cs.content_margin_bottom = 6
			chip.add_theme_stylebox_override("panel", cs); chip.custom_minimum_size = Vector2(170, 0); g.add_child(chip)
			var cl := _label(row[0], 28); cl.add_theme_color_override("font_color", COL[row[1]]); chip.add_child(cl)
			var m := _label(row[2], 22); m.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; m.size_flags_vertical = Control.SIZE_SHRINK_CENTER; g.add_child(m)
	var ok := Button.new(); ok.text = "Got it"; ok.add_theme_font_size_override("font_size", 24); ok.custom_minimum_size = Vector2(200, 60)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; ok.pressed.connect(func(): dim.visible = false); v.add_child(ok)
	return dim


func _label(s: String, size: int) -> Label:
	var l := Label.new(); l.text = s; l.add_theme_font_size_override("font_size", size); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; return l


static func part_mid(r: Dictionary, m: int) -> String:   # what happened: now · past (았 after 아/오, else 었) · respect + past
	return ["", "았" if r.a else "었", "으셨"][m]


static func part_end(r: Dictionary, m: int, e: int) -> String:   # the ending: casual · polite 요 · formal (아 or 어 when nothing comes between)
	var v := ("아" if r.a else "어") if m == 0 else "어"
	return [v, v + "요", "습니다"][e]


static func word(r: Dictionary, m: int, e: int) -> String:
	return r.stem + part_mid(r, m) + part_end(r, m, e)


func _start() -> void:
	order = ROUNDS.duplicate(); order.shuffle(); order.resize(ROUNDS_PER_GAME)
	n = 0; right = 0; end_box.visible = false; play_box.visible = true
	_round()


func _round() -> void:
	var r: Dictionary = order[n]
	count_l.text = "%d / %d" % [n + 1, order.size()]
	to_l.text = "To %s  (%s)" % [TO[r.to][0], TO[r.to][1]]   # the situation, not the answer: who, how you know them, what you mean
	cue_l.text = ""
	mean_l.text = "You want to say: \"%s\"" % r.mean
	mid = -1; end = -1; done_round = false
	for x in mid_box.get_children(): mid_box.remove_child(x); x.queue_free()   # (out of the row now, not at the end of the frame)
	for x in end_box_row.get_children(): end_box_row.remove_child(x); x.queue_free()
	var mids := ["—", part_mid(r, 1), "으셨"]   # Korean only: the parts don't say what they mean (that's the ? button)
	for i in 3:
		var b := _part_btn(mids[i], COL.past if i == 1 else COL.mid); b.pressed.connect(_pick_mid.bind(i)); mid_box.add_child(b)
	for i in 3:
		var b := _part_btn("", COL.end); b.pressed.connect(_pick_end.bind(i)); end_box_row.add_child(b)
	say_btn.visible = true; say_btn.disabled = true; next_btn.visible = false
	note.text = "Build the word that fits, then say it."; note.modulate = Color(0.75, 0.75, 0.8)
	_show()


func _part_btn(t: String, col: Color) -> Button:   # its colour stays put whatever your finger does (no flicker)
	var b := Button.new(); b.text = t; b.toggle_mode = true; b.add_theme_font_size_override("font_size", 30); b.custom_minimum_size = Vector2(200, 64)
	for s in ["font_color", "font_hover_color", "font_focus_color", "font_disabled_color"]: b.add_theme_color_override(s, col)
	for s in ["font_pressed_color", "font_hover_pressed_color"]: b.add_theme_color_override(s, Color.WHITE)
	return b


func _pick_mid(i: int) -> void:
	if done_round: return
	mid = i
	for j in mid_box.get_child_count(): (mid_box.get_child(j) as Button).button_pressed = j == i
	_show()


func _pick_end(i: int) -> void:
	if done_round: return
	end = i
	for j in end_box_row.get_child_count(): (end_box_row.get_child(j) as Button).button_pressed = j == i
	_show()


func _show() -> void:   # the sentence as you've built it so far, each part in its colour
	var r: Dictionary = order[n]
	var m := "" if mid < 0 else part_mid(r, mid)
	var e := "___" if end < 0 else part_end(r, maxi(mid, 0), end)
	var mc: Color = COL.past if mid == 1 else COL.mid
	word_l.text = "[center]%s [color=#%s]%s[/color][color=#%s]%s[/color][color=#%s]%s[/color][/center]" % [r.pre, COL.word.to_html(false), r.stem, mc.to_html(false), m, COL.end.to_html(false), e]
	for i in end_box_row.get_child_count():   # the endings as they'd join on here (아 or 어 follows the vowel before it)
		(end_box_row.get_child(i) as Button).text = part_end(r, maxi(mid, 0), i)
	say_btn.disabled = mid < 0 or end < 0


func _say_it() -> void:
	if done_round or mid < 0 or end < 0: return
	done_round = true
	var r: Dictionary = order[n]
	var ok: bool = mid == r.mid and end == r.end
	if ok: right += 1
	var want: String = word(r, r.mid, r.end)
	var why := []
	if mid != r.mid: why.append({0: "It's happening now: nothing in the middle.", 1: "It already happened, and it's about you: past %s, no respect." % part_mid(r, 1), 2: "It's about someone above you, and it already happened: 으셨 (respect + past)."}[r.mid])
	if end != r.end: why.append(["Your handler's an old friend: casual.", "A guest: polite 요.", "The broker, business: formal 습니다."][r.end])
	note.text = ("Right: %s %s" % [r.pre, want]) if ok else ("Not quite. It's %s %s.  %s" % [r.pre, want, "  ".join(why)])
	note.modulate = Color(0.7, 1.0, 0.75) if ok else Color(1, 0.75, 0.5)
	mid = r.mid; end = r.end; _show(); say_btn.visible = false
	for j in 3:   # show the right parts, and lock them (they can't change colour under your finger now)
		var mb: Button = mid_box.get_child(j); mb.button_pressed = j == r.mid; mb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var eb: Button = end_box_row.get_child(j); eb.button_pressed = j == r.end; eb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_say("build/" + r.k)
	next_btn.visible = true


func _next() -> void:
	n += 1
	if n < order.size(): _round(); return
	play_box.visible = false; end_box.visible = true
	end_l.text = "%d of %d built right.\n%s" % [right, order.size(), "Clean work." if right == order.size() else ("Nearly." if right >= order.size() - 2 else "Keep at it: who's it about, and when?")]


func _say(clip: String) -> void:
	said.append(clip)
	if not clips.has(clip): clips[clip] = load("res://voice/%s.mp3" % clip)
	voice.stream = clips[clip]; voice.play()


# ---------------------------------------------------------------- tester (godot res://parts.tscn -- --partstest)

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
	print("== parts")
	var want := {"room": "찾았어", "looking": "찾으셨어요", "invite": "받았습니다", "sat": "앉으셨습니다", "week": "있어요", "eat": "먹어", "docs": "읽습니다", "hostread": "읽으셨어요", "drive": "받았어"}
	var all_ok := true
	for r in ROUNDS:
		if word(r, r.mid, r.end) != want[r.k] or not ResourceLoader.exists("res://voice/build/%s.mp3" % r.k): all_ok = false; print("   ", r.k, " built ", word(r, r.mid, r.end))
	_check(all_ok, "every round's parts join into the real word (찾+았+어 = 찾았어, 앉+으셨+습니다 = 앉으셨습니다…), and Eric says each one")
	_check(word(ROUNDS[0], 0, 1) == "찾아요" and word(ROUNDS[4], 1, 1) == "있었어요", "the parts follow the vowel: 찾아요 but 있었어요")
	_check(say_btn.disabled and mid_box.get_child_count() == 3 and end_box_row.get_child_count() == 3 and word_l.text.contains("___"), "a word with a blank, three middles, three endings; Say it waits till you've picked both")
	# no cheese: the parts are Korean only, and the card gives the situation, not the grammar
	var latin := RegEx.new(); latin.compile("[A-Za-z]")
	var btn_texts := mid_box.get_children().map(func(b): return b.text) + end_box_row.get_children().map(func(b): return b.text)
	_check(btn_texts.all(func(t): return latin.search(t) == null) and cue_l.text == "" and not to_l.text.contains("past") and not to_l.text.contains("respect") and not mean_l.text.contains("respect"), "no shortcuts: the parts are Korean only (%s), and nothing on the card says past or respect" % [btn_texts])
	var mids := {}; var ends := {}
	for r in ROUNDS: mids[r.mid] = mids.get(r.mid, 0) + 1; ends[r.end] = ends.get(r.end, 0) + 1
	_check(mids.size() == 3 and ends.size() == 3 and mids.values().all(func(c): return c >= 2) and ends.values().all(func(c): return c >= 2), "every middle and every ending is the answer in at least two rounds (no one button always wins)")
	_check(not legend.visible, "what the parts mean stays hidden unless you ask")
	help_btn.pressed.emit(); await get_tree().process_frame
	var texts := legend.find_children("*", "Label", true, false).map(func(l): return l.text)
	_check(legend.visible and texts.has("으셨") and texts.has("습니다") and texts.has("Speech style"), "? shows a panel of what each part means")
	await _shot("parts_help")
	(legend.find_children("*", "Button", true, false)[0] as Button).pressed.emit(); await get_tree().process_frame
	_check(not legend.visible, "Got it closes it")
	var pb: Button = mid_box.get_child(1)
	_check(pb.get_theme_color("font_hover_color") == pb.get_theme_color("font_color") and pb.get_theme_color("font_hover_pressed_color") == pb.get_theme_color("font_pressed_color"), "a part keeps its colour under your finger (no flicker)")
	var r0: Dictionary = order[0]
	(mid_box.get_child(r0.mid) as Button).pressed.emit(); (end_box_row.get_child(r0.end) as Button).pressed.emit(); await get_tree().process_frame
	_check(not say_btn.disabled and word_l.text.contains(r0.stem) and not word_l.text.contains("___"), "pick both: the word builds itself, in colour")
	await _shot("parts_built")
	say_btn.pressed.emit(); await get_tree().process_frame
	_check(right == 1 and note.text.begins_with("Right") and said.back() == "build/" + r0.k, "right: Eric says it")
	next_btn.pressed.emit(); await get_tree().process_frame
	var r1: Dictionary = order[1]
	(mid_box.get_child((r1.mid + 1) % 3) as Button).pressed.emit(); (end_box_row.get_child(r1.end) as Button).pressed.emit(); await get_tree().process_frame
	say_btn.pressed.emit(); await get_tree().process_frame
	_check(right == 1 and note.text.begins_with("Not quite") and note.text.contains(word(r1, r1.mid, r1.end)), "wrong middle: not quite, the right word, and why")
	var lit := []
	for j in 3: lit.append((mid_box.get_child(j) as Button).button_pressed); lit.append((end_box_row.get_child(j) as Button).button_pressed)
	_check(lit.count(true) == 2 and (mid_box.get_child(r1.mid) as Button).button_pressed and (end_box_row.get_child(r1.end) as Button).button_pressed and (mid_box.get_child(0) as Button).mouse_filter == Control.MOUSE_FILTER_IGNORE, "after: the right middle and ending stay lit, and can't be tapped")
	await _shot("parts_wrong")
	for i in order.size() - 2:
		next_btn.pressed.emit(); await get_tree().process_frame
		var r: Dictionary = order[n]
		(mid_box.get_child(r.mid) as Button).pressed.emit(); (end_box_row.get_child(r.end) as Button).pressed.emit(); say_btn.pressed.emit(); await get_tree().process_frame
	next_btn.pressed.emit(); await get_tree().process_frame
	_check(end_box.visible and end_l.text.begins_with("%d of 8 built right" % right), "after eight: your score (%s)" % end_l.text.split("\n")[0])
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)
