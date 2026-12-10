extends Control
const Lines = preload("res://core/lines.gd")   # the Korean comes from spy/data/intercept.json
const Progress = preload("res://minigames/progress.gd")   # your mistake log: weak endings come back more often
const HAND: FontFile = preload("res://fonts/NanumPenScript-Regular.ttf")   # your handwriting (Nanum Pen Script, OFL: fonts/OFL.txt)
## Endings game: Intercept (엿보기). Two scenes per phone.
## 1. Their office at night: their phone in your gloved hand, a conversation on its screen. Your handler names what
##    matters (a few keywords); tap a message to jot it in your notebook (it takes a moment; one at a time). Hold still
##    and the screen dims, then goes off and locks: swipe up, guess a 4-digit code (one in 10,000). The lift is coming
##    up: put the phone back on its charger before the door opens, or they walk in on you and that phone counts for nothing.
## 2. The safehouse: tonight's line on the cork board, a NOW pin and nothing else to go on. Drag notes onto the line
##    (tap a word for what it means: verbs in dictionary form, never the ending): before NOW, at NOW, or after, in the
##    order they happen. One or two bits of chit-chat on the board is fine; more and your handler sends it back.
##    Then two questions, then the reveal, endings lit up.

const W := 1280.0
const H := 720.0
const QUESTIONS := 2
const JUNK_OK := 2                 # chit-chat on the board your handler puts up with
const BOARD := Rect2(36, 26, 836, 448)
const CARD := Vector2(188, 74)
const LINE_Y := 118.0              # the red line, across the board
const NOW_X := 454.0               # the NOW pin
const NOW_BAND := 50.0             # this close to NOW counts as now
const LANES := [162.0, 258.0, 354.0]   # where cards hang below the line
const PAPER := Color(0.93, 0.9, 0.84)
const INK := Color(0.11, 0.1, 0.09)
const BLUE_INK := Color(0.12, 0.17, 0.33)
const PEN_RED := Color(0.7, 0.14, 0.12)
const GOLD := Color(1.0, 0.81, 0.29)
const GREEN := Color(0.3, 0.75, 0.35)
const LIFT_FROM := 30              # the floor the lift starts at; their office is on the top floor
const LIFT_TO := 42
const LIFT_TIME := 40.0            # seconds for the lift to come up
const DOOR_GRACE := 4.0            # it's arrived: this long until the door opens
const JOT_TIME := 1.8              # writing one message down
const DIM_AFTER := 15.0            # hold still this long and the screen dims (a warning)…
const OFF_AFTER := 20.0            # …it stays dim 5 s, then it sleeps, and locks
const PHONE_AT := Vector2(190, 120)   # the phone in your hand (it's tilted a little)
const CHARGER := Rect2(830, 530, 140, 120)
const NB := [Vector2(505, 545), Vector2(770, 522), Vector2(800, 712), Vector2(478, 722)]   # your notebook on their desk
const NB_ROWS := 8                 # written lines that fit on the page (older ones scroll off the top)
const NB_FONT := 25
const NB_WIDTH := 196.0
const DRAG_START := 12.0           # move this far and a press becomes a drag
var D: Dictionary
var phones: Array = []             # this game's two phones (from the data)
var p_at := 0
var texts: Array = []              # your notes on the board: {m, x (on the line, or -1), card, bubble, ok, why}
var sel := -1                      # the note being dragged
var stage_at := "place"            # brief · grab (the office) · caught · place · ask · seen
var grab: Array = []               # in the office: every message {m, jot (written down), bubble}
var jot_order: Array = []          # what you wrote, in the order you wrote it
var jotting := -1                  # the message being written down
var jot_t := 0.0
var idle := 0.0                    # since you last touched the phone (it dims, then locks)
var lock_at := ""                  # "" (unlocked) · off · swipe · code
var code := ""                     # their passcode
var typed := ""
var swipe_from := -1.0
var shake := 0.0
var lift_t := 0.0
var door_t := -1.0                 # the lift's here: until the door opens
var door_open := 0.0               # 0 shut … 1 open, someone in it
var back_on := false               # the phone's back on its charger
var noisy := false                 # your handler sent the board back: too much chit-chat
var bounces := 0
var hand_out: Array = []           # the glove (art/hand.json), in the phone's own coordinates
var hand_creases: Array = []
var knit: ImageTexture
var qs: Array = []                 # the handler's questions: {t (the note), opts, got (-1 until answered)}
var q_at := 0
var right := 0
var total := 0
var test := false
var clock := 0.0
var cork: ImageTexture
var grain: ImageTexture
var drag_i := -1                   # pressed on a note or card…
var drag_on := false               # …and moving it
var drag_from := Vector2.ZERO
var drag_at := Vector2.ZERO
var just_dropped := false
var note_size := 34

var stage: Control
var play_box: Control
var cards_box: Control             # the pinned cards, and the threads they hang from
var ghost: Control                 # the card in your hand, and where it'll hang
var bubbles: VBoxContainer         # your notes
var phone_who: Label
var banner: Label
var banner_sb: StyleBoxFlat
var look_l: Label                  # the sticky note: what the last word you tapped means
var send_btn: Button
var next_btn: Button
var result_l: RichTextLabel
var q_box: VBoxContainer
var q_l: Label
var q_grid: GridContainer
var title_l: Label
var end_box: Control
var end_l: Label
var office_box: Control            # scene 1
var office_bg: Control
var o_phone: Control
var o_bubbles: VBoxContainer
var o_dim: ColorRect
var o_lock: Control                # the screen off, the lock screen, the passcode
var o_pad: GridContainer
var o_banner: Label
var o_banner_sb: StyleBoxFlat
var o_title: Label
var o_keys: Label                  # what your handler wants: the keywords
var o_brief: Panel
var o_brief_l: Label
var o_go: Button
var o_next: Button
var o_caught: Label
var city: Array = []


func _ready() -> void:
	test = "--intercepttest" in OS.get_cmdline_user_args()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	D = Lines.data("intercept")
	_make_textures()
	var bg := Control.new(); bg.set_anchors_preset(Control.PRESET_FULL_RECT); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bg.draw.connect(_draw_room.bind(bg)); add_child(bg)
	stage = Control.new(); stage.size = Vector2(W, H); stage.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(stage)
	var desk := Control.new(); desk.size = Vector2(W, H); desk.mouse_filter = Control.MOUSE_FILTER_IGNORE; desk.draw.connect(_draw_desk.bind(desk)); stage.add_child(desk)
	play_box = Control.new(); play_box.size = Vector2(W, H); play_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; stage.add_child(play_box)
	_build_board(); _build_desk(); _build_notes()
	ghost = Control.new(); ghost.size = Vector2(W, H); ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE; ghost.draw.connect(_draw_ghost.bind(ghost)); play_box.add_child(ghost)
	_build_office()
	end_box = _build_end()
	var shade := Control.new(); shade.size = Vector2(W, H); shade.mouse_filter = Control.MOUSE_FILTER_IGNORE; shade.draw.connect(_draw_shade.bind(shade)); stage.add_child(shade)
	_start()
	if test: _run_test()


func _process(dt: float) -> void:
	clock += dt
	just_dropped = false
	var vp := get_viewport_rect().size
	stage.position = Vector2(vp.x / 2 - W / 2, vp.y / 2 - H / 2)
	if drag_on: ghost.queue_redraw()
	if stage_at == "grab": _grab_tick(dt)
	elif stage_at == "caught" and door_open < 1.0:
		door_open = minf(1.0, door_open + dt / 0.9); office_bg.queue_redraw()


func _input(ev: InputEvent) -> void:   # dragging a note (or a card) onto the line
	if drag_i < 0: return
	if ev is InputEventMouseMotion:
		drag_at = stage.get_local_mouse_position()
		if not drag_on and drag_at.distance_to(drag_from) > DRAG_START:
			drag_on = true; sel = drag_i; _refresh()
		if drag_on: ghost.queue_redraw(); cards_box.queue_redraw()
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and not ev.pressed:
		if drag_on: _drop(drag_i, stage.get_local_mouse_position()); just_dropped = true
		drag_i = -1; drag_on = false; sel = -1
		ghost.queue_redraw(); _refresh()


# ---------------------------------------------------------------- building it

func _label(s: String, size: int, col: Color) -> Label:
	var l := Label.new(); l.text = s; l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", col); l.mouse_filter = Control.MOUSE_FILTER_IGNORE; return l


func _box(col: Color, edge: Color, radius: int, border := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new(); s.bg_color = col; s.border_color = edge; s.set_border_width_all(border); s.set_corner_radius_all(radius); return s


func _paint(b: Button, col: Color) -> void:   # the same colour whatever the button's doing: no flicker
	for s in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]: b.add_theme_color_override(s, col)


func _flat(b: Button) -> void:
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]: b.add_theme_stylebox_override(st, StyleBoxEmpty.new())


func _make_textures() -> void:   # cork: brown flecks and pits; grain: film speckle over everything
	var rng := RandomNumberGenerator.new(); rng.seed = 31
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	for y in 256:
		for x in 256:
			var k := rng.randf()
			var c := Color(0.17, 0.12, 0.085)
			if k > 0.86: c = Color(0.27, 0.19, 0.12)
			elif k > 0.7: c = Color(0.21, 0.15, 0.1)
			elif k < 0.08: c = Color(0.08, 0.055, 0.04)
			img.set_pixel(x, y, c)
	cork = ImageTexture.create_from_image(img)
	var g := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128: g.set_pixel(x, y, Color(1, 0.94, 0.82, rng.randf() * 0.5) if rng.randf() > 0.5 else Color(0, 0, 0, rng.randf() * 0.6))
	grain = ImageTexture.create_from_image(g)


func _build_board() -> void:
	var board := Control.new(); board.position = BOARD.position; board.size = BOARD.size; board.mouse_filter = Control.MOUSE_FILTER_IGNORE; board.draw.connect(_draw_board.bind(board)); play_box.add_child(board)
	cards_box = Control.new(); cards_box.size = Vector2(W, H); cards_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; cards_box.draw.connect(_draw_threads.bind(cards_box)); play_box.add_child(cards_box)


func _build_desk() -> void:
	title_l = _label("", 14, Color(0.56, 0.5, 0.45)); title_l.position = Vector2(40, 488); play_box.add_child(title_l)
	banner = _label("", 24, Color(0.1, 0.08, 0.05)); banner.position = Vector2(40, 514); banner.size = Vector2(560, 50); banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner_sb = _box(GOLD, GOLD, 4); banner_sb.content_margin_left = 16; banner_sb.shadow_color = Color(0, 0, 0, 0.5); banner_sb.shadow_size = 8; banner_sb.shadow_offset = Vector2(0, 4)
	banner.add_theme_stylebox_override("normal", banner_sb); play_box.add_child(banner)
	look_l = _label("", 22, Color(0.17, 0.14, 0.09)); look_l.position = Vector2(616, 484); look_l.size = Vector2(262, 0); look_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; look_l.rotation = deg_to_rad(2)
	var ls := _box(Color(0.91, 0.85, 0.54), Color(0.91, 0.85, 0.54), 2); ls.content_margin_left = 12; ls.content_margin_right = 12; ls.content_margin_top = 10; ls.content_margin_bottom = 10; ls.shadow_color = Color(0, 0, 0, 0.5); ls.shadow_size = 6; ls.shadow_offset = Vector2(0, 4)
	look_l.add_theme_stylebox_override("normal", ls); play_box.add_child(look_l)
	result_l = RichTextLabel.new(); result_l.bbcode_enabled = true; result_l.fit_content = true; result_l.scroll_active = false; result_l.position = Vector2(40, 574); result_l.size = Vector2(570, 140)
	result_l.add_theme_font_size_override("normal_font_size", 17); result_l.add_theme_font_size_override("bold_font_size", 17); result_l.add_theme_color_override("default_color", Color(0.85, 0.8, 0.72)); result_l.mouse_filter = Control.MOUSE_FILTER_IGNORE; play_box.add_child(result_l)
	q_box = VBoxContainer.new(); q_box.position = Vector2(40, 574); q_box.size = Vector2(570, 120); q_box.add_theme_constant_override("separation", 6); play_box.add_child(q_box)
	q_l = _label("", 18, Color(0.95, 0.9, 0.8)); q_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; q_l.custom_minimum_size = Vector2(570, 0); q_box.add_child(q_l)
	q_grid = GridContainer.new(); q_grid.columns = 2; q_grid.add_theme_constant_override("h_separation", 8); q_grid.add_theme_constant_override("v_separation", 6); q_box.add_child(q_grid)
	send_btn = _desk_button("SEND TO HANDLER  ▸", Vector2(630, 656)); send_btn.pressed.connect(_send); play_box.add_child(send_btn)
	next_btn = _desk_button("NEXT PHONE  ▸", Vector2(630, 656)); next_btn.pressed.connect(_next); play_box.add_child(next_btn)
	var back := Button.new(); back.text = "MENU"; back.add_theme_font_size_override("font_size", 16); back.position = Vector2(1164, 8); back.size = Vector2(100, 36)
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://gui/menu.tscn")); play_box.add_child(back)


func _desk_button(s: String, at: Vector2) -> Button:
	var b := Button.new(); b.text = s; b.add_theme_font_size_override("font_size", 22); b.position = at; b.size = Vector2(240, 54)
	for st in ["normal", "hover", "focus"]:
		var sb := _box(Color(0.94, 0.9, 0.82), Color(0.94, 0.9, 0.82), 3); sb.shadow_color = Color(0, 0, 0, 0.6); sb.shadow_size = 10; sb.shadow_offset = Vector2(0, 6); b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("pressed", _box(Color(0.85, 0.8, 0.7), Color(0.85, 0.8, 0.7), 3))
	b.add_theme_stylebox_override("disabled", _box(Color(0.3, 0.27, 0.23), Color(0.3, 0.27, 0.23), 3)); _paint(b, INK); b.add_theme_color_override("font_disabled_color", Color(0.55, 0.5, 0.44))
	return b


func _build_notes() -> void:   # your notebook, open on the desk: what you jotted in their office
	var ph := Panel.new(); ph.position = Vector2(892, 56); ph.size = Vector2(352, 648); ph.mouse_filter = Control.MOUSE_FILTER_IGNORE; ph.rotation = deg_to_rad(1.5)
	var ps := _box(Color(0.91, 0.88, 0.8), Color(0.75, 0.7, 0.6), 3, 1); ps.shadow_color = Color(0, 0, 0, 0.7); ps.shadow_size = 22; ps.shadow_offset = Vector2(6, 12); ph.add_theme_stylebox_override("panel", ps); play_box.add_child(ph)
	var lines := Control.new(); lines.size = ph.size; lines.mouse_filter = Control.MOUSE_FILTER_IGNORE; lines.draw.connect(_draw_notes.bind(lines)); ph.add_child(lines)
	phone_who = _label("", 20, BLUE_INK); phone_who.position = Vector2(46, 26); phone_who.size = Vector2(290, 30); ph.add_child(phone_who)
	var sub := _label("YOUR NOTES", 12, Color(0.55, 0.5, 0.42)); sub.position = Vector2(46, 8); ph.add_child(sub)
	bubbles = VBoxContainer.new(); bubbles.position = Vector2(40, 66); bubbles.size = Vector2(300, 580); bubbles.add_theme_constant_override("separation", 6); ph.add_child(bubbles)


func _build_end() -> Control:
	var e := Panel.new(); e.position = Vector2(300, 150); e.size = Vector2(680, 400)
	var es := _box(PAPER, PAPER, 3); es.shadow_color = Color(0, 0, 0, 0.7); es.shadow_size = 30; e.add_theme_stylebox_override("panel", es); stage.add_child(e)
	var v := VBoxContainer.new(); v.position = Vector2(50, 40); v.size = Vector2(580, 320); v.add_theme_constant_override("separation", 14); e.add_child(v)
	v.add_child(_label("REPORT TO HANDLER", 16, PEN_RED))
	end_l = _label("", 30, INK); end_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; end_l.custom_minimum_size = Vector2(580, 0); v.add_child(end_l)
	var wl := _label("", 18, PEN_RED); wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; wl.custom_minimum_size = Vector2(580, 0); v.add_child(wl); e.set_meta("weak", wl)   # (your weak endings, if any)
	for b in [["AGAIN", _start], ["BACK TO THE MENU", func(): get_tree().change_scene_to_file("res://gui/menu.tscn")]]:
		var eb := _desk_button(b[0], Vector2.ZERO); eb.custom_minimum_size = Vector2(360, 66); eb.pressed.connect(b[1]); v.add_child(eb)
	e.visible = false
	return e


# ---------------------------------------------------------------- the game

func _kind(t: Dictionary) -> Array:   # [label, before/now/later, ending, meaning]
	return D.kinds[t.m.kind]


func _is_story(m: Dictionary) -> bool:   # about the deal (the rest is chit-chat)
	return m.has("kind")


func _story_n() -> int:
	return phones[p_at].msgs.filter(func(m): return _is_story(m)).size()


func _before(m: Dictionary) -> Array:   # every message that has to come before this one (and what those depend on)
	var by := {}
	for x in phones[p_at].msgs: by[x.id] = x
	var out := []
	var todo: Array = m.get("after", []).duplicate()
	while not todo.is_empty():
		var a = todo.pop_back()
		if a in out or not by.has(a): continue
		out.append(a); todo.append_array(by[a].get("after", []))
	return out


func _start() -> void:   # two of the phones, in a random order
	phones = Progress.pick(D.phones, 2, func(ph): return ph.msgs.filter(func(m): return m.has("kind")).map(func(m): return m.kind))   # (the phones with your weak endings more often)
	p_at = 0; right = 0; total = 0
	end_box.visible = false
	_phone()


func _phone() -> void:   # their office: your handler's briefing, then their phone in your hand and the lift on its way up
	var ph: Dictionary = phones[p_at]
	o_title.text = "엿보기 // INTERCEPT · %s's phone · %d / %d" % [ph.who.split(" · ")[0], p_at + 1, phones.size()]
	for x in o_bubbles.get_children(): o_bubbles.remove_child(x); x.queue_free()
	grab = []; jot_order = []
	for m in ph.msgs:
		var g := {"m": m, "jot": false, "bubble": null}
		grab.append(g)
		g.bubble = _o_bubble(grab.size() - 1); o_bubbles.add_child(g.bubble)
	(o_phone.get_meta("who") as Label).text = ph.to
	jotting = -1; jot_t = 0.0; idle = 0.0; lift_t = 0.0; door_t = -1.0; door_open = 0.0; back_on = false
	lock_at = ""; typed = ""; shake = 0.0; code = "%04d" % (randi() % 10000)
	var keys: Array = ph.keys.map(func(k): return "%s (%s)" % [k[0], k[1]])
	o_keys.text = "LOOK FOR:   " + "   ·   ".join(keys)
	o_brief_l.text = "HANDLER: That's %s's phone (%s). Someone's coming up in the lift: floor %d now, here at %d.\n\nWrite down only what's about the deal. Look for:\n%s\n\nSkip the chit-chat. Put the phone back on its charger before the door opens." % [ph.who.split(" · ")[0], ph.who.split(" · ")[1], LIFT_FROM, LIFT_TO, "    ".join(keys)]
	o_phone.visible = true; o_caught.visible = false; o_next.visible = false; o_brief.visible = true
	stage_at = "brief"
	office_box.visible = true; play_box.visible = false; end_box.visible = false
	_o_refresh(); _lock_refresh(); office_bg.queue_redraw()


func _go() -> void:   # briefing read: the lift starts up
	if stage_at != "brief": return
	o_brief.visible = false; stage_at = "grab"; idle = 0.0
	_o_refresh()


func _to_board() -> void:   # back at the safehouse: pin what you wrote down
	var ph: Dictionary = phones[p_at]
	office_box.visible = false; play_box.visible = true
	phone_who.text = ph.who.split(" · ")[0] + " ↔ " + ph.to
	title_l.text = "엿보기 // INTERCEPT · PHONE %d / %d · %s" % [p_at + 1, phones.size(), ph.who]
	for x in bubbles.get_children(): bubbles.remove_child(x); x.queue_free()
	for x in cards_box.get_children(): cards_box.remove_child(x); x.queue_free()
	texts = []
	for gi in jot_order: texts.append({"m": grab[gi].m, "x": -1.0, "card": null, "bubble": null, "ok": false, "why": ""})
	note_size = _fit_notes()
	for i in texts.size():
		texts[i].bubble = _bubble(i); bubbles.add_child(texts[i].bubble)
	sel = -1; drag_i = -1; drag_on = false; noisy = false; bounces = 0
	stage_at = "place"; qs = []; q_at = 0
	look_l.add_theme_font_size_override("font_size", 22)
	if texts.is_empty():   # nothing written down: nothing to pin
		look_l.text = ""; result_l.text = "[b]Your notebook's empty.[/b] Nothing to go on from this phone."; q_box.visible = false
		total += _story_n() + QUESTIONS
		stage_at = "seen"; send_btn.visible = false; next_btn.visible = true
		next_btn.text = "NEXT PHONE  ▸" if p_at < phones.size() - 1 else "REPORT  ▸"
		_refresh(); return
	look_l.text = "Tap a word for what it means."
	result_l.text = ""; q_box.visible = false
	send_btn.visible = true; next_btn.visible = false
	_refresh()


func _fit_notes() -> int:   # the biggest handwriting that gets every note on the page
	for size in [30, 28, 26, 24, 22]:
		var h := 0.0
		for t in texts:
			var w := 0.0
			for wd in t.m.words: w += get_theme_default_font().get_string_size(wd[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 16.0 + size * 0.3
			h += ceilf(w / 296.0) * size * 1.45 + 6.0
		if h <= 570.0: return size
	return 22


func _bubble(i: int) -> Control:   # one note, in your handwriting: tap a word for its meaning, drag it onto the line
	var m: Dictionary = texts[i].m
	var pc := PanelContainer.new()
	var flow := HFlowContainer.new(); flow.add_theme_constant_override("h_separation", int(note_size * 0.3)); flow.add_theme_constant_override("v_separation", 0); pc.add_child(flow)
	for w in m.words:
		var b := Button.new(); b.text = w[0]; b.add_theme_font_size_override("font_size", note_size); _flat(b); _paint(b, BLUE_INK)
		b.button_down.connect(_arm.bind(i)); b.pressed.connect(_pick.bind(i, w)); flow.add_child(b)
	return pc


func _pick(i: int, w: Array) -> void:   # what that word means
	if just_dropped or drag_on: return
	look_l.add_theme_font_size_override("font_size", 22)
	look_l.text = "%s\n= %s" % [w[0], w[1]]


func _arm(i: int) -> void:   # pressed on a note or a card: a drag if you move
	if stage_at != "place": return
	drag_i = i; drag_on = false
	drag_from = stage.get_local_mouse_position(); drag_at = drag_from


func _drop(i: int, at: Vector2) -> void:   # let go: on the board it hangs there; anywhere else it comes off
	var t: Dictionary = texts[i]
	if BOARD.grow(-8).has_point(at):
		t.x = clampf(at.x, BOARD.position.x + 30, BOARD.end.x - 30)
	else:
		t.x = -1.0
		if t.card: cards_box.remove_child(t.card); t.card.queue_free(); t.card = null
	if noisy and _junk_on() <= JUNK_OK: noisy = false
	_layout_cards(); _refresh()


func _junk_on() -> int:
	return texts.filter(func(t): return t.x >= 0 and not _is_story(t.m)).size()


func _slots(xs: Dictionary) -> Dictionary:   # where each card hangs: below its spot, in the first lane where it covers nothing (slid along if it must)
	var placed := []
	var out := {}
	var order: Array = xs.keys(); order.sort_custom(func(a, b): return xs[a] < xs[b])
	for i in order:
		var want := clampf(float(xs[i]) - CARD.x / 2, BOARD.position.x + 16, BOARD.end.x - 16 - CARD.x)
		var best := Vector2(want, 0); var best_d := INF
		for k in LANES.size():
			for step in range(0, 80):
				var found := false
				for sgn in [1.0, -1.0]:
					var x: float = want + sgn * step * 10.0
					if x < BOARD.position.x + 16 or x > BOARD.end.x - 16 - CARD.x: continue
					if placed.any(func(r): return r.y == k and absf(r.x - x) < CARD.x + 8): continue
					var dd: float = absf(x - want) + k * 40.0
					if dd < best_d: best_d = dd; best = Vector2(x, k)
					found = true
				if found: break
		placed.append(best)
		out[i] = Vector2(best.x, LANES[int(best.y)])
	return out


func _layout_cards() -> void:
	var xs := {}
	for i in texts.size():
		if texts[i].x >= 0: xs[i] = texts[i].x
	var at := _slots(xs)
	for i in at:
		var t: Dictionary = texts[i]
		if t.card == null:
			t.card = _card(i); cards_box.add_child(t.card)
		t.card.position = at[i]
		t.card.rotation = deg_to_rad([-2.0, 1.5, 2.5, -1.0, 1.0, -2.5][i % 6])
	cards_box.queue_redraw()


func _ghost_slot() -> Vector2:   # where the card you're dragging would hang (or -1s: off the board, it comes off)
	if not BOARD.grow(-8).has_point(drag_at): return Vector2(-1, -1)
	var xs := {}
	for i in texts.size():
		if texts[i].x >= 0 and i != sel: xs[i] = texts[i].x
	xs[sel] = clampf(drag_at.x, BOARD.position.x + 30, BOARD.end.x - 30)
	return _slots(xs)[sel]


func _card(i: int) -> Control:   # an index card with the note on it, hanging from the line (drag it to move it, or off the board)
	var t: Dictionary = texts[i]
	var b := Button.new(); b.size = CARD; b.custom_minimum_size = CARD
	b.button_down.connect(_arm.bind(i))
	var tx := RichTextLabel.new(); tx.bbcode_enabled = true; tx.scroll_active = false; tx.position = Vector2(10, 14); tx.size = CARD - Vector2(20, 18); tx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tx.add_theme_font_size_override("normal_font_size", 18); tx.add_theme_color_override("default_color", INK); tx.text = _said(t.m); b.add_child(tx); b.set_meta("text", tx)
	var pin := Control.new(); pin.position = Vector2(CARD.x / 2, 0); pin.mouse_filter = Control.MOUSE_FILTER_IGNORE; pin.draw.connect(_draw_pin.bind(pin, i)); b.add_child(pin)
	return b


func _said(m: Dictionary, lit := false) -> String:   # the message; afterwards, its ending lit up
	var s := " ".join(m.words.map(func(w): return w[0]))
	if not lit or not m.has("mark"): return s
	var bare := s.trim_suffix(".")
	var at := bare.rfind(m.mark)
	if at < 0: return s
	return "%s[color=#b3241f][u]%s[/u][/color]%s" % [bare.substr(0, at), m.mark, s.substr(at + m.mark.length())]


func _side(x: float) -> String:
	if absf(x - NOW_X) <= NOW_BAND: return "now"
	return "before" if x < NOW_X else "later"


func _refresh() -> void:   # the notes, the cards, the banner, the buttons: what to do now
	for i in texts.size():
		var t: Dictionary = texts[i]
		var placed: bool = t.x >= 0
		var sb := _box(Color(1.0, 0.85, 0.35, 0.45) if i == sel else Color(0, 0, 0, 0), Color(0.75, 0.55, 0.1), 3, 2 if i == sel else 0)
		sb.content_margin_left = 4; sb.content_margin_right = 4
		(t.bubble as PanelContainer).add_theme_stylebox_override("panel", sb)
		t.bubble.modulate.a = 0.35 if placed and i != sel else 1.0
		if t.card:
			var cs := _box(PAPER, GOLD, 1, 4 if i == sel else 0); cs.shadow_color = Color(0, 0, 0, 0.55); cs.shadow_size = 8; cs.shadow_offset = Vector2(2, 6)
			for st in ["normal", "hover", "pressed", "focus", "disabled"]: t.card.add_theme_stylebox_override(st, cs)
			t.card.modulate.a = 0.3 if i == sel and drag_on else 1.0
			for c in t.card.get_children(): c.queue_redraw()
	var pinned := texts.filter(func(t): return t.x >= 0).size()
	send_btn.disabled = pinned == 0 or stage_at != "place"
	var s := ""; var col := GOLD
	if stage_at == "seen":
		s = "%d of %d right  ·  NEXT  →" % [_got_here(), _story_n() + QUESTIONS]; col = Color(0.55, 0.85, 0.55)
	elif stage_at == "ask": s = "4   Your handler's asking (%d of %d)" % [q_at + 1, qs.size()]
	elif drag_on: s = "2   Let go on the line: before NOW, at NOW, or after"
	elif noisy: s = "Too much chit-chat: drag some off the board"; col = Color(1, 0.5, 0.36)
	elif pinned > 0: s = "3   Pinned what matters? Send it in  →"
	else: s = "1   Drag a note onto the line"
	banner.text = s; banner_sb.bg_color = col; banner_sb.border_color = col
	ghost.queue_redraw()


func _got_here() -> int:
	return texts.filter(func(t): return t.x >= 0 and _is_story(t.m) and t.ok).size() + qs.filter(func(q): return q.got == q.opts.find(_kind(q.t)[0])).size()


func _send() -> void:   # in it goes; first the handler's questions, then what you got right
	var on := texts.filter(func(t): return t.x >= 0)
	if stage_at != "place" or on.is_empty(): return
	if _junk_on() > JUNK_OK:   # they can't follow it for the chit-chat
		bounces += 1; noisy = true
		result_l.text = "[b]HANDLER:[/b] \"Too much noise. I can't follow this. Take the chit-chat off the board.\""
		_refresh(); return
	noisy = false; result_l.text = ""
	var ids := {}
	for t in on: ids[t.m.id] = t
	for t in on:
		if not _is_story(t.m): t.ok = true; t.why = ""; continue
		var want: String = _kind(t)[1]
		t.ok = _side(t.x) == want
		t.why = "" if t.ok else {"before": "goes before NOW", "now": "is happening now", "later": "goes after NOW"}[want]
		for a in _before(t.m):   # in order: after everything it depends on
			if ids.has(a) and ids[a].x >= t.x:
				t.ok = false; t.why = "comes after %s" % ids[a].m.ask
	var pool := on.filter(func(t): return _is_story(t.m)); pool.shuffle()
	pool.sort_custom(func(a, b): return (a.m.kind == "did") and not (b.m.kind == "did"))   # (not always the easy kind)
	pool.reverse()
	for t in pool.slice(0, mini(QUESTIONS, pool.size())):
		var labels: Array = D.kinds.values().map(func(k): return k[0])
		labels.erase(_kind(t)[0]); labels.shuffle()
		var opts: Array = [_kind(t)[0]] + labels.slice(0, 3); opts.shuffle()
		qs.append({"t": t, "opts": opts, "got": -1})
	send_btn.visible = false
	if qs.is_empty(): _reveal(); return
	stage_at = "ask"; q_at = 0
	_ask()


func _ask() -> void:   # one question: what about one of the things they said?
	var q: Dictionary = qs[q_at]
	q_box.visible = true; result_l.text = ""
	q_l.text = "HANDLER: \"About %s. What's the story?\"" % q.t.m.ask
	for x in q_grid.get_children(): q_grid.remove_child(x); x.queue_free()
	for k in q.opts.size():
		var b := _desk_button(q.opts[k], Vector2.ZERO); b.custom_minimum_size = Vector2(280, 44); b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(_answer.bind(k)); q_grid.add_child(b)
	_refresh()


func _answer(k: int) -> void:
	if stage_at != "ask": return
	qs[q_at].got = k
	q_at += 1
	if q_at < qs.size(): _ask(); return
	_reveal()


func _reveal() -> void:   # the pins go green or red, the endings light up, and what each one means
	stage_at = "seen"
	q_box.visible = false
	for t in texts:
		if t.card: (t.card.get_meta("text") as RichTextLabel).text = _said(t.m, true)
	for t in texts.filter(func(t): return t.x >= 0 and _is_story(t.m)): Progress.note(t.m.kind, t.ok)   # your mistake log
	for q in qs: Progress.note(q.t.m.kind, q.got == q.opts.find(_kind(q.t)[0]))
	var here := _got_here()
	var n := _story_n() + QUESTIONS
	right += here; total += n
	var lines := []   # the key, on the sticky note: each ending here, and what it means
	for k in D.kinds:
		if texts.any(func(t): return t.x >= 0 and t.m.get("kind", "") == k): lines.append("%s = %s" % [D.kinds[k][2], D.kinds[k][4]])
	look_l.add_theme_font_size_override("font_size", 17)
	look_l.text = "\n".join(lines)
	var on_ids := texts.filter(func(t): return t.x >= 0).map(func(t): return t.m.id)
	var never: Array = phones[p_at].msgs.filter(func(m): return _is_story(m) and not m.id in on_ids).map(func(m): return m.ask)
	var head := "[b]%d of %d right.[/b]" % [here, n]
	if not never.is_empty(): head += "  Never made the board: %s." % ", ".join(never)
	for w in texts.filter(func(t): return t.x >= 0 and not t.ok): head += "\n[color=#ff8a7a]✗[/color] %s %s." % [_said(w.m), w.why]
	for q in qs.filter(func(q): return q.got != q.opts.find(_kind(q.t)[0])): head += "\n[color=#ff8a7a]✗[/color] %s: %s." % [_cap(q.t.m.ask), _kind(q.t)[0].to_lower()]
	result_l.text = head
	next_btn.visible = true
	next_btn.text = "NEXT PHONE  ▸" if p_at < phones.size() - 1 else "REPORT  ▸"
	_refresh()


func _cap(s: String) -> String:
	return s.substr(0, 1).to_upper() + s.substr(1)


func _next() -> void:
	p_at += 1
	if p_at < phones.size(): _phone(); return
	play_box.visible = false; office_box.visible = false; end_box.visible = true
	end_l.text = "%d of %d right.\n%s" % [right, total, "Perfect read. Your handler knows exactly where everyone stands." if right == total else ("Good enough to act on." if right >= total - 3 else "Your handler's not sure what to believe.")]
	(end_box.get_meta("weak") as Label).text = Progress.weak_line()


# ---------------------------------------------------------------- scene 1: their office

func _build_office() -> void:
	var f := FileAccess.open("res://art/hand.json", FileAccess.READ)
	var hd: Dictionary = JSON.parse_string(f.get_as_text()) if f else {}
	for key in ["outline", "creases"]:
		for flat in hd.get(key, []):
			var pts := PackedVector2Array()
			for k in range(0, flat.size(), 2): pts.append(Vector2(flat[k], flat[k + 1]))
			(hand_out if key == "outline" else hand_creases).append(pts)
	var kimg := Image.create(8, 8, false, Image.FORMAT_RGBA8)   # the glove's knit
	for y in 8:
		for x in 8: kimg.set_pixel(x, y, Color(1, 1, 1, 0.07) if (x + y) % 4 == 0 else (Color(0, 0, 0, 0.18) if (x + y) % 4 == 2 else Color(0, 0, 0, 0)))
	knit = ImageTexture.create_from_image(kimg)
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	for spec in [[0, 290, 60, true], [70, 260, 50, true], [150, 300, 70, true], [260, 250, 55, true], [380, 280, 80, true], [470, 240, 50, true], [560, 300, 60, true], [640, 270, 60, true],
			[20, 210, 95, false], [140, 300, 80, false], [240, 170, 105, false], [380, 230, 90, false], [490, 150, 85, false], [600, 220, 100, false]]:
		var lit := []
		var far: bool = spec[3]
		var gx := 7 if far else 11; var gy := 8 if far else 13
		var y: int = spec[1] + 10
		while y < 460:
			var x: int = spec[0] + 6
			while x < spec[0] + spec[2] - 8:
				if rng.randf() < (0.22 if far else 0.3): lit.append([Vector2(x, y), [Color(1, 0.81, 0.54), Color(1, 0.85, 0.63), Color(0.73, 0.82, 1.0)][rng.randi() % 3]])
				x += gx
			y += gy
		city.append({"r": Rect2(spec[0], spec[1], spec[2], 470 - spec[1]), "far": far, "lit": lit, "mast": rng.randf() < 0.5})
	office_box = Control.new(); office_box.size = Vector2(W, H); office_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; stage.add_child(office_box)
	office_bg = Control.new(); office_bg.size = Vector2(W, H); office_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; office_bg.draw.connect(_draw_office.bind(office_bg)); office_box.add_child(office_bg)
	var put := Button.new(); put.position = CHARGER.position; put.size = CHARGER.size; _flat(put); put.pressed.connect(_put_back); office_box.add_child(put)
	o_phone = Control.new(); o_phone.position = PHONE_AT; o_phone.size = Vector2(260, 520); o_phone.rotation = deg_to_rad(-4); o_phone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	o_phone.draw.connect(_draw_o_phone.bind(o_phone)); office_box.add_child(o_phone)
	var who := _label("", 17, Color(0.93, 0.95, 0.96)); who.position = Vector2(12, 20); who.size = Vector2(236, 24); who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; o_phone.add_child(who); o_phone.set_meta("who", who)
	var sub := _label("messages", 10, Color(0.42, 0.46, 0.51)); sub.position = Vector2(12, 44); sub.size = Vector2(236, 14); sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; o_phone.add_child(sub)
	o_bubbles = VBoxContainer.new(); o_bubbles.position = Vector2(20, 72); o_bubbles.size = Vector2(222, 428); o_bubbles.add_theme_constant_override("separation", 6); o_phone.add_child(o_bubbles)
	o_dim = ColorRect.new(); o_dim.position = Vector2(12, 12); o_dim.size = Vector2(236, 496); o_dim.color = Color(0, 0, 0, 0); o_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE; o_phone.add_child(o_dim)
	o_lock = Control.new(); o_lock.position = Vector2(12, 12); o_lock.size = Vector2(236, 496); o_lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	o_lock.draw.connect(_draw_lock.bind(o_lock)); o_lock.gui_input.connect(_lock_input); o_phone.add_child(o_lock)
	o_pad = GridContainer.new(); o_pad.columns = 3; o_pad.position = Vector2(22, 196); o_pad.add_theme_constant_override("h_separation", 10); o_pad.add_theme_constant_override("v_separation", 8); o_lock.add_child(o_pad)
	for d in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "⌫"]:
		var b := Button.new(); b.text = d; b.custom_minimum_size = Vector2(56, 52); b.add_theme_font_size_override("font_size", 26); _paint(b, Color(0.95, 0.96, 1))
		for st in ["normal", "hover", "focus", "disabled"]: b.add_theme_stylebox_override(st, _box(Color(1, 1, 1, 0.1 if d != "" else 0.0), Color(0, 0, 0), 26))
		b.add_theme_stylebox_override("pressed", _box(Color(1, 1, 1, 0.3), Color(0, 0, 0), 26))
		b.disabled = d == ""; b.pressed.connect(_digit.bind(d)); o_pad.add_child(b)
	var hand := Control.new(); hand.size = o_phone.size; hand.mouse_filter = Control.MOUSE_FILTER_IGNORE; hand.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED; hand.draw.connect(_draw_hand.bind(hand)); o_phone.add_child(hand)
	o_title = _label("", 13, Color(0.49, 0.53, 0.58)); o_title.position = Vector2(24, 694); office_box.add_child(o_title)
	o_banner = _label("", 22, Color(0.08, 0.07, 0.04)); o_banner.position = Vector2(24, 12)
	o_banner_sb = _box(GOLD, GOLD, 2); o_banner_sb.content_margin_left = 16; o_banner_sb.content_margin_right = 16; o_banner_sb.content_margin_top = 8; o_banner_sb.content_margin_bottom = 8; o_banner_sb.shadow_color = Color(0, 0, 0, 0.6); o_banner_sb.shadow_size = 10
	o_banner.add_theme_stylebox_override("normal", o_banner_sb); office_box.add_child(o_banner)
	o_keys = _label("", 18, Color(0.95, 0.88, 0.7)); o_keys.position = Vector2(24, 68)
	var ks := _box(Color(0.03, 0.03, 0.04, 0.85), Color(0.4, 0.32, 0.18), 2, 1); ks.content_margin_left = 12; ks.content_margin_right = 12; ks.content_margin_top = 4; ks.content_margin_bottom = 4
	o_keys.add_theme_stylebox_override("normal", ks); office_box.add_child(o_keys)
	o_caught = _label("CAUGHT\nThe door opened with their phone still in your hand.", 30, Color(1, 0.86, 0.82)); o_caught.position = Vector2(60, 230); o_caught.size = Vector2(620, 170)
	o_caught.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; o_caught.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; o_caught.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var cs := _box(Color(0.45, 0.05, 0.04, 0.92), Color(0.9, 0.2, 0.15), 4, 3); cs.shadow_color = Color(0, 0, 0, 0.7); cs.shadow_size = 30; o_caught.add_theme_stylebox_override("normal", cs); office_box.add_child(o_caught)
	o_next = _desk_button("NEXT PHONE  ▸", Vector2(250, 420)); o_next.pressed.connect(_next); office_box.add_child(o_next)
	o_brief = Panel.new(); o_brief.position = Vector2(290, 130); o_brief.size = Vector2(700, 420)
	var bs := _box(PAPER, PAPER, 3); bs.shadow_color = Color(0, 0, 0, 0.75); bs.shadow_size = 30; o_brief.add_theme_stylebox_override("panel", bs); office_box.add_child(o_brief)
	o_brief_l = _label("", 21, INK); o_brief_l.position = Vector2(40, 28); o_brief_l.size = Vector2(620, 290); o_brief_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; o_brief.add_child(o_brief_l)
	o_go = _desk_button("GO  ▸", Vector2(230, 338)); o_go.pressed.connect(_go); o_brief.add_child(o_go)
	var back := Button.new(); back.text = "MENU"; back.add_theme_font_size_override("font_size", 16); back.position = Vector2(1164, 8); back.size = Vector2(100, 36)
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://gui/menu.tscn")); office_box.add_child(back)


func _o_bubble(i: int) -> Control:   # one message on their screen: theirs on the right, the other person's on the left (tap: write it down)
	var m: Dictionary = grab[i].m
	var row := HBoxContainer.new(); row.alignment = BoxContainer.ALIGNMENT_END if m.from == "me" else BoxContainer.ALIGNMENT_BEGIN
	var b := Button.new(); b.text = _said(m); b.add_theme_font_size_override("font_size", 16); b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var f := get_theme_default_font(); b.custom_minimum_size = Vector2(minf(f.get_string_size(b.text + "  ✓", HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 24.0, 206.0), 0)
	b.pressed.connect(_o_tap.bind(i)); row.add_child(b)
	return row


func _o_tap(i: int) -> void:   # tap a message: write it down (if the screen's dimming, the tap only wakes it)
	if stage_at != "grab" or lock_at != "": return
	var dim := idle > DIM_AFTER
	idle = 0.0
	if dim or jotting >= 0 or grab[i].jot: _o_refresh(); return
	jotting = i; jot_t = 0.0
	_o_refresh()


func _grab_tick(dt: float) -> void:
	if lock_at == "": idle += dt
	if lock_at == "" and idle >= OFF_AFTER: lock_at = "off"; _lock_refresh()
	shake = maxf(0.0, shake - dt)
	if jotting >= 0:
		jot_t += dt
		if jot_t >= JOT_TIME: grab[jotting].jot = true; jot_order.append(jotting); jotting = -1; _o_refresh()
	if door_t < 0.0:
		lift_t += dt
		if lift_t >= LIFT_TIME: door_t = DOOR_GRACE; _o_refresh()
	else:
		door_t -= dt
		if door_t <= 0.0 and not back_on: _caught(); return
	o_dim.color.a = 0.6 * clampf((idle - DIM_AFTER) / 0.4, 0.0, 1.0) if lock_at == "" else 0.0   # dims quickly, then holds
	if lock_at == "": o_lock.mouse_filter = Control.MOUSE_FILTER_STOP if idle > DIM_AFTER else Control.MOUSE_FILTER_IGNORE
	office_bg.queue_redraw(); o_lock.queue_redraw()
	_o_refresh_banner()


func _lock_input(ev: InputEvent) -> void:   # the screen's off: tap it on, swipe up, then the passcode
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			if lock_at == "": _wake()
			elif lock_at == "off": _lock_tap()
			elif lock_at == "swipe": swipe_from = ev.position.y
		else: swipe_from = -1.0
	elif ev is InputEventMouseMotion and lock_at == "swipe" and swipe_from >= 0.0 and swipe_from - ev.position.y > 80.0:
		swipe_from = -1.0; _lock_swiped()


func _wake() -> void:   # a tap on a dim screen: bright again (it doesn't count as tapping a message)
	idle = 0.0; o_dim.color.a = 0.0; o_lock.mouse_filter = Control.MOUSE_FILTER_IGNORE; _o_refresh()


func _lock_tap() -> void:
	if lock_at == "off": lock_at = "swipe"; _lock_refresh()


func _lock_swiped() -> void:
	if lock_at == "swipe": lock_at = "code"; typed = ""; _lock_refresh()


func _digit(d: String) -> void:   # four digits: one code in 10,000 opens it
	if lock_at != "code" or d == "": return
	if d == "⌫": typed = typed.substr(0, maxi(0, typed.length() - 1)); o_lock.queue_redraw(); return
	typed += d
	if typed.length() == 4:
		if typed == code: lock_at = ""; idle = 0.0
		else: shake = 0.45
		typed = ""
	_lock_refresh()


func _lock_refresh() -> void:
	o_lock.mouse_filter = Control.MOUSE_FILTER_STOP if lock_at != "" else Control.MOUSE_FILTER_IGNORE
	o_pad.visible = lock_at == "code"
	o_lock.queue_redraw(); _o_refresh_banner()


func _floor() -> int:
	return mini(LIFT_TO, LIFT_FROM + int((LIFT_TO - LIFT_FROM) * lift_t / LIFT_TIME))


func _put_back() -> void:   # the phone goes back on the charger, exactly where it was; then out
	if stage_at != "grab" or back_on: return
	back_on = true; jotting = -1
	o_phone.visible = false; office_bg.queue_redraw(); _o_refresh_banner()
	if test: _to_board(); return
	await get_tree().create_timer(0.9).timeout
	if stage_at == "grab": _to_board()


func _caught() -> void:   # the door opens with their phone in your hand
	stage_at = "caught"; door_open = 0.0
	total += _story_n() + QUESTIONS
	o_caught.visible = true; o_next.visible = true
	o_next.text = "NEXT PHONE  ▸" if p_at < phones.size() - 1 else "REPORT  ▸"
	_o_refresh_banner()


func _o_refresh() -> void:   # the messages on their screen: written down ones ticked, the one being written lit
	for i in grab.size():
		var g: Dictionary = grab[i]
		var b: Button = g.bubble.get_child(0)
		var jot: bool = g.jot
		var mine: bool = g.m.from == "me"
		var col := Color(0.18, 0.36, 0.78) if mine else Color(0.2, 0.22, 0.27)
		if jot: col = col.darkened(0.55)
		var sb := _box(col, GOLD, 12, 3 if i == jotting else 0)
		if mine: sb.corner_radius_bottom_right = 3
		else: sb.corner_radius_bottom_left = 3
		sb.content_margin_left = 9; sb.content_margin_right = 9; sb.content_margin_top = 4; sb.content_margin_bottom = 4
		for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]: b.add_theme_stylebox_override(st, sb)
		_paint(b, Color(0.6, 0.64, 0.68) if jot else Color(1, 1, 1))
		b.text = _said(g.m) + ("  ✓" if jot else "")
	_o_refresh_banner()


func _o_refresh_banner() -> void:
	var s := "Tap a message to jot it down"; var col := GOLD
	if stage_at == "brief": s = "Your handler's briefing"
	elif stage_at == "caught": s = "CAUGHT"; col = Color(0.9, 0.25, 0.2)
	elif back_on: s = "Back on the charger. Out you go."; col = Color(0.55, 0.85, 0.55)
	elif door_t >= 0.0: s = "THE DOOR'S OPENING. Tap the charger, now!"; col = Color(1, 0.45, 0.3)
	elif lock_at == "off": s = "The screen went off: tap it"; col = Color(1, 0.6, 0.35)
	elif lock_at == "swipe": s = "Swipe up"; col = Color(1, 0.6, 0.35)
	elif lock_at == "code": s = "Locked. Guess the code… or put it back"; col = Color(1, 0.6, 0.35)
	elif idle > DIM_AFTER: s = "The screen's dimming: tap it before it sleeps!"
	elif jotting >= 0: s = "Writing it down…"
	elif _floor() >= LIFT_TO - 2: s = "Put it back: tap the charger"
	o_banner.text = s; o_banner_sb.bg_color = col; o_banner_sb.border_color = col


func _ellipse(c: Vector2, rx: float, ry: float, n := 40) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in n: pts.append(c + Vector2(cos(TAU * k / n) * rx, sin(TAU * k / n) * ry))
	return pts


func _bl(q: Array, u: float, v: float) -> Vector2:   # a point inside a four-cornered shape (0..1 across, 0..1 down)
	return (q[0] as Vector2).lerp(q[1], u).lerp((q[3] as Vector2).lerp(q[2], u), v)


func _round_quad(q: Array, u0: float, v0: float, u1: float, v1: float, ru: float, rv: float) -> PackedVector2Array:   # a rounded rectangle, laid into the shape
	var pts := PackedVector2Array()
	for cn in [[u1 - ru, v0 + rv, -PI / 2], [u1 - ru, v1 - rv, 0.0], [u0 + ru, v1 - rv, PI / 2], [u0 + ru, v0 + rv, PI]]:
		for k in 7:
			var a: float = cn[2] + k * (PI / 2) / 6.0
			pts.append(_bl(q, cn[0] + cos(a) * ru, cn[1] + sin(a) * rv))
	return pts


func _wrap(s: String) -> Array:   # one note, broken into lines that fit your notebook's page
	var rows := []; var cur := ""
	for w in s.split(" "):
		var t := w if cur == "" else cur + " " + w
		if cur != "" and HAND.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, NB_FONT).x > NB_WIDTH: rows.append(cur); cur = w
		else: cur = t
	if cur != "": rows.append(cur)
	return rows


func _nb_rows() -> Array:   # what's on the page, line by line: [text, being written now]
	var rows := []
	for gi in jot_order:
		for r in _wrap(_said(grab[gi].m)): rows.append([r, false])
	if jotting >= 0:
		var left := int(_said(grab[jotting].m).length() * clampf(jot_t / JOT_TIME, 0.0, 1.0))
		for r in _wrap(_said(grab[jotting].m)):
			if left <= 0: break
			rows.append([r.substr(0, left), true]); left -= r.length() + 1
	return rows


func _nb_line(k: int) -> Array:   # ruled line k on the page: [where the writing starts, its angle]
	var u := float(k + 1) / 9.0
	var l0: Vector2 = (NB[0] as Vector2).lerp(NB[3], u); var l1: Vector2 = (NB[1] as Vector2).lerp(NB[2], u)
	return [l0.lerp(l1, 0.21), (l1 - l0).angle()]


func _draw_office(c: Control) -> void:   # the office at night: the window and the city, the door and the lift, the desk and what's on it
	var font := get_theme_default_font()
	c.draw_rect(Rect2(0, 0, W, H), Color(0.035, 0.045, 0.06))
	# the window: night sky, the city, the raised blinds, the frame
	c.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(700, 0), Vector2(700, 470), Vector2(0, 470)]), PackedColorArray([Color(0.04, 0.08, 0.16), Color(0.04, 0.08, 0.16), Color(0.2, 0.15, 0.2), Color(0.2, 0.15, 0.2)]))
	for b in city:
		var r: Rect2 = b.r
		c.draw_rect(r, Color(0.086, 0.125, 0.18) if b.far else Color(0.043, 0.067, 0.1))
		if b.mast:
			c.draw_rect(Rect2(r.position.x + r.size.x / 2, r.position.y - 26, 2, 26), Color(0.05, 0.07, 0.1))
			c.draw_circle(Vector2(r.position.x + r.size.x / 2 + 1, r.position.y - 27), 2.5, Color(1, 0.3, 0.23, 0.6 + 0.4 * sin(clock * 2.0 + r.position.x)))
		var ws := Vector2(3, 3) if b.far else Vector2(5, 6)
		for w in b.lit: c.draw_rect(Rect2(w[0], ws), Color(w[1].r, w[1].g, w[1].b, 0.55 if b.far else 0.85))
	c.draw_rect(Rect2(0, 430, 700, 40), Color(1, 0.67, 0.35, 0.06))
	for y in range(0, 104, 11): c.draw_rect(Rect2(0, y, 700, 9), Color(0.1, 0.125, 0.16))
	c.draw_rect(Rect2(0, 104, 700, 8), Color(0.165, 0.19, 0.23))
	c.draw_line(Vector2(300, 112), Vector2(300, 230), Color(0.23, 0.25, 0.29), 2)
	for r in [Rect2(0, 0, 12, 470), Rect2(688, 0, 12, 470), Rect2(0, 0, 700, 12), Rect2(345, 0, 12, 470), Rect2(0, 280, 700, 10)]: c.draw_rect(r, Color(0.106, 0.13, 0.157))
	c.draw_rect(Rect2(-10, 462, 720, 14), Color(0.137, 0.165, 0.196))
	# their computer: a big monitor on the left, off, the window faint in its glass
	c.draw_rect(Rect2(24, 140, 520, 312), Color(0.04, 0.043, 0.05)); c.draw_rect(Rect2(24, 140, 520, 312), Color(0.09, 0.094, 0.11), false, 10.0)
	c.draw_colored_polygon(PackedVector2Array([Vector2(60, 150), Vector2(150, 150), Vector2(80, 442), Vector2(34, 442)]), Color(0.6, 0.7, 0.95, 0.05))
	c.draw_circle(Vector2(520, 445), 2.5, Color(1, 0.6, 0.16))
	# the corridor door: wood in a frame, frosted glass lit warm from the corridor, the lift glowing through it
	c.draw_rect(Rect2(900, 558, 380, 162), Color(0.04, 0.05, 0.06)); c.draw_rect(Rect2(900, 556, 380, 3), Color(0.1, 0.12, 0.14))
	c.draw_rect(Rect2(912, 44, 296, 514), Color(0.2, 0.15, 0.11))
	var near := door_t >= 0.0
	if door_open <= 0.0:
		c.draw_rect(Rect2(930, 62, 260, 496), Color(0.1, 0.075, 0.055))
		c.draw_rect(Rect2(952, 336, 216, 200), Color(0.16, 0.12, 0.09), false, 2.0)
		c.draw_polygon(PackedVector2Array([Vector2(952, 84), Vector2(1168, 84), Vector2(1168, 298), Vector2(952, 298)]), PackedColorArray([Color(0.91, 0.77, 0.55), Color(0.91, 0.77, 0.55), Color(0.48, 0.38, 0.27), Color(0.48, 0.38, 0.27)]))
		c.draw_rect(Rect2(1010, 134, 100, 170), Color(0.43, 0.35, 0.27, 0.6))
		var fl := str(_floor())
		for k in 3: c.draw_string(font, Vector2(1018 + k - 1, 122), fl + " ▲", HORIZONTAL_ALIGNMENT_CENTER, 84, 22, Color(1, 0.6, 0.15, 0.3))
		if near: c.draw_rect(Rect2(952, 84, 216, 214), Color(1, 0.9, 0.7, 0.15 + 0.1 * sin(clock * 12.0)))
		c.draw_rect(Rect2(952, 84, 216, 214), Color(0.16, 0.12, 0.09), false, 4.0)
		c.draw_rect(Rect2(1004, 312, 112, 26), Color(0.7, 0.56, 0.3)); c.draw_string(font, Vector2(1004, 331), "4201 · 재무팀", HORIZONTAL_ALIGNMENT_CENTER, 112, 13, Color(0.16, 0.11, 0.03))
		c.draw_rect(Rect2(1118, 293, 40, 8), Color(0.75, 0.78, 0.8)); c.draw_circle(Vector2(1157, 297), 7, Color(0.8, 0.83, 0.85))
		c.draw_rect(Rect2(930, 553, 260, 5), Color(1, 0.75, 0.43, 0.55 if near else 0.3))
	else:   # open: the corridor's light, someone standing in it, the door swung in on its hinges
		var f := door_open
		c.draw_polygon(PackedVector2Array([Vector2(930, 62), Vector2(1190, 62), Vector2(1190, 558), Vector2(930, 558)]), PackedColorArray([Color(0.98, 0.86, 0.64), Color(0.98, 0.86, 0.64), Color(0.8, 0.64, 0.42), Color(0.8, 0.64, 0.42)]))
		c.draw_rect(Rect2(930, 470, 260, 88), Color(0.55, 0.42, 0.28))
		var a := clampf(f * 1.6 - 0.2, 0.0, 1.0)
		var sc := Color(0.05, 0.04, 0.04, a); var sx := 1108.0
		c.draw_circle(Vector2(sx, 176), 25, sc)
		c.draw_rect(Rect2(sx - 9, 196, 18, 18), sc)
		c.draw_colored_polygon(PackedVector2Array([Vector2(sx - 52, 222), Vector2(sx - 30, 208), Vector2(sx + 30, 208), Vector2(sx + 52, 222), Vector2(sx + 58, 360), Vector2(sx + 44, 362), Vector2(sx + 38, 250), Vector2(sx + 36, 380), Vector2(sx - 36, 380), Vector2(sx - 38, 250), Vector2(sx - 44, 362), Vector2(sx - 58, 360)]), sc)
		c.draw_colored_polygon(PackedVector2Array([Vector2(sx - 36, 378), Vector2(sx - 2, 378), Vector2(sx - 6, 556), Vector2(sx - 32, 556)]), sc)
		c.draw_colored_polygon(PackedVector2Array([Vector2(sx + 2, 378), Vector2(sx + 36, 378), Vector2(sx + 32, 556), Vector2(sx + 6, 556)]), sc)
		var w := 260.0 * (1.0 - 0.8 * f)
		c.draw_colored_polygon(PackedVector2Array([Vector2(930, 62), Vector2(930 + w, 62 - 34 * f), Vector2(930 + w, 558 + 46 * f), Vector2(930, 558)]), Color(0.13, 0.095, 0.07))
		c.draw_colored_polygon(PackedVector2Array([Vector2(930 + w * 0.08, 84 - 3 * f), Vector2(930 + w * 0.92, 84 - 31 * f), Vector2(930 + w * 0.92, 298 - 12 * f), Vector2(930 + w * 0.08, 298)]), Color(0.5, 0.42, 0.32))
		c.draw_line(Vector2(930 + w, 62 - 34 * f), Vector2(930 + w, 558 + 46 * f), Color(0.26, 0.19, 0.13), 3)
		c.draw_colored_polygon(PackedVector2Array([Vector2(930 + w, 558), Vector2(1190, 558), Vector2(1280, 720), Vector2(960 + w, 720)]), Color(1, 0.8, 0.5, 0.22 * f))
	# the desk: a surface you look down onto, grain running away from you
	c.draw_polygon(PackedVector2Array([Vector2(-20, 455), Vector2(930, 455), Vector2(1075, 720), Vector2(-20, 720)]), PackedColorArray([Color(0.165, 0.125, 0.1), Color(0.165, 0.125, 0.1), Color(0.063, 0.047, 0.035), Color(0.063, 0.047, 0.035)]))
	for k in range(-6, 22):
		var fx := -300.0 + k * 80.0; var tx := 560.0 + (fx - 560.0) * 0.43
		var b := Vector2(fx, 760.0)
		var edge_x := func(y): return 930.0 + (y - 455.0) * 145.0 / 265.0
		if tx > 930.0: continue
		if fx > edge_x.call(720.0):   # cut where it would run off the desk's right edge
			var lo := 455.0; var hi := 760.0
			for it in 20:
				var mid := (lo + hi) / 2.0
				if tx + (fx - tx) * (mid - 455.0) / 305.0 > edge_x.call(mid): hi = mid
				else: lo = mid
			b = Vector2(tx + (fx - tx) * (lo - 455.0) / 305.0, lo)
		c.draw_line(Vector2(tx, 455), b, Color(1, 0.8, 0.55, 0.05), 1.5)
	c.draw_colored_polygon(PackedVector2Array([Vector2(930, 455), Vector2(1075, 720), Vector2(1100, 720), Vector2(948, 455)]), Color(0.047, 0.035, 0.027))
	c.draw_line(Vector2(-20, 455), Vector2(930, 455), Color(0.23, 0.17, 0.13), 2); c.draw_line(Vector2(930, 455), Vector2(1075, 720), Color(0.29, 0.22, 0.16), 2)
	# the monitor's foot and the keyboard, lying on the desk
	c.draw_colored_polygon(_ellipse(Vector2(287, 476), 74, 11), Color(0, 0, 0, 0.5)); c.draw_colored_polygon(_ellipse(Vector2(287, 472), 72, 10), Color(0.106, 0.118, 0.133))
	c.draw_colored_polygon(PackedVector2Array([Vector2(274, 452), Vector2(300, 452), Vector2(302, 472), Vector2(272, 472)]), Color(0.08, 0.09, 0.1))
	c.draw_colored_polygon(PackedVector2Array([Vector2(132, 492), Vector2(476, 492), Vector2(470, 522), Vector2(100, 522)]), Color(0.08, 0.086, 0.1))
	# the charger: an oval on the desk, its cable running over the edge; their phone lies on it once you put it back
	c.draw_colored_polygon(_ellipse(Vector2(900, 602), 56, 22), Color(0, 0, 0, 0.5))
	c.draw_colored_polygon(_ellipse(Vector2(898, 588), 52, 20), Color(0.12, 0.137, 0.157))
	var cable := PackedVector2Array()
	for k in 13:
		var u := k / 12.0
		cable.append(Vector2(948, 588).lerp(Vector2(996, 577), u) if u < 0.8 else Vector2(996, 577).lerp(Vector2(1003, 581), (u - 0.8) / 0.2))
	c.draw_polyline(cable, Color(0.05, 0.06, 0.07), 5); c.draw_polyline(cable, Color(0.27, 0.3, 0.34), 1.5)
	var quad := [Vector2(866, 545), Vector2(930, 542), Vector2(948, 630), Vector2(850, 634)]
	if back_on: _draw_flat_phone(c, quad)
	else:
		var a := 0.5 + 0.4 * sin(clock * 4.0)
		c.draw_polyline(_ellipse(Vector2(898, 588), 16, 6), Color(0.25, 0.66, 1, a), 2)
		var dash := _round_quad(quad, 0, 0, 1, 1, 0.16, 0.09); dash.append(dash[0])
		for k in dash.size() - 1:
			if k % 2 == 0: c.draw_line(dash[k], dash[k + 1], Color(0.47, 0.78, 1, 0.65), 2)
		c.draw_string(font, Vector2(820, 670), "EMPTY CHARGER · PUT IT BACK HERE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.44, 0.71, 0.92))
	# your notebook, lying open on the desk: what you've jotted, in your handwriting, on its lines
	var nb := PackedVector2Array(NB)
	c.draw_colored_polygon(PackedVector2Array([nb[0] + Vector2(4, 10), nb[1] + Vector2(4, 10), nb[2] + Vector2(4, 10), nb[3] + Vector2(4, 10)]), Color(0, 0, 0, 0.55))
	c.draw_colored_polygon(nb, Color(0.91, 0.88, 0.81))
	for k in range(1, 9):
		var u := k / 9.0
		c.draw_line(nb[0].lerp(nb[3], u), nb[1].lerp(nb[2], u), Color(0.27, 0.39, 0.67, 0.3), 1)
	c.draw_line(nb[0].lerp(nb[1], 0.1), nb[3].lerp(nb[2], 0.1), Color(0.78, 0.24, 0.24, 0.45), 1)
	for k in 12: c.draw_circle(nb[0].lerp(nb[1], 0.06 + k * 0.08) + Vector2(0, -4), 3, Color(0.42, 0.44, 0.46))
	var rows := _nb_rows()
	var first := maxi(0, rows.size() - NB_ROWS)
	var tip := Vector2.ZERO
	for r in range(first, rows.size()):
		var ln := _nb_line(r - first)
		c.draw_set_transform(ln[0], ln[1], Vector2(1.0, 0.85))
		c.draw_string(HAND, Vector2(0, -3), rows[r][0], HORIZONTAL_ALIGNMENT_LEFT, -1, NB_FONT, BLUE_INK)
		if rows[r][1]: tip = (ln[0] as Vector2) + Vector2(HAND.get_string_size(rows[r][0], HORIZONTAL_ALIGNMENT_LEFT, -1, NB_FONT).x, -4).rotated(ln[1])
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if jotting < 0:   # resting, lifted off the page at the start of the next line
		var ln := _nb_line(mini(rows.size() - first, NB_ROWS - 1))
		tip = (ln[0] as Vector2) + Vector2(10, -16)
	c.draw_string(font, nb[2] + Vector2(-110, -6), "%d jotted" % jot_order.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.54, 0.5, 0.44))
	var pen := tip + (Vector2(2.5 * sin(clock * 40.0), 2.0 * cos(clock * 31.0)) if jotting >= 0 else Vector2.ZERO)
	_draw_pencil(c, pen)
	# the phone's light on the desk, and the lift counter: the clock
	if o_phone.visible and lock_at == "":
		for k in 10: c.draw_circle(Vector2(330, 400), 60.0 + k * 18.0, Color(0.27, 0.47, 0.9, 0.012))
	var badge := ("LIFT %d → %d · SOMEONE'S COMING UP" % [_floor(), LIFT_TO]) if not near else "LIFT AT %d · THE DOOR'S OPENING" % LIFT_TO
	var bw := font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 24
	c.draw_rect(Rect2(1150 - bw, 11, bw, 30), Color(0.04, 0.03, 0.02, 0.88)); c.draw_rect(Rect2(1150 - bw, 11, bw, 30), Color(0.29, 0.2, 0.09), false, 1)
	c.draw_string(font, Vector2(1162 - bw, 32), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 0.4, 0.3) if near else Color(1, 0.7, 0.28))


func _draw_pencil(c: Control, tip: Vector2) -> void:   # a yellow pencil: graphite point, sharpened wood, painted body, metal band, eraser
	var d := Vector2(130, -70).normalized(); var n := Vector2(-d.y, d.x)
	var at := func(s: float, w: float) -> Vector2: return tip + d * s + n * w
	var hw := 6.5
	c.draw_colored_polygon(PackedVector2Array([at.call(4, 0) + Vector2(4, 6), at.call(150, -hw) + Vector2(4, 6), at.call(150, hw) + Vector2(4, 6)]), Color(0, 0, 0, 0.3))   # shadow
	c.draw_colored_polygon(PackedVector2Array([at.call(0, 0), at.call(7, -1.6), at.call(7, 1.6)]), Color(0.16, 0.16, 0.18))   # graphite
	c.draw_colored_polygon(PackedVector2Array([at.call(7, -1.6), at.call(24, -hw), at.call(24, hw), at.call(7, 1.6)]), Color(0.87, 0.72, 0.52))   # shaved wood
	for k in 3: c.draw_line(at.call(24, -hw + k * hw), at.call(19, -hw * 0.75 + k * hw * 0.75), Color(0.93, 0.68, 0.16), 2.0)   # paint's scalloped edge
	c.draw_colored_polygon(PackedVector2Array([at.call(24, -hw), at.call(126, -hw), at.call(126, hw), at.call(24, hw)]), Color(0.93, 0.68, 0.16))   # body
	c.draw_line(at.call(24, -hw * 0.35), at.call(126, -hw * 0.35), Color(1, 0.86, 0.45), 2.0)   # its facets
	c.draw_line(at.call(24, hw * 0.4), at.call(126, hw * 0.4), Color(0.72, 0.5, 0.1), 2.0)
	c.draw_colored_polygon(PackedVector2Array([at.call(126, -hw - 0.5), at.call(139, -hw - 0.5), at.call(139, hw + 0.5), at.call(126, hw + 0.5)]), Color(0.72, 0.73, 0.74))   # metal band
	for k in 3: c.draw_line(at.call(129 + k * 4, -hw), at.call(129 + k * 4, hw), Color(0.5, 0.51, 0.53), 1.2)
	c.draw_colored_polygon(PackedVector2Array([at.call(139, -hw), at.call(150, -hw + 1), at.call(152, 0), at.call(150, hw - 1), at.call(139, hw)]), Color(0.9, 0.5, 0.52))   # eraser


func _draw_flat_phone(c: Control, q: Array) -> void:   # their phone lying face up on the charger: rounded, an edge you can see, dark glass
	var body := _round_quad(q, 0, 0, 1, 1, 0.16, 0.09)
	var sh := PackedVector2Array(); for p in body: sh.append(p + Vector2(5, 9))
	c.draw_colored_polygon(sh, Color(0, 0, 0, 0.5))
	var side := PackedVector2Array(); for p in body: side.append(p + Vector2(0, 4))
	c.draw_colored_polygon(side, Color(0.17, 0.18, 0.2))
	c.draw_colored_polygon(body, Color(0.055, 0.06, 0.068))
	var rim: PackedVector2Array = body.duplicate(); rim.append(body[0])
	c.draw_polyline(rim, Color(0.36, 0.38, 0.42), 1.5, true)
	var glass := _round_quad(q, 0.07, 0.045, 0.93, 0.955, 0.11, 0.06)
	c.draw_colored_polygon(glass, Color(0.015, 0.02, 0.03))
	c.draw_colored_polygon(PackedVector2Array([_bl(q, 0.5, 0.06), _bl(q, 0.78, 0.06), _bl(q, 0.3, 0.94), _bl(q, 0.12, 0.94)]), Color(0.7, 0.8, 1, 0.06))
	c.draw_circle(_bl(q, 0.5, 0.08), 2.2, Color(0.12, 0.13, 0.15))
	c.draw_circle(_bl(q, 0.5, 0.5), 5, Color(0.35, 0.9, 0.45, 0.25 + 0.2 * sin(clock * 2.5)))


func _draw_o_phone(c: Control) -> void:   # their phone: body, screen, its header (the messages are buttons on top)
	var body := _box(Color(0.02, 0.024, 0.03), Color(0.13, 0.15, 0.17), 34, 3)
	body.shadow_color = Color(0, 0, 0, 0.7); body.shadow_size = 30; body.shadow_offset = Vector2(0, 20)
	c.draw_style_box(body, Rect2(0, 0, 260, 520))
	c.draw_style_box(_box(Color(0.047, 0.059, 0.08), Color(0, 0, 0), 26), Rect2(12, 12, 236, 496))
	var hs := _box(Color(0.075, 0.09, 0.114), Color(0, 0, 0), 0); hs.corner_radius_top_left = 26; hs.corner_radius_top_right = 26
	c.draw_style_box(hs, Rect2(12, 12, 236, 52))


func _draw_lock(c: Control) -> void:   # off: black glass. Then the lock screen, then the passcode
	if lock_at == "": return
	var r := Rect2(Vector2.ZERO, c.size)
	if lock_at == "off": c.draw_style_box(_box(Color(0.005, 0.006, 0.008), Color(0, 0, 0), 26), r); return
	c.draw_style_box(_box(Color(0.05, 0.06, 0.11), Color(0, 0, 0), 26), r)
	for k in 8: c.draw_circle(Vector2(c.size.x * 0.7, 140), 40.0 + k * 22.0, Color(0.45, 0.3, 0.8, 0.03))
	var font := get_theme_default_font()
	var white := Color(0.95, 0.96, 1)
	if lock_at == "swipe":
		c.draw_string(font, Vector2(0, 128), "23:41", HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 60, white)
		var lk := Vector2(c.size.x / 2, 46)   # a padlock
		c.draw_arc(lk + Vector2(0, -2), 7, PI, TAU, 12, white, 2.5)
		c.draw_rect(Rect2(lk + Vector2(-10, -2), Vector2(20, 15)), white)
		var a := 0.45 + 0.4 * sin(clock * 3.0)
		for k in 2: c.draw_polyline(PackedVector2Array([Vector2(c.size.x / 2 - 12, 420 - k * 10), Vector2(c.size.x / 2, 410 - k * 10), Vector2(c.size.x / 2 + 12, 420 - k * 10)]), Color(1, 1, 1, a), 2.5)
		c.draw_string(font, Vector2(0, 452), "Swipe up to unlock", HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 15, Color(1, 1, 1, a + 0.15))
	else:
		c.draw_string(font, Vector2(0, 96), "Enter passcode", HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 18, white)
		var dx := sin(shake * 70.0) * 12.0 * (shake / 0.45)
		for k in 4:
			var p := Vector2(c.size.x / 2 - 42 + k * 28 + dx, 146)
			if k < typed.length(): c.draw_circle(p, 8, white)
			else: c.draw_arc(p, 8, 0, TAU, 20, white, 1.5)
		if shake > 0.0: c.draw_string(font, Vector2(0, 182), "Wrong passcode", HORIZONTAL_ALIGNMENT_CENTER, c.size.x, 14, Color(1, 0.45, 0.4))


func _draw_hand(c: Control) -> void:   # your gloved left hand: thumb up the left side, fingers round the right edge (in front of the phone, never on the screen)
	for pts in hand_out:
		var uv := PackedVector2Array()
		for v in pts: uv.append(v / 8.0)
		c.draw_colored_polygon(pts, Color(0.075, 0.08, 0.09))
		c.draw_colored_polygon(pts, Color(1, 1, 1), uv, knit)
		var shade := PackedColorArray()
		for v in pts: shade.append(Color(0, 0, 0, clampf((v.y - 300.0) / 500.0, 0.0, 0.6)))
		c.draw_polygon(pts, shade)
		var loop: PackedVector2Array = pts.duplicate(); loop.append(pts[0])
		c.draw_polyline(loop, Color(0.31, 0.35, 0.45, 0.5), 1.4, true)
	for pts in hand_creases: c.draw_colored_polygon(pts, Color(0.01, 0.01, 0.012, 0.85))


func _draw_notes(c: Control) -> void:   # the notebook's ruled lines and margin
	for k in range(0, 20): c.draw_line(Vector2(10, 64 + k * 30), Vector2(c.size.x - 10, 64 + k * 30), Color(0.27, 0.39, 0.67, 0.25), 1)
	c.draw_line(Vector2(36, 0), Vector2(36, c.size.y), Color(0.78, 0.24, 0.24, 0.4), 1)
	for k in 14: c.draw_circle(Vector2(30 + k * 22, 0), 4, Color(0.42, 0.44, 0.46))

# ---------------------------------------------------------------- drawing

func _draw_room(c: Control) -> void:   # the dark office, beyond the stage
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.07, 0.06, 0.05))


func _draw_board(c: Control) -> void:   # cork in a wooden frame, tonight's line strung across it, lamp light, blind shadows
	var s := c.size
	c.draw_rect(Rect2(Vector2.ZERO, s), Color(0.1, 0.08, 0.06))
	var inner := Rect2(12, 12, s.x - 24, s.y - 24)
	c.draw_texture_rect(cork, inner, true)
	for k in 12:   # the lamp: a warm pool on the board
		c.draw_circle(Vector2(s.x * 0.5, s.y * 0.2), 420.0 - k * 30.0, Color(1, 0.8, 0.55, 0.018))
	for k in 18:   # light through the blinds, falling off away from the window
		var x0 := -200.0 + k * 70.0
		var a := 0.32 * clampf(1.0 - absf(x0 - s.x * 0.6) / (s.x * 0.8), 0.0, 1.0)
		c.draw_colored_polygon(PackedVector2Array([Vector2(x0, 12), Vector2(x0 + 24, 12), Vector2(x0 + 174, s.y - 12), Vector2(x0 + 150, s.y - 12)]), Color(0, 0, 0, a))
	c.draw_rect(Rect2(Vector2.ZERO, s), Color(0.13, 0.1, 0.075), false, 12.0)   # the frame
	c.draw_rect(Rect2(6, 6, s.x - 12, s.y - 12), Color(0.2, 0.15, 0.11), false, 1.5)
	c.draw_rect(Rect2(Vector2(-2, -2), s + Vector2(4, 4)), Color(0.03, 0.025, 0.02), false, 2.0)
	var y := LINE_Y - BOARD.position.y   # the line: red string pinned at both ends and at NOW, sagging between
	var a0 := 40.0; var nx := NOW_X - BOARD.position.x; var a1 := s.x - 40.0
	for seg in [[a0, nx], [nx, a1]]:
		var pts := PackedVector2Array()
		for i in 21:
			var f := i / 20.0
			pts.append(Vector2(lerpf(seg[0], seg[1], f), y + 9.0 * sin(f * PI)))
		c.draw_polyline(pts, Color(0.7, 0.12, 0.1), 2.5, true)
	_pushpin(c, Vector2(a0, y), Color(0.85, 0.2, 0.16)); _pushpin(c, Vector2(a1, y), Color(0.85, 0.2, 0.16))
	_pushpin(c, Vector2(nx, y), GOLD)
	var tag := Rect2(nx - 34, y - 46, 68, 26)   # the only label on the line
	c.draw_rect(Rect2(tag.position + Vector2(2, 3), tag.size), Color(0, 0, 0, 0.4)); c.draw_rect(tag, Color(0.85, 0.8, 0.68))
	c.draw_string(get_theme_default_font(), Vector2(tag.position.x, tag.position.y + 20), "NOW", HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, 16, INK)
	c.draw_line(Vector2(nx, tag.end.y), Vector2(nx, y - 8), Color(0.3, 0.25, 0.2), 1.5)
	c.draw_string(get_theme_default_font(), Vector2(30, 46), "TONIGHT", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.85, 0.78, 0.65, 0.8))
	c.draw_texture_rect(grain, inner, true, Color(1, 1, 1, 0.12))


func _pushpin(c: CanvasItem, at: Vector2, col: Color) -> void:
	c.draw_circle(at + Vector2(2, 3), 8, Color(0, 0, 0, 0.45))
	c.draw_circle(at, 8, col.darkened(0.35)); c.draw_circle(at - Vector2(2, 2), 5.5, col); c.draw_circle(at - Vector2(3.5, 3.5), 2, Color(1, 1, 1, 0.55))


func _draw_ghost(c: Control) -> void:   # dragging: the line glows, an outline shows where the card will hang, the card's under your finger
	if not drag_on or sel < 0 or stage_at != "place": return
	var a := 0.35 + 0.3 * absf(sin(clock * 4.0))
	c.draw_line(Vector2(BOARD.position.x + 14, LINE_Y), Vector2(BOARD.end.x - 14, LINE_Y), Color(GOLD.r, GOLD.g, GOLD.b, a), 6.0)
	var slot := _ghost_slot()
	if slot.x >= 0:
		var x := clampf(drag_at.x, BOARD.position.x + 30, BOARD.end.x - 30)
		c.draw_line(Vector2(x, LINE_Y), slot + Vector2(CARD.x / 2, 0), Color(1, 0.95, 0.8, 0.7), 1.5)
		c.draw_circle(Vector2(x, LINE_Y), 8, GOLD)
		var r := Rect2(slot, CARD)
		c.draw_rect(r, Color(1, 0.95, 0.8, 0.16))
		var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for k in 4: c.draw_dashed_line(corners[k], corners[(k + 1) % 4], Color(1, 0.93, 0.7, 0.9), 2.0, 8.0)
	var card := Rect2(drag_at - Vector2(CARD.x / 2, CARD.y + 18), CARD)   # held above your finger, so you can see it
	c.draw_rect(Rect2(card.position + Vector2(4, 8), CARD), Color(0, 0, 0, 0.4))
	c.draw_rect(card, Color(PAPER.r, PAPER.g, PAPER.b, 0.95))
	c.draw_multiline_string(get_theme_default_font(), card.position + Vector2(10, 30), _said(texts[sel].m), HORIZONTAL_ALIGNMENT_LEFT, CARD.x - 20, 18, 3, INK)


func _draw_threads(c: Control) -> void:   # each card hangs from its spot on the line
	for i in texts.size():
		var t: Dictionary = texts[i]
		if t.x < 0 or t.card == null or (drag_on and i == sel): continue
		var top: Vector2 = t.card.position + Vector2(CARD.x / 2, 0)
		c.draw_line(Vector2(t.x, LINE_Y), top, Color(0.85, 0.82, 0.74, 0.8), 1.2)
		c.draw_circle(Vector2(t.x, LINE_Y), 4, Color(0.85, 0.82, 0.74))


func _draw_pin(p: Control, i: int) -> void:   # red until the reveal; then green right, red wrong (and a cross); chit-chat grey
	var t: Dictionary = texts[i] if i < texts.size() else {}
	var seen := stage_at == "seen" and not t.is_empty()
	var col := Color(0.85, 0.2, 0.16)
	if seen: col = (Color(0.55, 0.55, 0.55) if not _is_story(t.m) else (GREEN if t.ok else Color(0.85, 0.2, 0.16)))
	_pushpin(p, Vector2.ZERO, col)
	if seen and _is_story(t.m) and not t.ok:
		var c := Vector2(CARD.x / 2 - 4, 2)
		p.draw_line(c - Vector2(14, 14), c + Vector2(14, 14), PEN_RED, 4); p.draw_line(c + Vector2(-14, 14), c + Vector2(14, -14), PEN_RED, 4)


func _draw_desk(c: Control) -> void:   # the desk under the board
	var s := c.size
	var desk := Rect2(0, 474, s.x, s.y - 474)
	c.draw_rect(desk, Color(0.106, 0.082, 0.066)); c.draw_line(Vector2(0, 474), Vector2(s.x, 474), Color(0.23, 0.17, 0.13), 2)
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	for k in 60:   # wood grain
		var y := 478.0 + rng.randf() * (s.y - 480)
		c.draw_line(Vector2(0, y), Vector2(s.x, y + rng.randf_range(-6, 6)), Color(1, 0.8, 0.55, rng.randf_range(0.01, 0.035)), rng.randf_range(1, 2.5))
	c.draw_arc(Vector2(560, 700), 34, 0, TAU, 32, Color(0.43, 0.27, 0.12, 0.3), 4)   # a coffee ring


func _draw_shade(c: Control) -> void:   # a vignette over everything
	var s := c.size
	for k in 8:
		var g := 40.0 * k
		c.draw_rect(Rect2(-g, -g, s.x + 2 * g, s.y + 2 * g), Color(0, 0, 0, 0.09), false, 60.0)


# ---------------------------------------------------------------- tester (godot res://minigames/intercept/intercept.tscn -- --intercepttest)

var _fails := 0
func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: _fails += 1


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://").path_join("../build/spy"); DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(nm + ".png"))


func _tap_word(i: int) -> void:
	var flow: HFlowContainer = texts[i].bubble.get_child(0)
	(flow.get_child(flow.get_child_count() - 1) as Button).pressed.emit()


func _pin(i: int, x: float) -> void:
	_drop(i, Vector2(x, LINE_Y + 80))


func _jot_all(which: Callable) -> void:   # (write these down, as if you'd tapped them)
	for gi in grab.size():
		if which.call(grab[gi].m) and not grab[gi].jot: grab[gi].jot = true; jot_order.append(gi)


func _right_x() -> Dictionary:   # note index -> a spot on the line where it's right (in order, right side of NOW)
	var rank := {"before": 0, "now": 1, "later": 2}
	var story := []
	for i in texts.size():
		if _is_story(texts[i].m): story.append(i)
	story.sort_custom(func(a, b):
		var ka: int = rank[_kind(texts[a])[1]] * 100 + _before(texts[a].m).size()
		var kb: int = rank[_kind(texts[b])[1]] * 100 + _before(texts[b].m).size()
		return ka < kb)
	var out := {}; var nb := 0; var nl := 0
	for i in story:
		var side: String = _kind(texts[i])[1]
		if side == "now": out[i] = NOW_X
		elif side == "before": out[i] = BOARD.position.x + 60 + nb * 60.0; nb += 1
		else: out[i] = NOW_X + 90 + nl * 60.0; nl += 1
	return out


func _run_test() -> void:
	get_window().position = Vector2i(-3000, 60)
	await get_tree().process_frame
	print("== intercept")
	Progress.use("user://endings_test.json")
	var bad := []
	var stop := ["아침", "저녁", "어제", "내일", "오늘", "이따", "나중", "아까", "밤에", "벌써", "곧", "지금", "방금"]
	var rank := {"before": 0, "now": 1, "later": 2}
	for ph in D.phones:
		var verbs := {}; var ids := {}
		for m in ph.msgs: ids[m.id] = m
		if ph.msgs.all(func(m): return m.has("kind")) or ph.msgs.filter(func(m): return m.has("kind")).size() < 4: bad.append("needs chit-chat and 4+ story: " + ph.who)
		for m in ph.msgs:
			var s := " ".join(m.words.map(func(w): return w[0]))
			if not m.from in ["me", "them"]: bad.append("from: " + s)
			if m.words.any(func(w): return w[1] == ""): bad.append("no meaning: " + s)
			if not m.has("kind"): continue
			if not D.kinds.has(m.kind): bad.append("kind: " + s)
			elif not s.trim_suffix(".").ends_with(m.mark): bad.append("mark: " + s)
			if stop.any(func(x): return s.contains(x)): bad.append("time word: " + s)
			if not ph.keys.any(func(k): return s.contains(k[0])): bad.append("no keyword: " + s)
			var vs: Array = m.words.filter(func(w): return w[1].contains("다 · to "))
			if vs.size() != 1: bad.append("one verb: " + s)
			elif verbs.has(vs[0][1]): bad.append("verb twice: " + s)
			else: verbs[vs[0][1]] = 1
			if m.words.any(func(w): return w[1].contains("있다") or w[1].contains("하다 · to do") or w[1].contains("싶다")): bad.append("helper gloss gives the ending away: " + s)
			if not m.has("ask") or not m.has("topic"): bad.append("ask/topic: " + s)
			for a in m.get("after", []):
				if not ids.has(a) or not ids[a].has("kind") or rank[D.kinds[ids[a].kind][1]] > rank[D.kinds[m.kind][1]]: bad.append("after: " + s)
	_check(bad.is_empty(), "every phone: chit-chat and story; story lines have one verb (never twice a phone), a keyword, no time words, the ending at the end, sane 'after's %s" % str(bad))
	var draws_ok := true
	for k in 20:
		_start()
		if phones.size() != 2 or phones[0] == phones[1]: draws_ok = false
	_check(draws_ok, "every game: two different phones")
	var fits := true
	for ph in D.phones:   # every conversation fits their screen
		phones = [ph, ph]; p_at = 0; _phone(); await get_tree().process_frame; await get_tree().process_frame
		if o_bubbles.get_combined_minimum_size().y > o_bubbles.size.y: fits = false; print("  too tall: %s (%d)" % [ph.who, o_bubbles.get_combined_minimum_size().y])
	_check(fits, "every conversation fits on their screen")
	_start(); await get_tree().process_frame
	# scene 1: their office
	_check(stage_at == "brief" and o_brief.visible and o_keys.text.begins_with("LOOK FOR") and o_bubbles.get_child_count() == phones[0].msgs.size(), "a phone: first the handler's briefing (what to look for), the conversation behind it")
	await _shot("intercept_brief")
	var t0 := lift_t; _grab_tick(0.0)
	o_go.pressed.emit(); await get_tree().process_frame
	_check(stage_at == "grab" and not o_brief.visible and o_banner.text.begins_with("Tap a message"), "GO: the lift starts up, their phone in your hand")
	_check(hand_out.size() >= 1 and hand_out.all(func(h): return h.size() > 10), "the gloved hand is loaded")
	var s0 := -1; var j0 := -1
	for gi in grab.size():
		if s0 < 0 and _is_story(grab[gi].m): s0 = gi
		if j0 < 0 and not _is_story(grab[gi].m): j0 = gi
	await _shot("intercept_office")
	_o_tap(s0); _grab_tick(0.7)
	_check(jotting == s0 and not grab[s0].jot and o_banner.text.begins_with("Writing"), "tap a message: you start writing it down")
	_o_tap(j0)
	_check(jotting == s0, "one at a time: tapping another while writing does nothing")
	await _shot("intercept_jotting")
	_grab_tick(JOT_TIME)
	_check(grab[s0].jot and jotting == -1 and jot_order == [s0], "a moment later it's in your notebook, ticked on their screen")
	idle = DIM_AFTER + 1.5; _grab_tick(0.0)
	_check(o_lock.mouse_filter == Control.MOUSE_FILTER_STOP and lock_at == "", "dim: the whole screen takes a tap (to wake it)")
	_wake()
	_check(idle == 0.0 and o_dim.color.a == 0.0, "tap a dim screen: it comes back")
	idle = OFF_AFTER - 1.0; _grab_tick(0.0)
	_check(lock_at == "" and o_dim.color.a > 0.5, "dimmed screens stay dim (5 s) before sleeping")
	_check(o_dim.color.a > 0.2 and o_banner.text.contains("dimming"), "hold still: the screen dims")
	_o_tap(j0)
	_check(jotting == -1 and idle == 0.0, "tapping a dimming screen only wakes it (no writing)")
	idle = OFF_AFTER - 0.01; _grab_tick(0.05)
	_check(lock_at == "off" and o_lock.mouse_filter == Control.MOUSE_FILTER_STOP, "keep still too long: the screen goes off")
	_o_tap(j0)
	_check(jotting == -1, "while it's off, the messages can't be tapped")
	_lock_tap(); _lock_swiped()
	_check(lock_at == "code" and o_pad.visible, "tap it, swipe up: the passcode")
	var wrong := "0000" if code != "0000" else "1111"
	for d in wrong: _digit(d)
	_check(lock_at == "code" and typed == "" and shake > 0.0, "a wrong code: it shakes, still locked")
	await _shot("intercept_lock")
	for d in code: _digit(d)
	_check(lock_at == "" and not o_pad.visible, "the right code (one in 10,000) opens it")
	_jot_all(func(m): return true)   # everything written down, chit-chat too
	_grab_tick(0.0); await _shot("intercept_notebook")
	var rows := _nb_rows()
	_check(rows.size() > NB_ROWS and rows.all(func(r): return HAND.get_string_size(r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, NB_FONT).x <= NB_WIDTH + 40), "the notebook: written on its lines, long ones wrapped, older lines scroll off the top (%d lines)" % rows.size())
	t0 = lift_t; _grab_tick(1.0)
	_check(lift_t > t0 and door_t < 0.0, "the lift climbs while you read (floor %d)" % _floor())
	lift_t = LIFT_TIME - 0.01; _grab_tick(0.1)
	_check(door_t > 0.0 and o_banner.text.contains("DOOR"), "the lift arrives: the door's about to open")
	await _shot("intercept_door")
	back_on = true; o_phone.visible = false; office_bg.queue_redraw(); await _shot("intercept_back")
	back_on = false; o_phone.visible = true
	_put_back()
	_check(back_on and stage_at == "place" and play_box.visible and texts.size() == grab.size(), "tap the charger: the phone's back, you're at the board with all you wrote down")
	_check(bubbles.get_child_count() == texts.size() and send_btn.disabled and banner.text.begins_with("1"), "the board: your notes, SEND locked, the banner says step 1")
	await get_tree().process_frame
	_check(bubbles.get_combined_minimum_size().y <= 590.0 and note_size >= 22, "every note fits in your notebook (size %d)" % note_size)
	await _shot("intercept_start")
	_tap_word(0); await get_tree().process_frame
	_check(look_l.text.contains(texts[0].m.words[-1][1]) and sel == -1, "tap a word: the sticky note says what it means")
	drag_i = 0; drag_on = true; sel = 0; drag_at = Vector2(NOW_X + 200, 300); _refresh(); await get_tree().process_frame
	_check(_ghost_slot().x >= 0 and banner.text.begins_with("2"), "dragging over the board: an outline shows where it'll hang")
	await _shot("intercept_drag")
	drag_i = -1; drag_on = false; sel = -1
	_pin(0, NOW_X + 200); await get_tree().process_frame
	_check(texts[0].x > NOW_X and texts[0].card != null and banner.text.begins_with("3") and not send_btn.disabled, "let go on the board: it hangs there as a card, SEND unlocks")
	_drop(0, Vector2(1000, 300))
	_check(texts[0].x < 0 and texts[0].card == null, "drag a card off the board: it comes off")
	var junk := []
	for i in texts.size():
		if not _is_story(texts[i].m): junk.append(i)
	for k in JUNK_OK + 1: _pin(junk[k], BOARD.position.x + 80 + k * 40)
	send_btn.pressed.emit(); await get_tree().process_frame
	_check(stage_at == "place" and noisy and result_l.text.contains("noise") and banner.text.begins_with("Too much"), "three bits of chit-chat on the board: your handler sends it back")
	_drop(junk[0], Vector2(1000, 300))
	_check(not noisy, "take one off: two is fine")
	var at := _right_x()
	var pair := -1
	for i in at:
		for a in texts[i].m.get("after", []):
			for j in at:
				if texts[j].m.id == a and _kind(texts[j])[1] == _kind(texts[i])[1] and _kind(texts[i])[1] != "now": pair = i
	for i in at: _pin(i, at[i])
	var first := -1
	for j in at:
		if texts[j].m.id in texts[pair].m.after: first = j
	var tmp: float = at[pair]; _pin(pair, at[first]); _pin(first, tmp)   # one linked pair the wrong way round
	await get_tree().process_frame
	await _shot("intercept_placed")
	var lanes_ok := true
	for a in texts:
		for b in texts:
			if a != b and a.card and b.card and a.card.position.y == b.card.position.y and absf(a.card.position.x - b.card.position.x) < CARD.x - 1: lanes_ok = false
	_check(lanes_ok, "cards never cover each other")
	send_btn.pressed.emit(); await get_tree().process_frame
	_check(stage_at == "ask" and q_box.visible and q_grid.get_child_count() == 4 and banner.text.begins_with("4"), "send: your handler asks first (4 answers)")
	_check(qs.all(func(q): return _is_story(q.t.m) and q.opts.has(_kind(q.t)[0])), "questions are about the deal, the right answer among four")
	await _shot("intercept_ask")
	var q0: Dictionary = qs[0]
	(q_grid.get_child(q0.opts.find(_kind(q0.t)[0])) as Button).pressed.emit(); await get_tree().process_frame
	var q1: Dictionary = qs[1]
	(q_grid.get_child((q1.opts.find(_kind(q1.t)[0]) + 1) % 4) as Button).pressed.emit(); await get_tree().process_frame
	_check(stage_at == "seen" and next_btn.visible, "two answers: then the reveal")
	var bad_cards: Array = texts.filter(func(t): return t.x >= 0 and _is_story(t.m) and not t.ok)
	_check(bad_cards.size() == 1 and bad_cards[0] == texts[pair] and texts[pair].why.begins_with("comes after"), "the full order is checked: the pair the wrong way round is wrong, and why (%s)" % str(bad_cards.map(func(t): return t.m.id)))
	_check(_got_here() == _story_n() - 1 + 1 and not result_l.text.contains("Never made"), "score: %d of %d (chit-chat on the board neither helps nor hurts)" % [_got_here(), _story_n() + QUESTIONS])
	await _shot("intercept_checked")
	next_btn.pressed.emit(); await get_tree().process_frame
	_check(p_at == 1 and stage_at == "brief", "next phone: someone else's, back in the office")
	o_go.pressed.emit()
	var before := right
	lift_t = LIFT_TIME; _grab_tick(0.1); _grab_tick(DOOR_GRACE)
	_check(stage_at == "caught" and o_caught.visible and right == before, "too slow: caught, and this phone counts for nothing")
	door_open = 1.0; office_bg.queue_redraw()
	await _shot("intercept_caught")
	o_next.pressed.emit(); await get_tree().process_frame
	_check(end_box.visible and end_l.text.begins_with("%d of %d" % [right, total]), "after the last phone: the report (%s)" % end_l.text.split("\n")[0])
	_start(); await get_tree().process_frame   # (a phone where you only got some of it down)
	o_go.pressed.emit()
	var got := 0
	for gi in grab.size():
		if _is_story(grab[gi].m) and got < 2: grab[gi].jot = true; jot_order.append(gi); got += 1
	_put_back()
	for i in texts.size(): _pin(i, BOARD.position.x + 80 if _kind(texts[i])[1] == "before" else (NOW_X if _kind(texts[i])[1] == "now" else NOW_X + 150 + i * 200))
	send_btn.pressed.emit()
	while stage_at == "ask": (q_grid.get_child(0) as Button).pressed.emit(); await get_tree().process_frame
	_check(texts.size() == 2 and result_l.text.contains("Never made the board"), "only what you wrote down makes it; the rest is named as never on the board")
	await _shot("intercept_end")
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)
