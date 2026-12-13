extends Node
## Notes: what you read at the top of the screen, kept few (the user: "too many words everywhere"). One English note at a
## time for whatever just happened (so a player who skips the Korean still knows), fading after a few seconds; every one
## kept in the log (기록). The work list folded behind a small 일 · jobs tab; the next-step line only when the site says
## it's up to you.
## Other systems call announce(); the site hands over the next-step text and the work list's rows, since those come
## from the jobs it runs. Notes owns only what it shows.

const INK := Color(0.137, 0.09, 0.063)
const RED := Color(0.6, 0.1, 0.06)
const SHOWN := 1                           # notes on screen at once (the rest are in 기록)
const KEEP := 14                           # notes kept in the log

var sb: Callable                           # (name, margin, padding) → the paper StyleBox the site's HUD uses
var showing: Array = []                    # [panel, seconds left, key], oldest first
var log_lines: Array = []                  # [text, key], newest last
var box: VBoxContainer                     # the notes
var log_pc: PanelContainer                 # 기록, when open
var log_l: Label
var next_tag: PanelContainer
var next_l: Label
var list: VBoxContainer                    # the work list (opened from its tab)
var tab_b: Button                          # 일 · jobs (n): opens and closes the work list
var next_on := false                       # the next-step line is up
var width := 560.0


func setup(parent: Control, stylebox: Callable) -> void:
	sb = stylebox
	tab_b = Button.new(); tab_b.position = Vector2(20, 62); tab_b.custom_minimum_size = Vector2(150, 48); tab_b.add_theme_font_size_override("font_size", 18); parent.add_child(tab_b)
	for st in ["normal", "hover", "pressed", "focus"]: tab_b.add_theme_stylebox_override(st, sb.call("tag.png", 10, Vector4(14, 4, 14, 4)))
	tab_b.pressed.connect(func(): list.visible = not list.visible; _tab_text())
	next_tag = PanelContainer.new(); next_tag.add_theme_stylebox_override("panel", sb.call("tag.png", 10, Vector4(16, 4, 16, 4))); next_tag.position = Vector2(184, 66); next_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE; next_tag.visible = false; parent.add_child(next_tag)
	next_l = Label.new(); next_l.add_theme_font_size_override("font_size", 18); next_l.add_theme_color_override("font_color", INK); next_tag.add_child(next_l)
	list = VBoxContainer.new(); list.position = Vector2(20, 118); list.add_theme_constant_override("separation", 4); list.mouse_filter = Control.MOUSE_FILTER_IGNORE; list.visible = false; parent.add_child(list)
	_tab_text()
	box = VBoxContainer.new(); box.add_theme_constant_override("separation", 6); box.mouse_filter = Control.MOUSE_FILTER_IGNORE; box.z_index = 20; parent.add_child(box)
	log_pc = PanelContainer.new(); log_pc.add_theme_stylebox_override("panel", sb.call("tag.png", 10, Vector4(18, 12, 18, 12))); log_pc.visible = false; log_pc.z_index = 30; parent.add_child(log_pc)
	log_l = Label.new(); log_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; log_l.custom_minimum_size.x = 560; log_l.add_theme_font_size_override("font_size", 17); log_l.add_theme_color_override("font_color", INK); log_pc.add_child(log_l)
	log_pc.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: log_pc.visible = false)


var left := 470.0                          # where the notes start: right of the money tag (it grows with the date line)


func layout(r: Vector2, top := 62.0, from_x := -1.0) -> void:   # top: just under the tag with the money; from_x: its right edge
	if from_x >= 0.0: left = maxf(470.0, from_x + 12.0)
	tab_b.position.y = top; next_tag.position.y = top + 4; _place_list()
	box.position = Vector2(left, 14); box.size.x = r.x - left - 290   # (top middle: right of the money, left of the FPS and the buttons)
	width = box.size.x


func announce(text: String, warn := false, key := "") -> void:   # a short note at the top; the same note (or the same key) still showing is updated, not stacked
	var line := ("⚠ " if warn else "") + text
	if key != "" and not log_lines.is_empty() and log_lines.back()[1] == key: log_lines.back()[0] = line
	elif log_lines.is_empty() or log_lines.back()[0] != line: log_lines.append([line, key])   # (not the same note twice in a row)
	if log_lines.size() > KEEP: log_lines.pop_front()
	if log_pc.visible: toggle_log(true)
	for t in showing:
		if (key != "" and t[2] == key) or (t[0].get_child(0) as Label).text == text: (t[0].get_child(0) as Label).text = text; t[1] = 5.0; t[0].modulate.a = 1.0; return
	var pc := PanelContainer.new(); pc.add_theme_stylebox_override("panel", sb.call("tag.png", 10, Vector4(16, 6, 16, 6))); pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new(); l.text = text; l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x = width - 32; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 18); l.add_theme_color_override("font_color", RED if warn else INK); pc.add_child(l)
	box.add_child(pc); showing.append([pc, 5.0 if warn else 4.0, key])
	while showing.size() > SHOWN: showing[0][0].queue_free(); showing.pop_front()


func is_showing(key: String) -> bool:
	return showing.any(func(t): return t[2] == key)


func shown_texts() -> Array:   # the notes on screen now (oldest first)
	return showing.map(func(t): return (t[0].get_child(0) as Label).text)


func tick(dt: float) -> void:   # notes fade after a few real seconds, even at 20×
	for t in showing.duplicate():
		t[1] -= dt / maxf(Engine.time_scale, 1.0)
		if t[1] < 0.6: t[0].modulate.a = maxf(t[1] / 0.6, 0.0)
		if t[1] <= 0: t[0].queue_free(); showing.erase(t)


func toggle_log(keep_open := false) -> void:   # 기록: the notes so far, newest first; tap it (or 기록 again) to close
	if log_pc.visible and not keep_open: log_pc.visible = false; return
	var r := log_pc.get_viewport().get_visible_rect().size
	var lines: Array = log_lines.map(func(x): return "• " + String(x[0])); lines.reverse()
	log_l.text = "기록 · notes so far (newest first)\n\n" + ("\n".join(lines) if not lines.is_empty() else "(nothing yet)")
	log_pc.visible = true; log_pc.reset_size(); log_pc.position = Vector2(r.x - 150 - 600, 14)


func set_next(t: String) -> void:   # the next-step line's text (shown only when show_next says so): wrapped short of the buttons on the right
	var r := next_tag.get_viewport().get_visible_rect().size; var maxw := r.x - next_tag.position.x - 150 - 32
	if next_l.text != t:
		next_l.text = t
		var w := next_l.get_theme_font("font").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		next_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if w > maxw else TextServer.AUTOWRAP_OFF
		next_l.custom_minimum_size.x = maxw if w > maxw else 0.0
		next_tag.reset_size(); _place_list()


func show_next(on: bool) -> void:   # (the site: when nobody's working, it's up to you)
	if on == next_tag.visible: next_on = on; return   # (called every frame: only a change does anything)
	next_on = on; next_tag.visible = on; _place_list()


func _place_list() -> void:   # the work list under the tab, or under the next-step line while that's up (a two-line one covered the first row)
	list.position.y = maxf(tab_b.position.y + 56, next_tag.position.y + next_tag.size.y + 6) if next_tag.visible else tab_b.position.y + 56


func _tab_text() -> void:   # 일 · jobs and how many are under way; red if something's going wrong (water coming in)
	var n := 0; var warn := false
	for pc in list.get_children():
		if (pc.get_meta("x") as Button).visible: n += 1
		if pc.get_meta("warn", false): warn = true
	tab_b.text = ("▾ " if list.visible else "▸ ") + "일 · jobs" + (" %d" % n if n > 0 else "")
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: tab_b.add_theme_color_override(st, RED if warn else INK)


func set_rows(rows: Array) -> void:   # the work list: [text, progress 0..1 (or -1: no bar), warn, cancel (a Callable: an ✕ to call the order off; optional)]
	while list.get_child_count() < rows.size(): list.add_child(_row())   # (rows are kept and updated, not rebuilt: an ✕ has to stay put under your finger)
	while list.get_child_count() > rows.size(): var c := list.get_child(list.get_child_count() - 1); list.remove_child(c); c.queue_free()
	for k in rows.size():
		var r: Array = rows[k]; var pc := list.get_child(k)
		var l: Label = pc.get_meta("label"); var bar: ProgressBar = pc.get_meta("bar"); var x: Button = pc.get_meta("x")
		l.text = r[0]; l.add_theme_color_override("font_color", RED if r[2] else INK); pc.set_meta("warn", r[2])
		bar.visible = r[1] >= 0.0; bar.value = maxf(r[1], 0.0) * 100.0
		(bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = Color(0.36, 0.55, 0.25) if r[1] >= 1.0 else Color(0.62, 0.42, 0.16)
		var cancel: Variant = r[3] if r.size() > 3 else null
		x.visible = cancel != null
		var key := "%s %s" % [(cancel as Callable).get_object_id(), (cancel as Callable).get_bound_arguments()] if cancel != null else ""
		if x.get_meta("key", "") != key: x.set_meta("key", key); x.set_meta("armed", 0.0); x.text = "✕"
		x.set_meta("cancel", cancel)
	_tab_text()


func _row() -> PanelContainer:   # one row: the text and its bar, and an ✕ (tap, then tap again within 4 s: 취소 · cancel)
	var pc := PanelContainer.new(); pc.add_theme_stylebox_override("panel", sb.call("tag.png", 10, Vector4(14, 3, 8, 5))); pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 8); h.mouse_filter = Control.MOUSE_FILTER_IGNORE; pc.add_child(h)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 2); v.mouse_filter = Control.MOUSE_FILTER_IGNORE; v.size_flags_vertical = Control.SIZE_SHRINK_CENTER; h.add_child(v)
	var l := Label.new(); l.add_theme_font_size_override("font_size", 17); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x = 380; v.add_child(l)   # (a long row wraps: it used to stretch every row to 680 px, over the map)
	var bar := ProgressBar.new(); bar.show_percentage = false; bar.custom_minimum_size = Vector2(360, 8)
	var bg := StyleBoxFlat.new(); bg.bg_color = Color(0.3, 0.22, 0.14, 0.35); bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", StyleBoxFlat.new()); v.add_child(bar)
	var x := Button.new(); x.text = "✕"; x.custom_minimum_size = Vector2(64, 48); x.add_theme_font_size_override("font_size", 18); x.visible = false; h.add_child(x)
	for st in ["normal", "hover", "pressed", "focus"]: x.add_theme_stylebox_override(st, sb.call("tag.png", 10, Vector4(8, 2, 8, 2)))
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: x.add_theme_color_override(st, RED)
	x.pressed.connect(func():
		var c: Variant = x.get_meta("cancel", null)
		if c == null: return
		if Time.get_ticks_msec() / 1000.0 - float(x.get_meta("armed", 0.0)) < 4.0: x.set_meta("armed", 0.0); x.text = "✕"; (c as Callable).call(); return
		x.set_meta("armed", Time.get_ticks_msec() / 1000.0); x.text = "취소?\ncancel?"
		get_tree().create_timer(4.0, true, false, true).timeout.connect(func(): if is_instance_valid(x) and Time.get_ticks_msec() / 1000.0 - float(x.get_meta("armed", 0.0)) >= 3.9: x.text = "✕"))
	pc.set_meta("label", l); pc.set_meta("bar", bar); pc.set_meta("x", x)
	return pc


func row_texts() -> Array:   # the work list's rows as text
	return list.get_children().map(func(c): return (c.get_meta("label") as Label).text)


func cancel_row(k: int) -> void:   # (tester) what two taps on a row's ✕ do
	var c: Variant = list.get_child(k).get_meta("x").get_meta("cancel", null)
	if c != null: (c as Callable).call()


func next_text() -> String:
	return next_l.text
