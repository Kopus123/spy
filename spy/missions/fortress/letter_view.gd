extends Control
## The letter screen: Henry's last letter, and paper to write him yours (or answer his questions), in English; when he
## asks "which is it?", three big buttons take the paper's place, one question at a time. Up at
## the top of the screen, with send and close in the top row, so the phone's keyboard never covers them. It only
## shows and passes on: Letters (letters.gd) owns the letters and reads yours.

const Letters = preload("res://missions/fortress/letters.gd")
const INK := Color(0.137, 0.09, 0.063)

var letters: Letters
var paper: PanelContainer
var firm_l: Label
var his_l: Label
var his_box: ScrollContainer
var ask_l: Label
var pen: TextEdit                           # where you write
var picks: VBoxContainer                    # "which is it?": the three answers
var picked_at := -9999                      # when you last tapped one (msec)
var send_b: Button
var close_b: Button
var dim: ColorRect


func setup(the_letters: Letters, stylebox: Callable, button: Callable) -> void:
	letters = the_letters
	set_anchors_preset(Control.PRESET_FULL_RECT); visible = false; z_index = 40
	dim = ColorRect.new(); dim.color = Color(0, 0, 0, 0.45); add_child(dim)   # (stops touches reaching the map and the buttons; sized in layout)
	paper = PanelContainer.new(); paper.add_theme_stylebox_override("panel", stylebox.call("tag.png", 10, Vector4(26, 18, 26, 18))); add_child(paper)
	var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 10); paper.add_child(col)
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 14); col.add_child(top)
	var title := _label(top, 24); title.text = "편지 · letters to Henry"; title.size_flags_horizontal = Control.SIZE_EXPAND_FILL; title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	firm_l = _label(top, 19); firm_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	send_b = button.call(top, "보내기\nsend", 17, Vector2(120, 56)); send_b.pressed.connect(_send)
	close_b = button.call(top, "닫기\nclose", 17, Vector2(120, 56)); close_b.pressed.connect(close)
	his_box = ScrollContainer.new(); his_box.custom_minimum_size.y = 150; his_box.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; col.add_child(his_box)
	his_l = _label(his_box, 18); his_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; his_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ask_l = _label(col, 18); ask_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; ask_l.add_theme_color_override("font_color", Color(0.56, 0.16, 0.12))
	pen = TextEdit.new(); pen.custom_minimum_size.y = 150; pen.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY; pen.add_theme_font_size_override("font_size", 20)
	pen.placeholder_text = "Dear Henry,"; col.add_child(pen)
	var ps := StyleBoxFlat.new(); ps.bg_color = Color(0.99, 0.97, 0.9); ps.border_color = Color(0.42, 0.29, 0.165); ps.set_border_width_all(2); ps.set_corner_radius_all(4); ps.set_content_margin_all(10)
	for st in ["normal", "focus", "read_only"]: pen.add_theme_stylebox_override(st, ps)
	pen.add_theme_color_override("font_color", INK); pen.add_theme_color_override("font_readonly_color", Color(INK, 0.5)); pen.add_theme_color_override("font_placeholder_color", Color(INK, 0.4)); pen.add_theme_color_override("caret_color", INK)
	picks = VBoxContainer.new(); picks.add_theme_constant_override("separation", 10); picks.visible = false; col.add_child(picks)
	for i in 3:
		var b: Button = button.call(picks, "", 21, Vector2(600, 68)); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): _pick(i))
	letters.post_came.connect(_show)
	letters.changed.connect(func(): if visible: _show())


func _label(parent: Node, size: int) -> Label:
	var l := Label.new(); l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", INK); parent.add_child(l)
	return l


func layout(r: Vector2) -> void:
	position = Vector2.ZERO; size = r; dim.size = r
	paper.custom_minimum_size.x = minf(1000.0, r.x - 60.0); paper.size.x = paper.custom_minimum_size.x
	paper.position = Vector2((r.x - paper.size.x) / 2.0, 16)


func open() -> void:
	visible = true; pen.text = ""; _show()
	if send_b.disabled == false: pen.grab_focus()


func close() -> void:
	pen.release_focus(); visible = false


func _show() -> void:
	firm_l.text = "the firm: $%s" % Letters._fmt(letters.dollars)
	var his := letters.last_from_him()
	his_l.text = his if his != "" else "(No letter from Henry yet.)"
	his_box.scroll_vertical = 0
	var can := not letters.waiting.is_empty()
	var which := letters.asking.is_empty() and not letters.picking.is_empty()
	picks.visible = which; pen.visible = not which; send_b.visible = not which
	send_b.disabled = not can; pen.editable = can
	if which:
		var q: Dictionary = letters.picking[0]; ask_l.text = letters.question(q) + "  Tap the one you were told:"
		for i in 3: (picks.get_child(i) as Button).text = q.options[i]
		pen.release_focus()
	elif not letters.asking.is_empty(): ask_l.text = "Answer his questions, in English:"
	elif can: ask_l.text = "Write to him in English: what you were told (%d), from memory." % letters.waiting.size()
	else: ask_l.text = "Nothing new to tell him yet. When a worker explains something, it waits here."


func _pick(i: int) -> void:
	if Time.get_ticks_msec() - picked_at < 500: return   # (the next question's buttons come up in the same place: a double tap mustn't answer it too)
	picked_at = Time.get_ticks_msec(); letters.pick(i)


func _send() -> void:
	var text := pen.text.strip_edges()
	if text == "": ask_l.text = "Write something first."; return
	if letters.asking.is_empty(): letters.send(text)
	else: letters.answer(text)
	pen.text = ""
