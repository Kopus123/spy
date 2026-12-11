extends Control
## The main menu: what the app opens on. Missions (the gala, more to come) and the endings hub (coming soon).

const CARD := Vector2(270, 370)
var home: Control
var missions: Control
var endings: Control
var test := false


func _ready() -> void:
	test = "--menutest" in OS.get_cmdline_user_args()
	if FileAccess.file_exists("user://bench.json"):   # (tools/spy.py bench: straight to the scene it names, which measures itself)
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://bench.json"))
		if d is Dictionary and d.has("scene"): get_tree().change_scene_to_file.call_deferred(String(d.scene)); return
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new(); bg.color = Color(0.03, 0.04, 0.08); bg.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(bg)
	home = _page(); missions = _page(); endings = _page()
	# home: the title and the two ways in
	var hb := _column(home)
	var title := _label("탈", 120); title.add_theme_color_override("font_color", Color(1, 0.85, 0.45)); hb.add_child(title)
	var tag := _label("a spy game in Korean", 26); tag.modulate = Color(0.75, 0.75, 0.8); hb.add_child(tag)
	hb.add_child(_gap(30))
	var mb := _big("임무 · Missions"); mb.pressed.connect(_show.bind(missions)); hb.add_child(mb)
	var eb := _big("어미 · Endings"); eb.pressed.connect(_show.bind(endings)); hb.add_child(eb)
	# missions: the gala, and the ones still to come
	var mrow := _cards(missions, "임무 · Missions")
	mrow.add_child(_card("갈라 · The gala", "A penthouse party in Seoul. Pass as Eric Shin and get the broker's drive.", true, "res://missions/gala/cover.tscn"))
	mrow.add_child(_card("화성 · Fortress", "The King gives you a fortress to build at Suwon. Clear the land and start the work.", true, "res://missions/fortress/court.tscn"))
	mrow.add_child(_card("", "", false))
	# endings: practice games, still to come
	var erow := _cards(endings, "어미 · Endings")
	erow.add_child(_card("엿보기 · Intercept", "You've lifted someone's phone. Their texts say what they did and what they'll do: only the endings tell you which.", true, "res://minigames/intercept/intercept.tscn"))
	erow.add_child(_card("실수 고치기 · Fix the slip", "Eric's about to use the wrong ending. Find it and fix it before anyone notices.", true, "res://minigames/slip/slip.tscn"))
	erow.add_child(_card("조립 · Build it", "A cipher machine: spin the drums to build the word (when, who it's about, who's listening) and send it before the window closes.", true, "res://minigames/parts/parts.tscn"))
	erow.add_child(_card("하룻밤 · One night", "One night at the gala on CCTV, your handler in your ear. What you say changes what happens next.", true, "res://minigames/night/night.tscn"))
	_show(home)
	if test: _run_test()


func _page() -> Control:
	var p := Control.new(); p.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(p); return p


func _column(p: Control) -> VBoxContainer:
	var c := CenterContainer.new(); c.set_anchors_preset(Control.PRESET_FULL_RECT); p.add_child(c)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 16); v.alignment = BoxContainer.ALIGNMENT_CENTER; c.add_child(v); return v


func _label(t: String, size: int) -> Label:
	var l := Label.new(); l.text = t; l.add_theme_font_size_override("font_size", size); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; return l


func _gap(h: float) -> Control:
	var g := Control.new(); g.custom_minimum_size = Vector2(0, h); return g


func _big(t: String) -> Button:
	var b := Button.new(); b.text = t; b.add_theme_font_size_override("font_size", 34); b.custom_minimum_size = Vector2(420, 96); return b


func _cards(p: Control, heading: String) -> HBoxContainer:   # a page of cards, with a way back
	var v := _column(p)
	var top := _label(heading, 44); v.add_child(top)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 24); row.alignment = BoxContainer.ALIGNMENT_CENTER; v.add_child(row)
	var back := Button.new(); back.text = "←  Back"; back.add_theme_font_size_override("font_size", 26); back.custom_minimum_size = Vector2(220, 70)
	back.pressed.connect(_show.bind(home)); back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; v.add_child(back)
	return row


func _card(title: String, about: String, open: bool, scene := "") -> Control:   # a mission you can play, or a locked one: coming soon
	var b := Button.new(); b.custom_minimum_size = CARD; b.disabled = not open
	var st := StyleBoxFlat.new(); st.bg_color = Color(0.12, 0.13, 0.18) if open else Color(0.08, 0.08, 0.1); st.set_corner_radius_all(18)
	st.border_color = Color(1, 0.8, 0.4, 0.8) if open else Color(0.25, 0.25, 0.3); st.set_border_width_all(3)
	for s in ["normal", "hover", "pressed", "disabled", "focus"]: b.add_theme_stylebox_override(s, st)
	var v := VBoxContainer.new(); v.set_anchors_preset(Control.PRESET_FULL_RECT); v.offset_left = 20; v.offset_right = -20; v.offset_top = 24; v.offset_bottom = -24
	v.alignment = BoxContainer.ALIGNMENT_CENTER; v.add_theme_constant_override("separation", 14); v.mouse_filter = Control.MOUSE_FILTER_IGNORE; b.add_child(v)
	if open:
		var inner := CARD.x - 40.0   # (everything wraps inside the card)
		var parts := title.split(" · ")
		var t := _label(parts[0], 34); t.add_theme_color_override("font_color", Color(1, 0.85, 0.45)); t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; t.custom_minimum_size.x = inner; v.add_child(t)
		if parts.size() > 1:
			var te := _label(parts[1], 22); te.add_theme_color_override("font_color", Color(1, 0.85, 0.45, 0.8)); te.mouse_filter = Control.MOUSE_FILTER_IGNORE
			te.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; te.custom_minimum_size.x = inner; v.add_child(te)
		var a := _label(about, 20); a.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; a.custom_minimum_size.x = inner; a.mouse_filter = Control.MOUSE_FILTER_IGNORE; v.add_child(a)
		var go := _label("Play  ▶", 26); go.modulate = Color(0.7, 1, 0.75); go.mouse_filter = Control.MOUSE_FILTER_IGNORE; v.add_child(go)
		b.pressed.connect(_play.bind(scene))
	else:
		var lock := Control.new(); lock.custom_minimum_size = Vector2(0, 110); lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock.draw.connect(_draw_lock.bind(lock)); v.add_child(lock)
		var s := _label("Coming soon", 28); s.modulate = Color(0.6, 0.6, 0.65); s.mouse_filter = Control.MOUSE_FILTER_IGNORE; v.add_child(s)
	b.set_meta("open", open)
	return b


func _draw_lock(c: Control) -> void:   # a padlock: a shackle over a body, with a keyhole
	var cx := c.size.x / 2.0; var col := Color(0.55, 0.55, 0.62)
	c.draw_arc(Vector2(cx, 44), 24, PI, TAU, 24, col, 8.0)
	c.draw_line(Vector2(cx - 24, 44), Vector2(cx - 24, 56), col, 8.0); c.draw_line(Vector2(cx + 24, 44), Vector2(cx + 24, 56), col, 8.0)
	c.draw_rect(Rect2(cx - 38, 54, 76, 54), col)
	c.draw_circle(Vector2(cx, 76), 7, Color(0.08, 0.08, 0.1)); c.draw_rect(Rect2(cx - 3, 78, 6, 16), Color(0.08, 0.08, 0.1))


func _show(p: Control) -> void:
	for x in [home, missions, endings]: x.visible = x == p


var went := ""                    # (tester) where Play would have taken you


func _play(scene: String) -> void:   # (every mission starts in the car: the briefing can be skipped there)
	if scene == "res://missions/fortress/court.tscn" and FileAccess.file_exists("user://hwaseong_save.json"): scene = "res://missions/fortress/hwaseong.tscn"   # (the King's done: back to your site as you left it)
	if test: went = scene; return
	get_tree().change_scene_to_file(scene)


# ---------------------------------------------------------------- tester (godot res://gui/menu.tscn -- --menutest)

var _fails := 0
func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: _fails += 1


func _btns(p: Node) -> Array:
	var out := []
	for c in p.get_children():
		if c is Button: out.append(c)
		out += _btns(c)
	return out


func _run_test() -> void:
	get_window().position = Vector2i(-3000, 60)
	await get_tree().process_frame; await get_tree().process_frame
	print("== menu")
	_check(home.visible and not missions.visible and not endings.visible, "the app opens on the menu, not a mission")
	var hb := _btns(home)
	_check(hb.size() == 2 and hb[0].text.contains("Missions") and hb[1].text.contains("Endings"), "two ways in: Missions and Endings")
	hb[0].pressed.emit(); await get_tree().process_frame
	var cards := _btns(missions).filter(func(b): return b.has_meta("open"))
	_check(missions.visible and cards.size() == 3 and cards[0].get_meta("open") and cards[1].get_meta("open") and not cards[2].get_meta("open") and cards[2].disabled, "Missions: the gala, the fortress 3D test, and a locked card (coming soon)")
	await get_tree().process_frame
	_check(cards.all(func(c): return c.get_child(0).get_combined_minimum_size().y <= CARD.y - 48), "every card's words and Play fit inside the card")
	await RenderingServer.frame_post_draw
	var shots := ProjectSettings.globalize_path("res://").path_join("../build/spy"); DirAccess.make_dir_recursive_absolute(shots)
	get_viewport().get_texture().get_image().save_png(shots.path_join("menu_missions.png"))
	await get_tree().process_frame
	var dir := ProjectSettings.globalize_path("res://").path_join("../build/spy"); DirAccess.make_dir_recursive_absolute(dir)
	await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(dir.path_join("menu_missions.png"))
	var back: Button = _btns(missions).filter(func(b): return b.text.contains("Back"))[0]
	back.pressed.emit(); await get_tree().process_frame
	_check(home.visible, "← Back goes home")
	hb[1].pressed.emit(); await get_tree().process_frame
	var ec := _btns(endings).filter(func(b): return b.has_meta("open"))
	_check(endings.visible and ec.size() == 4 and ec.all(func(b): return not b.disabled), "Endings, in the order you play them: Intercept, Fix the slip, Build it, One night")
	ec[0].pressed.emit()
	_check(went == "res://minigames/intercept/intercept.tscn", "Intercept: into the game")
	ec[1].pressed.emit()
	_check(went == "res://minigames/slip/slip.tscn", "Fix the slip: into the game")
	ec[2].pressed.emit()
	_check(went == "res://minigames/parts/parts.tscn", "Build it: into the game")
	ec[3].pressed.emit()
	_check(went == "res://minigames/night/night.tscn", "One night: into the game")
	await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(dir.path_join("menu_endings.png"))
	_show(home); await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(dir.path_join("menu_home.png"))
	_show(missions); cards[0].pressed.emit()
	_check(went == "res://missions/gala/cover.tscn", "the gala's card: into the car")
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)
