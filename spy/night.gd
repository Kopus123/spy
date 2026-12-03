extends Control
const Lines = preload("res://lines.gd")   # the Korean comes from spy/data/*.json
## Endings game 3: One night (하룻밤). Five tiny scenes, one evening: the doorman, Choi's assistant, the host, a guest,
## then the broker himself. Each says something; you reply, and the ending you pick decides how they take it. Too casual,
## the wrong tense, or respect for yourself: they start to wonder (three and you're blown). Get the broker right for the drive.

const TIME := 15.0                 # to answer before the silence gets awkward
const BLOWN := 3                   # this much suspicion and the night's over
static var SCENES: Array = Lines.data("night").scenes   # who · their line (and sound) · your three replies [text, what's wrong with it, Eric's sound] · how each lands
static var WHY: Dictionary = Lines.data("night").why
var n := 0
var sus := 0                       # suspicion
var t := 0.0
var live := false
var got_drive := false
var test := false
var voice: AudioStreamPlayer
var clips := {}
var said: Array = []
# screen
var step_l: Label
var sus_l: Label
var who_l: Label
var set_l: Label
var line_l: Label
var line_en: Label
var want_l: Label
var opt_box: VBoxContainer
var bar_back: ColorRect
var bar: ColorRect
var note: Label
var next_btn: Button
var play_box: VBoxContainer
var end_box: VBoxContainer
var end_l: Label


func _ready() -> void:
	test = "--nighttest" in OS.get_cmdline_user_args()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	voice = AudioStreamPlayer.new(); add_child(voice)
	var bg := ColorRect.new(); bg.color = Color(0.03, 0.04, 0.08); bg.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(bg)
	var c := CenterContainer.new(); c.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(c)
	play_box = VBoxContainer.new(); play_box.add_theme_constant_override("separation", 14); play_box.custom_minimum_size = Vector2(900, 0); c.add_child(play_box)
	var top := HBoxContainer.new(); play_box.add_child(top)
	var title := _label("하룻밤 · One night", 30); title.add_theme_color_override("font_color", Color(1, 0.85, 0.45)); title.size_flags_horizontal = Control.SIZE_EXPAND_FILL; title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; top.add_child(title)
	sus_l = _label("", 24); top.add_child(sus_l)
	step_l = _label("", 20); step_l.modulate = Color(0.7, 0.7, 0.75); play_box.add_child(step_l)
	set_l = _label("", 22); set_l.modulate = Color(0.75, 0.75, 0.8); set_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; set_l.custom_minimum_size = Vector2(900, 0); play_box.add_child(set_l)
	who_l = _label("", 32); who_l.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0)); play_box.add_child(who_l)
	var lrow := HBoxContainer.new(); lrow.alignment = BoxContainer.ALIGNMENT_CENTER; lrow.add_theme_constant_override("separation", 14); play_box.add_child(lrow)
	line_l = _label("", 40); lrow.add_child(line_l)
	var hear := Button.new(); hear.text = "▶"; hear.add_theme_font_size_override("font_size", 24); hear.custom_minimum_size = Vector2(60, 52); hear.pressed.connect(func(): _say(SCENES[n].clip)); lrow.add_child(hear)
	line_en = _label("", 20); line_en.modulate = Color(0.7, 0.7, 0.75); play_box.add_child(line_en)
	want_l = _label("", 22); want_l.modulate = Color(0.85, 0.85, 0.9); play_box.add_child(want_l)
	bar_back = ColorRect.new(); bar_back.color = Color(0.15, 0.15, 0.2); bar_back.custom_minimum_size = Vector2(0, 10); play_box.add_child(bar_back)
	bar = ColorRect.new(); bar.color = Color(1, 0.75, 0.3); bar.size = Vector2(0, 10); bar_back.add_child(bar)
	opt_box = VBoxContainer.new(); opt_box.add_theme_constant_override("separation", 10); play_box.add_child(opt_box)
	note = _label("", 24); note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; note.custom_minimum_size = Vector2(900, 0); play_box.add_child(note)
	next_btn = Button.new(); next_btn.text = "Next  →"; next_btn.add_theme_font_size_override("font_size", 26); next_btn.custom_minimum_size = Vector2(240, 70)
	next_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; next_btn.pressed.connect(_next); play_box.add_child(next_btn)
	end_box = VBoxContainer.new(); end_box.add_theme_constant_override("separation", 20); c.add_child(end_box)
	end_l = _label("", 32); end_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; end_l.custom_minimum_size = Vector2(800, 0); end_box.add_child(end_l)
	for b in [["Again", _start], ["Back to the menu", func(): get_tree().change_scene_to_file("res://menu.tscn")]]:
		var eb := Button.new(); eb.text = b[0]; eb.add_theme_font_size_override("font_size", 28); eb.custom_minimum_size = Vector2(380, 80); eb.pressed.connect(b[1])
		eb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; end_box.add_child(eb)
	var back := Button.new(); back.text = "Menu"; back.add_theme_font_size_override("font_size", 20); back.custom_minimum_size = Vector2(110, 48)
	back.position = Vector2(24, 20); back.pressed.connect(func(): get_tree().change_scene_to_file("res://menu.tscn")); add_child(back)
	_start()
	if test: _run_test()


func _label(s: String, size: int) -> Label:
	var l := Label.new(); l.text = s; l.add_theme_font_size_override("font_size", size); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; return l


func _start() -> void:
	n = 0; sus = 0; got_drive = false; end_box.visible = false; play_box.visible = true
	_scene()


func _sus_text() -> String:
	return "Suspicion " + "●".repeat(sus) + "○".repeat(BLOWN - sus)


func _scene() -> void:   # someone says something to you, and waits
	var s: Dictionary = SCENES[n]
	step_l.text = "Scene %d of %d" % [n + 1, SCENES.size()]; sus_l.text = _sus_text()
	set_l.text = s.set; who_l.text = s.who; line_l.text = s.line
	line_en.text = "(%s)" % SCENES[n].en[0]; want_l.text = "You want to say: \"%s\"" % SCENES[n].en[1]
	for x in opt_box.get_children(): opt_box.remove_child(x); x.queue_free()
	var opts: Array = s.opts.duplicate(); opts.shuffle()
	for o in opts:
		var b := Button.new(); b.text = o[0]; b.add_theme_font_size_override("font_size", 30); b.custom_minimum_size = Vector2(620, 70)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; b.pressed.connect(_reply.bind(o)); opt_box.add_child(b)
	note.text = "What do you say?"; note.modulate = Color(0.75, 0.75, 0.8)
	next_btn.visible = false; t = TIME; live = true
	_say(s.clip)


func _process(dt: float) -> void:
	if not live: return
	t -= dt
	bar.size = Vector2(bar_back.size.x * maxf(t, 0.0) / TIME, 10)
	bar.color = Color(1, 0.75, 0.3) if t > TIME * 0.33 else Color(1, 0.35, 0.3)
	if t <= 0.0: _reply(["", "silent", ""])


func _reply(o: Array) -> void:   # you say it; how they take it
	if not live: return
	live = false
	var s: Dictionary = SCENES[n]
	for x in opt_box.get_children(): opt_box.remove_child(x); x.queue_free()
	var kind: String = o[1]
	if o[2] != "": _say(o[2])
	var r: Array = s.react.get(kind, s.react.get("casual"))
	if kind == "silent": r = [s.react.casual[0], s.react.casual[1], "You say nothing. The silence gets awkward."]
	if kind == "ok":
		note.modulate = Color(0.7, 1.0, 0.75)
		if n == SCENES.size() - 1: got_drive = true
	else:
		sus += 1; note.modulate = Color(1, 0.75, 0.5)
	sus_l.text = _sus_text()
	var said_line: String = ("You: " + o[0] + "\n") if o[0] != "" else ""
	note.text = said_line + "%s: %s\n%s" % [s.who.split(" · ")[0], r[1], r[2]] + ("" if kind in ["ok", "silent"] else "\n(" + WHY[kind] + ")")
	_react_later(r[0], o[2] != "")
	next_btn.visible = true
	next_btn.text = "Next  →" if (n < SCENES.size() - 1 and sus < BLOWN) else "See how it went"


func _react_later(clip: String, after_you: bool) -> void:   # they answer once you've finished
	if after_you and not test:
		await voice.finished
		if not is_inside_tree(): return
	_say(clip)


func _next() -> void:
	if sus >= BLOWN or n >= SCENES.size() - 1: _end(); return
	n += 1; _scene()


func _end() -> void:
	play_box.visible = false; end_box.visible = true
	if sus >= BLOWN: end_l.text = "BLOWN.\nToo many people started to wonder about you. Security walks you out."
	elif got_drive: end_l.text = "You got the drive.\n%s" % ("Not one slip all night." if sus == 0 else "%d slip%s, but you got out with it." % [sus, "" if sus == 1 else "s"])
	else: end_l.text = "No deal.\nYou made it to the broker, but the last answer lost him."


func _say(clip: String) -> void:
	said.append(clip)
	if not clips.has(clip): clips[clip] = load("res://voice/%s.mp3" % clip)
	voice.stream = clips[clip]; voice.play()


# ---------------------------------------------------------------- tester (godot res://night.tscn -- --nighttest)

var _fails := 0
func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: _fails += 1


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://").path_join("../build/spy"); DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(nm + ".png"))


func _opt(kind: String) -> Button:
	for b in opt_box.get_children():
		if b.is_queued_for_deletion(): continue
		for o in SCENES[n].opts:
			if o[0] == b.text and o[1] == kind: return b
	return null


func _run_test() -> void:
	AudioServer.set_bus_mute(0, true)
	get_window().position = Vector2i(-3000, 60)
	await get_tree().process_frame
	print("== night")
	var ok := true
	for s in SCENES:
		if not ResourceLoader.exists("res://voice/%s.mp3" % s.clip): ok = false
		for k in s.react:
			if not ResourceLoader.exists("res://voice/%s.mp3" % s.react[k][0]): ok = false
		for o in s.opts:
			if o[2] != "" and not ResourceLoader.exists("res://voice/%s.mp3" % o[2]): ok = false
			if not s.react.has(o[1]): ok = false
		if s.opts.filter(func(o): return o[1] == "ok").size() != 1: ok = false
	_check(SCENES.all(func(s): return s.has("en") and s.en.size() == 2) and line_en.text != "" and want_l.text.contains(SCENES[0].en[1]), "every scene says what they said and what you want to say, in English")
	_check(ok, "five scenes: every line and reaction is voiced, one right reply each, and every wrong one has a reaction")
	_check(play_box.visible and live and said.back() == SCENES[0].clip and opt_box.get_child_count() == 3, "scene 1: the doorman asks, three replies, the clock running")
	await _shot("night_ask")
	_opt("ok").pressed.emit(); await get_tree().process_frame
	_check(sus == 0 and said.has("cover/a_name") and said.back() == "gala/doorman_dm_ok" and note.text.contains("확인됐습니다"), "the right ending: Eric says it, and the doorman lets you up")
	next_btn.pressed.emit(); await get_tree().process_frame
	_opt("casual").pressed.emit(); await get_tree().process_frame
	_check(sus == 1 and said.back() == "gala/assistant_x_cool" and note.text.contains("Too casual"), "too casual with the assistant: suspicion, her cold 아... 네., and why")
	await _shot("night_wrong")
	next_btn.pressed.emit(); await get_tree().process_frame
	t = 0.01; await get_tree().process_frame; await get_tree().process_frame
	_check(sus == 2 and note.text.contains("You say nothing"), "say nothing: that counts too")
	next_btn.pressed.emit(); await get_tree().process_frame
	_opt("respect").pressed.emit(); await get_tree().process_frame
	_check(sus == 3 and next_btn.text == "See how it went", "respect for yourself (못하세요): the third, and you're blown")
	next_btn.pressed.emit(); await get_tree().process_frame
	_check(end_box.visible and end_l.text.begins_with("BLOWN"), "blown: the night's over")
	_start(); await get_tree().process_frame
	for i in SCENES.size():
		_opt("ok").pressed.emit(); await get_tree().process_frame
		next_btn.pressed.emit(); await get_tree().process_frame
	_check(end_box.visible and got_drive and end_l.text.contains("Not one slip"), "all five right: you got the drive, not one slip")
	await _shot("night_end")
	_start(); await get_tree().process_frame
	for i in SCENES.size() - 1:
		_opt("ok").pressed.emit(); await get_tree().process_frame
		next_btn.pressed.emit(); await get_tree().process_frame
	_opt("tense").pressed.emit(); await get_tree().process_frame
	next_btn.pressed.emit(); await get_tree().process_frame
	_check(end_box.visible and not got_drive and end_l.text.begins_with("No deal"), "wrong with the broker at the end: no deal")
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)
